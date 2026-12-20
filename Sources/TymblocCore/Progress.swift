import Foundation

public enum Status: String, Codable, CaseIterable, Sendable {
    case done, partly, missed
}

public struct Check: Codable, Equatable, Sendable {
    public var status: Status
    public var kind: Kind
    public var minutes: Int
}

public struct DayStat: Equatable, Sendable {
    public var seconds = 0
    public var done = 0
    public var deep = 0
    public var shallow = 0
    public init() {}

    public func level(goal: Int) -> Int {
        guard deep > 0 else { return 0 }
        return min(4, 1 + deep * 3 / max(1, goal))
    }
}

extension Plan {
    public func seconds(in slot: Slot, _ list: [Session]? = nil) -> Int {
        let seconds = (list ?? sessions).reduce(0.0) { sum, session in
            let end = session.start.addingTimeInterval(Double(session.seconds))
            return sum + max(0, min(end, slot.endDate).timeIntervalSince(max(session.start, slot.startDate)))
        }
        return min((slot.end - slot.start) * 60, Int(seconds))
    }

    public func focused(in slot: Slot, _ list: [Session]? = nil) -> Int {
        Int((Double(seconds(in: slot, list)) / 60).rounded())
    }

    public func live(at now: Date) -> Plan {
        guard timer != nil else { return self }
        var copy = self
        copy.stopFocus(now: now)
        return copy
    }

    public func deepSessions(on day: Day) -> (done: Int, all: Int) {
        let all = isOff(day) ? [] : slots(on: day).filter { $0.block.kind == .deepWork }
        return (all.filter { status($0) == .done }.count, all.count)
    }

    public func status(_ slot: Slot) -> Status? {
        if let check = days[slot.day.key]?.checks[slot.block.id] { return check.status }
        let length = slot.end - slot.start, focus = focused(in: slot)
        let own = tasks(on: slot.day, block: slot.block.id).filter { $0.stage != .cancelled }
        if focus * 4 >= length * 3 || (!own.isEmpty && own.allSatisfy { $0.stage == .done }) { return .done }
        return focus > 0 ? .partly : nil
    }

    public func worked(_ slot: Slot, _ list: [Session]? = nil) -> Int {
        let focus = focused(in: slot, list)
        if let check = days[slot.day.key]?.checks[slot.block.id] { return max(focus, check.minutes) }
        let own = tasks(on: slot.day, block: slot.block.id).filter { $0.stage != .cancelled }
        return focus == 0 && !own.isEmpty && own.allSatisfy { $0.stage == .done } ? slot.end - slot.start : focus
    }

    public mutating func setStatus(_ status: Status?, _ slot: Slot) {
        let length = slot.end - slot.start
        let minutes = switch status {
        case .done: length
        case .partly: length / 2
        case .missed, nil: 0
        }
        days[slot.day.key, default: DayRecord()].checks[slot.block.id] = status.map { Check(status: $0, kind: slot.block.kind, minutes: minutes) }
    }

    public func unanswered(now: Date) -> [Slot] {
        guard timer == nil || timer?.isBreak == true else { return [] }
        let today = logicalDay(now)
        return [today.adding(-1), today].filter { !isOff($0) }.flatMap(slots)
            .filter { $0.block.kind.isWork && $0.endDate <= now && $0.endDate > now.addingTimeInterval(-43_200) && status($0) == nil }
    }

    public func stat(on day: Day) -> DayStat { stat(on: day, sessions.filter { logicalDay($0.start) == day }) }

    private func stat(on day: Day, _ own: [Session]) -> DayStat {
        var result = DayStat()
        result.seconds = own.reduce(0) { $0 + $1.seconds }
        let work = slots(on: day).filter { $0.block.kind.isWork }
        var inside = 0
        for slot in work {
            inside += focused(in: slot, own)
            if slot.block.kind == .deepWork { result.deep += worked(slot, own) } else { result.shallow += worked(slot, own) }
        }
        result.deep += max(0, result.seconds / 60 - inside)
        for (id, check) in days[day.key]?.checks ?? [:] where !work.contains(where: { $0.block.id == id }) {
            if check.kind == .deepWork { result.deep += check.minutes } else if check.kind == .shallowWork { result.shallow += check.minutes }
        }
        return result
    }

    public func stats() -> [Day: DayStat] {
        let own = Dictionary(grouping: sessions) { logicalDay($0.start) }
        var finished: [Day: Int] = [:]
        for task in tasks where task.stage == .done { if let date = task.doneAt { finished[logicalDay(date), default: 0] += 1 } }
        var active = Set(own.keys).union(finished.keys)
        active.formUnion(days.filter { !$0.value.checks.isEmpty }.keys.compactMap(Day.init(key:)))
        active.formUnion(tasks.filter { $0.stage == .done }.compactMap { $0.day.flatMap(Day.init(key:)) })
        return Dictionary(uniqueKeysWithValues: active.map { day in
            var result = stat(on: day, own[day] ?? [])
            result.done = finished[day] ?? 0
            return (day, result)
        })
    }

    public func streak(today: Day) -> (current: Int, best: Int) {
        let reached = Set(stats().filter { $0.value.deep >= preferences.deepGoal }.keys)
        guard var day = reached.min() else { return (0, 0) }
        var run = 0, best = 0
        while day <= today {
            if reached.contains(day) {
                run += 1
            } else if day != today, !isOff(day) {
                run = 0
            }
            best = max(best, run)
            day = day.adding(1)
        }
        return (run, best)
    }
}
