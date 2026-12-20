import Foundation

enum Part: Equatable {
    case routine([Block]), extra(Extra), day(DayRecord), preferences(Preferences), project(Project), tag(Tag)
    case task(Todo), series(Series), session(Session), timer(FocusTimer), entry(Entry, owner: String), check(Check)
}

extension Plan {
    func parts() -> [String: Part] {
        var result: [String: Part] = ["routine": .routine(routine), "preferences": .preferences(preferences)]
        if let timer { result["timer"] = .timer(timer) }
        for extra in extras { result["extra:" + extra.id] = .extra(extra) }
        for project in projects { result["project:" + project.id] = .project(project) }
        for tag in tags { result["tag:" + tag.id] = .tag(tag) }
        for item in series { result["series:" + item.id] = .series(item) }
        for session in sessions { result["session:" + session.id] = .session(session) }
        for (key, record) in days {
            for (block, log) in record.logs {
                for entry in log { result["entry:" + entry.id] = .entry(entry, owner: "day:\(key):\(block)") }
            }
            var bare = record
            for (block, check) in record.checks { result["check:\(key):\(block)"] = .check(check) }
            bare.logs = [:]
            bare.checks = [:]
            if bare != DayRecord() { result["day:" + key] = .day(bare) }
        }
        for task in tasks {
            for entry in task.log { result["entry:" + entry.id] = .entry(entry, owner: "task:" + task.id) }
            var bare = task
            bare.log = []
            result["task:" + task.id] = .task(bare)
        }
        return result
    }

    public mutating func stampChanges(since old: Plan, at now: Date) {
        let before = old.parts(), after = parts()
        for key in Set(before.keys).union(after.keys) where before[key] != after[key] { stamps[key] = now }
        let oldest = now.addingTimeInterval(-180 * 86_400)
        stamps = stamps.filter { after[$0.key] != nil || $0.value > oldest }
    }

    public mutating func stampQuietly(since old: Plan, fallback: Date) {
        let before = old.parts(), after = parts()
        for key in Set(before.keys).union(after.keys) where before[key] != after[key] {
            stamps[key] = stamps[key]?.addingTimeInterval(0.001) ?? fallback
        }
    }

    public func merged(with other: Plan) -> Plan {
        let mine = parts(), theirs = other.parts()
        var chosen: [String: Part] = [:], times: [String: Date] = [:]
        for key in Set(mine.keys).union(theirs.keys).union(stamps.keys).union(other.stamps.keys) {
            let a = stamps[key], b = other.stamps[key]
            switch (a, b) {
            case let (a?, b?):
                chosen[key] = a == b ? (mine[key] ?? theirs[key]) : a > b ? mine[key] : theirs[key]
                times[key] = max(a, b)
            case let (a?, nil):
                chosen[key] = mine[key]
                times[key] = a
            case let (nil, b?):
                chosen[key] = theirs[key]
                times[key] = b
            case (nil, nil):
                if mine[key] != nil, theirs[key] != nil || other.stamps["routine"] == nil { chosen[key] = mine[key] }
                if mine[key] == nil, stamps["routine"] == nil { chosen[key] = theirs[key] }
            }
        }
        return rebuilt(from: chosen, times)
    }

    private func rebuilt(from parts: [String: Part], _ times: [String: Date]) -> Plan {
        var plan = self
        plan.stamps = times
        plan.extras = []
        plan.days = [:]
        plan.projects = []
        plan.tags = []
        plan.tasks = []
        plan.series = []
        plan.sessions = []
        plan.timer = nil
        var logs: [String: [Entry]] = [:], checks: [String: Check] = [:]
        for (key, part) in parts {
            switch part {
            case .routine(let value): plan.routine = value
            case .preferences(let value): plan.preferences = value
            case .extra(let value): plan.extras.append(value)
            case .project(let value): plan.projects.append(value)
            case .tag(let value): plan.tags.append(value)
            case .task(let value): plan.tasks.append(value)
            case .series(let value): plan.series.append(value)
            case .session(let value): plan.sessions.append(value)
            case .timer(let value): plan.timer = value
            case .day(let value): plan.days[String(key.dropFirst(4))] = value
            case .check(let value): checks[key] = value
            case .entry(let value, let owner): logs[owner, default: []].append(value)
            }
        }
        for (key, check) in checks {
            let names = key.split(separator: ":", maxSplits: 2).map(String.init)
            if names.count == 3 { plan.days[names[1], default: DayRecord()].checks[names[2]] = check }
        }
        for (owner, entries) in logs {
            let sorted = entries.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
            let names = owner.split(separator: ":", maxSplits: 2).map(String.init)
            if names[0] == "task" {
                if let i = plan.tasks.firstIndex(where: { $0.id == names[1] }) { plan.tasks[i].log = sorted }
            } else if names.count == 3 {
                plan.days[names[1], default: DayRecord()].logs[names[2]] = sorted
            }
        }
        plan.extras.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        plan.projects.sort { ($0.order, $0.name, $0.id) < ($1.order, $1.name, $1.id) }
        plan.tags.sort { ($0.name, $0.id) < ($1.name, $1.id) }
        plan.tasks.sort { ($0.order, $0.id) < ($1.order, $1.id) }
        plan.series.sort { $0.id < $1.id }
        plan.sessions.sort { ($0.start, $0.id) < ($1.start, $1.id) }
        return plan
    }
}
