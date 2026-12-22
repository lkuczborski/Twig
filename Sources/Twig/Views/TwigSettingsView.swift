import AppKit
import SwiftUI
import TwigCore

struct TwigSettingsView: View {
    @Bindable var store: TwigStore
    let updates: UpdateService
    var showWelcome: () -> Void = {}
    @State private var codexPath = ""
    @State private var confirmRecovery = false

    var body: some View {
        Form {
            Section("General") {
                LoginItemSettingsView()
                Button("Welcome to Twig…", action: showWelcome)
            }
            UpdateSettingsSection(updates: updates)
            Section("Worktree list") {
                Picker("Sort by", selection: Binding(
                    get: { store.preferences.sortOrder },
                    set: { store.setSortOrder($0) }
                )) {
                    Text("Activity").tag(WorktreeSortOrder.activity)
                    Text("Project").tag(WorktreeSortOrder.project)
                }
                .pickerStyle(.segmented)
                Text("Activity groups recent work by date. Project groups worktrees alphabetically. Pins stay at the top, and search results are ranked by relevance.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Keyboard") { ShortcutRecorderView(store: store) }
            WorktreeSourcesSection(store: store)
            RepositoryRootsSection(store: store)
            Section("Worktree discovery") {
                TextField("Codex home", text: $codexPath, prompt: Text("Automatic (~/.codex)"))
                HStack {
                    Button("Choose Folder…") { chooseFolder() }
                    Button("Apply") { store.setCodexHome(codexPath) }
                    Button("Use Default") { codexPath = ""; store.setCodexHome("") }
                }
                Text("Active folder: \(store.codexHome.path)\nChanges sync automatically when needed, with no scheduled polling.")
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Section("Opening projects") {
                Picker("Fallback editor", selection: Binding(get: { store.preferences.fallbackIDE }, set: { store.setFallback($0) })) {
                    Text("Automatic").tag(Optional<IDEID>.none)
                    ForEach(IDEID.allCases.filter { store.installed.contains($0) }, id: \.self) { ide in
                        Text(ide.displayName).tag(Optional(ide))
                    }
                    if let fallback = store.preferences.fallbackIDE, !store.installed.contains(fallback) {
                        Text("\(fallback.displayName) (unavailable)").tag(Optional(fallback))
                    }
                }
                Text("Used when no installed editor matches the detected project. Automatic tries an installed general editor, then Finder. Each worktree’s choice takes priority.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Check Installed Editors") { Task { await store.refreshApplications() } }
            }
            Section {
                Text("Twig runs locally and goes online only to check for updates. It reads project filenames and small configuration snippets, never runs project code, and doesn’t read agent conversations. Deleting a worktree always asks first and keeps its branch.")
                    .font(.caption).foregroundStyle(.secondary)
                if let error = store.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
                    Button("Dismiss Error") { store.errorMessage = nil }
                }
                if store.preferencesNeedRecovery {
                    Button("Recover Saved Preferences…") { confirmRecovery = true }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 560)
        .onAppear { codexPath = store.preferences.codexHome ?? "" }
        .task { await store.refreshApplications() }
        .background(WindowVisibilityObserver { visible in
            store.contentVisibilityChanged("repositorySettings", isVisible: visible)
        }.frame(width: 0, height: 0))
        .confirmationDialog("Reset unreadable preferences?", isPresented: $confirmRecovery) {
            Button("Back Up & Reset") { store.recoverPreferences(); codexPath = "" }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Twig will keep a backup of the original file and restore default settings. Your worktrees are unaffected.")
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Codex home"
        panel.message = "Choose the folder that contains Codex’s worktrees directory."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = store.codexHome
        if panel.runModal() == .OK, let url = panel.url {
            codexPath = url.path
            store.setCodexHome(codexPath)
        }
    }
}
