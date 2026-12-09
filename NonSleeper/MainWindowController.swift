import AppKit
import SwiftUI

/// The main window. The Dock icon exists exactly as long as this window is open.
final class MainWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow

    init(sessions: SessionManager, settings: AppSettings) {
        let hosting = NSHostingController(rootView: MainView(sessions: sessions, settings: settings))
        window = NSWindow(contentViewController: hosting)
        window.title = "NonSleeper"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        super.init()
        window.delegate = self
        window.center()
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
