import Foundation
import Testing
@testable import TymblocCore

private let day = Day(DateComponents(calendar: Day.calendar, year: 2026, month: 12, day: 20, hour: 12).date!)
private func at(_ minute: Int, _ offset: Int = 0) -> Date { day.adding(offset).date(minute: minute) }

private func expectWhole(_ plan: Plan, sourceLocation: SourceLocation = #_sourceLocation) {
    let all = (-3...16).flatMap { plan.slots(on: day.adding($0)) }
    for (a, b) in zip(all, all.dropFirst()) {
        #expect(a.endDate == b.startDate, sourceLocation: sourceLocation)
        #expect(a.end - a.start >= Plan.shortest, sourceLocation: sourceLocation)
    }
    for offset in -3...16 {
        let ids = plan.blocks(on: day.adding(offset)).map(\.id)
        #expect(Set(ids).count == ids.count, sourceLocation: sourceLocation)
    }
}

@Test func rulesMatchTheRightDays() {
    let weekly = Repeat(.week, weekdays: [2, 5], from: day)
    #expect((0..<9).filter { weekly.matches(day.adding($0)) } == [1, 4, 8])
    #expect(!weekly.matches(day.adding(-6)))
    let biweekly = Repeat(.week, interval: 2, weekdays: [2], from: day.adding(1))
    #expect((0..<30).filter { biweekly.matches(day.adding($0)) } == [1, 15, 29])
    let monthly = Repeat(.month, from: Day(key: "2026-12-31")!)
    #expect(monthly.matches(Day(key: "2027-01-31")!))
    #expect(monthly.matches(Day(key: "2027-02-28")!))
    #expect(!monthly.matches(Day(key: "2027-03-28")!))
    #expect(Repeat(.day, from: day).matches(day.adding(400)))
}

@Test func extraBlockOnlyShowsOnItsDaysAndRoutineReturns() {
    var plan = Plan()
    let gym = Block(id: "gym", kind: .routine, title: "Gym", start: 1080)
    plan.addBlock(gym, length: 60, on: day.adding(1), rule: Repeat(.week, weekdays: [2, 5], from: day.adding(1)), today: day)
    expectWhole(plan)
    #expect(plan.slot(on: day.adding(1), "gym")?.end == 1140)
    #expect(plan.slot(on: day.adding(1), "maghrib")?.end == 1080)
    #expect(plan.slot(on: day, "gym") == nil)
    #expect(plan.slot(on: day, "maghrib")?.end == 1140)
    #expect(plan.slot(on: day.adding(4), "gym") != nil)
    #expect(plan.days.isEmpty)
    plan.delete(on: day.adding(4), "gym", nil, today: day)
    #expect(plan.slot(on: day.adding(4), "maghrib")?.end == 1140)
    #expect(plan.slot(on: day.adding(8), "gym") != nil)
    plan.delete(on: day.adding(8), "gym", .future, today: day)
    #expect(plan.slot(on: day.adding(8), "gym") == nil)
    #expect(plan.slot(on: day.adding(1), "gym") != nil)
    expectWhole(plan)
}

@Test func blocksCanLandAnywhere() {
    for start in stride(from: 330, to: 1770, by: 35) {
        for length in [15, 50, 60, 200, 700] {
            var plan = Plan()
            plan.addBlock(Block(id: "x", kind: .deepWork, title: "X", start: start % 1440), length: length, on: day, rule: nil, today: day)
            expectWhole(plan)
            #expect(plan.slot(on: day, "x") != nil)
            #expect(plan.blocks(on: day)[0].start == 330)
            plan.delete(on: day, "x", .all, today: day)
            #expect(plan.blocks(on: day) == Plan.starterRoutine)
        }
    }
}

@Test func blockInsideALongOneSplitsIt() {
    var plan = Plan()
    plan.addBlock(Block(id: "call", kind: .routine, title: "Call", start: 600), length: 30, on: day, rule: nil, today: day)
    #expect(plan.blocks(on: day).map(\.id).prefix(5) == ["fajr", "sleep", "call", "sleep~2", "dhuhr"])
    plan.setRule(Repeat(.day, from: day), on: day, "call", today: day)
    #expect(plan.slot(on: day.adding(3), "call")?.start == 600)
    plan.delete(on: day, "call", .future, today: day)
    #expect(plan.routine == Plan.starterRoutine)
}

