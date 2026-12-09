import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sessions = SessionManager()
    private let settings = AppSettings()
    private lazy var mainWindow = MainWindowController(sessions: sessions, settings: settings)
    private lazy var statusItem = StatusItemController(sessions: sessions) { [weak self] in
        self?.mainWindow.show()
    }
    /// Commands arrive over two channels; each is applied once.
    private var handledCommandIDs: [String] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()

        statusItem.setVisible(settings.showMenuBarIcon)
        settings.onMenuBarIconChange = { [weak self] visible in self?.statusItem.setVisible(visible) }
        sessions.onChange = { [weak self] in self?.statusItem.refreshIcon() }

        DistributedNotificationCenter.default().addObserver(
            forName: SessionCommand.notificationName, object: nil, queue: .main
        ) { [weak self] notification in
            guard let string = notification.object as? String, let url = URL(string: string) else { return }
            MainActor.assumeIsolated { self?.handle(url) }
        }

        // Only a launch by the user opens the window; a launch at login or
        // by the widget stays in the background.
        let isDefaultLaunch = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        if isDefaultLaunch, !wasLaunchedAsLoginItem {
            mainWindow.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        mainWindow.show()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(handle)
    }

    func applicationWillTerminate(_ notification: Notification) {
        sessions.stop()
    }

    private func handle(_ url: URL) {
        guard let command = SessionCommand(url: url), !handledCommandIDs.contains(command.id) else { return }
        handledCommandIDs.append(command.id)
        handledCommandIDs = handledCommandIDs.suffix(32)

        switch command.action {
        case .start(let duration): sessions.start(duration)
        case .stop: sessions.stop()
        }
    }

    private var wasLaunchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication
        else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Shown only while the main window is open; gives it the standard shortcuts.
    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About NonSleeper",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit NonSleeper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")

        let mainMenu = NSMenu()
        for submenu in [appMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        NSApp.windowsMenu = windowMenu
        return mainMenu
    }
}
