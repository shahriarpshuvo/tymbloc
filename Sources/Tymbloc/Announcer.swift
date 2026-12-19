import AppKit
import TymblocCore
import UserNotifications

@MainActor
final class Announcer: NSObject, @preconcurrency UNUserNotificationCenterDelegate {
    private let store: Store
    private let voice: Voice
    private var checked = Date()
    private var timer: Timer?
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
        let from = max(min(checked, now), now.addingTimeInterval(-90))
        checked = now
        for alert in store.plan.alerts(after: from, through: now) {
            notify(alert)
            if store.plan.preferences.speaks {
                voice.say(Wording.speech(alert.slot.block, minutes: alert.minutes))
            }
        }
        voice.prepare()
        arm()
    }

    private func notify(_ alert: Alert) {
        let content = UNMutableNotificationContent()
        content.title = Wording.headline(alert)
        content.subtitle = Wording.range(alert.slot)
        content.body = Wording.body(alert.slot.block)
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
        onOpen()
        completionHandler()
    }
}
