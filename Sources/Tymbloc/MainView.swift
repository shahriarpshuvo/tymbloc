import SwiftUI
import TymblocCore

struct MainView: View {
    enum Tab: String, CaseIterable {
        case board = "Board", calendar = "Calendar", progress = "Progress"
        var icon: String {
            switch self {
            case .calendar: "calendar"
            case .board: "rectangle.split.3x1"
            case .progress: "chart.bar.xaxis"
            }
        }
    }

    @Environment(Store.self) private var store
    @AppStorage("tab") private var savedTab = Tab.board.rawValue
    @AppStorage("showsSidebar") private var showsSidebar = true
    @AppStorage("sidebarTab") private var sidebarTab = Sidebar.Tab.inbox.rawValue
    @AppStorage("sidebarWidth") private var sidebarWidth = 270.0
    @AppStorage("inspectorWidth") private var inspectorWidth = 300.0

    private var tab: Tab { Tab(rawValue: savedTab) ?? .board }

    private var hasInspector: Bool {
        store.plan.task(store.openTask) != nil || (tab == .calendar && store.selectedSlot != nil)
    }

    var body: some View {
        GeometryReader { box in
            let room = box.size.width - (hasInspector ? inspectorWidth : 0) - sidebarWidth
            let sidebar = showsSidebar && (room >= 420 || !hasInspector)
            VStack(spacing: 0) {
                SaveWarning().padding(.vertical, 6)
                Rectangle().fill(Color.line).frame(height: 1)
                HStack(spacing: 0) {
                    if sidebar {
                        Sidebar().frame(width: sidebarWidth)
                        Resizer(width: $sidebarWidth, range: 210...460, usual: 270)
                    }
                    Group {
                        switch tab {
                        case .calendar: CalendarView()
                        case .board: BoardView(hidesInbox: sidebar && sidebarTab == Sidebar.Tab.inbox.rawValue)
                        case .progress: ProgressScreen()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.canvas)
                    if hasInspector {
                        Resizer(width: $inspectorWidth, range: 260...520, usual: 300, fromRight: true)
                        Group {
                            if let task = store.plan.task(store.openTask) {
                                TaskInspector(task: task).id(task.id)
                            } else if let slot = store.selectedSlot {
                                InspectorView(slot: slot).id(slot.id)
                            }
                        }
                        .frame(width: inspectorWidth)
                    }
                }
            }
        }
        .background(Color.side)
        .onChange(of: savedTab) { if tab != .calendar { store.selection = nil } }
    }
}

struct AddPopover: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let kind = Binding(get: { store.adding ?? .task }, set: { store.adding = $0 })
        VStack(alignment: .leading, spacing: 14) {
            Choices(options: AddKind.allCases.map { ($0, $0.rawValue, $0.icon) }, selection: kind, fills: true)
            switch kind.wrappedValue {
            case .task: task
            case .block: AddBlockForm { store.adding = nil }
            case .journal:
                JournalLine(day: store.today, startsFocused: true) { store.adding = nil }.padding(10).background(Color.field, in: .rect(cornerRadius: 10))
            }
        }
        .padding(14)
        .frame(width: 350)
    }

    private var task: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Task", text: $text, prompt: Text("Fix the login page #saas 30m"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .fieldBox()
                .focused($focused)
                .onAppear { focused = true }
                .onSubmit { add(.planned) }
            Text("Add #project, @tag, !!! for high priority, and a time.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Brain Dump") { add(.brainDump) }.buttonStyle(SoftButtonStyle())
                Button("Plan Today") { add(.planned) }.buttonStyle(StrongButtonStyle())
            }
            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func add(_ column: Column) {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.quickAdd(text, column: column)
        text = ""
        store.adding = nil
    }
}

struct Sidebar: View {
    enum Tab: String { case inbox, journal, assistant }
    @AppStorage("sidebarTab") private var tab = Tab.inbox.rawValue
    @AppStorage("sidebarWidth") private var width = 270.0

    var body: some View {
        let options: [(value: String, label: String, icon: String?)] = [
            (Tab.inbox.rawValue, "Inbox", "tray"), (Tab.journal.rawValue, "Journal", "book"), (Tab.assistant.rawValue, "Assistant", "sparkles"),
        ]
        VStack(spacing: 0) {
            Choices(options: width < 264 ? options.map { ($0.value, $0.label, nil) } : options, selection: $tab, fills: true)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            switch Tab(rawValue: tab) ?? .inbox {
            case .inbox: Inbox()
            case .journal: JournalView()
            case .assistant: AssistantBox()
            }
        }
        .background(Color.side)
    }
}

private struct Inbox: View {
    @Environment(Store.self) private var store
    @Environment(Assistant.self) private var assistant
    @AppStorage("sidebarTab") private var sidebarTab = Sidebar.Tab.inbox.rawValue
    @State private var targeted = false

