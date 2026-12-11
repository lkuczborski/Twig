import Foundation
import Testing
@testable import TwigCore

struct WorktreeCleanupTests {
    @Test func fastForwardedBranchIsMergedButFreshWorktreeIsNot() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let fresh = try fixture.worktree("fresh")
        let done = try fixture.worktree("done")
        try fixture.commit(in: done, file: "feature")
        try runGit(in: fixture.main, ["merge", "--ff-only", "done"])
        #expect(try fixture.status(done).mergedInto == "main")
        // Never committed: an ancestor of main, but there is no work of its own.
        #expect(try fixture.status(fresh).mergedInto == nil)
    }

    @Test func mergeCommitAndSquashMergesAreRecognised() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let merged = try fixture.worktree("merged")
        try fixture.commit(in: merged, file: "merged")
        let squashed = try fixture.worktree("squashed")
        try fixture.commit(in: squashed, file: "one")
        try fixture.commit(in: squashed, file: "two")
        try fixture.commit(in: fixture.main, file: "unrelated")
        try runGit(in: fixture.main, ["merge", "--no-ff", "-m", "Merge", "merged"])
        try runGit(in: fixture.main, ["merge", "--squash", "squashed"])
        try runGit(in: fixture.main, ["commit", "-m", "Squash"])
        #expect(try fixture.status(merged).mergedInto == "main")
        #expect(try fixture.status(squashed).mergedInto == "main")
    }

    @Test func gitLookupIsUsableAndACancelledLookupIsNotKept() async {
        #expect(FileManager.default.isExecutableFile(atPath: GitExecutable.path))
        let task = Task { () -> String? in
            withUnsafeCurrentTask { $0?.cancel() }
            return GitExecutable.resolve()
        }
        #expect(await task.value == nil)
    }

    @Test func pathsThatAreNotUTF8StopTheSquashCheck() {
        #expect(GitStatusReader.literalPaths(Data("a.txt\0dir/b é.txt\0".utf8)) == ["a.txt", "dir/b é.txt"])
        // A Latin-1 file name: decoding it lossily would compare nothing and report "merged".
        #expect(GitStatusReader.literalPaths(Data([0x61, 0, 0x63, 0x61, 0x66, 0xE9, 0])) == nil)
    }

    @Test func unmergedDirtyAndIntegrationCheckoutsAreNotMerged() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let open = try fixture.worktree("open")
        try fixture.commit(in: open, file: "open")
        #expect(try fixture.status(open).mergedInto == nil)

        let dirty = try fixture.worktree("dirty")
        try fixture.commit(in: dirty, file: "dirty")
        try runGit(in: fixture.main, ["merge", "--ff-only", "dirty"])
        try Data("scratch".utf8).write(to: dirty.appendingPathComponent("untracked"))
        let status = try fixture.status(dirty)
        #expect(!status.isClean)
        #expect(status.mergedInto == nil)
        // The integration branch itself is never "merged into" itself or its remote copy.
        try runGit(in: fixture.main, ["update-ref", "refs/remotes/origin/main", "HEAD"])
        #expect(try fixture.status(fixture.main).mergedInto == nil)
        // A main checkout on a merged feature branch gets no verdict: it can never be removed.
        try runGit(in: fixture.main, ["checkout", "-q", "-b", "feature"])
        try fixture.commit(in: fixture.main, file: "feature")
        try runGit(in: fixture.main, ["update-ref", "refs/remotes/origin/main", "HEAD"])
        guard case .available(let main) = GitStatusReader(timeout: 10).read(at: fixture.main, checksMerge: false) else {
            Issue.record("status unavailable"); return
        }
        #expect(main.isClean && main.mergedInto == nil)
    }

    @Test func remoteDefaultBranchCountsWhenNoLocalMainExists() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let branch = try fixture.worktree("feature")
        try fixture.commit(in: branch, file: "feature")
        try runGit(in: fixture.main, ["update-ref", "refs/remotes/origin/trunk", "feature"])
        try runGit(in: fixture.main, ["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/trunk"])
        #expect(try fixture.status(branch).mergedInto == "origin/trunk")
    }

    @Test func removerDeletesMergedWorktreeAndKeepsItsBranch() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let group = fixture.root.appendingPathComponent("agent/worktrees/abcd")
        let folder = group.appendingPathComponent("App")
        try FileManager.default.createDirectory(at: group, withIntermediateDirectories: true)
        try runGit(in: fixture.main, ["worktree", "add", "-b", "shipped", folder.path])
        try fixture.commit(in: folder, file: "shipped")
        try runGit(in: fixture.main, ["merge", "--ff-only", "shipped"])
        try Data("ignored output".utf8).write(to: folder.appendingPathComponent("build.log"))
        try Data("*.log\n".utf8).write(to: fixture.main.appendingPathComponent(".git/info/exclude"))

        let worktree = try WorktreeDiscoverer().inspect(folder)
        let remover = WorktreeRemover()
        try remover.remove(worktree)
        remover.removeEmptyGroup(of: worktree.folder, within: [fixture.root.appendingPathComponent("agent/worktrees")])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!FileManager.default.fileExists(atPath: group.path))
        #expect(try runGit(in: fixture.main, ["branch", "--list", "shipped"]).contains("shipped"))
        #expect(!(try runGit(in: fixture.main, ["worktree", "list", "--porcelain"]).contains(folder.lastPathComponent + "\n")))
    }

    @Test func removerRefusesMainCheckoutsLockedAndDirtyWorktrees() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let main = try WorktreeDiscoverer().inspect(fixture.main)
        #expect(throws: WorktreeRemovalError.notLinked) { try WorktreeRemover().remove(main) }

        let locked = try fixture.worktree("locked")
        try runGit(in: fixture.main, ["worktree", "lock", locked.path])
        let lockedWorktree = try WorktreeDiscoverer().inspect(locked)
        #expect(lockedWorktree.isLocked)
        #expect(throws: WorktreeRemovalError.locked) { try WorktreeRemover().remove(lockedWorktree) }

        let dirty = try fixture.worktree("dirty")
        try Data("keep me".utf8).write(to: dirty.appendingPathComponent("notes.txt"))
        #expect(throws: WorktreeRemovalError.self) { try WorktreeRemover().remove(try WorktreeDiscoverer().inspect(dirty)) }
        #expect(FileManager.default.fileExists(atPath: dirty.appendingPathComponent("notes.txt").path))
    }

    @Test func emptyGroupRemovalNeverTouchesNonEmptyOrUnrelatedFolders() throws {
        let fixture = try CleanupFixture()
        defer { fixture.remove() }
        let root = fixture.root.appendingPathComponent("agent")
        let busy = root.appendingPathComponent("busy/gone")
        try FileManager.default.createDirectory(at: busy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("busy/other"))
        WorktreeRemover().removeEmptyGroup(of: busy, within: [root])
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("busy/other").path))
        let outside = fixture.root.appendingPathComponent("elsewhere/empty/gone")
        try FileManager.default.createDirectory(at: outside.deletingLastPathComponent(), withIntermediateDirectories: true)
        WorktreeRemover().removeEmptyGroup(of: outside, within: [root])
        #expect(FileManager.default.fileExists(atPath: outside.deletingLastPathComponent().path))
    }
}

private struct CleanupFixture {
    let root: URL
    let main: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("twig-cleanup-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        main = root.appendingPathComponent("Repo", isDirectory: true)
        try FileManager.default.createDirectory(at: main, withIntermediateDirectories: true)
        try runGit(in: main, ["init", "-b", "main"])
        try commit(in: main, file: "README")
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func worktree(_ name: String) throws -> URL {
        let folder = root.appendingPathComponent("worktrees/\(name)", isDirectory: true)
        try runGit(in: main, ["worktree", "add", "-b", name, folder.path])
        return folder
    }

    func commit(in folder: URL, file: String) throws {
        try Data("\(file)\n".utf8).write(to: folder.appendingPathComponent(file))
        try runGit(in: folder, ["add", file])
        try runGit(in: folder, ["commit", "-m", "Add \(file)"])
    }

    func status(_ folder: URL) throws -> GitWorktreeStatus {
        guard case .available(let status) = GitStatusReader(timeout: 10).read(at: folder) else {
            throw AgentFixtureError.git(["status", folder.path])
        }
        return status
    }
}
