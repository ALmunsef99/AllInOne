import WidgetKit
import SwiftUI

// MARK: - أدوات مشتركة

extension Date {
    var startOfDayW: Date { Calendar.current.startOfDay(for: self) }
}

enum WFmt {
    static let locale = Locale(identifier: "ar_OM")

    private static func make(_ template: String, calendar: Calendar.Identifier = .gregorian) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = Calendar(identifier: calendar)
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    static func time(_ date: Date) -> String { make("jmm").string(from: date) }
    static func weekday(_ date: Date) -> String { make("EEEE").string(from: date) }
    static func dayMonth(_ date: Date) -> String { make("dMMMM").string(from: date) }
    static func monthYear(_ date: Date) -> String { make("MMMMyyyy").string(from: date) }
    static func dayNumber(_ date: Date) -> String { make("d").string(from: date) }
    static func hijri(_ date: Date) -> String { make("dMMMMyyyy", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }
    static func hijriDay(_ date: Date) -> String { make("d", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }
    static func hijriMonth(_ date: Date) -> String { make("MMMMyyyy", calendar: .islamicUmmAlQura).string(from: HijriDate.adjusted(date)) }

    static func number(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}

/// تقويم يبدأ الأسبوع فيه يوم السبت
private var weekCalendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.firstWeekday = 7
    c.locale = WFmt.locale
    return c
}

private let accent = SharedPalette.accent

/// اتجاه عربي وأرقام عربية لكل الويدجت
private struct ArabicEnvironment: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, WFmt.locale)
    }
}

private extension View {
    func arabic() -> some View { modifier(ArabicEnvironment()) }
}

// MARK: - مزوّد الصلاة (يتحدث عند كل أذان وإقامة)

struct PrayerEntry: TimelineEntry {
    let date: Date
    let today: [PrayerTime]          // الصلوات الخمس مع الإقامة
    let next: PrayerTime?            // الصلاة القادمة (أذان)
    let iqamaPending: PrayerTime?    // صلاة دخل وقتها ولم تُقم بعد
    let mosque: String
    let tasks: [WidgetTask]

    /// الحدث المعروض: إقامة قادمة أو أذان قادم
    var shown: PrayerTime? { iqamaPending ?? next }
    var target: Date? { iqamaPending?.iqama ?? next?.date }
    var isIqama: Bool { iqamaPending != nil }
}

struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry {
        entry(at: Date(), tasks: [WidgetTask(title: "مهمة اليوم", time: Date(), isDone: false)])
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(entry(at: Date(), tasks: WidgetTaskStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date()
        let tasks = WidgetTaskStore.load()
        let calc = PrayerCalculator(config: PrayerConfig.load())

        var dates: [Date] = [now]
        for offset in 0...1 {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: now) else { continue }
            for t in calc.times(for: day) where t.prayer.isPrayer {
                if t.date > now { dates.append(t.date) }
                if let iq = t.iqama, iq > now { dates.append(iq) }
            }
        }
        if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: now.startOfDayW) {
            dates.append(midnight)
        }
        let entries = Array(Set(dates)).sorted().prefix(16).map { entry(at: $0, tasks: tasks) }
        completion(Timeline(entries: Array(entries), policy: .atEnd))
    }

    private func entry(at date: Date, tasks: [WidgetTask]) -> PrayerEntry {
        let config = PrayerConfig.load()
        let calc = PrayerCalculator(config: config)
        let probe = date.addingTimeInterval(1)
        let current = calc.currentPrayer(at: probe)
        let pending: PrayerTime? = {
            if let current, let iq = current.iqama, iq > probe { return current }
            return nil
        }()
        let todays = tasks.filter { task in
            guard let t = task.time else { return true }
            return Calendar.current.isDate(t, inSameDayAs: date) || t < date.startOfDayW
        }
        return PrayerEntry(date: date,
                           today: calc.times(for: date).filter { $0.prayer.isPrayer },
                           next: calc.nextPrayer(after: probe),
                           iqamaPending: pending,
                           mosque: config.mosqueName.isEmpty ? config.cityName : config.mosqueName,
                           tasks: todays)
    }
}

// MARK: - مزوّد عام يتحدث عند منتصف الليل (المهام، المصاريف، التقويم)

