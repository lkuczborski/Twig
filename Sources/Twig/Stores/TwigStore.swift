import AppKit
import Observation
import TwigCore
import TwigSync

@MainActor
@Observable
final class TwigStore {
    private(set) var items: [ScannedWorktree] = [] { didSet { itemsRevision &+= 1 } }
    private(set) var preferences = TwigPreferences() { didSet { preferencesRevision &+= 1 } }
    private(set) var installed: Set<IDEID> = [] { didSet { installedRevision &+= 1 } }
    private(set) var isRefreshing = false
    private(set) var openingID: String?
    private(set) var lastRefreshed: Date?
    private var activityGroupingDate = Date()
    private(set) var warnings: [String] = []
    private(set) var repositoryStatuses: [RepositoryRootStatus] = []
    @ObservationIgnored private var discoveryRoots: [DiscoveryRoot] = []
    private(set) var isAddingRepository = false
    /// Show every worktree, or only merged ones that can be removed safely.
    var listFilter: WorktreeListFilter = .all
    /// A deletion waiting for confirmation in the menu, or running.
    private(set) var deletion: WorktreeDeletion?
    private(set) var preferencesNeedRecovery = false
    var errorMessage: String?
    var selectedID: String?
    var highlightedID: String?
    var search = "" {
        didSet { if search != oldValue { cancelDeletionOfHiddenItems() } }
    }
    var shortcutError: String?
    @ObservationIgnored var onGlobalShortcutChange: ((GlobalShortcut?) -> String?)?
    private let scanner = WorktreeScanner()
    private let workspace = WorkspaceService()
    @ObservationIgnored private let gitStatusStore = WorktreeGitStatusStore()
    private var editorIcons: [IDEID: NSImage] = [:]
    private var finderIcon: NSImage?
    @ObservationIgnored private let sourceIcons = WorktreeSourceIcons()
    private let persistence: FilePreferencesStore
    @ObservationIgnored private var syncState = RefreshState()
    @ObservationIgnored private let watcher = FileEventWatcher()
    @ObservationIgnored private var routing: ChangeRouting?
    @ObservationIgnored private var watchedPaths: [String] = []
    @ObservationIgnored private var visibleSurfaces: Set<String> = []
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var lifecycle: WorkspaceNotifications?
    @ObservationIgnored private var calendarChanges: WorkspaceNotifications?
    @ObservationIgnored private var hasApplicationCatalog = false
    @ObservationIgnored private var refreshWaiters: [CheckedContinuation<Void, Never>] = []
    private(set) var isWatching = false
    // Derived lists are rebuilt only when an input changes, not on every view access.
    @ObservationIgnored private var itemsRevision = 0
    @ObservationIgnored private var preferencesRevision = 0
    @ObservationIgnored private var installedRevision = 0
    @ObservationIgnored private var derivedCache: (key: DerivedKey, value: DerivedLists)?
    @ObservationIgnored private var resolutionCache: (key: [Int], value: [String: LaunchResolution]) = ([], [:])

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var preferencesURL = support.appendingPathComponent("Twig/preferences.json")
#if TWIG_PREVIEW
        preferencesURL = PreviewEnvironment.preferencesURL ?? preferencesURL
#endif
        persistence = FilePreferencesStore(storageURL: preferencesURL)
        gitStatusStore.displayOrder = { [unowned self] in visibleItems.map(\.id) }
        do { preferences = try persistence.load() }
        catch {
            preferencesNeedRecovery = true
            errorMessage = "Could not read Twig preferences. \(error.localizedDescription)"
        }
        configureWatcher()
        lifecycle = WorkspaceNotifications(
            center: NSWorkspace.shared.notificationCenter,
            wakeName: NSWorkspace.didWakeNotification, sleepName: NSWorkspace.willSleepNotification,
            onWake: { [weak self] in Task { @MainActor in self?.didWake() } },
            onSleep: { [weak self] in Task { @MainActor in self?.willSleep() } }
        )
        calendarChanges = WorkspaceNotifications(
            center: .default,
            names: [.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange,
                    NSLocale.currentLocaleDidChangeNotification],
            onChange: { [weak self] in Task { @MainActor in self?.refreshActivityGroupingDate() } }
        )
    }

    var codexHome: URL {
        let path = preferences.codexHome
            ?? ProcessInfo.processInfo.environment["CODEX_HOME"]
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex").path
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
    }

    var sortedItems: [ScannedWorktree] { derived.sorted }
    /// Every automatic source except those switched off in Settings. Demo builds
    /// root discovery in their fixture folder so real agent checkouts stay out.
    var discoveryOptions: WorktreeDiscoveryOptions {
        var home = FileManager.default.homeDirectoryForCurrentUser
        var environment = ProcessInfo.processInfo.environment
#if TWIG_PREVIEW
        if let demo = PreviewEnvironment.preferencesURL?.deletingLastPathComponent() { home = demo; environment = [:] }
#endif
        return .automatic(home: home, environment: environment, disabled: preferences.disabledWorktreeSources)
    }

    var repositoryRoots: [URL] {
        var seen: Set<String> = []
        return preferences.repositoryRoots.map {
            URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        }.filter { seen.insert($0.path).inserted }
    }

    var filteredItems: [ScannedWorktree] { derived.filtered }

    var isSearching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var highlightedItem: ScannedWorktree? {
        let results = visibleItems
        let id = WorktreeSelection.resolved(highlightedID, in: results.map(\.id))
        return results.first { $0.id == id }
    }

    var previousItem: ScannedWorktree? {
        let id = preferences.previousWorktreeID(among: Set(items.map(\.id)))
        return items.first { $0.id == id }
    }

    func reconcileHighlight() {
        highlightedID = WorktreeSelection.resolved(highlightedID, in: visibleItems.map(\.id))
    }

    func moveHighlight(by offset: Int) {
        highlightedID = WorktreeSelection.moved(highlightedItem?.id, by: offset, in: visibleItems.map(\.id))
    }

    func openHighlighted() async {
        if let item = highlightedItem { await open(item) }
    }

    func openPrevious() async {
        await processPending(allowWhileHidden: true)
        if let item = previousItem { await open(item) }
    }

    var selectedItem: ScannedWorktree? { items.first { $0.id == selectedID } }

    var worktreeSections: [WorktreeSection] { derived.sections }
    var catalogSections: [WorktreeSection] { derived.catalogSections }
    var visibleItems: [ScannedWorktree] { derived.visible }

    private func refreshActivityGroupingDate() { activityGroupingDate = Date() }

    private struct DerivedKey: Equatable {
        let items: Int, preferences: Int, installed: Int, statuses: Int
        let search: String, filter: WorktreeListFilter, groupingDate: Date
    }

    private struct DerivedLists {
        let sorted: [ScannedWorktree]
        let filtered: [ScannedWorktree]
        let sections: [WorktreeSection]
        let visible: [ScannedWorktree]
        let catalogSections: [WorktreeSection]
    }

    /// Sorting, search, sections, and launch resolution are computed once per change.
    /// Reading the observed inputs here keeps SwiftUI's dependency tracking intact.
    private var derived: DerivedLists {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter = listFilter
        _ = (items.count, preferences.sortOrder, installed.count)
        let key = DerivedKey(items: itemsRevision, preferences: preferencesRevision, installed: installedRevision,
                             statuses: filter == .merged ? gitStatusStore.revision : 0,
                             search: query, filter: filter, groupingDate: activityGroupingDate)
        if let cached = derivedCache, cached.key == key { return cached.value }

        let dates = Dictionary(uniqueKeysWithValues: items.map { ($0.id, activityDate(for: $0)) })
        let sorted = items.sorted {
            let left = dates[$0.id]!, right = dates[$1.id]!
            return left == right ? $0.id < $1.id : left > right
        }
        let candidates = filter == .merged ? sorted.filter(isSafeToDelete) : sorted
        let filtered: [ScannedWorktree]
        if query.isEmpty {
            filtered = candidates
        } else {
            filtered = candidates.enumerated().compactMap { index, item -> (ScannedWorktree, Int, Int)? in
                guard let score = WorktreeSearch.score(query: query, fields: [
                    label(for: item) ?? "", item.worktree.repositoryName, item.worktree.branch ?? "detached",
                    editorName(for: item), item.worktree.source.badge ?? ""
                ], literalFields: [item.worktree.folder.path]) else { return nil }
                return (item, score, index)
            }.sorted { $0.1 == $1.1 ? $0.2 < $1.2 : $0.1 > $1.1 }.map { $0.0 }
        }
        // Search results stay flat so ranking and keyboard navigation can agree.
        let searching = !query.isEmpty
        let sections = WorktreeOrganization.sections(
            filtered.map(\.worktree),
            pinnedIDs: searching ? [] : preferences.pinnedWorktrees,
            sortOrder: searching ? .activity : preferences.sortOrder,
            activityDates: searching ? nil : dates,
            now: activityGroupingDate
        )
        let byID = Dictionary(uniqueKeysWithValues: filtered.map { ($0.id, $0) })
        let visible = sections.flatMap(\.worktrees).compactMap { byID[$0.id] }
        // The unfiltered catalog sizes the panel, so it only depends on the full list.
        let catalog = derivedCache.flatMap { cached in
            cached.key.items == key.items && cached.key.preferences == key.preferences
                && cached.key.groupingDate == key.groupingDate ? cached.value.catalogSections : nil
        } ?? WorktreeOrganization.sections(sorted.map(\.worktree), pinnedIDs: preferences.pinnedWorktrees,
                                           sortOrder: preferences.sortOrder, activityDates: dates,
                                           now: activityGroupingDate)
        let value = DerivedLists(sorted: sorted, filtered: filtered, sections: sections, visible: visible,
                                 catalogSections: catalog)
        derivedCache = (key, value)
        return value
    }

    func label(for item: ScannedWorktree) -> String? { preferences.label(forKey: item.id) }
    func displayTitle(for item: ScannedWorktree) -> String { label(for: item) ?? item.worktree.repositoryName }
    func isPinned(_ item: ScannedWorktree) -> Bool { preferences.isPinned(key: item.id) }
    func lastOpened(_ item: ScannedWorktree) -> Date? { preferences.lastOpenedDate(forKey: item.id) }

    func togglePin(_ item: ScannedWorktree) {
        var updated = preferences
        updated.setPinned(!isPinned(item), for: item.worktree.folder)
        save(updated)
    }

    @discardableResult
    func setLabel(_ label: String, for item: ScannedWorktree) -> Bool {
        var updated = preferences
        updated.setLabel(label, for: item.worktree.folder)
        return save(updated)
    }

    func setSortOrder(_ order: WorktreeSortOrder) {
        guard preferences.sortOrder != order else { return }
        var updated = preferences
        updated.sortOrder = order
        if save(updated) { reconcileHighlight() }
    }

    func activityDate(for item: ScannedWorktree) -> Date {
        // Worktree IDs are canonical paths already; avoid resolving symlinks per comparison.
        max(item.worktree.lastActivity, preferences.lastOpened[item.id] ?? .distantPast)
    }

    func override(for item: ScannedWorktree) -> WorktreeOverride? {
        preferences.overrides[item.id]
    }

    /// Launch policy is pure but not free; rows ask for it several times per render.
    func resolution(for item: ScannedWorktree) -> LaunchResolution {
        _ = (preferences.fallbackIDE, installed.count)
        let key = [itemsRevision, preferencesRevision, installedRevision]
        if resolutionCache.key != key { resolutionCache = (key, [:]) }
        if let cached = resolutionCache.value[item.id] { return cached }
        let resolution = LaunchResolver.resolve(folder: item.worktree.folder, detection: item.detection,
                                                installed: installed, override: override(for: item),
                                                repositoryIDE: repositoryEditor(for: item), fallbackIDE: preferences.fallbackIDE)
        resolutionCache.value[item.id] = resolution
        return resolution
    }

    func repositoryEditor(for item: ScannedWorktree) -> IDEID? {
        preferences.editorForRepository(item.worktree)
    }

    func editorName(for item: ScannedWorktree) -> String {
        switch resolution(for: item).destination {
        case .ide(let ide): ide.displayName
        case .missingApp(let ide): "\(ide.displayName) unavailable"
        case .finder: "Finder"
        }
    }

    func editorIcon(for item: ScannedWorktree) -> NSImage? {
        switch resolution(for: item).destination {
        case .ide(let ide): editorIcons[ide]
        case .finder: finderIcon
        case .missingApp: nil
        }
    }

    /// The bundled icon of the tool that created a worktree.
    func sourceIcon(for source: WorktreeSource) -> NSImage? { sourceIcons.icon(for: source) }

    func gitStatus(for item: ScannedWorktree) -> GitStatusResult? {
        gitStatusStore.results[item.id]
    }

    // MARK: Worktree cleanup

    func deletionEligibility(_ item: ScannedWorktree) -> DeletionEligibility {
        DeletionEligibility(worktree: item.worktree, status: gitStatus(for: item))
    }

    func isSafeToDelete(_ item: ScannedWorktree) -> Bool { deletionEligibility(item).isSafe }

    /// Merged worktrees matching the current search, in display order. Counts and bulk
    /// deletion use this, so they never cover a worktree the search has hidden.
    /// Observing status keeps counts current.
    var mergedItems: [ScannedWorktree] { filteredItems.filter(isSafeToDelete) }

    func setListFilter(_ filter: WorktreeListFilter) {
        guard listFilter != filter else { return }
        listFilter = filter
        highlightedID = nil
        reconcileHighlight()
    }

    /// Stages a confirmation. Only worktrees that are safe right now are included.
    /// Stages these candidates in place of any earlier request. Returns false, staging
    /// nothing, when none is safe now, so a caller never confirms someone else's request.
    @discardableResult
    func requestDeletion(_ candidates: [ScannedWorktree]) -> Bool {
        guard deletion?.isRunning != true else { return false }
        let safe = candidates.filter(isSafeToDelete)
        guard !safe.isEmpty else {
            deletion = nil
            errorMessage = candidates.first.map { deletionEligibility($0).explanation } ?? nil
            return false
        }
        let subject = safe.count == 1 ? displayTitle(for: safe[0])
            : "\(safe.count) merged worktrees"
        deletion = WorktreeDeletion(ids: safe.map(\.id), subject: subject,
                                    branches: safe.compactMap(\.worktree.branch))
        return true
    }

    func cancelDeletion() {
        guard deletion?.isRunning != true else { return }
        deletion = nil
    }

    /// A new search withdraws a pending confirmation that covers worktrees it hides.
    private func cancelDeletionOfHiddenItems() {
        guard let deletion else { return }
        if !Set(deletion.ids).isSubset(of: filteredItems.map(\.id)) { cancelDeletion() }
    }

    /// Rechecks each worktree immediately before removing it, then lets Git refuse
    /// anything with modified or untracked files. Branches stay in the repository.
    func confirmDeletion() async {
        guard var request = deletion, !request.isRunning else { return }
        request.isRunning = true
        deletion = request
        let roots = cleanupGroupRoots
        var removed: [String] = []
        var failures: [String] = []
        for id in request.ids {
            guard let worktree = items.first(where: { $0.id == id })?.worktree else { continue }
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                guard case .available(let status) = GitStatusReader().read(at: worktree.folder),
                      status.isClean, status.mergedInto != nil else {
                    return "‘\(worktree.folder.lastPathComponent)’ changed since it was checked, so it was kept."
                }
                do {
                    let remover = WorktreeRemover()
                    try remover.remove(worktree)
                    remover.removeEmptyGroup(of: worktree.folder, within: roots)
                    return nil
                } catch {
                    return "‘\(worktree.folder.lastPathComponent)’ was kept: \(error.localizedDescription)"
                }
            }.value
            if let failure { failures.append(failure) } else { removed.append(id) }
        }
        let removedIDs = Set(removed)
        items.removeAll { removedIDs.contains($0.id) }
        gitStatusStore.update(items)
        forgetPreferences(for: removedIDs)
        deletion = nil
        if !failures.isEmpty { errorMessage = failures.joined(separator: "\n") }
        // Merged worktrees hidden by the search still count, so the filter stays on for them.
        if listFilter == .merged && !items.contains(where: isSafeToDelete) { listFilter = .all }
        reconcileHighlight()
        var discovery = RefreshRequest()
        discovery.worktrees = true
        discovery.reconfigureWatcher = true
        syncState.invalidate(discovery)
        await processPending(allowWhileHidden: true)
    }

    /// Folders that group agent checkouts as `<root>/<group>/<checkout>`.
    private var cleanupGroupRoots: [URL] {
        let locations = discoveryOptions.locations(codexHome: codexHome)
        return [locations.codexWorktrees] + locations.layoutRoots.map(\.root)
    }

    /// A deleted checkout's pin, label, editor choice, and open history no longer apply.
    private func forgetPreferences(for ids: Set<String>) {
        guard !ids.isEmpty else { return }
        var updated = preferences
        for id in ids {
            updated.pinnedWorktrees.remove(id)
            updated.worktreeLabels[id] = nil
            updated.overrides[id] = nil
            updated.lastOpened[id] = nil
        }
        if updated != preferences { save(updated) }
    }

    // MARK: Discovery sources

    func isSourceEnabled(_ source: WorktreeSource) -> Bool {
        !preferences.disabledWorktreeSources.contains(source)
    }

    func setSource(_ source: WorktreeSource, enabled: Bool) {
        guard isSourceEnabled(source) != enabled else { return }
        var updated = preferences
        if enabled { updated.disabledWorktreeSources.remove(source) }
        else { updated.disabledWorktreeSources.insert(source) }
        if save(updated) { discoverySettingsChanged() }
    }

    func worktreeCount(for source: WorktreeSource) -> Int {
        items.reduce(0) { $0 + ($1.worktree.source == source ? 1 : 0) }
    }

    func refreshApplications() async {
        await workspace.refreshApplications()
        installed = Set(workspace.applications.keys)
        editorIcons = workspace.applications.mapValues { NSWorkspace.shared.icon(forFile: $0.path) }
        finderIcon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder")
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        hasApplicationCatalog = true
    }

    func contentVisibilityChanged(_ surface: String, isVisible: Bool) {
        if isVisible { refreshActivityGroupingDate() }
        if isVisible { visibleSurfaces.insert(surface) }
        else { visibleSurfaces.remove(surface) }
        syncState.isVisible = !visibleSurfaces.isEmpty
        gitStatusStore.setVisible(syncState.isVisible)
        if isVisible {
            // A failed watcher falls back to checking on presentation, never a timer.
            if !isWatching { syncState.invalidate(.full); configureWatcher() }
            Task { await processPending() }
        } else if !syncState.isVisible {
            debounceTask?.cancel()
            debounceTask = nil
        }
        // A confirmation belongs to the menu that showed it.
        if surface == "menu" && !isVisible { cancelDeletion() }
    }

    func refresh() async {
        syncState.invalidate(.full)
        await processPending(allowWhileHidden: true)
    }

    private func processPending(allowWhileHidden: Bool = false) async {
        guard !Task.isCancelled else { return }
        if isRefreshing {
            await withCheckedContinuation { refreshWaiters.append($0) }
            await processPending(allowWhileHidden: allowWhileHidden)
            return
        }
        guard !syncState.pending.isEmpty, syncState.isVisible || allowWhileHidden else { return }
        isRefreshing = true
        defer {
            isRefreshing = false
            let waiting = refreshWaiters
            refreshWaiters.removeAll()
            for continuation in waiting { continuation.resume() }
        }
        while let request = syncState.takePending(allowWhileHidden: allowWhileHidden) {
            let baseline = FileEventWatcher.currentEventID
            // The application catalog and discovery are independent: overlap them so
            // the first presentation waits for the slower one, not for both in turn.
            let applications: Task<Void, Never>? = request.applications || !hasApplicationCatalog
                ? Task { await self.refreshApplications() } : nil
            if request.worktrees {
                let root = codexHome
                let explicitRoots = repositoryRoots
                let disabled = preferences.disabledWorktreeSources
                let snapshot = await scanner.scan(
                    codexHome: root,
                    invalidatedWorktrees: request.allProjects ? nil : request.projectIDs,
                    repositoryRoots: explicitRoots,
                    options: discoveryOptions
                )
                await applications?.value
                if Task.isCancelled { syncState.invalidate(request); return }
                if codexHome != root || repositoryRoots != explicitRoots || preferences.disabledWorktreeSources != disabled {
                    syncState.invalidate(.full); continue
                }
                items = snapshot.items
                gitStatusStore.update(items)
                reconcileHighlight()
                warnings = snapshot.warnings
                repositoryStatuses = snapshot.repositoryStatuses
                discoveryRoots = snapshot.discoveryRoots
                lastRefreshed = Date()
            } else {
                await applications?.value
            }
            gitStatusStore.invalidate(ids: request.gitStatusIDs, all: request.allGitStatuses)
            configureWatcher(force: request.reconfigureWatcher, since: baseline)
        }
    }

    private func configureWatcher(force: Bool = false, since baseline: UInt64? = nil) {
        let configuration = ChangeRouting(
            worktreesRoot: codexHome.appendingPathComponent("worktrees", isDirectory: true),
            worktrees: items.map {
                WatchedWorktree(id: $0.id, folder: $0.worktree.folder,
                                gitDirectory: $0.worktree.gitDirectory,
                                commonGitDirectory: $0.worktree.commonGitDirectory)
            },
            applicationDirectories: InstalledApplicationScanner.standardDirectories,
            repositoryRoots: repositoryRoots + repositoryStatuses.flatMap(\.unavailableWorktreeFolders),
            repositoryGitDirectories: repositoryStatuses.compactMap(\.commonGitDirectory),
            discoveryRoots: discoveryRoots.map { WatchedDiscoveryRoot(folder: $0.folder, maximumDepth: $0.maximumDepth) }
        )
        routing = configuration
        let roots = configuration.watchRoots
        let paths = roots.map(\.path)
        guard force || !isWatching || paths != watchedPaths else { return }
        do {
            try watcher.start(paths: roots, since: baseline) { [weak self] events in
                Task { @MainActor in self?.filesystemChanged(events) }
            }
            watchedPaths = paths
            isWatching = true
        } catch {
            watchedPaths = []
            isWatching = false
            errorMessage = error.localizedDescription
        }
    }

    private func filesystemChanged(_ events: [FilesystemEvent]) {
        guard isWatching, let routing else { return }
        let request = routing.classify(events)
        guard !request.isEmpty else { return }
        syncState.invalidate(request)
        scheduleIfVisible()
    }

    private func scheduleIfVisible() {
        guard syncState.isVisible else { return }
        // One short debounce is created only in response to an actual change.
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard !Task.isCancelled else { return }
            await self?.processPending()
        }
    }

    private func didWake() {
        refreshActivityGroupingDate()
        gitStatusStore.setVisible(syncState.isVisible)
        syncState.invalidate(.full)
        configureWatcher(force: true)
        scheduleIfVisible()
    }

    private func willSleep() {
        debounceTask?.cancel()
        gitStatusStore.setVisible(false)
        watcher.stop()
        watchedPaths = []
        isWatching = false
    }

    private func discoverySettingsChanged() {
        syncState.invalidate(.full)
        configureWatcher(force: true)
        scheduleIfVisible()
    }

    func open(_ item: ScannedWorktree, onceWith ide: IDEID? = nil) async {
        guard openingID == nil else { return }
        openingID = item.id
        defer { openingID = nil }
        await processPending(allowWhileHidden: true)
        let current = items.first { $0.id == item.id } ?? item
        do {
            let destination = ide.map {
                LaunchResolver.resolveOnce(folder: current.worktree.folder, detection: current.detection,
                                           installed: installed, ide: $0)
            } ?? resolution(for: current)
            try await workspace.open(destination)
            recordOpened(current)
            highlightedID = current.id
        } catch { errorMessage = error.localizedDescription }
    }

    func openTerminal(_ item: ScannedWorktree) async {
        guard openingID == nil else { return }
        openingID = item.id
        defer { openingID = nil }
        await processPending(allowWhileHidden: true)
        let current = items.first { $0.id == item.id } ?? item
        do {
            try await workspace.openTerminal(at: current.worktree.folder)
            recordOpened(current)
        } catch { errorMessage = error.localizedDescription }
    }

    private func recordOpened(_ item: ScannedWorktree) {
        var updated = preferences
        updated.recordOpened(item.worktree.folder, at: Date())
        save(updated)
    }

    func setOverride(_ override: WorktreeOverride?, for item: ScannedWorktree) {
        var updated = preferences
        updated.overrides[WorktreePath.key(for: item.worktree.folder)] = override
        save(updated)
    }

    func setRepositoryEditor(_ ide: IDEID?, for item: ScannedWorktree) {
        var updated = preferences
        updated.setEditor(ide, forRepository: item.worktree)
        save(updated)
    }

    func setFallback(_ ide: IDEID?) {
        var updated = preferences
        updated.fallbackIDE = ide
        save(updated)
    }

    @discardableResult
    func completeWelcome() -> Bool {
        var updated = preferences
        updated.hasCompletedWelcome = true
        return save(updated)
    }

    func setGlobalShortcut(_ shortcut: GlobalShortcut?) {
        if let shortcut, !shortcut.isValid {
            shortcutError = "Include Command, Control, or Option with a key."
            return
        }
        shortcutError = onGlobalShortcutChange?(shortcut)
        guard shortcutError == nil else { return }
        var updated = preferences
        updated.globalShortcut = shortcut
        if !save(updated) { _ = onGlobalShortcutChange?(preferences.globalShortcut) }
    }

    func setCodexHome(_ path: String) {
        let cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            let expanded = (cleaned as NSString).expandingTildeInPath
            var isDirectory: ObjCBool = false
            guard expanded.hasPrefix("/"), FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory), isDirectory.boolValue else {
                errorMessage = "Choose an existing Codex home folder, such as ~/.codex."
                return
            }
        }
        var updated = preferences
        updated.codexHome = cleaned.isEmpty ? nil : cleaned
        if save(updated) { discoverySettingsChanged() }
    }

    func chooseRepository() {
        let panel = NSOpenPanel()
        panel.title = "Add repository"
        panel.message = "Choose a Git checkout or bare repository. Twig will find its local worktrees."
        panel.prompt = "Add Repository"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            Task { await addRepository(url) }
        }
    }

    func addRepository(_ url: URL) async {
        guard !isAddingRepository else { return }
        isAddingRepository = true
        defer { isAddingRepository = false }
        let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
        let result = await Task.detached(priority: .utility) {
            RepositoryDiscoverer().discover(at: canonical)
        }.value
        guard result.status.isAvailable else {
            errorMessage = result.status.message ?? "The repository is unavailable."
            return
        }
        var updated = preferences
        if !repositoryRoots.contains(where: { $0.path == canonical.path }) { updated.repositoryRoots.append(canonical.path) }
        if save(updated) {
            discoverySettingsChanged()
            await refresh()
        }
    }

    /// Removes only a discovery source. The repository and its worktrees stay on disk.
    func removeRepository(_ root: URL) {
        var updated = preferences
        updated.repositoryRoots.removeAll {
            WorktreePath.key(for: URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)) == root.path
        }
        if save(updated) {
            discoverySettingsChanged()
            Task { await refresh() }
        }
    }

    func openFolder(_ item: ScannedWorktree) {
        do { try workspace.openFolder(item.worktree.folder) }
        catch { errorMessage = error.localizedDescription }
    }
    func reveal(_ item: ScannedWorktree) { workspace.reveal(item.worktree.folder) }
    func copyPath(_ item: ScannedWorktree) { workspace.copyPath(item.worktree.folder) }

    func recoverPreferences() {
        do {
            if FileManager.default.fileExists(atPath: persistence.storageURL.path) {
                let backup = persistence.storageURL.appendingPathExtension("backup-\(UUID().uuidString)")
                try FileManager.default.copyItem(at: persistence.storageURL, to: backup)
            }
            let defaults = TwigPreferences()
            try persistence.reset(defaults)
            preferences = defaults
            shortcutError = onGlobalShortcutChange?(defaults.globalShortcut)
            preferencesNeedRecovery = false
            errorMessage = nil
            discoverySettingsChanged()
        } catch { errorMessage = "Could not recover preferences: \(error.localizedDescription)" }
    }

    @discardableResult
    private func save(_ value: TwigPreferences) -> Bool {
        do { try persistence.save(value); preferences = value; return true }
        catch { errorMessage = "Could not save Twig preferences. \(error.localizedDescription)"; return false }
    }
}
