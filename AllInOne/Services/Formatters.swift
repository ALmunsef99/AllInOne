import Foundation

/// تنسيقات موحدة للأرقام والتواريخ بالعربية
enum Fmt {
    static let locale = Locale(identifier: "ar_OM")

    static var currencyCode: String {
        UserDefaults.standard.string(forKey: AppKeys.currency) ?? "OMR"
    }

    static func money(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = currencyCode
        f.maximumFractionDigits = currencyCode == "OMR" || currencyCode == "KWD" || currencyCode == "BHD" ? 3 : 2
        f.minimumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    static func number(_ value: Double, maxFraction: Int = 2) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = maxFraction
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func percent(_ value: Double) -> String {
        "\(number(value, maxFraction: 0))٪"
    }

    private static func formatter(_ template: String, calendar: Calendar.Identifier = .gregorian) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = Calendar(identifier: calendar)
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    static func time(_ date: Date) -> String { formatter("jmm").string(from: date) }
    static func dayMonth(_ date: Date) -> String { formatter("EEEEdMMMM").string(from: date) }
    static func fullDate(_ date: Date) -> String { formatter("EEEEdMMMMyyyy").string(from: date) }
    static func shortDate(_ date: Date) -> String { formatter("dMMMyyyy").string(from: date) }
    static func monthYear(_ date: Date) -> String { formatter("MMMMyyyy").string(from: date) }
    static func dateTime(_ date: Date) -> String { formatter("dMMMjmm").string(from: date) }

    static func hijri(_ date: Date) -> String { formatter("EEEEdMMMMyyyy", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }
    static func hijriShort(_ date: Date) -> String { formatter("dMMMM", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }
    static func hijriMonthYear(_ date: Date) -> String { formatter("MMMMyyyy", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }

    static func hijriDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.dateFormat = "d"
        return f.string(from: HijriDate.adjusted(date))
    }

    /// أيام الأسبوع المختارة بدءاً من السبت
    static func weekdays(_ days: Set<Int>) -> String {
        let names = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
        if days.count == 7 { return "كل يوم" }
        return [7, 1, 2, 3, 4, 5, 6].filter(days.contains).map { names[$0 - 1] }.joined(separator: "، ")
    }

    static func localDigits(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}

/// مفاتيح الإعدادات العامة (غير المشتركة مع الويدجت)
enum AppKeys {
    static let currency = "app.currency"
    static let monthlyBudget = "expenses.monthlyBudget"
    static let budgetWarnPercent = "expenses.budgetWarnPercent"
    static let lastBudgetAlert = "expenses.lastBudgetAlert"
    static let expenseSound = "expenses.alertSound"
    static let showHijriInCalendar = "calendar.showHijri"
    static let didOnboard = "app.didOnboard"
}

extension Calendar {
    /// تقويم ميلادي يبدأ أسبوعه يوم السبت (الشائع في التقويمات العربية)
    static var app: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Fmt.locale
        cal.firstWeekday = 7
        return cal
    }
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func isSameDay(_ other: Date) -> Bool { Calendar.current.isDate(self, inSameDayAs: other) }
}
