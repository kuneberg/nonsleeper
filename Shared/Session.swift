import Foundation

/// How long a session keeps the Mac awake.
nonisolated enum SessionDuration: Hashable, Codable, Sendable {
    case indefinite
    case minutes(Int)

    static let presets: [SessionDuration] = [
        .minutes(15), .minutes(30), .minutes(60), .minutes(120), .minutes(240), .minutes(480), .indefinite,
    ]

    /// macOS only shows controls an app declares up front, so the custom
    /// Control Center controls are a fixed set of slots with editable durations.
    static let defaultControlDurations: [SessionDuration] = [.minutes(60), .minutes(120), .minutes(240)]

    /// `0` (or anything non-positive) means indefinite. Used for defaults, URLs and intents.
    init(rawMinutes: Int) {
        self = rawMinutes > 0 ? .minutes(rawMinutes) : .indefinite
    }

    var rawMinutes: Int {
        switch self {
        case .indefinite: 0
        case .minutes(let minutes): minutes
        }
    }

    var timeInterval: TimeInterval? {
        switch self {
        case .indefinite: nil
        case .minutes(let minutes): TimeInterval(minutes * 60)
        }
    }

    var label: String {
        switch self {
        case .indefinite: "Indefinitely"
        case .minutes(let minutes) where minutes % 60 == 0: minutes == 60 ? "1 hour" : "\(minutes / 60) hours"
        case .minutes(let minutes) where minutes < 60: "\(minutes) minutes"
        case .minutes(let minutes): "\(minutes / 60) hr \(minutes % 60) min"
        }
    }

    var shortLabel: String {
        switch self {
        case .indefinite: "∞"
        case .minutes(let minutes) where minutes % 60 == 0: "\(minutes / 60)h"
        case .minutes(let minutes) where minutes < 60: "\(minutes)m"
        case .minutes(let minutes): "\(minutes / 60)h \(minutes % 60)m"
        }
    }
}

/// Which kinds of sleep a session prevents. Idle system sleep is always prevented.
nonisolated struct SessionOptions: Codable, Sendable, Equatable {
    var keepDisplayAwake = true
    var preventDiskSleep = false
    var preventSystemSleepOnAC = false

    var caffeinateFlags: [String] {
        var flags = ["-i"]
        if keepDisplayAwake { flags.append("-d") }
        if preventDiskSleep { flags.append("-m") }
        if preventSystemSleepOnAC { flags.append("-s") }
        return flags
    }
}

nonisolated struct ActiveSession: Codable, Sendable, Equatable {
    var startedAt: Date
    /// `nil` for a session that runs until stopped.
    var endsAt: Date?
    /// What the session was started with; tells the Control Center controls which one is on.
    var duration: SessionDuration
    var options: SessionOptions

    func isRunning(at date: Date) -> Bool {
        endsAt.map { $0 > date } ?? true
    }
}

/// What the app publishes to the widget through the app group container.
nonisolated struct SessionSnapshot: Codable, Sendable, Equatable {
    var revision = 0
    var session: ActiveSession?
    var defaultDuration = SessionDuration.minutes(60)
    /// Durations of the "Custom 1…3" Control Center controls, set in the app.
    var controlDurations = SessionDuration.defaultControlDurations

    func runningSession(at date: Date) -> ActiveSession? {
        session.flatMap { $0.isRunning(at: date) ? $0 : nil }
    }
}
