import Foundation

/// An existing local checkout: a Codex or other agent worktree, or a checkout of an added repository.
public struct Worktree: Identifiable, Hashable, Sendable {
    /// The canonical checkout path. Stable across branch changes.
    public let id: String
    public let folder: URL
    public let repositoryName: String
    /// The current Git branch, or nil for a detached HEAD.
    public let branch: String?
    public let headRevision: String?
    /// The latest observed filesystem or Git activity, not a Codex chat timestamp.
    public let lastActivity: Date
    /// Linked worktree Git metadata lives outside the checkout and must also be watched.
    public let gitDirectory: URL?
    public let commonGitDirectory: URL?
    /// The tool that most likely created this checkout, inferred from its location.
    public let source: WorktreeSource
    /// Git refuses to remove a locked linked worktree without a double force.
    public let isLocked: Bool

    /// A linked worktree has its own administrative directory inside the shared
    /// repository. Only linked worktrees can be removed; a main checkout cannot.
    public var isLinked: Bool {
        guard let gitDirectory, let commonGitDirectory else { return false }
        return gitDirectory.standardizedFileURL.path != commonGitDirectory.standardizedFileURL.path
            && gitDirectory.deletingLastPathComponent().lastPathComponent == "worktrees"
    }

    public init(
        id: String,
        folder: URL,
        repositoryName: String,
        branch: String?,
        headRevision: String?,
        lastActivity: Date,
        gitDirectory: URL? = nil,
        commonGitDirectory: URL? = nil,
        source: WorktreeSource = .codex,
        isLocked: Bool = false
    ) {
        self.id = id
        self.folder = folder
        self.repositoryName = repositoryName
        self.branch = branch
        self.headRevision = headRevision
        self.lastActivity = lastActivity
        self.gitDirectory = gitDirectory
        self.commonGitDirectory = commonGitDirectory
        self.source = source
        self.isLocked = isLocked
    }

    /// The same checkout with a different presentation name or source.
    public func with(repositoryName: String? = nil, source: WorktreeSource? = nil) -> Worktree {
        Worktree(id: id, folder: folder, repositoryName: repositoryName ?? self.repositoryName, branch: branch,
                 headRevision: headRevision, lastActivity: lastActivity, gitDirectory: gitDirectory,
                 commonGitDirectory: commonGitDirectory, source: source ?? self.source, isLocked: isLocked)
    }
}

public struct WorktreeDiscoveryResult: Sendable {
    public let worktrees: [Worktree]
    public let warnings: [String]

    public init(worktrees: [Worktree], warnings: [String]) {
        self.worktrees = worktrees
        self.warnings = warnings
    }
}
