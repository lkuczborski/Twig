import AppKit
import Combine
import Observation
import Sparkle

/// Sparkle owns checking, verification, installation, and the saved update choices.
/// This wrapper reflects its state and keeps scheduled updates quiet: Twig has no
/// Dock icon, so a found update waits in the menu instead of opening behind other apps.
@MainActor
@Observable
final class UpdateService: NSObject {
    enum Notice: Equatable {
        /// Found by a scheduled check; choosing it opens Sparkle's release notes window.
        case available(version: String)
        /// Downloaded and verified; it installs when Twig quits or when chosen.
        case readyToInstall(version: String)
    }

    private(set) var notice: Notice?
    private(set) var canCheck = false
    private(set) var checksAutomatically = false
    private(set) var installsAutomatically = false

    /// Closes the menu panel, which floats above ordinary windows, before Sparkle shows one.
    @ObservationIgnored var willShowUpdateWindow: () -> Void = {}
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var installNow: (() -> Void)?
    @ObservationIgnored private var observations: Set<AnyCancellable> = []

    /// Development bundles carry no feed, so they never contact GitHub or replace themselves.
    var isConfigured: Bool { controller != nil }

    override init() {
        super.init()
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        let updater = controller.updater
        // Sparkle changes these on the main thread, including from its own windows.
        updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] value in MainActor.assumeIsolated { self?.canCheck = value } }.store(in: &observations)
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .sink { [weak self] value in MainActor.assumeIsolated { self?.checksAutomatically = value } }.store(in: &observations)
        updater.publisher(for: \.automaticallyDownloadsUpdates)
            .sink { [weak self] value in MainActor.assumeIsolated { self?.installsAutomatically = value } }.store(in: &observations)
    }

    func start() { controller?.startUpdater() }

    @objc func checkForUpdates() {
        guard let controller, canCheck else { return }
        willShowUpdateWindow()
        controller.updater.checkForUpdates()
    }

    func setChecksAutomatically(_ enabled: Bool) { controller?.updater.automaticallyChecksForUpdates = enabled }
    func setInstallsAutomatically(_ enabled: Bool) { controller?.updater.automaticallyDownloadsUpdates = enabled }

    /// Acts on the notice in the menu.
    func showUpdate() {
        if let installNow { installNow() } else { checkForUpdates() }
    }
}

extension UpdateService: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { canCheck }
}

extension UpdateService: SPUUpdaterDelegate {
    /// Twig can run for weeks without quitting, so a downloaded update is also offered in the menu.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        installNow = immediateInstallHandler
        notice = .readyToInstall(version: item.displayVersionString)
        return true
    }
}

extension UpdateService: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        notice = handleShowingUpdate ? nil : .available(version: update.displayVersionString)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { notice = nil }
    func standardUserDriverWillFinishUpdateSession() { notice = nil }
}
