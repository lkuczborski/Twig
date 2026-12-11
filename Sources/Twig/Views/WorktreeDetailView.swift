import SwiftUI
import TwigCore

struct WorktreeDetailView: View {
    @Bindable var store: TwigStore
    @State private var confirmDeletion = false

    var body: some View {
        Group {
            if let item = store.selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 7) {
                            Label(store.displayTitle(for: item), systemImage: "arrow.triangle.branch").font(.title2.bold())
                            if store.label(for: item) != nil {
                                Text(item.worktree.repositoryName).foregroundStyle(.secondary)
                            }
                            Text(item.worktree.branch ?? "Detached HEAD · \(item.worktree.headRevision ?? "Unknown commit")")
                                .font(.body.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                            Text(item.worktree.folder.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            if let name = item.worktree.source.badge {
                                HStack(spacing: 5) {
                                    WorktreeSourceIcon(source: item.worktree.source,
                                                       image: store.sourceIcon(for: item.worktree.source), size: 16)
                                        .accessibilityHidden(true)
                                    Text("Created by \(name)")
                                }.font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        WorktreeOrganizationControls(item: item, store: store)
                        GroupBox("Worktree activity") {
                            let projectType = WorktreePresentation.projectType(detection: item.detection,
                                                                               resolution: store.resolution(for: item))
                            let opened = store.lastOpened(item)
                            let git = WorktreeGitSummary(store.gitStatus(for: item))
                            VStack(alignment: .leading, spacing: 8) {
                                if let projectType { LabeledContent("Project", value: projectType) }
                                LabeledContent("Last opened", value: opened.map {
                                    $0.formatted(date: .abbreviated, time: .shortened)
                                } ?? "Not opened through Twig")
                                Text(git.description).font(.callout)
                                    .foregroundStyle(git.hasConflicts ? Color.red : Color.secondary)
                                    .textSelection(.enabled)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                        }
                        GroupBox("Cleanup") {
                            let eligibility = store.deletionEligibility(item)
                            HStack(alignment: .top) {
                                Label(eligibility.explanation, systemImage: eligibility.isSafe ? "checkmark.circle.fill" : "info.circle")
                                    .font(.callout)
                                    .foregroundStyle(eligibility.isSafe ? Color.primary : Color.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Button("Delete Worktree…", role: .destructive) { confirmDeletion = true }
                                    .disabled(!eligibility.isSafe || store.deletion?.isRunning == true)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                        }
                        .confirmationDialog("Delete “\(store.displayTitle(for: item))”?", isPresented: $confirmDeletion) {
                            Button("Delete Worktree", role: .destructive) {
                                // Confirm only this worktree: if it is no longer safe, nothing is staged.
                                if store.requestDeletion([item]) { Task { await store.confirmDeletion() } }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("The folder and any ignored files, such as build output, are removed. \(item.worktree.branch.map { "Branch “\($0)” stays in the repository." } ?? "Its commits stay in the repository.") Git rechecks for changes first.")
                        }
                        GroupBox("Click to open") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(store.editorName(for: item)).font(.headline)
                                    Spacer()
                                    Button("Terminal") { Task { await store.openTerminal(item) } }
                                    Button("Open") { Task { await store.open(item) } }.keyboardShortcut(.return)
                                }
                                Text(store.resolution(for: item).reason).font(.callout).foregroundStyle(.secondary)
                                Text(store.resolution(for: item).target.path).font(.caption.monospaced()).textSelection(.enabled)
                                if store.override(for: item) != nil {
                                    Button(store.repositoryEditor(for: item) == nil ? "Restore Automatic" : "Use Repository Default") {
                                        store.setOverride(nil, for: item)
                                    }
                                }
                                Menu("Editor preferences") { WorktreeOpeningActions(item: item, store: store) }
                                if let repositoryEditor = store.repositoryEditor(for: item) {
                                    Text("\(repositoryEditor.displayName) is the default for this repository. Individual worktree choices take priority.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Detected projects").font(.headline)
                            Text("Project files suggest an editor. Choose a target below to remember it for this worktree.")
                                .font(.callout).foregroundStyle(.secondary)
                            ForEach(item.detection.candidates) { candidate in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(candidate.ide.displayName).font(.system(size: 13, weight: .semibold))
                                            Text(candidate.projectKind).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if store.installed.contains(candidate.ide) {
                                            Button("Use this target") {
                                                store.setOverride(WorktreeOverride(ide: candidate.ide, targetPath: candidate.target.path), for: item)
                                            }
                                        } else {
                                            Text("Not installed").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(candidate.reason).font(.caption).foregroundStyle(.secondary)
                                    Text(candidate.target.path).font(.caption2.monospaced()).foregroundStyle(.tertiary).textSelection(.enabled)
                                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                            }
                            Text("Inspected \(item.detection.scannedFileCount) entries\(item.detection.wasTruncated ? " · scan limit reached" : "") · no project code is executed")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if let error = store.errorMessage { Text(error).font(.callout).foregroundStyle(.orange).textSelection(.enabled) }
                    }.padding(24)
                }
            } else {
                ContentUnavailableView("Choose a worktree", systemImage: "arrow.triangle.branch",
                                       description: Text("Open a worktree’s actions menu and select Project & detection details."))
            }
        }.frame(minWidth: 480, minHeight: 420)
            .background(WindowVisibilityObserver { visible in
                store.contentVisibilityChanged("details", isVisible: visible)
            }.frame(width: 0, height: 0))
    }
}
