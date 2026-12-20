import Foundation

public struct Change: Identifiable, Equatable, Sendable {
    public enum Kind: Sendable { case added, changed, removed }

    public let id: String
    public let kind: Kind
    public var keys: Set<String>
}

extension Plan {
    public func changes(to draft: Plan) -> [Change] {
        let before = parts(), after = draft.parts()
        let changed = Set(before.keys).union(after.keys).filter { before[$0] != after[$0] && $0 != "timer" && $0 != "preferences" }
        var groups: [String: Set<String>] = [:]
        for key in changed {
            var home = key
            switch after[key] ?? before[key] {
            case .entry(let entry, let owner):
                if owner.hasPrefix("task:") { home = owner } else if let link = entry.link, changed.contains("task:" + link) { home = "task:" + link }
            case .series(let item):
                if let task = (draft.tasks + tasks).first(where: { $0.series == item.id }), changed.contains("task:" + task.id) { home = "task:" + task.id }
            default: break
            }
            groups[home, default: []].insert(key)
        }
        let order = ["task", "entry", "series", "extra", "day", "routine", "check", "project", "tag", "session"]
        func rank(_ key: String) -> Int { order.firstIndex(of: String(key.prefix { $0 != ":" })) ?? order.count }
        func place(_ key: String) -> Double {
            let id = String(key.drop { $0 != ":" }.dropFirst())
            return draft.task(id)?.order ?? draft.entry(id)?.entry.at.timeIntervalSinceReferenceDate ?? 0
        }
        return groups.map { home, keys in
            Change(id: home, kind: before[home] == nil ? .added : after[home] == nil ? .removed : .changed, keys: keys)
        }
        .sorted { (rank($0.id), place($0.id), $0.id) < (rank($1.id), place($1.id), $1.id) }
    }

    public func taking(_ keys: Set<String>, from other: Plan) -> Plan {
        var chosen = parts()
        let theirs = other.parts()
        for key in keys { chosen[key] = theirs[key] }
        return rebuilt(from: chosen, stamps)
    }

    public func entry(_ id: String) -> (entry: Entry, day: Day)? {
        for (key, record) in days {
            for log in record.logs.values {
                if let entry = log.first(where: { $0.id == id }), let day = Day(key: key) { return (entry, day) }
            }
        }
        return nil
    }
}
