import Foundation

/// The tool that most likely created a checkout, inferred only from where it lives.
/// Persisted settings store the raw value, so cases must never be renamed.
public enum WorktreeSource: String, CaseIterable, Codable, Sendable, Comparable {
    case codex
    case claudeCode
    /// Formerly Cursor; renamed in November 2026.
    case grokBuild
    /// Devin Desktop, formerly Windsurf; renamed in June 2026.
    case devin
    case antigravity
    case conductor
    case t3Code
    case openCode
    /// A main checkout or linked worktree reached from a repository added in Settings.
    case repository
    /// Another linked worktree registered with a repository Twig already knows.
    case git

    public var displayName: String {
        switch self {
        case .codex: "Codex"
        case .claudeCode: "Claude Code"
        case .grokBuild: "Grok Build"
        case .devin: "Devin Desktop"
        case .antigravity: "Antigravity"
        case .conductor: "Conductor"
        case .t3Code: "T3 Code"
        case .openCode: "OpenCode"
        case .repository: "Your repositories"
        case .git: "Other linked worktrees"
        }
    }

    /// A short label for rows and search; nil when the source adds no information.
    public var badge: String? {
        switch self {
        case .repository, .git: nil
        default: displayName
        }
    }

    /// Sources that can be switched off in Settings. Explicit repositories are
    /// managed by adding or removing them instead.
    public static var automatic: [WorktreeSource] { allCases.filter { $0 != .repository } }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

/// Where agent tools keep their checkouts. These are local conventions, not
/// public APIs, so every location is optional and discovery tolerates absence.
public struct WorktreeLocations: Sendable, Equatable {
    public let home: URL
    public let codexWorktrees: URL
    public let claudeConfiguration: URL
    /// `T3CODE_HOME`, normally `~/.t3`.
    public let t3Home: URL
    /// `XDG_DATA_HOME`, normally `~/.local/share`; OpenCode keeps its data there.
    public let dataHome: URL

    public init(home: URL, codexHome: URL, claudeConfiguration: URL? = nil, t3Home: URL? = nil, dataHome: URL? = nil) {
        self.home = home.standardizedFileURL
        codexWorktrees = codexHome.appendingPathComponent("worktrees", isDirectory: true).standardizedFileURL
        self.claudeConfiguration = (claudeConfiguration ?? home.appendingPathComponent(".claude", isDirectory: true)).standardizedFileURL
        self.t3Home = (t3Home ?? home.appendingPathComponent(".t3", isDirectory: true)).standardizedFileURL
        self.dataHome = (dataHome ?? home.appendingPathComponent(".local/share", isDirectory: true)).standardizedFileURL
    }

    /// `~/.claude/projects` holds one directory per working directory, named by
    /// replacing every non-alphanumeric character of its path with `-`.
    public var claudeProjects: URL { claudeConfiguration.appendingPathComponent("projects", isDirectory: true) }

    /// Where the Codex app keeps a dated folder per chat; a chat can create worktrees in its own.
    /// Used only to label checkouts reached another way; the folder itself is never searched or
    /// watched. Reading a checkout registered there still makes macOS ask for access to Documents.
    /// Only the home folder is resolved, so classifying never touches Documents itself.
    private var codexChats: String { canonical(home) + "/Documents/Codex" }

    /// Roots laid out as `<root>/<repository or id>/<checkout>` or `<root>/<checkout>`.
    /// A source can have several roots, such as the folder it used before a rename.
    public var layoutRoots: [(source: WorktreeSource, root: URL)] {
        [
            (.grokBuild, home.appendingPathComponent(".grok/build-desktop/worktrees", isDirectory: true)),
            (.grokBuild, home.appendingPathComponent(".grok/worktrees", isDirectory: true)),
            (.grokBuild, home.appendingPathComponent(".cursor/worktrees", isDirectory: true)),
            (.devin, home.appendingPathComponent(".windsurf/worktrees", isDirectory: true)),
            (.antigravity, home.appendingPathComponent(".gemini/antigravity/worktrees", isDirectory: true)),
            (.conductor, home.appendingPathComponent("conductor/workspaces", isDirectory: true)),
            (.t3Code, t3Home.appendingPathComponent("worktrees", isDirectory: true)),
            (.openCode, dataHome.appendingPathComponent("opencode/worktree", isDirectory: true)),
        ]
    }

