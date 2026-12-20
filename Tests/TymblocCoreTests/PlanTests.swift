import Foundation
import Testing
@testable import TymblocCore

private let day = Day(DateComponents(calendar: Day.calendar, year: 2026, month: 12, day: 20, hour: 12).date!)

private func starts(_ plan: Plan, _ day: Day) -> [Int] { plan.blocks(on: day).map(\.start) }

private func expectWhole(_ plan: Plan, around day: Day, sourceLocation: SourceLocation = #_sourceLocation) {
    let all = (-2...2).flatMap { plan.slots(on: day.adding($0)) }
    for (a, b) in zip(all, all.dropFirst()) {
        #expect(a.endDate == b.startDate, sourceLocation: sourceLocation)
        #expect(a.end - a.start >= Plan.shortest, sourceLocation: sourceLocation)
    }
}

@Test func starterCoversFullDay() {
    let plan = Plan()
    expectWhole(plan, around: day)
    #expect(plan.slots(on: day).count == 16)
    #expect(plan.slot(on: day, "deep-10")?.end == 1770)
}

@Test func blocksAfterMidnightBelongToThePreviousDay() {
    let plan = Plan()
    let late = plan.slot(at: day.adding(1).date(minute: 100))
    #expect(late?.block.id == "deep-7")
    #expect(late?.day == day)
    #expect(plan.slot(at: day.date(minute: 330))?.block.id == "fajr")
    #expect(plan.slot(at: day.date(minute: 330))?.day == day)
}

@Test func draggingAnEndShortensTheNextBlockOnly() {
    var plan = Plan()
    plan.setEnd(on: day, "deep-3", to: 1235)
    #expect(plan.slot(on: day, "deep-4")?.start == 1235)
    #expect(plan.slot(on: day, "deep-4")?.end == 1290)
    #expect(starts(plan, day.adding(1)) == starts(Plan(), day))
    expectWhole(plan, around: day)
}

@Test func draggingFarPushesFollowingBlocks() {
    var plan = Plan()
    plan.setEnd(on: day, "deep-7", to: 1650)
    #expect(plan.slot(on: day, "deep-8")?.start == 1650)
    #expect(plan.slot(on: day, "deep-9")?.start == 1665)
    #expect(plan.slot(on: day, "deep-10")?.start == 1710)
    expectWhole(plan, around: day)
}

@Test func extremeDragsStayValid() {
    for id in Plan.starterRoutine.map(\.id) {
        for delta in [-5000, -300, -5, 5, 300, 5000] {
            var a = Plan(), b = Plan(), c = Plan()
            let slot = a.slot(on: day, id)!
            a.move(on: day, id, by: delta)
            b.setStart(on: day, id, to: slot.start + delta)
            c.setEnd(on: day, id, to: slot.end + delta)
            for plan in [a, b, c] { expectWhole(plan, around: day) }
            let moved = a.slot(on: day, id)!
            #expect(moved.end - moved.start == slot.end - slot.start)
        }
    }
}

@Test func lastBlockEndMovesTomorrowsFirstBlock() {
    var plan = Plan()
    plan.setEnd(on: day, "deep-10", to: 1785)
    #expect(plan.slot(on: day.adding(1), "fajr")?.start == 345)
    #expect(plan.slot(on: day, "fajr")?.start == 330)
    expectWhole(plan, around: day)
}

@Test func oneDayChangeCanBecomeEveryDay() {
    var plan = Plan()
    plan.update(on: day, "deep-1") { $0.detail = "Landing page" }
    plan.setEnd(on: day, "deep-1", to: 945)
    #expect(plan.isChanged(on: day, "deep-1"))
    #expect(plan.slot(on: day.adding(1), "deep-1")?.block.detail == "")
    plan.apply(from: day, "deep-1", .future, today: day)
    #expect(plan.slot(on: day.adding(1), "deep-1")?.block.detail == "Landing page")
    #expect(plan.slot(on: day.adding(1), "asr")?.start == 945)
    #expect(!plan.isChanged(on: day, "deep-1"))
    #expect(plan.days.isEmpty)
}

@Test func everyDayChangeReachesCustomisedDaysAndKeepsTheirOtherEdits() {
    var plan = Plan()
    let later = day.adding(3)
    plan.update(on: later, "deep-5") { $0.detail = "Ship billing" }
    plan.update(on: day, "asr") { $0.title = "Asr prayer" }
    plan.apply(from: day, "asr", .future, today: day)
    #expect(plan.slot(on: later, "asr")?.block.title == "Asr prayer")
    #expect(plan.slot(on: later, "deep-5")?.block.detail == "Ship billing")
}

