import Foundation

public enum Wording {
    public static func clock(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        let hour = m / 60 % 12
        return String(format: "%d:%02d %@", hour == 0 ? 12 : hour, m % 60, m < 720 ? "AM" : "PM")
    }

    public static func range(_ slot: Slot) -> String {
        "\(clock(slot.start)) to \(clock(slot.end))"
    }

    public static func length(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    public static func words(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        let hours = h == 0 ? nil : h == 1 ? "1 hour" : "\(h) hours"
        let rest = m == 0 ? nil : m == 1 ? "1 minute" : "\(m) minutes"
        return [hours, rest].compactMap { $0 }.joined(separator: " ")
    }

    public static func minutes(from: Date, to: Date) -> Int {
        max(0, Int((to.timeIntervalSince(from) / 60).rounded(.up)))
    }

    public static func lead(_ minutes: Int) -> String {
        minutes == 0 ? "When it starts" : "\(words(minutes)) before"
    }

    public static func headline(_ alert: Alert) -> String {
        let title = name(alert.slot.block)
        return alert.minutes == 0 ? "\(title) starts now" : "\(title) in \(words(alert.minutes))"
    }

    public static func speech(_ block: Block, minutes: Int, extra: String? = nil) -> String {
        let opening = minutes == 0 ? "Starting now." : "In \(words(minutes)),"
        let text = "\(opening) \(message(block))."
        return extra.map { "\(text) \($0)." } ?? text
    }

    public static func timer(_ seconds: Int) -> String {
        let total = max(0, seconds), h = total / 3600, m = total / 60 % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    public static func spent(_ seconds: Int) -> String {
        length(Int((Double(seconds) / 60).rounded()))
    }

    public static func name(_ block: Block) -> String {
        let title = block.title.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "Untitled block" : title
    }

    public static func short(_ block: Block) -> String {
        let word = name(block).split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        return word.count > 12 ? word.prefix(11) + "…" : word
    }

    public static func message(_ block: Block) -> String {
        let text = block.message.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return text.isEmpty ? "It's time for \(name(block))" : text
    }

    public static func parse(_ text: String, near: Int) -> Int? {
        let clean = text.lowercased().replacingOccurrences(of: " ", with: "")
        guard let match = clean.wholeMatch(of: #/(\d{1,2})(?:[:.]?(\d{2}))?(am|pm|a|p)?/#),
              let hour = Int(match.1), hour < 24 else { return nil }
        let minute = match.2.flatMap { Int($0) } ?? 0
        guard minute < 60 else { return nil }
        var options: [Int]
        if let half = match.3 {
            guard (1...12).contains(hour) else { return nil }
            options = [hour % 12 * 60 + minute + (half.hasPrefix("p") ? 720 : 0)]
        } else if (1...12).contains(hour) {
            options = [hour % 12 * 60 + minute, hour % 12 * 60 + minute + 720]
        } else {
            options = [hour * 60 + minute]
        }
        options = options.flatMap { [$0 - 1440, $0, $0 + 1440] }
        return options.min { abs($0 - near) < abs($1 - near) }
    }
}
