import TwigCore

/// Which worktrees the menu lists.
enum WorktreeListFilter: Equatable, Sendable {
    case all
    /// Clean linked worktrees whose work is already in an integration branch.
    case merged
}

/// A confirmed or pending removal of one or more linked worktrees.
struct WorktreeDeletion: Equatable {
    let ids: [String]
    /// A short description such as a worktree's name or "3 merged worktrees".
    let subject: String
    /// Branch names kept in their repositories, shown in the confirmation.
    let branches: [String]
    var isRunning = false
}

/// Why a worktree can or cannot be removed without losing work.
enum DeletionEligibility: Equatable {
    case safe(mergedInto: String)
    case checking
    case mainCheckout
    case locked
    case unavailable
    case hasChanges
    case notMerged

    var isSafe: Bool { if case .safe = self { true } else { false } }

    var explanation: String {
        switch self {
        case .safe(let base): "Merged into \(base) with no local changes. Safe to delete; its branch is kept."
        case .checking: "Checking whether this worktree is merged…"
        case .mainCheckout: "This is a repository’s main checkout, so Twig won’t delete it."
        case .locked: "This worktree is locked in Git, so Twig won’t delete it."
        case .unavailable: "Git status is unavailable, so Twig can’t confirm this worktree is safe to delete."
        case .hasChanges: "This worktree has local changes. Commit or discard them before deleting it."
        case .notMerged: "Its commits aren’t in main or master yet, so Twig won’t offer to delete it."
        }
    }

    init(worktree: Worktree, status: GitStatusResult?) {
        guard worktree.isLinked else { self = .mainCheckout; return }
        guard !worktree.isLocked else { self = .locked; return }
        switch status {
        case nil: self = .checking
        case .unavailable: self = .unavailable
        case .available(let status):
            if !status.isClean { self = .hasChanges }
            else if let base = status.mergedInto { self = .safe(mergedInto: base) }
            else { self = .notMerged }
        }
    }
}
