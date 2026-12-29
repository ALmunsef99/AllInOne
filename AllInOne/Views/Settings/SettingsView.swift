import UIKit
import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @AppStorage(AppKeys.currency) private var currency = "OMR"
    @AppStorage(AppKeys.showHijriInCalendar) private var showHijri = true
    @State private var notificationStatus = "..."
    @State private var pendingCount = 0

    private struct CurrencyOption: Identifiable {
        let id: String
        let name: String
    }

    private let currencies = [
        CurrencyOption(id: "OMR", name: "ريال عماني"), CurrencyOption(id: "SAR", name: "ريال سعودي"),
        CurrencyOption(id: "AED", name: "درهم إماراتي"), CurrencyOption(id: "KWD", name: "دينار كويتي"),
        CurrencyOption(id: "BHD", name: "دينار بحريني"), CurrencyOption(id: "QAR", name: "ريال قطري"),
        CurrencyOption(id: "USD", name: "دولار أمريكي")
    ]

    var body: some View {
        Form {
            Section("عام") {
                Picker("العملة", selection: $currency) {
                    ForEach(currencies) { c in
                        Text("\(c.name) (\(c.id))").tag(c.id)
                    }
                }
                Toggle("إظهار التاريخ الهجري في التقويم", isOn: $showHijri)
                HijriOffsetStepper()
            }

            Section("الصلاة") {
                NavigationLink { PrayerSettingsView() } label: {
                    Label("الموقع وطريقة الحساب", systemImage: "moon.stars")
                }
            }

            Section {
                LabeledContent("حالة الإذن", value: notificationStatus)
                LabeledContent("إشعارات مجدولة", value: "\(Fmt.localDigits(pendingCount)) / ٦٤")
                Button("طلب إذن الإشعارات") {
                    Task {
                        await NotificationManager.shared.requestAuthorization()
                        await refreshStatus()
                    }
                }
                Button("إرسال إشعار تجريبي (بعد ٥ ثوانٍ)") {
                    let content = UNMutableNotificationContent()
                    content.title = "إشعار تجريبي"
                    content.body = "الإشعارات تعمل بشكل صحيح ✅"
                    content.sound = SoundLibrary.notificationSound(named: SharedStore.defaults.string(forKey: SharedStore.Keys.prayerSound) ?? "prayer.caf")
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
                    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test", content: content, trigger: trigger))
                }
                Button("فتح إعدادات التطبيق في الآيفون") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } header: {
                Text("الإشعارات")
            } footer: {
                Text("iOS يسمح بـ ٦٤ إشعاراً مجدولاً كحد أقصى لكل تطبيق. افتح التطبيق مرة كل بضعة أيام حتى تتجدد إشعارات الأذان.")
            }

            if AssistantConfig.isEnabled {
                Section("المساعد الذكي (اختياري)") {
                    NavigationLink { AssistantSettingsView() } label: {
                        Label("مفتاح API والنموذج", systemImage: "sparkles")
                    }
                }
            }

            Section("حول") {
                LabeledContent("الإصدار", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                Text("كل البيانات محفوظة على جهازك فقط. لا يوجد حساب ولا سيرفر. الإنترنت يُستخدم فقط لجلب أسعار العملات والذهب، وللمساعد الذكي إذا فعّلته.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("الإعدادات")
        .task { await refreshStatus() }
    }

    private func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized: notificationStatus = "مسموح ✅"
        case .denied: notificationStatus = "مرفوض ❌"
        case .notDetermined: notificationStatus = "لم يُطلب بعد"
        case .provisional, .ephemeral: notificationStatus = "مؤقت"
        @unknown default: notificationStatus = "غير معروف"
        }
        pendingCount = await UNUserNotificationCenter.current().pendingNotificationRequests().count
    }
}
