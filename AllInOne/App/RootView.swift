import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var tasks: [TaskItem]
    @Query private var expenses: [ExpenseItem]
    @AppStorage(AppKeys.monthlyBudget) private var budget: Double = 0
    @State private var selection = 0

    /// بصمة نصية للمهام حتى نعرف متى نحدّث الويدجت
    private var tasksSignature: String {
        tasks.map { "\($0.uid)|\($0.title)|\($0.isDone)|\($0.dueDate?.timeIntervalSince1970 ?? 0)|\($0.repeatRaw)|\($0.repeatDaysText)" }.joined(separator: ";")
    }

    private var expensesSignature: String {
        expenses.map { "\($0.amount)|\($0.categoryRaw)|\($0.date.timeIntervalSince1970)" }.joined(separator: ";") + "|\(budget)"
    }

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selectedTab: $selection)
                .tabItem { Label("الرئيسية", systemImage: "house") }
                .tag(0)
            TasksView()
                .tabItem { Label("المهام", systemImage: "checklist") }
                .tag(1)
            PrayerView()
                .tabItem { Label("الصلاة", systemImage: "moon.stars") }
                .tag(2)
            CalendarView()
                .tabItem { Label("التقويم", systemImage: "calendar") }
                .tag(3)
            MoreView()
                .tabItem { Label("المزيد", systemImage: "square.grid.2x2") }
                .tag(4)
        }
        .task {
            await NotificationManager.shared.requestAuthorization()
            await AppSync.refreshAll(context: context)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await AppSync.refreshAll(context: context) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .onChange(of: tasksSignature) { _, _ in
            AppSync.updateWidget(tasks: tasks)
        }
        .onChange(of: expensesSignature) { _, _ in
            AppSync.updateExpensesWidget(expenses: expenses)
        }
    }
}

/// شاشة "المزيد": بقية الأقسام
struct MoreView: View {
    @Namespace private var zoom
    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    tile("الملاحظات", "note.text", .orange) { NotesView() }.appearAnimation(index: 0)
                    tile("المصاريف", "creditcard", .green) { ExpensesView() }.appearAnimation(index: 1)
                    tile("الأهداف السنوية", "target", .purple) { GoalsView() }.appearAnimation(index: 2)
                    tile("الاشتراكات", "repeat.circle", .blue) { SubscriptionsView() }.appearAnimation(index: 3)
                    tile("المنبه", "alarm", .red) { AlarmsView() }.appearAnimation(index: 4)
                    tile("الحاسبة", "plus.forwardslash.minus", .gray) { CalculatorView() }.appearAnimation(index: 5)
                    tile("الزكاة", "banknote", .mint) { ZakatView() }.appearAnimation(index: 6)
                    tile("الأذكار", "book.closed", .brown) { AdhkarView() }.appearAnimation(index: 7)
                    tile("القبلة", "location.north.line", .teal) { QiblaView() }.appearAnimation(index: 8)
                    tile("المساعد الذكي", "sparkles", .indigo) { AssistantView() }.appearAnimation(index: 9)
                }
                .padding()

                NavigationLink {
                    SettingsView()
                } label: {
                    HStack {
                        Image(systemName: "gearshape")
                        Text("الإعدادات")
                        Spacer()
                        Image(systemName: "chevron.left").font(.footnote).foregroundStyle(.tertiary)
                    }
                    .padding()
                    .cardSurface(cornerRadius: 16)
                }
                .buttonStyle(PressableStyle())
                .padding(.horizontal)
            }
            .background(Theme.background)
            .navigationTitle("المزيد")
        }
    }

    private func tile<Destination: View>(_ title: String, _ icon: String, _ color: Color,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination().zoomDestination(id: title, in: zoom)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(
                        LinearGradient(colors: [color.opacity(0.75), color], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .shadow(color: color.opacity(0.35), radius: 6, x: 0, y: 3)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .cardSurface()
            .zoomSource(id: title, in: zoom)
        }
        .buttonStyle(PressableStyle())
    }
}
