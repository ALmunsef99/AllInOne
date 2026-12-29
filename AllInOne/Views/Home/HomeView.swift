import SwiftUI
import SwiftData

struct HomeView: View {
    @Binding var selectedTab: Int
    @Query(sort: \TaskItem.dueDate) private var tasks: [TaskItem]
    @Query private var expenses: [ExpenseItem]
    @Query private var subscriptions: [SubscriptionItem]
    @Query private var goals: [GoalItem]
    @AppStorage(AppKeys.monthlyBudget) private var budget: Double = 0
    @AppStorage(SharedStore.Keys.hijriOffset, store: SharedStore.defaults) private var hijriOffset = 0
    @State private var completedCount = 0

    private var todayTasks: [TaskItem] {
        tasks.filter { t in
            guard !t.isDone, let due = t.dueDate else { return false }
            return due.isSameDay(Date()) || due < Date().startOfDay
        }
    }

    private var monthTotal: Double {
        let cal = Calendar.current
        return expenses.filter { cal.isDate($0.date, equalTo: Date(), toGranularity: .month) }.reduce(0) { $0 + $1.amount }
    }

    private var todayTotal: Double {
        expenses.filter { $0.date.isSameDay(Date()) }.reduce(0) { $0 + $1.amount }
    }

    private var upcomingSubs: [SubscriptionItem] {
        let limit = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        return subscriptions.filter { $0.nextRenewal <= limit }.sorted { $0.nextRenewal < $1.nextRenewal }
    }

