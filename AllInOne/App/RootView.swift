import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var tasks: [TaskItem]
    @State private var selection = 0

    /// بصمة نصية للمهام حتى نعرف متى نحدّث الويدجت
    private var tasksSignature: String {
        tasks.map { "\($0.uid)|\($0.title)|\($0.isDone)|\($0.dueDate?.timeIntervalSince1970 ?? 0)" }.joined(separator: ";")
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
        .onChange(of: tasksSignature) { _, _ in
            AppSync.updateWidget(tasks: tasks)
        }
    }
}

/// شاشة "المزيد": بقية الأقسام
struct MoreView: View {
    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    tile("الملاحظات", "note.text", .orange) { NotesView() }
                    tile("المصاريف", "creditcard", .green) { ExpensesView() }
                    tile("الأهداف السنوية", "target", .purple) { GoalsView() }
                    tile("الاشتراكات", "repeat.circle", .blue) { SubscriptionsView() }
                    tile("المنبه", "alarm", .red) { AlarmsView() }
                    tile("الحاسبة", "plus.forwardslash.minus", .gray) { CalculatorView() }
                    tile("القبلة", "location.north.line", .teal) { QiblaView() }
                    tile("المساعد الذكي", "sparkles", .indigo) { AssistantView() }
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
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
            }
            .background(Theme.background)
            .navigationTitle("المزيد")
        }
    }

    private func tile<Destination: View>(_ title: String, _ icon: String, _ color: Color,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}
