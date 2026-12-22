import SwiftUI

struct UpdateSettingsSection: View {
    let updates: UpdateService

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(short) (\(build))"
    }

    var body: some View {
        Section("Updates") {
            LabeledContent("Version", value: version)
            Toggle("Check for updates automatically", isOn: Binding(
                get: { updates.checksAutomatically }, set: { updates.setChecksAutomatically($0) }
            ))
            .disabled(!updates.isConfigured)
            Toggle("Download and install updates automatically", isOn: Binding(
                get: { updates.installsAutomatically }, set: { updates.setInstallsAutomatically($0) }
            ))
            .disabled(!updates.isConfigured || !updates.checksAutomatically)
            Button("Check for Updates…") { updates.checkForUpdates() }.disabled(!updates.canCheck)
            Text(updates.isConfigured
                 ? "Twig checks GitHub once a day and shows a new version in its menu. Automatic updates install when you quit Twig, or right away from the menu."
                 : "Updates are off in development builds.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