    private var yearGoals: [GoalItem] {
        let year = Calendar.current.component(.year, from: Date())
        return goals.filter { $0.year == year }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header.appearAnimation(index: 0)
                    Button { selectedTab = 2 } label: { NextPrayerCard() }
                        .buttonStyle(PressableStyle())
                        .appearAnimation(index: 1)
                    tasksCard.appearAnimation(index: 2)
                    DhikrCard().appearAnimation(index: 3)
                    moneyCard.appearAnimation(index: 3)
                    if !upcomingSubs.isEmpty { subsCard.appearAnimation(index: 4) }
                    if !yearGoals.isEmpty { goalsCard.appearAnimation(index: 5) }
                }
                .padding()
                .animation(Theme.spring, value: todayTasks.map(\.uid))
            }
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    Theme.background
                    // توهج خفيف بلون وقت اليوم أعلى الشاشة
                    LinearGradient(colors: Theme.skyColors().map { $0.opacity(0.28) } + [.clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 420)
                }
                .ignoresSafeArea()
            }
            .navigationTitle("كل شي")
            .sensoryFeedback(.success, trigger: completedCount)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting).font(.title2.bold())
            Text(Fmt.fullDate(Date())).foregroundStyle(.secondary)
            Text(Fmt.hijri(Date()) + " هـ").font(.footnote).foregroundStyle(.secondary).id(hijriOffset)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 4..<12: return "صباح الخير ☀️"
        case 12..<17: return "طاب يومك 🌤"
        default: return "مساء الخير 🌙"
        }
    }

    private var tasksCard: some View {
        Card(title: "مهام اليوم", icon: "checklist") {
            if todayTasks.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: completedCount)
                    Text("لا توجد مهام لليوم 🎉").foregroundStyle(.secondary)
                }
                .transition(.scale.combined(with: .opacity))
            } else {
                ForEach(todayTasks.prefix(5)) { task in
                    HStack {
                        Button {
                            withAnimation(Theme.spring) {
                                task.toggleDone()
                            }
                            completedCount += 1
                        } label: {
                            Image(systemName: "circle").font(.title3)
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(PressableStyle())
                        Text(task.title)
                        Spacer()
                        if let due = task.dueDate {
                            Text(due < Date().startOfDay ? "متأخرة" : Fmt.time(due))
                                .font(.caption)
                                .foregroundStyle(due < Date() ? .red : .secondary)
                        }
                    }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)),
                                            removal: .opacity.combined(with: .scale(scale: 0.8))))
                }
                if todayTasks.count > 5 {
                    Button("عرض الكل (\(Fmt.localDigits(todayTasks.count)))") { selectedTab = 1 }
                        .font(.footnote)
                }
            }
        }
    }

    private var moneyCard: some View {
        Card(title: "المصاريف", icon: "creditcard") {
            HStack {
                VStack(alignment: .leading) {
                    Text("اليوم").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.money(todayTotal)).font(.headline)
                        .contentTransition(.numericText(value: todayTotal))
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("هذا الشهر").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.money(monthTotal)).font(.headline)
                        .contentTransition(.numericText(value: monthTotal))
                }
            }
            if budget > 0 {
                let ratio = monthTotal / budget
                ProgressView(value: min(ratio, 1))
                    .tint(ratio >= 1 ? .red : ratio >= 0.8 ? .orange : .green)
                Text("من الميزانية \(Fmt.money(budget)) — \(Fmt.percent(ratio * 100))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var subsCard: some View {
        Card(title: "تجديدات قريبة", icon: "repeat.circle") {
            ForEach(upcomingSubs) { sub in
                HStack {
                    Text(sub.name)
                    Spacer()
                    Text(Fmt.dayMonth(sub.nextRenewal)).font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.money(sub.price)).font(.caption.bold())
                }
            }
        }
    }

    private var goalsCard: some View {
        let avg = yearGoals.reduce(0) { $0 + $1.progress } / Double(max(yearGoals.count, 1))
        return Card(title: "أهداف السنة", icon: "target") {
            HStack(spacing: 16) {
                ZStack {
                    RingProgress(progress: avg / 100, color: .purple)
                    Text(Fmt.percent(avg)).font(.caption.bold())
                }
                .frame(width: 64, height: 64)
                VStack(alignment: .leading) {
                    Text("\(Fmt.localDigits(yearGoals.count)) أهداف")
                    Text("\(Fmt.localDigits(yearGoals.filter { $0.progress >= 100 }.count)) مكتملة")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// بطاقة الصلاة القادمة مع عد تنازلي، لونها يتغير حسب وقت اليوم
struct NextPrayerCard: View {
    @State private var times: [PrayerTime] = []
    @State private var tomorrow: [PrayerTime] = []
    @State private var computedDay: Date?
    @State private var pulse = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let all = times + tomorrow
            let next = all.first { $0.prayer.isPrayer && $0.date > now }
            let current = all.last { $0.prayer.isPrayer && $0.date <= now }
            // إذا دخل وقت الصلاة ولم تُقم بعد: العد التنازلي للإقامة
            let iqamaPending: PrayerTime? = {
                if let current, let iq = current.iqama, iq > now { return current }
                return nil
            }()
            let shown = iqamaPending ?? next
            let target = iqamaPending?.iqama ?? next?.date
            let previous: Date = iqamaPending?.date ?? (all.last { $0.date <= now }?.date ?? now.startOfDay)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(iqamaPending != nil ? "إقامة صلاة" : "الصلاة القادمة")
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                    HStack(spacing: 8) {
                        if let shown {
                            Image(systemName: shown.prayer.symbol)
                                .symbolEffect(.pulse, options: .repeating, isActive: pulse || iqamaPending != nil)
                        }
                        Text(shown?.prayer.name ?? "-")
                            .contentTransition(.interpolate)
                    }
                    .font(.title.bold())
                    if let shown {
                        HStack(spacing: 10) {
                            Label(Fmt.time(shown.date), systemImage: "speaker.wave.2")
                            if let iq = shown.iqama {
                                Label(Fmt.time(iq), systemImage: "person.3")
                            }
                        }
                        .font(.subheadline)
                        .labelStyle(.titleAndIcon)
                    }
                    if let current, iqamaPending == nil {
                        Text("الحالية: \(current.prayer.name)").font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                }
                Spacer()
                if let target {
                    let total = max(1, target.timeIntervalSince(previous))
                    let left = max(0, target.timeIntervalSince(now))
                    ZStack {
                        Circle().stroke(.white.opacity(0.2), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: 1 - left / total)
                            .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 1), value: left)
                        VStack(spacing: 0) {
                            Text(iqamaPending != nil ? "للإقامة" : "متبقي").font(.caption2).foregroundStyle(.white.opacity(0.8))
                            Text(countdown(left))
                                .font(.headline.monospacedDigit().bold())
                                .contentTransition(.numericText(countsDown: true))
                                .animation(.snappy, value: Int(left))
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .frame(width: 104, height: 104)
                }
            }
            .foregroundStyle(.white)
            .padding()
            .background {
                ZStack {
                    LinearGradient(colors: Theme.skyColors(for: now), startPoint: .topLeading, endPoint: .bottomTrailing)
                    StarPattern(opacity: 0.09)
                    // لمعة زجاجية خفيفة
                    LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center)
                }
                .animation(.easeInOut(duration: 1.2), value: Calendar.current.component(.hour, from: now))
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Theme.skyColors(for: now)[0].opacity(0.35), radius: 14, x: 0, y: 8)
            .onChange(of: now.startOfDay) { _, _ in recompute(now) }
            .onChange(of: target) { _, _ in
                // لحظة دخول وقت الصلاة: نبضة قصيرة
                pulse = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { pulse = false }
            }
        }
        .onAppear { recompute(Date()) }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            recompute(Date(), force: true)
        }
    }

    /// حساب المواقيت مرة واحدة لليوم (وليس كل ثانية)
    private func recompute(_ now: Date, force: Bool = false) {
        let day = now.startOfDay
        guard force || computedDay != day else { return }
        let calc = PrayerCalculator(config: PrayerConfig.load())
        let newTimes = calc.times(for: day)
        let newTomorrow = calc.times(for: Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day)
        // تجنب التحديث إذا ما تغير شي (منعاً لإعادة الرسم بدون داعي)
        if newTimes != times { times = newTimes }
        if newTomorrow != tomorrow { tomorrow = newTomorrow }
        computedDay = day
    }

    private func countdown(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}
