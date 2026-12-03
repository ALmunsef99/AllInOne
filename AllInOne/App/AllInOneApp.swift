import SwiftUI
import SwiftData

@main
struct AllInOneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer

    init() {
        SharedStore.registerDefaults()
        UserDefaults.standard.register(defaults: [
            AppKeys.currency: "OMR",
            AppKeys.monthlyBudget: 0.0,
            AppKeys.budgetWarnPercent: 80.0,
            AppKeys.showHijriInCalendar: true
        ])
        do {
            container = try ModelContainer(for:
                TaskItem.self, NoteItem.self, AlarmItem.self,
                ExpenseItem.self, GoalItem.self, SubscriptionItem.self)
        } catch {
            fatalError("تعذر إنشاء قاعدة البيانات: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Fmt.locale)
        }
        .modelContainer(container)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NotificationManager.shared.configure()
        return true
    }
}
