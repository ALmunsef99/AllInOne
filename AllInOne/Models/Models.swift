import Foundation
import SwiftData

// MARK: - المهام

@Model
final class TaskItem {
    var uid: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var dueDate: Date?
    var hasReminder: Bool = false
    var reminderDate: Date?
    var isDone: Bool = false
    var completedAt: Date?
    var createdAt: Date = Date()

    init(title: String, notes: String = "", dueDate: Date? = nil, hasReminder: Bool = false, reminderDate: Date? = nil) {
        self.uid = UUID()
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
        self.hasReminder = hasReminder
        self.reminderDate = reminderDate
        self.createdAt = Date()
    }
}

// MARK: - الملاحظات

@Model
final class NoteItem {
    var uid: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(title: String = "", body: String = "") {
        self.uid = UUID()
        self.title = title
        self.body = body
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

// MARK: - المنبه

@Model
final class AlarmItem {
    var uid: UUID = UUID()
    var hour: Int = 6
    var minute: Int = 0
    var label: String = ""
    var isEnabled: Bool = true
    /// أيام التكرار حسب Calendar (1 = الأحد ... 7 = السبت). فارغة = مرة واحدة
    var repeatDays: [Int] = []
    var soundName: String = AlarmSound.classic.rawValue
    /// عدد التنبيهات الإضافية بعد التنبيه الأول (كل دقيقة)
    var followUps: Int = 2
    /// موعد التنبيه القادم للمنبه غير المتكرر (يُستخدم لإطفائه تلقائياً بعد أن يرن)
    var scheduledFire: Date?

    init(hour: Int, minute: Int, label: String = "", repeatDays: [Int] = [], soundName: String = AlarmSound.classic.rawValue, followUps: Int = 2) {
        self.uid = UUID()
        self.hour = hour
        self.minute = minute
        self.label = label
        self.repeatDays = repeatDays
        self.soundName = soundName
        self.followUps = followUps
    }
}

enum AlarmSound: String, CaseIterable, Identifiable {
    case classic = "alarm_classic.caf"
    case soft = "alarm_soft.caf"
    case system = "default"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return "كلاسيكي (رنين متقطع)"
        case .soft: return "هادئ (نغمة متصاعدة)"
        case .system: return "صوت النظام الافتراضي"
        }
    }
}

// MARK: - المصاريف

enum ExpenseCategory: String, CaseIterable, Identifiable {
    case food, transport, bills, shopping, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .food: return "أكل"
        case .transport: return "مواصلات"
        case .bills: return "فواتير"
        case .shopping: return "تسوق"
        case .other: return "أخرى"
        }
    }
    var symbol: String {
        switch self {
        case .food: return "fork.knife"
        case .transport: return "car.fill"
        case .bills: return "doc.text.fill"
        case .shopping: return "bag.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }
}

@Model
final class ExpenseItem {
    var uid: UUID = UUID()
    var amount: Double = 0
    var categoryRaw: String = ExpenseCategory.other.rawValue
    var date: Date = Date()
    var note: String = ""

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    init(amount: Double, category: ExpenseCategory, date: Date = Date(), note: String = "") {
        self.uid = UUID()
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.date = date
        self.note = note
    }
}

// MARK: - الأهداف السنوية

@Model
final class GoalItem {
    var uid: UUID = UUID()
    var title: String = ""
    var details: String = ""
    var year: Int = 2026
    var targetDate: Date = Date()
    /// من 0 إلى 100
    var progress: Double = 0
    var createdAt: Date = Date()

    init(title: String, details: String = "", year: Int, targetDate: Date, progress: Double = 0) {
        self.uid = UUID()
        self.title = title
        self.details = details
        self.year = year
        self.targetDate = targetDate
        self.progress = progress
        self.createdAt = Date()
    }
}

// MARK: - الاشتراكات

enum BillingCycle: String, CaseIterable, Identifiable {
    case monthly, yearly
    var id: String { rawValue }
    var title: String { self == .monthly ? "شهري" : "سنوي" }
}

@Model
final class SubscriptionItem {
    var uid: UUID = UUID()
    var name: String = ""
    var price: Double = 0
    var cycleRaw: String = BillingCycle.monthly.rawValue
    /// تاريخ التجديد كما أدخله المستخدم (يُحسب التجديد القادم تلقائياً)
    var renewalDate: Date = Date()
    var remindDaysBefore: Int = 2
    var notes: String = ""

    var cycle: BillingCycle {
        get { BillingCycle(rawValue: cycleRaw) ?? .monthly }
        set { cycleRaw = newValue.rawValue }
    }

    var monthlyCost: Double { cycle == .monthly ? price : price / 12 }
    var yearlyCost: Double { cycle == .monthly ? price * 12 : price }

    /// أقرب تاريخ تجديد اليوم أو بعده
    var nextRenewal: Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var date = renewalDate
        var guardCount = 0
        while cal.startOfDay(for: date) < today && guardCount < 600 {
            date = cal.date(byAdding: cycle == .monthly ? .month : .year, value: 1, to: date) ?? date
            guardCount += 1
        }
        return date
    }

    init(name: String, price: Double, cycle: BillingCycle, renewalDate: Date, remindDaysBefore: Int = 2, notes: String = "") {
        self.uid = UUID()
        self.name = name
        self.price = price
        self.cycleRaw = cycle.rawValue
        self.renewalDate = renewalDate
        self.remindDaysBefore = remindDaysBefore
        self.notes = notes
    }
}
