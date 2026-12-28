import Foundation

// MARK: - طرق الحساب

enum PrayerMethod: String, CaseIterable, Identifiable {
    case rayyan, oman, ummAlQura, mwl, egyptian, karachi, isna, gulf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rayyan: return "جدول جامع الريان (مسقط)"
        case .oman: return "سلطنة عُمان (حساب تقريبي)"
        case .ummAlQura: return "أم القرى (مكة)"
        case .mwl: return "رابطة العالم الإسلامي"
        case .egyptian: return "الهيئة المصرية العامة للمساحة"
        case .karachi: return "جامعة العلوم الإسلامية - كراتشي"
        case .isna: return "أمريكا الشمالية (ISNA)"
        case .gulf: return "منطقة الخليج"
        }
    }

    /// زاوية الفجر بالدرجات
    var fajrAngle: Double {
        switch self {
        case .rayyan, .oman: return 18
        case .ummAlQura: return 18.5
        case .mwl: return 18
        case .egyptian: return 19.5
        case .karachi: return 18
        case .isna: return 15
        case .gulf: return 19.5
        }
    }

    /// العشاء: إما زاوية أو عدد دقائق بعد المغرب
    var isha: IshaRule {
        switch self {
        case .rayyan, .oman: return .angle(18)
        case .ummAlQura: return .minutes(90)
        case .mwl: return .angle(17)
        case .egyptian: return .angle(17.5)
        case .karachi: return .angle(18)
        case .isna: return .angle(15)
        case .gulf: return .minutes(90)
        }
    }

    /// دقائق احتياط مدمجة في الطريقة (فجر، شروق، ظهر، عصر، مغرب، عشاء)
    /// تقويم وزارة الأوقاف العمانية يضيف احتياطاً للفجر والظهر والعصر والمغرب
    var builtInOffsets: [Int] {
        switch self {
        case .rayyan, .oman: return [1, 0, 4, 5, 5, 0]
        default: return [0, 0, 0, 0, 0, 0]
        }
    }

    enum IshaRule { case angle(Double), minutes(Double) }
}

enum AsrMethod: String, CaseIterable, Identifiable {
    case standard, hanafi
    var id: String { rawValue }
    var title: String { self == .standard ? "الجمهور (الشافعي والمالكي والحنبلي)" : "الحنفي" }
    var factor: Double { self == .standard ? 1 : 2 }
}

// MARK: - الصلوات

enum Prayer: Int, CaseIterable, Identifiable, Codable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
    var id: Int { rawValue }

    var name: String {
        switch self {
        case .fajr: return "الفجر"
        case .sunrise: return "الشروق"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }

    var symbol: String {
        switch self {
        case .fajr: return "sun.haze"
        case .sunrise: return "sunrise"
        case .dhuhr: return "sun.max"
        case .asr: return "sun.min"
        case .maghrib: return "sunset"
        case .isha: return "moon.stars"
        }
    }

    /// الشروق ليس صلاة، لا نرسل له أذان
    var isPrayer: Bool { self != .sunrise }
}

struct PrayerTime: Identifiable, Hashable {
    let prayer: Prayer
    let date: Date
    /// وقت الإقامة (للصلوات الخمس فقط)
    var iqama: Date? = nil
    var id: String { "\(prayer.rawValue)-\(date.timeIntervalSince1970)" }
}

// MARK: - الإعدادات

struct PrayerConfig: Equatable {
    var latitude: Double
    var longitude: Double
    var cityName: String
    var method: PrayerMethod
    var asr: AsrMethod
    /// تعديل يدوي بالدقائق لكل وقت بالترتيب: فجر، شروق، ظهر، عصر، مغرب، عشاء
    var offsets: [Int]
    /// اسم المسجد المعروض
    var mosqueName: String = ""
    /// الإقامة بعد الأذان بالدقائق (بنفس ترتيب الأوقات)
    var iqamaMinutes: [Int] = SharedStore.defaultIqamaMinutes
    /// إقامة بوقت ثابت "HH:mm" (فارغ = حسب الدقائق)
    var iqamaFixed: [String] = Array(repeating: "", count: 6)

