import Foundation
import TymblocCore

struct ToolProblem: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

@MainActor
final class Toolbox {
    typealias Object = [String: Any]
    private let store: Store

    init(store: Store) { self.store = store }

    static let tools: [Object] = {
        func text(_ about: String) -> Object { ["type": "string", "description": about] }
        func number(_ about: String) -> Object { ["type": "integer", "description": about] }
        func list(_ item: Object, _ about: String) -> Object { ["type": "array", "items": item, "description": about] }
        func object(_ fields: Object, _ required: [String] = []) -> Object {
            ["type": "object", "properties": fields, "required": required]
        }
        func tool(_ name: String, _ about: String, _ schema: Object) -> Object {
            ["name": name, "description": about, "input_schema": schema]
        }
        let when = text("'brain_dump' for no date, 'today', 'tomorrow', or a date as YYYY-MM-DD.")
        let block = text("Block id or title. Leave out to use the next free block that matches the project.")
        let project = text("Project name. A new project is created if none matches.")
        return [
            tool("get_day", "Read one day: its time blocks with times, notes and tasks. Also returns the brain dump, all projects, and the current time. A day runs from its first block to the first block of the next day, so blocks after midnight belong to the day before.",
                 object(["date": text("'today', 'tomorrow', or YYYY-MM-DD. Default is today.")])),
            tool("list_tasks", "Find tasks in any column.", object([
                "project": text("Only this project."),
                "column": ["type": "string", "enum": Column.allCases.map(\.rawValue), "description": "Only this board column."],
                "search": text("Only titles containing this text."),
            ])),
            tool("add_tasks", "Add one or more tasks, each with optional subtasks, project, estimate and time block.", object([
                "tasks": list(object([
                    "title": text("Short task title that starts with a verb."),
                    "project": project, "when": when, "block": block,
                    "minutes": number("Estimated minutes."),
                    "note": text("Extra detail."),
                    "subtasks": list(["type": "string"], "Small steps, in order."),
                ], ["title"]), "The tasks to add."),
            ], ["tasks"])),
            tool("update_tasks", "Change existing tasks by id. Only the fields you send are changed.", object([
                "tasks": list(object([
                    "id": text("Task id."), "title": text("New title."),
                    "project": project, "when": when, "block": block,
                    "minutes": number("Estimated minutes."), "note": text("Replaces the note."),
                    "subtasks": list(["type": "string"], "Replaces the subtasks. Finished steps with the same title stay finished."),
                    "stage": ["type": "string", "enum": Stage.allCases.map(\.rawValue)],
                ], ["id"]), "The changes."),
            ], ["tasks"])),
            tool("delete_tasks", "Delete tasks by id.", object(["ids": list(["type": "string"], "Task ids.")], ["ids"])),
            tool("update_block", "Change a time block. Moving a time shortens the blocks beside it.", object([
                "block": text("Block id or title."),
                "date": text("'today', 'tomorrow', or YYYY-MM-DD. Default is today."),
                "title": text("New title."), "start": text("New start, such as 7:15 PM."), "end": text("New end, such as 8:30 PM."),
                "project": project, "description": text("New description."), "note": text("Note for this date only."),
                "every_day": ["type": "boolean", "description": "Also make this the everyday routine. Default is false."],
            ], ["block"])),
            tool("focus", "Control the focus timer.", object([
                "action": ["type": "string", "enum": ["start", "pause", "resume", "stop"]],
                "task_id": text("Task to focus on when starting. Leave out to use the current block."),
            ], ["action"])),
            tool("get_progress", "Read the streak, focus time and finished tasks per day, and time per project.",
                 object(["days": number("How many days back. Default is 7.")])),
        ]
    }()

    func call(_ name: String, _ input: Object) throws -> String {
        store.now = Date()
        let result: Any = switch name {
        case "get_day": day(try date(input["date"]))
        case "list_tasks": list(input)
        case "add_tasks": try add(input)
        case "update_tasks": try update(input)
        case "delete_tasks": try delete(input)
        case "update_block": try updateBlock(input)
        case "focus": try focus(input)
        case "get_progress": progress(input["days"] as? Int ?? 7)
        default: throw ToolProblem("There is no tool named \(name).")
        }
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private func date(_ value: Any?) throws -> Day {
        guard let text = (value as? String)?.lowercased(), !text.isEmpty, text != "today" else { return store.today }
        if text == "tomorrow" { return store.today.adding(1) }
        guard let day = Day(key: text) else { throw ToolProblem("'\(text)' is not a date. Use YYYY-MM-DD.") }
        return day
    }

    private func block(_ value: Any?, on day: Day) throws -> Slot? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        let slots = store.plan.slots(on: day)
        if let slot = slots.first(where: { $0.block.id == text || $0.block.title.lowercased() == text.lowercased() }) { return slot }
        throw ToolProblem("No block '\(text)' on \(day.key). Blocks: \(slots.map(\.block.title).joined(separator: ", ")).")
    }

