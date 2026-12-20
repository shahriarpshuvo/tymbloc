import Foundation

public struct Day: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    public init(_ date: Date) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    public init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let date = DateComponents(calendar: Self.calendar, year: parts[0], month: parts[1], day: parts[2], hour: 12)
        guard date.isValidDate, let date = date.date else { return nil }
        self.init(date)
    }

    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public func adding(_ count: Int) -> Day {
        Day(Self.calendar.date(byAdding: .day, value: count, to: date(minute: 720))!)
    }

    public func date(minute: Int) -> Date {
        let extra = Int((Double(minute) / 1440).rounded(.down))
        let rest = minute - extra * 1440
        let parts = DateComponents(year: year, month: month, day: day + extra, hour: rest / 60, minute: rest % 60)
        return Self.calendar.date(from: parts)!
    }

    public var week: [Day] {
        let weekday = Self.calendar.component(.weekday, from: date(minute: 720))
        let back = (weekday - Self.calendar.firstWeekday + 7) % 7
        return (0..<7).map { adding($0 - back) }
    }

    public var monthGrid: [Day] {
        let first = Day(key: String(format: "%04d-%02d-01", year, month))!
        let start = first.week[0]
        let count = first.adding(first.lengthOfMonth - 1) > start.adding(34) ? 42 : 35
        return (0..<count).map(start.adding)
    }

    public func addingMonths(_ count: Int) -> Day {
        Day(Self.calendar.date(byAdding: .month, value: count, to: date(minute: 720))!)
    }

    public static func < (a: Day, b: Day) -> Bool { a.key < b.key }
}
