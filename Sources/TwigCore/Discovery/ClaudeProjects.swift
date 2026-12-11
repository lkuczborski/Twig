import Foundation

/// Finds repositories that Claude Code has worked in without reading any session.
///
/// Claude Code keeps one folder per working directory in `~/.claude/projects`,
/// named by replacing every non-alphanumeric UTF-16 unit of the path with `-`.
/// That encoding is lossy, so each name is decoded by matching it against real
/// directory names, one path component at a time. Only directory names are read;
/// transcripts inside those folders are never opened.
///
/// Folders that macOS guards with a privacy prompt, or that may be on a removable
/// or network volume, are never entered: a background scan must not ask for access
/// or wait on a disconnected server. A repository there is still found when it is
/// added in Settings, because its Claude Code worktrees are registered Git worktrees.
struct ClaudeProjectLocator {
    let projects: URL
    var home: URL = FileManager.default.homeDirectoryForCurrentUser
    var maximumProjects = 2_000
    /// Directory listings one project name may add; shared prefixes are listed once.
    var maximumListingsPerProject = 60
    var maximumListings = 4_000

    /// Locations a decoded path must never enter.
    static func avoidedFolders(home: URL) -> [String] {
        let home = home.standardizedFileURL.path
        let personal = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public",
                        "Library/Mobile Documents", "Library/CloudStorage", "Library/Containers",
                        "Library/Group Containers", "Library/Mail", "Library/Messages"]
        return personal.map { "\(home)/\($0)" } + ["/Volumes", "/Network", "/net", "/System/Volumes", "/private/var/automount"]
    }

    struct Result: Sendable {
        /// Canonical repository roots: the checkout that owns `.claude/worktrees`, or
        /// the nearest enclosing Git checkout of a project folder.
        var roots: [URL] = []
        /// Projects left undecoded because a limit was reached.
        var skipped = 0
    }

    /// Most recently used projects are decoded first, so the limits only ever skip
    /// the oldest, and each project has its own listing allowance.
    func repositoryRoots() -> Result {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: projects.path) else { return Result() }
        let candidates = names.filter { $0.hasPrefix("-") }.map { name -> (name: String, used: Date) in
            let modified = (try? FileManager.default.attributesOfItem(
                atPath: projects.appendingPathComponent(name).path)[.modificationDate]) as? Date
            return (name, modified ?? .distantPast)
        }.sorted { ($0.used, $1.name) > ($1.used, $0.name) }
        var decoder = Decoder(maximumListings: maximumListings, avoiding: Self.avoidedFolders(home: home))
        var seen: Set<String> = []
        var result = Result(skipped: max(0, candidates.count - maximumProjects))
        for candidate in candidates.prefix(maximumProjects) {
            if Task.isCancelled { break }
            guard let folder = decoder.decode(candidate.name, maximumNewListings: maximumListingsPerProject) else {
                if decoder.limitReached { result.skipped += 1 }
                continue
            }
            let root = WorktreeLocations.claudeWorktreeRepository(for: folder) ?? Self.checkoutRoot(containing: folder)
            guard let root else { continue }
            let canonical = root.standardizedFileURL.resolvingSymlinksInPath()
            if seen.insert(canonical.path).inserted { result.roots.append(canonical) }
        }
        return result
    }

    /// Repository roots, reused while the projects folder is unchanged. Decoding lists
    /// many directories, and a refresh runs whenever a known checkout changes, so it is
    /// redone only when a project folder is added or removed, or after `maximumAge`
    /// (a project folder created after its name was decoded is then found too).
    func cachedRepositoryRoots(in cache: RepositoryRootCache = .shared, maximumAge: TimeInterval = 300,
                               now: Date = Date()) -> Result {
        let modified = (try? FileManager.default.attributesOfItem(atPath: projects.path)[.modificationDate]) as? Date
        let key = "\(projects.standardizedFileURL.path)\n\(home.standardizedFileURL.path)\n"
            + (modified.map { String($0.timeIntervalSinceReferenceDate) } ?? "missing")
        if let result = cache.result(for: key, notBefore: now.addingTimeInterval(-maximumAge)) { return result }
        let result = repositoryRoots()
        // A cancelled scan may have stopped early; never keep a partial answer.
        if !Task.isCancelled { cache.store(result, for: key, at: now) }
        return result
    }

    static func encode(_ path: String) -> String {
        String(decoding: path.utf16.map { unit -> UInt16 in
            switch unit {
            case 48...57, 65...90, 97...122: unit
            default: 45 // "-"
            }
        }, as: UTF16.self)
    }

    /// The closest ancestor (or the folder itself) that contains `.git`, within a few levels.
    static func checkoutRoot(containing folder: URL) -> URL? {
        var candidate = folder.standardizedFileURL
        for _ in 0..<12 {
            if FileManager.default.fileExists(atPath: candidate.appendingPathComponent(".git").path) { return candidate }
            let parent = candidate.deletingLastPathComponent()
            guard parent.path != candidate.path, parent.path != "/" else { return nil }
            candidate = parent
        }
        return nil
    }

    struct Decoder {
        let maximumListings: Int
        let avoided: [String]
        private var listings: [String: [(encoded: String, name: String)]] = [:]
        private var allowance = Int.max
        /// Whether the last `decode` stopped early because a listing limit was reached.
        private(set) var limitReached = false

        init(maximumListings: Int, avoiding avoided: [String] = []) {
            self.maximumListings = maximumListings
            self.avoided = avoided
        }

        /// True for an avoided folder or anything inside it.
        func isAvoided(_ url: URL) -> Bool {
            let path = url.standardizedFileURL.path
            return avoided.contains { path == $0 || path.hasPrefix($0 + "/") }
        }

        /// Resolves an encoded name to an existing directory, preferring the first
        /// match in sorted order. Ambiguous names backtrack across siblings.
        mutating func decode(_ encoded: String, maximumNewListings: Int = .max) -> URL? {
            allowance = maximumNewListings
            limitReached = false
            let normalized = ClaudeProjectLocator.encode(encoded)
            guard normalized.hasPrefix("-") else { return nil }
            return search(URL(fileURLWithPath: "/", isDirectory: true), remaining: Substring(normalized.dropFirst()), depth: 0)
        }

        private mutating func search(_ directory: URL, remaining: Substring, depth: Int) -> URL? {
            if remaining.isEmpty { return directory }
            guard depth < 40 else { return nil }
            for (encodedChild, child) in children(of: directory) {
                if remaining == encodedChild[...] {
                    let url = directory.appendingPathComponent(child, isDirectory: true)
                    if !isAvoided(url), isDirectory(url) { return url }
                } else if remaining.hasPrefix(encodedChild + "-") {
                    let url = directory.appendingPathComponent(child, isDirectory: true)
                    guard !isAvoided(url), isDirectory(url) else { continue }
                    if let found = search(url, remaining: remaining.dropFirst(encodedChild.count + 1), depth: depth + 1) {
                        return found
                    }
                }
            }
            return nil
        }

        /// Encoded and real child names in sorted order. Distinct names that encode
        /// alike are all tried, so `my-app` and `my_app` can both be resolved.
        private mutating func children(of directory: URL) -> [(encoded: String, name: String)] {
            if let cached = listings[directory.path] { return cached }
            guard listings.count < maximumListings, allowance > 0 else { limitReached = true; return [] }
            allowance -= 1
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
            let result = names.sorted().map { (ClaudeProjectLocator.encode($0), $0) }
            listings[directory.path] = result
            return result
        }

        private func isDirectory(_ url: URL) -> Bool {
            var directory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
        }
    }
}

/// The last decoded repository roots for each projects folder and its state.
final class RepositoryRootCache: @unchecked Sendable {
    static let shared = RepositoryRootCache()
    private var entries: [String: (result: ClaudeProjectLocator.Result, stored: Date)] = [:]
    private let lock = NSLock()

    func result(for key: String, notBefore oldest: Date) -> ClaudeProjectLocator.Result? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[key], entry.stored >= oldest else { return nil }
        return entry.result
    }

    func store(_ result: ClaudeProjectLocator.Result, for key: String, at date: Date) {
        lock.lock(); defer { lock.unlock() }
        // Keys include the folder's modification date, so older states are dropped.
        let prefix = key.split(separator: "\n").prefix(2).joined(separator: "\n") + "\n"
        entries = entries.filter { !$0.key.hasPrefix(prefix) }
        entries[key] = (result, date)
    }
}
