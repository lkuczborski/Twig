import Foundation

public enum WorktreeRemovalError: LocalizedError, Equatable {
    case notLinked, locked, missingMetadata, notSafe(String), gitFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notLinked: "This is a repository’s main checkout. Only linked worktrees can be deleted."
        case .locked: "This worktree is locked. Unlock it with Git before deleting it."
        case .missingMetadata: "Twig could not find this worktree’s Git metadata."
        case .notSafe(let reason): reason
        case .gitFailed(let message): message.isEmpty ? "Git could not remove this worktree." : message
        }
    }
}

/// Removes a linked worktree with Git's own safety checks.
///
/// Runs `git worktree remove` without `--force`, so Git refuses when the checkout
/// has modified or untracked files, is locked, or is a main checkout. The branch
/// and its commits stay in the repository. Ignored files inside the checkout,
/// such as build output, are deleted with it. Hooks, fsmonitor, and transports
/// are disabled. Call from a background task.
public struct WorktreeRemover: Sendable {
    public let timeout: TimeInterval

    public init(timeout: TimeInterval = 60) { self.timeout = timeout }

    public func remove(_ worktree: Worktree) throws {
        guard worktree.isLinked, let gitDirectory = worktree.gitDirectory,
              let common = worktree.commonGitDirectory else { throw WorktreeRemovalError.notLinked }
        guard !worktree.isLocked, !FileManager.default.fileExists(atPath: gitDirectory.appendingPathComponent("locked").path) else {
            throw WorktreeRemovalError.locked
        }
        guard FileManager.default.fileExists(atPath: common.path) else { throw WorktreeRemovalError.missingMetadata }
        let arguments = ["--no-pager", "--git-dir=\(common.path)",
                         "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
                         "-c", "protocol.allow=never",
                         "worktree", "remove", "--", worktree.folder.path]
        guard let result = BoundedGitProcess.run(
            arguments: arguments, environment: GitStatusReader.environment(ProcessInfo.processInfo.environment),
            deadline: ContinuousClock.now.advanced(by: .seconds(timeout)), maximumOutputBytes: 65_536,
            capturesStandardError: true
        ) else { throw WorktreeRemovalError.gitFailed("Git did not finish removing this worktree in time.") }
        guard result.exitCode == 0 else {
            let message = String(decoding: result.data, as: UTF8.self)
                .split(separator: "\n").first.map { $0.replacingOccurrences(of: "fatal: ", with: "") } ?? ""
            throw WorktreeRemovalError.gitFailed(message.trimmingCharacters(in: .whitespaces))
        }
    }

    /// Agent folders group checkouts as `<root>/<group>/<checkout>`. Once the last
    /// checkout is gone, remove the empty group folder too. `rmdir` never deletes
    /// anything that still has contents.
    public func removeEmptyGroup(of folder: URL, within roots: [URL]) {
        let parent = folder.deletingLastPathComponent().standardizedFileURL
        let grandparent = parent.deletingLastPathComponent().standardizedFileURL.path
        guard roots.contains(where: { $0.standardizedFileURL.resolvingSymlinksInPath().path == grandparent }) else { return }
        _ = rmdir(parent.path)
    }
}
