import AppKit

/// The optional menu bar icon and its menu.
final class StatusItemController: NSObject, NSMenuDelegate {
    private let sessions: SessionManager
    private let openMainWindow: () -> Void
    private var statusItem: NSStatusItem?
    private var countdownTimer: Timer?
    private weak var statusLine: NSMenuItem?

    init(sessions: SessionManager, openMainWindow: @escaping () -> Void) {
        self.sessions = sessions
        self.openMainWindow = openMainWindow
    }

    func setVisible(_ visible: Bool) {
        if visible, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
            refreshIcon()
        } else if !visible, let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func refreshIcon() {
        guard let button = statusItem?.button else { return }
        let active = sessions.session != nil
        let image = NSImage(
            systemSymbolName: active ? "cup.and.saucer.fill" : "cup.and.saucer",
            accessibilityDescription: active ? "NonSleeper: keeping awake" : "NonSleeper: idle")
        image?.isTemplate = true
        button.image = image
        button.toolTip = active ? "NonSleeper is keeping your Mac awake" : "NonSleeper"
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        statusLine = status
        menu.addItem(.separator())

        if sessions.session != nil {
            menu.addItem(actionMenuItem("Stop Session") { [sessions] in sessions.stop() })
            menu.addItem(durationSubmenu(title: "Change Duration", checkDefault: false))
        } else {
            let duration = sessions.defaultDuration
            menu.addItem(actionMenuItem("Start Session (\(duration.label))") { [sessions] in sessions.start() })
            menu.addItem(durationSubmenu(title: "Start Session For", checkDefault: true))
        }

        menu.addItem(.separator())
        let options = sessions.options
        menu.addItem(actionMenuItem("Keep Display Awake", checked: options.keepDisplayAwake) { [sessions] in
            sessions.options.keepDisplayAwake.toggle()
        })
        menu.addItem(actionMenuItem("Prevent Disk Sleep", checked: options.preventDiskSleep) { [sessions] in
            sessions.options.preventDiskSleep.toggle()
        })
        menu.addItem(actionMenuItem("Prevent System Sleep on AC Power", checked: options.preventSystemSleepOnAC) { [sessions] in
            sessions.options.preventSystemSleepOnAC.toggle()
        })

        menu.addItem(.separator())
        menu.addItem(actionMenuItem("Open NonSleeper…") { [openMainWindow] in openMainWindow() })
        menu.addItem(actionMenuItem("Quit NonSleeper", keyEquivalent: "q") { NSApp.terminate(nil) })
    }

    private func durationSubmenu(title: String, checkDefault: Bool) -> NSMenuItem {
        let submenu = NSMenu()
        for duration in SessionDuration.presets {
            let checked = checkDefault && duration == sessions.defaultDuration
            submenu.addItem(actionMenuItem(duration.label, checked: checked) { [sessions] in
                sessions.start(duration)
            })
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private var statusText: String {
        guard let session = sessions.session else { return "Sleep allowed" }
        return "Keeping awake · \(session.remainingText())"
    }

    // Keeps the countdown ticking while the menu is open.
    func menuWillOpen(_ menu: NSMenu) {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.statusLine?.title = self.statusText
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    func menuDidClose(_ menu: NSMenu) {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }
}

/// A menu item that runs a closure.
private func actionMenuItem(
    _ title: String, checked: Bool = false, keyEquivalent: String = "", handler: @escaping () -> Void
) -> NSMenuItem {
    let target = ActionTarget(handler)
    let item = NSMenuItem(title: title, action: #selector(ActionTarget.run), keyEquivalent: keyEquivalent)
    item.target = target
    // `target` is weak; the item keeps its handler alive through `representedObject`.
    item.representedObject = target
    item.state = checked ? .on : .off
    return item
}

private final class ActionTarget: NSObject {
    private let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func run() {
        handler()
    }
}
