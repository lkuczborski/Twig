import Foundation

/// A folder whose direct changes can reveal new checkouts. `maximumDepth` bounds
/// how far below it an event still counts, so busy folders do not cause rescans.
public struct DiscoveryRoot: Sendable, Equatable {
    public let folder: URL
    public let maximumDepth: Int

    public init(folder: URL, maximumDepth: Int) {
        self.folder = folder
        self.maximumDepth = maximumDepth
    }
}

public struct WorktreeCatalogResult: Sendable {
    public let worktrees: [Worktree]
    public let warnings: [String]
    public let repositoryStatuses: [RepositoryRootStatus]
    /// Agent folders to watch in addition to the Codex root and discovered checkouts.
    public let discoveryRoots: [DiscoveryRoot]

    public init(worktrees: [Worktree], warnings: [String], repositoryStatuses: [RepositoryRootStatus],
                discoveryRoots: [DiscoveryRoot] = []) {
        self.worktrees = worktrees
        self.warnings = warnings
        self.repositoryStatuses = repositoryStatuses
        self.discoveryRoots = discoveryRoots
    }
}

/// Combines independent discovery sources using canonical checkout identities.
///
/// Sources, in order: Codex, other agent folders (Grok Build, Devin Desktop,
/// Antigravity, Conductor, T3 Code, OpenCode), Claude Code's per-repository `.claude/worktrees`, explicitly added
/// repositories, and finally every other linked worktree registered with a
/// repository found by the earlier sources. Each checkout is labelled by where it
/// lives, so the same checkout reached twice keeps one identity and one source.
public struct WorktreeCatalog: Sendable {
    public init() {}

    public func discover(codexHome: URL, repositoryRoots: [URL] = [],
                         options: WorktreeDiscoveryOptions = .codexOnly) -> WorktreeCatalogResult {
        let enabled = options.enabledSources
        let home = (options.homeDirectory ?? FileManager.default.homeDirectoryForCurrentUser)
            .standardizedFileURL.resolvingSymlinksInPath()
        let locations = WorktreeLocations(home: home, codexHome: codexHome, claudeConfiguration: options.claudeConfiguration,
                                          t3Home: options.t3Home, dataHome: options.dataHome)
        let discoverer = WorktreeDiscoverer()
        var found: [String: Worktree] = [:]
        var warnings: [String] = []
        var discoveryRoots: [DiscoveryRoot] = []
        /// Shared metadata of repositories whose registrations should also be listed.
        var knownRepositories: [URL] = []

        func add(_ worktrees: [Worktree], as source: WorktreeSource) {
            for worktree in worktrees where found[worktree.id] == nil {
                found[worktree.id] = worktree.with(source: source)
            }
        }

        if enabled.contains(.codex) {
            let automatic = discoverer.discover(in: codexHome)
            add(automatic.worktrees, as: .codex)
            warnings += automatic.warnings
        }

        for (source, root) in locations.layoutRoots where enabled.contains(source) && !Task.isCancelled {
            let canonical = root.standardizedFileURL.resolvingSymlinksInPath()
            add(discoverer.discoverCheckouts(in: canonical, reportingWarnings: false).worktrees, as: source)
            // Watch an agent's folder only once the agent exists; never fall back to home.
            if FileManager.default.fileExists(atPath: canonical.deletingLastPathComponent().path) {
                discoveryRoots.append(DiscoveryRoot(folder: canonical, maximumDepth: 1))
            }
        }

        if enabled.contains(.claudeCode) || enabled.contains(.git), !Task.isCancelled {
            let projects = locations.claudeProjects.standardizedFileURL.resolvingSymlinksInPath()
            let claude = ClaudeProjectLocator(projects: projects, home: locations.home).cachedRepositoryRoots()
            let repositories = claude.roots
            if claude.skipped > 0 {
                warnings.append("\(claude.skipped) of the oldest Claude Code projects were not checked for worktrees. Add their repositories in Settings to include them.")
            }
            if FileManager.default.fileExists(atPath: projects.deletingLastPathComponent().path) {
                discoveryRoots.append(DiscoveryRoot(folder: projects, maximumDepth: 0))
            }
            for repository in repositories where !Task.isCancelled {
                if enabled.contains(.claudeCode) {
                    let worktrees = repository.appendingPathComponent(".claude/worktrees", isDirectory: true)
                    if FileManager.default.fileExists(atPath: worktrees.path) {
                        add(discoverer.discoverCheckouts(in: worktrees, reportingWarnings: false).worktrees, as: .claudeCode)
                        discoveryRoots.append(DiscoveryRoot(folder: worktrees, maximumDepth: 0))
                    }
                }
                if let common = discoverer.commonGitDirectory(ofCheckout: repository) { knownRepositories.append(common) }
            }
        }

        var statuses: [RepositoryRootStatus] = []
        var seenRoots: Set<String> = []
        var explicitlyListed: Set<String> = []
        for root in repositoryRoots {
            if Task.isCancelled { break }
            guard seenRoots.insert(WorktreePath.key(for: root)).inserted else { continue }
            let result = RepositoryDiscoverer().discover(at: root)
            // An explicit repository wins: it lists the main checkout too.
            for worktree in result.worktrees { found[worktree.id] = worktree }
            warnings += result.warnings
            statuses.append(result.status)
            if let common = result.status.commonGitDirectory { explicitlyListed.insert(common.path) }
        }

        if enabled.contains(.git), !Task.isCancelled {
            knownRepositories += found.values.compactMap(\.commonGitDirectory)
            var visited = explicitlyListed
            for common in knownRepositories {
                let canonical = common.standardizedFileURL.resolvingSymlinksInPath()
                guard visited.insert(canonical.path).inserted, !Task.isCancelled else { continue }
                // Registrations are best-effort here: an explicit repository reports its own problems.
                guard let registry = try? RepositoryDiscoverer().registeredWorktrees(commonGitDirectory: canonical) else { continue }
                add(registry.worktrees, as: .git)
            }
        }

        let worktrees = found.values.compactMap { worktree -> Worktree? in
            let source = locations.source(for: worktree.folder, fallback: worktree.source)
            // An explicit repository keeps every checkout and its own name, labelled by location.
            if worktree.source == .repository { return worktree.with(source: source) }
            // A disabled agent stays hidden even when reached through its repository.
            guard enabled.contains(source) else { return nil }
            // Codex's own folders already name the repository; a chat's worktree is named like any other.
            if worktree.source == .codex { return worktree.with(source: source) }
            let name = RepositoryIdentity.displayName(commonGitDirectory: worktree.commonGitDirectory,
                                                      fallback: worktree.repositoryName)
            return worktree.with(repositoryName: name, source: source)
        }.sorted { $0.lastActivity == $1.lastActivity ? $0.id < $1.id : $0.lastActivity > $1.lastActivity }
        return WorktreeCatalogResult(worktrees: worktrees, warnings: warnings, repositoryStatuses: statuses,
                                     discoveryRoots: discoveryRoots)
    }
}
