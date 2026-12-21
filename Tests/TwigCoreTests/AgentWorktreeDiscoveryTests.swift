import Foundation
import Testing
@testable import TwigCore

struct AgentWorktreeDiscoveryTests {
    @Test func claudeProjectNamesDecodeAgainstRealFoldersIncludingDashesDotsAndCollisions() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let dashed = home.root.appendingPathComponent("Dev/my-app.v2/packages")
        let underscored = home.root.appendingPathComponent("Dev/my_app.v2/packages/inner")
        try FileManager.default.createDirectory(at: dashed, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: underscored, withIntermediateDirectories: true)
        var decoder = ClaudeProjectLocator.Decoder(maximumListings: 100)
        // Both folders encode alike; only the underscored one has `inner`, so backtracking must find it.
        #expect(decoder.decode(ClaudeProjectLocator.encode(underscored.path))?.path == underscored.path)
        #expect(decoder.decode(ClaudeProjectLocator.encode(dashed.path))?.path == dashed.path)
        #expect(decoder.decode(ClaudeProjectLocator.encode(home.root.appendingPathComponent("Dev/missing").path)) == nil)
        #expect(ClaudeProjectLocator.encode("/Users/a b/.claude/x_y") == "-Users-a-b--claude-x-y")
    }

    @Test func decodedClaudeRepositoriesAreReusedUntilAProjectFolderChanges() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let first = try home.repository("Dev/First")
        try home.claudeProject(for: first)
        let locator = ClaudeProjectLocator(projects: home.root.appendingPathComponent(".claude/projects"), home: home.root)
        let cache = RepositoryRootCache()
        let now = Date()
        #expect(locator.cachedRepositoryRoots(in: cache, now: now).roots.map(\.lastPathComponent) == ["First"])
        // Removing the repository alone does not change the projects folder: the answer is reused.
        try FileManager.default.removeItem(at: first)
        #expect(locator.cachedRepositoryRoots(in: cache, now: now).roots.map(\.lastPathComponent) == ["First"])
        // Until it is too old,
        #expect(locator.cachedRepositoryRoots(in: cache, now: now.addingTimeInterval(301)).roots.isEmpty)
        // or a project folder is added.
        let second = try home.repository("Dev/Second")
        try home.claudeProject(for: second)
        #expect(locator.cachedRepositoryRoots(in: cache, now: now.addingTimeInterval(301)).roots.map(\.lastPathComponent) == ["Second"])
    }

    @Test func recentClaudeProjectsAreDecodedFirstAndLimitsAreReported() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let old = try home.repository("Dev/Aardvark")
        let recent = try home.repository("Dev/Zebra")
        try home.claudeProject(for: old)
        try home.claudeProject(for: recent)
        let projects = home.root.appendingPathComponent(".claude/projects")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86_400)],
                                              ofItemAtPath: projects.appendingPathComponent(ClaudeProjectLocator.encode(old.path)).path)
        var locator = ClaudeProjectLocator(projects: projects, home: home.root)
        locator.maximumProjects = 1
        let result = locator.repositoryRoots()
        // Alphabetical order would have kept Aardvark; the recently used project wins.
        #expect(result.roots.map(\.lastPathComponent) == ["Zebra"])
        #expect(result.skipped == 1)
        locator.maximumProjects = 10
        locator.maximumListingsPerProject = 1
        #expect(locator.repositoryRoots().skipped == 2)
    }

    @Test func claudeProjectDecodingNeverEntersPrivacyGuardedOrNetworkFolders() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let guarded = home.root.appendingPathComponent("Documents/Shop")
        let open = home.root.appendingPathComponent("Developer/Shop")
        try FileManager.default.createDirectory(at: guarded, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: open, withIntermediateDirectories: true)
        var decoder = ClaudeProjectLocator.Decoder(maximumListings: 100,
                                                   avoiding: ClaudeProjectLocator.avoidedFolders(home: home.root))
        #expect(decoder.decode(ClaudeProjectLocator.encode(guarded.path)) == nil)
        #expect(decoder.decode(ClaudeProjectLocator.encode(open.path))?.path == open.path)
        #expect(decoder.isAvoided(URL(fileURLWithPath: "/Volumes/Share/repo")))
        #expect(!decoder.isAvoided(URL(fileURLWithPath: "/VolumesX")))
    }

    @Test func claudeCodeWorktreesAreFoundThroughProjectFoldersAndNamedByRepository() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let repository = try home.repository("Projects/Shop-App")
        let worktree = repository.appendingPathComponent(".claude/worktrees/brave-otter")
        try home.git(repository, ["worktree", "add", "-b", "claude/brave-otter", worktree.path])
        // Claude Code records the session folder; a project inside the worktree also counts.
        try home.claudeProject(for: worktree)
        let result = home.discover()
        let found = try #require(result.worktrees.first { $0.folder.lastPathComponent == "brave-otter" })
        #expect(found.source == .claudeCode)
        #expect(found.repositoryName == "Shop-App")
        #expect(found.branch == "claude/brave-otter")
        #expect(found.isLinked)
        // The main checkout is not an agent worktree and is not listed automatically.
        #expect(!result.worktrees.contains { $0.folder.lastPathComponent == "Shop-App" })
        #expect(result.discoveryRoots.contains { $0.folder.lastPathComponent == "projects" && $0.maximumDepth == 0 })
    }

    @Test func layoutRootsOfOtherAgentsAreDiscoveredAndLabelled() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let repository = try home.repository("Code/Engine")
        let grok = home.root.appendingPathComponent(".grok/worktrees/Engine/x7a1")
        let grokDesktop = home.root.appendingPathComponent(".grok/build-desktop/worktrees/Engine/3a8f4d")
        // Worktrees made before the rename from Cursor stay where they were.
        let cursor = home.root.appendingPathComponent(".cursor/worktrees/Engine/b2c3")
        let devin = home.root.appendingPathComponent(".windsurf/worktrees/Engine/quiet-river")
        let antigravity = home.root.appendingPathComponent(".gemini/antigravity/worktrees/Engine/feature")
        let conductor = home.root.appendingPathComponent("conductor/workspaces/Engine/lisbon")
        let t3 = home.root.appendingPathComponent(".t3/worktrees/Engine/t3code-1a2b")
        let openCode = home.root.appendingPathComponent(".local/share/opencode/worktree/a1b2c3/brave-comet")
        for (index, folder) in [grok, grokDesktop, cursor, devin, antigravity, conductor, t3, openCode].enumerated() {
            try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try home.git(repository, ["worktree", "add", "-b", "agent-\(index)", folder.path])
        }
        let result = home.discover()
        func source(_ folder: URL) -> WorktreeSource? {
            result.worktrees.first { $0.id == folder.resolvingSymlinksInPath().path }?.source
        }
        #expect(source(grok) == .grokBuild)
        #expect(source(grokDesktop) == .grokBuild)
        #expect(source(cursor) == .grokBuild)
        #expect(source(devin) == .devin)
        #expect(source(antigravity) == .antigravity)
        #expect(source(conductor) == .conductor)
        #expect(source(t3) == .t3Code)
        #expect(source(openCode) == .openCode)
        #expect(result.worktrees.allSatisfy { $0.repositoryName == "Engine" })
    }

    @Test func worktreesInCodexChatFoldersAreLabelledButNeverSearchedFor() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let repository = try home.repository("Code/Notes")
        let chat = home.root.appendingPathComponent("Documents/Codex/2026-08-19/make/work/audit")
        try FileManager.default.createDirectory(at: chat.deletingLastPathComponent(), withIntermediateDirectories: true)
        try home.git(repository, ["worktree", "add", "-b", "codex/audit", chat.path])
        // Nothing else leads to the repository, and Documents is not searched or watched.
        let alone = home.discover()
        #expect(alone.worktrees.isEmpty)
        #expect(!alone.discoveryRoots.contains { $0.folder.path.contains("/Documents") })

        let managed = home.root.appendingPathComponent(".codex/worktrees/1a2b/Notes")
        try FileManager.default.createDirectory(at: managed.deletingLastPathComponent(), withIntermediateDirectories: true)
        try home.git(repository, ["worktree", "add", "-b", "codex/managed", managed.path])
        let result = home.discover()
        let found = try #require(result.worktrees.first { $0.branch == "codex/audit" })
        #expect(found.source == .codex)
        #expect(found.repositoryName == "Notes")
        #expect(!result.discoveryRoots.contains { $0.folder.path.contains("/Documents") })
        #expect(home.discover(disabled: [.codex]).worktrees.isEmpty)
    }

    @Test func otherLinkedWorktreesOfKnownRepositoriesAreIncludedUnlessSwitchedOff() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let repository = try home.repository("Code/Tools")
        let cursor = home.root.appendingPathComponent(".cursor/worktrees/Tools/a1")
        try FileManager.default.createDirectory(at: cursor.deletingLastPathComponent(), withIntermediateDirectories: true)
        try home.git(repository, ["worktree", "add", "-b", "cursor", cursor.path])
        let manual = home.root.appendingPathComponent("Code/Tools-hotfix")
        try home.git(repository, ["worktree", "add", "-b", "hotfix", manual.path])

        let all = home.discover()
        #expect(all.worktrees.first { $0.branch == "hotfix" }?.source == .git)
        #expect(home.discover(disabled: [.git]).worktrees.map(\.branch) == ["cursor"])
        // A disabled agent stays hidden even though its repository is known through another source.
        #expect(home.discover(disabled: [.grokBuild]).worktrees.isEmpty)
    }

    @Test func defaultOptionsNeverReadAgentFoldersOutsideCodex() throws {
        let home = try AgentHome()
        defer { home.remove() }
        let repository = try home.repository("Code/Private")
        let cursor = home.root.appendingPathComponent(".cursor/worktrees/Private/a1")
        try FileManager.default.createDirectory(at: cursor.deletingLastPathComponent(), withIntermediateDirectories: true)
        try home.git(repository, ["worktree", "add", "-b", "cursor", cursor.path])
        let result = WorktreeCatalog().discover(codexHome: home.root.appendingPathComponent(".codex"))
        #expect(result.worktrees.isEmpty)
        #expect(result.discoveryRoots.isEmpty)
    }

    @Test func environmentOverridesMoveT3CodeOpenCodeAndClaudeFolders() {
        let options = WorktreeDiscoveryOptions.automatic(
            home: URL(fileURLWithPath: "/Users/a"),
            environment: ["T3CODE_HOME": "/data/t3", "XDG_DATA_HOME": "/data/xdg", "CLAUDE_CONFIG_DIR": "relative/ignored"])
        let locations = options.locations(codexHome: URL(fileURLWithPath: "/Users/a/.codex"))
        #expect(locations.roots(for: .t3Code).map(\.path) == ["/data/t3/worktrees"])
        #expect(locations.roots(for: .openCode).map(\.path) == ["/data/xdg/opencode/worktree"])
        #expect(locations.roots(for: .grokBuild).map(\.path) == ["/Users/a/.grok/build-desktop/worktrees", "/Users/a/.grok/worktrees",
                                                                 "/Users/a/.cursor/worktrees"])
        #expect(locations.claudeConfiguration.path == "/Users/a/.claude")
        #expect(locations.source(for: URL(fileURLWithPath: "/data/t3/worktrees/App/b"), fallback: .git) == .t3Code)
    }

    @Test func everyAgentHasABundledIcon() {
        let icons = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/SourceIcons").standardizedFileURL
        for source in WorktreeSource.allCases where source.badge != nil {
            #expect(FileManager.default.fileExists(atPath: icons.appendingPathComponent("\(source.rawValue).png").path),
                    "Missing Resources/SourceIcons/\(source.rawValue).png")
        }
    }

    @Test func locationsClassifyByFolderOnly() {
        let locations = WorktreeLocations(home: URL(fileURLWithPath: "/Users/a"), codexHome: URL(fileURLWithPath: "/Users/a/.codex"))
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/.codex/worktrees/1/App"), fallback: .git) == .codex)
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/dev/App/.claude/worktrees/x"), fallback: .git) == .claudeCode)
        // A checkout nested inside a Claude Code worktree belongs to whatever made it.
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/dev/App/.claude/worktrees/x/demo/Site"), fallback: .git) == .git)
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/Documents/Codex/2026-08-19/make/App"), fallback: .git) == .codex)
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/Documents/Codex/2026-08-19/App/.claude/worktrees/x"), fallback: .git) == .claudeCode)
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/Documents/CodexNotes/App"), fallback: .git) == .git)
        #expect(locations.source(for: URL(fileURLWithPath: "/Users/a/.cursor/worktrees-old/x"), fallback: .git) == .git)
        #expect(WorktreeLocations.claudeWorktreeRepository(for: URL(fileURLWithPath: "/r/App/.claude/worktrees/x/sub"))?.path == "/r/App")
        #expect(RepositoryIdentity.displayName(commonGitDirectory: URL(fileURLWithPath: "/r/App/.git"), fallback: "x") == "App")
        #expect(RepositoryIdentity.displayName(commonGitDirectory: URL(fileURLWithPath: "/r/Bare.git"), fallback: "x") == "Bare")
    }
}

