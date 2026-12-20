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
    plan.startDay(day, now: at(900))
    #expect(plan.task(open)?.day == day.key)
    plan.startDay(day.adding(1), now: at(900, 1))
    #expect(plan.task(open)?.column == .brainDump)
    #expect(plan.task(done)?.day == day.key)
}

@Test func timerCountsUpAndAddsUpInItsBlock() {
    var plan = Plan()
    let slot = plan.slots(on: day).first { $0.block.kind == .deepWork }!, start = slot.startDate, length = slot.end - slot.start
    #expect(plan.preferences.countsDown == false && plan.preferences.autoStarts == false && plan.preferences.deepGoal == 480)
    plan.startFocus(now: start + 600)
    #expect(plan.timer?.countsUp == true && plan.timerSlot == slot)
    #expect(plan.live(at: start + 900).seconds(in: slot) == 300)
    plan.toggleFocus(now: start + 1200)
    #expect(plan.timer == nil && plan.seconds(in: slot) == 600)
    plan.startFocus(now: start + 1500)
    #expect(plan.finishFocus(now: slot.endDate - 1) == nil)
    #expect(plan.finishFocus(now: slot.endDate + 7200) == .blockOver(slot))
    #expect(plan.timer == nil && plan.seconds(in: slot) == length * 60 - 900)
    #expect(plan.worked(slot) == length - 15)
    plan.startFocus(now: start)
    plan.stopFocus(now: start + 5)
    #expect(plan.sessions.count == 2)
}

@Test func timerOnlyRunsInWorkBlocks() {
    var plan = Plan()
    let rest = plan.slots(on: day).first { !$0.block.kind.isWork }!, deep = plan.slots(on: day).first { $0.block.kind == .deepWork }!
    plan.startFocus(now: rest.startDate + 60)
    #expect(plan.timer == nil)
    plan.setOff(true, on: day)
    plan.startFocus(now: deep.startDate + 60)
    #expect(plan.timer == nil)
    #expect(plan.deepSessions(on: day) == (0, 0))
}

@Test func timerCountsDownInsideItsBlock() {
    var plan = Plan()
    plan.preferences.countsDown = true
    plan.preferences.focusMinutes = 25
    plan.preferences.breakMinutes = 5
    let slot = plan.slots(on: day).first { $0.block.kind == .deepWork }!, start = slot.startDate
    plan.startFocus(now: start)
    plan.toggleFocus(now: start + 600)
    #expect(plan.timer?.remaining(at: start + 900) == 900)
    plan.toggleFocus(now: start + 900)
    #expect(plan.finishFocus(now: start + 1700) == nil)
    #expect(plan.finishFocus(now: start + 1800) == .sessionOver)
    #expect(plan.timer?.isBreak == true && plan.seconds(in: slot) == 1500)
    #expect(plan.finishFocus(now: start + 2100) == .breakOver)
    plan.startFocus(minutes: 180, now: slot.endDate - 2520)
    #expect(plan.timer?.length == 2520)
    plan.extendFocus(by: 15, now: slot.endDate - 2000)
    #expect(plan.timer?.length == 2520)
    #expect(plan.finishFocus(now: slot.endDate) == .blockOver(slot))
    #expect(plan.timer == nil)
}

@Test func timerStartsByItselfOnceForEachDeepBlock() {
    var plan = Plan()
    let slot = plan.slots(on: day).first { $0.block.kind == .deepWork }!, rest = plan.slots(on: day).first { !$0.block.kind.isWork }!
    #expect(plan.autoStart(at: slot.startDate, after: nil) == nil)
    plan.preferences.autoStarts = true
    #expect(plan.autoStart(at: slot.startDate, after: nil) == slot)
    #expect(plan.autoStart(at: slot.startDate + 60, after: slot.id) == nil)
    #expect(plan.autoStart(at: rest.startDate, after: nil) == nil)
    plan.startFocus(now: slot.startDate)
    #expect(plan.autoStart(at: slot.startDate, after: nil) == nil)
}

