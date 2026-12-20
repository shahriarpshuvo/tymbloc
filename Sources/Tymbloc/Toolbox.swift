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
        let tags = list(["type": "string"], "Tag names. New tags are created. Replaces the current tags.")
        let priority: Object = ["type": "string", "enum": ["high", "medium", "low", "none"]]
        let `repeat`: Object = ["type": "string", "enum": ["once", "daily", "weekly", "biweekly", "monthly"],
                                "description": "How often it happens, counted from its date. Default is once."]
        let weekdays = list(["type": "string", "enum": ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]], "For weekly and biweekly. Default is the weekday of the date.")
        let date = text("'today', 'tomorrow', or YYYY-MM-DD. Default is today.")
        let scope: Object = ["type": "string", "enum": ["this_day", "future", "all"],
                             "description": "this_day changes only this date, future changes this and later days, all also changes past days. Default is this_day."]
        let entries = list(object([
            "kind": ["type": "string", "enum": ["task", "reminder", "event", "note"]], "text": text("One short line. In the journal, put the time in the text of a reminder or event, such as 'Call Sam at 5 PM' or 'Stretch in 20 minutes'."),
            "important": ["type": "boolean"], "done": ["type": "boolean", "description": "For tasks."],
        ], ["kind", "text"]), "Bullet Journal lines, in order.")
        return [
            tool("get_day", "Read one day: its time blocks with times, logs, repeats and tasks. Also returns the brain dump, all projects and tags, and the current time. A day runs from its first block to the first block of the next day, so blocks after midnight belong to the day before.",
                 object(["date": text("'today', 'tomorrow', or YYYY-MM-DD. Default is today.")])),
            tool("list_tasks", "Find tasks in any column.", object([
                "project": text("Only this project and its sub-projects."), "tag": text("Only this tag."), "priority": priority,
                "column": ["type": "string", "enum": Column.allCases.map(\.rawValue), "description": "Only this board column."],
                "search": text("Only titles containing this text."),
            ])),
            tool("add_tasks", "Add one or more tasks, each with optional steps, project, tags, priority, estimate, repeat and time block.", object([
                "tasks": list(object([
                    "title": text("Short task title that starts with a verb."),
                    "project": project, "when": when, "block": block,
                    "minutes": number("Estimated minutes."), "priority": priority, "tags": tags,
                    "repeat": `repeat`, "weekdays": weekdays,
                    "steps": list(["type": "string"], "Small steps, in order."),
                    "note": text("Extra detail, added to the log as a note."),
                ], ["title"]), "The tasks to add."),
            ], ["tasks"])),
            tool("update_tasks", "Change existing tasks by id. Only the fields you send are changed. Use add_log to write in a task's log.", object([
                "tasks": list(object([
                    "id": text("Task id."), "title": text("New title."),
                    "project": project, "when": when, "block": block,
                    "minutes": number("Estimated minutes."), "priority": priority, "tags": tags,
                    "repeat": `repeat`, "weekdays": weekdays,
                    "steps": list(["type": "string"], "Replaces the steps. Finished steps with the same text stay finished."),
                    "stage": ["type": "string", "enum": Stage.allCases.map(\.rawValue)],
                    "every_time": ["type": "boolean", "description": "For a repeating task, also change later copies. Default is false."],
                ], ["id"]), "The changes."),
            ], ["tasks"])),
            tool("delete_tasks", "Delete tasks by id.", object(["ids": list(["type": "string"], "Task ids.")], ["ids"])),
            tool("add_log", "Write lines in a task's notes, in a block's notes for one date, or in the day's journal.", object([
                "task_id": text("Task id. Leave out to write in a block."), "block": text("Block id or title, or 'journal' for the day's journal."), "date": date, "entries": entries,
            ], ["entries"])),
            tool("add_block", "Add a time block on one date or repeating. It takes its time from the blocks it lands on, only on its own days. Returns the blocks that changed.", object([
                "title": text("Block title."), "start": text("Start, such as 6:00 PM."), "end": text("End, such as 7:00 PM."), "date": date,
                "repeat": `repeat`, "weekdays": weekdays,
                "type": ["type": "string", "enum": ["deep_work", "shallow_work", "routine"], "description": "Default is routine."],
                "project": project, "description": text("Short description."), "reminder": text("What the spoken reminder says."),
            ], ["title", "start", "end"])),
            tool("update_block", "Change a time block. Moving a time shortens the blocks beside it.", object([
                "block": text("Block id or title."), "date": date,
                "title": text("New title."), "start": text("New start, such as 7:15 PM."), "end": text("New end, such as 8:30 PM."),
                "project": project, "description": text("New description."), "reminder": text("What the spoken reminder says."),
                "repeat": `repeat`, "weekdays": weekdays, "scope": scope,
            ], ["block"])),
            tool("delete_block", "Delete a time block. The time goes back to the blocks around it.", object([
                "block": text("Block id or title."), "date": date, "scope": scope,
            ], ["block"])),
            tool("update_project", "Create or change a project. A project's board has lists, and every list counts as todo, doing or done.", object([
                "name": text("Project name. It is created if none matches."), "new_name": text("Rename it."),
                "parent": text("Make it a sub-project of this project. Send an empty text for none."),
                "lists": list(object(["name": text("List name."), "counts_as": ["type": "string", "enum": Stage.allCases.map(\.rawValue)]], ["name", "counts_as"]),
                              "Replaces the board's lists, in order. Needs at least one todo, one doing and one done list."),
            ], ["name"])),
            tool("focus", "Control the timer that tracks the real work time in the current deep or shallow work block. It stops when the block ends.", object([
                "action": ["type": "string", "enum": ["start", "pause", "resume", "stop"]],
            ], ["action"])),
            tool("check_block", "Record how a deep or shallow work block went. This decides the deep work total and the streak.", object([
                "block": text("Block id or title."), "date": date,
                "status": ["type": "string", "enum": Status.allCases.map(\.rawValue) + ["clear"]],
            ], ["block", "status"])),
            tool("get_progress", "Read the streak, deep work, focus timer and finished tasks per day, and time per project. A day counts for the streak when deep work reaches the goal.",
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
        case "add_log": try addLog(input)
        case "add_block": try addBlock(input)
        case "update_block": try updateBlock(input)
        case "delete_block": try deleteBlock(input)
        case "check_block": try checkBlock(input)
        case "update_project": try updateProject(input)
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
        result["priority"] = task.priority?.rawValue
        result["repeat"] = store.plan.series.first { $0.id == task.series }?.rule.summary
        if !task.tags.isEmpty { result["tags"] = store.plan.tags.filter { task.tags.contains($0.id) }.map(\.name) }
        if !task.log.isEmpty { result["log"] = task.log.map(describe) }
        return result
    }

    private func describe(_ entry: Entry) -> Object {
        var result: Object = ["kind": entry.kind.rawValue, "text": entry.text]
        if entry.kind == .task { result["done"] = entry.done }
        if entry.important { result["important"] = true }
        if let time = entry.time { result["time"] = Wording.clock(time) }
        if let task = store.plan.task(entry.link) {
            result["task_id"] = task.id
            result["done"] = task.stage == .done
        }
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
                    "type": slot.block.kind.title.lowercased(), "over": slot.endDate <= store.now,
                    "tasks": plan.tasks(on: day, block: slot.block.id).map(describe),
                ]
                result["project"] = plan.project(slot.block.project)?.name
                if slot.block.kind.isWork, slot.startDate <= store.now {
                    result["status"] = plan.status(slot)?.rawValue ?? "not checked"
                    result["minutes_worked"] = plan.worked(slot)
                }
                if !slot.block.detail.isEmpty { result["description"] = slot.block.detail }
                let log = plan.log(on: day, slot.block.id)
                if !log.isEmpty { result["log"] = log.map(describe) }
                let coming = plan.coming(on: day, block: slot.block.id, today: store.today).map(\.task.title)
                if !coming.isEmpty { result["repeating_tasks"] = coming }
                if let extra = plan.extras.first(where: { $0.id == slot.block.id }) { result["repeat"] = extra.rule?.summary ?? "Only this day" }
                return result
            },
            "journal": plan.journal(on: day).map(describe),
            "brain_dump": plan.tasks(in: .brainDump, today: store.today).map(describe),
            "projects": plan.projectTree.map { item in
                var result: Object = ["name": item.project.name, "lists": item.project.lists.map(\.name)]
                result["parent"] = plan.project(item.project.parent)?.name
                return result
            },
            "tags": plan.tags.map(\.name),
        ]
    }

    private func list(_ input: Object) -> Object {
        let name = (input["project"] as? String)?.lowercased()
        let family = name.map { name in store.plan.projects.first { $0.name.lowercased() == name }.map { store.plan.family(of: $0.id) } ?? [] }
        let tag = (input["tag"] as? String)?.lowercased()
        let priority = (input["priority"] as? String).flatMap(Priority.init)
        let search = (input["search"] as? String)?.lowercased()
        let column = (input["column"] as? String).flatMap(Column.init)
        let found = store.plan.tasks.filter { task in
            (family == nil || task.project.map(family!.contains) ?? false)
                && (tag == nil || store.plan.tags.contains { task.tags.contains($0.id) && $0.name.lowercased() == tag })
                && (priority == nil || task.priority == priority)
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
            let now = store.now.addingTimeInterval(Double(ids.count) / 1000)
            var task = Todo(title: title, project: (row["project"] as? String).flatMap { plan.projectID(named: $0) }, minutes: row["minutes"] as? Int, created: now)
            task.priority = (row["priority"] as? String).flatMap(Priority.init)
            task.tags = (row["tags"] as? [String] ?? []).compactMap { plan.tagID(named: $0) }
            task.log = (row["steps"] as? [String] ?? []).enumerated().map { Entry(.task, $1, at: now.addingTimeInterval(Double($0) / 1000)) }
            if let note = row["note"] as? String { task.log += Entry.notes(note, at: now.addingTimeInterval(1)) }
            plan.tasks.append(task)
            try place(task.id, row, in: &plan)
            try setRepeat(task.id, row, in: &plan)
            ids.append(task.id)
        }
        store.replace("Add Tasks", with: plan)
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
            if let level = row["priority"] as? String { plan.tasks[i].priority = Priority(rawValue: level) }
            if let names = row["tags"] as? [String] { plan.tasks[i].tags = names.compactMap { plan.tagID(named: $0) } }
            if let steps = row["steps"] as? [String] {
                let done = Set(plan.tasks[i].steps.filter(\.done).map(\.text))
                plan.tasks[i].log.removeAll { $0.kind == .task }
                plan.tasks[i].log += steps.enumerated().map { Entry(.task, $1, done: done.contains($1), at: store.now.addingTimeInterval(Double($0) / 1000)) }
            }
            try place(id, row, in: &plan)
            try setRepeat(id, row, in: &plan)
            if row["every_time"] as? Bool == true { plan.updateSeries(from: id) }
            if let stage = (row["stage"] as? String).flatMap(Stage.init) { plan.setStage(stage, id, now: store.now) }
            ids.append(id)
        }
        store.replace("Change Tasks", with: plan)
        return ["changed": ids.compactMap { store.plan.task($0) }.map(describe)]
    }

    private func delete(_ input: Object) throws -> Object {
        let ids = Set(input["ids"] as? [String] ?? [])
        let found = store.plan.tasks.filter { ids.contains($0.id) }
        guard !found.isEmpty else { throw ToolProblem("None of those task ids exist.") }
        store.edit("Delete Tasks") { $0.tasks.removeAll { ids.contains($0.id) } }
        return ["deleted": found.map(\.title)]
    }

    private func rule(_ input: Object, from day: Day) throws -> Repeat? {
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        let weekdays = try (input["weekdays"] as? [String] ?? []).map { name in
            guard let i = names.firstIndex(of: String(name.lowercased().prefix(3))) else { throw ToolProblem("'\(name)' is not a weekday.") }
            return i + 1
        }
        return switch input["repeat"] as? String ?? "once" {
        case "once": nil
        case "daily": Repeat(.day, from: day)
        case "weekly": Repeat(.week, weekdays: weekdays, from: day)
        case "biweekly": Repeat(.week, interval: 2, weekdays: weekdays, from: day)
        case "monthly": Repeat(.month, from: day)
        default: throw ToolProblem("'repeat' must be once, daily, weekly, biweekly or monthly.")
        }
    }

    private func setRepeat(_ id: String, _ row: Object, in plan: inout Plan) throws {
        guard row["repeat"] is String else { return }
        let day = plan.task(id)?.day.flatMap(Day.init(key:)) ?? store.today
        let rule = try rule(row, from: day)
        if rule != nil || plan.task(id)?.series != nil { plan.setRule(rule, task: id, today: store.today, now: store.now) }
    }

    private func time(_ input: Object, _ key: String, near: Int) throws -> Int? {
        guard let text = input[key] as? String else { return nil }
        guard let minute = Wording.parse(text, near: near) else { throw ToolProblem("'\(text)' is not a time. Use a time such as 7:15 PM.") }
        return minute
    }

    private func scope(_ input: Object) throws -> Scope? {
        switch input["scope"] as? String ?? "this_day" {
        case "this_day": nil
        case "future": .future
        case "all": .all
        default: throw ToolProblem("'scope' must be this_day, future or all.")
        }
    }

    private func changes(_ day: Day, since before: [Slot]) -> Object {
        let after = store.plan.slots(on: day)
        func line(_ slot: Slot) -> String { "\(Wording.name(slot.block)), \(Wording.range(slot))" }
        return [
            "date": day.key,
            "now": after.filter { slot in !before.contains(slot) }.map(line),
            "before": before.filter { slot in !after.contains(slot) }.map(line),
        ]
    }

    private static let kinds: [String: Kind] = ["deep_work": .deepWork, "shallow_work": .shallowWork]

    private func addBlock(_ input: Object) throws -> Object {
        var day = try date(input["date"])
        guard let title = input["title"] as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty else { throw ToolProblem("The block needs a title.") }
        guard let start = try time(input, "start", near: 720) else { throw ToolProblem("The block needs a start time.") }
        guard let end = try time(input, "end", near: start + 60) else { throw ToolProblem("The block needs an end time.") }
        let length = ((end - start) % 1440 + 1440) % 1440
        guard length >= Plan.shortest else { throw ToolProblem("A block must be at least \(Plan.shortest) minutes long.") }
        let rule = try rule(input, from: day)
        if let rule, let first = (0..<400).map(day.adding).first(where: rule.matches) { day = first }
        var block = Block(kind: Self.kinds[input["type"] as? String ?? ""] ?? .routine, title: title, start: start,
                          detail: input["description"] as? String ?? "", message: input["reminder"] as? String ?? "")
        if let name = input["project"] as? String { store.change { block.project = $0.projectID(named: name) } }
        let before = store.plan.slots(on: day)
        store.addBlock(block, length: length, on: day, rule: rule)
        store.selection = nil
        var result = changes(day, since: before)
        result["id"] = block.id
        result["repeat"] = rule?.summary ?? "Only this day"
        return result
    }

    private func updateBlock(_ input: Object) throws -> Object {
        let day = try date(input["date"])
        guard let slot = try block(input["block"], on: day) else { throw ToolProblem("Say which block to change.") }
        let id = slot.block.id, before = store.plan.slots(on: day), today = store.today
        let start = try time(input, "start", near: slot.start), end = try time(input, "end", near: slot.end)
        let scope = try scope(input), rule = try rule(input, from: day), repeats = input["repeat"] is String
        store.schedule("Change Block", replacingContent: true) { plan in
            let project = (input["project"] as? String).flatMap { plan.projectID(named: $0) }
            plan.update(on: day, id) { block in
                if let title = input["title"] as? String, !title.isEmpty { block.title = title }
                if let detail = input["description"] as? String { block.detail = detail }
                if let message = input["reminder"] as? String { block.message = message }
                if let project { block.project = project }
            }
            if let start { plan.setStart(on: day, id, to: start) }
            if let end { plan.setEnd(on: day, id, to: end) }
            if repeats {
                plan.setRule(rule, on: day, id, today: today)
            } else if let scope {
                plan.apply(from: day, id, scope, today: today)
            }
        }
        return changes(day, since: before)
    }

    private func checkBlock(_ input: Object) throws -> Object {
        let day = try date(input["date"])
        guard let slot = try block(input["block"], on: day), slot.block.kind.isWork else { throw ToolProblem("Only deep and shallow work blocks can be checked.") }
        guard slot.startDate <= store.now else { throw ToolProblem("\(slot.block.title) has not started yet.") }
        let text = input["status"] as? String ?? ""
        guard text == "clear" || Status(rawValue: text) != nil else { throw ToolProblem("'status' must be done, partly, missed or clear.") }
        store.setStatus(Status(rawValue: text), slot)
        return ["block": slot.block.title, "status": text, "deep_work_minutes": store.plan.stat(on: day).deep, "goal_minutes": store.plan.preferences.deepGoal]
    }

    private func deleteBlock(_ input: Object) throws -> Object {
        let day = try date(input["date"])
        guard let slot = try block(input["block"], on: day) else { throw ToolProblem("Say which block to delete.") }
        let before = store.plan.slots(on: day)
        store.delete(slot, try scope(input))
        return changes(day, since: before)
    }

    private func addLog(_ input: Object) throws -> Object {
        let entries = try rows(input, "entries").enumerated().map { i, row in
            guard let kind = (row["kind"] as? String).flatMap(Entry.Kind.init), let text = row["text"] as? String, !text.isEmpty else {
                throw ToolProblem("Every line needs a kind (task, reminder, event or note) and text.")
            }
            return Entry(kind, text, done: row["done"] as? Bool ?? false, important: row["important"] as? Bool ?? false,
                         at: store.now.addingTimeInterval(Double(i) / 1000))
        }
        guard (input["block"] as? String)?.lowercased() == Plan.journal || !entries.contains(where: { $0.kind == .reminder }) else {
            throw ToolProblem("Reminders go in the journal. Send block 'journal'.")
        }
        if let id = input["task_id"] as? String {
            guard store.plan.task(id) != nil else { throw ToolProblem("No task with id '\(id)'.") }
            store.edit("Write in Log") { plan in
                let i = plan.tasks.firstIndex { $0.id == id }!
                plan.tasks[i].log += entries
            }
            return describe(store.plan.task(id)!)
        }
        let day = try date(input["date"])
        if (input["block"] as? String)?.lowercased() == Plan.journal {
            store.editJournal("Write in Journal", day) { plan in
                for entry in entries { plan.writeJournal(entry.text, as: entry.kind, important: entry.important, on: day, now: entry.at) }
            }
            return ["journal": store.plan.journal(on: day).map(describe), "date": day.key]
        }
        guard let slot = try block(input["block"], on: day) ?? (day == store.today ? store.current : nil) else { throw ToolProblem("Say which task or block to write in.") }
        store.change { $0.setLog($0.log(on: day, slot.block.id) + entries, on: day, slot.block.id) }
        return ["block": slot.block.title, "date": day.key, "log": store.plan.log(on: day, slot.block.id).map(describe)]
    }

    private func updateProject(_ input: Object) throws -> Object {
        var plan = store.plan
        guard let name = input["name"] as? String, let id = plan.projectID(named: name),
              let i = plan.projects.firstIndex(where: { $0.id == id }) else { throw ToolProblem("The project needs a name.") }
        if let new = input["new_name"] as? String, !new.isEmpty { plan.projects[i].name = new }
        if let parent = input["parent"] as? String { plan.setParent(parent.isEmpty ? nil : plan.projectID(named: parent), of: id) }
        if let lists = input["lists"] as? [Object] {
            let old = plan.projects[i].lists
            let new = try lists.map { row in
                guard let name = row["name"] as? String, !name.isEmpty, let stage = (row["counts_as"] as? String).flatMap(Stage.init) else {
                    throw ToolProblem("Every list needs a name and counts_as.")
                }
                return old.first { $0.name.lowercased() == name.lowercased() && $0.stage == stage } ?? BoardList(name: name, stage: stage)
            }
            let kept = new.contains { $0.stage == .cancelled } ? new : new + BoardList.usual.filter { $0.stage == .cancelled }
            guard Set(kept.map(\.stage)).count == Stage.allCases.count else { throw ToolProblem("The board needs at least one todo, one doing and one done list.") }
            plan.projects[i].lists = kept
        }
        store.change { $0 = plan }
        let project = plan.projects[i]
        return ["name": project.name, "parent": plan.project(project.parent)?.name ?? "none", "lists": project.lists.map { ["name": $0.name, "counts_as": $0.stage.rawValue] }]
    }

    private func focus(_ input: Object) throws -> Object {
        switch input["action"] as? String {
        case "start":
            guard store.trackable != nil else { throw ToolProblem("The timer only runs in a deep or shallow work block.") }
            store.startFocus()
        case "pause": if store.plan.timer?.resumed != nil { store.controlFocus { $0.toggleFocus(now: $1) } }
        case "resume": if store.plan.timer == nil { store.startFocus() } else if store.plan.timer?.resumed == nil { store.controlFocus { $0.toggleFocus(now: $1) } }
        case "stop": store.controlFocus { $0.stopFocus(now: $1) }
        default: throw ToolProblem("'action' must be start, pause, resume or stop.")
        }
        guard let timer = store.plan.timer else { return ["timer": "stopped"] }
        return ["timer": timer.resumed == nil ? "paused" : "running", "title": timer.title, timer.countsUp ? "worked" : "left": Wording.timer(store.clock?.seconds ?? 0)]
    }

    private func progress(_ count: Int) -> Object {
        let plan = store.live, today = store.today, sessions = plan.deepSessions(on: today), stats = plan.stats(), streak = plan.streak(today: today)
        let days = (0..<min(max(count, 1), 365)).map { today.adding(-$0) }
        return [
            "deep_work_goal_minutes": plan.preferences.deepGoal, "deep_work_sessions_done_today": sessions.done, "deep_work_sessions_today": sessions.all, "streak_days": streak.current, "best_streak_days": streak.best,
            "days": days.map { day in
                let stat = stats[day] ?? DayStat()
                return ["date": day.key, "deep_work_minutes": stat.deep, "shallow_work_minutes": stat.shallow, "focus_minutes": stat.seconds / 60, "tasks_done": stat.done] as Object
            },
            "projects": plan.secondsByProject(since: days.last!).map {
                ["name": $0.project?.name ?? "No project", "focus_minutes": $0.seconds / 60] as Object
            },
        ]
    }
}