    static func parseInts(_ text: String, fallback: [Int]) -> [Int] {
        var arr = text.split(separator: ",", omittingEmptySubsequences: false)
            .map { Int($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        if arr.count < 6 { arr += fallback.suffix(6 - arr.count) }
        return Array(arr.prefix(6))
    }

    static func parseFixed(_ text: String) -> [String] {
        var arr = text.split(separator: ",", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
        while arr.count < 6 { arr.append("") }
        return Array(arr.prefix(6))
    }

    static func load(from defaults: UserDefaults = SharedStore.defaults) -> PrayerConfig {
        SharedStore.registerDefaults()
        let lat = defaults.double(forKey: SharedStore.Keys.latitude)
        let lng = defaults.double(forKey: SharedStore.Keys.longitude)
        let offsetsText = defaults.string(forKey: SharedStore.Keys.offsets) ?? "0,0,0,0,0,0"
        var offsets = offsetsText.split(separator: ",").map { Int($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        while offsets.count < 6 { offsets.append(0) }
        return PrayerConfig(
            latitude: lat,
            longitude: lng,
            cityName: defaults.string(forKey: SharedStore.Keys.cityName) ?? "مسقط",
            method: PrayerMethod(rawValue: defaults.string(forKey: SharedStore.Keys.method) ?? "") ?? .rayyan,
            asr: AsrMethod(rawValue: defaults.string(forKey: SharedStore.Keys.asrMethod) ?? "") ?? .standard,
            offsets: offsets,
            mosqueName: defaults.string(forKey: SharedStore.Keys.mosqueName) ?? "",
            iqamaMinutes: parseInts(defaults.string(forKey: SharedStore.Keys.iqamaMinutes) ?? "", fallback: SharedStore.defaultIqamaMinutes),
            iqamaFixed: parseFixed(defaults.string(forKey: SharedStore.Keys.iqamaFixed) ?? "")
        )
    }
}

// MARK: - الحاسبة (خوارزمية PrayTimes المعروفة، تعمل بدون إنترنت)

struct PrayerCalculator {
    let config: PrayerConfig
    var timeZone: TimeZone = .current

    /// أوقات يوم معين
    func times(for date: Date) -> [PrayerTime] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day,
              let startOfDay = cal.date(from: DateComponents(year: y, month: m, day: d)) else { return [] }

        // جدول الجامع: الأوقات المنشورة كما هي، بدون حساب
        if config.method == .rayyan, let table = RayyanTimetable.minutes(year: y, month: m, day: d) {
            cal.timeZone = RayyanTimetable.timeZone
            if let muscatDay = cal.date(from: DateComponents(year: y, month: m, day: d)) {
                return Prayer.allCases.map { prayer in
                    let total = table[prayer.rawValue] + config.offsets[prayer.rawValue]
                    let adhan = muscatDay.addingTimeInterval(Double(total * 60))
                    return PrayerTime(prayer: prayer, date: adhan,
                                      iqama: iqamaTime(for: prayer, adhan: adhan, day: muscatDay, calendar: cal))
                }
            }
        }

        let tzHours = Double(timeZone.secondsFromGMT(for: startOfDay.addingTimeInterval(12 * 3600))) / 3600.0
        let hours = computeHours(year: y, month: m, day: d, tz: tzHours)

        return Prayer.allCases.compactMap { prayer in
            let h = hours[prayer.rawValue]
            guard h.isFinite else { return nil }
            let minutes = config.offsets[prayer.rawValue] + config.method.builtInOffsets[prayer.rawValue]
            let seconds = (h * 3600.0).rounded() + Double(minutes * 60)
            // تقريب للدقيقة
            let rounded = (seconds / 60).rounded() * 60
            let adhan = startOfDay.addingTimeInterval(rounded)
            return PrayerTime(prayer: prayer, date: adhan, iqama: iqamaTime(for: prayer, adhan: adhan, day: startOfDay, calendar: cal))
        }
    }

    /// وقت الإقامة: وقت ثابت إن وُجد (وكان بعد الأذان)، وإلا الأذان + الدقائق
    private func iqamaTime(for prayer: Prayer, adhan: Date, day: Date, calendar: Calendar) -> Date? {
        guard prayer.isPrayer else { return nil }
        let fixed = config.iqamaFixed[prayer.rawValue]
        let parts = fixed.split(separator: ":").compactMap { Int($0) }
        if parts.count == 2,
           let date = calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day),
           date > adhan, date.timeIntervalSince(adhan) < 3 * 3600 {
            return date
        }
        return adhan.addingTimeInterval(Double(max(0, config.iqamaMinutes[prayer.rawValue])) * 60)
    }

    /// الحدث القادم: إما إقامة الصلاة الحالية (إذا ما جات بعد) أو أذان الصلاة القادمة
    func nextEvent(after now: Date = Date()) -> (time: PrayerTime, isIqama: Bool, target: Date)? {
        if let current = currentPrayer(at: now), let iq = current.iqama, iq > now {
            return (current, true, iq)
        }
        if let next = nextPrayer(after: now) { return (next, false, next.date) }
        return nil
    }

    /// الصلاة القادمة (تتجاوز الشروق) بعد لحظة معينة
    func nextPrayer(after now: Date = Date()) -> PrayerTime? {
        for offset in 0...2 {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            if let next = times(for: day).first(where: { $0.prayer.isPrayer && $0.date > now }) {
                return next
            }
        }
        return nil
    }

    /// الصلاة الحالية (آخر صلاة دخل وقتها)
    func currentPrayer(at now: Date = Date()) -> PrayerTime? {
        for offset in [0, -1] {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            if let current = times(for: day).last(where: { $0.prayer.isPrayer && $0.date <= now }) {
                return current
            }
        }
        return nil
    }

    // MARK: الرياضيات الفلكية

    private func computeHours(year: Int, month: Int, day: Int, tz: Double) -> [Double] {
        let lat = config.latitude
        let lng = config.longitude
        let jDate = julian(year: year, month: month, day: day) - lng / (15 * 24)

        func sunPosition(_ jd: Double) -> (decl: Double, eqt: Double) {
            let D = jd - 2451545.0
            let g = fixAngle(357.529 + 0.98560028 * D)
            let q = fixAngle(280.459 + 0.98564736 * D)
            let L = fixAngle(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g))
            let e = 23.439 - 0.00000036 * D
            let RA = darctan2(dcos(e) * dsin(L), dcos(L)) / 15
            let eqt = q / 15 - fixHour(RA)
            let decl = darcsin(dsin(e) * dsin(L))
            return (decl, eqt)
        }

        func midDay(_ time: Double) -> Double {
            let eqt = sunPosition(jDate + time).eqt
            return fixHour(12 - eqt)
        }

        func sunAngleTime(_ angle: Double, _ time: Double, ccw: Bool) -> Double {
            let decl = sunPosition(jDate + time).decl
            let noon = midDay(time)
            let x = (-dsin(angle) - dsin(decl) * dsin(lat)) / (dcos(decl) * dcos(lat))
            guard x >= -1, x <= 1 else { return .nan }
            let t = darccos(x) / 15
            return noon + (ccw ? -t : t)
        }

        func asrTime(_ factor: Double, _ time: Double) -> Double {
            let decl = sunPosition(jDate + time).decl
            let angle = -darccot(factor + dtan(abs(lat - decl)))
            return sunAngleTime(angle, time, ccw: false)
        }

        // تقديرات أولية بالساعات ثم تكرار واحد للتدقيق (كما في الخوارزمية الأصلية)
        var t: [Double] = [5, 6, 12, 13, 18, 18, 18] // fajr, sunrise, dhuhr, asr, sunset, maghrib, isha
        for _ in 0..<1 {
            let p = t.map { $0 / 24 }
            let fajr = sunAngleTime(config.method.fajrAngle, p[0], ccw: true)
            let sunrise = sunAngleTime(0.833, p[1], ccw: true)
            let dhuhr = midDay(p[2])
            let asr = asrTime(config.asr.factor, p[3])
            let sunset = sunAngleTime(0.833, p[4], ccw: false)
            let isha: Double
            switch config.method.isha {
            case .angle(let a): isha = sunAngleTime(a, p[6], ccw: false)
            case .minutes: isha = sunset
            }
            t = [fajr, sunrise, dhuhr, asr, sunset, sunset, isha]
        }

        // تعديل خطوط العرض العالية (طريقة منتصف الليل) إذا تعذر حساب الفجر أو العشاء
        let night = timeDiff(t[4], t[1])
        if !t[0].isFinite || timeDiff(t[0], t[1]) > night / 2 {
            t[0] = t[1] - night / 2
        }
        if case .angle = config.method.isha, !t[6].isFinite || timeDiff(t[4], t[6]) > night / 2 {
            t[6] = t[4] + night / 2
        }

        // تحويل للتوقيت المحلي
        let adjust = tz - lng / 15
        t = t.map { $0 + adjust }

        // المغرب = الغروب، والعشاء بالدقائق عند الحاجة
        t[5] = t[4]
        if case .minutes(let mins) = config.method.isha {
            t[6] = t[5] + mins / 60
        }
        // الظهر: إضافة دقيقة احتياط بعد الزوال كما هو معتاد
        t[2] += 1.0 / 60.0

        // ترتيب الخرج: فجر، شروق، ظهر، عصر، مغرب، عشاء
        return [t[0], t[1], t[2], t[3], t[5], t[6]]
    }

    private func julian(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        let d = Double(day)
        if m <= 2 { y -= 1; m += 12 }
        let A = floor(y / 100)
        let B = 2 - A + floor(A / 4)
        return floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + d + B - 1524.5
    }

    private func timeDiff(_ a: Double, _ b: Double) -> Double { fixHour(b - a) }
}

// MARK: - دوال مساعدة بالدرجات

private func dtr(_ d: Double) -> Double { d * .pi / 180 }
private func rtd(_ r: Double) -> Double { r * 180 / .pi }
private func dsin(_ d: Double) -> Double { sin(dtr(d)) }
private func dcos(_ d: Double) -> Double { cos(dtr(d)) }
private func dtan(_ d: Double) -> Double { tan(dtr(d)) }
private func darcsin(_ x: Double) -> Double { rtd(asin(x)) }
private func darccos(_ x: Double) -> Double { rtd(acos(x)) }
private func darctan2(_ y: Double, _ x: Double) -> Double { rtd(atan2(y, x)) }
private func darccot(_ x: Double) -> Double { rtd(atan(1 / x)) }
private func fixAngle(_ a: Double) -> Double { fix(a, 360) }
private func fixHour(_ a: Double) -> Double { fix(a, 24) }
private func fix(_ a: Double, _ b: Double) -> Double {
    let r = a - b * floor(a / b)
    return r < 0 ? r + b : r
}

// MARK: - القبلة

enum Qibla {
    static let kaabaLat = 21.422487
    static let kaabaLng = 39.826206

    /// زاوية القبلة من الشمال الجغرافي بالدرجات (0-360)
    static func bearing(latitude: Double, longitude: Double) -> Double {
        let phi1 = dtr(latitude)
        let phi2 = dtr(kaabaLat)
        let dLng = dtr(kaabaLng - longitude)
        let y = sin(dLng)
        let x = cos(phi1) * tan(phi2) - sin(phi1) * cos(dLng)
        let deg = rtd(atan2(y, x))
        return fix(deg, 360)
    }

    /// المسافة إلى الكعبة بالكيلومتر
    static func distanceKm(latitude: Double, longitude: Double) -> Double {
        let r = 6371.0
        let dLat = dtr(kaabaLat - latitude)
        let dLng = dtr(kaabaLng - longitude)
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(dtr(latitude)) * cos(dtr(kaabaLat)) * sin(dLng / 2) * sin(dLng / 2)
        return r * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}
