import Foundation

/// Reads local refs and working files only. Call from a background task.
/// For a clean checkout it also reports whether an integration branch already contains its work.
/// Submodule commit changes count as one path; nested dirty files are excluded.
/// Filtered tracked files return unavailable rather than running project filters
/// or reporting a misleading clean/dirty result with those filters disabled.
public struct GitStatusReader: Sendable {
    public let timeout: TimeInterval
    public let maximumOutputBytes: Int

    /// Invalid limits (including a timeout over 60 seconds) yield unavailable.
    public init(timeout: TimeInterval = 2, maximumOutputBytes: Int = 1_048_576) {
        self.timeout = timeout
        self.maximumOutputBytes = maximumOutputBytes
    }

    /// `checksMerge` is for linked worktrees only: a main checkout is never removed,
    /// so it never needs, or shows, a merge verdict.
    public func read(at folder: URL, checksMerge: Bool = true) -> GitStatusResult {
        guard folder.isFileURL, timeout.isFinite, timeout > 0, timeout <= 60, maximumOutputBytes > 0 else { return .unavailable }
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        let environment = Self.environment(ProcessInfo.processInfo.environment)
        var remainingBytes = maximumOutputBytes
        var arguments = ["--no-pager", "--no-optional-locks", "-C", folder.path,
                         "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
                         "-c", "core.untrackedCache=false", "-c", "diff.external=",
                         "-c", "protocol.allow=never"]
        func run(_ command: [String], _ input: Data = Data()) -> GitProcessOutput? {
            guard let result = BoundedGitProcess.run(arguments: arguments + command, environment: environment,
                                                    input: input, deadline: deadline, maximumOutputBytes: remainingBytes) else { return nil }
            remainingBytes -= result.data.count
            return result
        }

        // Config inspection itself does not invoke filter commands. Disable every
        // configured driver before any command which could inspect file contents.
        guard let config = run(["config", "--null", "--name-only", "--get-regexp",
                                "^(filter\\..*\\.(clean|smudge|process|required)|diff\\..*\\.textconv)$"]),
              config.exitCode == 0 || config.exitCode == 1 else { return .unavailable }
        for rawKey in config.data.split(separator: 0) {
            guard let key = String(data: rawKey, encoding: .utf8) else { return .unavailable }
            arguments += ["-c", key + (key.hasSuffix(".required") ? "=false" : "=")]
        }

        // One attribute pathspec lists only tracked paths whose filter attribute is
        // set to something; listing and checking every tracked path is far slower.
        guard let filtered = run(["ls-files", "--cached", "-z", "--", ".",
                                  ":(exclude,attr:!filter)", ":(exclude,attr:-filter)"]),
              filtered.exitCode == 0, filtered.data.isEmpty else { return .unavailable }
        guard let status = run(["status", "--porcelain=v2", "-z", "--branch", "--ahead-behind",
                                "--untracked-files=all", "--ignore-submodules=dirty"]),
              status.exitCode == 0, let parsed = GitStatusParser.parseDetails(status.data) else { return .unavailable }
        // Merge state only matters for a clean checkout: nothing else can be removed safely.
        guard checksMerge, parsed.status.isClean, parsed.revision != "(initial)" else { return .available(parsed.status) }
        return .available(parsed.status.merged(into: Self.integrationBranch(
            folder: folder, head: parsed.head, revision: parsed.revision, run: run)))
    }

    /// Merge verdicts keyed by the exact HEAD and integration-branch commits. Any
    /// commit, checkout, merge, or fetch changes the key, so a hit is never stale.
    static let mergeCache = MergeVerdictCache()

    /// Candidate integration branches, most specific first. `origin/HEAD` names the
    /// remote's default branch when a clone recorded it.
    static let integrationReferences = [
        "refs/remotes/origin/HEAD", "refs/heads/main", "refs/heads/master",
        "refs/remotes/origin/main", "refs/remotes/origin/master",
    ]

    /// Returns the first integration branch that already contains this checkout's own work.
    ///
    /// - Ancestry: HEAD is reachable from the branch (merge commit, fast-forward,
    ///   or rebase-and-merge). A checkout that never committed is also an ancestor,
    ///   so its reflog must show that HEAD moved after creation.
    /// - Squash: the files changed since the merge base have identical contents in
    ///   the integration branch.
    /// Uses local refs only; nothing is fetched, and no filter or textconv runs.
    static func integrationBranch(folder: URL, head: String, revision: String,
                                  run: (_ command: [String], _ input: Data) -> GitProcessOutput?) -> String? {
        guard let listed = run(["for-each-ref", "--format=%(refname)%00%(symref)%00%(objectname)"] + integrationReferences, Data()),
              listed.exitCode == 0, let text = String(data: listed.data, encoding: .utf8) else { return nil }
        let key = [folder.path, head, revision, text].joined(separator: "\u{1}")
        if let cached = mergeCache.verdict(for: key) { return cached }
        let verdict = evaluateIntegration(head: head, revision: revision, references: text, run: run)
        // A failed or timed-out evaluation is not cached; the next read retries it.
        if let verdict { mergeCache.store(verdict, for: key) }
        return verdict ?? nil
    }

