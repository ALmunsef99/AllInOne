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
    }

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
            Keys.method: PrayerMethod.ummAlQura.rawValue,
            Keys.asrMethod: AsrMethod.standard.rawValue,
            Keys.offsets: "0,0,0,0,0,0",
            Keys.prayerNotifications: true,
            Keys.prayerSound: "prayer.caf"
        ])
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
