import Foundation
import SwiftData
import WidgetKit

/// مزامنة البيانات مع الويدجت وإعادة جدولة الإشعارات عند فتح التطبيق
@MainActor
enum AppSync {
    /// يكتب مهام اليوم في التخزين المشترك ويحدّث الويدجت
    static func updateWidget(tasks: [TaskItem]) {
        let today = Date()
        let todays = tasks
            .filter { task in
                guard let due = task.dueDate else { return false }
                return due.isSameDay(today) || (!task.isDone && due < today.startOfDay)
            }
            .sorted { ($0.isDone ? 1 : 0, $0.dueDate ?? .distantFuture) < ($1.isDone ? 1 : 0, $1.dueDate ?? .distantFuture) }
            .prefix(8)
            .map { WidgetTask(title: $0.title, time: $0.dueDate, isDone: $0.isDone) }
        WidgetTaskStore.save(Array(todays))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// يعيد جدولة كل شيء (يُستدعى عند فتح التطبيق)
    static func refreshAll(context: ModelContext) async {
        let config = PrayerConfig.load()
        let enabled = SharedStore.defaults.bool(forKey: SharedStore.Keys.prayerNotifications)
        await NotificationManager.shared.schedulePrayers(config: config, enabled: enabled)

        if let subs = try? context.fetch(FetchDescriptor<SubscriptionItem>()) {
            subs.forEach { NotificationManager.shared.scheduleSubscription($0) }
        }
        if let alarms = try? context.fetch(FetchDescriptor<AlarmItem>()) {
            for alarm in alarms where alarm.repeatDays.isEmpty && alarm.isEnabled {
                // المنبه غير المتكرر الذي رنّ سابقاً يتم إطفاؤه
                if let fire = alarm.scheduledFire, fire.addingTimeInterval(Double(alarm.followUps * 60)) < Date() {
                    alarm.isEnabled = false
                }
            }
        }
        if let tasks = try? context.fetch(FetchDescriptor<TaskItem>()) {
            updateWidget(tasks: tasks)
        }
    }
}