    var body: some View {
        let tasks = store.plan.tasks(in: .brainDump, today: store.today)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Brain Dump").font(.headline)
                Text("\(tasks.count)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if !tasks.isEmpty, assistant.isReady {
                    Button {
                        sidebarTab = Sidebar.Tab.assistant.rawValue
                        assistant.send("Plan everything in my brain dump into my blocks for today. Tell me what does not fit.")
                    } label: { Label("Plan", systemImage: "sparkles") }
                        .buttonStyle(SoftButtonStyle())
                        .disabled(assistant.isWorking)
                        .help("Ask the assistant to put these in your blocks")
                }
            }
            .padding(.horizontal, 2)
            AddTaskField(prompt: "What is on your mind?")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(tasks) { TaskRow(task: $0).padding(10).cardBox() }
                    if tasks.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "tray").font(.title2).foregroundStyle(.tertiary)
                            Text("Type a thought and press Return. Drag it onto a block when you are ready to do it.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(targeted ? Color.deep.opacity(0.12) : .clear)
        .dropDestination(for: String.self) { ids, _ in
            store.drop(ids, "Move Task") { $0.move($1, to: .brainDump, today: store.today, now: Date()) }
        } isTargeted: { targeted = $0 }
    }
}

struct AssistantBox: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    @State private var text = ""
    @State private var key = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !assistant.entries.isEmpty {
                HStack {
                    Text(assistant.provider.title).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button { assistant.clear() } label: { Label("New Chat", systemImage: "square.and.pencil") }
                        .buttonStyle(SoftButtonStyle())
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if assistant.entries.isEmpty { assistant.isReady ? AnyView(ideas) : AnyView(setup) }
                        ForEach(assistant.entries) { entry($0).id($0.id) }
                        if assistant.isWorking {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Working on it").foregroundStyle(.secondary)
                            }
                            .id("working")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: assistant.entries.count) {
                    if let last = assistant.entries.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            VStack(alignment: .trailing, spacing: 4) {
                TextField("Message", text: $text, prompt: Text(assistant.isReady ? "Ask, or dump your thoughts" : "Each line becomes a task"), axis: .vertical)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .lineLimit(2...10)
                    .onSubmit(send)
                Button { assistant.isWorking ? assistant.stop() : send() } label: {
                    Image(systemName: assistant.isWorking ? "stop.fill" : "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Color.deep.opacity(assistant.isWorking || !blank ? 1 : 0.4), in: .circle)
                }
                .buttonStyle(.plain)
                .disabled(!assistant.isWorking && blank)
                .accessibilityLabel(assistant.isWorking ? "Stop" : "Send")
            }
            .padding(10)
            .background(Color.card, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.line))
        }
        .padding([.horizontal, .bottom], 10)
    }

    private var blank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var ideas: some View {
        let dump = store.plan.tasks(in: .brainDump, today: store.today).count
        let list = [
            dump > 0 ? ("tray.full", "Plan my brain dump into today") : nil,
            ("calendar.badge.checkmark", "What should I do in my next deep work block?"),
            ("repeat", "Add Gym every Monday and Thursday at 6 PM"),
            ("bell", "Remind me to call home at 7 PM"),
            ("chart.bar", "How was my deep work this week?"),
        ].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 8) {
            Text("What do you want to plan?").font(.headline)
            ForEach(list, id: \.1) { icon, idea in
                Button { assistant.send(idea) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Color.deepText).frame(width: 18)
                        Text(idea).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .background(Color.card, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.line))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect an AI service").font(.headline)
            Text("It plans your thoughts into blocks, adds reminders and answers questions about your day.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Choices(options: Provider.allCases.map { ($0, $0.title, nil) }, selection: Binding(get: { assistant.provider }, set: { assistant.choose($0); key = ""; problem = nil }), fills: true)
            if assistant.provider == .other {
                Button { actions.openSettings() } label: { Text("Enter Address and Model") }.buttonStyle(StrongButtonStyle(wide: true))
            } else if assistant.hasKey {
                if assistant.isLoadingModels {
                    ProgressView().controlSize(.small)
                } else if assistant.models.isEmpty {
                    Button("Choose a Model") { Task { await assistant.loadModels() } }.buttonStyle(StrongButtonStyle(wide: true))
                } else {
                    Menu("Choose a Model") { ForEach(assistant.models, id: \.self) { id in Button(id) { assistant.choose(model: id) } } }
                }
            } else {
                SecureField("API key", text: $key, prompt: Text("Paste your \(assistant.provider.title) API key"))
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .fieldBox()
                    .onSubmit(connect)
                Button("Connect", action: connect).buttonStyle(StrongButtonStyle(wide: true)).disabled(key.isEmpty)
                Text("The key is kept in your Keychain.").font(.callout).foregroundStyle(.secondary)
            }
            if let problem = problem ?? assistant.modelProblem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connect() {
        guard !key.isEmpty else { return }
        problem = assistant.setKey(key) ? nil : "The key could not be saved in your Keychain."
        key = ""
    }

    @ViewBuilder
    private func entry(_ entry: Assistant.Entry) -> some View {
        switch entry.role {
        case .user:
            Text(entry.text)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color.deep.opacity(0.16), in: .rect(cornerRadius: 12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 28)
        case .assistant: Text(entry.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        case .action:
            Label(entry.text, systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(.secondary)
        case .problem:
            VStack(alignment: .leading, spacing: 8) {
                Label(entry.text, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
                if entry.id == assistant.entries.last?.id, let last = assistant.entries.last(where: { $0.role == .user }) {
                    Button { assistant.send(last.text) } label: { Label("Try Again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButtonStyle())
                }
            }
        }
    }

    private func send() {
        guard !blank, !assistant.isWorking else { return }
        assistant.send(text.trimmingCharacters(in: .whitespacesAndNewlines))
        text = ""
    }
}
