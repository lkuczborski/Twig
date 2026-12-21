import AppKit
import SwiftUI
import TwigCore

struct WorktreeMenuView: View {
    @Bindable var store: TwigStore
    let updates: UpdateService
    let presentation: MenuPresentationActions
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if store.listFilter == .merged { mergedBar; Divider() }
            content
            if let deletion = store.deletion {
                Divider()
                DeletionConfirmationView(deletion: deletion,
                                         cancel: store.cancelDeletion,
                                         confirm: { Task { await store.confirmDeletion() } })
            }
            if let notice = updates.notice { Divider(); updateBar(notice) }
            if let message = store.errorMessage { errorBanner(message) }
            if !store.warnings.isEmpty {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    Text(store.warnings.joined(separator: "\n")).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .help(store.warnings.joined(separator: "\n"))
            }
        }
        .frame(width: 360)
        .modifier(MenuGlassBackground())
        .background(WindowVisibilityObserver { visible in
            store.contentVisibilityChanged("menu", isVisible: visible)
            DispatchQueue.main.async {
                searchFocused = visible
                if visible { store.reconcileHighlight() }
            }
        }.frame(width: 0, height: 0))
        .background(MenuKeyboardHandler(
            onMove: { offset in if store.deletion == nil { store.moveHighlight(by: offset) } },
            // Return never confirms a deletion; that always takes an explicit click.
            onOpen: { if store.deletion == nil { Task { await store.openHighlighted() } } },
            onPrevious: { if store.deletion == nil { Task { await store.openPrevious() } } },
            onDismiss: { if store.deletion != nil { store.cancelDeletion() } else { presentation.dismiss() } }
        ).frame(width: 0, height: 0))
        .onChange(of: store.search) { _, _ in
            store.highlightedID = nil
            store.reconcileHighlight()
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            TextField("Search worktrees", text: $store.search)
                .textFieldStyle(.plain).accessibilityLabel("Search worktrees")
                .focused($searchFocused)
                .onSubmit { Task { await store.openHighlighted() } }
            if !store.search.isEmpty {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
            if store.isRefreshing { ProgressView().controlSize(.mini) }
            filterButton
            Menu {
                Button("Open Previous Worktree") { Task { await store.openPrevious() } }
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .disabled(store.previousItem == nil)
                Button("Add Repository…") { store.chooseRepository() }.disabled(store.isAddingRepository)
                Divider()
                Toggle("Show Only Merged Worktrees", isOn: Binding(
                    get: { store.listFilter == .merged },
                    set: { store.setListFilter($0 ? .merged : .all) }
                ))
                Button("Delete Merged Worktrees…") { store.requestDeletion(store.mergedItems) }
                    .disabled(store.mergedItems.isEmpty || store.deletion != nil)
                Divider()
                Button("Refresh") { Task { await store.refresh() } }.keyboardShortcut("r")
                Divider()
                Button("Check for Updates…") { updates.checkForUpdates() }.disabled(!updates.canCheck)
                Button("Settings…") { showSettings() }.keyboardShortcut(",")
                Button("Quit Twig") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "gearshape").foregroundStyle(.secondary).frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Twig actions")
        }
        .font(.system(size: 13)).padding(.horizontal, 12).padding(.vertical, 9)
    }

    /// One click narrows the list to merged worktrees that can be removed safely.
    private var filterButton: some View {
        let active = store.listFilter == .merged
        let count = store.mergedItems.count
        return Button {
            store.setListFilter(active ? .all : .merged)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                if count > 0 && !active {
                    Text("\(count)").font(.system(size: 10, weight: .semibold)).monospacedDigit()
                }
            }
            .foregroundStyle(active ? Color.accentColor : Color.secondary)
            .frame(minWidth: 22, minHeight: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(active ? "Show all worktrees" : "Show merged worktrees that are safe to delete")
        .accessibilityLabel(active ? "Show all worktrees" : "Show merged worktrees")
        .accessibilityValue(count == 1 ? "1 merged worktree" : "\(count) merged worktrees")
    }

    private var mergedBar: some View {
        let merged = store.mergedItems
        let searching = store.isSearching
        let emptyTitle = searching ? "No matching merged worktrees" : "No merged worktrees"
        return HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(merged.isEmpty ? emptyTitle : merged.count == 1 ? "1 merged worktree" : "\(merged.count) merged worktrees")
                    .font(.system(size: 12, weight: .semibold))
                Text("No local changes · branches are kept").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            // A search narrows what is deleted, so the button names the count instead of "All".
            Button(searching && !merged.isEmpty ? "Delete \(merged.count)…" : "Delete All…") { store.requestDeletion(merged) }
                .controlSize(.small)
                .disabled(merged.isEmpty || store.deletion != nil)
                .accessibilityLabel(searching ? "Delete matching merged worktrees" : "Delete all merged worktrees")
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .accessibilityElement(children: .contain)
    }

    /// Pinned rows match the repository rows beneath them in Project order.
    private var projectLayout: Bool { store.preferences.sortOrder == .project && !store.isSearching }

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(menuEntries) { entry in
                        if let item = entry.item {
                            WorktreeRowView(item: item, store: store, showDetails: showDetails,
                                            titlesByBranch: entry.section.isRepositoryGroup
                                                || (entry.section.id == "pinned" && projectLayout),
                                            showsRepository: !entry.section.isRepositoryGroup)
                                .id(item.id)
                        } else if let title = entry.section.title {
                            sectionHeader(title, section: entry.section)
                        }
                    }
                }.padding(5)
            }
            .onChange(of: store.highlightedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: store.preferences.sortOrder) { _, _ in
                if let id = store.highlightedID { proxy.scrollTo(id) }
            }
        }
        // Search changes the contents, not the panel's size. Keeping the scroll
        // container alive also preserves the hosting window's layout and clipping.
        .frame(height: contentHeight)
        .overlay {
            if store.filteredItems.isEmpty { emptyState }
        }
    }

    // One flat sequence gives every lazy row a stable, unique identity when it
    // moves between pinned, repository, and search-result sections.
    private var menuEntries: [WorktreeMenuEntry] {
        let byID = Dictionary(uniqueKeysWithValues: store.filteredItems.map { ($0.id, $0) })
        return store.worktreeSections.flatMap { section in
            let header = section.title == nil ? [] : [WorktreeMenuEntry(id: "header:\(section.id)", section: section, item: nil)]
            return header + section.worktrees.compactMap { worktree in
                byID[worktree.id].map { WorktreeMenuEntry(id: $0.id, section: section, item: $0) }
            }
        }
    }

    private var contentHeight: CGFloat {
        // Size from the unfiltered catalog to keep the search field anchored.
        let sections = store.catalogSections
        let headerCount = sections.filter { $0.title != nil }.count
        return store.items.isEmpty ? 130 : min(400, CGFloat(store.items.count) * 53 + CGFloat(headerCount) * 31 + 10)
    }

    private func sectionHeader(_ title: String, section: WorktreeSection) -> some View {
        HStack(spacing: 8) {
            if section.id == "pinned" {
                Image(systemName: "pin.fill").font(.system(size: 10)).accessibilityHidden(true)
            }
            Text(title).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Text("\(section.worktrees.count)").font(.system(size: 10, weight: .medium))
                .monospacedDigit().foregroundStyle(.secondary)
                .accessibilityLabel(section.worktrees.count == 1 ? "1 worktree" : "\(section.worktrees.count) worktrees")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
        .padding(.horizontal, 8).padding(.top, 12).padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var emptyState: some View {
        if store.listFilter == .merged && !store.items.isEmpty && !store.isSearching {
            VStack(spacing: 6) {
                Text("No merged worktrees").font(.system(size: 13, weight: .medium))
                Text("Clean linked worktrees whose commits are already in main or master appear here.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Show All Worktrees") { store.setListFilter(.all) }
            }.frame(maxWidth: .infinity).padding(.horizontal, 24)
        } else if store.items.isEmpty {
            VStack(spacing: 8) {
                if store.isRefreshing {
                    Text("Loading worktrees…").foregroundStyle(.secondary)
                } else {
                    Text("No worktrees").font(.system(size: 13, weight: .medium))
                    Text("Worktrees from Codex, Claude Code, Grok Build, and other agents appear here automatically. You can also add a Git repository.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
                    HStack {
                        Button("Add Repository…") { store.chooseRepository() }.disabled(store.isAddingRepository)
                        Button("Settings…") { showSettings() }
                    }
                }
            }.frame(maxWidth: .infinity)
        } else {
            Text("No matching worktrees").font(.system(size: 13)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private func showSettings() {
        presentation.showSettings()
    }

    private func showDetails() {
        presentation.showDetails()
    }

    private func updateBar(_ notice: UpdateService.Notice) -> some View {
        let title: String, detail: String, action: String
        switch notice {
        case .available(let version):
            (title, detail, action) = ("Twig \(version) is available", "See what's new and install it", "Update…")
        case .readyToInstall(let version):
            (title, detail, action) = ("Twig \(version) is ready", "Installs when Twig quits, or now", "Relaunch")
        }
        return HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action) { updates.showUpdate() }.controlSize(.small)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .accessibilityElement(children: .contain)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Text(message).font(.caption).textSelection(.enabled)
            Spacer(minLength: 0)
            Button { store.errorMessage = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).accessibilityLabel("Dismiss error")
        }.padding(10).background(.orange.opacity(0.08))
    }
}

private struct WorktreeMenuEntry: Identifiable {
    let id: String
    let section: WorktreeSection
    let item: ScannedWorktree?
}

/// Inline, so it works inside the nonactivating menu panel without another window.
private struct DeletionConfirmationView: View {
    let deletion: WorktreeDeletion
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "trash").foregroundStyle(.red).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(deletion.ids.count == 1 ? "Delete “\(deletion.subject)”?" : "Delete \(deletion.subject)?")
                        .font(.system(size: 13, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                if deletion.isRunning { ProgressView().controlSize(.small) }
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(deletion.isRunning)
                Button(deletion.ids.count == 1 ? "Delete" : "Delete \(deletion.ids.count)", role: .destructive, action: confirm)
                    .tint(.red)
                    .disabled(deletion.isRunning)
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.red.opacity(0.06))
        .accessibilityElement(children: .contain)
    }

    private var message: String {
        let branches = deletion.branches
        let kept = branches.isEmpty ? "Commits stay in the repository."
            : branches.count == 1 ? "Branch “\(branches[0])” stays in the repository."
            : "Their \(branches.count) branches stay in the repository."
        return "The folder\(deletion.ids.count == 1 ? "" : "s") and any ignored files, such as build output, are removed. \(kept) Git rechecks for changes first."
    }
}

struct MenuPresentationActions {
    let showSettings: () -> Void
    let showDetails: () -> Void
    var dismiss: () -> Void = {}
}

/// One glass surface samples the desktop directly through the transparent panel.
private struct MenuGlassBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: 14))
                .clipShape(.rect(cornerRadius: 14))
                .containerBackground(.clear, for: .window)
        } else {
            content.background(.ultraThinMaterial, in: .rect(cornerRadius: 14))
        }
    }
}
