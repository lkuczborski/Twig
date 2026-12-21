import AppKit
import SwiftUI

/// AppKit owns the menu-bar lifecycle; every window's content is native SwiftUI.
@main
@MainActor
struct TwigApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = TwigAppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class TwigAppDelegate: NSObject, NSApplicationDelegate {
    private let store = TwigStore()
    private let updates = UpdateService()
    private var menuController: MenuBarPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
#if TWIG_PREVIEW
        NSApp.setActivationPolicy(PreviewEnvironment.showsWindow ? .regular : .accessory)
#else
        NSApp.setActivationPolicy(.accessory)
#endif
        let controller = MenuBarPanelController(store: store, updates: updates)
        menuController = controller
        installMainMenu(controller: controller)
#if TWIG_PREVIEW
        if PreviewEnvironment.showsWindow { controller.showPreview() }
#endif
        if !store.preferences.hasCompletedWelcome { controller.showWelcome() }
        updates.start()
    }

    private func installMainMenu(controller: MenuBarPanelController) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Twig")
        let checkForUpdates = NSMenuItem(title: "Check for Updates…", action: #selector(UpdateService.checkForUpdates), keyEquivalent: "")
        checkForUpdates.target = updates
        appMenu.addItem(checkForUpdates)
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(MenuBarPanelController.showSettings), keyEquivalent: ",")
        settings.target = controller
        appMenu.addItem(settings)
        let welcome = NSMenuItem(title: "Welcome to Twig…", action: #selector(MenuBarPanelController.showWelcome), keyEquivalent: "")
        welcome.target = controller
        appMenu.addItem(welcome)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Twig", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        menu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"),
                                    ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                                    ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            editMenu.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        editItem.submenu = editMenu
        menu.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        menu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = menu
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { menuController?.shutdown() }
}
