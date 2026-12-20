import Foundation

public struct BoardList: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var stage: Stage

    public init(id: String = UUID().uuidString, name: String, stage: Stage) {
        self.id = id
        self.name = name
        self.stage = stage
    }

    public static let usual = [
        BoardList(id: "todo", name: "To Do", stage: .todo),
        BoardList(id: "doing", name: "Doing", stage: .doing),
        BoardList(id: "done", name: "Done", stage: .done),
        BoardList(id: "cancelled", name: "Cancelled", stage: .cancelled),
    ]
}

public struct Project: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: Int
    public var parent: String?
    public var lists = BoardList.usual
    public var order = 0.0

    public init(id: String = UUID().uuidString, name: String, color: Int, parent: String? = nil, order: Double = 0) {
        self.id = id
        self.name = name
        self.color = color
        self.parent = parent
        self.order = order
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decode(String.self, forKey: .name)
        color = try box.decode(Int.self, forKey: .color)
        parent = try box.decodeIfPresent(String.self, forKey: .parent)
        lists = try box.decodeIfPresent([BoardList].self, forKey: .lists) ?? BoardList.usual
        if !lists.contains(where: { $0.stage == .cancelled }) { lists += BoardList.usual.filter { $0.stage == .cancelled } }
        order = try box.decodeIfPresent(Double.self, forKey: .order) ?? 0
    }
}

public struct Tag: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var color: Int

    public init(id: String = UUID().uuidString, name: String, color: Int) {
        self.id = id
        self.name = name
        self.color = color
    }
}

public enum Priority: String, Codable, CaseIterable, Sendable {
    case high, medium, low
}

public enum Stage: String, Codable, CaseIterable, Sendable {
    case todo, doing, done, cancelled
    public var isOpen: Bool { self == .todo || self == .doing }
}

public enum Column: String, CaseIterable, Sendable {
    case brainDump, planned, doing, done, cancelled
}

public struct Entry: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case task, reminder, event, note
        public static let plain: [Kind] = [.task, .event, .note]
        public var next: Kind { self == .task ? .event : self == .event ? .note : .task }
    }

    public var id = UUID().uuidString
    public var kind: Kind
    public var text: String
    public var done = false
    public var important = false
    public var at: Date
    public var file: String?
    public var seconds: Int?
    public var time: Int?
    public var link: String?

    public init(_ kind: Kind, _ text: String, done: Bool = false, important: Bool = false, at: Date = Date()) {
        self.kind = kind
        self.text = text
        self.done = done
        self.important = important
        self.at = at
    }

    public static func parse(_ line: String, usual: Kind, at: Date = Date()) -> Entry? {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var kind = usual, important = false
        for _ in 0..<2 {
            guard let found = Mark.read(text + " ") else { break }
            text = found.rest
            kind = found.mark.kind ?? kind
            important = important || found.mark.important
        }
        return text.isEmpty ? nil : Entry(kind, text, important: important, at: at)
    }

    public static func notes(_ text: String, at: Date = Date()) -> [Entry] {
        text.split(separator: "\n").enumerated().compactMap { i, line in
            let clean = line.trimmingCharacters(in: .whitespaces)
            return clean.isEmpty ? nil : Entry(.note, clean, at: at.addingTimeInterval(Double(i) / 1000))
        }
    }
}

