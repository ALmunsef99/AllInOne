import AppIntents
import Foundation
import SwiftData

/// أمر يظهر في تطبيق الاختصارات. أتمتة المحفظة ترسل له مبلغ عملية Apple Pay واسم المحل
struct LogPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "تسجيل مصروف"
    static let description = IntentDescription("يضيف مصروفاً في تطبيق كل شي بالمبلغ واسم المحل.")
    static let openAppWhenRun = false

    @Parameter(title: "المبلغ")
    var amount: String

    @Parameter(title: "المحل")
    var merchant: String?

    static var parameterSummary: some ParameterSummary {
        Summary("سجّل مصروف \(\.$amount) من \(\.$merchant)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        SharedStore.registerDefaults()
        guard let value = PaymentParser.amount(from: amount) else { throw PaymentIntentError.noAmount }
        let context = AppDatabase.container.mainContext
        let shop = (merchant ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let all = (try? context.fetch(FetchDescriptor<ExpenseItem>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []

        // نفس فئة آخر عملية من هذا المحل (إذا عدّلتها مرة، نتذكرها)، وإلا نخمّن من الاسم
        let known = shop.isEmpty ? nil : all.first { $0.note.hasPrefix(shop) }?.category
        let category = known ?? PaymentParser.category(for: shop)

        // عملية بعملة أجنبية: نحفظ النص الأصلي في الملاحظة حتى تنتبه لها
        var note = shop
        let currency = UserDefaults.standard.string(forKey: AppKeys.currency) ?? "OMR"
        if let range = amount.range(of: "[A-Z]{3}", options: .regularExpression), String(amount[range]) != currency {
            note += " (\(amount))"
        }

        context.insert(ExpenseItem(amount: value, category: category, note: note))
        try context.save()
        BudgetMonitor.check(context: context)
        AppSync.updateExpensesWidget(expenses: (try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? [])
        NotificationManager.shared.notifyNow(
            id: "payment-\(UUID().uuidString)", title: "سجّلت \(Fmt.money(value)) في المصاريف",
            body: shop.isEmpty ? category.title : "\(shop) • \(category.title)")
        return .result()
    }
}

enum PaymentIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noAmount
    var localizedStringResource: LocalizedStringResource { "ما وصل مبلغ العملية، فلم يُسجَّل مصروف." }
}
