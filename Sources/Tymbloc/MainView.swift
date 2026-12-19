import SwiftUI
import TymblocCore

struct MainView: View {
    enum Tab: String, CaseIterable { case calendar = "Calendar", board = "Board", progress = "Progress" }

    @Environment(Store.self) private var store
    @AppStorage("tab") private var tab = Tab.calendar
    @AppStorage("showsSidebar") private var showsSidebar = true

    var body: some View {
        VStack(spacing: 0) {
            bar
            SaveWarning().padding(.bottom, 8)
            Divider()
            HStack(spacing: 0) {
                if showsSidebar {
                    Sidebar().frame(width: 250)
                    Divider()
                }
                Group {
                    switch tab {
                    case .calendar: CalendarView()
                    case .board: BoardView()
                    case .progress: ProgressScreen()
                    }
                }
                .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                if let task = store.plan.task(store.openTask) {
                    Divider()
                    TaskInspector(task: task).id(task.id).frame(width: 290)
                } else if tab == .calendar, let slot = store.selectedSlot {
                    Divider()
                    InspectorView(slot: slot).id(slot.id).frame(width: 290)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: tab) { if tab != .calendar { store.selection = nil } }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Button { showsSidebar.toggle() } label: { Image(systemName: "sidebar.left").frame(width: 22, height: 22) }
                .buttonStyle(.borderless)
                .help(showsSidebar ? "Hide the sidebar" : "Show the sidebar")
                .accessibilityLabel(showsSidebar ? "Hide the sidebar" : "Show the sidebar")
            Picker("View", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Spacer()
            FocusControls(compact: true).fixedSize()
            StreakBadge()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct Sidebar: View {
    @Environment(Store.self) private var store
    @State private var targeted = false

    var body: some View {
        let tasks = store.plan.tasks(in: .brainDump, today: store.today)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Brain Dump").font(.headline)
                AddTaskField(prompt: "What is on your mind?")
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(tasks) { TaskRow(task: $0) }
                        if tasks.isEmpty {
                            Text("Type a thought and press Return. Drag it onto a block when you are ready to do it.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(targeted ? Color.deep.opacity(0.12) : .clear)
            .dropDestination(for: String.self) { ids, _ in
                store.drop(ids, "Move Task") { $0.move($1, to: .brainDump, today: store.today, now: Date()) }
            } isTargeted: { targeted = $0 }
            Divider()
            AssistantBox().frame(height: 290)
        }
    }
}

struct AssistantBox: View {
    @Environment(Assistant.self) private var assistant
    @Environment(\.actions) private var actions
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Assistant").font(.headline)
                Spacer()
                if !assistant.entries.isEmpty {
                    Button("Clear") { assistant.clear() }.buttonStyle(.borderless)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if assistant.entries.isEmpty { intro }
                        ForEach(assistant.entries) { entry($0).id($0.id) }
                        if assistant.isWorking {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Planning").foregroundStyle(.secondary)
                            }
                            .id("working")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: assistant.entries.count) {
                    if let last = assistant.entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            HStack(alignment: .bottom, spacing: 6) {
                TextField("Message", text: $text, prompt: Text("Dump your thoughts here"), axis: .vertical)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .lineLimit(1...5)
                    .onSubmit(send)
                Button { assistant.isWorking ? assistant.stop() : send() } label: {
                    Image(systemName: assistant.isWorking ? "stop.circle.fill" : "arrow.up.circle.fill").font(.title2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.deepText)
                .accessibilityLabel(assistant.isWorking ? "Stop" : "Send")
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
        }
        .padding(12)
    }

    @ViewBuilder
    private var intro: some View {
        if assistant.hasKey {
            Text("Write everything you need to do today. I will turn it into tasks with subtasks and put them in your blocks.")
                .foregroundStyle(.secondary)
        } else {
            Text("Add your Claude API key and I will plan your thoughts into blocks. Without it, each line goes to Brain Dump.")
                .foregroundStyle(.secondary)
            Button("Add API Key") { actions.openSettings() }
        }
    }

    @ViewBuilder
    private func entry(_ entry: Assistant.Entry) -> some View {
        switch entry.role {
        case .user:
            Text(entry.text).padding(8).background(Color.deep.opacity(0.15), in: .rect(cornerRadius: 7)).textSelection(.enabled)
        case .assistant:
            Text(entry.text).textSelection(.enabled)
        case .action:
            Label(entry.text, systemImage: "checkmark").font(.callout).foregroundStyle(.secondary)
        case .problem:
            Label(entry.text, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.red)
        }
    }

    private func send() {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !assistant.isWorking else { return }
        assistant.send(clean)
        text = ""
    }
}

struct BoardView: View {
    @Environment(Store.self) private var store
    @AppStorage("showsSidebar") private var showsSidebar = true
    @State private var hidden: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Board").font(.title2.bold())
                Spacer()
                Menu {
                    ForEach(store.plan.projects) { project in
                        Toggle(project.name, isOn: Binding(
                            get: { !hidden.contains(project.id) },
                            set: { on in if on { hidden.remove(project.id) } else { hidden.insert(project.id) } }
                        ))
                    }
                    Divider()
                    Button("Show All") { hidden = [] }
                } label: {
                    Text(hidden.isEmpty ? "All Projects" : "\(store.plan.projects.count - hidden.count) of \(store.plan.projects.count) Projects")
                }
                .fixedSize()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            GeometryReader { box in
                let columns = Column.allCases.filter { $0 != .brainDump || !showsSidebar }
                let width = (box.size.width - CGFloat(columns.count - 1) * 12) / CGFloat(columns.count)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(columns, id: \.self) {
                            BoardColumn(column: $0, hidden: hidden).frame(width: max(220, width), height: box.size.height)
                        }
                    }
                }
                .scrollIndicators(width < 220 ? .automatic : .hidden)
            }
            .padding([.horizontal, .bottom], 16)
        }
    }
}

private struct BoardColumn: View {
    @Environment(Store.self) private var store
    let column: Column
    let hidden: Set<String>
    @State private var targeted = false

    var body: some View {
        let tasks = store.plan.tasks(in: column, today: store.today).filter { !hidden.contains($0.project ?? "") }
        let total = tasks.compactMap(\.minutes).reduce(0, +)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(column.title).font(.headline)
                Text("\(tasks.count)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if total > 0 { Text(Wording.length(total)).foregroundStyle(.secondary).monospacedDigit() }
            }
            if column != .done { AddTaskField(column: column) }
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(tasks) { task in
                        TaskRow(task: task, showsPlace: true)
                            .padding(10)
                            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(store.openTask == task.id ? Color.deepText : Color.primary.opacity(0.1), lineWidth: store.openTask == task.id ? 2 : 1))
                    }
                    if tasks.isEmpty {
                        Text(empty).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(targeted ? Color.deep.opacity(0.15) : Color.primary.opacity(0.04), in: .rect(cornerRadius: 10))
        .dropDestination(for: String.self) { ids, _ in
            store.drop(ids, "Move Task") { $0.move($1, to: column, today: store.today, now: Date()) }
        } isTargeted: { targeted = $0 }
    }

    private var empty: String {
        switch column {
        case .brainDump: "Nothing on your mind."
        case .planned: "Nothing planned. Drag a task here to give it a block today."
        case .doing: "Drag a task here when you start it."
        case .done: "Finished tasks from the last 7 days show here."
        }
    }
}