public struct Todo: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var project: String?
    public var list: String?
    public var tags: [String] = []
    public var priority: Priority?
    public var day: String?
    public var block: String?
    public var minutes: Int?
    public var log: [Entry] = []
    public var stage = Stage.todo
    public var doneAt: Date?
    public var created: Date
    public var order: Double
    public var series: String?

    public init(title: String, project: String? = nil, day: String? = nil, block: String? = nil, minutes: Int? = nil, created: Date = Date()) {
        id = UUID().uuidString
        self.title = title
        self.project = project
        self.day = day
        self.block = block
        self.minutes = minutes
        self.created = created
        order = created.timeIntervalSinceReferenceDate
    }

    private struct OldStep: Decodable {
        let title: String
        let done: Bool
    }

    private enum OldKeys: String, CodingKey { case note, subtasks }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        title = try box.decode(String.self, forKey: .title)
        project = try box.decodeIfPresent(String.self, forKey: .project)
        list = try box.decodeIfPresent(String.self, forKey: .list)
        tags = try box.decodeIfPresent([String].self, forKey: .tags) ?? []
        priority = try box.decodeIfPresent(Priority.self, forKey: .priority)
        day = try box.decodeIfPresent(String.self, forKey: .day)
        block = try box.decodeIfPresent(String.self, forKey: .block)
        minutes = try box.decodeIfPresent(Int.self, forKey: .minutes)
        stage = try box.decodeIfPresent(Stage.self, forKey: .stage) ?? .todo
        doneAt = try box.decodeIfPresent(Date.self, forKey: .doneAt)
        created = try box.decode(Date.self, forKey: .created)
        order = try box.decodeIfPresent(Double.self, forKey: .order) ?? created.timeIntervalSinceReferenceDate
        series = try box.decodeIfPresent(String.self, forKey: .series)
        log = try box.decodeIfPresent([Entry].self, forKey: .log) ?? []
        let old = try decoder.container(keyedBy: OldKeys.self)
        for (i, step) in (try old.decodeIfPresent([OldStep].self, forKey: .subtasks) ?? []).enumerated() {
            log.append(Entry(.task, step.title, done: step.done, at: created.addingTimeInterval(Double(i) / 1000)))
        }
        log += Entry.notes(try old.decodeIfPresent(String.self, forKey: .note) ?? "", at: created.addingTimeInterval(1))
    }

    public var column: Column {
        switch stage {
        case .done: .done
        case .cancelled: .cancelled
        case .doing: .doing
        case .todo: day == nil ? .brainDump : .planned
        }
    }

    public var steps: [Entry] { log.filter { $0.kind == .task } }
}

public struct Series: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var task: Todo
    public var rule: Repeat
    public var last: String?

    public init(id: String = UUID().uuidString, task: Todo, rule: Repeat, last: String?) {
        self.id = id
        self.task = task
        self.rule = rule
        self.last = last
    }
}

public struct Session: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var project: String?
    public var start: Date
    public var seconds: Int

    public init(id: String = UUID().uuidString, project: String? = nil, start: Date, seconds: Int) {
        self.id = id
        self.project = project
        self.start = start
        self.seconds = seconds
    }
}

public struct FocusTimer: Codable, Equatable, Sendable {
    public var id: String? = UUID().uuidString
    public var title: String
    public var project: String?
    public var day: String?
    public var block: String?
    public var up: Bool?
    public var isBreak: Bool
    public var length: Int
    public var began: Date
    public var resumed: Date?
    public var spent: Double = 0

    public var countsUp: Bool { up == true }

    public func elapsed(at now: Date) -> Double {
        let total = spent + max(0, resumed.map { now.timeIntervalSince($0) } ?? 0)
        return countsUp ? total : min(Double(length), total)
    }

    public func remaining(at now: Date) -> Int {
        max(0, Int((Double(length) - elapsed(at: now)).rounded(.up)))
    }
}

public enum TimerEvent: Equatable, Sendable {
    case blockOver(Slot?), sessionOver, breakOver
}

extension Plan {
    public static let journal = "journal"

    public func journal(on day: Day) -> [Entry] { log(on: day, Self.journal) }

    public var journalDays: [Day] {
        days.filter { $0.value.logs[Self.journal] != nil }.keys.compactMap(Day.init(key:)).sorted(by: >)
    }

    public var files: Set<String> {
        Set(days.values.flatMap { $0.logs.values.flatMap { $0 } }.compactMap(\.file) + tasks.flatMap(\.log).compactMap(\.file))
    }

    public func project(_ id: String?) -> Project? {
        projects.first { $0.id == id }
    }

    public func task(_ id: String?) -> Todo? {
        tasks.first { $0.id == id }
    }

    public func tasks(on day: Day, block id: String) -> [Todo] {
        tasks.filter { $0.day == day.key && $0.block == id }.sorted { $0.order < $1.order }
    }

    public func tasks(in column: Column, today: Day) -> [Todo] {
        let found = tasks.filter { $0.column == column }
        guard column == .done || column == .cancelled else { return found.sorted { $0.order < $1.order } }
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
        let project = Project(name: clean, color: color, order: (projects.map(\.order).max() ?? 0) + 1)
        projects.append(project)
        return project.id
    }

