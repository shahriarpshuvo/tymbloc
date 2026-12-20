import SwiftUI
import TymblocCore

struct AssistantBox: View {
    @Environment(Assistant.self) private var assistant
    @Environment(Store.self) private var store
    @State private var text = ""

    private var blank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let changes = assistant.changes
        VStack(alignment: .leading, spacing: 12) {
            input(changes.isEmpty)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if assistant.isWorking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Making your plan").foregroundStyle(.secondary)
                        }
                    }
                    if let problem = assistant.problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                        Button { assistant.send(assistant.asked) } label: { Label("Try Again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButtonStyle())
                    }
                    if let brief = assistant.brief, !assistant.isWorking {
                        Text(brief).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        if assistant.canUndo {
                            Button { assistant.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButtonStyle())
                        } else if changes.isEmpty {
                            Button("Clear") { assistant.clear() }.buttonStyle(SoftButtonStyle())
                        }
                    }
                    if let draft = assistant.draft, !changes.isEmpty, !assistant.isWorking {
                        ForEach(changes) { ChangeCard(change: $0, draft: draft) }
                    }
                    if !assistant.isReady {
                        Connect()
                    } else if changes.isEmpty, assistant.brief == nil, assistant.problem == nil, !assistant.isWorking {
                        hint
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !changes.isEmpty, !assistant.isWorking {
                HStack(spacing: 8) {
                    Button("Discard") { assistant.clear() }.buttonStyle(SoftButtonStyle())
                    Button("Add to My Day") { assistant.apply() }.buttonStyle(StrongButtonStyle(wide: true))
                }
            }
        }
        .padding([.horizontal, .bottom], 10)
    }

    private func input(_ isNew: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            TextField("What do you need to do?", text: $text,
                      prompt: Text(!assistant.isReady ? "Each line becomes a task" : isNew ? "Write what you need to do, in your own words" : "Change something? For example, move the video to tomorrow"),
                      axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .lineLimit(isNew ? 4...12 : 2...8)
                .onSubmit(send)
            if assistant.isWorking {
                Button("Stop") { assistant.stop() }.buttonStyle(SoftButtonStyle())
            } else {
                Button(!assistant.isReady ? "Add to Brain Dump" : isNew ? "Make a Plan" : "Update Plan", action: send)
                    .buttonStyle(StrongButtonStyle())
                    .disabled(blank)
            }
        }
        .padding(10)
        .background(Color.card, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.line))
    }

    private var hint: some View {
        let dump = store.plan.tasks(in: .brainDump, today: store.today).count
        return VStack(alignment: .leading, spacing: 10) {
            Text("For example: finish the billing page, remind me to call Sam at 5 PM, and gym every Monday at 6 PM.")
            Text("You see the plan first. Nothing is added until you say so.")
            if dump > 0 {
                Button("Plan My Brain Dump") { assistant.send("Plan everything in my brain dump into my blocks for today.") }.buttonStyle(SoftButtonStyle())
            }
        }
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func send() {
        guard !blank, !assistant.isWorking else { return }
        assistant.send(text.trimmingCharacters(in: .whitespacesAndNewlines))
        text = ""
    }
}

private struct ChangeCard: View {
    @Environment(Assistant.self) private var assistant
    let change: Change
    let draft: Store

