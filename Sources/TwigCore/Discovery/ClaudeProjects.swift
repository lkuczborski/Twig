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
    var maximumListings = 1_000

    /// Locations a decoded path must never enter.
    static func avoidedFolders(home: URL) -> [String] {
        let home = home.standardizedFileURL.path
        let personal = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public",
                        "Library/Mobile Documents", "Library/CloudStorage", "Library/Containers",
                        "Library/Group Containers", "Library/Mail", "Library/Messages"]
        return personal.map { "\(home)/\($0)" } + ["/Volumes", "/Network", "/net", "/System/Volumes", "/private/var/automount"]
    }

    /// Canonical repository roots: the checkout that owns `.claude/worktrees`, or
    /// the nearest enclosing Git checkout of a project folder.
    func repositoryRoots() -> [URL] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: projects.path) else { return [] }
        var decoder = Decoder(maximumListings: maximumListings, avoiding: Self.avoidedFolders(home: home))
        var seen: Set<String> = []
        var roots: [URL] = []
        for name in names.sorted().prefix(maximumProjects) where name.hasPrefix("-") {
            if Task.isCancelled { break }
            guard let folder = decoder.decode(name) else { continue }
            let root = WorktreeLocations.claudeWorktreeRepository(for: folder) ?? Self.checkoutRoot(containing: folder)
            guard let root else { continue }
            let canonical = root.standardizedFileURL.resolvingSymlinksInPath()
            if seen.insert(canonical.path).inserted { roots.append(canonical) }
        }
        return roots
    }

    /// Repository roots, reused while the projects folder is unchanged. Decoding lists
    /// many directories, and a refresh runs whenever a known checkout changes, so it is
    /// redone only when a project folder is added or removed, or after `maximumAge`
    /// (a project folder created after its name was decoded is then found too).
    func cachedRepositoryRoots(in cache: RepositoryRootCache = .shared, maximumAge: TimeInterval = 300,
                               now: Date = Date()) -> [URL] {
        let modified = (try? FileManager.default.attributesOfItem(atPath: projects.path)[.modificationDate]) as? Date
        let key = "\(projects.standardizedFileURL.path)\n\(home.standardizedFileURL.path)\n"
            + (modified.map { String($0.timeIntervalSinceReferenceDate) } ?? "missing")
        if let roots = cache.roots(for: key, notBefore: now.addingTimeInterval(-maximumAge)) { return roots }
        let roots = repositoryRoots()
        // A cancelled scan may have stopped early; never keep a partial answer.
        if !Task.isCancelled { cache.store(roots, for: key, at: now) }
        return roots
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
        mutating func decode(_ encoded: String) -> URL? {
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
            guard listings.count < maximumListings,
                  let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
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
    private var entries: [String: (roots: [URL], stored: Date)] = [:]
    private let lock = NSLock()

    func roots(for key: String, notBefore oldest: Date) -> [URL]? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[key], entry.stored >= oldest else { return nil }
        return entry.roots
    }

    func store(_ roots: [URL], for key: String, at date: Date) {
        lock.lock(); defer { lock.unlock() }
        // Keys include the folder's modification date, so older states are dropped.
        let prefix = key.split(separator: "\n").prefix(2).joined(separator: "\n") + "\n"
        entries = entries.filter { !$0.key.hasPrefix(prefix) }
        entries[key] = (roots, date)
    }
}
