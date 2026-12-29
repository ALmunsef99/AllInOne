import Foundation

/// أحكام الحساب التي تختلف بين المذاهب
struct ZakatRules: Codable, Equatable {
    /// النصاب على الفضة (وإلا على الذهب)
    var useSilverNisab = false
    var goldNisabGrams = 85.0
    var silverNisabGrams = 595.0
    /// زكاة الذهب والفضة الملبوسة
    var includeWornJewelry = true
    /// خصم الديون الحالّة التي عليك
    var deductDebts = true
    /// 2.5% للسنة الهجرية، 2.577% للسنة الميلادية
    var solarYear = false

    var rate: Double { solarYear ? 0.02577 : 0.025 }
}

enum Madhhab: String, CaseIterable, Identifiable, Codable {
    case ibadi, hanafi, maliki, shafii, hanbali, custom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ibadi: return "الإباضي"
        case .hanafi: return "الحنفي"
        case .maliki: return "المالكي"
        case .shafii: return "الشافعي"
        case .hanbali: return "الحنبلي"
        case .custom: return "مخصص"
        }
    }

    /// الأحكام الافتراضية (nil للمخصص: تبقى اختيارات المستخدم)
    var rules: ZakatRules? {
        switch self {
        case .ibadi: return ZakatRules()
        case .hanafi: return ZakatRules(useSilverNisab: true)
        case .maliki: return ZakatRules(includeWornJewelry: false)
        case .shafii: return ZakatRules(includeWornJewelry: false, deductDebts: false)
        case .hanbali: return ZakatRules(includeWornJewelry: false)
        case .custom: return nil
        }
    }

    var note: String {
        switch self {
        case .ibadi: return "الحلي الملبوس فيه زكاة إذا بلغ النصاب، ويُخصم الدين الحالّ فقط (المستحق الآن)."
        case .hanafi: return "الحلي الملبوس فيه زكاة، ويُخصم الدين. النصاب هنا على الفضة لأنه الأنفع للفقراء، ويمكنك تغييره للذهب."
        case .maliki: return "الحلي المباح الملبوس لا زكاة فيه. ويُخصم الدين إذا لم يكن عندك أموال ثانية تسدده منها."
        case .shafii: return "الحلي المباح الملبوس لا زكاة فيه، والدين لا يمنع الزكاة فلا يُخصم."
        case .hanbali: return "الحلي المباح الملبوس لا زكاة فيه، ويُخصم الدين."
        case .custom: return "أنت تحدد الأحكام بنفسك من الأسفل."
        }
    }
}

struct ZakatInput: Codable, Equatable {
    var cash = 0.0
    var trade = 0.0
    var investments = 0.0
    var receivables = 0.0
    var debts = 0.0
    // الذهب بالجرام حسب العيار
    var gold24 = 0.0, gold22 = 0.0, gold21 = 0.0, gold18 = 0.0
    var silver = 0.0
    /// من الذهب والفضة أعلاه: هل هو حلي للبس؟
    var isWorn = false
    var goldPrice = 0.0      // سعر جرام الذهب الخالص
    var silverPrice = 0.0

    var pureGold: Double { gold24 + (gold22 * 22 + gold21 * 21 + gold18 * 18) / 24 }
}

struct ZakatResult: Equatable {
    var metals: Double
    var total: Double
    var nisab: Double
    var due: Double
    var reached: Bool { nisab > 0 && total >= nisab }
}

enum ZakatEngine {
    static func calculate(_ i: ZakatInput, rules: ZakatRules) -> ZakatResult {
        let metals = i.isWorn && !rules.includeWornJewelry ? 0 : i.pureGold * i.goldPrice + i.silver * i.silverPrice
        let assets = i.cash + i.trade + i.investments + i.receivables + metals
        let total = max(0, assets - (rules.deductDebts ? i.debts : 0))
        let nisab = rules.useSilverNisab ? rules.silverNisabGrams * i.silverPrice : rules.goldNisabGrams * i.goldPrice
        let reached = nisab > 0 && total >= nisab
        return ZakatResult(metals: metals, total: total, nisab: nisab, due: reached ? total * rules.rate : 0)
    }
}
