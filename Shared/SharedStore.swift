import Foundation

nonisolated enum AppGroup {
    static let appBundleIdentifier = "com.kuneberg.nonsleeper"

    /// Injected into both Info.plists from the `APP_GROUP_ID` build setting.
    static let identifier = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? ""

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}

/// The session snapshot file shared between the app (writer) and the widget (reader).
nonisolated enum SharedStore {
    private static var fileURL: URL? {
        AppGroup.containerURL?.appendingPathComponent("session.json")
    }

    static func load() -> SessionSnapshot {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(SessionSnapshot.self, from: data)
        else { return SessionSnapshot() }
        return snapshot
    }

    static func save(_ snapshot: SessionSnapshot) throws {
        guard let fileURL else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: fileURL, options: .atomic)
    }
}
