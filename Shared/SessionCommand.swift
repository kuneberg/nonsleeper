import Foundation

/// A request to the app, sent by the widget either as a distributed notification
/// (app already running) or as a `nonsleeper://` URL (which also launches the app).
nonisolated struct SessionCommand: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        /// Starts a session, or changes the running one to this duration.
        case start(SessionDuration)
        case stop
    }

    static let notificationName = Notification.Name("com.kuneberg.nonsleeper.command")
    static let urlScheme = "nonsleeper"

    var action: Action
    /// Lets the app drop a command it receives over both channels.
    var id = UUID().uuidString

    init(_ action: Action) {
        self.action = action
    }

    init?(url: URL) {
        guard url.scheme == Self.urlScheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        let query = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { first, _ in first })

        switch components.host {
        case "start":
            guard let minutes = query["minutes"].flatMap(Int.init) else { return nil }
            action = .start(SessionDuration(rawMinutes: minutes))
        case "stop":
            action = .stop
        default:
            return nil
        }
        if let id = query["id"], !id.isEmpty { self.id = id }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.urlScheme
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        switch action {
        case .start(let duration):
            components.host = "start"
            components.queryItems?.append(URLQueryItem(name: "minutes", value: String(duration.rawMinutes)))
        case .stop:
            components.host = "stop"
        }
        // Scheme, host and query are all set, so this cannot fail.
        return components.url!
    }
}
