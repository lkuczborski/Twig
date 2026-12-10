import Foundation

/// A repository preference belongs to its shared Git metadata, not its display name.
public enum RepositoryIdentity {
    public static func key(for worktree: Worktree) -> String {
        WorktreePath.key(for: worktree.commonGitDirectory ?? worktree.gitDirectory ?? worktree.folder)
    }

    /// A readable repository name from shared Git metadata: `<name>/.git` or `<name>.git`.
    /// Agent checkouts often live in randomly named folders, so their folder name is not used.
    public static func displayName(commonGitDirectory: URL?, fallback: String) -> String {
        guard let common = commonGitDirectory?.standardizedFileURL else { return fallback }
        let name = common.lastPathComponent
        if name == ".git" { return common.deletingLastPathComponent().lastPathComponent }
        if name.hasSuffix(".git"), name.count > 4 { return String(name.dropLast(4)) }
        return name.isEmpty ? fallback : name
    }
}