    private func rows(_ input: Object, _ key: String) throws -> [Object] {
        guard let rows = input[key] as? [Object], !rows.isEmpty else { throw ToolProblem("'\(key)' must be a list with at least one item.") }
        return rows
    }

    private func describe(_ task: Todo) -> Object {
        var result: Object = ["id": task.id, "title": task.title, "column": task.column.rawValue]
        result["project"] = store.plan.project(task.project)?.name
        result["date"] = task.day
        if let day = task.day.flatMap(Day.init(key:)), let id = task.block { result["block"] = store.plan.slot(on: day, id)?.block.title }
        result["minutes"] = task.minutes
        if !task.note.isEmpty { result["note"] = task.note }
        if !task.subtasks.isEmpty { result["subtasks"] = task.subtasks.map { ["title": $0.title, "done": $0.done] } }
        let spent = store.plan.secondsSpent(on: task.id)
        if spent > 0 { result["minutes_spent"] = spent / 60 }
        return result
    }

    private func day(_ day: Day) -> Object {
        let plan = store.plan
        return [
            "date": day.key, "weekday": day.noon.formatted(.dateTime.weekday(.wide)), "off": plan.isOff(day),
            "now": store.now.formatted(.dateTime.weekday().day().month().hour().minute()),
            "current_block": store.current.map { Wording.name($0.block) } ?? "none",
            "blocks": plan.slots(on: day).map { slot in
                var result: Object = [
                    "id": slot.block.id, "title": slot.block.title, "start": Wording.clock(slot.start), "end": Wording.clock(slot.end),
                    "type": slot.block.kind == .deepWork ? "deep work" : "routine", "over": slot.endDate <= store.now,
                    "tasks": plan.tasks(on: day, block: slot.block.id).map(describe),
                ]
                result["project"] = plan.project(slot.block.project)?.name
                if !slot.block.detail.isEmpty { result["description"] = slot.block.detail }
                let note = plan.note(on: day, slot.block.id)
                if !note.isEmpty { result["note"] = note }
                return result
            },
            "brain_dump": plan.tasks(in: .brainDump, today: store.today).map(describe),
            "projects": plan.projects.map(\.name),
        ]
    }

    private func list(_ input: Object) -> Object {
        let project = (input["project"] as? String)?.lowercased()
        let search = (input["search"] as? String)?.lowercased()
        let column = (input["column"] as? String).flatMap(Column.init)
        let found = store.plan.tasks.filter { task in
            (project == nil || store.plan.project(task.project)?.name.lowercased() == project)
                && (column == nil || task.column == column)
                && (search == nil || task.title.lowercased().contains(search!))
        }
        return ["count": found.count, "tasks": found.suffix(200).map(describe)]
    }

    private func place(_ id: String, _ row: Object, in plan: inout Plan) throws {
        let when = row["when"] as? String
        let wantsBlock = (row["block"] as? String).map { !$0.isEmpty } ?? false
        if when == "brain_dump" {
            plan.place(id, on: nil, now: store.now)
        } else if when != nil || wantsBlock {
            let current = plan.task(id)?.day.flatMap(Day.init(key:))
            let day = when == nil ? current ?? store.today : try date(when)
            plan.place(id, on: day, block: try block(row["block"], on: day)?.block.id, now: store.now)
        }
    }

