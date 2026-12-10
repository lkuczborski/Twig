import SwiftUI
import TwigCore

/// Agent tools whose worktrees Twig finds on its own. Each can be switched off.
struct WorktreeSourcesSection: View {
    @Bindable var store: TwigStore

    var body: some View {
        Section("Agent worktrees") {
            ForEach(WorktreeSource.automatic, id: \.self) { source in
                // A plain row keeps the switch centred on the two-line label; a
                // labelled Toggle in a Form aligns it with the first line instead.
                HStack(alignment: .center, spacing: 10) {
                    if source.badge != nil {
                        WorktreeSourceIcon(source: source, image: store.sourceIcon(for: source), size: 24)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "arrow.triangle.branch").frame(width: 24).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.displayName)
                        Text(location(for: source)).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    if store.isSourceEnabled(source) {
                        let count = store.worktreeCount(for: source)
                        Text(count == 0 ? "None found" : count == 1 ? "1 worktree" : "\(count) worktrees")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Toggle(source.displayName, isOn: Binding(get: { store.isSourceEnabled(source) },
                                                             set: { store.setSource(source, enabled: $0) }))
                        .labelsHidden().toggleStyle(.switch)
                }
            }
            Text("Twig reads Git metadata and folder names only. It never opens agent conversations or session logs.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func location(for source: WorktreeSource) -> String {
        switch source {
        case .codex: "\(abbreviated(store.codexHome.path))/worktrees"
        case .claudeCode: "<repository>/.claude/worktrees, found through ~/.claude/projects"
        case .git: "Any other worktree of a repository Twig already knows"
        case .repository: "Added in Your repositories"
        default: store.discoveryOptions.locations(codexHome: store.codexHome).roots(for: source)
            .map { abbreviated($0.path) }.joined(separator: ", ")
        }
    }

    private func abbreviated(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }
}
