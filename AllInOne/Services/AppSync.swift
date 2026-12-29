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

        // عدد المهام لكل يوم (الشهر الماضي إلى بعد شهرين) لويدجت التقويم
        let cal = Calendar.current
        let from = cal.date(byAdding: .month, value: -1, to: today) ?? today
        let to = cal.date(byAdding: .month, value: 2, to: today) ?? today
        var counts: [String: Int] = [:]
        for task in tasks where !task.isDone {
            guard let due = task.dueDate else { continue }
            if due >= from, due <= to { counts[WidgetMonthTasks.key(due), default: 0] += 1 }
            guard task.repeatRule != .none, let recurrence = task.recurrence else { continue }
            var cursor = max(due, from)
            while let next = recurrence.next(after: cursor), next <= to {
                counts[WidgetMonthTasks.key(next), default: 0] += 1
                cursor = next
            }
        }
        WidgetDataStore.save(WidgetMonthTasks(counts: counts), key: SharedStore.Keys.widgetMonthTasks)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// يكتب ملخص مصاريف الشهر للويدجت
    static func updateExpensesWidget(expenses: [ExpenseItem]) {
        let cal = Calendar.current
        let now = Date()
        let month = expenses.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }
        let monthTotal = month.reduce(0) { $0 + $1.amount }
        let todayTotal = month.filter { cal.isDateInToday($0.date) }.reduce(0) { $0 + $1.amount }
        let budget = UserDefaults.standard.double(forKey: AppKeys.monthlyBudget)

        let categories = ExpenseCategory.allCases.enumerated().compactMap { index, cat -> WidgetExpenses.Category? in
            let total = month.filter { $0.category == cat }.reduce(0) { $0 + $1.amount }
            guard total > 0 else { return nil }
            return WidgetExpenses.Category(name: cat.title, symbol: cat.symbol, amountText: Fmt.money(total),
                                           share: monthTotal > 0 ? total / monthTotal : 0, colorIndex: index)
        }.sorted { $0.share > $1.share }

        let summary = WidgetExpenses(
            todayText: Fmt.money(todayTotal),
            monthText: Fmt.money(monthTotal),
            budgetText: budget > 0 ? Fmt.money(budget) : nil,
            budgetRatio: budget > 0 ? monthTotal / budget : nil,
            categories: categories,
            month: now
        )
        WidgetDataStore.save(summary, key: SharedStore.Keys.widgetExpenses)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// يعيد جدولة كل شيء (يُستدعى عند فتح التطبيق)
    static func refreshAll(context: ModelContext) async {
        let config = PrayerConfig.load()
        let enabled = SharedStore.defaults.bool(forKey: SharedStore.Keys.prayerNotifications)
        await NotificationManager.shared.schedulePrayers(config: config, enabled: enabled)
        NotificationManager.shared.scheduleAdhkar()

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
            // تجديد مواعيد المهام المتكررة
            for task in tasks where task.repeatRule != .none && !task.isDone {
                NotificationManager.shared.scheduleTask(task)
            }
            updateWidget(tasks: tasks)
        }
        if let expenses = try? context.fetch(FetchDescriptor<ExpenseItem>()) {
            updateExpensesWidget(expenses: expenses)
        }
    }
}
