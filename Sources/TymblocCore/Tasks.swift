import Foundation

public struct Project: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: Int

    public init(id: String = UUID().uuidString, name: String, color: Int) {
        self.id = id
        self.name = name
        self.color = color
    }
}

public struct Subtask: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var done: Bool

    public init(title: String, done: Bool = false) {
        id = UUID().uuidString
        self.title = title
        self.done = done
    }
}

public enum Stage: String, Codable, CaseIterable, Sendable {
    case todo, doing, done
}

public enum Column: String, CaseIterable, Sendable {
    case brainDump, planned, doing, done
}

public struct Todo: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var note = ""
    public var project: String?
    public var day: String?
    public var block: String?
    public var minutes: Int?
    public var subtasks: [Subtask] = []
    public var stage = Stage.todo
    public var doneAt: Date?
    public var created: Date

    public init(title: String, project: String? = nil, day: String? = nil, block: String? = nil, minutes: Int? = nil, created: Date = Date()) {
        id = UUID().uuidString
        self.title = title
        self.project = project
        self.day = day
        self.block = block
        self.minutes = minutes
        self.created = created
    }

    public var column: Column {
        switch stage {
        case .done: .done
        case .doing: .doing
        case .todo: day == nil ? .brainDump : .planned
        }
    }
}

public struct Session: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID().uuidString
    public var task: String?
    public var project: String?
    public var start: Date
    public var seconds: Int

    public init(task: String? = nil, project: String? = nil, start: Date, seconds: Int) {
        self.task = task
        self.project = project
        self.start = start
        self.seconds = seconds
    }
}

public struct FocusTimer: Codable, Equatable, Sendable {
    public var title: String
    public var task: String?
    public var project: String?
    public var isBreak: Bool
    public var length: Int
    public var began: Date
    public var resumed: Date?
    public var spent: Double = 0

    public func elapsed(at now: Date) -> Double {
        min(Double(length), spent + max(0, resumed.map { now.timeIntervalSince($0) } ?? 0))
    }

    public func remaining(at now: Date) -> Int {
        Int((Double(length) - elapsed(at: now)).rounded(.up))
    }
}

extension Plan {
    public func project(_ id: String?) -> Project? {
        projects.first { $0.id == id }
    }

    public func task(_ id: String?) -> Todo? {
        tasks.first { $0.id == id }
    }

    public func tasks(on day: Day, block id: String) -> [Todo] {
        tasks.filter { $0.day == day.key && $0.block == id }
    }

    public func tasks(in column: Column, today: Day) -> [Todo] {
        let found = tasks.filter { $0.column == column }
        guard column == .done else { return found }
        let oldest = today.adding(-7).date(minute: 0)
        return found.filter { ($0.doneAt ?? $0.created) > oldest }.sorted { ($0.doneAt ?? $0.created) > ($1.doneAt ?? $1.created) }
    }

