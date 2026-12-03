import Foundation
import Security

// ============================================================
//  المساعد الذكي — قسم اختياري ومعزول بالكامل
// ============================================================
//  • يحتاج مفتاح API من Anthropic (Claude) تحصل عليه من:
//    https://platform.claude.com  ← API Keys
//  • المفتاح يُدخل من داخل التطبيق (الإعدادات ← المساعد الذكي) ويُحفظ
//    في Keychain الآيفون فقط. لا تكتب أي مفتاح داخل الكود أبداً،
//    خصوصاً أن الـ repo عام (public).
//  • لتعطيل المساعد كلياً في النسخة الأولى: غيّر isEnabled إلى false.
//    باقي التطبيق لا يعتمد على هذا المجلد بأي شكل.
//  • لحذفه نهائياً: احذف مجلد AllInOne/Assistant، ثم احذف سطر
//    "المساعد الذكي" من MoreView في RootView.swift وسطر الرابط في SettingsView.swift.
// ============================================================

enum AssistantConfig {
    /// مفتاح التشغيل/الإيقاف للمساعد
    static let isEnabled = true

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2023-06-01"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    /// النماذج المتاحة للاختيار (الافتراضي الأول)
    struct ModelOption: Identifiable {
        let id: String
        let title: String
    }

    static let models: [ModelOption] = [
        ModelOption(id: "claude-opus-5-5", title: "Claude Opus 5.5 (الأذكى)"),
        ModelOption(id: "claude-sonnet-5-5", title: "Claude Sonnet 5.5 (متوازن)"),
        ModelOption(id: "claude-haiku-5-5", title: "Claude Haiku 5.5 (الأسرع والأرخص)")
    ]
    static let defaultModel = "claude-opus-5-5"
    static let modelKey = "assistant.model"
    static let historyKey = "assistant.history"

    static var selectedModel: String {
        UserDefaults.standard.string(forKey: modelKey) ?? defaultModel
    }

    static let systemPrompt = """
    أنت مساعد شخصي ودود داخل تطبيق "كل شي" على الآيفون. أجب باللغة العربية دائماً \
    إلا إذا كتب المستخدم بلغة أخرى. كن مختصراً وعملياً ومنظماً. \
    المستخدم يعيش في سلطنة عمان والعملة الافتراضية هي الريال العماني.
    """
}

/// حفظ مفتاح الـ API بشكل آمن في Keychain
enum KeychainHelper {
    private static let service = "com.myapps.allinone.assistant"
    private static let account = "anthropic-api-key"

    static func save(_ value: String) {
        delete()
        guard let data = value.data(using: .utf8), !value.isEmpty else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    static var hasKey: Bool { !(load() ?? "").isEmpty }
}