@Test func routineBlockCanMoveToWeekdays() {
    var plan = Plan()
    plan.setRule(Repeat(.week, weekdays: [1, 2], from: day), on: day, "deep-10", today: day)
    expectWhole(plan)
    #expect(plan.slot(on: day, "deep-10")?.start == 1710)
    #expect(plan.slot(on: day.adding(1), "deep-10") != nil)
    #expect(plan.slot(on: day.adding(2), "deep-10") == nil)
    #expect(plan.slot(on: day.adding(2), "deep-9")?.end == 1770)
}

@Test func changesApplyToFutureOrAllDays() {
    var plan = Plan()
    let later = day.adding(3)
    plan.setEnd(on: later, "deep-1", to: 945)
    plan.apply(from: later, "deep-1", .future, today: day)
    #expect(plan.slot(on: day.adding(1), "deep-1")?.end == 930)
    #expect(plan.slot(on: day.adding(5), "deep-1")?.end == 945)
    plan.update(on: day.adding(5), "asr") { $0.title = "Asr prayer" }
    plan.apply(from: day.adding(5), "asr", .all, today: day)
    #expect(plan.slot(on: day.adding(1), "asr")?.block.title == "Asr prayer")
    #expect(plan.slot(on: day.adding(5), "asr")?.block.title == "Asr prayer")
    expectWhole(plan)
}

@Test func editingARepeatingExtraKeepsTheRoutine() {
    var plan = Plan()
    let rule = Repeat(.week, weekdays: [1, 2, 3, 4, 5, 6, 7], from: day)
    plan.addBlock(Block(id: "gym", kind: .routine, title: "Gym", start: 1080), length: 60, on: day, rule: rule, today: day)
    plan.setEnd(on: day, "gym", to: 1155)
    #expect(plan.isChanged(on: day, "gym"))
    plan.apply(from: day, "gym", .future, today: day)
    #expect(plan.slot(on: day.adding(2), "gym")?.end == 1155)
    #expect(plan.slot(on: day.adding(2), "deep-3")?.start == 1155)
    #expect(plan.routine == Plan.starterRoutine)
    plan.update(on: day, "maghrib") { $0.detail = "Walk" }
    plan.apply(from: day, "maghrib", .future, today: day)
    #expect(plan.routine.first { $0.id == "maghrib" }?.detail == "Walk")
    #expect(plan.routine.first { $0.id == "deep-3" }?.start == 1140)
}

@Test func repeatingTasksComeBackFreshWithoutPilingUp() {
    var plan = Plan()
    let id = plan.quickAdd("Post on LinkedIn", day: day, block: "deep-1")!.id
    let i = plan.tasks.firstIndex { $0.id == id }!
    plan.tasks[i].log = [Entry(.task, "Write"), Entry(.note, "Idea")]
    plan.setRule(Repeat(.day, from: day), task: id, today: day, now: at(400))
    plan.startDay(day, now: at(400))
    #expect(plan.tasks.count == 1)
    #expect(plan.coming(on: day.adding(1), block: "deep-1", today: day).count == 1)
    plan.startDay(day.adding(1), now: at(400, 1))
    plan.startDay(day.adding(1), now: at(401, 1))
    #expect(plan.tasks.count == 1)
    #expect(plan.tasks[0].day == day.adding(1).key)
    #expect(plan.tasks[0].log.map(\.text) == ["Write"])
    plan.setStage(.done, plan.tasks[0].id, now: at(900, 1))
    plan.startDay(day.adding(2), now: at(400, 2))
    #expect(plan.tasks.count == 2)
    let copy = plan.tasks.last!.id
    plan.tasks[1].title = "Post twice"
    #expect(plan.differsFromSeries(plan.tasks[1]))
    plan.updateSeries(from: copy)
    plan.startDay(day.adding(3), now: at(400, 3))
    #expect(plan.tasks.last?.title == "Post twice")
    plan.setRule(nil, task: plan.tasks.last!.id, today: day, now: at(400, 3))
    plan.startDay(day.adding(4), now: at(400, 4))
    #expect(plan.tasks.last?.column == .brainDump)
}

