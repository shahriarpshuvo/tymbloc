import SwiftUI
import TymblocCore

extension Stage {
    var title: String {
        switch self {
        case .todo: "To do"
        case .doing: "Doing"
        case .done: "Done"
        case .cancelled: "Cancelled"
        }
    }

    var symbol: String {
        switch self {
        case .todo, .doing: "circle"
        case .done: "checkmark.circle.fill"
        case .cancelled: "xmark.circle.fill"
        }
    }
}

extension Priority {
    var title: String { rawValue.capitalized }
    var tint: Color {
        switch self {
        case .high: .adaptive(light: 0xC9342F, dark: 0xFF7A70)
        case .medium: .adaptive(light: 0xA86500, dark: 0xF0B04A)
        case .low: .secondary
        }
    }
}

struct BoardFilter: Equatable {
    var tags: Set<String> = []
    var priorities: Set<Priority> = []
    var isOn: Bool { !tags.isEmpty || !priorities.isEmpty }

    func allows(_ task: Todo) -> Bool {
        (tags.isEmpty || !tags.isDisjoint(with: task.tags)) && (priorities.isEmpty || task.priority.map(priorities.contains) ?? false)
    }
}

struct BoardView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    let hidesInbox: Bool
    @AppStorage("boardProject") private var projectID = ""
    @State private var filter = BoardFilter()

    var body: some View {
        let project = store.plan.project(projectID)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Menu {
                    Button("All Projects") { projectID = "" }
                    Divider()
                    ForEach(store.plan.projectTree, id: \.project.id) { item in
                        Button { projectID = item.project.id } label: {
                            Label {
                                Text(String(repeating: "    ", count: item.depth) + item.project.name)
                            } icon: { Project.swatch(item.project.color) }
                        }
                    }
                    Divider()
                    Button("Edit Projects and Tags…") { actions.openSettings() }
                } label: {
                    HStack(spacing: 8) {
                        if let project { Project.swatch(project.color) }
                        Text(project?.name ?? "All Projects").font(.title2.bold())
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                filters
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            GeometryReader { box in
                if let project {
                    columns(project.lists.count, box.size) { width in
                        ForEach(project.lists) { list in
                            ListColumn(project: project, list: list, filter: filter).frame(width: width)
                        }
                        AddListButton(project: project).frame(width: 150)
                    }
                } else {
                    let shown = Column.allCases.filter { $0 != .brainDump || !hidesInbox }
                    columns(shown.count, box.size) { width in
                        ForEach(shown, id: \.self) { StageColumn(column: $0, filter: filter).frame(width: width) }
                    }
                }
            }
            .padding([.horizontal, .bottom], 16)
        }
    }

    private func columns(_ count: Int, _ size: CGSize, @ViewBuilder _ content: (CGFloat) -> some View) -> some View {
        let width = max(156, (size.width - CGFloat(count - 1) * 12) / CGFloat(count))
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) { content(min(width, 420)) }.frame(height: size.height, alignment: .top)
        }
        .scrollIndicators(.automatic)
    }

    private var filters: some View {
        HStack(spacing: 10) {
            if filter.isOn { Button("Clear") { filter = BoardFilter() }.buttonStyle(.borderless) }
            Menu {
                ForEach(Priority.allCases, id: \.self) { level in
                    Toggle(level.title, isOn: member(level, \.priorities))
                }
            } label: {
                Text(filter.priorities.isEmpty ? "Priority" : "Priority (\(filter.priorities.count))")
            }
            .fixedSize()
            if !store.plan.tags.isEmpty {
                Menu {
                    ForEach(store.plan.tags) { tag in Toggle(tag.name, isOn: member(tag.id, \.tags)) }
                } label: {
                    Text(filter.tags.isEmpty ? "Tags" : "Tags (\(filter.tags.count))")
                }
                .fixedSize()
            }
        }
    }

    private func member<T: Hashable>(_ value: T, _ path: WritableKeyPath<BoardFilter, Set<T>>) -> Binding<Bool> {
        Binding(get: { filter[keyPath: path].contains(value) }, set: { on in
            if on { filter[keyPath: path].insert(value) } else { filter[keyPath: path].remove(value) }
        })
    }
}

private struct CardStack<Header: View>: View {
    @Environment(Store.self) private var store
    let tasks: [Todo]
    let empty: String
    let showsPlace: Bool
    let drop: (String, String?) -> Void
    @ViewBuilder let header: Header
    @State private var targeted = false
    @State private var above: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(tasks) { task in
                        TaskRow(task: task, showsPlace: showsPlace)
                            .padding(10)
                            .background(Color.card, in: .rect(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(store.openTask == task.id ? Color.deepText : Color.line, lineWidth: store.openTask == task.id ? 2 : 1))
                            .overlay(alignment: .top) {
                                if above == task.id { Capsule().fill(Color.accentColor).frame(height: 3).offset(y: -6) }
                            }
                            .dropDestination(for: String.self) { ids, _ in take(ids, before: task.id) } isTargeted: { on in
                                if on { above = task.id } else if above == task.id { above = nil }
                            }
                    }
                    if tasks.isEmpty {
                        Text(empty).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(targeted ? Color.deep.opacity(0.15) : Color.side, in: .rect(cornerRadius: 12))
        .dropDestination(for: String.self) { ids, _ in take(ids, before: nil) } isTargeted: { targeted = $0 }
    }

    private func take(_ ids: [String], before other: String?) -> Bool {
        let known = ids.filter { store.plan.task($0) != nil && $0 != other }
        known.forEach { drop($0, other) }
        return !known.isEmpty
    }
}

private struct StageColumn: View {
    @Environment(Store.self) private var store
    let column: Column
    let filter: BoardFilter

