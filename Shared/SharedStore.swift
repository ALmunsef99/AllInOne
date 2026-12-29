import Foundation

/// تخزين مشترك بين التطبيق والويدجت عبر App Group.
/// ملاحظة: SideStore يعيد تسمية الـ App Group عند التوقيع (يضيف معرف الفريق)،
/// ويكتب الاسم الجديد في مفتاح ALTAppGroups داخل Info.plist، لذلك نقرأه أولاً.
enum SharedStore {
    static let defaultGroupID = "group.com.myapps.allinone"

    static var groupID: String {
        if let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = groups.first {
            return first
        }
        return defaultGroupID
    }

    /// يرجع UserDefaults المشتركة، وإذا لم تتوفر (مثلاً بدون توقيع) يرجع الافتراضية.
    static let defaults: UserDefaults = {
        if let shared = UserDefaults(suiteName: groupID) {
            return shared
        }
        return .standard
    }()

    enum Keys {
        static let latitude = "prayer.latitude"
        static let longitude = "prayer.longitude"
        static let cityName = "prayer.cityName"
        static let method = "prayer.method"
        static let asrMethod = "prayer.asrMethod"
        static let offsets = "prayer.offsets"          // نص مثل "0,0,0,0,0,0"
        static let prayerNotifications = "prayer.notificationsEnabled"
        static let widgetTasks = "widget.todayTasks"
        static let prayerSound = "prayer.sound"
        static let preAdhanMinutes = "prayer.preAdhanMinutes"   // 0 = بدون
        static let preIqamaMinutes = "prayer.preIqamaMinutes"
        static let prePrayerSound = "prayer.preSound"
        static let hijriOffset = "calendar.hijriOffset"         // أيام زيادة أو نقص
        static let mosqueName = "prayer.mosqueName"
        static let iqamaMinutes = "prayer.iqamaMinutes"   // "20,0,20,30,10,20"
        static let iqamaFixed = "prayer.iqamaFixed"       // ",,13:15,,,"
        static let rayyanMigrated = "prayer.rayyanTimetableMigrated"
        static let widgetExpenses = "widget.expenses"
        static let widgetMonthTasks = "widget.monthTasks"
    }

    /// الإقامة الافتراضية بعد الأذان: فجر، (شروق)، ظهر، عصر، مغرب، عشاء
    static let defaultIqamaMinutes = [20, 0, 20, 30, 10, 20]

    /// تسجيل القيم الافتراضية مرة واحدة فقط.
    /// (تسجيلها في كل قراءة كان يسبب حلقة إعادة رسم لا نهائية تجمّد الواجهة)
    static func registerDefaults() {
        _ = registerOnce
    }

    private static let registerOnce: Void = {
        defaults.register(defaults: [
            Keys.latitude: 23.5880,
            Keys.longitude: 58.3829,
            Keys.cityName: "مسقط",
            Keys.method: PrayerMethod.rayyan.rawValue,
            Keys.asrMethod: AsrMethod.standard.rawValue,
            Keys.offsets: "0,0,0,0,0,0",
            Keys.prayerNotifications: true,
            Keys.prayerSound: "prayer.caf",
            Keys.mosqueName: "جامع الريان",
            Keys.iqamaMinutes: defaultIqamaMinutes.map(String.init).joined(separator: ","),
            Keys.iqamaFixed: ",,,,,"
        ])
        // مرة واحدة: حذف إعدادات الحساب القديمة المحفوظة حتى تُعتمد مواقيت جامع الريان
        if !defaults.bool(forKey: Keys.rayyanMigrated) {
            for key in [Keys.method, Keys.offsets, Keys.mosqueName, Keys.iqamaMinutes, Keys.iqamaFixed] {
                defaults.removeObject(forKey: key)
            }
            defaults.set(true, forKey: Keys.rayyanMigrated)
        }
    }()
}

/// مهمة مختصرة تُعرض في الويدجت.
struct WidgetTask: Codable, Hashable {
    var title: String
    var time: Date?
    var isDone: Bool
}

enum WidgetTaskStore {
    static func save(_ tasks: [WidgetTask]) {
        if let data = try? JSONEncoder().encode(tasks) {
            SharedStore.defaults.set(data, forKey: SharedStore.Keys.widgetTasks)
        }
    }

    static func load() -> [WidgetTask] {
        guard let data = SharedStore.defaults.data(forKey: SharedStore.Keys.widgetTasks),
              let tasks = try? JSONDecoder().decode([WidgetTask].self, from: data) else { return [] }
        return tasks
    }
}

/// ملخص المصاريف للويدجت (النصوص منسقة مسبقاً من التطبيق بعملة المستخدم)
struct WidgetExpenses: Codable, Hashable {
    struct Category: Codable, Hashable {
        var name: String
        var symbol: String
        var amountText: String
        var share: Double      // 0...1 من مجموع الشهر
        var colorIndex: Int
    }
    var todayText: String
    var monthText: String
    var budgetText: String?
    var budgetRatio: Double?   // نسبة المصروف من الميزانية
    var categories: [Category]
    var month: Date

    static let empty = WidgetExpenses(todayText: "0", monthText: "0", budgetText: nil, budgetRatio: nil, categories: [], month: Date())
}

/// عدد المهام لكل يوم في الشهر الحالي والقادم (لويدجت التقويم)
struct WidgetMonthTasks: Codable, Hashable {
    /// المفتاح "yyyy-MM-dd"
    var counts: [String: Int]

    static func key(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

enum WidgetDataStore {
    static func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { SharedStore.defaults.set(data, forKey: key) }
    }

    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = SharedStore.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
