import Foundation

public enum Kind: String, Codable, CaseIterable, Sendable {
    case deepWork, shallowWork, routine
    public var isWork: Bool { self != .routine }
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

public struct Extra: Codable, Equatable, Identifiable, Sendable {
    public var block: Block
    public var length: Int
    public var day: String
    public var rule: Repeat?
    public var id: String { block.id }

    public init(block: Block, length: Int, day: Day, rule: Repeat? = nil) {
        self.block = block
        self.length = length
        self.day = day.key
        self.rule = rule
    }

    public func matches(_ day: Day) -> Bool { rule?.matches(day) ?? (day.key == self.day) }
}

public struct DayRecord: Codable, Equatable, Sendable {
    public var blocks: [Block]?
    public var off = false
    public var logs: [String: [Entry]] = [:]
    public var checks: [String: Check] = [:]
    public init() {}

    private enum Keys: String, CodingKey { case blocks, off, logs, notes, checks }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        blocks = try box.decodeIfPresent([Block].self, forKey: .blocks)
        off = try box.decodeIfPresent(Bool.self, forKey: .off) ?? false
        logs = try box.decodeIfPresent([String: [Entry]].self, forKey: .logs) ?? [:]
        checks = try box.decodeIfPresent([String: Check].self, forKey: .checks) ?? [:]
        for (id, text) in try box.decodeIfPresent([String: String].self, forKey: .notes) ?? [:] {
            logs[id, default: []] += Entry.notes(text)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Keys.self)
        try box.encodeIfPresent(blocks, forKey: .blocks)
        if off { try box.encode(off, forKey: .off) }
        if !logs.isEmpty { try box.encode(logs, forKey: .logs) }
        if !checks.isEmpty { try box.encode(checks, forKey: .checks) }
    }
}

public struct Playlist: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public init?(link: String) {
        let clean = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = clean.wholeMatch(of: #/(?:(?:https?:\/\/)?open\.spotify\.com\/(?:intl-[a-z-]+\/)?|spotify:)(playlist|album)[\/:]([A-Za-z0-9]+)\/?(?:\?.*)?/#) else { return nil }
        self.init(id: "spotify:\(match.1):\(match.2)", name: match.1 == "album" ? "Album" : "Playlist")
    }

    public var page: String { "https://open.spotify.com/" + id.split(separator: ":").dropFirst().joined(separator: "/") }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var alerts = [5, 0]
    public var speaks = true
    public var voice: String?
    public var volume = 1.0
    public var focusMinutes = 60
    public var breakMinutes = 15
    public var deepGoal = 480
    public var countsDown = false
    public var autoStarts = false
    public var playlists: [Playlist] = []
    public var playlist: String?
    public var playsWithFocus = true
    public init() {}

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        alerts = try box.decodeIfPresent([Int].self, forKey: .alerts) ?? alerts
        speaks = try box.decodeIfPresent(Bool.self, forKey: .speaks) ?? speaks
        voice = try box.decodeIfPresent(String.self, forKey: .voice)
        volume = try box.decodeIfPresent(Double.self, forKey: .volume) ?? volume
        focusMinutes = try box.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? focusMinutes
        breakMinutes = try box.decodeIfPresent(Int.self, forKey: .breakMinutes) ?? breakMinutes
        deepGoal = try box.decodeIfPresent(Int.self, forKey: .deepGoal) ?? deepGoal
        countsDown = try box.decodeIfPresent(Bool.self, forKey: .countsDown) ?? countsDown
        autoStarts = try box.decodeIfPresent(Bool.self, forKey: .autoStarts) ?? autoStarts
        playlists = try box.decodeIfPresent([Playlist].self, forKey: .playlists) ?? playlists
        playlist = try box.decodeIfPresent(String.self, forKey: .playlist)
        playsWithFocus = try box.decodeIfPresent(Bool.self, forKey: .playsWithFocus) ?? playsWithFocus
    }

    public var music: Playlist? { playlists.first { $0.id == playlist } ?? playlists.first }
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

public enum Scope: Sendable {
    case future, all
}

public struct Plan: Codable, Equatable, Sendable {
    public static let shortest = 15
    static let dayLength = 1440

    public var routine: [Block]
    public var extras: [Extra] = []
    public var days: [String: DayRecord] = [:]
    public var preferences = Preferences()
    public var projects: [Project]
    public var tags: [Tag] = []
    public var tasks: [Todo] = []
    public var series: [Series] = []
    public var sessions: [Session] = []
    public var timer: FocusTimer?
    public var stamps: [String: Date] = [:]

