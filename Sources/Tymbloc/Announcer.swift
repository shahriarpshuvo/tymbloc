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
        let focus = UNNotificationAction(identifier: "focus", title: "Start Focus")
        center.setNotificationCategories([UNNotificationCategory(identifier: "deepWork", actions: [focus], intentIdentifiers: [])])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            Task { @MainActor in self.refreshPermission() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(tick), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(tick), name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(tick), name: .NSSystemTimeZoneDidChange, object: nil)
        arm()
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
        store.syncFromCloud()
        startNewDay()
        let from = max(min(checked, now), now.addingTimeInterval(-90))
        checked = now
        for alert in store.plan.alerts(after: from, through: now) {
            notify(alert)
            if store.plan.preferences.speaks {
                voice.say(store.plan.speech(alert.slot, minutes: alert.minutes))
            }
        }
        voice.prepare()
        arm()
    }

    private func startNewDay() {
        let today = store.today
        let stale = store.plan.tasks.contains { $0.stage != .done && $0.day.map { $0 < today.key } ?? false }
        if stale { store.change { $0.returnUnfinished(before: today) } }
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

    @objc private func second() {
        store.now = Date()
        guard let timer = store.plan.timer, timer.remaining(at: store.now) <= 0 else { return }
        let now = store.now
        store.change { _ = $0.finishFocus(now: now) }
        let text = timer.isBreak ? Voice.breakDone : Voice.focusDone(store.plan.preferences.breakMinutes)
        let content = UNMutableNotificationContent()
        content.title = timer.isBreak ? "Break is over" : "Focus done"
        content.body = timer.isBreak ? "Ready for the next one?" : timer.title
        if store.plan.preferences.speaks { voice.say(text) } else { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus", content: content, trigger: nil))
    }

    private func notify(_ alert: Alert) {
        let content = UNMutableNotificationContent()
        content.title = Wording.headline(alert)
        content.subtitle = Wording.range(alert.slot)
        let summary = store.plan.summary(alert.slot)
        content.body = summary.isEmpty ? Wording.message(alert.slot.block) : summary
        if alert.slot.block.kind == .deepWork { content.categoryIdentifier = "deepWork" }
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
        if response.actionIdentifier == "focus" { store.startFocus() } else { onOpen() }
        completionHandler()
    }
}