    public func roots(for source: WorktreeSource) -> [URL] {
        switch source {
        case .codex: [codexWorktrees]
        case .claudeCode: [claudeProjects]
        default: layoutRoots.filter { $0.source == source }.map(\.root)
        }
    }

    /// Classifies a canonical checkout path; `fallback` describes how it was reached otherwise.
    public func source(for folder: URL, fallback: WorktreeSource) -> WorktreeSource {
        let path = folder.standardizedFileURL.path
        if isWithin(path, root: canonical(codexWorktrees)) { return .codex }
        for (source, root) in layoutRoots where isWithin(path, root: canonical(root)) { return source }
        if Self.isClaudeWorktree(folder) { return .claudeCode }
        if isWithin(path, root: codexChats) { return .codex }
        return fallback
    }

    /// True only for the checkout `<repo>/.claude/worktrees/<name>` itself, not for
    /// anything nested deeper, such as a separate repository inside that worktree.
    static func isClaudeWorktree(_ folder: URL) -> Bool {
        let components = folder.standardizedFileURL.pathComponents
        return components.count >= 4 && components[components.count - 3] == ".claude"
            && components[components.count - 2] == "worktrees"
    }

    /// For `<repo>/.claude/worktrees/<name>[/…]`, returns `<repo>`.
    static func claudeWorktreeRepository(for folder: URL) -> URL? {
        let components = folder.standardizedFileURL.pathComponents
        guard components.count >= 4 else { return nil }
        for index in stride(from: components.count - 3, through: 1, by: -1)
        where components[index] == ".claude" && components[index + 1] == "worktrees" {
            return URL(fileURLWithPath: NSString.path(withComponents: Array(components[..<index])), isDirectory: true)
        }
        return nil
    }

    private func canonical(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    private func isWithin(_ path: String, root: String) -> Bool {
        path != root && path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }
}

/// Which automatic sources discovery consults. Tests and diagnostics default to
/// Codex only so they never read the person's real agent folders by accident.
public struct WorktreeDiscoveryOptions: Sendable {
    public var homeDirectory: URL?
    public var claudeConfiguration: URL?
    public var t3Home: URL?
    public var dataHome: URL?
    public var enabledSources: Set<WorktreeSource>

    public init(homeDirectory: URL? = nil, claudeConfiguration: URL? = nil, t3Home: URL? = nil, dataHome: URL? = nil,
                enabledSources: Set<WorktreeSource> = [.codex, .repository]) {
        self.homeDirectory = homeDirectory
        self.claudeConfiguration = claudeConfiguration
        self.t3Home = t3Home
        self.dataHome = dataHome
        self.enabledSources = enabledSources
    }

    /// Locations for `codexHome`, honoring this options' overrides.
    public func locations(codexHome: URL) -> WorktreeLocations {
        WorktreeLocations(home: homeDirectory ?? FileManager.default.homeDirectoryForCurrentUser, codexHome: codexHome,
                          claudeConfiguration: claudeConfiguration, t3Home: t3Home, dataHome: dataHome)
    }

    public static let codexOnly = WorktreeDiscoveryOptions()

    /// Every automatic source except the disabled ones, rooted at the given home.
    public static func automatic(home: URL, claudeConfiguration: URL? = nil, t3Home: URL? = nil, dataHome: URL? = nil,
                                 disabled: Set<WorktreeSource> = []) -> WorktreeDiscoveryOptions {
        WorktreeDiscoveryOptions(homeDirectory: home, claudeConfiguration: claudeConfiguration, t3Home: t3Home, dataHome: dataHome,
                                 enabledSources: Set(WorktreeSource.allCases).subtracting(disabled).union([.repository]))
    }

    /// Reads `CLAUDE_CONFIG_DIR`, `T3CODE_HOME`, and `XDG_DATA_HOME` when they hold absolute or `~` paths.
    public static func automatic(home: URL, environment: [String: String],
                                 disabled: Set<WorktreeSource> = []) -> WorktreeDiscoveryOptions {
        func folder(_ name: String) -> URL? {
            guard let value = environment[name].map({ ($0 as NSString).expandingTildeInPath }), value.hasPrefix("/") else { return nil }
            return URL(fileURLWithPath: value, isDirectory: true)
        }
        return automatic(home: home, claudeConfiguration: folder("CLAUDE_CONFIG_DIR"), t3Home: folder("T3CODE_HOME"),
                         dataHome: folder("XDG_DATA_HOME"), disabled: disabled)
    }
}
