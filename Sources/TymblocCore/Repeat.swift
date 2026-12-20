import Foundation

public struct Repeat: Codable, Equatable, Sendable {
    public enum Unit: String, Codable, CaseIterable, Sendable { case day, week, month }

    public var unit: Unit
    public var interval: Int
    public var weekdays: [Int]
    public var from: String

    public init(_ unit: Unit, interval: Int = 1, weekdays: [Int] = [], from day: Day) {
        self.unit = unit
        self.interval = interval
        self.weekdays = unit == .week ? (weekdays.isEmpty ? [day.weekday] : Array(Set(weekdays)).sorted()) : []
        from = day.key
    }

    public var isDaily: Bool { unit == .day && interval == 1 }

    public func matches(_ day: Day) -> Bool {
        guard let start = Day(key: from), day >= start else { return false }
        switch unit {
        case .day:
            return start.days(to: day) % max(1, interval) == 0
        case .week:
            guard weekdays.contains(day.weekday) else { return false }
            return start.week[0].days(to: day.week[0]) / 7 % max(1, interval) == 0
        case .month:
            return day.day == min(start.day, day.lengthOfMonth)
        }
    }

    public var summary: String {
        let names = Day.weekdayNames
        switch unit {
        case .day: return interval == 1 ? "Every day" : "Every \(interval) days"
        case .month: return Day(key: from).map { "Monthly on day \($0.day)" } ?? "Monthly"
        case .week:
            let list = weekdays.map { names[$0 - 1] }.joined(separator: ", ")
            return interval == 1 ? "Every \(list)" : "Every \(interval) weeks on \(list)"
        }
    }
}

extension Day {
    public var weekday: Int { Self.calendar.component(.weekday, from: date(minute: 720)) }
    public static var weekdayNames: [String] { calendar.shortWeekdaySymbols }
    public static var weekdayOrder: [Int] { (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 } }
    public var lengthOfMonth: Int { Self.calendar.range(of: .day, in: .month, for: date(minute: 720))!.count }

    public func days(to other: Day) -> Int {
        Int((other.date(minute: 720).timeIntervalSince(date(minute: 720)) / 86_400).rounded())
    }
}
