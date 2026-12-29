import SwiftData

/// قاعدة البيانات المشتركة بين واجهة التطبيق وأوامر الاختصارات
enum AppDatabase {
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for:
                TaskItem.self, NoteItem.self, AlarmItem.self,
                ExpenseItem.self, GoalItem.self, SubscriptionItem.self)
        } catch {
            fatalError("تعذر إنشاء قاعدة البيانات: \(error)")
        }
    }()
}