@Test func journalMarksAreRead() {
    func read(_ text: String) -> String? {
        Entry.parse(text, usual: .note).map { "\($0.kind.rawValue)\($0.important ? "!" : "") \($0.text)" }
    }
    #expect(read(". Call Sam") == "task Call Sam")
    #expect(read("o Demo at 5") == "event Demo at 5")
    #expect(read("- Liked it") == "note Liked it")
    #expect(read("* . Pay rent") == "task! Pay rent")
    #expect(read(". * Pay rent") == "task! Pay rent")
    #expect(read("open the door") == "note open the door")
    #expect(read("  - ") == nil)
}

@Test func boardsListsAndSubprojects() {
    var plan = Plan()
    let web = plan.projectID(named: "Website")!
    plan.setParent("product", of: web)
    plan.setParent(web, of: "product")
    #expect(plan.project("product")?.parent == nil)
    #expect(plan.projectTree.map(\.depth).contains(1))
    let review = BoardList(name: "Review", stage: .doing)
    let i = plan.projects.firstIndex { $0.id == "product" }!
    plan.projects[i].lists.insert(review, at: 2)
    let a = plan.quickAdd("A #product @bug !!! 30m")!.id, b = plan.quickAdd("B #website")!.id, c = plan.quickAdd("C #product")!.id
    #expect(plan.task(a)?.priority == .high)
    #expect(plan.tags.map(\.name) == ["bug"])
    let product = plan.project("product")!
    #expect(plan.tasks(in: product.lists[0], of: product).map(\.title) == ["A", "B", "C"])
    plan.move(a, to: review, today: day, now: at(900))
    #expect(plan.task(a)?.stage == .doing && plan.task(a)?.day == day.key)
    #expect(plan.tasks(in: review, of: product).map(\.title) == ["A"])
    plan.setStage(.done, a, now: at(900))
    #expect(plan.tasks(in: product.lists[3], of: product).map(\.title) == ["A"])
    plan.put(c, before: b, among: [b, c])
    #expect(plan.tasks(in: product.lists[0], of: product).map(\.title) == ["C", "B"])
    plan.deleteList("done", of: "product")
    #expect(plan.project("product")?.lists.count == 4)
    plan.deleteList(review.id, of: "product")
    #expect(plan.project("product")?.lists.count == 3)
    plan.deleteProject("product")
    #expect(plan.project(web)?.parent == nil)
}

@Test func twoMacsMergeWithoutLosingWork() throws {
    var a = Plan()
    let shared = a.quickAdd("Shared", day: day, block: "deep-1")!.id
    a.stampChanges(since: Plan(), at: at(100))
    var b = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(a))
    let start = a
    _ = a.quickAdd("From A")
    a.tasks[0].log.append(Entry(.note, "note from A"))
    a.setEnd(on: day, "deep-1", to: 945)
    a.stampChanges(since: start, at: at(200))
    _ = b.quickAdd("From B")
    b.tasks[0].log.append(Entry(.task, "step from B"))
    b.tasks[0].priority = .high
    b.setEnd(on: day.adding(1), "deep-2", to: 1030)
    b.stampChanges(since: start, at: at(210))
    let one = a.merged(with: b), two = b.merged(with: a)
    #expect(one == two)
    #expect(Set(one.tasks.map(\.title)) == ["Shared", "From A", "From B"])
    #expect(one.task(shared)?.priority == .high)
    #expect(Set(one.task(shared)!.log.map(\.text)) == ["note from A", "step from B"])
    #expect(one.slot(on: day, "deep-1")?.end == 945)
    #expect(one.slot(on: day.adding(1), "deep-2")?.end == 1030)
    #expect(one.merged(with: a) == one && one.merged(with: b) == one)

    var c = one
    c.tasks.removeAll { $0.id == shared }
    c.stampChanges(since: one, at: at(300))
    #expect(c.merged(with: one).task(shared) == nil)
    #expect(one.merged(with: c).task(shared) == nil)
}

