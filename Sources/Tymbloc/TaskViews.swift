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
        .fieldBox()
        .help("Add #project, @tag, !!! for high priority, and a time. For example: Fix login #product @bug !!! 30m")
    }
}

struct CheckButton: View {
    let stage: Stage
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: stage.symbol)
                .foregroundStyle(stage == .done ? Color.deepText : .secondary)
                .font(.system(size: 15))
                .frame(width: 20, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(stage.isOpen ? "Mark \(title) as done" : "Reopen \(title)")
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
            CheckButton(stage: task.stage, title: task.title) { store.toggleDone(task) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if let priority = task.priority, task.stage.isOpen {
                        Image(systemName: "flag.fill").font(.caption2).foregroundStyle(priority.tint)
                            .help("\(priority.title) priority").accessibilityLabel("\(priority.title) priority")
                    }
                    Text(task.title)
                    .strikethrough(!task.stage.isOpen)
                    .foregroundStyle(task.stage.isOpen ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if hasDetails { details }
                if !tags.isEmpty { tagRow }
                if let place, !place.isEmpty { Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(.top, 2)
            Spacer(minLength: 4)
            if isFocused { focusButton }
        }
        .overlay(alignment: .topTrailing) {
            if task.stage.isOpen, hovering, !isFocused {
                HStack(spacing: 0) {
                    if opens { priorityMenu }
                    focusButton
                }
                .background(Color.card, in: .rect(cornerRadius: 6))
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
            Menu("Priority") { priorityOptions }
            Divider()
            Button("Delete", role: .destructive) { store.deleteTask(task.id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open") { store.openTask = task.id }
    }

    private var focusButton: some View {
        Button { isFocused ? store.controlFocus { $0.stopFocus(now: $1) } : store.startFocus(task.id) } label: {
            Image(systemName: isFocused ? "stop.fill" : "play.fill").frame(width: 22, height: 20).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.deepText)
        .help(isFocused ? "Stop focus" : "Start focus")
        .accessibilityLabel(isFocused ? "Stop focus" : "Start focus on \(task.title)")
    }

    private var priorityMenu: some View {
        Menu { priorityOptions } label: { Image(systemName: "flag") }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 22, height: 20)
            .help("Priority")
            .accessibilityLabel("Priority of \(task.title)")
    }

    private var priorityOptions: some View {
        Picker("Priority", selection: Binding(get: { task.priority }, set: { level in
            store.edit("Change Priority") { plan in
                guard let i = plan.tasks.firstIndex(where: { $0.id == task.id }) else { return }
                plan.tasks[i].priority = level
            }
        })) {
            ForEach(Priority.allCases, id: \.self) { Text($0.title).tag(Priority?.some($0)) }
            Text("None").tag(Priority?.none)
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }

    private var hasDetails: Bool {
        task.project != nil || task.minutes != nil || !task.log.isEmpty || task.series != nil
    }

    private var tags: [Tag] { store.plan.tags.filter { task.tags.contains($0.id) } }

    private var tagRow: some View {
        HStack(spacing: 4) {
            ForEach(tags) { tag in
                Text(tag.name)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tag.tint.opacity(0.18), in: .capsule)
            }
        }
        .font(.caption)
        .lineLimit(1)
    }

    private var details: some View {
        Flow(spacing: 8, lineSpacing: 2) {
            if let project = store.plan.project(task.project) {
                HStack(spacing: 4) {
                    Circle().fill(project.tint).frame(width: 7, height: 7)
                    Text(project.name)
                }
            }
            if let minutes = task.minutes { Text(Wording.length(minutes)).monospacedDigit() }
            if !task.steps.isEmpty {
                Label("\(task.steps.filter(\.done).count)/\(task.steps.count)", systemImage: "checklist")
                    .labelStyle(.titleAndIcon).monospacedDigit()
            }
            if task.log.contains(where: { $0.kind != .task }) { Image(systemName: "note.text").accessibilityLabel("Has notes") }
            if task.series != nil { Image(systemName: "repeat").accessibilityLabel("Repeats") }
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
        case .planned: "To Do"
        case .doing: "Doing"
        case .done: "Done"
        case .cancelled: "Cancelled"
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
            ForEach(store.plan.projectTree, id: \.project.id) { item in
                Label { Text([store.plan.project(item.project.parent)?.name, item.project.name].compactMap { $0 }.joined(separator: " / ")) } icon: { Project.swatch(item.project.color) }
                    .tag(String?.some(item.project.id))
            }
        }
    }
}

struct TaskInspector: View {
    @Environment(Store.self) private var store
    let task: Todo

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
                    Text("Task").foregroundStyle(.secondary)
                }
                Spacer()
                CloseButton { store.openTask = nil; store.selection = nil }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { fields }.padding(16)
            }
            Rectangle().fill(Color.line).frame(height: 1)
            HStack {
                Button { store.toggleDone(task) } label: {
                    Label(task.stage.isOpen ? "Complete" : "Reopen", systemImage: task.stage.isOpen ? "checkmark" : "arrow.uturn.backward")
                }
                .buttonStyle(SoftButtonStyle())
                Spacer()
                if task.series != nil {
                    Menu("Delete") {
                        Button("Only This Time", role: .destructive) { store.deleteTask(task.id) }
                        Button("This and All Future", role: .destructive) {
                            store.openTask = nil
                            store.edit("Delete Repeating Task") { $0.deleteSeries(task.series) }
                        }
                    }
                    .fixedSize()
                } else {
                    Button { store.deleteTask(task.id) } label: { Image(systemName: "trash") }
                        .buttonStyle(IconButtonStyle()).help("Delete").accessibilityLabel("Delete")
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private var fields: some View {
        TextField("Title", text: bind(\.title), prompt: Text("Task name"), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.title2.bold())
        Form {
            Picker("Status", selection: Binding(get: { task.column }, set: { store.move(task.id, to: $0) })) {
                ForEach(Column.allCases, id: \.self) { Text($0.title).tag($0) }
            }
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
            Picker("Priority", selection: bind(\.priority)) {
                Text("None").tag(Priority?.none)
                ForEach(Priority.allCases, id: \.self) { Text($0.title).tag(Priority?.some($0)) }
            }
            RepeatPicker(rule: store.plan.series.first { $0.id == task.series }?.rule, day: day ?? store.today) { rule in
                store.edit("Change Repeat") { $0.setRule(rule, task: task.id, today: store.today, now: Date()) }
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
        TagPicker(selection: bind(\.tags))
        if store.plan.differsFromSeries(task) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Changed for this time only.").foregroundStyle(.secondary)
                Button("Use Every Time") { store.change { $0.updateSeries(from: task.id) } }.buttonStyle(SoftButtonStyle())
            }
        }
        if store.plan.timer?.task == task.id {
            FocusCard().padding(12).background(Color.field, in: .rect(cornerRadius: 10))
        } else if task.stage.isOpen {
            Button { store.startFocus(task.id) } label: {
                Label("Focus for \(Wording.length(store.plan.preferences.focusMinutes))", systemImage: "timer")
            }
            .buttonStyle(StrongButtonStyle(wide: true))
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("Notes and steps").font(.callout.weight(.semibold))
            TaskLog(task: task)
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
}

struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark") }
            .buttonStyle(IconButtonStyle(size: 24))
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
    }
}

struct Flow: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    private func fit(_ view: LayoutSubview, _ width: CGFloat) -> CGSize {
        let size = view.sizeThatFits(.unspecified)
        return size.width > width ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size
    }

    private func place(_ width: CGFloat, _ views: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in views {
            let size = fit(view, width)
            if x > 0, x + size.width > width {
                x = 0
                y += row + lineSpacing
                row = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + row))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(fit(view, bounds.width)))
        }
    }
}

struct TagPicker: View {
    @Environment(Store.self) private var store
    @Binding var selection: [String]
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tags").font(.callout.weight(.semibold))
            if !store.plan.tags.isEmpty {
                Flow {
                    ForEach(store.plan.tags) { tag in
                        let on = selection.contains(tag.id)
                        Button {
                            if on { selection.removeAll { $0 == tag.id } } else { selection.append(tag.id) }
                        } label: {
                            HStack(spacing: 5) {
                                Circle().fill(tag.tint).frame(width: 7, height: 7)
                                Text(tag.name)
                            }
                            .font(.callout)
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(on ? tag.tint.opacity(0.25) : Color.field, in: .rect(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? tag.tint : .clear))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            TextField("New tag", text: $text, prompt: Text("New tag"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .fieldBox()
                .onSubmit {
                    var id: String?
                    store.change { id = $0.tagID(named: text) }
                    if let id, !selection.contains(id) { selection.append(id) }
                    text = ""
                }
        }
    }
}