    public mutating func projectID(named name: String) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let key = Self.simplified(clean)
        if let found = projects.first(where: { $0.id == clean || Self.simplified($0.name) == key }) { return found.id }
        let used = projects.map(\.color)
        let color = (0..<8).min { a, b in used.filter { $0 == a }.count < used.filter { $0 == b }.count } ?? 0
        let project = Project(name: clean, color: color)
        projects.append(project)
        return project.id
    }

    static func simplified(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public mutating func quickAdd(_ text: String, day: Day? = nil, block: String? = nil, now: Date = Date()) -> Todo? {
        var words: [Substring] = [], project: String?, minutes: Int?
        for word in text.split(whereSeparator: \.isWhitespace) {
            if word.hasPrefix("#"), word.count > 1 {
                let tag = Self.simplified(String(word))
                project = projects.first { Self.simplified($0.name) == tag }?.id
                    ?? projects.first { Self.simplified($0.name).hasPrefix(tag) }?.id
                    ?? projectID(named: String(word.dropFirst()).replacingOccurrences(of: "-", with: " "))
            } else if let match = word.lowercased().wholeMatch(of: #/(\d{1,3})(m|min|h)/#), let count = Int(match.1) {
                minutes = match.2 == "h" ? count * 60 : count
            } else {
                words.append(word)
            }
        }
        guard !words.isEmpty else { return nil }
        if project == nil, let day, let block { project = slot(on: day, block)?.block.project }
        let task = Todo(title: words.joined(separator: " "), project: project, day: day?.key, block: block, minutes: minutes, created: now)
        tasks.append(task)
        return task
    }

    public func nextBlock(for project: String?, on day: Day, after now: Date) -> Slot? {
        let open = slots(on: day).filter { $0.endDate > now }
        return open.first { project != nil && $0.block.project == project }
            ?? open.first { $0.block.kind == .deepWork && $0.block.project == nil }
            ?? open.first { $0.block.kind == .deepWork }
    }

    public mutating func place(_ id: String, on day: Day?, block: String? = nil, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].day = day?.key
        tasks[i].block = day.flatMap { day in block ?? nextBlock(for: tasks[i].project, on: day, after: now)?.block.id }
    }

    public mutating func setStage(_ stage: Stage, _ id: String, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), tasks[i].stage != stage else { return }
        tasks[i].stage = stage
        tasks[i].doneAt = stage == .done ? now : nil
        if stage == .done, timer?.task == id, timer?.isBreak == false { stopFocus(now: now) }
    }

    public mutating func move(_ id: String, to column: Column, today: Day, now: Date) {
        guard let task = task(id) else { return }
        switch column {
        case .brainDump:
            setStage(.todo, id, now: now)
            place(id, on: nil, now: now)
        case .planned:
            setStage(.todo, id, now: now)
            if task.day == nil || task.day! < today.key { place(id, on: today, now: now) }
        case .doing:
            setStage(.doing, id, now: now)
            if task.day == nil || task.day! < today.key { place(id, on: today, now: now) }
        case .done:
            setStage(.done, id, now: now)
        }
    }

    public mutating func returnUnfinished(before today: Day) {
        for i in tasks.indices where tasks[i].stage != .done {
            guard let day = tasks[i].day, day < today.key else { continue }
            tasks[i].day = nil
            tasks[i].block = nil
            tasks[i].stage = .todo
        }
    }

    public mutating func deleteProject(_ id: String) {
        projects.removeAll { $0.id == id }
        for i in tasks.indices where tasks[i].project == id { tasks[i].project = nil }
        for i in routine.indices where routine[i].project == id { routine[i].project = nil }
        for key in days.keys {
            for i in days[key]?.blocks?.indices ?? 0..<0 where days[key]?.blocks?[i].project == id {
                days[key]?.blocks?[i].project = nil
            }
        }
    }

    public mutating func startFocus(task id: String? = nil, now: Date) {
        stopFocus(now: now)
        let minutes = preferences.focusMinutes
        if let task = task(id) {
            timer = FocusTimer(title: task.title, task: task.id, project: task.project, isBreak: false, length: minutes * 60, began: now, resumed: now)
            if task.stage == .todo { setStage(.doing, task.id, now: now) }
        } else {
            let block = slot(at: now)?.block
            timer = FocusTimer(title: block.map(Wording.name) ?? "Focus", project: block?.project, isBreak: false, length: minutes * 60, began: now, resumed: now)
        }
    }

    public mutating func toggleFocus(now: Date) {
        guard var current = timer else { return }
        if current.resumed == nil {
            current.resumed = now
        } else {
            current.spent = current.elapsed(at: now)
            current.resumed = nil
        }
        timer = current
    }

    public mutating func stopFocus(now: Date) {
        guard let current = timer else { return }
        timer = nil
        let seconds = Int(current.elapsed(at: now))
        guard !current.isBreak, seconds >= 60 else { return }
        sessions.append(Session(task: current.task, project: current.project, start: current.began, seconds: seconds))
    }

    public mutating func finishFocus(now: Date) -> FocusTimer? {
        guard let current = timer, current.remaining(at: now) <= 0 else { return nil }
        stopFocus(now: now)
        if !current.isBreak, preferences.breakMinutes > 0 {
            timer = FocusTimer(title: "Break", task: current.task, isBreak: true, length: preferences.breakMinutes * 60, began: now, resumed: now)
        }
        return current
    }

    public func secondsSpent(on task: String) -> Int {
        sessions.filter { $0.task == task }.reduce(0) { $0 + $1.seconds }
    }

    public func summary(_ slot: Slot) -> String {
        let open = tasks(on: slot.day, block: slot.block.id).map(\.title)
        if !open.isEmpty { return open.joined(separator: ", ") }
        return [project(slot.block.project)?.name, slot.block.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    public func speech(_ slot: Slot, minutes: Int) -> String {
        let open = tasks(on: slot.day, block: slot.block.id).filter { $0.stage != .done }.map(\.title)
        let name = slot.block.kind == .deepWork ? project(slot.block.project)?.name : nil
        return Wording.speech(slot.block, minutes: minutes, extra: open.isEmpty ? name : open.joined(separator: ", "))
    }
}

public struct DayStat: Equatable, Sendable {
    public var seconds = 0
    public var done = 0
    public init() {}
    public var score: Int { done + Int((Double(seconds) / 1500).rounded(.up)) }
    public var level: Int {
        switch score {
        case 0: 0
        case 1...2: 1
        case 3...5: 2
        case 6...8: 3
        default: 4
        }
    }
}

extension Plan {
    public func logicalDay(_ date: Date) -> Day {
        Day(date.addingTimeInterval(Double(-routine[0].start * 60)))
    }

    public func stats() -> [Day: DayStat] {
        var result: [Day: DayStat] = [:]
        for session in sessions { result[logicalDay(session.start), default: DayStat()].seconds += session.seconds }
        for task in tasks {
            if let date = task.doneAt { result[logicalDay(date), default: DayStat()].done += 1 }
        }
        return result
    }

    public func streak(today: Day) -> (current: Int, best: Int) {
        let active = stats().filter { $0.value.score > 0 }.keys
        guard var day = active.min() else { return (0, 0) }
        let set = Set(active)
        var run = 0, best = 0
        while day <= today {
            if set.contains(day) {
                run += 1
            } else if day != today, !isOff(day) {
                run = 0
            }
            best = max(best, run)
            day = day.adding(1)
        }
        return (run, best)
    }

    public func secondsByProject(since day: Day) -> [(project: Project?, seconds: Int)] {
        let recent = sessions.filter { logicalDay($0.start) >= day }
        return Dictionary(grouping: recent) { project($0.project)?.id }
            .map { (project($0.key), $0.value.reduce(0) { $0 + $1.seconds }) }
            .sorted { ($0.1, $1.0?.name ?? "") > ($1.1, $0.0?.name ?? "") }
    }
}
