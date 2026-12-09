import Foundation
import os
import ServiceManagement

@Observable
final class AppSettings {
    var showMenuBarIcon: Bool {
        didSet {
            guard showMenuBarIcon != oldValue else { return }
            UserDefaults.standard.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
            onMenuBarIconChange?(showMenuBarIcon)
        }
    }

    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored var onMenuBarIconChange: ((Bool) -> Void)?

    private enum Keys {
        static let showMenuBarIcon = "showMenuBarIcon"
    }

    init() {
        showMenuBarIcon = UserDefaults.standard.object(forKey: Keys.showMenuBarIcon) as? Bool ?? true
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Logger(subsystem: AppGroup.appBundleIdentifier, category: "settings")
                .error("Launch at login: \(error.localizedDescription, privacy: .public)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
