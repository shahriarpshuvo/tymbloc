import AppKit
import Observation
import TymblocCore

@MainActor @Observable
final class Store {
    struct Selection: Equatable {
        var day: Day
        var id: String
    }

    private struct Schedule {
        var routine: [Block]
        var days: [String: [Block]]
    }

    private(set) var plan: Plan
    private(set) var saveError: String?
    var now: Date
    var selection: Selection?
    var focus: Day
    var notificationsBlocked = false
    var openTask: String?
    var usesCloud = UserDefaults.standard.bool(forKey: "usesCloud")
    private(set) var cloudError: String?
    var asksWhichPlan = false
    let isFirstLaunch: Bool

    @ObservationIgnored let undo = UndoManager()
    @ObservationIgnored let folder: URL
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var dragBase: Plan?

    init() {
        folder = ProcessInfo.processInfo.environment["TYMBLOC_DATA"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Tymbloc")
        file = folder.appending(path: "tymbloc.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try? Data(contentsOf: file)
        isFirstLaunch = data == nil
        var loaded = Plan()
        if let data {
            if let saved = try? JSONDecoder().decode(Plan.self, from: data) {
                loaded = saved
            } else {
                let name = "tymbloc-unreadable-\(Int(Date().timeIntervalSince1970)).json"
                try? FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            }
        }
        plan = loaded
        now = Date()
        focus = loaded.slot(at: Date())?.day ?? Day(Date())
        if isFirstLaunch { saveNow() }
    }

    var today: Day { plan.slot(at: now)?.day ?? Day(now) }

    var current: Slot? {
        guard let slot = plan.slot(at: now), !plan.isOff(slot.day) else { return nil }
        return slot
    }

    var next: Slot? { plan.upcoming(after: now) }

    var selectedSlot: Slot? {
        selection.flatMap { plan.slot(on: $0.day, $0.id) }
    }

    func select(_ slot: Slot) {
        openTask = nil
        selection = Selection(day: slot.day, id: slot.block.id)
    }

    func change(_ body: (inout Plan) -> Void) {
        var next = plan
        body(&next)
        plan = next
        save()
    }

    func edit(_ name: String, _ body: (inout Plan) -> Void) {
        let before = plan.tasks
        change(body)
        registerTaskUndo(name, before, plan.tasks)
    }

    func quickAdd(_ text: String, to slot: Slot? = nil, column: Column = .brainDump) {
        edit("Add Task") {
            guard let task = $0.quickAdd(text, day: slot?.day, block: slot?.block.id) else { return }
            if slot == nil, column != .brainDump { $0.move(task.id, to: column, today: today, now: Date()) }
        }
    }

    func toggleDone(_ task: Todo) {
        edit(task.stage == .done ? "Reopen Task" : "Complete Task") {
            $0.setStage(task.stage == .done ? .todo : .done, task.id, now: Date())
        }
    }

    func updateTask(_ id: String, _ body: (inout Todo) -> Void) {
        change {
            guard let i = $0.tasks.firstIndex(where: { $0.id == id }) else { return }
            body(&$0.tasks[i])
        }
    }

    func deleteTask(_ id: String) {
        if openTask == id { openTask = nil }
        edit("Delete Task") { $0.tasks.removeAll { $0.id == id } }
    }

    func startFocus(_ task: String? = nil) {
        now = Date()
        edit("Start Focus") { $0.startFocus(task: task, now: now) }
    }

    func controlFocus(_ body: (inout Plan, Date) -> Void) {
        now = Date()
        change { body(&$0, now) }
    }

    private func registerTaskUndo(_ name: String, _ before: [Todo], _ after: [Todo]) {
        let old = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        let new = Dictionary(uniqueKeysWithValues: after.map { ($0.id, $0) })
        let changed = Set(old.keys).union(new.keys).filter { old[$0] != new[$0] }
        guard !changed.isEmpty else { return }
        undo.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                store.edit(name) { plan in
                    for id in changed {
                        let i = plan.tasks.firstIndex { $0.id == id }
                        switch (old[id], i) {
                        case (let task?, let i?): plan.tasks[i] = task
                        case (let task?, nil): plan.tasks.append(task)
                        case (nil, let i?): plan.tasks.remove(at: i)
                        case (nil, nil): break
                        }
                    }
                }
            }
        }
        undo.setActionName(name)
    }

