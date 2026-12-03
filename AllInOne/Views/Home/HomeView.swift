import SwiftUI
import SwiftData

struct HomeView: View {
    @Binding var selectedTab: Int
    @Query(sort: \TaskItem.dueDate) private var tasks: [TaskItem]
    @Query private var expenses: [ExpenseItem]
    @Query private var subscriptions: [SubscriptionItem]
    @Query private var goals: [GoalItem]
    @AppStorage(AppKeys.monthlyBudget) private var budget: Double = 0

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
                    header
                    NextPrayerCard()
                        .onTapGesture { selectedTab = 2 }
                    tasksCard
                    moneyCard
                    if !upcomingSubs.isEmpty { subsCard }
                    if !yearGoals.isEmpty { goalsCard }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("كل شي")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting).font(.title2.bold())
            Text(Fmt.fullDate(Date())).foregroundStyle(.secondary)
            Text(Fmt.hijri(Date()) + " هـ").font(.footnote).foregroundStyle(.secondary)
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
                Text("لا توجد مهام لليوم 🎉").foregroundStyle(.secondary)
            } else {
                ForEach(todayTasks.prefix(5)) { task in
                    HStack {
                        Button {
                            task.isDone = true
                            task.completedAt = Date()
                            NotificationManager.shared.cancelTask(task)
                        } label: {
                            Image(systemName: "circle").font(.title3)
                        }
                        .buttonStyle(.plain)
                        Text(task.title)
                        Spacer()
                        if let due = task.dueDate {
                            Text(due < Date().startOfDay ? "متأخرة" : Fmt.time(due))
                                .font(.caption)
                                .foregroundStyle(due < Date() ? .red : .secondary)
                        }
                    }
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
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("هذا الشهر").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.money(monthTotal)).font(.headline)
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

/// بطاقة الصلاة القادمة مع عد تنازلي
struct NextPrayerCard: View {
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.method, store: SharedStore.defaults) private var method: String = ""

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let calc = PrayerCalculator(config: PrayerConfig.load())
            let next = calc.nextPrayer(after: context.date)
            let current = calc.currentPrayer(at: context.date)
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("الصلاة القادمة").font(.caption).foregroundStyle(.white.opacity(0.8))
                    Text(next?.prayer.name ?? "-").font(.title.bold())
                    if let next {
                        Text(Fmt.time(next.date)).font(.subheadline)
                    }
                    if let current {
                        Text("الحالية: \(current.prayer.name)").font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                }
                Spacer()
                if let next {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("متبقي").font(.caption).foregroundStyle(.white.opacity(0.8))
                        Text(countdown(to: next.date, from: context.date))
                            .font(.title2.monospacedDigit().bold())
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding()
            .background(
                LinearGradient(colors: [Color(red: 0.18, green: 0.44, blue: 0.41), Color(red: 0.27, green: 0.55, blue: 0.5)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 20)
            )
        }
    }

    private func countdown(to date: Date, from now: Date) -> String {
        let s = max(0, Int(date.timeIntervalSince(now)))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}
