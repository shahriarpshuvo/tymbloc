import Foundation

public enum Kind: String, Codable, CaseIterable, Sendable {
    case deepWork, routine
}

public struct Block: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: Kind
    public var title: String
    public var start: Int
    public var detail: String
    public var message: String
    public var project: String?

    public init(id: String = UUID().uuidString, kind: Kind, title: String, start: Int, detail: String = "", message: String = "", project: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.start = start
        self.detail = detail
        self.message = message
        self.project = project
    }
}

public struct DayRecord: Codable, Equatable, Sendable {
    public var blocks: [Block]?
    public var notes: [String: String] = [:]
    public var off = false
    public init() {}
}

public struct Preferences: Codable, Equatable, Sendable {
    public var alerts = [5, 0]
    public var speaks = true
    public var voice: String?
    public var volume = 1.0
    public var focusMinutes = 25
    public var breakMinutes = 5
    public init() {}

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        alerts = try box.decodeIfPresent([Int].self, forKey: .alerts) ?? alerts
        speaks = try box.decodeIfPresent(Bool.self, forKey: .speaks) ?? speaks
        voice = try box.decodeIfPresent(String.self, forKey: .voice)
        volume = try box.decodeIfPresent(Double.self, forKey: .volume) ?? volume
        focusMinutes = try box.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? focusMinutes
        breakMinutes = try box.decodeIfPresent(Int.self, forKey: .breakMinutes) ?? breakMinutes
    }
}

public struct Slot: Equatable, Identifiable, Sendable {
    public let day: Day
    public let block: Block
    public let end: Int
    public var id: String { day.key + block.id }
    public var start: Int { block.start }
    public var startDate: Date { day.date(minute: start) }
    public var endDate: Date { day.date(minute: end) }
}

public struct Alert: Equatable, Sendable {
    public let slot: Slot
    public let minutes: Int
    public let date: Date
}

public struct Plan: Codable, Equatable, Sendable {
    public static let shortest = 15
    static let dayLength = 1440

    public var routine: [Block]
    public var days: [String: DayRecord] = [:]
    public var preferences = Preferences()
    public var projects: [Project]
    public var tasks: [Todo] = []
    public var sessions: [Session] = []
    public var timer: FocusTimer?
    public var savedAt: Date?

    public init(routine: [Block] = Plan.starterRoutine, projects: [Project] = Plan.starterProjects) {
        self.routine = routine
        self.projects = projects
    }

    private struct LegacyBlock: Decodable {
        let id: String
        let tasks: [String]?
    }

