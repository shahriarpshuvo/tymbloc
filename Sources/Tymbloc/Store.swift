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
        var extras: [Extra]
        var days: [String: [Block]]
    }

    private(set) var plan: Plan
    private(set) var saveError: String?
    var now: Date
    var selection: Selection?
    var focus: Day
    var notificationsBlocked = false
    var openTask: String?
    var adding: AddKind?
    var usesCloud = UserDefaults.standard.object(forKey: "usesCloud") as? Bool ?? (ProcessInfo.processInfo.environment["TYMBLOC_DATA"] == nil)
    private(set) var cloudError: String?
    private(set) var lastSync: Date?
    let isFirstLaunch: Bool

    @ObservationIgnored let undo = UndoManager()
    @ObservationIgnored let folder: URL
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var dragBase: Plan?
    @ObservationIgnored private var saved: Plan
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private(set) var syncedTimer: FocusTimer?

    init() {
        folder = ProcessInfo.processInfo.environment["TYMBLOC_DATA"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Tymbloc")
        let file = folder.appending(path: "tymbloc.json")
        self.file = file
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
        saved = loaded
        now = Date()
        focus = loaded.slot(at: Date())?.day ?? Day(Date())
        if isFirstLaunch { saveNow() }
    }

    init(draftOf plan: Plan) {
        folder = FileManager.default.temporaryDirectory
        file = nil
        isFirstLaunch = false
        self.plan = plan
        saved = plan
        now = Date()
        focus = plan.slot(at: Date())?.day ?? Day(Date())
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

    func editJournal(_ name: String, _ day: Day, _ body: (inout Plan) -> Void) {
        let lines = plan.journal(on: day), tasks = plan.tasks
        change(body)
        guard plan.journal(on: day) != lines || plan.tasks != tasks else { return }
        undo.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                store.editJournal(name, day) { plan in
                    plan.setLog(lines, on: day, Plan.journal)
                    plan.tasks = tasks
                }
            }
        }
        undo.setActionName(name)
    }

    func replace(_ name: String, with new: Plan) {
        edit(name) { $0 = new }
    }

    func quickAdd(_ text: String, to slot: Slot? = nil, column: Column = .brainDump) {
        edit("Add Task") {
            guard let task = $0.quickAdd(text, day: slot?.day, block: slot?.block.id) else { return }
            if slot == nil, column != .brainDump { $0.move(task.id, to: column, today: today, now: Date()) }
        }
    }

    func setStatus(_ status: Status?, _ slot: Slot) {
        edit("Check Block") { $0.setStatus(status, slot) }
    }

    func toggleDone(_ task: Todo) {
        edit(task.stage.isOpen ? "Complete Task" : "Reopen Task") {
            $0.setStage(task.stage.isOpen ? .done : .todo, task.id, now: Date())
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

    func take(_ keys: Set<String>, from other: Plan) {
        openTask = nil
        selection = nil
        undo.removeAllActions()
        change { $0 = $0.taking(keys, from: other) }
    }

    var live: Plan { plan.live(at: now) }
    var trackable: Slot? { plan.trackable(at: now) }

    var clock: (seconds: Int, share: Double)? {
        guard let timer = plan.timer else { return nil }
        guard timer.countsUp, let slot = plan.timerSlot else { return (timer.remaining(at: now), timer.progress(now)) }
        let worked = live.seconds(in: slot)
        return (worked, Double(worked) / Double(max(1, (slot.end - slot.start) * 60)))
    }

    func startFocus(minutes: Int? = nil) {
        controlFocus { $0.startFocus(minutes: minutes, now: $1) }
    }

    func extendBlock(by minutes: Int) {
        guard let slot = current else { return }
        schedule("Extend Block") { $0.setEnd(on: slot.day, slot.block.id, to: slot.end + minutes) }
    }

    func startNextBlock() {
        guard let slot = current else { return }
        let minute = Int(now.timeIntervalSince(slot.day.date(minute: 0)) / 60) / 5 * 5
        schedule("Start Next Block") { $0.setEnd(on: slot.day, slot.block.id, to: max(slot.start + Plan.shortest, minute)) }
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
        next.rehomeTasks(today: today, now: Date())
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

    func delete(_ slot: Slot, _ scope: Scope?) {
        selection = nil
        let today = today
        schedule("Delete Block", replacingContent: scope != nil) { $0.delete(on: slot.day, slot.block.id, scope, today: today) }
    }

    func addBlock(_ block: Block, length: Int, on day: Day, rule: Repeat?) {
        let today = today
        schedule("Add Block", replacingContent: true) { $0.addBlock(block, length: length, on: day, rule: rule, today: today) }
        openTask = nil
        selection = Selection(day: day, id: block.id)
    }

    func startDay() {
        var next = plan
        next.startDay(today, now: now)
        guard next != plan else { return }
        saveNow()
        next.stamps = plan.stamps
        next.stampQuietly(since: plan, fallback: today.date(minute: 0))
        plan = next
        saved = next
        saveNow()
    }

    func replaceAll(with new: Plan) {
        selection = nil
        openTask = nil
        undo.removeAllActions()
        var next = new
        next.stamps = plan.stamps
        plan = next
        saveNow()
    }

    private func snapshot(_ plan: Plan) -> Schedule {
        Schedule(routine: plan.routine, extras: plan.extras, days: plan.days.compactMapValues(\.blocks))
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
        let before = Plan(routine: old.routine, extras: old.extras)
        for key in Set(old.days.keys).union(plan.days.keys) {
            let live = plan.days[key]?.blocks
            guard old.days[key] != nil || live != nil, let day = Day(key: key) else { continue }
            restored.days[key, default: DayRecord()].blocks = merge(old.days[key] ?? before.base(on: day), live ?? plan.base(on: day))
        }
        restored.routine = merge(old.routine, plan.routine)
        restored.extras = old.extras
        restored.prune()
        plan = restored
        save()
    }

    private func save() {
        guard file != nil else { return }
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        guard let file else { return }
        pendingSave?.cancel()
        pendingSave = nil
        plan.stampChanges(since: saved, at: Date())
        saved = plan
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
    private static let cloudFolder = (ProcessInfo.processInfo.environment["TYMBLOC_CLOUD"]
        ?? ProcessInfo.processInfo.environment["TYMBLOC_DATA"].map { $0 + "/cloud" }).map { URL(fileURLWithPath: $0) }
        ?? cloudDrive.appending(path: "Tymbloc")

    private static let macName: String = {
        if let name = UserDefaults.standard.string(forKey: "macID") { return name }
        let name = UUID().uuidString
        UserDefaults.standard.set(name, forKey: "macID")
        return name
    }()

    private static var ownCloudFile: URL { cloudFolder.appending(path: "plan-\(macName).json") }

    func setCloud(_ on: Bool) {
        usesCloud = on
        cloudError = nil
        UserDefaults.standard.set(on, forKey: "usesCloud")
        if on { sync() }
    }

    func sync() {
        guard usesCloud, !isSyncing, dragBase == nil else { return }
        isSyncing = true
        let folder = Self.cloudFolder, own = Self.ownCloudFile.lastPathComponent
        let local = attachments, names = plan.files
        Task.detached {
            let result = Result { try Self.readCloud(folder, except: own) }
            if case .success(let others) = result {
                Self.copyFiles(names.union(others.flatMap(\.files)), local, folder.appending(path: "Attachments"))
            }
            await MainActor.run { self.take(result, ownExists: FileManager.default.fileExists(atPath: folder.appending(path: own).path)) }
        }
    }

    private nonisolated static func readCloud(_ folder: URL, except own: String) throws -> [Plan] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("plan-") && $0.pathExtension == "json" && $0.lastPathComponent != own }
            .compactMap { try? JSONDecoder().decode(Plan.self, from: Data(contentsOf: $0)) }
    }

    private nonisolated static func copyFiles(_ names: Set<String>, _ here: URL, _ there: URL) {
        let files = FileManager.default
        guard !names.isEmpty else { return }
        for folder in [here, there] { try? files.createDirectory(at: folder, withIntermediateDirectories: true) }
        for name in names where name == (name as NSString).lastPathComponent {
            let a = here.appending(path: name), b = there.appending(path: name)
            if files.fileExists(atPath: a.path) {
                if !files.fileExists(atPath: b.path) { try? files.copyItem(at: a, to: b) }
            } else if files.fileExists(atPath: b.path) {
                try? files.copyItem(at: b, to: a)
            }
        }
    }

    private func take(_ result: Result<[Plan], Error>, ownExists: Bool) {
        isSyncing = false
        switch result {
        case .failure(let error):
            cloudError = error.localizedDescription
        case .success(let others):
            cloudError = nil
            lastSync = Date()
            guard dragBase == nil else { return }
            if pendingSave != nil { saveNow() }
            let merged = others.reduce(plan) { $0.merged(with: $1) }
            if merged != plan {
                if merged.timer != plan.timer { syncedTimer = merged.timer }
                plan = merged
                saved = merged
                undo.removeAllActions()
                saveNow()
            } else if !ownExists {
                saveNow()
            }
        }
    }

    private func writeCloud(_ data: Data) {
        let target = Self.ownCloudFile
        Task.detached {
            let result = Result {
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: target, options: .atomic)
            }
            await MainActor.run { if case .failure(let error) = result { self.cloudError = error.localizedDescription } }
        }
    }
}
