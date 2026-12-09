import SwiftUI

struct MainView: View {
    @Bindable var sessions: SessionManager
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                statusRow
                Picker("Duration", selection: durationSelection) {
                    ForEach(SessionDuration.presets, id: \.self) { duration in
                        Text(duration.label).tag(duration)
                    }
                }
            } header: {
                Text("Session")
            } footer: {
                Text("Choosing a duration while a session is running restarts it with that duration.")
            }

            Section("Prevent") {
                Toggle("Display sleep", isOn: $sessions.options.keepDisplayAwake)
                Toggle("Disk sleep", isOn: $sessions.options.preventDiskSleep)
                Toggle("System sleep on AC power", isOn: $sessions.options.preventSystemSleepOnAC)
            }

            Section {
                LabeledContent("Keep Awake", value: SessionDuration.indefinite.label)
                ForEach(sessions.controlDurations.indices, id: \.self) { slot in
                    LabeledContent("Custom \(slot + 1)") {
                        Stepper("\(controlMinutes(slot) / 60) hr", value: controlPart(slot, unit: 60), in: 0...24)
                        Stepper("\(controlMinutes(slot) % 60) min", value: controlPart(slot, unit: 1), in: 0...55, step: 5)
                    }
                }
            } header: {
                Text("Control Center")
            } footer: {
                Text("NonSleeper offers four controls in Control Center: Keep Awake, which runs until you turn it off, and Custom 1–3 with the durations set here.")
            }

            Section {
                Toggle("Show menu bar icon", isOn: $settings.showMenuBarIcon)
                Toggle("Launch at login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }))
            } header: {
                Text("App")
            } footer: {
                Text("NonSleeper keeps running after you close this window. Open the app again to bring the window back, or add the NonSleeper widget to control sessions from the desktop or Notification Center.")
            }

            Section {
                Button("Quit NonSleeper", role: .destructive) { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var statusRow: some View {
        HStack(spacing: 12) {
            Image(systemName: sessions.session == nil ? "cup.and.saucer" : "cup.and.saucer.fill")
                .font(.system(size: 28))
                .foregroundStyle(sessions.session == nil ? Color.secondary : Color.accentColor)
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(sessions.session == nil ? "Sleep allowed" : "Keeping your Mac awake")
                    .font(.headline)
                if let session = sessions.session {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(session.remainingText(at: context.date))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                } else {
                    Text("No session is running")
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if sessions.session == nil {
                Button("Start") { sessions.start() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Stop") { sessions.stop() }
            }
        }
        .padding(.vertical, 4)
    }

    private func controlMinutes(_ slot: Int) -> Int {
        sessions.controlDurations[slot].rawMinutes
    }

    /// Binds the hours (`unit` 60) or minutes (`unit` 1) part of a custom control's duration.
    private func controlPart(_ slot: Int, unit: Int) -> Binding<Int> {
        Binding(
            get: { unit == 60 ? controlMinutes(slot) / 60 : controlMinutes(slot) % 60 },
            set: { value in
                let total = unit == 60 ? value * 60 + controlMinutes(slot) % 60
                                       : (controlMinutes(slot) / 60) * 60 + value
                // A custom control always has a duration; "indefinitely" is the Keep Awake control.
                sessions.setControlDuration(.minutes(max(total, 5)), at: slot)
            })
    }

    /// Picking a duration sets the default and, mid-session, changes the session.
    private var durationSelection: Binding<SessionDuration> {
        Binding(
            get: { sessions.defaultDuration },
            set: { duration in
                sessions.defaultDuration = duration
                if sessions.session != nil { sessions.start(duration) }
            })
    }
}