/// A disposable home folder with real Git repositories and agent layouts.
struct AgentHome {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("twig-agents-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func discover(disabled: Set<WorktreeSource> = []) -> WorktreeCatalogResult {
        WorktreeCatalog().discover(codexHome: root.appendingPathComponent(".codex"),
                                   options: .automatic(home: root, disabled: disabled))
    }

    /// A repository with one commit on `main`.
    func repository(_ relative: String) throws -> URL {
        let folder = root.appendingPathComponent(relative, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try git(folder, ["init", "-b", "main"])
        try Data("base\n".utf8).write(to: folder.appendingPathComponent("README"))
        try git(folder, ["add", "."])
        try git(folder, ["commit", "-m", "Initial"])
        return folder
    }

    /// Creates the folder Claude Code keeps for a working directory. No transcript is written.
    func claudeProject(for folder: URL) throws {
        let name = ClaudeProjectLocator.encode(folder.path)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".claude/projects/\(name)"),
                                                withIntermediateDirectories: true)
    }

    @discardableResult
    func git(_ folder: URL, _ arguments: [String], expected: Int32 = 0) throws -> String {
        try runGit(in: folder, arguments, expected: expected)
    }
}

@discardableResult
func runGit(in folder: URL, _ arguments: [String], expected: Int32 = 0) throws -> String {
    var environment = GitStatusReader.environment(ProcessInfo.processInfo.environment)
    environment["GIT_CONFIG_SYSTEM"] = "/dev/null"
    environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
    environment["GIT_AUTHOR_NAME"] = "Twig Test"
    environment["GIT_AUTHOR_EMAIL"] = "twig-test@example.invalid"
    environment["GIT_COMMITTER_NAME"] = "Twig Test"
    environment["GIT_COMMITTER_EMAIL"] = "twig-test@example.invalid"
    guard let result = BoundedGitProcess.run(arguments: ["-C", folder.path] + arguments, environment: environment,
                                             deadline: .now.advanced(by: .seconds(10)), maximumOutputBytes: 1_048_576,
                                             capturesStandardError: true),
          result.exitCode == expected else { throw AgentFixtureError.git(arguments) }
    return String(decoding: result.data, as: UTF8.self)
}

enum AgentFixtureError: Error {
    case git([String])
}