    private func add(_ input: Object) throws -> Object {
        var plan = store.plan
        var ids: [String] = []
        for row in try rows(input, "tasks") {
            guard let title = (row["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
                throw ToolProblem("Every task needs a title. Nothing was added.")
            }
            var task = Todo(title: title, project: (row["project"] as? String).flatMap { plan.projectID(named: $0) }, minutes: row["minutes"] as? Int)
            task.note = row["note"] as? String ?? ""
            task.subtasks = (row["subtasks"] as? [String] ?? []).map { Subtask(title: $0) }
            plan.tasks.append(task)
            try place(task.id, row, in: &plan)
            ids.append(task.id)
        }
        store.edit("Add Tasks") { $0 = plan }
        return ["added": ids.compactMap { store.plan.task($0) }.map(describe)]
    }

    private func update(_ input: Object) throws -> Object {
        var plan = store.plan
        var ids: [String] = []
        for row in try rows(input, "tasks") {
            guard let id = row["id"] as? String, let i = plan.tasks.firstIndex(where: { $0.id == id }) else {
                throw ToolProblem("No task with id '\(row["id"] ?? "")'. Nothing was changed.")
            }
            if let title = row["title"] as? String, !title.isEmpty { plan.tasks[i].title = title }
            if let project = row["project"] as? String { plan.tasks[i].project = plan.projectID(named: project) }
            if let minutes = row["minutes"] as? Int { plan.tasks[i].minutes = minutes > 0 ? minutes : nil }
            if let note = row["note"] as? String { plan.tasks[i].note = note }
            if let titles = row["subtasks"] as? [String] {
                let done = Set(plan.tasks[i].subtasks.filter(\.done).map(\.title))
                plan.tasks[i].subtasks = titles.map { Subtask(title: $0, done: done.contains($0)) }
            }
            try place(id, row, in: &plan)
            if let stage = (row["stage"] as? String).flatMap(Stage.init) { plan.setStage(stage, id, now: store.now) }
            ids.append(id)
        }
        store.edit("Change Tasks") { $0 = plan }
        return ["changed": ids.compactMap { store.plan.task($0) }.map(describe)]
    }

    private func delete(_ input: Object) throws -> Object {
        let ids = Set(input["ids"] as? [String] ?? [])
        let found = store.plan.tasks.filter { ids.contains($0.id) }
        guard !found.isEmpty else { throw ToolProblem("None of those task ids exist.") }
        store.edit("Delete Tasks") { $0.tasks.removeAll { ids.contains($0.id) } }
        return ["deleted": found.map(\.title)]
    }

    private func updateBlock(_ input: Object) throws -> Object {
        let day = try date(input["date"])
        guard let slot = try block(input["block"], on: day) else { throw ToolProblem("Say which block to change.") }
        let id = slot.block.id
        func time(_ key: String, _ near: Int) throws -> Int? {
            guard let text = input[key] as? String else { return nil }
            guard let minute = Wording.parse(text, near: near) else { throw ToolProblem("'\(text)' is not a time. Use a time such as 7:15 PM.") }
            return minute
        }
        let start = try time("start", slot.start), end = try time("end", slot.end)
        store.schedule("Change Block", replacingContent: true) { plan in
            let project = (input["project"] as? String).flatMap { plan.projectID(named: $0) }
            plan.update(on: day, id) { block in
                if let title = input["title"] as? String, !title.isEmpty { block.title = title }
                if let detail = input["description"] as? String { block.detail = detail }
                if let project { block.project = project }
            }
            if let start { plan.setStart(on: day, id, to: start) }
            if let end { plan.setEnd(on: day, id, to: end) }
            if let note = input["note"] as? String { plan.setNote(note, on: day, id) }
            if input["every_day"] as? Bool == true { plan.useEveryDay(from: day, id, today: store.today) }
        }
        return self.day(day)
    }

    private func focus(_ input: Object) throws -> Object {
        switch input["action"] as? String {
        case "start":
            let id = input["task_id"] as? String
            if let id, store.plan.task(id) == nil { throw ToolProblem("No task with id '\(id)'.") }
            store.startFocus(id)
        case "pause": if store.plan.timer?.resumed != nil { store.controlFocus { $0.toggleFocus(now: $1) } }
        case "resume": if store.plan.timer?.resumed == nil { store.controlFocus { $0.toggleFocus(now: $1) } }
        case "stop": store.controlFocus { $0.stopFocus(now: $1) }
        default: throw ToolProblem("'action' must be start, pause, resume or stop.")
        }
        guard let timer = store.plan.timer else { return ["timer": "stopped"] }
        return ["timer": timer.resumed == nil ? "paused" : "running", "title": timer.title, "left": Wording.timer(timer.remaining(at: store.now))]
    }

    private func progress(_ count: Int) -> Object {
        let plan = store.plan, today = store.today, stats = plan.stats(), streak = plan.streak(today: today)
        let days = (0..<min(max(count, 1), 365)).map { today.adding(-$0) }
        return [
            "streak_days": streak.current, "best_streak_days": streak.best,
            "days": days.map { day in
                let stat = stats[day] ?? DayStat()
                return ["date": day.key, "focus_minutes": stat.seconds / 60, "tasks_done": stat.done] as Object
            },
            "projects": plan.secondsByProject(since: days.last!).map {
                ["name": $0.project?.name ?? "No project", "focus_minutes": $0.seconds / 60] as Object
            },
        ]
    }
}
