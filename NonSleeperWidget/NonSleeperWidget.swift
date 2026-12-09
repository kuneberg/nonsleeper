import SwiftUI
import WidgetKit

@main
struct NonSleeperWidgetBundle: WidgetBundle {
    var body: some Widget {
        SessionWidget()
        if #available(macOS 26.0, *) {
            SessionControls().body
        }
    }
}

struct SessionEntry: TimelineEntry {
    var date: Date
    var session: ActiveSession?
    var defaultDuration: SessionDuration
}

struct SessionTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SessionEntry {
        SessionEntry(date: .now, session: nil, defaultDuration: .minutes(60))
    }

    func getSnapshot(in context: Context, completion: @escaping (SessionEntry) -> Void) {
        completion(entries(at: .now)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SessionEntry>) -> Void) {
        // The app reloads the timeline on every change; the only thing
        // the widget has to predict itself is a timed session running out.
        completion(Timeline(entries: entries(at: .now), policy: .never))
    }

    private func entries(at date: Date) -> [SessionEntry] {
        let snapshot = SharedStore.load()
        let session = snapshot.runningSession(at: date)
        var entries = [SessionEntry(date: date, session: session, defaultDuration: snapshot.defaultDuration)]
        if let endsAt = session?.endsAt {
            entries.append(SessionEntry(date: endsAt, session: nil, defaultDuration: snapshot.defaultDuration))
        }
        return entries
    }
}

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SessionWidget", provider: SessionTimelineProvider()) { entry in
            SessionWidgetView(entry: entry)
                // macOS puts an opaque plate behind third-party widgets, so a translucent
                // background can't show the desktop; only the Clear/Tinted styles do.
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("NonSleeper")
        .description("Start, stop or change a keep-awake session.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SessionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: SessionEntry

    private static let quickDurations: [SessionDuration] = [.minutes(15), .minutes(60), .minutes(120), .indefinite]

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading) {
                    status
                    Spacer(minLength: 0)
                    toggleButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.session == nil ? "Start for" : "Change to")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        GridRow {
                            durationButton(Self.quickDurations[0])
                            durationButton(Self.quickDurations[1])
                        }
                        GridRow {
                            durationButton(Self.quickDurations[2])
                            durationButton(Self.quickDurations[3])
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        default:
            VStack(alignment: .leading) {
                status
                Spacer(minLength: 0)
                toggleButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: entry.session == nil ? "cup.and.saucer" : "cup.and.saucer.fill")
                .font(.title2)
                .foregroundStyle(entry.session == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                // In the Clear and Tinted styles the system drops the background for
                // Liquid Glass and renders the widget in two tones; this picks the accent one.
                .widgetAccentable()
            Text(entry.session == nil ? "Sleep allowed" : "Keeping awake")
                .font(.headline)
            if let session = entry.session {
                if let endsAt = session.endsAt, endsAt > entry.date {
                    Text(timerInterval: entry.date...endsAt, countsDown: true)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else {
                    Text("Until stopped")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var toggleButton: some View {
        if entry.session == nil {
            Button(intent: StartSessionIntent(entry.defaultDuration)) {
                Label("Start · \(entry.defaultDuration.shortLabel)", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button(intent: StopSessionIntent()) {
                Label("Stop", systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private func durationButton(_ duration: SessionDuration) -> some View {
        Button(intent: StartSessionIntent(duration)) {
            Text(duration.shortLabel)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(duration.label)
    }
}
