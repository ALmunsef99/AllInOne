import Foundation

/// نوع تكرار المهمة
enum RepeatRule: String, CaseIterable, Identifiable {
    case none, daily, weekly, monthly, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "بدون تكرار"
        case .daily: return "يومي"
        case .weekly: return "أسبوعي"
        case .monthly: return "شهري"
        case .custom: return "أيام محددة"
        }
    }
}

/// حساب مواعيد التكرار. `anchor` هو أول موعد، والبقية تُحسب منه دائماً
/// (حتى لا ينزلق موعد يوم ٣١ إلى ٢٨ بعد فبراير).
struct Recurrence {
    var rule: RepeatRule
    /// أيام الأسبوع لنوع "أيام محددة" (1 = الأحد ... 7 = السبت)
    var weekdays: Set<Int> = []
    var anchor: Date
    var calendar: Calendar = .current

    /// أول موعد بعد لحظة معينة (وليس قبل أول موعد)
    func next(after date: Date) -> Date? {
        switch rule {
        case .none:
            return anchor > date ? anchor : nil
        case .daily:
            return step(.day, after: date) { _ in true }
        case .weekly:
            let day = calendar.component(.weekday, from: anchor)
            return step(.day, after: date) { calendar.component(.weekday, from: $0) == day }
        case .custom:
            guard !weekdays.isEmpty else { return anchor > date ? anchor : nil }
            return step(.day, after: date) { weekdays.contains(calendar.component(.weekday, from: $0)) }
        case .monthly:
            return step(.month, after: date) { _ in true }
        }
    }

    private func step(_ unit: Calendar.Component, after date: Date, where matches: (Date) -> Bool) -> Date? {
        let gap = calendar.dateComponents([unit], from: anchor, to: date).value(for: unit) ?? 0
        let start = max(0, gap - 1)
        for k in start...(start + 10) {
            guard let candidate = calendar.date(byAdding: unit, value: k, to: anchor) else { continue }
            if candidate > date, matches(candidate) { return candidate }
        }
        return nil
    }

    /// الموعد في يوم معين إن وُجد
    func occurrence(on day: Date) -> Date? {
        let start = calendar.startOfDay(for: day)
        guard let found = next(after: start.addingTimeInterval(-1)),
              calendar.isDate(found, inSameDayAs: start) else { return nil }
        return found
    }
}

/// تنبيه واحد جاهز للجدولة
struct PlannedAlert: Equatable {
    enum When: Equatable {
        case once(Date)
        case repeating(DateComponents)
    }
    var lead: Int            // كم دقيقة قبل الموعد
    var occurrence: Date     // الموعد نفسه
    var when: When
    var fire: Date
}

enum ReminderPlanner {
    /// الحد الأعلى لإشعارات المهمة الواحدة
    static let maxAlerts = 40

