import ServiceManagement
import SwiftUI
import TymblocCore

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Voice.self) private var voice
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private let choices = [0, 1, 2, 3, 5, 10, 15, 20, 25, 30, 45, 60]

    private func bind<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(
            get: { store.plan.preferences[keyPath: path] },
            set: { value in store.change { $0.preferences[keyPath: path] = value } }
        )
    }

    var body: some View {
        let alerts = store.plan.preferences.alerts
        Form {
            Section("Alerts for every block") {
                ForEach(alerts, id: \.self) { value in
                    HStack {
                        Picker("Alert", selection: Binding(
                            get: { value },
                            set: { new in set(alerts.map { $0 == value ? new : $0 }) }
                        )) {
                            ForEach(choices.filter { $0 == value || !alerts.contains($0) }, id: \.self) {
                                Text(Wording.lead($0)).tag($0)
                            }
                        }
                        Button { set(alerts.filter { $0 != value }) } label: {
                            Image(systemName: "minus.circle").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove alert, \(Wording.lead(value))")
                    }
                }
                if alerts.isEmpty {
                    Text("No alerts. Blocks will start silently.").foregroundStyle(.secondary)
                }
                if alerts.count < 5, let free = [5, 0, 30, 10, 15].first(where: { !alerts.contains($0) }) {
                    Button("Add Alert") { set(alerts + [free]) }
                }
            }
            Section("Voice") {
                Toggle("Speak reminders aloud", isOn: bind(\.speaks))
                Group {
                    Picker("Voice", selection: Binding(
                        get: { voice.selected },
                        set: { id in
                            store.change { $0.preferences.voice = id }
                            voice.preview(Voice.sample)
                            voice.prepare()
                        }
                    )) {
                        ForEach(Voice.choices, id: \.id) { Text($0.name).tag($0.id) }
                    }
                    Slider(value: bind(\.volume), in: 0.1...1) { Text("Volume") }
                    HStack {
                        Button("Hear a Sample") { voice.preview(Voice.sample) }
                        if voice.isLoadingPreview { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(!store.plan.preferences.speaks)
                voiceStatus
            }
            Section {
                Toggle("Open Tymbloc at login", isOn: Binding(get: { opensAtLogin }, set: setLogin))
                if let loginError { Text(loginError).foregroundStyle(.red) }
                if store.notificationsBlocked {
                    HStack {
                        Text("Notifications are turned off")
                        Spacer()
                        Button("Open System Settings", action: openNotificationSettings)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    @ViewBuilder
    private var voiceStatus: some View {
        switch voice.status {
        case .ready:
            EmptyView()
        case .preparing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Getting the voice ready. The first time takes a few minutes.").foregroundStyle(.secondary)
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 6) {
                Text("The voice could not load, so the basic Mac voice is used for now. \(reason)").foregroundStyle(.red)
                Button("Try Again") { voice.prepare(retry: true) }
            }
        }
    }

    private func set(_ alerts: [Int]) {
        store.change { $0.preferences.alerts = Array(Set(alerts)).sorted(by: >) }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