    private var task: Todo? {
        change.id.hasPrefix("task:") && change.kind != .removed ? draft.plan.task(String(change.id.dropFirst(5))) : nil
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                if let task { row(task) } else { line }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { assistant.drop(change) } label: { Image(systemName: "xmark") }
                .buttonStyle(IconButtonStyle(size: 20))
                .help("Leave this out")
                .accessibilityLabel("Leave this out")
        }
        .padding(10)
        .cardBox()
    }

    @ViewBuilder
    private func row(_ task: Todo) -> some View {
        TextField("Title", text: Binding(get: { task.title }, set: { title in edit(task.id) { $0.title = title } }), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
        Flow(spacing: 10, lineSpacing: 4) {
            if change.kind == .changed { Text("Changed").foregroundStyle(Color.deepText) }
            if task.stage != .todo { Text(task.stage.title) }
            if let project = draft.plan.project(task.project) {
                HStack(spacing: 4) {
                    Circle().fill(project.tint).frame(width: 7, height: 7)
                    Text(project.name)
                }
            }
            Menu(place(task)) {
                Button("Brain Dump") { draft.change { $0.place(task.id, on: nil, now: Date()) } }
                ForEach(0..<7, id: \.self) { ahead in
                    let day = draft.today.adding(ahead)
                    Menu(name(day)) {
                        ForEach(draft.plan.slots(on: day).filter { $0.endDate > draft.now }) { slot in
                            Button("\(Wording.name(slot.block)), \(Wording.clock(slot.start))") {
                                draft.change { $0.place(task.id, on: day, block: slot.block.id, now: Date()) }
                            }
                        }
                    }
                }
            }
            Menu(task.minutes.map(Wording.length) ?? "No estimate") {
                Button("No estimate") { edit(task.id) { $0.minutes = nil } }
                ForEach([15, 30, 45, 60, 90, 120, 180], id: \.self) { minutes in Button(Wording.length(minutes)) { edit(task.id) { $0.minutes = minutes } } }
            }
            if let priority = task.priority { Label(priority.title, systemImage: "flag.fill").foregroundStyle(priority.tint) }
            if let rule = draft.plan.series.first(where: { $0.id == task.series })?.rule { Label(rule.summary, systemImage: "repeat") }
            if !task.steps.isEmpty { Text(task.steps.count == 1 ? "1 step" : "\(task.steps.count) steps") }
        }
        .menuStyle(.borderlessButton)
        .labelStyle(.titleAndIcon)
        .font(.callout)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var line: some View {
        let (icon, title, detail) = words
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Color.deepText).frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !detail.isEmpty { Text(detail).font(.callout).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var words: (icon: String, title: String, detail: String) {
        let parts = change.id.split(separator: ":", maxSplits: 2).map(String.init), id = parts.count > 1 ? parts[1] : ""
        let plan = change.kind == .removed ? assistant.base : draft.plan, gone = change.kind == .removed
        switch parts[0] {
        case "task": return ("trash", "Delete \(plan.task(id)?.title ?? "a task")", "")
        case "entry":
            guard let found = plan.entry(id) else { return ("book", "A journal line", "") }
            let icon = ["reminder": "bell", "event": "calendar", "task": "checkmark.circle"][found.entry.kind.rawValue] ?? "book"
            return (gone ? "trash" : icon, found.entry.text, [found.entry.kind.title, name(found.day), found.entry.time.map(Wording.clock)].compactMap { $0 }.joined(separator: ", "))
        case "extra":
            guard let extra = plan.extras.first(where: { $0.id == id }) else { break }
            let time = "\(Wording.clock(extra.block.start)) to \(Wording.clock(extra.block.start + extra.length))"
            return (gone ? "trash" : "calendar.badge.plus", Wording.name(extra.block), "\(extra.rule?.summary ?? Day(key: extra.day).map(name) ?? ""), \(time)")
        case "series": return ("repeat", plan.series.first { $0.id == id }?.task.title ?? "A repeating task", gone ? "Stops repeating" : plan.series.first { $0.id == id }?.rule.summary ?? "")
        case "project": return ("folder", plan.project(id)?.name ?? "A project", gone ? "Delete project" : change.kind == .added ? "New project" : "Project changed")
        case "tag": return ("tag", plan.tags.first { $0.id == id }?.name ?? "A tag", gone ? "Delete tag" : change.kind == .added ? "New tag" : "Tag changed")
        case "day":
            guard let day = Day(key: id) else { break }
            return ("calendar", "Blocks on \(name(day))", moved(day))
        case "routine": return ("calendar", "Your usual day", moved(draft.today.adding(1)))
        case "check":
            let check = plan.days[id]?.checks[parts.last ?? ""], block = Day(key: id).flatMap { plan.slot(on: $0, parts.last ?? "") }
            return ("checkmark.circle", block.map { Wording.name($0.block) } ?? "A block", gone ? "Not checked" : check?.status.title ?? "")
        default: break
        }
        return ("pencil", "A change", "")
    }

    private func moved(_ day: Day) -> String {
        let before = assistant.base.slots(on: day), after = draft.plan.slots(on: day)
        let new = after.filter { slot in !before.contains(slot) }.map { "\(Wording.name($0.block)), \(Wording.range($0))" }
        let gone = before.filter { old in !after.contains { $0.block.id == old.block.id } }.map { "Without \(Wording.name($0.block))" }
        return (new + gone).joined(separator: "\n")
    }

    private func edit(_ id: String, _ body: (inout Todo) -> Void) { draft.updateTask(id, body) }

    private func name(_ day: Day) -> String {
        day == draft.today ? "Today" : day == draft.today.adding(1) ? "Tomorrow" : day.short
    }

    private func place(_ task: Todo) -> String {
        guard let day = task.day.flatMap(Day.init(key:)) else { return "Brain Dump" }
        let block = task.block.flatMap { draft.plan.slot(on: day, $0) }.map { Wording.name($0.block) }
        return [name(day), block].compactMap { $0 }.joined(separator: ", ")
    }
}

private struct Connect: View {
    @Environment(Assistant.self) private var assistant
    @Environment(\.actions) private var actions
    @State private var key = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect an AI service").font(.headline)
            Text("Then write naturally, and the assistant turns it into tasks, reminders and blocks. You see the plan before anything is added.")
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
        .padding(.top, 6)
    }

    private func connect() {
        guard !key.isEmpty else { return }
        problem = assistant.setKey(key) ? nil : "The key could not be saved in your Keychain."
        key = ""
    }
}