struct DailyEntry: TimelineEntry {
    let date: Date
    let tasks: [WidgetTask]
    let expenses: WidgetExpenses
    let monthTasks: WidgetMonthTasks
}

struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry {
        DailyEntry(date: Date(),
                   tasks: [WidgetTask(title: "شراء أغراض البيت", time: Date(), isDone: false),
                           WidgetTask(title: "مراجعة الإيميل", time: nil, isDone: true)],
                   expenses: WidgetExpenses(todayText: "٣٫٥٠٠", monthText: "١٢٠٫٠٠٠", budgetText: "٣٠٠٫٠٠٠",
                                            budgetRatio: 0.4, categories: [], month: Date()),
                   monthTasks: WidgetMonthTasks(counts: [:]))
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        completion(load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        let now = Date()
        var entries = [load(at: now)]
        if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: now.startOfDayW) {
            entries.append(load(at: midnight))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func load(at date: Date) -> DailyEntry {
        let tasks = WidgetTaskStore.load().filter { task in
            guard let t = task.time else { return true }
            return Calendar.current.isDate(t, inSameDayAs: date) || (!task.isDone && t < date.startOfDayW)
        }
        var expenses = WidgetDataStore.load(WidgetExpenses.self, key: SharedStore.Keys.widgetExpenses) ?? .empty
        // شهر جديد ولم يُفتح التطبيق بعد
        if !Calendar.current.isDate(expenses.month, equalTo: date, toGranularity: .month) {
            expenses = WidgetExpenses(todayText: "—", monthText: "—", budgetText: expenses.budgetText,
                                      budgetRatio: nil, categories: [], month: date)
        } else if !Calendar.current.isDate(expenses.month, inSameDayAs: date) {
            expenses.todayText = "—"
        }
        let month = WidgetDataStore.load(WidgetMonthTasks.self, key: SharedStore.Keys.widgetMonthTasks) ?? WidgetMonthTasks(counts: [:])
        return DailyEntry(date: date, tasks: tasks, expenses: expenses, monthTasks: month)
    }
}

// MARK: - عناصر مرئية مشتركة

/// خلفية بلون وقت اليوم مع نقش خفيف
private struct SkyBackground: View {
    let date: Date
    var body: some View {
        ZStack {
            LinearGradient(colors: SharedPalette.sky(for: date), startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

private struct WidgetHeader: View {
    let title: String
    let icon: String
    var color: Color = accent

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(title)
            Spacer(minLength: 0)
        }
        .font(.caption.bold())
        .foregroundStyle(color)
    }
}

private struct TaskLine: View {
    let task: WidgetTask
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(task.isDone ? Color.green : accent)
            Text(task.title)
                .font(.caption)
                .lineLimit(1)
                .strikethrough(task.isDone)
                .foregroundStyle(task.isDone ? Color.secondary : Color.primary)
            Spacer(minLength: 0)
            if let t = task.time {
                Text(t < Date().startOfDayW && !task.isDone ? "متأخرة" : WFmt.time(t))
                    .font(.caption2)
                    .foregroundStyle(t < Date() && !task.isDone ? Color.red : Color.secondary)
            }
        }
    }
}

// MARK: - ١) ويدجت الصلاة (أذان + إقامة)

struct PrayerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
        .foregroundStyle(.white)
        .arabic()
    }

    private var countdown: some View {
        Group {
            if let target = entry.target {
                Text(target, style: .timer)
                    .font(.system(.title3, design: .rounded).monospacedDigit().bold())
                    .environment(\.layoutDirection, .leftToRight)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                Spacer()
                Text(entry.isIqama ? "إقامة" : "أذان")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.2), in: Capsule())
            }
            Spacer(minLength: 0)
            Text(entry.shown?.prayer.name ?? "-").font(.title2.bold())
            if let target = entry.target {
                Text(WFmt.time(target)).font(.subheadline).opacity(0.9)
            }
            countdown
        }
    }

    private var timesRow: some View {
        HStack(spacing: 4) {
            ForEach(entry.today) { t in
                let highlighted = t.prayer == entry.shown?.prayer
                VStack(spacing: 3) {
                    Text(t.prayer.name).font(.caption2.bold())
                    Text(WFmt.time(t.date)).font(.caption2)
                    if let iq = t.iqama {
                        Text(WFmt.time(iq)).font(.caption2.bold()).opacity(0.8)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(highlighted ? Color.white.opacity(0.25) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.isIqama ? "إقامة صلاة" : "الصلاة القادمة").font(.caption2).opacity(0.8)
                    HStack(spacing: 6) {
                        Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                        Text(entry.shown?.prayer.name ?? "-")
                    }
                    .font(.headline)
                }
                Spacer()
                countdown
            }
            timesRow
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(entry.mosque, systemImage: "building.columns").font(.subheadline.bold())
                Spacer()
                Text(WFmt.hijri(entry.date)).font(.caption2).opacity(0.85)
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.isIqama ? "إقامة صلاة" : "الصلاة القادمة").font(.caption).opacity(0.8)
                    HStack(spacing: 6) {
                        Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                        Text(entry.shown?.prayer.name ?? "-")
                    }
                    .font(.title2.bold())
                }
                Spacer()
                countdown
            }
            VStack(spacing: 0) {
                HStack {
                    Text("الصلاة").frame(maxWidth: .infinity, alignment: .leading)
                    Text("الأذان").frame(width: 80)
                    Text("الإقامة").frame(width: 80)
                }
                .font(.caption.bold())
                .opacity(0.75)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
                ForEach(entry.today) { t in
                    let highlighted = t.prayer == entry.shown?.prayer
                    HStack {
                        Label(t.prayer.name, systemImage: t.prayer.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(WFmt.time(t.date)).frame(width: 80)
                        Text(t.iqama.map(WFmt.time) ?? "—").bold().frame(width: 80)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(highlighted ? Color.white.opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerWidget", provider: PrayerProvider()) { entry in
            PrayerWidgetView(entry: entry)
                .containerBackground(for: .widget) { SkyBackground(date: entry.date) }
        }
        .configurationDisplayName("أوقات الصلاة")
        .description("الأذان والإقامة مع عد تنازلي")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - ٢) ويدجت المهام

struct TasksWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    private var pending: [WidgetTask] { entry.tasks.filter { !$0.isDone } }
    private var done: Int { entry.tasks.count - pending.count }
    private var progress: Double { entry.tasks.isEmpty ? 0 : Double(done) / Double(entry.tasks.count) }

    var body: some View {
        Group {
            if family == .systemSmall { small } else { list }
        }
        .arabic()
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(accent.opacity(0.15), lineWidth: 6)
            Circle().trim(from: 0, to: progress)
                .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(WFmt.number(pending.count)).font(.title3.bold())
                Text("متبقية").font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: "مهام اليوم", icon: "checklist")
            if entry.tasks.isEmpty {
                Spacer()
                Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(.green)
                Text("لا توجد مهام 🎉").font(.caption)
                Spacer()
            } else {
                ring.frame(width: 60, height: 60)
                Spacer(minLength: 0)
                if let first = pending.first {
                    Text(first.title).font(.caption.bold()).lineLimit(2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WidgetHeader(title: "مهام اليوم", icon: "checklist")
                Text("\(WFmt.number(done))/\(WFmt.number(entry.tasks.count))")
                    .font(.caption2.bold()).foregroundStyle(.secondary)
            }
            if entry.tasks.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Label("لا توجد مهام لليوم 🎉", systemImage: "checkmark.seal.fill").font(.subheadline)
                    Spacer()
                }
                Spacer()
            } else {
                ProgressView(value: progress).tint(accent)
                ForEach(Array(entry.tasks.prefix(family == .systemLarge ? 10 : 3).enumerated()), id: \.offset) { _, task in
                    TaskLine(task: task)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TasksWidget", provider: DailyProvider()) { entry in
            TasksWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("المهام")
        .description("مهام اليوم ونسبة الإنجاز")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - ٣) ويدجت المصاريف

struct ExpensesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    private var data: WidgetExpenses { entry.expenses }

    private var ratioColor: Color {
        guard let r = data.budgetRatio else { return .green }
        return r >= 1 ? .red : r >= 0.8 ? .orange : .green
    }

    var body: some View {
        Group {
            if family == .systemSmall { small } else { medium }
        }
        .arabic()
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeader(title: "المصاريف", icon: "creditcard", color: .green)
            Spacer(minLength: 0)
            Text("هذا الشهر").font(.caption2).foregroundStyle(.secondary)
            Text(data.monthText).font(.title3.bold()).minimumScaleFactor(0.6).lineLimit(1)
            Text("اليوم: \(data.todayText)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            if let r = data.budgetRatio {
                ProgressView(value: min(r, 1)).tint(ratioColor)
            }
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                WidgetHeader(title: "المصاريف", icon: "creditcard", color: .green)
                Spacer(minLength: 0)
                Text("هذا الشهر").font(.caption2).foregroundStyle(.secondary)
                Text(data.monthText).font(.title3.bold()).minimumScaleFactor(0.6).lineLimit(1)
                Text("اليوم: \(data.todayText)").font(.caption).foregroundStyle(.secondary)
                if let r = data.budgetRatio, let b = data.budgetText {
                    ProgressView(value: min(r, 1)).tint(ratioColor)
                    Text("الميزانية \(b)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                if data.categories.isEmpty {
                    Spacer()
                    Text("لا توجد مصاريف هذا الشهر").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ForEach(Array(data.categories.prefix(4).enumerated()), id: \.offset) { _, c in
                        let color = SharedPalette.categories[min(c.colorIndex, SharedPalette.categories.count - 1)]
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Image(systemName: c.symbol).foregroundStyle(color)
                                Text(c.name)
                                Spacer(minLength: 0)
                                Text(c.amountText).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .font(.caption2)
                            GeometryReader { geo in
                                Capsule().fill(color.opacity(0.15))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(color).frame(width: max(4, geo.size.width * c.share))
                                    }
                            }
                            .frame(height: 5)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct ExpensesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExpensesWidget", provider: DailyProvider()) { entry in
            ExpensesWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("المصاريف")
        .description("مصروف اليوم والشهر والميزانية")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - ٤) ويدجت التقويم (ميلادي + هجري)

struct CalendarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemMedium: week
            default: month
            }
        }
        .arabic()
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(WFmt.weekday(entry.date)).font(.caption.bold()).foregroundStyle(.red)
            Text(WFmt.dayNumber(entry.date)).font(.system(size: 46, weight: .bold, design: .rounded))
            Text(WFmt.monthYear(entry.date)).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Label(WFmt.hijri(entry.date), systemImage: "moon").font(.caption2).foregroundStyle(accent).lineLimit(1)
            let count = entry.monthTasks.counts[WidgetMonthTasks.key(entry.date)] ?? 0
            if count > 0 {
                Text("\(WFmt.number(count)) مهام اليوم").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayCell(_ day: Date, compact: Bool) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: entry.date)
        let hasTasks = (entry.monthTasks.counts[WidgetMonthTasks.key(day)] ?? 0) > 0
        return VStack(spacing: 1) {
            Text(WFmt.dayNumber(day))
                .font(compact ? .caption2.bold() : .subheadline.bold())
                .foregroundStyle(isToday ? Color.white : Color.primary)
            if !compact {
                Text(WFmt.hijriDay(day)).font(.system(size: 9)).foregroundStyle(isToday ? Color.white.opacity(0.85) : Color.secondary)
            }
            Circle().fill(hasTasks ? (isToday ? Color.white : Color.orange) : Color.clear).frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 2 : 5)
        .background(isToday ? accent : Color.clear, in: RoundedRectangle(cornerRadius: 8))
    }

    private var weekdaySymbols: [String] {
        // السبت أولاً
        let symbols = weekCalendar.veryShortWeekdaySymbols
        return Array(symbols[6...]) + Array(symbols[..<6])
    }

    private var week: some View {
        let start = weekCalendar.dateInterval(of: .weekOfYear, for: entry.date)?.start ?? entry.date
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(WFmt.weekday(entry.date) + " " + WFmt.dayMonth(entry.date)).font(.headline)
                    Text(WFmt.hijri(entry.date) + " هـ").font(.caption).foregroundStyle(accent)
                }
                Spacer()
                Image(systemName: "calendar").foregroundStyle(.red)
            }
            HStack(spacing: 2) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 2) {
                ForEach(days, id: \.self) { dayCell($0, compact: false) }
            }
        }
    }

    private var month: some View {
        let cal = weekCalendar
        let interval = cal.dateInterval(of: .month, for: entry.date)
        let first = interval?.start ?? entry.date
        let count = cal.range(of: .day, in: .month, for: entry.date)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let cells: [Date?] = Array(repeating: nil, count: lead)
            + (0..<count).map { cal.date(byAdding: .day, value: $0, to: first) }
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(WFmt.monthYear(entry.date)).font(.headline)
                    Text(WFmt.hijriMonth(entry.date) + " هـ").font(.caption).foregroundStyle(accent)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(WFmt.weekday(entry.date)).font(.caption.bold()).foregroundStyle(.red)
                    Text(WFmt.hijri(entry.date)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 2) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption2.bold()).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { i in
                        if i < row.count, let day = row[i] {
                            dayCell(day, compact: false)
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalendarWidget", provider: DailyProvider()) { entry in
            CalendarWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("التقويم")
        .description("التاريخ الميلادي والهجري مع أيام المهام")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - ٥) ويدجت "يومي" (الصلاة + المهام معاً)

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    private var prayerBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.isIqama ? "إقامة صلاة" : "الصلاة القادمة").font(.caption2).opacity(0.85)
            HStack(spacing: 5) {
                Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                Text(entry.shown?.prayer.name ?? "-")
            }
            .font(.title3.bold())
            if let target = entry.target {
                Text(WFmt.time(target)).font(.subheadline)
                Text(target, style: .timer)
                    .font(.caption.monospacedDigit().bold())
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background { SkyBackground(date: entry.date) }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            prayerBlock.frame(width: 130)
            VStack(alignment: .leading, spacing: 5) {
                WidgetHeader(title: "مهام اليوم", icon: "checklist")
                if entry.tasks.isEmpty {
                    Text("لا توجد مهام 🎉").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(entry.tasks.prefix(4).enumerated()), id: \.offset) { _, task in
                    TaskLine(task: task)
                }
                Spacer(minLength: 0)
            }
        }
        .arabic()
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: PrayerProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("يومي")
        .description("الصلاة القادمة ومهام اليوم معاً")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - ٦) شاشة القفل

