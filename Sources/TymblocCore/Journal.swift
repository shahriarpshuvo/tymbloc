import Foundation

public struct Mark: Equatable, Sendable {
    public var kind: Entry.Kind?
    public var important = false

    private static let table: [(Entry.Kind?, [String])] = [
        (.task, [".", "[]", "[ ]", "[t]", "/t", "/task", "/todo"]),
        (.reminder, ["[r]", "/r", "/reminder", "/remind"]),
        (.event, ["o", "[e]", "/e", "/event"]),
        (.note, ["-", "[n]", "/n", "/note"]),
        (nil, ["*", "[*]", "/i", "/important"]),
    ]

    public static func read(_ text: String) -> (mark: Mark, rest: String)? {
        let lower = text.lowercased()
        for (kind, marks) in table {
            guard let mark = marks.filter({ lower.hasPrefix($0 + " ") }).max(by: { $0.count < $1.count }) else { continue }
            return (Mark(kind: kind, important: kind == nil), text.dropFirst(mark.count + 1).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}

extension Wording {
    public static func takeTime(_ text: String, now: Int) -> (minute: Int, rest: String)? {
        func cut(_ range: Range<String.Index>) -> String {
            (text[..<range.lowerBound] + " " + text[range.upperBound...]).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        func next(_ options: [Int]) -> Int { options.first { $0 > now } ?? options.last! }
        if let match = text.firstMatch(of: #/(?i)\bin (\d{1,3}) ?(minutes|minute|mins|min|m|hours|hour|hrs|hr|h)\b/#), let count = Int(match.1) {
            return (now + (match.2.lowercased().hasPrefix("h") ? count * 60 : count), cut(match.range))
        }
        if let match = text.firstMatch(of: #/(?i)(?:\bat )?\b(\d{1,2})(?:[:.](\d{2}))? ?(am|pm)\b/#), let hour = Int(match.1), (1...12).contains(hour) {
            let rest = match.2.flatMap { Int($0) } ?? 0
            guard rest < 60 else { return nil }
            return (hour % 12 * 60 + rest + (match.3.lowercased() == "pm" ? 720 : 0), cut(match.range))
        }
        if let match = text.firstMatch(of: #/(?i)(?:\bat )?\b(\d{1,2}):(\d{2})\b/#), let hour = Int(match.1), let rest = Int(match.2), hour < 24, rest < 60 {
            let minute = hour * 60 + rest
            return ((1...11).contains(hour) ? next([minute, minute + 720]) : minute, cut(match.range))
        }
        if let match = text.firstMatch(of: #/(?i)\bat (\d{1,2})\b/#), let hour = Int(match.1), (1...12).contains(hour) {
            return (next([hour % 12 * 60, hour % 12 * 60 + 720]), cut(match.range))
        }
        return nil
    }
}

public struct Nudge: Equatable, Sendable {
    public let entry: Entry
    public let day: Day
    public let minutes: Int
    public let date: Date

    public var speech: String {
        if entry.kind == .reminder { return "Reminder. \(entry.text)." }
        return minutes == 0 ? "Starting now. \(entry.text)." : "In \(Wording.words(minutes)), \(entry.text)."
    }
}

extension Plan {
    private func fit(_ minute: Int) -> Int {
        let first = routine[0].start
        var value = minute
        while value < first { value += 1440 }
        while value >= first + 1440 { value -= 1440 }
        return value
    }

    @discardableResult
    public mutating func writeJournal(_ line: String, as usual: Entry.Kind, important: Bool = false, on day: Day, now: Date) -> Entry? {
        guard var entry = Entry.parse(line, usual: usual, at: now) else { return nil }
        entry.important = entry.important || important
        settle(&entry, on: day, now: now)
        setLog(journal(on: day) + [entry], on: day, Self.journal)
        return entry
    }

    public mutating func changeJournal(_ id: String, on day: Day, now: Date, _ body: (inout Entry) -> Void) {
        var lines = journal(on: day)
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        let old = lines[i]
        body(&lines[i])
        if old.kind != lines[i].kind || old.text != lines[i].text { settle(&lines[i], on: day, now: now) }
        setLog(lines, on: day, Self.journal)
    }

    public mutating func deleteJournal(_ id: String, on day: Day) {
        var lines = journal(on: day)
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        if let link = lines[i].link { tasks.removeAll { $0.id == link } }
        lines.remove(at: i)
        setLog(lines, on: day, Self.journal)
    }

    private mutating func settle(_ entry: inout Entry, on day: Day, now: Date) {
        if entry.kind == .task {
            entry.time = nil
            if let i = tasks.firstIndex(where: { $0.id == entry.link }) {
                tasks[i].title = entry.text
                return
            }
            guard let task = quickAdd(entry.text, now: now) else { return }
            place(task.id, on: max(day, logicalDay(now)), now: now)
            if entry.done { setStage(.done, task.id, now: now) }
            entry.link = task.id
            entry.text = task.title
            return
        }
        if let link = entry.link { tasks.removeAll { $0.id == link } }
        entry.link = nil
        guard entry.kind == .reminder || entry.kind == .event else {
            entry.time = nil
            return
        }
        let today = logicalDay(now), start = routine[0].start
        let minute = today == day ? Int(now.timeIntervalSince(day.date(minute: 0)) / 60) : start
        if let found = Wording.takeTime(entry.text, now: minute) {
            entry.time = fit(found.minute)
            if !found.rest.isEmpty { entry.text = found.rest }
        }
    }

    public mutating func toggleJournal(_ id: String, on day: Day, now: Date) {
        guard let entry = journal(on: day).first(where: { $0.id == id }) else { return }
        if let task = task(entry.link) {
            setStage(task.stage.isOpen ? .done : .todo, task.id, now: now)
        } else {
            changeJournal(id, on: day, now: now) { $0.done.toggle() }
        }
    }

    public func journalLine(_ entry: Entry, on day: Day) -> (text: String, done: Bool, moved: Bool) {
        guard let task = task(entry.link) else { return (entry.text, entry.done, false) }
        return (task.title, !task.stage.isOpen, task.stage.isOpen && task.day != day.key)
    }

    public func timed(on day: Day) -> [Entry] {
        journal(on: day).filter { $0.time != nil }.sorted { $0.time! < $1.time! }
    }

    public func nudges(after from: Date, through to: Date) -> [Nudge] {
        let today = logicalDay(to), alerts = Array(Set(preferences.alerts))
        var found: [Nudge] = []
        for day in [today.adding(-1), today, today.adding(1)] {
            for entry in timed(on: day) where !entry.done {
                for lead in entry.kind == .reminder ? [0] : alerts {
                    let date = day.date(minute: (entry.time ?? 0) - lead)
                    if date > from, date <= to { found.append(Nudge(entry: entry, day: day, minutes: lead, date: date)) }
                }
            }
        }
        return found.sorted { $0.date < $1.date }
    }
}
