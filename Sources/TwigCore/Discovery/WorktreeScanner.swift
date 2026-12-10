import Foundation

public struct ScannedWorktree: Identifiable, Sendable {
    public let worktree: Worktree
    public let detection: ProjectDetection
    public var id: String { worktree.id }
}

public struct ScanSnapshot: Sendable {
    public let items: [ScannedWorktree]
    public let warnings: [String]
    /// Useful for verifying that a metadata-only refresh reuses project inference.
    public let detectionsPerformed: Int
    public let repositoryStatuses: [RepositoryRootStatus]
    public let discoveryRoots: [DiscoveryRoot]
}

/// Serializes filesystem work and retains project detection until its checkout changes.
public actor WorktreeScanner {
    private var cachedHome: URL?
    private var detections: [String: ProjectDetection] = [:]

    public init() {}

    /// nil invalidation forces project detection; an empty set refreshes Git/activity only.
    /// Detection for new or invalidated checkouts runs concurrently.
    public func scan(codexHome: URL, invalidatedWorktrees: Set<String>? = nil, repositoryRoots: [URL] = [],
                     options: WorktreeDiscoveryOptions = .codexOnly) -> ScanSnapshot {
        let home = codexHome.standardizedFileURL.resolvingSymlinksInPath()
        if home != cachedHome { detections.removeAll(); cachedHome = home }
        let result = WorktreeCatalog().discover(codexHome: home, repositoryRoots: repositoryRoots, options: options)
        let stale = Task.isCancelled ? [] : result.worktrees.filter { worktree in
            guard detections[worktree.id] != nil, let invalidatedWorktrees else { return true }
            return invalidatedWorktrees.contains(worktree.id)
        }
        let fresh = Parallel.map(stale.map(\.folder)) { ProjectDetector().detect(at: $0) }
        for (worktree, detection) in zip(stale, fresh) { detections[worktree.id] = detection }
        let items = result.worktrees.compactMap { worktree in
            detections[worktree.id].map { ScannedWorktree(worktree: worktree, detection: $0) }
        }
        let activeIDs = Set(result.worktrees.map(\.id))
        detections = detections.filter { activeIDs.contains($0.key) }
        return ScanSnapshot(items: items, warnings: result.warnings, detectionsPerformed: fresh.count,
                            repositoryStatuses: result.repositoryStatuses, discoveryRoots: result.discoveryRoots)
    }
}
