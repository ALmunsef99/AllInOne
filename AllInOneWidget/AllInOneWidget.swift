import WidgetKit
import SwiftUI

// MARK: - البيانات

struct DayEntry: TimelineEntry {
    let date: Date
    let next: PrayerTime?
    let todayTimes: [PrayerTime]
    let tasks: [WidgetTask]
    let city: String
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry {
        makeEntry(at: Date(), tasks: [WidgetTask(title: "مهمة اليوم", time: Date(), isDone: false)])
    }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(makeEntry(at: Date(), tasks: WidgetTaskStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let now = Date()
        let tasks = WidgetTaskStore.load()
        let calc = PrayerCalculator(config: PrayerConfig.load())

        // نقطة تحديث الآن، ثم عند دخول كل صلاة خلال اليوم والغد
        var dates: [Date] = [now]
        for offset in 0...1 {
            if let day = Calendar.current.date(byAdding: .day, value: offset, to: now) {
                dates += calc.times(for: day).filter { $0.prayer.isPrayer && $0.date > now }.map(\.date)
            }
        }
        // تحديث عند منتصف الليل لتغيير اليوم
        if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: now.startOfDayW) {
            dates.append(midnight)
        }
        let entries = Array(Set(dates)).sorted().prefix(12).map { makeEntry(at: $0, tasks: tasks) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func makeEntry(at date: Date, tasks: [WidgetTask]) -> DayEntry {
        let config = PrayerConfig.load()
        let calc = PrayerCalculator(config: config)
        let todays = tasks.filter { task in
            guard let t = task.time else { return true }
            return Calendar.current.isDate(t, inSameDayAs: date) || t < date.startOfDayW
        }
        return DayEntry(date: date,
                        next: calc.nextPrayer(after: date.addingTimeInterval(1)),
                        todayTimes: calc.times(for: date).filter { $0.prayer.isPrayer },
                        tasks: todays,
                        city: config.cityName)
    }
}

extension Date {
    var startOfDayW: Date { Calendar.current.startOfDay(for: self) }
}

enum WFmt {
    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar_OM")
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: date)
    }
}

private let accent = Color(red: 0.18, green: 0.44, blue: 0.41)

// MARK: - ويدجت الشاشة الرئيسية

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar_OM"))
    }

    private var prayerBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: entry.next?.prayer.symbol ?? "moon.stars")
                Text("الصلاة القادمة").font(.caption2)
            }
            .foregroundStyle(.secondary)
            Text(entry.next?.prayer.name ?? "-").font(.title2.bold()).foregroundStyle(accent)
            if let next = entry.next {
                Text(WFmt.time(next.date)).font(.subheadline)
                Text(next.date, style: .timer)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    private var pendingTasks: [WidgetTask] { entry.tasks.filter { !$0.isDone } }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            prayerBlock
            Spacer(minLength: 0)
            Label("\(pendingTasks.count) مهام اليوم", systemImage: "checklist")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tasksList: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("مهام اليوم").font(.caption.bold()).foregroundStyle(.secondary)
            if entry.tasks.isEmpty {
                Text("لا توجد مهام 🎉").font(.caption)
            }
            ForEach(Array(entry.tasks.prefix(family == .systemLarge ? 7 : 4).enumerated()), id: \.offset) { _, task in
                HStack(spacing: 4) {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.caption2)
                        .foregroundStyle(task.isDone ? .green : .secondary)
                    Text(task.title).font(.caption).lineLimit(1).strikethrough(task.isDone)
                    Spacer(minLength: 0)
                    if let t = task.time {
                        Text(WFmt.time(t)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 12) {
            prayerBlock.frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            tasksList.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                prayerBlock
                Spacer()
                Text(entry.city).font(.caption2).foregroundStyle(.secondary)
            }
            HStack {
                ForEach(entry.todayTimes) { t in
                    VStack(spacing: 2) {
                        Text(t.prayer.name).font(.caption2.bold())
                        Text(WFmt.time(t.date)).font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(t.prayer == entry.next?.prayer ? accent.opacity(0.15) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                }
            }
            Divider()
            tasksList
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("يومي")
        .description("مهام اليوم ووقت الصلاة القادمة")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - ويدجت شاشة القفل

struct LockPrayerView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 1) {
                    Image(systemName: entry.next?.prayer.symbol ?? "moon.stars").font(.caption)
                    Text(entry.next?.prayer.name ?? "-").font(.system(size: 11, weight: .bold))
                    if let next = entry.next {
                        Text(WFmt.time(next.date)).font(.system(size: 9))
                    }
                }
            case .accessoryInline:
                if let next = entry.next {
                    Text("\(Image(systemName: "moon.stars")) \(next.prayer.name) \(WFmt.time(next.date))")
                } else {
                    Text("أوقات الصلاة")
                }
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: entry.next?.prayer.symbol ?? "moon.stars")
                        Text(entry.next?.prayer.name ?? "-").font(.headline)
                        if let next = entry.next {
                            Text(WFmt.time(next.date)).font(.headline)
                        }
                    }
                    if let next = entry.next {
                        Text(next.date, style: .relative).font(.caption)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar_OM"))
        .widgetAccentable()
    }
}

struct LockPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockPrayerWidget", provider: DayProvider()) { entry in
            LockPrayerView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("الصلاة القادمة")
        .description("وقت الصلاة القادمة على شاشة القفل")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct AllInOneWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockPrayerWidget()
    }
}