    /// nil: could not be evaluated. `.some(nil)`: evaluated and not merged.
    private static func evaluateIntegration(head: String, revision: String, references text: String,
                                            run: (_ command: [String], _ input: Data) -> GitProcessOutput?) -> String?? {
        var found: [String: (target: String, object: String)] = [:]
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 3 else { continue }
            found[fields[0]] = (fields[1], fields[2])
        }
        var bases: [(reference: String, object: String)] = []
        for reference in integrationReferences {
            guard let entry = found[reference] else { continue }
            let resolved = entry.target.isEmpty ? reference : entry.target
            // A checkout of main itself is the integration branch, not merged into it.
            guard branchName(resolved) != head, !bases.contains(where: { $0.reference == resolved }) else { continue }
            bases.append((resolved, entry.object))
        }
        guard let primary = bases.first else { return .some(nil) }

        guard let containing = run(["for-each-ref", "--contains", "HEAD", "--format=%(refname)"] + bases.map(\.reference), Data()),
              containing.exitCode == 0 else { return nil }
        let containingReferences = Set(String(decoding: containing.data, as: UTF8.self).split(separator: "\n").map(String.init))
        if let base = bases.first(where: { containingReferences.contains($0.reference) }) {
            let reflog = head == "(detached)" ? "HEAD" : "refs/heads/" + head
            // A missing reflog exits non-zero and counts as zero entries; a timeout is a failure.
            guard let log = run(["rev-list", "--walk-reflogs", "-n", "2", reflog], Data()) else { return nil }
            let entries = log.exitCode == 0 ? log.data.split(separator: 10).count : 0
            // One entry is the creation itself: no commits were ever made here.
            if entries == 1 { return .some(nil) }
            // Without a reflog, only a branch that has since moved on is conclusive.
            if entries == 0 && base.object == revision { return .some(nil) }
            return .some(shortName(base.reference))
        }

        guard let mergeBase = run(["merge-base", "HEAD", primary.reference], Data()) else { return nil }
        // Exit status 1: unrelated histories, so nothing of this checkout is merged.
        guard mergeBase.exitCode == 0 else { return mergeBase.exitCode == 1 ? .some(nil) : nil }
        let forkPoint = String(decoding: mergeBase.data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !forkPoint.isEmpty, forkPoint != revision else { return .some(nil) }
        guard let changed = run(["diff-tree", "-r", "-z", "--name-only", "--no-renames", forkPoint, "HEAD"], Data()),
              changed.exitCode == 0 else { return nil }
        guard let paths = Self.literalPaths(changed.data), !paths.isEmpty, paths.count <= 1_000 else { return .some(nil) }
        guard let comparison = run(["--literal-pathspecs", "diff-tree", "--quiet", "-r", "--no-renames",
                                    primary.reference, "HEAD", "--"] + paths, Data()),
              comparison.exitCode == 0 || comparison.exitCode == 1 else { return nil }
        return .some(comparison.exitCode == 0 ? shortName(primary.reference) : nil)
    }

    /// NUL-separated paths from `git diff-tree -z`, or nil if any is not valid UTF-8.
    /// A lossy decoding would turn such a path into a pathspec that matches nothing,
    /// and comparing nothing would wrongly report the work as merged.
    static func literalPaths(_ data: Data) -> [String]? {
        var paths: [String] = []
        for bytes in data.split(separator: 0) {
            guard let path = String(bytes: bytes, encoding: .utf8) else { return nil }
            paths.append(path)
        }
        return paths
    }

    /// The branch part of a local or remote-tracking reference: `origin/main` → `main`.
    static func branchName(_ reference: String) -> String {
        let short = shortName(reference)
        guard reference.hasPrefix("refs/remotes/"), let slash = short.firstIndex(of: "/") else { return short }
        return String(short[short.index(after: slash)...])
    }

    static func shortName(_ reference: String) -> String {
        for prefix in ["refs/heads/", "refs/remotes/"] where reference.hasPrefix(prefix) {
            return String(reference.dropFirst(prefix.count))
        }
        return reference
    }

    static func environment(_ inherited: [String: String]) -> [String: String] {
        var result = inherited.filter { !$0.key.hasPrefix("GIT_") }
        result["GIT_OPTIONAL_LOCKS"] = "0"
        result["GIT_TERMINAL_PROMPT"] = "0"
        result["GIT_NO_LAZY_FETCH"] = "1"
        result["GIT_ALLOW_PROTOCOL"] = ""
        result["LC_ALL"] = "C"
        result["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        return result
    }
}

/// A small, bounded, thread-safe memo shared by concurrent status reads.
final class MergeVerdictCache: @unchecked Sendable {
    private var verdicts: [String: String?] = [:]
    private let lock = NSLock()
    private let capacity = 1_024

    func verdict(for key: String) -> String?? {
        lock.lock(); defer { lock.unlock() }
        return verdicts[key]
    }

    func store(_ verdict: String?, for key: String) {
        lock.lock(); defer { lock.unlock() }
        if verdicts.count >= capacity { verdicts.removeAll(keepingCapacity: true) }
        verdicts[key] = .some(verdict)
    }
}
