import SwiftUI
import SwiftData

@main
struct AllInOneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let container = AppDatabase.container

    init() {
        SharedStore.registerDefaults()
        UserDefaults.standard.register(defaults: [
            AppKeys.currency: "OMR",
            AppKeys.monthlyBudget: 0.0,
            AppKeys.budgetWarnPercent: 80.0,
            AppKeys.showHijriInCalendar: true
        ])
        UserDefaults.standard.register(defaults: Adhkar.Keys.defaults)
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
