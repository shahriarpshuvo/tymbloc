import EventKit
import Observation
import SwiftUI
import TymblocCore

@MainActor @Observable
final class Agenda {
    struct Event: Identifiable {
        let id: String
        let title: String
        let start: Int
        let end: Int
        let color: Color
    }

    private(set) var isOn = UserDefaults.standard.bool(forKey: "showsEvents")
    private(set) var isBlocked = false
    private var changes = 0
    @ObservationIgnored private var store = EKEventStore()

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.changes += 1 }
        }
        if isOn { set(true) }
    }

    func set(_ on: Bool) {
        isOn = on
        isBlocked = false
        UserDefaults.standard.set(on, forKey: "showsEvents")
        guard on else { return }
        Task {
            let allowed = (try? await store.requestFullAccessToEvents()) ?? false
            store = EKEventStore()
            isBlocked = !allowed
            changes += 1
        }
    }

    func events(on day: Day, from: Int, to: Int) -> [Event] {
        _ = changes
        guard isOn, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let search = store.predicateForEvents(withStart: day.date(minute: from), end: day.date(minute: to), calendars: nil)
        return store.events(matching: search).filter { !$0.isAllDay && $0.status != .canceled }.compactMap { event in
            let start = max(from, minute(of: event.startDate, on: day)), end = min(to, minute(of: event.endDate, on: day))
            guard end > start else { return nil }
            return Event(id: "\(event.calendarItemIdentifier)\(start)", title: event.title ?? "Event", start: start, end: end,
                         color: Color(nsColor: event.calendar.color))
        }
    }
}
