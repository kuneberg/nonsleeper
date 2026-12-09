import AppIntents
import AppKit

struct StartSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Keep-Awake Session"
    static let description = IntentDescription("Starts a NonSleeper session, or changes the running one.")

    /// `0` keeps the Mac awake until the session is stopped.
    @Parameter(title: "Minutes", default: 60)
    var minutes: Int

    init() {}

    init(_ duration: SessionDuration) {
        minutes = duration.rawMinutes
    }

    func perform() async throws -> some IntentResult {
        await CommandSender.send(SessionCommand(.start(SessionDuration(rawMinutes: minutes))))
        return .result()
    }
}

struct StopSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Keep-Awake Session"
    static let description = IntentDescription("Stops the running NonSleeper session.")

    func perform() async throws -> some IntentResult {
        await CommandSender.send(SessionCommand(.stop))
        return .result()
    }
}

/// The widget can't run caffeinate itself (its process is short-lived and sandboxed),
/// so it hands the command to the app, launching it in the background if needed.
enum CommandSender {
    static func send(_ command: SessionCommand) async {
        let revisionBefore = SharedStore.load().revision
        let url = command.url

        DistributedNotificationCenter.default().postNotificationName(
            SessionCommand.notificationName, object: url.absoluteString, userInfo: nil, deliverImmediately: true)

        // The URL launches the app when it isn't running; a running app
        // ignores it because it already handled the same command ID.
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        _ = try? await NSWorkspace.shared.open(url, configuration: configuration)

        // WidgetKit reloads the timeline when the intent returns, so give the
        // app a moment to publish the new state first.
        for _ in 0..<30 where SharedStore.load().revision == revisionBefore {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
