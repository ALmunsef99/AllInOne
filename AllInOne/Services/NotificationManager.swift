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
    /// كل نوع تنبيه مسبق يقلل أيام الأذان المجدولة بيوم، حتى نبقى ضمن حد iOS (٦٤ إشعاراً)
    static var prayerDaysToSchedule: Int {
        let store = SharedStore.defaults
        return 6 - (store.integer(forKey: SharedStore.Keys.preAdhanMinutes) > 0 ? 1 : 0)
                 - (store.integer(forKey: SharedStore.Keys.preIqamaMinutes) > 0 ? 1 : 0)
    }
    static let preAlertDaysToSchedule = 2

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
        cancelTask(task)
        guard task.hasReminder, !task.isDone, let base = task.baseDate, let recurrence = task.recurrence else { return }
        let sound = SoundLibrary.notificationSound(named: task.soundName)
        let alerts = ReminderPlanner.plan(base: base, recurrence: recurrence, leads: task.alertLeads, now: Date())
        for (index, alert) in alerts.enumerated() {
            let title = alert.lead > 0
                ? "تذكير: باقي \(AlertLead.duration(alert.lead, digits: Fmt.localDigits))"
                : "تذكير بمهمة"
            let trigger: UNNotificationTrigger
            switch alert.when {
            case .once(let date): trigger = dateTrigger(date)
            case .repeating(let components): trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            }
            add(id: "task-\(task.uid.uuidString)-\(index)", title: title,
                body: "\(task.title) • \(Fmt.time(alert.occurrence))", sound: sound, trigger: trigger)
        }
    }

    @MainActor
    func cancelTask(_ task: TaskItem) {
        let id = "task-\(task.uid.uuidString)"
        center.removePendingNotificationRequests(
            withIdentifiers: [id] + (0..<ReminderPlanner.maxAlerts).map { "\(id)-\($0)" })
    }

    // MARK: - المنبه

    @MainActor
    func scheduleAlarm(_ alarm: AlarmItem) async {
        let prefix = "alarm-\(alarm.uid.uuidString)"
        await removePending(prefix: prefix)
        guard alarm.isEnabled else { return }

        let sound = SoundLibrary.notificationSound(named: alarm.soundName)
        let title = "⏰ المنبه"
        let body = alarm.label.isEmpty ? String(format: "%02d:%02d", alarm.hour, alarm.minute) : alarm.label
        let info: [AnyHashable: Any] = ["alarmSound": alarm.soundName, "alarmBody": body]
        let count = max(0, min(alarm.followUps, 4))
        let pre = alarm.preAlertMinutes
        let preSound = SoundLibrary.notificationSound(named: alarm.preSoundName)
        let preTitle = "المنبه بعد \(AlertLead.duration(pre, digits: Fmt.localDigits))"

        if alarm.repeatDays.isEmpty {
            guard let fire = alarm.scheduledFire, fire > Date() else { return }
            let preFire = fire.addingTimeInterval(Double(-pre * 60))
            if pre > 0, preFire > Date() {
                add(id: "\(prefix)-once-pre", title: preTitle, body: body, sound: preSound, trigger: dateTrigger(preFire))
            }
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
                if pre > 0 {
                    var total = alarm.hour * 60 + alarm.minute - pre
                    var weekday = day
                    if total < 0 { total += 24 * 60; weekday = (weekday + 5) % 7 + 1 }
                    var comps = DateComponents()
                    if !everyDay { comps.weekday = weekday }
                    comps.hour = total / 60
                    comps.minute = total % 60
                    add(id: "\(prefix)-d\(day)-pre", title: preTitle, body: body, sound: preSound,
                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
                }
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
        let store = SharedStore.defaults
        let sound = SoundLibrary.notificationSound(named: store.string(forKey: SharedStore.Keys.prayerSound) ?? "prayer.caf")

        // التنبيهات المسبقة (قبل الأذان / قبل الإقامة) ليومين فقط، حتى لا تأخذ حصة بقية الإشعارات
        let preAdhan = store.integer(forKey: SharedStore.Keys.preAdhanMinutes)
        let preIqama = store.integer(forKey: SharedStore.Keys.preIqamaMinutes)
        let preSound = SoundLibrary.notificationSound(named: store.string(forKey: SharedStore.Keys.prePrayerSound) ?? "reminder_chime.caf")
        for offset in 0..<Self.preAlertDaysToSchedule where preAdhan > 0 || preIqama > 0 {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            for time in calc.times(for: day) where time.prayer.isPrayer {
                let stamp = Int(time.date.timeIntervalSince1970)
                let beforeAdhan = time.date.addingTimeInterval(Double(-preAdhan * 60))
                if preAdhan > 0, beforeAdhan > now {
                    add(id: "prayer-preadhan-\(stamp)",
                        title: "باقي \(AlertLead.duration(preAdhan, digits: Fmt.localDigits)) على أذان \(time.prayer.name)",
                        body: "الأذان \(Fmt.time(time.date))", sound: preSound, trigger: dateTrigger(beforeAdhan))
                }
                if preIqama > 0, let iqama = time.iqama {
                    let beforeIqama = iqama.addingTimeInterval(Double(-preIqama * 60))
                    if beforeIqama > now, beforeIqama > time.date {
                        add(id: "prayer-preiqama-\(stamp)",
                            title: "باقي \(AlertLead.duration(preIqama, digits: Fmt.localDigits)) على إقامة \(time.prayer.name)",
                            body: "الإقامة \(Fmt.time(iqama))", sound: preSound, trigger: dateTrigger(beforeIqama))
                    }
                }
            }
        }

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

    // MARK: - الأذكار

    /// ذكر عشوائي بوقت عشوائي لكل يوم من الأسبوع. متكرر أسبوعياً حتى يستمر لو ما انفتح التطبيق
    func scheduleAdhkar() {
        let maxPerDay = 3
        center.removePendingNotificationRequests(withIdentifiers: (1...7).flatMap { day in
            (0..<maxPerDay).map { "dhikr-\(day)-\($0)" }
        })
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: Adhkar.Keys.enabled) else { return }
        let count = min(max(defaults.integer(forKey: Adhkar.Keys.perDay), 1), maxPerDay)
        let from = defaults.integer(forKey: Adhkar.Keys.fromHour) * 60
        let to = max(defaults.integer(forKey: Adhkar.Keys.toHour) * 60, from + 60)
        let part = (to - from) / count
        let sound = SoundLibrary.notificationSound(named: defaults.string(forKey: Adhkar.Keys.sound) ?? SoundLibrary.systemDefault)
        let picks = Adhkar.all.shuffled()
        for day in 1...7 {
            for index in 0..<count {
                let dhikr = picks[((day - 1) * count + index) % picks.count]
                let minute = from + part * index + Int.random(in: 0..<part)
                let comps = DateComponents(hour: minute / 60, minute: minute % 60, weekday: day)
                add(id: "dhikr-\(day)-\(index)", title: "ذكر", body: dhikr.text, sound: sound,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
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
               let fire = cal.date(bySettingHour: sub.remindMinuteOfDay / 60, minute: sub.remindMinuteOfDay % 60, second: 0, of: dayBefore),
               fire > Date() {
                let when = sub.remindDaysBefore == 0 ? "اليوم" : "بعد \(AlertLead.duration(sub.remindDaysBefore * 1440, digits: Fmt.localDigits))"
                add(id: id, title: "تجديد اشتراك \(sub.name)",
                    body: "يتجدد اشتراك \(sub.name) \(when) بمبلغ \(Fmt.money(sub.price))",
                    sound: SoundLibrary.notificationSound(named: sub.soundName), trigger: dateTrigger(fire))
                return
            }
            renewal = cal.date(byAdding: sub.cycle == .monthly ? .month : .year, value: 1, to: renewal) ?? renewal
        }
    }

    @MainActor
    func cancelSubscription(_ sub: SubscriptionItem) {
        center.removePendingNotificationRequests(withIdentifiers: ["sub-\(sub.uid.uuidString)"])
    }

    // MARK: - تنبيه فوري (الميزانية وتسجيل المصاريف)

    func notifyNow(id: String, title: String, body: String) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let sound = UserDefaults.standard.string(forKey: AppKeys.expenseSound) ?? SoundLibrary.systemDefault
        add(id: id, title: title, body: body, sound: SoundLibrary.notificationSound(named: sound), trigger: trigger)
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
            let soundName = info["alarmSound"] as? String ?? "alarm_classic.caf"
            let body = info["alarmBody"] as? String ?? "غفوة"
            let sound = SoundLibrary.notificationSound(named: soundName)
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