@Test func timedWorkCountsInsteadOfTheWholeBlock() {
    var plan = Plan()
    let slot = plan.slots(on: day).first { $0.block.kind == .deepWork }!
    let id = plan.quickAdd("Ship", day: day, block: slot.block.id)!.id
    plan.setStage(.done, id, now: slot.startDate)
    #expect(plan.deepSessions(on: day).done == 1)
    plan.sessions = [Session(start: slot.startDate, seconds: 600)]
    #expect(plan.worked(slot) == 10)
    #expect(plan.stat(on: day).deep == 10)
}

@Test func draftChangesCanBeTakenOneByOne() {
    var plan = Plan()
    let old = plan.quickAdd("Old", day: day, block: "deep-1")!.id
    var draft = plan
    let a = draft.quickAdd("Ship #Newthing 30m", day: day, block: "deep-1")!.id, b = draft.quickAdd("Film a video")!.id
    draft.tasks[draft.tasks.firstIndex { $0.id == a }!].log = [Entry(.task, "Step")]
    draft.writeJournal("Call Sam at 7 PM", as: .reminder, on: day, now: at(900))
    draft.setRule(Repeat(.day, from: day), task: b, today: day, now: at(900))
    draft.tasks.removeAll { $0.id == old }
    let changes = plan.changes(to: draft)
    #expect(changes.filter { $0.id.hasPrefix("task:") }.count == 3)
    #expect(changes.first { $0.id == "task:" + a }?.keys.count == 2)
    #expect(changes.first { $0.id == "task:" + b }?.keys.count == 2)
    #expect(changes.first { $0.id == "task:" + old }?.kind == .removed)
    #expect(changes.contains { $0.id.hasPrefix("entry:") } && changes.contains { $0.id.hasPrefix("project:") })
    let all = changes.reduce(into: Set<String>()) { $0.formUnion($1.keys) }
    #expect(plan.changes(to: plan.taking(all, from: draft)).count == changes.count)
    let less = draft.taking(changes.first { $0.id == "task:" + b }!.keys, from: plan)
    #expect(less.task(b) == nil && less.series.isEmpty && less.task(a)?.steps.count == 1)
    var later = plan
    later.setStatus(.done, later.slot(on: day, "deep-2")!)
    let result = later.taking(all, from: draft)
    #expect(result.task(a) != nil && result.task(old) == nil && result.days[day.key]?.checks["deep-2"] != nil)
    #expect(result.taking(all, from: later).changes(to: later).isEmpty)
}

@Test func streakNeedsTheDeepWorkGoal() {
    var plan = Plan()
    plan.preferences.deepGoal = 120
    let deep = plan.slots(on: day).filter { $0.block.kind == .deepWork }
    #expect(plan.streak(today: day) == (0, 0))
    plan.sessions = [Session(start: deep[0].startDate, seconds: 60)]
    #expect(plan.streak(today: day).current == 0)
    for back in 1...4 {
        for slot in plan.slots(on: day.adding(-back)).filter({ $0.block.kind == .deepWork }) { plan.setStatus(.done, slot) }
    }
    #expect(plan.streak(today: day) == (4, 4))
    let past = plan.slots(on: day.adding(-2)).filter { $0.block.kind == .deepWork }
    past.forEach { plan.setStatus(.missed, $0) }
    #expect(plan.streak(today: day) == (1, 2))
    plan.setOff(true, on: day.adding(-2))
    #expect(plan.streak(today: day).current == 3)
}

@Test func blockStatusComesFromTimerTasksAndCheckIn() {
    var plan = Plan()
    let slot = plan.slots(on: day).first { $0.block.kind == .deepWork }!, length = slot.end - slot.start
    #expect(plan.status(slot) == nil)
    #expect(plan.unanswered(now: slot.endDate).contains(slot))
    #expect(!plan.unanswered(now: slot.endDate.addingTimeInterval(-60)).contains(slot))
    plan.setStatus(.partly, slot)
    #expect(plan.worked(slot) == length / 2)
    #expect(plan.stat(on: day).deep == length / 2)
    #expect(!plan.unanswered(now: slot.endDate).contains(slot))
    plan.setStatus(nil, slot)
    plan.sessions = [Session(start: slot.startDate, seconds: length * 60)]
    #expect(plan.status(slot) == .done)
    #expect(plan.stat(on: day).deep == length)
    plan.sessions = [Session(start: slot.startDate.addingTimeInterval(-1800), seconds: 3600)]
    #expect(plan.worked(slot) == 30)
    plan.sessions = []
    let id = plan.quickAdd("Ship", day: day, block: slot.block.id)!.id
    #expect(plan.status(slot) == nil)
    plan.setStage(.done, id, now: slot.startDate)
    #expect(plan.status(slot) == .done)
    #expect(plan.worked(slot) == length)
}

