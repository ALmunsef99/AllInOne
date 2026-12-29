import SwiftUI
import SwiftData

struct CalendarView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case month = "شهري", week = "أسبوعي", day = "يومي"
        var id: String { rawValue }
    }

    @Query private var tasks: [TaskItem]
    @Query private var subscriptions: [SubscriptionItem]
    @Query private var goals: [GoalItem]
    @AppStorage(AppKeys.showHijriInCalendar) private var showHijri = true
    @AppStorage(SharedStore.Keys.hijriOffset, store: SharedStore.defaults) private var hijriOffset = 0
    @State private var showConverter = false

    @State private var mode: Mode = .month
    @State private var anchor = Date()          // الشهر/الأسبوع المعروض
    @State private var selected = Date()
    @State private var newTask: NewTask?
    @State private var editing: TaskItem?

    struct NewTask: Identifiable {
        let id = UUID()
        let date: Date
    }

    private let cal = Calendar.app

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("العرض", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    navigationHeader

                    if mode == .day {
                        dayTimeline
                    } else {
                        VStack(spacing: 8) {
                            weekdayHeader
                            if mode == .month { monthGrid } else { weekRow }
                        }
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))

                        dayDetails
                    }
                }
                .padding()
                .animation(Theme.spring, value: mode)
            }
            .onChange(of: mode) { _, _ in anchor = selected }
            .background(Theme.background)
            .navigationTitle("التقويم")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("اليوم") { anchor = Date(); selected = Date() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Toggle("إظهار التاريخ الهجري", isOn: $showHijri)
                        Button { showConverter = true } label: {
                            Label("تحويل وتعديل الهجري", systemImage: "arrow.left.arrow.right")
                        }
                        Button { addTask() } label: { Label("مهمة في اليوم المحدد", systemImage: "plus") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(item: $newTask) { TaskEditorView(task: nil, initialDate: $0.date) }
            .sheet(isPresented: $showConverter) { DateConverterView() }
            .sheet(item: $editing) { TaskEditorView(task: $0) }
        }
    }

    // MARK: - الرأس

    private var navigationHeader: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.right").padding(8) }
            Spacer()
            VStack(spacing: 2) {
                Text(mode == .day ? Fmt.fullDate(anchor) : Fmt.monthYear(anchor)).font(.title3.bold())
                if showHijri {
                    Text(hijriRangeTitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.left").padding(8) }
        }
    }

    private var hijriRangeTitle: String {
        _ = hijriOffset   // قراءته هنا تعيد رسم التقويم عند تعديل الهجري
        if mode == .day { return Fmt.hijri(anchor) + " هـ" }
        let days = mode == .month ? monthDays.compactMap { $0 } : weekDays
        guard let first = days.first, let last = days.last else { return "" }
        let a = Fmt.hijriMonthYear(first), b = Fmt.hijriMonthYear(last)
        return a == b ? a : "\(a) - \(b)"
    }

    private func move(_ step: Int) {
        let comp: Calendar.Component = mode == .month ? .month : mode == .week ? .weekOfYear : .day
        anchor = cal.date(byAdding: comp, value: step, to: anchor) ?? anchor
        if mode != .month { selected = anchor }
    }

    /// مهمة جديدة في اليوم المحدد (الساعة ٩ صباحاً إن لم تُحدد ساعة)
    private func addTask(hour: Int = 9) {
        newTask = NewTask(date: Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: selected) ?? selected)
    }

    private var weekdayHeader: some View {
        let symbols = cal.veryShortWeekdaySymbols
        let ordered = (0..<7).map { symbols[(cal.firstWeekday - 1 + $0) % 7] }
        return HStack {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                Text(s).font(.caption.bold()).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - الشهر

    private var monthDays: [Date?] {
        guard let interval = cal.dateInterval(of: .month, for: anchor) else { return [] }
        let first = interval.start
        let weekday = cal.component(.weekday, from: first)
        let leading = (weekday - cal.firstWeekday + 7) % 7
        let count = cal.range(of: .day, in: .month, for: anchor)?.count ?? 30
        var days: [Date?] = Array(repeating: nil, count: leading)
        for i in 0..<count {
            days.append(cal.date(byAdding: .day, value: i, to: first))
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }

    private var monthGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
            ForEach(Array(monthDays.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(day)
                } else {
                    Color.clear.frame(height: 52)
                }
            }
        }
    }

    // MARK: - الأسبوع

    private var weekDays: [Date] {
        guard let interval = cal.dateInterval(of: .weekOfYear, for: anchor) else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: interval.start) }
    }

    private var weekRow: some View {
        HStack(spacing: 4) {
            ForEach(weekDays, id: \.self) { day in
                dayCell(day).frame(maxWidth: .infinity)
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = day.isSameDay(selected)
        let isToday = day.isSameDay(Date())
        let events = events(on: day)
        return Button {
            selected = day
        } label: {
            VStack(spacing: 2) {
                Text(Fmt.localDigits(cal.component(.day, from: day)))
                    .font(.callout.weight(isToday ? .bold : .regular))
                if showHijri {
                    Text(Fmt.hijriDay(day)).font(.system(size: 9)).foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                }
                HStack(spacing: 2) {
                    ForEach(Array(events.prefix(3).enumerated()), id: \.offset) { _, e in
                        Circle().fill(isSelected ? .white : e.color).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(isSelected ? .white : (isToday ? Theme.accent : .primary))
            .background(isSelected ? Theme.accent : (isToday ? Theme.accent.opacity(0.1) : .clear),
                        in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    // MARK: - تفاصيل اليوم

    private var dayDetails: some View {
        let list = events(on: selected)
        return Card(title: Fmt.dayMonth(selected), icon: "calendar") {
            if showHijri {
                Text(Fmt.hijri(selected) + " هـ").font(.caption).foregroundStyle(.secondary)
            }
            if list.isEmpty {
                Text("لا يوجد شيء في هذا اليوم").foregroundStyle(.secondary)
            } else {
                ForEach(list) { eventRow($0) }
            }
            Button {
                addTask()
            } label: {
                Label("إضافة مهمة لهذا اليوم", systemImage: "plus.circle")
            }
            .font(.footnote)
        }
    }

    private func eventRow(_ e: DayEvent) -> some View {
        HStack {
            Image(systemName: e.icon).foregroundStyle(e.color).frame(width: 24)
            VStack(alignment: .leading) {
                Text(e.title).strikethrough(e.done)
                if let sub = e.subtitle { Text(sub).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { if let task = e.task { editing = task } }
    }

    // MARK: - العرض اليومي (ساعة بساعة)

    private var dayTimeline: some View {
        let list = events(on: anchor) + prayerEvents(on: anchor)
        let timed = list.filter { $0.time != nil }.sorted { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }
        let allDay = list.filter { $0.time == nil }
        let byHour = Dictionary(grouping: timed) { cal.component(.hour, from: $0.time ?? anchor) }
        let firstHour = min(5, byHour.keys.min() ?? 5)
        let currentHour = anchor.isSameDay(Date()) ? cal.component(.hour, from: Date()) : nil

        return VStack(spacing: 12) {
            if !allDay.isEmpty {
                Card(title: "طوال اليوم", icon: "sun.max") {
                    ForEach(allDay) { eventRow($0) }
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(firstHour...23), id: \.self) { hour in
                    hourRow(hour, events: byHour[hour] ?? [], isNow: hour == currentHour)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .cardSurface()
            Text("اضغط على أي ساعة فاضية لإضافة مهمة فيها").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func hourRow(_ hour: Int, events: [DayEvent], isNow: Bool) -> some View {
        let label = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: anchor) ?? anchor
        return HStack(alignment: .top, spacing: 10) {
            Text(Fmt.time(label))
                .font(.caption.monospacedDigit().weight(isNow ? .bold : .regular))
                .foregroundStyle(isNow ? Color.red : Color.secondary)
                .frame(width: 62, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Rectangle()
                    .fill(isNow ? Color.red : Color.secondary.opacity(0.2))
                    .frame(height: isNow ? 2 : 0.5)
                    .padding(.top, 7)
                ForEach(events) { e in
                    eventRow(e)
                        .padding(8)
                        .background(e.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .frame(minHeight: 40, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { addTask(hour: hour) }
    }

    private func prayerEvents(on day: Date) -> [DayEvent] {
        PrayerCalculator(config: PrayerConfig.load()).times(for: day).filter(\.prayer.isPrayer).map { t in
            let iqama = t.iqama.map { " • الإقامة \(Fmt.time($0))" } ?? ""
            return DayEvent(title: "صلاة \(t.prayer.name)", subtitle: Fmt.time(t.date) + iqama,
                            icon: t.prayer.symbol, color: .teal, time: t.date)
        }
    }

    // MARK: - الأحداث

    struct DayEvent: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String?
        let icon: String
        let color: Color
        var done = false
        var time: Date?
        var task: TaskItem?
    }

    private func events(on day: Date) -> [DayEvent] {
        var result: [DayEvent] = []
        for t in tasks {
            guard let date = t.occurrence(on: day) else { continue }
            let again = t.repeatRule == .none ? "" : " • متكررة"
            if t.dueDate != nil {
                result.append(DayEvent(title: t.title, subtitle: Fmt.time(date) + again,
                                       icon: t.isDone ? "checkmark.circle.fill" : "circle",
                                       color: Theme.accent, done: t.isDone, time: date, task: t))
            } else if t.hasReminder {
                result.append(DayEvent(title: "تذكير: \(t.title)", subtitle: Fmt.time(date) + again,
                                       icon: "bell", color: .orange, done: t.isDone, time: date, task: t))
            }
        }
        for s in subscriptions where renews(s, on: day) {
            result.append(DayEvent(title: "تجديد \(s.name)", subtitle: Fmt.money(s.price), icon: "repeat.circle", color: .blue))
        }
        for g in goals where g.targetDate.isSameDay(day) {
            result.append(DayEvent(title: "موعد هدف: \(g.title)", subtitle: Fmt.percent(g.progress), icon: "target", color: .purple))
        }
        return result
    }

    private func renews(_ sub: SubscriptionItem, on day: Date) -> Bool {
        let c = Calendar.current
        guard day.startOfDay >= sub.renewalDate.startOfDay else { return false }
        let r = c.dateComponents([.month, .day], from: sub.renewalDate)
        let d = c.dateComponents([.month, .day], from: day)
        let lastDay = c.range(of: .day, in: .month, for: day)?.count ?? 31
        let targetDay = min(r.day ?? 1, lastDay)
        switch sub.cycle {
        case .monthly: return d.day == targetDay
        case .yearly: return d.month == r.month && d.day == targetDay
        }
    }
}