@Test func splitAndDelete() {
    var plan = Plan()
    let id = plan.split(on: day, "maghrib")!
    #expect(plan.slot(on: day, id)?.start == 1080)
    #expect(plan.slot(on: day, id)?.end == 1140)
    plan.apply(from: day, id, .future, today: day)
    #expect(plan.slot(on: day.adding(1), id)?.start == 1080)
    plan.delete(on: day, id, .future, today: day)
    #expect(plan.routine == Plan.starterRoutine)
    plan.delete(on: day, "fajr", nil, today: day)
    #expect(plan.slots(on: day)[0].block.id == "sleep")
    #expect(plan.slots(on: day)[0].start == 330)
    expectWhole(plan, around: day)
    plan.reset(day)
    #expect(plan.days.isEmpty)
}

@Test func pastNotesKeepTheirBlocks() {
    var plan = Plan()
    let past = day.adding(-4)
    plan.setLog([Entry(.note, "Good session")], on: past, "deep-2")
    plan.delete(on: day, "deep-2", .future, today: day)
    #expect(plan.slot(on: past, "deep-2") != nil)
    #expect(plan.slot(on: day, "deep-2") == nil)
    #expect(plan.log(on: past, "deep-2").map(\.text) == ["Good session"])
}

@Test func alertsFireOncePerLeadTime() {
    var plan = Plan()
    plan.preferences.alerts = [30, 5, 0]
    var fired: [String] = []
    for minute in 1100...1140 {
        for alert in plan.alerts(after: day.date(minute: minute - 1), through: day.date(minute: minute)) {
            fired.append("\(minute) \(alert.slot.block.id) \(alert.minutes)")
        }
    }
    #expect(fired == ["1110 deep-3 30", "1135 deep-3 5", "1140 deep-3 0"])
}

@Test func alertsCrossMidnightAndRespectDaysOff() {
    var plan = Plan()
    let next = day.adding(1)
    #expect(plan.alerts(after: next.date(minute: 9), through: next.date(minute: 10)).map(\.slot.block.id) == ["deep-6"])
    #expect(plan.alerts(after: day.date(minute: 324), through: day.date(minute: 325)).map(\.slot.block.id) == ["fajr"])
    plan.setOff(true, on: day)
    #expect(plan.alerts(after: day.date(minute: 324), through: next.date(minute: 300)).isEmpty)
    #expect(plan.alerts(after: next.date(minute: 324), through: next.date(minute: 325)).count == 1)
    #expect(plan.upcoming(after: day.date(minute: 700))?.day == next)
}

@Test func wording() {
    let plan = Plan()
    let fajr = plan.routine[0]
    #expect(plan.speech(plan.slot(on: day, "deep-1")!, minutes: 5) == "In 5 minutes, Start Deep Work 1. Marketing.")
    #expect(Wording.speech(fajr, minutes: 0) == "Starting now. It's time for the Fajr prayer.")
    #expect(Wording.speech(Block(kind: .routine, title: "Gym", start: 0), minutes: 60) == "In 1 hour, It's time for Gym.")
    #expect(Wording.clock(1455) == "12:15 AM")
    #expect(Wording.clock(750) == "12:30 PM")
    #expect(Wording.length(75) == "1h 15m")
}

@Test func typedTimes() {
    #expect(Wording.parse("7:15 PM", near: 1140) == 1155)
    #expect(Wording.parse("7.15", near: 1140) == 1155)
    #expect(Wording.parse("12:30 am", near: 1455) == 1470)
    #expect(Wording.parse("11:50 pm", near: 1455) == 1430)
    #expect(Wording.parse("19:20", near: 1140) == 1160)
    #expect(Wording.parse("5", near: 330) == 300)
    #expect(Wording.parse("13 pm", near: 0) == nil)
    #expect(Wording.parse("8:75", near: 0) == nil)
    #expect(Wording.parse("soon", near: 0) == nil)
}

@Test func savedPlanReloads() throws {
    var plan = Plan()
    plan.setLog([Entry(.note, "x")], on: day, "deep-1")
    plan.setEnd(on: day, "deep-1", to: 940)
    #expect(try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan)) == plan)
}

@Test func shortNames() {
    #expect(Wording.short(Block(kind: .deepWork, title: "Deep Work 5", start: 0)) == "Deep")
    #expect(Wording.short(Block(kind: .routine, title: "Sleep", start: 0)) == "Sleep")
}