@Test func checkInsMergeFromTwoMacs() {
    var one = Plan(), two = one
    let deep = one.slots(on: day).filter { $0.block.kind == .deepWork }
    let before = one
    one.setStatus(.done, deep[0]); one.stampChanges(since: before, at: at(900))
    two.setStatus(.missed, deep[1]); two.stampChanges(since: before, at: at(901))
    let both = one.merged(with: two)
    #expect(both.days[day.key]?.checks.count == 2)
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
    #expect(plan.log(on: day, "a").map(\.text) == ["hi"])
    #expect(plan.preferences.volume == 0.5 && plan.preferences.focusMinutes == 60)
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

@Test func cancelledTasksAreClosed() throws {
    var plan = Plan()
    let a = plan.quickAdd("Ship", day: day, block: "deep-1")!.id, b = plan.quickAdd("Skip", day: day, block: "deep-1")!.id
    let slot = plan.slot(on: day, "deep-1")!
    plan.move(b, to: .cancelled, today: day, now: at(900))
    #expect(plan.tasks(in: .cancelled, today: day).map(\.id) == [b])
    #expect(plan.status(slot) == nil)
    plan.setStage(.done, a, now: at(902))
    #expect(plan.status(slot) == .done)
    #expect(plan.stats()[day]?.done == 1)
    #expect(plan.summary(slot) == "Ship")
    plan.startDay(day.adding(1), now: at(900, 1))
    #expect(plan.task(b)?.column == .cancelled)
    #expect(plan.tasks(in: .cancelled, today: day.adding(9)).isEmpty)
    plan.move(b, to: .brainDump, today: day, now: at(903))
    #expect(plan.task(b)?.column == .brainDump && plan.task(b)?.doneAt == nil)
}

@Test func onlyCancelledTasksDoNotFinishABlock() {
    var plan = Plan()
    let id = plan.quickAdd("Skip", day: day, block: "deep-1")!.id
    plan.setStage(.cancelled, id, now: at(900))
    #expect(plan.status(plan.slot(on: day, "deep-1")!) == nil)
    #expect(plan.stats()[day]?.done ?? 0 == 0)
}

@Test func oldProjectsGetACancelledList() throws {
    let old = #"{"id":"p","name":"P","color":1,"lists":[{"id":"todo","name":"To Do","stage":"todo"},{"id":"doing","name":"Doing","stage":"doing"},{"id":"done","name":"Done","stage":"done"}]}"#
    let project = try JSONDecoder().decode(Project.self, from: Data(old.utf8))
    #expect(project.lists.map(\.stage) == [.todo, .doing, .done, .cancelled])
    #expect(try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project)) == project)
}

@Test func playlistLinks() throws {
    let id = "spotify:playlist:37i9dQZF1DX8Uebhn9wzrS"
    #expect(Playlist(link: " https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS?si=abc ")?.id == id)
    #expect(Playlist(link: "https://open.spotify.com/intl-de/playlist/37i9dQZF1DX8Uebhn9wzrS")?.id == id)
    #expect(Playlist(link: id)?.page == "https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS")
    #expect(Playlist(link: "https://open.spotify.com/album/1abc")?.id == "spotify:album:1abc")
    for bad in ["", "lofi", "https://example.com/playlist/1abc", "spotify:playlist:a\" & quit", "https://open.spotify.com/track/1abc"] { #expect(Playlist(link: bad) == nil) }
    var wants = Preferences()
    #expect(wants.music == nil && wants.playsWithFocus)
    wants.playlists = [Playlist(id: id, name: "A"), Playlist(id: "spotify:album:1", name: "B")]
    #expect(wants.music?.name == "A")
    wants.playlist = "spotify:album:1"
    #expect(wants.music?.name == "B")
    #expect(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(wants)) == wants)
    #expect(try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8)).playlists.isEmpty)
}
