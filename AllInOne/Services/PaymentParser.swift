import Foundation

/// قراءة مبلغ العملية واسم المحل كما يرسلها تطبيق الاختصارات
enum PaymentParser {
    /// يستخرج المبلغ من نص مثل "OMR 3.500" أو "٣٫٥٠٠ ر.ع." أو "1,234.50"
    static func amount(from text: String) -> Double? {
        var s = ""
        for ch in text {
            if let d = ch.wholeNumberValue, ch.isNumber, (0...9).contains(d) { s.append(String(d)) }
            else if ch == "٫" { s.append(".") }
            else if ch == "٬" { continue }
            else { s.append(ch) }
        }
        guard let range = s.range(of: #"[0-9][0-9.,]*"#, options: .regularExpression) else { return nil }
        var number = String(s[range])
        while let last = number.last, last == "." || last == "," { number.removeLast() }

        if number.contains("."), number.contains(",") {
            // آخر فاصلة هي العشرية
            let decimal: Character = number.lastIndex(of: ".")! > number.lastIndex(of: ",")! ? "." : ","
            number = number.filter { $0.isNumber || $0 == decimal }.replacingOccurrences(of: ",", with: ".")
        } else if number.contains(",") {
            let parts = number.split(separator: ",")
            let thousands = parts.count > 2 || parts.last?.count == 3
            number = number.replacingOccurrences(of: ",", with: thousands ? "" : ".")
        }
        guard let value = Double(number), value > 0 else { return nil }
        return value
    }

    /// تخمين الفئة من اسم المحل
    static func category(for merchant: String) -> ExpenseCategory {
        let m = merchant.lowercased()
        let words: [(ExpenseCategory, [String])] = [
            (.food, ["restaurant", "cafe", "café", "coffee", "bakery", "pizza", "burger", "grill", "kitchen", "food", "talabat",
                     "starbucks", "mcdonald", "kfc", "مطعم", "مقهى", "كافيه", "قهوة", "مخبز", "طلبات"]),
            (.transport, ["shell", "al maha", "almaha", "oman oil", "oomco", "petrol", "fuel", "taxi", "otaxi", "mwasalat",
                          "parking", "محطة", "وقود", "تاكسي", "مواصلات", "مواقف"]),
            (.bills, ["omantel", "ooredoo", "vodafone", "awasr", "nama", "electric", "water", "عمانتل", "أوريدو", "كهرباء", "نماء"]),
            (.shopping, ["lulu", "carrefour", "nesto", "hypermarket", "supermarket", "market", "mall", "store", "shop", "amazon",
                         "ikea", "zara", "pharmacy", "لولو", "كارفور", "نستو", "هايبر", "ماركت", "صيدلية", "متجر"])
        ]
        return words.first { pair in pair.1.contains { m.contains($0) } }?.0 ?? .other
    }
}
