import AppKit
import TymblocCore
import UserNotifications

@MainActor
final class Announcer: NSObject, @preconcurrency UNUserNotificationCenterDelegate {
    private let store: Store
    private let voice: Voice
    private var checked = Date()
    private var timer: Timer?
    private var seconds: Timer?
    private var rested: String?
    private var activity: NSObjectProtocol?
    var onOpen: () -> Void = {}

    init(store: Store, voice: Voice) {
        self.store = store
        self.voice = voice
        super.init()
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Time block reminders")
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let focus = UNNotificationAction(identifier: "focus", title: "Start Timer")
        let answers = Status.allCases.map { UNNotificationAction(identifier: $0.rawValue, title: $0.title) }
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "deepWork", actions: [focus], intentIdentifiers: []),
            UNNotificationCategory(identifier: "check", actions: answers, intentIdentifiers: []),
        ])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            Task { @MainActor in self.refreshPermission() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(tick), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(tick), name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(tick), name: .NSSystemTimeZoneDidChange, object: nil)
        arm()
        store.startDay()
        store.sync()
        voice.prepare()
    }

    func refreshPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let blocked = settings.authorizationStatus == .denied
            Task { @MainActor in self.store.notificationsBlocked = blocked }
        }
    }

    private func arm() {
        timer?.invalidate()
        let wait = 60 - Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
        let timer = Timer(timeInterval: wait + 0.02, target: self, selector: #selector(tick), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc func tick() {
        let now = Date()
        store.now = now
        finish()
        store.sync()
        store.startDay()
        if let slot = store.plan.autoStart(at: now, after: UserDefaults.standard.string(forKey: "autoStarted")) {
            UserDefaults.standard.set(slot.id, forKey: "autoStarted")
            store.startFocus()
        }
        let from = max(min(checked, now), now.addingTimeInterval(-90))
        checked = now
        for alert in store.plan.alerts(after: from, through: now) {
            notify(alert)
            if store.plan.preferences.speaks {
                voice.say(store.plan.speech(alert.slot, minutes: alert.minutes))
            }
        }
        for nudge in store.plan.nudges(after: from, through: now) {
            let content = UNMutableNotificationContent()
            content.title = nudge.entry.text
            content.body = nudge.entry.kind == .reminder ? "Reminder" : nudge.minutes == 0 ? "Starts now" : "In \(Wording.words(nudge.minutes))"
            if !store.plan.preferences.speaks { content.sound = .default }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: nudge.entry.id, content: content, trigger: nil))
            if store.plan.preferences.speaks { voice.say(nudge.speech) }
        }
        for slot in store.plan.unanswered(now: now) where slot.endDate > from { ask(slot) }
        voice.prepare()
        arm()
    }

    private func ask(_ slot: Slot) {
        let content = UNMutableNotificationContent()
        content.title = "Did you do \(Wording.name(slot.block))?"
        content.body = slot.block.kind == .deepWork ? "Your answer counts toward your daily goal." : "Your answer is saved on the block."
        content.categoryIdentifier = "check"
        content.userInfo = ["day": slot.day.key, "block": slot.block.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "check" + slot.id, content: content, trigger: nil))
    }

    func watchTimer() {
        let running = store.plan.timer?.resumed != nil
        if !running {
            seconds?.invalidate()
            seconds = nil
        } else if seconds == nil {
            let timer = Timer(timeInterval: 1, target: self, selector: #selector(second), userInfo: nil, repeats: true)
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            seconds = timer
        }
    }

    @objc private func sleep() {
        guard let timer = store.plan.timer, timer.resumed != nil, timer != store.syncedTimer else { return }
        store.controlFocus { $0.toggleFocus(now: $1) }
        store.saveNow()
    }

    @objc private func second() {
        store.now = Date()
        finish()
        remindToRest()
    }

    private func finish() {
        let now = store.now
        var plan = store.plan
        guard let event = plan.finishFocus(now: now) else { return }
        store.change { _ = $0.finishFocus(now: now) }
        switch event {
        case .blockOver(let slot):
            guard let slot else { return }
            let worked = store.plan.focused(in: slot)
            post("\(Wording.name(slot.block)) is over", "You worked \(Wording.length(worked)) of \(Wording.length(slot.end - slot.start)).")
        case .sessionOver:
            post("Session done", store.plan.timer == nil ? "Well done." : "Time for a break.", say: Voice.focusDone(store.plan.timer.map { $0.length / 60 } ?? 0))
        case .breakOver:
            post("Break is over", "Ready for the next one?", say: Voice.breakDone)
        }
    }

    private func remindToRest() {
        let wants = store.plan.preferences
        guard let timer = store.plan.timer, timer.countsUp, wants.breakMinutes > 0, timer.id != rested, timer.elapsed(at: store.now) >= Double(wants.focusMinutes * 60),
              let end = store.plan.timerSlot?.endDate, end.timeIntervalSince(store.now) > 300 else { return }
        rested = timer.id
        post("Time for a break", "You worked for \(Wording.length(wants.focusMinutes)) without a break. Pause the timer and rest for \(Wording.length(wants.breakMinutes)).",
             say: "You have worked for \(Wording.words(wants.focusMinutes)). Take a \(wants.breakMinutes) minute break.")
    }

    private func post(_ title: String, _ body: String, say text: String? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let text, store.plan.preferences.speaks { voice.say(text) } else { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus", content: content, trigger: nil))
    }

    private func notify(_ alert: Alert) {
        let content = UNMutableNotificationContent()
        content.title = Wording.headline(alert)
        content.subtitle = Wording.range(alert.slot)
        let summary = store.plan.summary(alert.slot)
        content.body = summary.isEmpty ? Wording.message(alert.slot.block) : summary
        if alert.slot.block.kind.isWork, alert.minutes == 0, store.plan.timer == nil { content.categoryIdentifier = "deepWork" }
        if !store.plan.preferences.speaks { content.sound = .default }
        let request = UNNotificationRequest(identifier: alert.slot.id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if let status = Status(rawValue: response.actionIdentifier), let key = info["day"] as? String, let id = info["block"] as? String,
           let slot = Day(key: key).flatMap({ store.plan.slot(on: $0, id) }) {
            store.setStatus(status, slot)
        } else if response.actionIdentifier == "focus" {
            store.startFocus()
        } else {
            onOpen()
        }
        completionHandler()
    }
}
