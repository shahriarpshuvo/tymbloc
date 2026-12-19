import Foundation
import Testing
@testable import TymblocCore

private let day = Day(DateComponents(calendar: Day.calendar, year: 2026, month: 12, day: 20, hour: 12).date!)
private func at(_ minute: Int, _ offset: Int = 0) -> Date { day.adding(offset).date(minute: minute) }

@Test func quickAddReadsProjectAndTime() {
    var plan = Plan()
    let a = plan.quickAdd("Fix billing #product 30m")!
    #expect((a.title, a.project, a.minutes, a.column) == ("Fix billing", "product", 30, .brainDump))
    #expect(plan.quickAdd("Call Sam #client 2h")?.project == "clients")
    #expect(plan.quickAdd("Call Sam #client 2h")?.minutes == 120)
    let b = plan.quickAdd("Plan trip #side-hustle")!
    #expect(plan.project(b.project)?.name == "side hustle")
    #expect(plan.quickAdd("   ") == nil)
    #expect(plan.quickAdd("#product") == nil)
    #expect(plan.quickAdd("Write post", day: day, block: "deep-1")?.project == "marketing")
}

@Test func tasksLandInTheNextMatchingBlock() {
    var plan = Plan()
    let product = plan.quickAdd("Ship #product")!.id, loose = plan.quickAdd("Tidy desk")!.id
    plan.move(product, to: .planned, today: day, now: at(900))
    plan.move(loose, to: .planned, today: day, now: at(900))
    #expect(plan.task(product)?.block == "deep-5")
    #expect(plan.task(loose)?.block == "deep-10")
    plan.move(product, to: .brainDump, today: day, now: at(900))
    #expect(plan.task(product)?.day == nil && plan.task(product)?.block == nil)
    plan.place(product, on: day, block: "deep-2", now: at(900))
    #expect(plan.summary(plan.slot(on: day, "deep-2")!) == "Ship")
    #expect(plan.speech(plan.slot(on: day, "deep-2")!, minutes: 0) == "Starting now. Start Deep Work 2. Ship.")
    plan.setStage(.done, product, now: at(910))
    #expect(plan.speech(plan.slot(on: day, "deep-2")!, minutes: 0) == "Starting now. Start Deep Work 2. Marketing.")
}

@Test func unfinishedTasksReturnToBrainDump() {
    var plan = Plan()
    let open = plan.quickAdd("Open", day: day, block: "deep-1")!.id
    let done = plan.quickAdd("Done", day: day, block: "deep-1")!.id
    plan.setStage(.done, done, now: at(900))
    plan.returnUnfinished(before: day)
    #expect(plan.task(open)?.day == day.key)
    plan.returnUnfinished(before: day.adding(1))
    #expect(plan.task(open)?.column == .brainDump)
    #expect(plan.task(done)?.day == day.key)
}

@Test func focusTimerRecordsTime() {
    var plan = Plan()
    let id = plan.quickAdd("Ship #product")!.id
    let start = at(900)
    plan.startFocus(task: id, now: start)
    #expect(plan.task(id)?.stage == .doing)
    plan.toggleFocus(now: start + 600)
    #expect(plan.timer?.remaining(at: start + 5000) == 900)
    plan.toggleFocus(now: start + 5000)
    #expect(plan.finishFocus(now: start + 5800) == nil)
    #expect(plan.finishFocus(now: start + 9999)?.task == id)
    #expect(plan.secondsSpent(on: id) == 1500)
    #expect(plan.timer?.isBreak == true)
    plan.stopFocus(now: start + 10_000)
    #expect(plan.sessions.count == 1)
    plan.startFocus(task: id, now: start + 20_000)
    plan.setStage(.done, id, now: start + 20_300)
    #expect(plan.timer == nil)
    #expect(plan.secondsSpent(on: id) == 1800)
    plan.startFocus(now: start)
    plan.stopFocus(now: start + 30)
    #expect(plan.sessions.count == 2)
}

@Test func streakCountsActiveDaysAndSkipsDaysOff() {
    var plan = Plan()
    for offset in [-9, -8, -7, -6, -3, -1] {
        plan.sessions.append(Session(start: at(900, offset), seconds: 1500))
    }
    #expect(plan.streak(today: day) == (1, 4))
    plan.setOff(true, on: day.adding(-2))
    #expect(plan.streak(today: day).current == 2)
    plan.sessions.append(Session(start: at(1500), seconds: 60))
    #expect(plan.streak(today: day).current == 3)
    #expect(plan.stats()[day]?.seconds == 60)
    #expect(Plan().streak(today: day) == (0, 0))
}

@Test func firstVersionDataIsUpgraded() throws {
    let json = """
    {"routine":[
      {"id":"a","kind":"deepWork","title":"A","start":330,"detail":"","message":"","tasks":["SaaS work"]},
      {"id":"b","kind":"deepWork","title":"B","start":600,"detail":"","message":"","tasks":["Close","Read"]},
      {"id":"c","kind":"routine","title":"C","start":900,"detail":"x","message":"","tasks":[]}],
     "days":{"2026-12-20":{"off":false,"notes":{"a":"hi"},"blocks":[
      {"id":"a","kind":"deepWork","title":"A","start":330,"detail":"","message":"","tasks":["One","Two"]},
      {"id":"b","kind":"deepWork","title":"B","start":610,"detail":"","message":"","tasks":["Close","Read"]},
      {"id":"c","kind":"routine","title":"C","start":900,"detail":"x","message":"","tasks":[]}]}},
     "preferences":{"alerts":[5,0],"speaks":true,"volume":0.5}}
    """
    let plan = try JSONDecoder().decode(Plan.self, from: Data(json.utf8))
    #expect(plan.projects.map(\.name) == ["SaaS work"])
    #expect(plan.routine[0].project == plan.projects[0].id)
    #expect(plan.routine[1].detail == "Close, Read")
    #expect(plan.tasks(on: day, block: "a").map(\.title) == ["One", "Two"])
    #expect(plan.tasks.count == 2)
    #expect(plan.note(on: day, "a") == "hi")
    #expect(plan.preferences.volume == 0.5 && plan.preferences.focusMinutes == 25)
    let again = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan))
    #expect(again == plan)
}

@Test func deletingAProjectClearsItEverywhere() {
    var plan = Plan()
    let id = plan.quickAdd("Ship #product")!.id
    plan.setEnd(on: day, "deep-5", to: 1470)
    plan.deleteProject("product")
    #expect(plan.task(id)?.project == nil)
    #expect(!plan.routine.contains { $0.project == "product" })
    #expect(!plan.blocks(on: day).contains { $0.project == "product" })
}