struct LockPrayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                if let target = entry.target {
                    ProgressView(timerInterval: Date()...max(Date().addingTimeInterval(1), target), countsDown: true) {
                        Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                    } currentValueLabel: {
                        Text(entry.shown?.prayer.name ?? "-").font(.system(size: 10, weight: .bold))
                    }
                    .progressViewStyle(.circular)
                } else {
                    Image(systemName: "moon.stars")
                }
            case .accessoryInline:
                if let shown = entry.shown, let target = entry.target {
                    Text("\(Image(systemName: entry.isIqama ? "person.3" : "moon.stars")) \(entry.isIqama ? "إقامة" : "") \(shown.prayer.name) \(WFmt.time(target))")
                } else {
                    Text("أوقات الصلاة")
                }
            default:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: entry.shown?.prayer.symbol ?? "moon.stars")
                        Text((entry.isIqama ? "إقامة " : "") + (entry.shown?.prayer.name ?? "-")).font(.headline)
                    }
                    if let shown = entry.shown {
                        HStack(spacing: 6) {
                            Text("أذان \(WFmt.time(shown.date))")
                            if let iq = shown.iqama { Text("إقامة \(WFmt.time(iq))") }
                        }
                        .font(.caption)
                    }
                    if let target = entry.target {
                        Text(target, style: .timer)
                            .font(.caption.monospacedDigit())
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .arabic()
        .widgetAccentable()
    }
}

struct LockPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockPrayerWidget", provider: PrayerProvider()) { entry in
            LockPrayerView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("الصلاة القادمة")
        .description("الأذان والإقامة على شاشة القفل")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct AllInOneWidgets: WidgetBundle {
    var body: some Widget {
        PrayerWidget()
        TasksWidget()
        ExpensesWidget()
        CalendarWidget()
        TodayWidget()
        LockPrayerWidget()
    }
}