@Test func aNewMacTakesTheExistingPlan() {
    var old = Plan(routine: [Block(id: "work", kind: .deepWork, title: "Work", start: 480)], projects: [Project(id: "p", name: "Mine", color: 1)])
    old.stampChanges(since: Plan(), at: at(100))
    let joined = Plan().merged(with: old)
    #expect(joined.routine == old.routine)
    #expect(joined.projects.map(\.name) == ["Mine"])
    #expect(old.merged(with: Plan()).projects.map(\.name) == ["Mine"])
}

@Test func tasksMoveWhenTheirBlockIsDeleted() {
    var plan = Plan()
    let id = plan.quickAdd("Ship #product", day: day, block: "deep-5")!.id
    plan.delete(on: day, "deep-5", nil, today: day)
    plan.rehomeTasks(today: day, now: at(900))
    #expect(plan.task(id)?.block == "deep-6")
}

@Test func journalAndMonth() {
    var plan = Plan()
    var clip = Entry(.note, "Voice note")
    clip.file = "a.m4a"
    plan.setLog([Entry(.note, "Hello"), clip], on: day, Plan.journal)
    #expect(plan.journalDays == [day])
    #expect(plan.files == ["a.m4a"])
    #expect(plan.blocks(on: day) == Plan.starterRoutine)
    let grid = Day(key: "2026-12-20")!.monthGrid
    #expect(grid.count % 7 == 0)
    #expect(grid.contains(Day(key: "2026-12-01")!) && grid.contains(Day(key: "2026-12-31")!))
    #expect(Day(key: "2026-01-31")!.addingMonths(1) == Day(key: "2026-02-28")!)
    plan.startFocus(minutes: 50, now: at(900))
    plan.extendFocus(by: 10)
    #expect(plan.timer?.length == 3600)
}

@Test func journalLinesBecomeTasksRemindersAndEvents() {
    var plan = Plan()
    let now = day.date(minute: 900)
    let task = plan.writeJournal("[] Ship the build #product 30m", as: .note, on: day, now: now)!
    #expect(task.kind == .task && task.text == "Ship the build")
    #expect(plan.task(task.link)?.day == day.key && plan.task(task.link)?.minutes == 30)
    plan.toggleJournal(task.id, on: day, now: now)
    #expect(plan.task(task.link)?.stage == .done)
    #expect(plan.journalLine(plan.journal(on: day)[0], on: day).done)

    let call = plan.writeJournal("/reminder Call mom at 6:30 pm", as: .note, on: day, now: now)!
    #expect(call.kind == .reminder && call.text == "Call mom" && call.time == 1110)
    #expect(plan.nudges(after: day.date(minute: 1109), through: day.date(minute: 1110)).map(\.speech) == ["Reminder. Call mom."])
    #expect(plan.nudges(after: day.date(minute: 1110), through: day.date(minute: 1111)).isEmpty)

    let late = plan.writeJournal("[e] Standup 1 am", as: .note, on: day, now: now)!
    #expect(late.kind == .event && late.time == 1500)
    #expect(plan.nudges(after: day.date(minute: 1494), through: day.date(minute: 1500)).map(\.minutes) == [5, 0])
    #expect(plan.writeJournal("Tea at 5", as: .reminder, on: day, now: now)?.time == 1020)
    #expect(plan.writeJournal("Stretch in 20 min", as: .reminder, on: day, now: now)?.time == 920)
    #expect(plan.writeJournal("* Read 5 pages", as: .note, on: day, now: now)?.important == true)
    #expect(plan.journal(on: day).count == 6)

    plan.changeJournal(task.id, on: day, now: now) { $0.kind = .note }
    #expect(plan.task(task.link) == nil)
    plan.deleteJournal(call.id, on: day)
    #expect(plan.journal(on: day).count == 5)
}

@Test func movedTasksShowInTheOldJournal() {
    var plan = Plan()
    let now = day.date(minute: 900)
    let line = plan.writeJournal(". Later", as: .note, on: day, now: now)!
    plan.place(line.link!, on: day.adding(1), now: now)
    #expect(plan.journalLine(plan.journal(on: day)[0], on: day).moved)
}
