import AppKit
import os
import WidgetKit

/// Owns the `caffeinate` process and is the single source of truth for the session.
@Observable
final class SessionManager {
    private(set) var session: ActiveSession?

    /// Applied immediately to a running session.
    var options: SessionOptions {
        didSet {
            guard options != oldValue else { return }
            defaults.set(try? JSONEncoder().encode(options), forKey: Keys.options)
            if var session {
                session.options = options
                run(session)
            }
        }
    }

    /// Used by "Start" in the menu, the window and the widget.
    var defaultDuration: SessionDuration {
        didSet {
            guard defaultDuration != oldValue else { return }
            defaults.set(defaultDuration.rawMinutes, forKey: Keys.defaultMinutes)
            publish()
        }
    }

    /// Durations of the "Custom 1…3" Control Center controls.
    private(set) var controlDurations: [SessionDuration] {
        didSet {
            guard controlDurations != oldValue else { return }
            defaults.set(controlDurations.map(\.rawMinutes), forKey: Keys.controlMinutes)
            publish()
        }
    }

    /// Called after every session change, for UI that isn't SwiftUI.
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var process: Process?
    /// Bumped whenever the process is replaced, so a stale exit is ignored.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var expiryTimer: Timer?
    @ObservationIgnored private var revision = SharedStore.load().revision
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let logger = Logger(subsystem: AppGroup.appBundleIdentifier, category: "session")

    private enum Keys {
        static let options = "sessionOptions"
        static let defaultMinutes = "defaultDurationMinutes"
        static let controlMinutes = "controlDurationMinutes"
    }

    init() {
        options = defaults.data(forKey: Keys.options)
            .flatMap { try? JSONDecoder().decode(SessionOptions.self, from: $0) } ?? SessionOptions()
        defaultDuration = (defaults.object(forKey: Keys.defaultMinutes) as? Int)
            .map(SessionDuration.init(rawMinutes:)) ?? .minutes(60)
        let savedControls = (defaults.array(forKey: Keys.controlMinutes) as? [Int] ?? [])
            .map(SessionDuration.init(rawMinutes:))
        controlDurations = SessionDuration.defaultControlDurations.enumerated().map { index, fallback in
            index < savedControls.count && savedControls[index] != .indefinite ? savedControls[index] : fallback
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.resyncAfterWake() }
        }
        // Clears whatever a previous run left behind (e.g. after a crash).
        publish()
    }

    /// Starts a session, or changes the running one so it lasts `duration` from now.
    func start(_ duration: SessionDuration? = nil) {
        let now = Date()
        let duration = duration ?? defaultDuration
        let endsAt = duration.timeInterval.map(now.addingTimeInterval)
        run(ActiveSession(
            startedAt: session?.startedAt ?? now, endsAt: endsAt, duration: duration, options: options))
    }

    func setControlDuration(_ duration: SessionDuration, at slot: Int) {
        guard controlDurations.indices.contains(slot), duration != .indefinite else { return }
        controlDurations[slot] = duration
    }

    func stop() {
        guard session != nil else { return }
        terminateProcess()
        session = nil
        publish()
    }

    // MARK: - Process

    private func run(_ newSession: ActiveSession) {
        terminateProcess()

        var arguments = newSession.options.caffeinateFlags
        // caffeinate exits with us, so a crash can never leave the Mac awake forever.
        arguments += ["-w", String(ProcessInfo.processInfo.processIdentifier)]
        if let endsAt = newSession.endsAt {
            let remaining = Int(endsAt.timeIntervalSinceNow.rounded(.up))
            guard remaining > 0 else {
                session = nil
                publish()
                return
            }
            arguments += ["-t", String(remaining)]
            let timer = Timer(timeInterval: TimeInterval(remaining), repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
            RunLoop.main.add(timer, forMode: .common)
            expiryTimer = timer
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = arguments
        let generation = generation
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.processExited(generation: generation) }
        }

        do {
            try process.run()
            self.process = process
            session = newSession
            logger.notice("caffeinate \(arguments.joined(separator: " "), privacy: .public)")
        } catch {
            logger.error("Could not launch caffeinate: \(error.localizedDescription, privacy: .public)")
            expiryTimer?.invalidate()
            expiryTimer = nil
            session = nil
        }
        publish()
    }

    private func terminateProcess() {
        generation += 1
        expiryTimer?.invalidate()
        expiryTimer = nil
        process?.terminate()
        process = nil
    }

    /// caffeinate ended on its own: its timeout elapsed, or something killed it.
    private func processExited(generation exited: Int) {
        guard exited == generation else { return }
        process = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
        session = nil
        publish()
    }

    /// Timers and caffeinate's timeout don't advance while the Mac sleeps,
    /// so line both up with the wall-clock end date again.
    private func resyncAfterWake() {
        guard let session, session.endsAt != nil else { return }
        run(session)
    }

    // MARK: - Publishing

    private func publish() {
        revision += 1
        let snapshot = SessionSnapshot(
            revision: revision, session: session, defaultDuration: defaultDuration,
            controlDurations: controlDurations)
        do {
            try SharedStore.save(snapshot)
        } catch {
            logger.error("Could not write widget state: \(error.localizedDescription, privacy: .public)")
        }
        WidgetCenter.shared.reloadAllTimelines()
        if #available(macOS 26.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        onChange?()
    }
}

extension ActiveSession {
    /// "Until stopped" or a countdown such as "1:04:59".
    func remainingText(at date: Date = Date()) -> String {
        guard let endsAt else { return "Until stopped" }
        let seconds = max(0, Int(endsAt.timeIntervalSince(date).rounded()))
        return Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond)) + " left"
    }
}
