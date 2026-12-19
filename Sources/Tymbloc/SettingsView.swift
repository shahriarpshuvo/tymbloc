import ServiceManagement
import SwiftUI
import TymblocCore

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Text("General") }
            ProjectSettings().tabItem { Text("Projects") }
            AssistantSettings().tabItem { Text("Assistant") }
        }
        .padding(.top, 12)
    }
}

private struct ProjectSettings: View {
    @Environment(Store.self) private var store
    @State private var name = ""

    var body: some View {
        Form {
            Section {
                ForEach(store.plan.projects) { project in
                    HStack(spacing: 10) {
                        Picker("Colour", selection: bind(project, \.color)) {
                            ForEach(0..<8, id: \.self) { i in
                                Label { Text(Project.colorNames[i]) } icon: { Project.swatch(i) }.tag(i)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        TextField("Name", text: bind(project, \.name)).labelsHidden()
                        Button { store.change { $0.deleteProject(project.id) } } label: {
                            Image(systemName: "minus.circle").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.borderless)
                        .help("Delete. Its tasks are kept without a project.")
                        .accessibilityLabel("Delete \(project.name)")
                    }
                }
                HStack {
                    TextField("New project", text: $name, prompt: Text("New project")).labelsHidden().onSubmit(add)
                    Button("Add", action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        store.change { _ = $0.projectID(named: name) }
        name = ""
    }

    private func bind<T>(_ project: Project, _ path: WritableKeyPath<Project, T>) -> Binding<T> {
        Binding(get: { (store.plan.project(project.id) ?? project)[keyPath: path] }, set: { value in
            store.change {
                guard let i = $0.projects.firstIndex(where: { $0.id == project.id }) else { return }
                $0.projects[i][keyPath: path] = value
            }
        })
    }
}

private struct AssistantSettings: View {
    @Environment(Assistant.self) private var assistant
    @State private var key = ""
    @State private var problem: String?
    @State private var isImporting = false
    @State private var copied = false

    private var command: String {
        "claude mcp add --scope user tymbloc -- \(Bundle.main.executablePath ?? "") --mcp"
    }

    var body: some View {
        Form {
            Section("Claude API key") {
                if assistant.hasKey {
                    HStack {
                        Label("Key saved in your Keychain", systemImage: "checkmark.circle")
                        Spacer()
                        Button("Remove") { _ = assistant.setKey(nil) }
                    }
                } else {
                    SecureField("Key", text: $key, prompt: Text("sk-ant-...")).onSubmit(save)
                    HStack {
                        Button("Save", action: save).disabled(key.isEmpty)
                        Button("Import ANTHROPIC_API_KEY") {
                            isImporting = true
                            Task {
                                problem = await assistant.importKey()
                                isImporting = false
                            }
                        }
                        .help("Reads the variable from your shell")
                        .disabled(isImporting)
                        if isImporting { ProgressView().controlSize(.small) }
                    }
                }
                if let problem { Text(problem).foregroundStyle(.red) }
                Text("What you type to the assistant, and the day it plans, are sent to Claude and billed to your key.")
                    .foregroundStyle(.secondary)
            }
            Section("Claude Code") {
                Text("Run this once in Terminal. Then you can ask Claude Code to add tasks and plan your day.")
                Text(command).font(.callout.monospaced()).textSelection(.enabled)
                Button(copied ? "Copied" : "Copy Command") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                    copied = true
                }
            }
        }
        .formStyle(.grouped)
    }

    private func save() {
        guard !key.isEmpty else { return }
        problem = assistant.setKey(key) ? nil : "The key could not be saved in your Keychain."
        key = ""
    }
}

private struct GeneralSettings: View {
    @Environment(Agenda.self) private var agenda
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
            Section("Focus timer") {
                Picker("Focus", selection: bind(\.focusMinutes)) {
                    ForEach([15, 20, 25, 30, 45, 50, 60, 90], id: \.self) { Text(Wording.length($0)).tag($0) }
                }
                Picker("Break", selection: bind(\.breakMinutes)) {
                    Text("None").tag(0)
                    ForEach([5, 10, 15, 20], id: \.self) { Text(Wording.length($0)).tag($0) }
                }
            }
            Section {
                Toggle("Show events from the Calendar app", isOn: Binding(get: { agenda.isOn }, set: agenda.set))
                if agenda.isBlocked {
                    HStack {
                        Text("Tymbloc is not allowed to read your calendars.")
                        Spacer()
                        Button("Open System Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                        }
                    }
                } else if agenda.isOn {
                    Text("For Google Calendar, add your Google account in System Settings, Internet Accounts.").foregroundStyle(.secondary)
                }
                Toggle("Keep a copy in iCloud Drive", isOn: Binding(get: { store.usesCloud }, set: store.setCloud))
                    .disabled(!FileManager.default.fileExists(atPath: Store.cloudDrive.path))
                    .help("Syncs your plan with Tymbloc on your other Macs")
                    .confirmationDialog("iCloud Drive already has a Tymbloc plan", isPresented: Bindable(store).asksWhichPlan) {
                        Button("Keep This Mac's Plan") { store.useCloud(keepingThisMac: true) }
                        Button("Use the iCloud Plan", role: .destructive) { store.useCloud(keepingThisMac: false) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The one you choose replaces the other.")
                    }
                if let error = store.cloudError { Text("iCloud is not syncing. \(error)").foregroundStyle(.red) }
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
