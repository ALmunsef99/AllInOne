import SwiftUI
import SwiftData

struct CalendarView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case month = "شهري", week = "أسبوعي"
        var id: String { rawValue }
    }

    @Query private var tasks: [TaskItem]
    @Query private var subscriptions: [SubscriptionItem]
    @Query private var goals: [GoalItem]
    @AppStorage(AppKeys.showHijriInCalendar) private var showHijri = true

    @State private var mode: Mode = .month
    @State private var anchor = Date()          // الشهر/الأسبوع المعروض
    @State private var selected = Date()
    @State private var showNewTask = false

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

                    VStack(spacing: 8) {
                        weekdayHeader
                        if mode == .month { monthGrid } else { weekRow }
                    }
                    .padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))

                    dayDetails
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("التقويم")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("اليوم") { anchor = Date(); selected = Date() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Toggle("إظهار التاريخ الهجري", isOn: $showHijri)
                        Button { showNewTask = true } label: { Label("مهمة في اليوم المحدد", systemImage: "plus") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(isPresented: $showNewTask) {
                NewTaskForDay(day: selected)
            }
        }
    }

    // MARK: - الرأس

    private var navigationHeader: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.right").padding(8) }
            Spacer()
            VStack(spacing: 2) {
                Text(Fmt.monthYear(anchor)).font(.title3.bold())
                if showHijri {
                    Text(hijriRangeTitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.left").padding(8) }
        }
    }

    private var hijriRangeTitle: String {
        let days = mode == .month ? monthDays.compactMap { $0 } : weekDays
        guard let first = days.first, let last = days.last else { return "" }
        let a = Fmt.hijriMonthYear(first), b = Fmt.hijriMonthYear(last)
        return a == b ? a : "\(a) - \(b)"
    }

    private func move(_ step: Int) {
        let comp: Calendar.Component = mode == .month ? .month : .weekOfYear
        anchor = cal.date(byAdding: comp, value: step, to: anchor) ?? anchor
        if mode == .week { selected = anchor }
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
                ForEach(list) { e in
                    HStack {
                        Image(systemName: e.icon).foregroundStyle(e.color).frame(width: 24)
                        VStack(alignment: .leading) {
                            Text(e.title).strikethrough(e.done)
                            if let sub = e.subtitle { Text(sub).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                    }
                }
            }
            Button {
                showNewTask = true
            } label: {
                Label("إضافة مهمة لهذا اليوم", systemImage: "plus.circle")
            }
            .font(.footnote)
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
    }

    private func events(on day: Date) -> [DayEvent] {
        var result: [DayEvent] = []
        for t in tasks {
            if let due = t.dueDate, due.isSameDay(day) {
                result.append(DayEvent(title: t.title, subtitle: Fmt.time(due),
                                       icon: t.isDone ? "checkmark.circle.fill" : "circle",
                                       color: Theme.accent, done: t.isDone))
            } else if t.hasReminder, let r = t.reminderDate, r.isSameDay(day) {
                result.append(DayEvent(title: "تذكير: \(t.title)", subtitle: Fmt.time(r), icon: "bell", color: .orange, done: t.isDone))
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

/// إضافة مهمة سريعة ليوم معين
private struct NewTaskForDay: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let day: Date
    @State private var title = ""
    @State private var time = Date()
    @State private var remind = true

    var body: some View {
        NavigationStack {
            Form {
                TextField("عنوان المهمة", text: $title)
                DatePicker("الوقت", selection: $time, displayedComponents: .hourAndMinute)
                Toggle("تذكير", isOn: $remind)
            }
            .navigationTitle(Fmt.dayMonth(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let c = Calendar.current
                        let hm = c.dateComponents([.hour, .minute], from: time)
                        let due = c.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: day) ?? day
                        let task = TaskItem(title: title, dueDate: due, hasReminder: remind, reminderDate: remind ? due : nil)
                        context.insert(task)
                        NotificationManager.shared.scheduleTask(task)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
            }
        }
        .presentationDetents([.medium])
    }
}
