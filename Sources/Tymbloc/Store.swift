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
    var now = Date()
    var selection: Selection?
    var focus: Day
    var notificationsBlocked = false
    let isFirstLaunch: Bool

    @ObservationIgnored let undo = UndoManager()
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var dragBase: Plan?

    init() {
        let folder = ProcessInfo.processInfo.environment["TYMBLOC_DATA"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Tymbloc")
        file = folder.appending(path: "tymbloc.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try? Data(contentsOf: file)
        isFirstLaunch = data == nil
        var loaded = Plan()
        if let data {
            if let saved = try? JSONDecoder().decode(Plan.self, from: data), !saved.routine.isEmpty {
                loaded = saved
            } else {
                let name = "tymbloc-unreadable-\(Int(Date().timeIntervalSince1970)).json"
                try? FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            }
        }
        plan = loaded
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
        selection = Selection(day: slot.day, id: slot.block.id)
    }

    func change(_ body: (inout Plan) -> Void) {
        var next = plan
        body(&next)
        plan = next
        save()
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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(plan).write(to: file, options: .atomic)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }
}
