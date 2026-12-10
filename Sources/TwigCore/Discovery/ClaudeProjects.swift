import Foundation

/// Finds repositories that Claude Code has worked in without reading any session.
///
/// Claude Code keeps one folder per working directory in `~/.claude/projects`,
/// named by replacing every non-alphanumeric UTF-16 unit of the path with `-`.
/// That encoding is lossy, so each name is decoded by matching it against real
/// directory names, one path component at a time. Only directory names are read;
/// transcripts inside those folders are never opened.
struct ClaudeProjectLocator {
    let projects: URL
    var maximumProjects = 2_000
    var maximumListings = 1_000

    /// Canonical repository roots: the checkout that owns `.claude/worktrees`, or
    /// the nearest enclosing Git checkout of a project folder.
    func repositoryRoots() -> [URL] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: projects.path) else { return [] }
        var decoder = Decoder(maximumListings: maximumListings)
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
        private var listings: [String: [(encoded: String, name: String)]] = [:]

        init(maximumListings: Int) { self.maximumListings = maximumListings }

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
                    if isDirectory(url) { return url }
                } else if remaining.hasPrefix(encodedChild + "-") {
                    let url = directory.appendingPathComponent(child, isDirectory: true)
                    guard isDirectory(url) else { continue }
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