    func schedule(_ name: String, replacingContent: Bool = false, _ body: (inout Plan) -> Void) {
        let before = snapshot(plan)
        var next = plan
        body(&next)
        next.prune()
        plan = next
        registerUndo(name, before, replacingContent)
        save()
    }

    func drag(_ body: (inout Plan) -> Void) {
        if dragBase == nil { dragBase = plan }
        guard var trial = dragBase else { return }
        body(&trial)
        if trial != plan { plan = trial }
    }

    func beginDrag() { dragBase = plan }

    func endDrag(_ name: String) {
        guard let base = dragBase else { return }
        dragBase = nil
        guard base != plan else { return }
        registerUndo(name, snapshot(base), false)
        save()
    }

    func add(after slot: Slot) {
        var id: String?
        schedule("Split Block") { id = $0.split(on: slot.day, slot.block.id) }
        if let id { selection = Selection(day: slot.day, id: id) }
    }

    func delete(_ slot: Slot, everyDay: Bool) {
        selection = nil
        schedule("Delete Block") {
            $0.delete(on: slot.day, slot.block.id, everyDay: everyDay, today: today)
        }
    }

    private func snapshot(_ plan: Plan) -> Schedule {
        Schedule(routine: plan.routine, days: plan.days.compactMapValues(\.blocks))
    }

    private func registerUndo(_ name: String, _ before: Schedule, _ replacingContent: Bool) {
        undo.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated { store.restore(before, name, replacingContent) }
        }
        undo.setActionName(name)
    }

    private func restore(_ old: Schedule, _ name: String, _ replacingContent: Bool) {
        registerUndo(name, snapshot(plan), replacingContent)
        func merge(_ saved: [Block], _ live: [Block]) -> [Block] {
            if replacingContent { return saved }
            return saved.map { block in
                guard var kept = live.first(where: { $0.id == block.id }) else { return block }
                kept.start = block.start
                return kept
            }
        }
        var restored = plan
        for key in Set(old.days.keys).union(plan.days.keys) {
            let live = plan.days[key]?.blocks
            guard old.days[key] != nil || live != nil else { continue }
            restored.days[key, default: DayRecord()].blocks = merge(old.days[key] ?? old.routine, live ?? plan.routine)
        }
        restored.routine = merge(old.routine, plan.routine)
        restored.prune()
        plan = restored
        save()
    }

    private func save() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        plan.savedAt = Date()
        do {
            let data = try Self.encoder.encode(plan)
            try data.write(to: file, options: .atomic)
            saveError = nil
            if usesCloud { writeCloud(data) }
        } catch {
            saveError = error.localizedDescription
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let cloudDrive = URL.homeDirectory.appending(path: "Library/Mobile Documents/com~apple~CloudDocs")
    private var cloudFile: URL { Self.cloudDrive.appending(path: "Tymbloc/tymbloc.json") }

    func setCloud(_ on: Bool) {
        cloudError = nil
        if on, FileManager.default.fileExists(atPath: cloudFile.path) {
            asksWhichPlan = true
        } else {
            turnCloud(on)
        }
    }

    func useCloud(keepingThisMac: Bool) {
        if !keepingThisMac {
            saveNow()
            plan.savedAt = .distantPast
            usesCloud = true
            syncFromCloud()
            guard cloudError == nil else {
                usesCloud = false
                return
            }
        }
        turnCloud(true)
    }

    private func turnCloud(_ on: Bool) {
        usesCloud = on
        UserDefaults.standard.set(on, forKey: "usesCloud")
        if on { saveNow() }
    }

    func syncFromCloud() {
        guard usesCloud, pendingSave == nil, dragBase == nil else { return }
        guard FileManager.default.fileExists(atPath: cloudFile.path) else {
            try? FileManager.default.startDownloadingUbiquitousItem(at: cloudFile)
            return
        }
        do {
            let remote = try JSONDecoder().decode(Plan.self, from: Data(contentsOf: cloudFile))
            cloudError = nil
            if (remote.savedAt ?? .distantPast) > (plan.savedAt ?? .distantPast) {
                plan = remote
                undo.removeAllActions()
                try Self.encoder.encode(plan).write(to: file, options: .atomic)
            }
        } catch {
            cloudError = error.localizedDescription
        }
    }

    private func writeCloud(_ data: Data) {
        guard cloudError == nil else { return }
        do {
            try FileManager.default.createDirectory(at: cloudFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: cloudFile, options: .atomic)
        } catch {
            cloudError = error.localizedDescription
        }
    }
}
