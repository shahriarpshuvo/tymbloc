import SwiftUI
import TymblocCore

struct AddTaskField: View {
    @Environment(Store.self) private var store
    var slot: Slot?
    var column = Column.brainDump
    var prompt = "Add a task"
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").foregroundStyle(.secondary)
            TextField("Add a task", text: $text, prompt: Text(prompt))
                .labelsHidden()
                .textFieldStyle(.plain)
                .onSubmit {
                    store.quickAdd(text, to: slot, column: column)
                    text = ""
                }
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
        .help("Add #project and a time, for example: Fix login #product 30m")
    }
}

struct CheckButton: View {
    let done: Bool
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Color.deepText : .secondary)
                .font(.system(size: 15))
                .frame(width: 20, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Mark \(title) as not done" : "Mark \(title) as done")
    }
}

struct TaskRow: View {
    @Environment(Store.self) private var store
    let task: Todo
    var showsPlace = false
    var opens = true
    @State private var hovering = false

    private var place: String? {
        guard showsPlace, let day = task.day.flatMap(Day.init(key:)) else { return nil }
        let block = task.block.flatMap { store.plan.slot(on: day, $0)?.block.title }
        let name = day == store.today ? nil : day.short
        return [name, block].compactMap { $0 }.joined(separator: ", ")
    }

