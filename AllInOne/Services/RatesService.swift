import Foundation

/// أسعار الصرف مقابل الدولار، مع الذهب (xau) والفضة (xag) بالأونصة
struct RatesTable: Codable, Equatable {
    var date: String
    var usd: [String: Double]

    /// عملات مربوطة بالدولار بسعر رسمي ثابت، تعمل بدون إنترنت من أول مرة
    static let pegged = RatesTable(date: "", usd: [
        "usd": 1, "omr": 0.3845, "aed": 3.6725, "sar": 3.75, "qar": 3.64, "bhd": 0.376
    ])

    func convert(_ amount: Double, from: String, to: String) -> Double? {
        guard let a = usd[from.lowercased()], let b = usd[to.lowercased()], a > 0 else { return nil }
        return amount / a * b
    }

    /// سعر الجرام من معدن بعملة معينة
    func gramPrice(_ metal: String, currency: String) -> Double? {
        convert(1, from: metal, to: currency).map { $0 / 31.1034768 }
    }
}

struct CurrencyInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let flag: String

    static let all: [CurrencyInfo] = [
        .init(id: "OMR", name: "ريال عماني", flag: "🇴🇲"), .init(id: "AED", name: "درهم إماراتي", flag: "🇦🇪"),
        .init(id: "SAR", name: "ريال سعودي", flag: "🇸🇦"), .init(id: "QAR", name: "ريال قطري", flag: "🇶🇦"),
        .init(id: "BHD", name: "دينار بحريني", flag: "🇧🇭"), .init(id: "KWD", name: "دينار كويتي", flag: "🇰🇼"),
        .init(id: "USD", name: "دولار أمريكي", flag: "🇺🇸"), .init(id: "EUR", name: "يورو", flag: "🇪🇺"),
        .init(id: "GBP", name: "جنيه إسترليني", flag: "🇬🇧"), .init(id: "INR", name: "روبية هندية", flag: "🇮🇳"),
        .init(id: "PKR", name: "روبية باكستانية", flag: "🇵🇰"), .init(id: "BDT", name: "تاكا بنغلاديشي", flag: "🇧🇩"),
        .init(id: "EGP", name: "جنيه مصري", flag: "🇪🇬"), .init(id: "JOD", name: "دينار أردني", flag: "🇯🇴"),
        .init(id: "TRY", name: "ليرة تركية", flag: "🇹🇷"), .init(id: "THB", name: "بات تايلندي", flag: "🇹🇭"),
        .init(id: "MYR", name: "رينغيت ماليزي", flag: "🇲🇾"), .init(id: "PHP", name: "بيزو فلبيني", flag: "🇵🇭"),
        .init(id: "CNY", name: "يوان صيني", flag: "🇨🇳"), .init(id: "JPY", name: "ين ياباني", flag: "🇯🇵"),
        .init(id: "CHF", name: "فرنك سويسري", flag: "🇨🇭"), .init(id: "CAD", name: "دولار كندي", flag: "🇨🇦"),
        .init(id: "AUD", name: "دولار أسترالي", flag: "🇦🇺")
    ]
}

/// يجلب الأسعار من مصدر مجاني عام (بدون حساب وبدون إرسال أي بيانات) ويحفظ آخر نسخة للعمل بدون إنترنت
@MainActor
final class RatesService: ObservableObject {
    static let shared = RatesService()

    @Published private(set) var table: RatesTable
    @Published private(set) var isLoading = false
    @Published private(set) var failed = false

    private static let storeKey = "rates.table"
    private static let fetchedKey = "rates.fetchedAt"
    private static let sources = [
        "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json",
        "https://latest.currency-api.pages.dev/v1/currencies/usd.min.json"
    ]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storeKey),
           let saved = try? JSONDecoder().decode(RatesTable.self, from: data) {
            table = saved
        } else {
            table = .pegged
        }
    }

    var hasLiveRates: Bool { !table.date.isEmpty }

    /// يحدّث إذا مر على آخر تحديث أكثر من ٦ ساعات
    func refreshIfNeeded() async {
        let last = UserDefaults.standard.object(forKey: Self.fetchedKey) as? Date ?? .distantPast
        if Date().timeIntervalSince(last) > 6 * 3600 { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        for source in Self.sources {
            guard let url = URL(string: source) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let fresh = try? JSONDecoder().decode(RatesTable.self, from: data),
                  fresh.usd["omr"] != nil else { continue }
            let wanted = Set(CurrencyInfo.all.map { $0.id.lowercased() } + ["xau", "xag"])
            table = RatesTable(date: fresh.date, usd: fresh.usd.filter { wanted.contains($0.key) })
            failed = false
            UserDefaults.standard.set(try? JSONEncoder().encode(table), forKey: Self.storeKey)
            UserDefaults.standard.set(Date(), forKey: Self.fetchedKey)
            return
        }
        failed = true
    }
}
