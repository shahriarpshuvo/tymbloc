import ServiceManagement
import SwiftUI
import TymblocCore

struct SettingsView: View {
    enum Page: String, CaseIterable {
        case general = "General", projects = "Projects", music = "Music", assistant = "Assistant"
        var icon: String {
            switch self {
            case .general: "gearshape"
            case .projects: "folder"
            case .music: "music.note"
            case .assistant: "sparkles"
            }
        }
    }

    @AppStorage("settingsPage") private var page = Page.general.rawValue

    var body: some View {
        VStack(spacing: 0) {
            Choices(options: Page.allCases.map { ($0.rawValue, $0.rawValue, $0.icon) }, selection: $page).fixedSize().padding(12)
            switch Page(rawValue: page) ?? .general {
            case .general: GeneralSettings()
            case .projects: ProjectSettings()
            case .music: MusicSettings()
            case .assistant: AssistantSettings()
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ProjectSettings: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var tagName = ""

    var body: some View {
        Form {
            Section("Projects") {
                ForEach(store.plan.projectTree, id: \.project.id) { item in
                    let project = item.project
                    HStack(spacing: 10) {
                        if item.depth > 0 { Color.clear.frame(width: CGFloat(item.depth) * 14, height: 1) }
                        ColorDot(color: bind(project, \.color), name: project.name)
                        TextField("Name", text: bind(project, \.name)).labelsHidden()
                        Menu {
                            Button("No parent") { store.change { $0.setParent(nil, of: project.id) } }
                            Divider()
                            ForEach(store.plan.projects.filter { !store.plan.family(of: project.id).contains($0.id) }) { other in
                                Button(other.name) { store.change { $0.setParent(other.id, of: project.id) } }
                            }
                        } label: {
                            Text(store.plan.project(project.parent).map { "In \($0.name)" } ?? "Put inside")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .foregroundStyle(.secondary)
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
            Section("Tags") {
                ForEach(store.plan.tags) { tag in
                    HStack(spacing: 10) {
                        ColorDot(color: bind(tag, \.color), name: tag.name)
                        TextField("Name", text: bind(tag, \.name)).labelsHidden()
                        Button { store.change { $0.deleteTag(tag.id) } } label: { Image(systemName: "minus.circle").frame(width: 22, height: 22) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Delete \(tag.name)")
                    }
                }
                HStack {
                    TextField("New tag", text: $tagName, prompt: Text("New tag")).labelsHidden().onSubmit(addTag)
                    Button("Add", action: addTag).disabled(tagName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        store.change { _ = $0.projectID(named: name) }
        name = ""
    }

    private func addTag() {
        store.change { _ = $0.tagID(named: tagName) }
        tagName = ""
    }

    private func bind<T>(_ tag: Tag, _ path: WritableKeyPath<Tag, T>) -> Binding<T> {
        Binding(get: { (store.plan.tags.first { $0.id == tag.id } ?? tag)[keyPath: path] }, set: { value in
            store.change {
                guard let i = $0.tags.firstIndex(where: { $0.id == tag.id }) else { return }
                $0.tags[i][keyPath: path] = value
            }
        })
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
    @State private var copied = false

    private var command: String {
        "claude mcp add --scope user tymbloc -- \(Bundle.main.executablePath ?? "") --mcp"
    }

    var body: some View {
        @Bindable var assistant = assistant
        return Form {
            Section("AI service") {
                Picker("Service", selection: Binding(get: { assistant.provider }, set: { assistant.choose($0); key = ""; problem = nil })) {
                    ForEach(Provider.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if assistant.provider == .other {
                    TextField("Address", text: $assistant.address, prompt: Text("https://openrouter.ai/api/v1"))
                    Text("Any service that works like the OpenAI chat API, for example OpenRouter, Groq, or Ollama on this Mac.").foregroundStyle(.secondary)
                }
                if assistant.hasKey {
                    HStack {
                        Label("Key saved in your Keychain", systemImage: "checkmark.circle.fill")
                        Spacer()
                        Button("Remove") { _ = assistant.setKey(nil) }
                    }
                } else {
                    HStack {
                        SecureField("API key", text: $key, prompt: Text(assistant.provider == .other ? "Leave empty if not needed" : "Paste your key")).onSubmit(save)
                        Button("Save", action: save).disabled(key.isEmpty)
                    }
                }
                if let problem { Text(problem).foregroundStyle(.red) }
                HStack {
                    TextField("Model", text: Binding(get: { assistant.model }, set: assistant.choose(model:)), prompt: Text("Choose a model"))
                    if assistant.isLoadingModels {
                        ProgressView().controlSize(.small)
                    } else if assistant.models.isEmpty {
                        Button("Get List") { Task { await assistant.loadModels() } }
                            .disabled(!assistant.hasKey && assistant.provider != .other)
                    } else {
                        Menu("Choose") { ForEach(assistant.models, id: \.self) { id in Button(id) { assistant.choose(model: id) } } }.fixedSize()
                    }
                }
                if let problem = assistant.modelProblem { Text(problem).foregroundStyle(.red) }
                Text("What you type to the assistant, and the day it plans, are sent to this service and billed to your key.").foregroundStyle(.secondary)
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
    @AppStorage("look") private var look = Look.system.rawValue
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
            Section("Look") {
                Picker("Appearance", selection: $look) { ForEach(Look.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) } }
                    .pickerStyle(.segmented)
                    .onChange(of: look) { Look.apply() }
            }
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
            Section("Daily goal") {
                Picker("Deep work for a day", selection: bind(\.deepGoal)) {
                    ForEach(Array(stride(from: 30, through: 960, by: 30)), id: \.self) { Text(Wording.length($0)).tag($0) }
                }
                Text("A day counts for your streak when its deep work reaches this goal. Days you turn off are skipped.").foregroundStyle(.secondary)
            }
            Section("Timer") {
                Picker("Direction", selection: bind(\.countsDown)) {
                    Text("Counts up").tag(false)
                    Text("Counts down").tag(true)
                }
                Text(store.plan.preferences.countsDown
                    ? "It runs for one session, then a break. It always stops when the block ends."
                    : "It adds up the time you really work in a block, and stops when the block ends.").foregroundStyle(.secondary)
                Toggle("Start by itself when a deep work block begins", isOn: Binding(get: { store.plan.preferences.autoStarts }, set: { on in
                    UserDefaults.standard.set(store.current?.id, forKey: "autoStarted")
                    store.change { $0.preferences.autoStarts = on }
                }))
                Picker(store.plan.preferences.countsDown ? "Session" : "Remind me to rest after", selection: bind(\.focusMinutes)) {
                    ForEach([15, 25, 30, 45, 50, 60, 75, 90, 120], id: \.self) { Text(Wording.length($0)).tag($0) }
                }
                Picker("Break", selection: bind(\.breakMinutes)) {
                    Text("None").tag(0)
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text(Wording.length($0)).tag($0) }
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
                Toggle("Sync my Macs with iCloud Drive", isOn: Binding(get: { store.usesCloud }, set: store.setCloud))
                    .disabled(!FileManager.default.fileExists(atPath: Store.cloudDrive.path))
                    .help("Turn this on in Tymbloc on each Mac that uses the same Apple Account")
                if store.usesCloud, store.cloudError == nil {
                    Text(store.lastSync.map { "Last synced at \($0.formatted(date: .omitted, time: .shortened)). Changes reach your other Macs in about a minute." } ?? "Syncing")
                        .foregroundStyle(.secondary)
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
