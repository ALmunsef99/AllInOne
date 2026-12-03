import Foundation
import UserNotifications

/// مسؤول عن كل الإشعارات المحلية في التطبيق (تعمل حتى لو التطبيق مغلق).
/// تنبيه: iOS يحتفظ بحد أقصى 64 إشعار مجدول، لذلك نجدول الأذان لأيام محدودة
/// ونعيد الجدولة تلقائياً كلما فتحت التطبيق.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private let center = UNUserNotificationCenter.current()

    static let alarmCategory = "ALARM"
    static let snoozeAction = "SNOOZE"
    static let prayerDaysToSchedule = 6

    func configure() {
        center.delegate = self
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "غفوة ٥ دقائق", options: [])
        let category = UNNotificationCategory(identifier: Self.alarmCategory, actions: [snooze], intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    // MARK: - أدوات عامة

    private func add(id: String, title: String, body: String, sound: UNNotificationSound?, trigger: UNNotificationTrigger, category: String? = nil, userInfo: [AnyHashable: Any] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound
        content.userInfo = userInfo
        if let category { content.categoryIdentifier = category }
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request) { error in
            if let error { print("Notification error: \(error)") }
        }
    }

    func removePending(prefix: String) async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    private func dateTrigger(_ date: Date) -> UNCalendarNotificationTrigger {
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
    }

    // MARK: - المهام

    @MainActor
    func scheduleTask(_ task: TaskItem) {
        let id = "task-\(task.uid.uuidString)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard task.hasReminder, !task.isDone, let date = task.reminderDate, date > Date() else { return }
        add(id: id, title: "تذكير بمهمة", body: task.title, sound: .default, trigger: dateTrigger(date))
    }

    @MainActor
    func cancelTask(_ task: TaskItem) {
        center.removePendingNotificationRequests(withIdentifiers: ["task-\(task.uid.uuidString)"])
    }

    // MARK: - المنبه

    @MainActor
    func scheduleAlarm(_ alarm: AlarmItem) async {
        let prefix = "alarm-\(alarm.uid.uuidString)"
        await removePending(prefix: prefix)
        guard alarm.isEnabled else { return }

        let sound: UNNotificationSound = alarm.soundName == AlarmSound.system.rawValue
            ? .default
            : UNNotificationSound(named: UNNotificationSoundName(alarm.soundName))
        let title = "⏰ المنبه"
        let body = alarm.label.isEmpty ? String(format: "%02d:%02d", alarm.hour, alarm.minute) : alarm.label
        let info: [AnyHashable: Any] = ["alarmSound": alarm.soundName, "alarmBody": body]
        let count = max(0, min(alarm.followUps, 4))

        if alarm.repeatDays.isEmpty {
            guard let fire = alarm.scheduledFire, fire > Date() else { return }
            for k in 0...count {
                let date = fire.addingTimeInterval(Double(k * 60))
                add(id: "\(prefix)-once-\(k)", title: title, body: body, sound: sound,
                    trigger: dateTrigger(date), category: Self.alarmCategory, userInfo: info)
            }
        } else {
            // كل الأيام = تنبيه يومي واحد (يوفر من حد الـ 64 إشعار)
            let everyDay = Set(alarm.repeatDays).count == 7
            let days: [Int] = everyDay ? [0] : alarm.repeatDays
            for day in days {
                for k in 0...count {
                    var total = alarm.hour * 60 + alarm.minute + k
                    var weekday = day
                    if total >= 24 * 60 { total -= 24 * 60; weekday = weekday % 7 + 1 }
                    var comps = DateComponents()
                    if !everyDay { comps.weekday = weekday }
                    comps.hour = total / 60
                    comps.minute = total % 60
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                    add(id: "\(prefix)-d\(day)-\(k)", title: title, body: body, sound: sound,
                        trigger: trigger, category: Self.alarmCategory, userInfo: info)
                }
            }
        }
    }

    @MainActor
    func cancelAlarm(_ alarm: AlarmItem) async {
        await removePending(prefix: "alarm-\(alarm.uid.uuidString)")
    }

    // MARK: - الأذان

    func schedulePrayers(config: PrayerConfig, enabled: Bool) async {
        await removePending(prefix: "prayer-")
        guard enabled else { return }
        let calc = PrayerCalculator(config: config)
        let now = Date()
        let sound = UNNotificationSound(named: UNNotificationSoundName("prayer.caf"))
        for offset in 0..<Self.prayerDaysToSchedule {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            for time in calc.times(for: day) where time.prayer.isPrayer && time.date > now {
                let id = "prayer-\(Int(time.date.timeIntervalSince1970))-\(time.prayer.rawValue)"
                add(id: id,
                    title: "حان الآن وقت صلاة \(time.prayer.name)",
                    body: "حسب التوقيت المحلي لمدينة \(config.cityName)",
                    sound: sound,
                    trigger: dateTrigger(time.date))
            }
        }
    }

    // MARK: - الاشتراكات

    @MainActor
    func scheduleSubscription(_ sub: SubscriptionItem) {
        let id = "sub-\(sub.uid.uuidString)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let cal = Calendar.current
        var renewal = sub.nextRenewal
        for _ in 0..<3 {
            if let dayBefore = cal.date(byAdding: .day, value: -sub.remindDaysBefore, to: renewal),
               let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dayBefore),
               fire > Date() {
                let when = sub.remindDaysBefore == 0 ? "اليوم" : "بعد \(sub.remindDaysBefore) يوم"
                add(id: id, title: "تجديد اشتراك \(sub.name)",
                    body: "يتجدد اشتراك \(sub.name) \(when) بمبلغ \(Fmt.money(sub.price))",
                    sound: .default, trigger: dateTrigger(fire))
                return
            }
            renewal = cal.date(byAdding: sub.cycle == .monthly ? .month : .year, value: 1, to: renewal) ?? renewal
        }
    }

    @MainActor
    func cancelSubscription(_ sub: SubscriptionItem) {
        center.removePendingNotificationRequests(withIdentifiers: ["sub-\(sub.uid.uuidString)"])
    }

    // MARK: - تنبيه فوري (الميزانية)

    func notifyNow(id: String, title: String, body: String) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        add(id: id, title: title, body: body, sound: .default, trigger: trigger)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// إظهار الإشعار حتى لو التطبيق مفتوح
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    /// زر الغفوة في إشعار المنبه
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.actionIdentifier == Self.snoozeAction {
            let info = response.notification.request.content.userInfo
            let soundName = info["alarmSound"] as? String ?? AlarmSound.classic.rawValue
            let body = info["alarmBody"] as? String ?? "غفوة"
            let sound: UNNotificationSound = soundName == AlarmSound.system.rawValue
                ? .default : UNNotificationSound(named: UNNotificationSoundName(soundName))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5 * 60, repeats: false)
            add(id: "snooze-\(UUID().uuidString)", title: "⏰ المنبه (غفوة)", body: body, sound: sound,
                trigger: trigger, category: Self.alarmCategory, userInfo: info)
        }
        completionHandler()
    }
}

extension AlarmItem {
    /// أقرب موعد قادم للمنبه غير المتكرر
    func nextOneShotDate(from now: Date = Date()) -> Date? {
        let cal = Calendar.current
        guard let today = cal.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return nil }
        return today > now ? today : cal.date(byAdding: .day, value: 1, to: today)
    }
}