    public mutating func tagID(named name: String) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines), key = Self.simplified(clean)
        guard !key.isEmpty else { return nil }
        if let found = tags.first(where: { $0.id == clean || Self.simplified($0.name) == key }) { return found.id }
        let tag = Tag(name: clean, color: (tags.count + 4) % 8)
        tags.append(tag)
        return tag.id
    }

    public func children(of id: String?) -> [Project] {
        projects.filter { $0.parent == id && (id != nil || $0.parent == nil) }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    public var projectTree: [(project: Project, depth: Int)] {
        var result: [(Project, Int)] = []
        func add(_ parent: String?, _ depth: Int) {
            for project in children(of: parent) where !result.contains(where: { $0.0.id == project.id }) {
                result.append((project, depth))
                add(project.id, depth + 1)
            }
        }
        add(nil, 0)
        for project in projects where !result.contains(where: { $0.0.id == project.id }) { result.append((project, 0)) }
        return result
    }

    public func family(of id: String) -> Set<String> {
        var found: Set<String> = [id], queue = [id]
        while let next = queue.popLast() {
            for child in projects where child.parent == next && found.insert(child.id).inserted { queue.append(child.id) }
        }
        return found
    }

    public mutating func setParent(_ parent: String?, of id: String) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        if let parent, family(of: id).contains(parent) { return }
        projects[i].parent = parent
    }

    public func listID(of task: Todo, in project: Project) -> String? {
        if let list = project.lists.first(where: { $0.id == task.list }), list.stage == task.stage { return list.id }
        return (project.lists.first { $0.stage == task.stage } ?? project.lists.last)?.id
    }

    public func tasks(in list: BoardList, of project: Project) -> [Todo] {
        let family = family(of: project.id)
        return tasks.filter { $0.project.map(family.contains) ?? false && listID(of: $0, in: project) == list.id }
            .sorted { $0.order < $1.order }
    }

    public mutating func move(_ id: String, to list: BoardList, today: Day, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].list = list.id
        switch list.stage {
        case .todo: setStage(.todo, id, now: now)
        case .doing: move(id, to: .doing, today: today, now: now)
        case .done, .cancelled: setStage(list.stage, id, now: now)
        }
    }

    public mutating func put(_ id: String, before other: String?, among ids: [String]) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        let rest = ids.filter { $0 != id }.compactMap { task($0)?.order }.sorted()
        guard let target = other.flatMap({ task($0)?.order }), other != id else {
            if let last = rest.last, other == nil { tasks[i].order = last + 1 }
            return
        }
        let previous = rest.last { $0 < target }
        tasks[i].order = previous.map { ($0 + target) / 2 } ?? target - 1
    }

    public mutating func deleteList(_ list: String, of project: String) {
        guard let i = projects.firstIndex(where: { $0.id == project }), let old = projects[i].lists.first(where: { $0.id == list }),
              projects[i].lists.filter({ $0.stage == old.stage }).count > 1 else { return }
        projects[i].lists.removeAll { $0.id == list }
    }

    static func simplified(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public mutating func quickAdd(_ text: String, day: Day? = nil, block: String? = nil, now: Date = Date()) -> Todo? {
        var words: [Substring] = [], project: String?, minutes: Int?, tags: [String] = [], priority: Priority?
        for word in text.split(whereSeparator: \.isWhitespace) {
            if word.hasPrefix("#"), word.count > 1 {
                let tag = Self.simplified(String(word))
                project = projects.first { Self.simplified($0.name) == tag }?.id
                    ?? projects.first { Self.simplified($0.name).hasPrefix(tag) }?.id
                    ?? projectID(named: String(word.dropFirst()).replacingOccurrences(of: "-", with: " "))
            } else if word.hasPrefix("@"), word.count > 1 {
                if let id = tagID(named: String(word.dropFirst()).replacingOccurrences(of: "-", with: " ")) { tags.append(id) }
            } else if let level = ["!!!": Priority.high, "!!": .medium, "!": .low][word] {
                priority = level
            } else if let match = word.lowercased().wholeMatch(of: #/(\d{1,3})(m|min|h)/#), let count = Int(match.1) {
                minutes = match.2 == "h" ? count * 60 : count
            } else {
                words.append(word)
            }
        }
        guard !words.isEmpty else { return nil }
        if project == nil, let day, let block { project = slot(on: day, block)?.block.project }
        var task = Todo(title: words.joined(separator: " "), project: project, day: day?.key, block: block, minutes: minutes, created: now)
        task.tags = tags
        task.priority = priority
        tasks.append(task)
        return task
    }

    public func nextBlock(for project: String?, on day: Day, after now: Date) -> Slot? {
        let open = slots(on: day).filter { $0.endDate > now }
        var line: [String] = [], next = project
        while let id = next, !line.contains(id) {
            line.append(id)
            next = self.project(id)?.parent
        }
        return line.lazy.compactMap { id in open.first { $0.block.project == id } }.first
            ?? open.first { $0.block.kind == .deepWork && $0.block.project == nil }
            ?? open.first { $0.block.kind == .deepWork }
            ?? open.first { $0.block.kind.isWork }
    }

    public mutating func place(_ id: String, on day: Day?, block: String? = nil, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].day = day?.key
        tasks[i].block = day.flatMap { day in block ?? nextBlock(for: tasks[i].project, on: day, after: now)?.block.id }
    }

    public mutating func setStage(_ stage: Stage, _ id: String, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), tasks[i].stage != stage else { return }
        tasks[i].stage = stage
        tasks[i].doneAt = stage.isOpen ? nil : now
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
        case .cancelled:
            setStage(.cancelled, id, now: now)
        }
    }

    public mutating func rehomeTasks(today: Day, now: Date) {
        for task in tasks where task.stage.isOpen {
            guard let day = task.day.flatMap(Day.init(key:)), day >= today, let block = task.block, slot(on: day, block) == nil else { continue }
            place(task.id, on: day, now: now)
        }
    }

    public mutating func startDay(_ today: Day, now: Date) {
        for task in tasks where task.stage.isOpen && (task.day.map { $0 < today.key } ?? false) {
            let touched = task.log.contains { $0.done }
            if task.series != nil, !touched {
                tasks.removeAll { $0.id == task.id }
                continue
            }
            let i = tasks.firstIndex { $0.id == task.id }!
            tasks[i].day = nil
            tasks[i].block = nil
            tasks[i].stage = .todo
        }
        for i in series.indices where series[i].rule.matches(today) && series[i].last ?? "" < today.key {
            series[i].last = today.key
            let id = "\(series[i].id)-\(today.key)"
            guard !tasks.contains(where: { $0.id == id }) else { continue }
            var copy = fresh(series[i].task, now: now)
            copy.id = id
            copy.series = series[i].id
            copy.day = today.key
            if copy.block.flatMap({ slot(on: today, $0) }) == nil { copy.block = nextBlock(for: copy.project, on: today, after: now)?.block.id }
            tasks.append(copy)
        }
    }

    private func fresh(_ task: Todo, now: Date) -> Todo {
        var copy = task
        copy.stage = .todo
        copy.list = nil
        copy.doneAt = nil
        copy.created = now
        copy.log = task.log.filter { $0.kind == .task }.enumerated().map { i, entry in
            Entry(.task, entry.text, important: entry.important, at: now.addingTimeInterval(Double(i) / 1000))
        }
        return copy
    }

    public func coming(on day: Day, block id: String, today: Day) -> [Series] {
        guard day > today else { return [] }
        return series.filter { $0.task.block == id && $0.rule.matches(day) && $0.last ?? "" < day.key }
    }

    public mutating func setRule(_ rule: Repeat?, task id: String, today: Day, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        let old = tasks[i].series
        guard let rule else {
            series.removeAll { $0.id == old }
            for j in tasks.indices where old != nil && tasks[j].series == old { tasks[j].series = nil }
            return
        }
        if let j = series.firstIndex(where: { $0.id == old }) {
            series[j].rule = rule
            return
        }
        if tasks[i].day == nil { place(id, on: today, now: now) }
        let new = Series(task: tasks[i], rule: rule, last: max(tasks[i].day ?? today.key, today.key))
        series.append(new)
        tasks[i].series = new.id
    }

    public func differsFromSeries(_ task: Todo) -> Bool {
        guard let usual = series.first(where: { $0.id == task.series })?.task else { return false }
        return usual.title != task.title || usual.project != task.project || usual.tags != task.tags || usual.priority != task.priority
            || usual.block != task.block || usual.minutes != task.minutes
            || usual.steps.map(\.text) != task.steps.map(\.text)
    }

    public mutating func updateSeries(from id: String) {
        guard let task = task(id), let i = series.firstIndex(where: { $0.id == task.series }) else { return }
        series[i].task = task
    }

    public mutating func deleteSeries(_ id: String?, keeping: String? = nil) {
        guard let id else { return }
        series.removeAll { $0.id == id }
        tasks.removeAll { $0.series == id && $0.stage.isOpen && $0.id != keeping }
        for i in tasks.indices where tasks[i].series == id { tasks[i].series = nil }
    }

    public mutating func deleteProject(_ id: String) {
        let parent = project(id)?.parent
        projects.removeAll { $0.id == id }
        for i in projects.indices where projects[i].parent == id { projects[i].parent = parent }
        for i in tasks.indices where tasks[i].project == id { tasks[i].project = nil }
        for i in series.indices where series[i].task.project == id { series[i].task.project = nil }
        for i in routine.indices where routine[i].project == id { routine[i].project = nil }
        for i in extras.indices where extras[i].block.project == id { extras[i].block.project = nil }
        for key in days.keys {
            for i in days[key]?.blocks?.indices ?? 0..<0 where days[key]?.blocks?[i].project == id {
                days[key]?.blocks?[i].project = nil
            }
        }
    }

    public mutating func deleteTag(_ id: String) {
        tags.removeAll { $0.id == id }
        for i in tasks.indices { tasks[i].tags.removeAll { $0 == id } }
        for i in series.indices { series[i].task.tags.removeAll { $0 == id } }
    }

    public func trackable(at now: Date) -> Slot? {
        guard let slot = slot(at: now), slot.block.kind.isWork, !isOff(slot.day) else { return nil }
        return slot
    }

    public var timerSlot: Slot? {
        guard let timer, let day = timer.day.flatMap(Day.init(key:)), let block = timer.block else { return nil }
        return slot(on: day, block)
    }

    public mutating func startFocus(minutes: Int? = nil, now: Date) {
        stopFocus(now: now)
        guard let slot = trackable(at: now) else { return }
        let left = Int(slot.endDate.timeIntervalSince(now)), down = preferences.countsDown
        timer = FocusTimer(title: Wording.name(slot.block), project: slot.block.project, day: slot.day.key, block: slot.block.id, up: !down, isBreak: false,
                           length: down ? min(left, (minutes ?? preferences.focusMinutes) * 60) : left, began: now, resumed: now)
    }

    public mutating func toggleFocus(now: Date) {
        guard var current = timer else { return }
        if current.countsUp { return stopFocus(now: now) }
        if current.resumed == nil {
            current.resumed = now
        } else {
            current.spent = current.elapsed(at: now)
            current.resumed = nil
        }
        timer = current
    }

    public mutating func extendFocus(by minutes: Int, now: Date) {
        guard let current = timer, let end = timerSlot?.endDate else { return }
        timer?.length = min(current.length + minutes * 60, Int(current.elapsed(at: now) + end.timeIntervalSince(now)))
    }

    public mutating func stopFocus(now: Date) {
        guard let current = timer else { return }
        let seconds = Int(current.elapsed(at: min(now, timerSlot?.endDate ?? now)))
        timer = nil
        guard !current.isBreak, seconds >= 10 else { return }
        sessions.append(Session(id: current.id ?? UUID().uuidString, project: current.project, start: current.began, seconds: seconds))
    }

    public mutating func finishFocus(now: Date) -> TimerEvent? {
        guard let current = timer else { return nil }
        let slot = timerSlot
        guard let end = slot?.endDate, now < end else {
            stopFocus(now: now)
            return .blockOver(slot)
        }
        guard !current.countsUp, current.remaining(at: now) <= 0 else { return nil }
        stopFocus(now: now)
        if current.isBreak { return .breakOver }
        let rest = min(preferences.breakMinutes * 60, Int(end.timeIntervalSince(now)))
        if rest >= 60 {
            timer = FocusTimer(title: "Break", day: current.day, block: current.block, isBreak: true, length: rest, began: now, resumed: now)
        }
        return .sessionOver
    }

    public func autoStart(at now: Date, after last: String?) -> Slot? {
        guard preferences.autoStarts, timer == nil, let slot = trackable(at: now), slot.block.kind == .deepWork, slot.id != last else { return nil }
        return slot
    }

    public func summary(_ slot: Slot) -> String {
        let today = logicalDay(Date())
        let open = tasks(on: slot.day, block: slot.block.id).filter { $0.stage != .cancelled }.map(\.title) + coming(on: slot.day, block: slot.block.id, today: today).map(\.task.title)
        if !open.isEmpty { return open.joined(separator: ", ") }
        return [project(slot.block.project)?.name, slot.block.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    public func speech(_ slot: Slot, minutes: Int) -> String {
        let open = tasks(on: slot.day, block: slot.block.id).filter(\.stage.isOpen).map(\.title)
        let name = slot.block.kind.isWork ? project(slot.block.project)?.name : nil
        return Wording.speech(slot.block, minutes: minutes, extra: open.isEmpty ? name : open.joined(separator: ", "))
    }
}

extension Plan {
    public func logicalDay(_ date: Date) -> Day {
        Day(date.addingTimeInterval(Double(-routine[0].start * 60)))
    }

    public func secondsByProject(since day: Day) -> [(project: Project?, seconds: Int)] {
        let recent = sessions.filter { logicalDay($0.start) >= day }
        return Dictionary(grouping: recent) { project($0.project)?.id }
            .map { (project($0.key), $0.value.reduce(0) { $0 + $1.seconds }) }
            .sorted { ($0.1, $1.0?.name ?? "") > ($1.1, $0.0?.name ?? "") }
    }
}