    static func floorToMinute(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)) ?? date
    }

    /// يحوّل المهمة إلى إشعارات. نستخدم إشعاراً متكرراً من iOS متى ما كان مطابقاً (يستمر حتى لو ما انفتح التطبيق)،
    /// وإلا نجدول المواعيد القادمة واحداً واحداً وتتجدد عند فتح التطبيق.
    /// - base: الموعد الحالي للمهمة (ما قبله يُتجاهل)
    static func plan(base: Date, recurrence: Recurrence, leads: [Int], now: Date) -> [PlannedAlert] {
        let cal = recurrence.calendar
        var result: [PlannedAlert] = []

        func fire(_ occurrence: Date, _ lead: Int) -> Date {
            cal.date(byAdding: .minute, value: -lead, to: occurrence) ?? occurrence
        }

        /// المواعيد القادمة التي لم يمر وقت تنبيهها
        func upcoming(_ rec: Recurrence, _ lead: Int, count: Int) -> [Date] {
            var out: [Date] = []
            var cursor = max(base.addingTimeInterval(-1), now.addingTimeInterval(Double(min(lead, 0)) * 60 - 1))
            for _ in 0..<400 {
                guard out.count < count, let occ = rec.next(after: cursor) else { break }
                if fire(occ, lead) > now { out.append(occ) }
                cursor = occ
            }
            return out
        }

        func addSlot(_ rec: Recurrence, lead: Int, components: Set<Calendar.Component>?, fallback: Int) {
            let dates = upcoming(rec, lead, count: fallback)
            guard let first = dates.first else { return }
            if let components {
                let firstFire = fire(first, lead)
                let match = cal.dateComponents(components, from: firstFire)
                if cal.nextDate(after: now, matching: match, matchingPolicy: .nextTime) == firstFire {
                    result.append(PlannedAlert(lead: lead, occurrence: first, when: .repeating(match), fire: firstFire))
                    return
                }
            }
            for occ in dates {
                let f = fire(occ, lead)
                result.append(PlannedAlert(lead: lead, occurrence: occ, when: .once(f), fire: f))
            }
        }

        for lead in Set(leads).sorted() {
            switch recurrence.rule {
            case .none:
                let f = fire(base, lead)
                if f > now { result.append(PlannedAlert(lead: lead, occurrence: base, when: .once(f), fire: f)) }
            case .daily:
                addSlot(recurrence, lead: lead, components: [.hour, .minute], fallback: 7)
            case .weekly:
                addSlot(recurrence, lead: lead, components: [.weekday, .hour, .minute], fallback: 4)
            case .custom where recurrence.weekdays.count == 7:
                addSlot(recurrence, lead: lead, components: [.hour, .minute], fallback: 7)
            case .custom:
                for day in recurrence.weekdays.sorted() {
                    var one = recurrence
                    one.weekdays = [day]
                    addSlot(one, lead: lead, components: [.weekday, .hour, .minute], fallback: 2)
                }
            case .monthly:
                // متكرر فقط إذا كان يوم التنبيه ثابتاً كل شهر
                let day = cal.component(.day, from: recurrence.anchor)
                let sameMonth = cal.isDate(fire(recurrence.anchor, lead), equalTo: recurrence.anchor, toGranularity: .month)
                addSlot(recurrence, lead: lead, components: day <= 28 && sameMonth ? [.day, .hour, .minute] : nil, fallback: 3)
            }
        }
        return Array(result.sorted { $0.fire < $1.fire }.prefix(maxAlerts))
    }
}

/// نصوص "قبل الموعد بكم"
enum AlertLead {
    static let presets = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 4320, 10080]

    enum Unit: Int, CaseIterable, Identifiable {
        case minutes = 1, hours = 60, days = 1440, weeks = 10080
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .minutes: return "دقيقة"
            case .hours: return "ساعة"
            case .days: return "يوم"
            case .weeks: return "أسبوع"
            }
        }
        fileprivate var forms: (one: String, two: String, few: String, many: String) {
            switch self {
            case .minutes: return ("دقيقة", "دقيقتين", "دقائق", "دقيقة")
            case .hours: return ("ساعة", "ساعتين", "ساعات", "ساعة")
            case .days: return ("يوم", "يومين", "أيام", "يوم")
            case .weeks: return ("أسبوع", "أسبوعين", "أسابيع", "أسبوع")
            }
        }
    }

    static func parse(_ text: String) -> [Int] {
        Array(Set(text.split(separator: ",").compactMap { Int($0) })).sorted()
    }

    static func encode(_ leads: [Int]) -> String {
        Array(Set(leads)).sorted().map(String.init).joined(separator: ",")
    }

    /// "٣ أيام"، "ساعتين"، "٩٠ دقيقة"
    static func duration(_ minutes: Int, digits: (Int) -> String) -> String {
        let m = abs(minutes)
        let unit = Unit.allCases.reversed().first { m >= $0.rawValue && m % $0.rawValue == 0 } ?? .minutes
        let n = m / unit.rawValue
        let f = unit.forms
        switch n {
        case 1: return f.one
        case 2: return f.two
        case 3...10: return "\(digits(n)) \(f.few)"
        default: return "\(digits(n)) \(f.many)"
        }
    }

    static func title(_ minutes: Int, digits: (Int) -> String) -> String {
        if minutes == 0 { return "في وقت الموعد" }
        return (minutes > 0 ? "قبل " : "بعد الموعد بـ ") + duration(minutes, digits: digits)
    }
}
