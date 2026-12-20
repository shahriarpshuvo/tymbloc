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
    @AppStorage("tab") private var savedTab = Tab.calendar.rawValue
    @AppStorage("showsSidebar") private var showsSidebar = true
    @AppStorage("sidebarTab") private var sidebarTab = Sidebar.Tab.inbox.rawValue
    @AppStorage("sidebarWidth") private var sidebarWidth = 270.0
    @AppStorage("inspectorWidth") private var inspectorWidth = 300.0

    private var tab: Tab { Tab(rawValue: savedTab) ?? .calendar }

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