    private var isFocused: Bool { store.plan.timer.map { $0.task == task.id && !$0.isBreak } ?? false }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            CheckButton(done: task.stage == .done, title: task.title) { store.toggleDone(task) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .strikethrough(task.stage == .done)
                    .foregroundStyle(task.stage == .done ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                if hasDetails { details }
                if let place, !place.isEmpty { Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.top, 2)
            Spacer(minLength: 4)
            if task.stage != .done, hovering || isFocused {
                Button { isFocused ? store.controlFocus { $0.stopFocus(now: $1) } : store.startFocus(task.id) } label: {
                    Image(systemName: isFocused ? "stop.fill" : "play.fill").frame(width: 20, height: 20).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.deepText)
                .help(isFocused ? "Stop focus" : "Start focus")
                .accessibilityLabel(isFocused ? "Stop focus" : "Start focus on \(task.title)")
            }
        }
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .onTapGesture { if opens { store.openTask = task.id } }
        .draggable(task.id) { Text(task.title).padding(8).background(.regularMaterial, in: .rect(cornerRadius: 7)) }
        .contextMenu {
            Button("Start Focus") { store.startFocus(task.id) }
            ForEach(Column.allCases.filter { $0 != task.column }, id: \.self) { column in
                Button("Move to \(column.title)") { store.move(task.id, to: column) }
            }
            Divider()
            Button("Delete", role: .destructive) { store.deleteTask(task.id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open") { store.openTask = task.id }
    }

    private var hasDetails: Bool {
        task.project != nil || task.minutes != nil || !task.subtasks.isEmpty
    }

    private var details: some View {
        HStack(spacing: 8) {
            if let project = store.plan.project(task.project) {
                HStack(spacing: 4) {
                    Circle().fill(project.tint).frame(width: 7, height: 7)
                    Text(project.name)
                }
            }
            if let minutes = task.minutes { Text(Wording.length(minutes)).monospacedDigit() }
            if !task.subtasks.isEmpty {
                Label("\(task.subtasks.filter(\.done).count)/\(task.subtasks.count)", systemImage: "checklist")
                    .labelStyle(.titleAndIcon).monospacedDigit()
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

extension Column {
    var title: String {
        switch self {
        case .brainDump: "Brain Dump"
        case .planned: "Planned"
        case .doing: "Doing"
        case .done: "Done"
        }
    }
}

extension Store {
    func move(_ id: String, to column: Column) {
        edit("Move Task") { $0.move(id, to: column, today: today, now: Date()) }
    }

    func drop(_ ids: [String], _ name: String, _ body: (inout Plan, String) -> Void) -> Bool {
        let known = ids.filter { plan.task($0) != nil }
        guard !known.isEmpty else { return false }
        edit(name) { plan in known.forEach { body(&plan, $0) } }
        return true
    }
}

struct ProjectPicker: View {
    @Environment(Store.self) private var store
    @Binding var selection: String?

    var body: some View {
        Picker("Project", selection: $selection) {
            Text("None").tag(String?.none)
            ForEach(store.plan.projects) { project in
                Label { Text(project.name) } icon: { Project.swatch(project.color) }
                    .tag(String?.some(project.id))
            }
        }
    }
}

struct FocusControls: View {
    @Environment(Store.self) private var store
    var compact = false

    var body: some View {
        if let timer = store.plan.timer {
            let left = timer.remaining(at: store.now)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    if !compact { Text(timer.title).lineLimit(1).font(.callout).foregroundStyle(.secondary) }
                    Text(Wording.timer(left)).font(compact ? .body.weight(.semibold) : .title2.weight(.semibold)).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(timer.title), \(Wording.words(max(1, left / 60))) left")
                Spacer(minLength: 0)
                Button { store.controlFocus { $0.toggleFocus(now: $1) } } label: {
                    Image(systemName: timer.resumed == nil ? "play.fill" : "pause.fill").frame(width: 18, height: 18)
                }
                .help(timer.resumed == nil ? "Resume" : "Pause")
                .accessibilityLabel(timer.resumed == nil ? "Resume" : "Pause")
                Button { store.controlFocus { $0.stopFocus(now: $1) } } label: {
                    Image(systemName: "stop.fill").frame(width: 18, height: 18)
                }
                .help(timer.isBreak ? "End the break" : "Stop and save the time")
                .accessibilityLabel(timer.isBreak ? "End the break" : "Stop and save the time")
            }
        } else {
            Button { store.startFocus() } label: {
                Label("Focus \(store.plan.preferences.focusMinutes)m", systemImage: "timer")
            }
            .help("Start a focus timer for the current block")
        }
    }
}

struct StreakBadge: View {
    @Environment(Store.self) private var store
    var body: some View {
        let streak = store.plan.streak(today: store.today).current
        Label("\(streak)", systemImage: streak > 0 ? "flame.fill" : "flame")
            .monospacedDigit()
            .foregroundStyle(streak > 0 ? Color.nowLine : .secondary)
            .help(streak == 0 ? "Finish a task or a focus session to start a streak" : "\(streak) day streak")
            .accessibilityLabel("\(streak) day streak")
    }
}

struct TaskInspector: View {
    @Environment(Store.self) private var store
    let task: Todo
    @State private var step = ""

    private func bind<T>(_ path: WritableKeyPath<Todo, T>) -> Binding<T> {
        Binding(
            get: { store.plan.task(task.id)?[keyPath: path] ?? task[keyPath: path] },
            set: { value in store.updateTask(task.id) { $0[keyPath: path] = value } }
        )
    }

    private var day: Day? { task.day.flatMap(Day.init(key:)) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let slot = store.selectedSlot {
                    Button { store.openTask = nil } label: {
                        Label(Wording.name(slot.block), systemImage: "chevron.left")
                    }
                    .buttonStyle(.borderless)
                } else {
                    Text(task.column.title).foregroundStyle(.secondary)
                }
                Spacer()
                CloseButton { store.openTask = nil; store.selection = nil }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { fields }.padding(16)
            }
            Divider()
            HStack {
                Button(task.stage == .done ? "Reopen" : "Complete") { store.toggleDone(task) }
                Spacer()
                Button("Delete", role: .destructive) { store.deleteTask(task.id) }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var fields: some View {
        TextField("Title", text: bind(\.title), prompt: Text("Task name"), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.title2.bold())
        Form {
            ProjectPicker(selection: bind(\.project))
            Picker("Day", selection: Binding(get: { task.day ?? "" }, set: { key in
                store.edit("Plan Task") { $0.place(task.id, on: Day(key: key), now: Date()) }
            })) {
                Text("Brain Dump").tag("")
                ForEach(days, id: \.self) { Text(label($0)).tag($0.key) }
            }
            if let day {
                Picker("Block", selection: Binding(get: { task.block ?? "" }, set: { id in
                    store.edit("Plan Task") { $0.place(task.id, on: day, block: id, now: Date()) }
                })) {
                    if task.block.flatMap({ store.plan.slot(on: day, $0) }) == nil { Text("None").tag(task.block ?? "") }
                    ForEach(store.plan.slots(on: day)) {
                        Text("\(Wording.name($0.block)), \(Wording.clock($0.start))").tag($0.block.id)
                    }
                }
            }
            Picker("Estimate", selection: bind(\.minutes)) {
                Text("None").tag(Int?.none)
                ForEach(estimates, id: \.self) { Text(Wording.length($0)).tag(Int?.some($0)) }
            }
            LabeledContent("Spent") {
                Text(Wording.spent(store.plan.secondsSpent(on: task.id))).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .formStyle(.columns)
        if task.stage != .done {
            if store.plan.timer?.task == task.id {
                FocusControls()
            } else {
                Button { store.startFocus(task.id) } label: {
                    Label("Start Focus", systemImage: "timer").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.deep)
                .controlSize(.large)
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("Subtasks").font(.callout.weight(.semibold))
            ForEach(task.subtasks) { subtask in
                HStack(spacing: 6) {
                    CheckButton(done: subtask.done, title: subtask.title) { change(subtask.id) { $0.done.toggle() } }
                    TextField("Subtask", text: Binding(get: { subtask.title }, set: { text in change(subtask.id) { $0.title = text } }))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .foregroundStyle(subtask.done ? .secondary : .primary)
                    Button { store.edit("Delete Subtask") { plan in
                        guard let i = plan.tasks.firstIndex(where: { $0.id == task.id }) else { return }
                        plan.tasks[i].subtasks.removeAll { $0.id == subtask.id }
                    } } label: { Image(systemName: "xmark").font(.caption).frame(width: 18, height: 18) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Delete \(subtask.title)")
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(.secondary)
                TextField("Add a subtask", text: $step, prompt: Text("Add a subtask"))
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .onSubmit {
                        let title = step.trimmingCharacters(in: .whitespaces)
                        if !title.isEmpty { store.updateTask(task.id) { $0.subtasks.append(Subtask(title: title)) } }
                        step = ""
                    }
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
        }
        VStack(alignment: .leading, spacing: 5) {
            Text("Note").font(.callout.weight(.semibold))
            TextField("Note", text: bind(\.note), prompt: Text("Optional"), axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .lineLimit(3...12)
                .padding(8)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
        }
    }

    private var days: [Day] {
        let near = (0..<7).map(store.today.adding)
        return day.map { near.contains($0) ? near : ([$0] + near).sorted() } ?? near
    }

    private var estimates: [Int] {
        Set([15, 30, 45, 60, 90, 120, 180] + [task.minutes].compactMap { $0 }).sorted()
    }

    private func label(_ day: Day) -> String {
        day == store.today ? "Today" : day == store.today.adding(1) ? "Tomorrow" : day.short
    }

    private func change(_ id: String, _ body: (inout Subtask) -> Void) {
        store.updateTask(task.id) { task in
            guard let i = task.subtasks.firstIndex(where: { $0.id == id }) else { return }
            body(&task.subtasks[i])
        }
    }
}

struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark").frame(width: 22, height: 22).contentShape(.rect) }
            .buttonStyle(.borderless)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
    }
}
