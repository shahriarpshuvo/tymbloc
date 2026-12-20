import Foundation

extension Plan {
    private enum Keys: String, CodingKey {
        case routine, extras, days, preferences, projects, tags, tasks, series, sessions, timer, stamps, savedAt
    }

    private struct OldBlock: Decodable {
        let id: String
        let tasks: [String]?
    }

    private struct OldDay: Decodable {
        let blocks: [OldBlock]?
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        routine = try box.decode([Block].self, forKey: .routine)
        guard !routine.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .routine, in: box, debugDescription: "The routine is empty.")
        }
        extras = try box.decodeIfPresent([Extra].self, forKey: .extras) ?? []
        days = try box.decodeIfPresent([String: DayRecord].self, forKey: .days) ?? [:]
        preferences = try box.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
        projects = try box.decodeIfPresent([Project].self, forKey: .projects) ?? []
        tags = try box.decodeIfPresent([Tag].self, forKey: .tags) ?? []
        tasks = try box.decodeIfPresent([Todo].self, forKey: .tasks) ?? []
        series = try box.decodeIfPresent([Series].self, forKey: .series) ?? []
        sessions = try box.decodeIfPresent([Session].self, forKey: .sessions) ?? []
        timer = try box.decodeIfPresent(FocusTimer.self, forKey: .timer)
        stamps = try box.decodeIfPresent([String: Date].self, forKey: .stamps) ?? [:]

        let old = try box.decode([OldBlock].self, forKey: .routine)
        for (i, block) in old.enumerated() {
            guard let names = block.tasks else { continue }
            if names.count == 1 {
                routine[i].project = projectID(named: names[0])
            } else if routine[i].detail.isEmpty {
                routine[i].detail = names.joined(separator: ", ")
            }
        }
        for (key, record) in try box.decodeIfPresent([String: OldDay].self, forKey: .days) ?? [:] {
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
        if !box.contains(.stamps) {
            stamps = parts().mapValues { _ in (try? box.decodeIfPresent(Date.self, forKey: .savedAt)) ?? Date() }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Keys.self)
        try box.encode(routine, forKey: .routine)
        try box.encode(extras, forKey: .extras)
        try box.encode(days, forKey: .days)
        try box.encode(preferences, forKey: .preferences)
        try box.encode(projects, forKey: .projects)
        try box.encode(tags, forKey: .tags)
        try box.encode(tasks, forKey: .tasks)
        try box.encode(series, forKey: .series)
        try box.encode(sessions, forKey: .sessions)
        try box.encodeIfPresent(timer, forKey: .timer)
        try box.encode(stamps, forKey: .stamps)
    }
}