    private struct LegacyDay: Decodable {
        let blocks: [LegacyBlock]?
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        routine = try box.decode([Block].self, forKey: .routine)
        guard !routine.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .routine, in: box, debugDescription: "The routine is empty.")
        }
        days = try box.decodeIfPresent([String: DayRecord].self, forKey: .days) ?? [:]
        preferences = try box.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
        projects = try box.decodeIfPresent([Project].self, forKey: .projects) ?? []
        tasks = try box.decodeIfPresent([Todo].self, forKey: .tasks) ?? []
        sessions = try box.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        timer = try box.decodeIfPresent(FocusTimer.self, forKey: .timer)
        savedAt = try box.decodeIfPresent(Date.self, forKey: .savedAt)

        let old = try box.decode([LegacyBlock].self, forKey: .routine)
        for (i, block) in old.enumerated() {
            guard let names = block.tasks else { continue }
            if names.count == 1 {
                routine[i].project = projectID(named: names[0])
            } else if routine[i].detail.isEmpty {
                routine[i].detail = names.joined(separator: ", ")
            }
        }
        for (key, record) in try box.decodeIfPresent([String: LegacyDay].self, forKey: .days) ?? [:] {
            for (i, block) in (record.blocks ?? []).enumerated() {
                guard let names = block.tasks else { continue }
                let usual = routine.first { $0.id == block.id }
                days[key]?.blocks?[i].project = usual?.project
                if names == old.first(where: { $0.id == block.id })?.tasks {
                    days[key]?.blocks?[i].detail = usual?.detail ?? ""
                } else {
                    tasks += names.map { Todo(title: $0, project: usual?.project, day: key, block: block.id) }
                }
            }
        }
    }

    public func blocks(on day: Day) -> [Block] {
        days[day.key]?.blocks ?? routine
    }

    public func isOff(_ day: Day) -> Bool {
        days[day.key]?.off ?? false
    }

    public func note(on day: Day, _ id: String) -> String {
        days[day.key]?.notes[id] ?? ""
    }

    public mutating func setOff(_ off: Bool, on day: Day) {
        days[day.key, default: DayRecord()].off = off
        prune()
    }

    public mutating func setNote(_ text: String, on day: Day, _ id: String) {
        days[day.key, default: DayRecord()].notes[id] = text.isEmpty ? nil : text
        prune()
    }

    public func slots(on day: Day) -> [Slot] {
        let list = blocks(on: day)
        let last = dayEnd(day)
        return list.indices.map { i in
            let end = i + 1 < list.count ? list[i + 1].start : max(last, list[i].start + 5)
            return Slot(day: day, block: list[i], end: end)
        }
    }

    public func slot(on day: Day, _ id: String) -> Slot? {
        slots(on: day).first { $0.block.id == id }
    }

    func dayEnd(_ day: Day) -> Int {
        blocks(on: day.adding(1))[0].start + Self.dayLength
    }

    public func slot(at date: Date) -> Slot? {
        let day = Day(date)
        return [day.adding(-1), day, day.adding(1)]
            .flatMap(slots)
            .last { $0.startDate <= date && date < $0.endDate }
    }

    public func upcoming(after date: Date) -> Slot? {
        let day = Day(date)
        return (-1...14).lazy
            .map(day.adding)
            .filter { !isOff($0) }
            .flatMap(slots)
            .first { $0.startDate > date }
    }

    public func alerts(after from: Date, through to: Date) -> [Alert] {
        let day = Day(to)
        return (-1...1).map(day.adding)
            .filter { !isOff($0) }
            .flatMap(slots)
            .flatMap { slot in
                Set(preferences.alerts).map {
                    Alert(slot: slot, minutes: $0, date: slot.startDate.addingTimeInterval(Double(-$0 * 60)))
                }
            }
            .filter { $0.date > from && $0.date <= to }
            .sorted { ($0.date, $0.minutes) < ($1.date, $1.minutes) }
    }

    public mutating func update(on day: Day, _ id: String, _ change: (inout Block) -> Void) {
        var list = blocks(on: day)
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[i])
        write(list, on: day)
        prune()
    }

    public mutating func setStart(on day: Day, _ id: String, to minute: Int) {
        guard let i = blocks(on: day).firstIndex(where: { $0.id == id }) else { return }
        setEdge(i, on: day, to: minute)
        prune()
    }

    public mutating func setEnd(on day: Day, _ id: String, to minute: Int) {
        guard let i = blocks(on: day).firstIndex(where: { $0.id == id }) else { return }
        setEdge(i + 1, on: day, to: minute)
        prune()
    }

    public mutating func move(on day: Day, _ id: String, by delta: Int) {
        let list = slots(on: day)
        guard let i = list.firstIndex(where: { $0.block.id == id }) else { return }
        let length = list[i].end - list[i].start
        let low = i == 0 ? lowestStart(of: day) : list[0].start + Self.shortest * i
        let high = i == list.count - 1 ? highestEnd(of: day) : dayEnd(day) - Self.shortest * (list.count - 1 - i)
        let start = max(low, min(list[i].start + delta, high - length))
        if delta > 0 {
            setEdge(i + 1, on: day, to: start + length)
            setEdge(i, on: day, to: start)
        } else {
            setEdge(i, on: day, to: start)
            setEdge(i + 1, on: day, to: start + length)
        }
        prune()
    }

    public mutating func split(on day: Day, _ id: String) -> String? {
        guard let slot = slot(on: day, id), slot.end - slot.start >= Self.shortest * 2 else { return nil }
        var list = blocks(on: day)
        let i = list.firstIndex { $0.id == id }!
        let middle = (slot.start + slot.end) / 2 / 5 * 5
        let new = Block(kind: slot.block.kind, title: "New block", start: middle)
        list.insert(new, at: i + 1)
        write(list, on: day)
        return new.id
    }

    public mutating func delete(on day: Day, _ id: String, everyDay: Bool, today: Day) {
        func remove(_ list: inout [Block]) {
            guard list.count > 1, let i = list.firstIndex(where: { $0.id == id }) else { return }
            if i == 0 { list[1].start = list[0].start }
            list.remove(at: i)
        }
        var list = blocks(on: day)
        remove(&list)
        if everyDay { changeRoutine(today: today) { remove(&$0) } }
        write(list, on: day)
        prune()
    }

    public func isChanged(on day: Day, _ id: String) -> Bool {
        guard let slot = slot(on: day, id) else { return false }
        guard let i = routine.firstIndex(where: { $0.id == id }) else { return true }
        let end = i + 1 < routine.count ? routine[i + 1].start : routine[0].start + Self.dayLength
        return routine[i] != slot.block || end != slot.end
    }

    public mutating func useEveryDay(from day: Day, _ id: String, today: Day) {
        guard let slot = slot(on: day, id) else { return }
        changeRoutine(today: today) { list in
            let i: Int
            if let found = list.firstIndex(where: { $0.id == id }) {
                let start = list[found].start
                list[found] = slot.block
                list[found].start = start
                i = found
            } else {
                i = max(1, list.firstIndex { $0.start > slot.start } ?? list.count)
                list.insert(slot.block, at: i)
            }
            Self.shift(&list, i, to: slot.start, end: list[0].start + Self.dayLength)
            if i + 1 < list.count {
                Self.shift(&list, i + 1, to: slot.end, end: list[0].start + Self.dayLength)
            } else {
                Self.shift(&list, 0, to: slot.end - Self.dayLength, end: slot.end)
            }
        }
        prune()
    }

    public mutating func reset(_ day: Day) {
        days[day.key]?.blocks = nil
        prune()
    }

    public mutating func prune() {
        for (key, record) in days {
            if record.blocks == routine { days[key]?.blocks = nil }
            if days[key] == DayRecord() { days[key] = nil }
        }
    }

    private mutating func changeRoutine(today: Day, _ change: (inout [Block]) -> Void) {
        for (key, record) in days where key < today.key && record.blocks == nil && !record.notes.isEmpty {
            days[key]?.blocks = routine
        }
        for (key, record) in days where key >= today.key {
            guard var list = record.blocks else { continue }
            change(&list)
            days[key]?.blocks = list
        }
        change(&routine)
    }

    private mutating func write(_ list: [Block], on day: Day) {
        days[day.key, default: DayRecord()].blocks = list
    }

    private func lowestStart(of day: Day) -> Int {
        blocks(on: day.adding(-1)).last!.start - Self.dayLength + Self.shortest
    }

    private func highestEnd(of day: Day) -> Int {
        let next = slots(on: day.adding(1))[0]
        return next.end + Self.dayLength - Self.shortest
    }

    private mutating func setEdge(_ i: Int, on day: Day, to minute: Int) {
        var list = blocks(on: day)
        if i == list.count {
            let next = day.adding(1)
            var after = blocks(on: next)
            let low = list[i - 1].start + Self.shortest
            after[0].start = max(low, min(minute, highestEnd(of: day))) - Self.dayLength
            write(after, on: next)
            return
        }
        Self.shift(&list, i, to: i == 0 ? max(minute, lowestStart(of: day)) : minute, end: dayEnd(day))
        write(list, on: day)
    }

    static func shift(_ list: inout [Block], _ i: Int, to minute: Int, end: Int) {
        let high = end - shortest * (list.count - i)
        if i == 0 {
            list[0].start = min(minute, high)
        } else {
            list[i].start = max(list[0].start + shortest * i, min(minute, high))
            for j in stride(from: i - 1, to: 0, by: -1) {
                list[j].start = min(list[j].start, list[j + 1].start - shortest)
            }
        }
        for j in list.indices where j > i {
            list[j].start = max(list[j].start, list[j - 1].start + shortest)
        }
    }
}
