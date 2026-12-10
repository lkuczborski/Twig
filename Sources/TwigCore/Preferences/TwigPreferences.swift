import Foundation

public enum WorktreePath {
    /// Stable keys let repeated scans and paths containing `..` share a preference.
    public static func key(for folder: URL) -> String {
        folder.standardizedFileURL.resolvingSymlinksInPath().path
    }
}

public struct TwigPreferences: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public var codexHome: String?
    public var repositoryRoots: [String]
    public var fallbackIDE: IDEID?
    public var overrides: [String: WorktreeOverride]
    public var lastOpened: [String: Date]
    public var hasCompletedWelcome: Bool
    public var repositoryEditors: [String: IDEID]
    public var pinnedWorktrees: Set<String>
    public var worktreeLabels: [String: String]
    public var sortOrder: WorktreeSortOrder
    public var globalShortcut: GlobalShortcut?
    /// Automatic discovery sources the person switched off. Everything else is on.
    public var disabledWorktreeSources: Set<WorktreeSource>

    public init(codexHome: String? = nil, fallbackIDE: IDEID? = nil,
                overrides: [String: WorktreeOverride] = [:], lastOpened: [String: Date] = [:],
                pinnedWorktrees: Set<String> = [], worktreeLabels: [String: String] = [:],
                sortOrder: WorktreeSortOrder = .activity, repositoryEditors: [String: IDEID] = [:],
                hasCompletedWelcome: Bool = false, globalShortcut: GlobalShortcut? = .default, repositoryRoots: [String] = [],
                disabledWorktreeSources: Set<WorktreeSource> = []) {
        self.codexHome = codexHome
        self.repositoryRoots = repositoryRoots
        self.fallbackIDE = fallbackIDE
        self.overrides = overrides
        self.lastOpened = lastOpened
        self.hasCompletedWelcome = hasCompletedWelcome
        self.repositoryEditors = repositoryEditors
        self.pinnedWorktrees = pinnedWorktrees
        self.worktreeLabels = worktreeLabels
        self.sortOrder = sortOrder
        self.globalShortcut = globalShortcut
        self.disabledWorktreeSources = disabledWorktreeSources
    }

    // Key-based lookups take an already canonical checkout ID, such as `Worktree.id`,
    // and avoid resolving symbolic links again on every list render.
    public func label(forKey key: String) -> String? { worktreeLabels[key] }
    public func isPinned(key: String) -> Bool { pinnedWorktrees.contains(key) }
    public func lastOpenedDate(forKey key: String) -> Date? { lastOpened[key] }

    public func overrideForWorktree(_ folder: URL) -> WorktreeOverride? {
        overrides[WorktreePath.key(for: folder)]
    }

    public mutating func setOverride(_ override: WorktreeOverride?, for folder: URL) {
        overrides[WorktreePath.key(for: folder)] = override
    }

    public func lastOpenedDate(for folder: URL) -> Date? {
        lastOpened[WorktreePath.key(for: folder)]
    }

    public mutating func recordOpened(_ folder: URL, at date: Date = Date()) {
        lastOpened[WorktreePath.key(for: folder)] = date
    }

    public func editorForRepository(_ worktree: Worktree) -> IDEID? {
        repositoryEditors[RepositoryIdentity.key(for: worktree)]
    }

    public mutating func setEditor(_ ide: IDEID?, forRepository worktree: Worktree) {
        repositoryEditors[RepositoryIdentity.key(for: worktree)] = ide
    }

    public func isPinned(_ folder: URL) -> Bool {
        pinnedWorktrees.contains(WorktreePath.key(for: folder))
    }

    public mutating func setPinned(_ pinned: Bool, for folder: URL) {
        let key = WorktreePath.key(for: folder)
        if pinned { pinnedWorktrees.insert(key) }
        else { pinnedWorktrees.remove(key) }
    }

    public func label(for folder: URL) -> String? {
        worktreeLabels[WorktreePath.key(for: folder)]
    }

    public mutating func setLabel(_ label: String, for folder: URL) {
        let cleaned = label.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        worktreeLabels[WorktreePath.key(for: folder)] = cleaned.isEmpty ? nil : cleaned
    }

    public func previousWorktreeID(among ids: Set<String>) -> String? {
        let recent = lastOpened.filter { ids.contains($0.key) }.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }
        return recent.dropFirst().first?.key ?? recent.first?.key
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, codexHome, fallbackIDE, overrides, lastOpened, repositoryRoots
        case hasCompletedWelcome, repositoryEditors, globalShortcut
        case pinnedWorktrees, worktreeLabels, sortOrder, groupByRepository, disabledWorktreeSources
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        guard version == Self.currentSchemaVersion else {
            throw PreferencesStoreError.unsupportedVersion(version)
        }
        repositoryRoots = try container.decodeIfPresent([String].self, forKey: .repositoryRoots) ?? []
        codexHome = try container.decodeIfPresent(String.self, forKey: .codexHome)
        fallbackIDE = try container.decodeIfPresent(IDEID.self, forKey: .fallbackIDE)
        overrides = try container.decodeIfPresent([String: WorktreeOverride].self, forKey: .overrides) ?? [:]
        lastOpened = try container.decodeIfPresent([String: Date].self, forKey: .lastOpened) ?? [:]
        hasCompletedWelcome = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedWelcome) ?? false
        repositoryEditors = try container.decodeIfPresent([String: IDEID].self, forKey: .repositoryEditors) ?? [:]
        pinnedWorktrees = try container.decodeIfPresent(Set<String>.self, forKey: .pinnedWorktrees) ?? []
        worktreeLabels = try container.decodeIfPresent([String: String].self, forKey: .worktreeLabels) ?? [:]
        globalShortcut = container.contains(.globalShortcut)
            ? try container.decodeIfPresent(GlobalShortcut.self, forKey: .globalShortcut) : .default
        // Unknown future sources are ignored rather than invalidating the file.
        disabledWorktreeSources = Set((try container.decodeIfPresent([String].self, forKey: .disabledWorktreeSources) ?? [])
            .compactMap(WorktreeSource.init(rawValue:)))
        if let rawSortOrder = try container.decodeIfPresent(String.self, forKey: .sortOrder) {
            // An unfamiliar future order should not discard otherwise valid preferences.
            sortOrder = WorktreeSortOrder(rawValue: rawSortOrder) ?? .activity
        } else {
            let legacyGrouping = try container.decodeIfPresent(Bool.self, forKey: .groupByRepository) ?? false
            sortOrder = legacyGrouping ? .project : .activity
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(repositoryRoots, forKey: .repositoryRoots)
        try container.encode(Self.currentSchemaVersion, forKey: .schemaVersion)
        try container.encodeIfPresent(codexHome, forKey: .codexHome)
        try container.encodeIfPresent(fallbackIDE, forKey: .fallbackIDE)
        try container.encode(overrides, forKey: .overrides)
        try container.encode(lastOpened, forKey: .lastOpened)
        try container.encode(hasCompletedWelcome, forKey: .hasCompletedWelcome)
        try container.encode(repositoryEditors, forKey: .repositoryEditors)
        try container.encode(pinnedWorktrees.sorted(), forKey: .pinnedWorktrees)
        try container.encode(worktreeLabels, forKey: .worktreeLabels)
        try container.encode(sortOrder, forKey: .sortOrder)
        // Keep the closest available behavior when these preferences are read by v0.2.
        try container.encode(sortOrder == .project, forKey: .groupByRepository)
        try container.encode(globalShortcut, forKey: .globalShortcut)
        try container.encode(disabledWorktreeSources.map(\.rawValue).sorted(), forKey: .disabledWorktreeSources)
    }
}