    public init(routine: [Block] = Plan.starterRoutine, extras: [Extra] = [], projects: [Project] = Plan.starterProjects) {
        self.routine = routine
        self.extras = extras
        self.projects = projects
    }

    public func base(on day: Day) -> [Block] {
        extras.filter { $0.matches(day) }.reduce(routine) { Self.lay($1.block, length: $1.length, over: $0) }
    }

    public func blocks(on day: Day) -> [Block] {
        days[day.key]?.blocks ?? base(on: day)
    }

    public func isOff(_ day: Day) -> Bool {
        days[day.key]?.off ?? false
    }

    public func log(on day: Day, _ id: String) -> [Entry] {
        days[day.key]?.logs[id] ?? []
    }

    public mutating func setLog(_ entries: [Entry], on day: Day, _ id: String) {
        days[day.key, default: DayRecord()].logs[id] = entries.isEmpty ? nil : entries
        prune()
    }

    public mutating func setOff(_ off: Bool, on day: Day) {
        days[day.key, default: DayRecord()].off = off
        prune()
    }

    public func slots(on day: Day) -> [Slot] {
        Self.slots(blocks(on: day), day, end: dayEnd(day))
    }

    private static func slots(_ list: [Block], _ day: Day, end last: Int) -> [Slot] {
        list.indices.map { i in
            Slot(day: day, block: list[i], end: i + 1 < list.count ? list[i + 1].start : max(last, list[i].start + 5))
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
        let new = Block(kind: slot.block.kind, title: "New block", start: (slot.start + slot.end) / 2 / 5 * 5)
        list.insert(new, at: i + 1)
        write(list, on: day)
        return new.id
    }

    public func minute(_ minute: Int, in day: Day) -> Int {
        let first = blocks(on: day)[0].start
        return first + ((minute - first) % Self.dayLength + Self.dayLength) % Self.dayLength
    }

    public mutating func addBlock(_ block: Block, length: Int, on day: Day, rule: Repeat?, today: Day) {
        var block = block
        block.start = minute(block.start, in: day)
        let length = max(Self.shortest, min(length, Self.dayLength - Self.shortest))
        if let rule, rule.isDaily {
            freeze(before: day, today: today)
            routine = Self.lay(block, length: length, over: routine)
        } else {
            extras.append(Extra(block: block, length: length, day: day, rule: rule))
        }
        for (key, record) in days {
            guard let list = record.blocks, let other = Day(key: key), other >= min(day, today),
                  !list.contains(where: { $0.id == block.id }) else { continue }
            let applies = rule?.isDaily == true ? other >= day : extras.last!.matches(other)
            if applies { days[key]?.blocks = Self.lay(block, length: length, over: list) }
        }
        prune()
    }

    public func rule(for id: String, on day: Day) -> Repeat? {
        if let extra = extras.first(where: { $0.id == id }) { return extra.rule }
        return routine.contains { $0.id == id } ? Repeat(.day, from: day) : nil
    }

    public mutating func setRule(_ rule: Repeat?, on day: Day, _ id: String, today: Day) {
        guard let slot = slot(on: day, id), routine.count > 1 || extras.contains(where: { $0.id == id }) else { return }
        remove(id, from: day, .future, today: today)
        addBlock(slot.block, length: slot.end - slot.start, on: day, rule: rule, today: today)
    }

    public mutating func delete(on day: Day, _ id: String, _ scope: Scope?, today: Day) {
        guard blocks(on: day).count > 1 else { return }
        guard let scope else {
            if days[day.key]?.blocks == nil, extras.contains(where: { $0.id == id }) {
                write(extras.filter { $0.matches(day) && $0.id != id }.reduce(routine) { Self.lay($1.block, length: $1.length, over: $0) }, on: day)
            } else {
                var list = blocks(on: day)
                Self.take(id, out: &list)
                write(list, on: day)
            }
            prune()
            return
        }
        remove(id, from: day, scope, today: today)
        prune()
    }

    private mutating func remove(_ id: String, from day: Day, _ scope: Scope, today: Day) {
        if scope == .future { freeze(before: day, today: today) }
        extras.removeAll { $0.id == id }
        if routine.count > 1 { Self.take(id, out: &routine) }
        for (key, record) in days where scope == .all || key >= day.key {
            guard var list = record.blocks, list.count > 1 else { continue }
            Self.take(id, out: &list)
            days[key]?.blocks = list
        }
    }

    public func isChanged(on day: Day, _ id: String) -> Bool {
        guard days[day.key]?.blocks != nil || days[day.adding(1).key]?.blocks != nil, let slot = slot(on: day, id) else { return false }
        let end = base(on: day.adding(1))[0].start + Self.dayLength
        return Self.slots(base(on: day), day, end: end).first { $0.block.id == id } != slot
    }

    public mutating func apply(from day: Day, _ id: String, _ scope: Scope, today: Day) {
        guard let slot = slot(on: day, id) else { return }
        let usual = Self.slots(base(on: day), day, end: base(on: day.adding(1))[0].start + Self.dayLength).first { $0.block.id == id }
        let startMoved = usual?.start != slot.start, endMoved = usual?.end != slot.end
        if scope == .future { freeze(before: day, today: today) }

        func change(_ list: inout [Block]) {
            var i: Int
            if let found = list.firstIndex(where: { $0.id == id }) {
                let start = list[found].start
                list[found] = slot.block
                list[found].start = start
                i = found
            } else {
                guard usual == nil else { return }
                i = max(1, list.firstIndex { $0.start > slot.start } ?? list.count)
                list.insert(slot.block, at: i)
            }
            if startMoved { Self.shift(&list, i, to: slot.start, end: list[0].start + Self.dayLength) }
            guard endMoved else { return }
            if i + 1 < list.count {
                Self.shift(&list, i + 1, to: slot.end, end: list[0].start + Self.dayLength)
            } else {
                i = 0
                Self.shift(&list, i, to: slot.end - Self.dayLength, end: slot.end)
            }
        }

        if let i = extras.firstIndex(where: { $0.id == id }) {
            extras[i].block = slot.block
            extras[i].length = slot.end - slot.start
        } else {
            change(&routine)
        }
        for (key, record) in days where scope == .all || key >= day.key {
            guard var list = record.blocks else { continue }
            if extras.contains(where: { $0.id == id }), !list.contains(where: { $0.id == id }) { continue }
            change(&list)
            days[key]?.blocks = list
        }
        prune()
    }

    public mutating func reset(_ day: Day) {
        days[day.key]?.blocks = nil
        prune()
    }

    public mutating func prune() {
        for (key, record) in days {
            if let blocks = record.blocks, let day = Day(key: key), blocks == base(on: day) { days[key]?.blocks = nil }
            if days[key] == DayRecord() { days[key] = nil }
        }
    }

    private mutating func freeze(before day: Day, today: Day) {
        var keys = Set(days.filter { $0.value.blocks == nil && !$0.value.logs.isEmpty }.keys)
        keys.formUnion(tasks.compactMap(\.day))
        var next = today
        while next < day, today.days(to: next) < 400 {
            keys.insert(next.key)
            next = next.adding(1)
        }
        for key in keys where key < day.key {
            guard let past = Day(key: key), days[key]?.blocks == nil else { continue }
            days[key, default: DayRecord()].blocks = base(on: past)
        }
    }

    private mutating func write(_ list: [Block], on day: Day) {
        days[day.key, default: DayRecord()].blocks = list
    }

    private func lowestStart(of day: Day) -> Int {
        blocks(on: day.adding(-1)).last!.start - Self.dayLength + Self.shortest
    }

    private func highestEnd(of day: Day) -> Int {
        slots(on: day.adding(1))[0].end + Self.dayLength - Self.shortest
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

    static func take(_ id: String, out list: inout [Block]) {
        for part in [id + "~2", id] {
            guard list.count > 1, let i = list.firstIndex(where: { $0.id == part }) else { continue }
            if i == 0 { list[1].start = list[0].start }
            list.remove(at: i)
        }
        for i in list.indices.dropLast().reversed() where list[i + 1].id == list[i].id + "~2" { list.remove(at: i + 1) }
    }

    static func lay(_ block: Block, length: Int, over list: [Block]) -> [Block] {
        let dayStart = list[0].start, dayEnd = dayStart + dayLength
        var start = max(dayStart, min(block.start, dayEnd - shortest))
        var end = min(dayEnd, start + length)
        let ends = list.indices.map { $0 + 1 < list.count ? list[$0 + 1].start : dayEnd }
        for i in list.indices {
            if list[i].start < start, start < ends[i], start - list[i].start < shortest { start = list[i].start }
            if list[i].start < end, end < ends[i], ends[i] - end < shortest { end = ends[i] }
        }
        var new = block
        new.start = start
        var result: [Block] = []
        var placed = false
        for i in list.indices {
            let old = list[i]
            if old.start < start { result.append(old) }
            if !placed, ends[i] > start {
                result.append(new)
                placed = true
            }
            if ends[i] > end {
                var rest = old
                if old.start < start { rest.id += "~2" }
                rest.start = max(old.start, end)
                result.append(rest)
            }
        }
        return result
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