    var body: some View {
        let tasks = store.plan.tasks(in: column, today: store.today).filter(filter.allows)
        CardStack(tasks: tasks, empty: empty, showsPlace: true) { id, other in
            store.edit("Move Task") {
                $0.move(id, to: column, today: store.today, now: Date())
                $0.put(id, before: other, among: tasks.map(\.id))
            }
        } header: {
            ColumnHeader(title: column.title, tasks: tasks)
            AddTaskField(column: column)
        }
    }

    private var empty: String {
        switch column {
        case .brainDump: "Nothing on your mind."
        case .planned: "Drag a task here to give it a block today."
        case .doing: "Drag a task here when you start it."
        case .done: "Finished tasks from the last 7 days show here."
        case .cancelled: "Drag a task here if you decide not to do it."
        }
    }
}

private struct ColumnHeader: View {
    let title: String
    let tasks: [Todo]

    var body: some View {
        let total = tasks.compactMap(\.minutes).reduce(0, +)
        HStack {
            Text(title).font(.headline).lineLimit(1)
            Text("\(tasks.count)").foregroundStyle(.secondary).monospacedDigit()
            Spacer()
            if total > 0 { Text(Wording.length(total)).foregroundStyle(.secondary).monospacedDigit() }
        }
    }
}

private struct ListColumn: View {
    @Environment(Store.self) private var store
    let project: Project
    let list: BoardList
    let filter: BoardFilter
    @State private var text = ""
    @State private var isRenaming = false
    @State private var name = ""

    private var isOnlyOfStage: Bool { project.lists.filter { $0.stage == list.stage }.count == 1 }

    var body: some View {
        let tasks = store.plan.tasks(in: list, of: project).filter(filter.allows)
        CardStack(tasks: tasks, empty: "Drag a task here.", showsPlace: true) { id, other in
            store.edit("Move Task") {
                $0.move(id, to: list, today: store.today, now: Date())
                $0.put(id, before: other, among: tasks.map(\.id))
            }
        } header: {
            HStack(spacing: 4) {
                ColumnHeader(title: list.name, tasks: tasks)
                Menu {
                    Button("Rename…") { name = list.name; isRenaming = true }
                    Picker("Counts as", selection: Binding(get: { list.stage }, set: { stage in change { $0.stage = stage } })) {
                        ForEach(Stage.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .disabled(isOnlyOfStage)
                    Divider()
                    Button("Move Left") { shift(-1) }.disabled(project.lists.first == list)
                    Button("Move Right") { shift(1) }.disabled(project.lists.last == list)
                    Divider()
                    Button("Delete List", role: .destructive) { store.change { $0.deleteList(list.id, of: project.id) } }.disabled(isOnlyOfStage)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 20, height: 20)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Options for \(list.name)")
                .popover(isPresented: $isRenaming) {
                    TextField("List name", text: $name).frame(width: 180).padding(12).onSubmit {
                        let clean = name.trimmingCharacters(in: .whitespaces)
                        if !clean.isEmpty { change { $0.name = clean } }
                        isRenaming = false
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(.secondary)
                TextField("Add a task", text: $text, prompt: Text("Add a task")).labelsHidden().textFieldStyle(.plain).onSubmit(add)
            }
            .fieldBox()
        }
    }

    private func add() {
        store.edit("Add Task") { plan in
            guard let task = plan.quickAdd(text), let i = plan.tasks.firstIndex(where: { $0.id == task.id }) else { return }
            if task.project == nil { plan.tasks[i].project = project.id }
            plan.move(task.id, to: list, today: store.today, now: Date())
        }
        text = ""
    }

    private func change(_ body: (inout BoardList) -> Void) {
        store.change {
            guard let p = $0.projects.firstIndex(where: { $0.id == project.id }), let i = $0.projects[p].lists.firstIndex(where: { $0.id == list.id }) else { return }
            body(&$0.projects[p].lists[i])
        }
    }

    private func shift(_ step: Int) {
        store.change {
            guard let p = $0.projects.firstIndex(where: { $0.id == project.id }), let i = $0.projects[p].lists.firstIndex(where: { $0.id == list.id }),
                  $0.projects[p].lists.indices.contains(i + step) else { return }
            $0.projects[p].lists.swapAt(i, i + step)
        }
    }
}

private struct AddListButton: View {
    @Environment(Store.self) private var store
    let project: Project
    @State private var isNaming = false
    @State private var name = ""

    var body: some View {
        Button { isNaming = true } label: { Label("Add List", systemImage: "plus") }
            .buttonStyle(.borderless)
            .padding(.top, 12)
            .popover(isPresented: $isNaming) {
                TextField("List name", text: $name, prompt: Text("Review")).frame(width: 180).padding(12).onSubmit(add)
            }
    }

    private func add() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        if !clean.isEmpty {
            store.change {
                guard let p = $0.projects.firstIndex(where: { $0.id == project.id }) else { return }
                let i = $0.projects[p].lists.firstIndex { $0.stage == .done } ?? $0.projects[p].lists.count
                $0.projects[p].lists.insert(BoardList(name: clean, stage: .doing), at: i)
            }
        }
        name = ""
        isNaming = false
    }
}
