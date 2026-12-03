import SwiftUI
import SwiftData

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GoalItem.targetDate) private var goals: [GoalItem]
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var showNew = false
    @State private var editing: GoalItem?

    private var yearGoals: [GoalItem] { goals.filter { $0.year == year } }
    private var average: Double {
        yearGoals.isEmpty ? 0 : yearGoals.reduce(0) { $0 + $1.progress } / Double(yearGoals.count)
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { year -= 1 } label: { Image(systemName: "chevron.right") }
                    Spacer()
                    Text("أهداف \(String(year))").font(.headline)
                    Spacer()
                    Button { year += 1 } label: { Image(systemName: "chevron.left") }
                }
                .buttonStyle(.borderless)

                HStack(spacing: 20) {
                    ZStack {
                        RingProgress(progress: average / 100, color: .purple, lineWidth: 10)
                        VStack(spacing: 0) {
                            Text(Fmt.percent(average)).font(.title3.bold())
                            Text("الإجمالي").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("\(Fmt.localDigits(yearGoals.count)) أهداف", systemImage: "target")
                        Label("\(Fmt.localDigits(yearGoals.filter { $0.progress >= 100 }.count)) مكتملة", systemImage: "checkmark.seal")
                            .foregroundStyle(.green)
                        Label("\(Fmt.localDigits(yearGoals.filter { $0.progress < 100 && $0.targetDate < Date() }.count)) متأخرة", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                }
                .padding(.vertical, 6)
            }

            if yearGoals.isEmpty {
                Section { Text("لا توجد أهداف لهذه السنة. اضغط + لإضافة هدف.").foregroundStyle(.secondary) }
            } else {
                Section("الأهداف") {
                    ForEach(yearGoals) { goal in
                        GoalRow(goal: goal)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = goal }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(yearGoals[i]) }
                    }
                }
            }
        }
        .navigationTitle("الأهداف السنوية")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showNew) { GoalEditorView(goal: nil, defaultYear: year) }
        .sheet(item: $editing) { GoalEditorView(goal: $0, defaultYear: year) }
    }
}

struct GoalRow: View {
    let goal: GoalItem
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(goal.title).font(.headline)
                if goal.progress >= 100 { Image(systemName: "checkmark.seal.fill").foregroundStyle(.green) }
                Spacer()
                Text(Fmt.percent(goal.progress)).font(.subheadline.bold()).foregroundStyle(.purple)
            }
            if !goal.details.isEmpty {
                Text(goal.details).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            ProgressView(value: goal.progress, total: 100).tint(goal.progress >= 100 ? .green : .purple)
            Label("الموعد المستهدف: \(Fmt.shortDate(goal.targetDate))", systemImage: "flag")
                .font(.caption2)
                .foregroundStyle(goal.progress < 100 && goal.targetDate < Date() ? .orange : .secondary)
        }
        .padding(.vertical, 4)
    }
}

struct GoalEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let goal: GoalItem?
    let defaultYear: Int

    @State private var title = ""
    @State private var details = ""
    @State private var targetDate = Date()
    @State private var progress: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("الهدف", text: $title)
                    TextField("الوصف (اختياري)", text: $details, axis: .vertical).lineLimit(2...6)
                    DatePicker("التاريخ المستهدف", selection: $targetDate, displayedComponents: .date)
                }
                Section {
                    HStack {
                        Text("نسبة الإنجاز")
                        Spacer()
                        Text(Fmt.percent(progress)).bold().foregroundStyle(.purple)
                    }
                    Slider(value: $progress, in: 0...100, step: 5)
                        .tint(.purple)
                        .environment(\.layoutDirection, .leftToRight)
                    HStack {
                        ForEach([0.0, 25, 50, 75, 100], id: \.self) { v in
                            Button(Fmt.percent(v)) { progress = v }
                                .buttonStyle(.bordered)
                                .font(.caption)
                        }
                    }
                } header: {
                    Text("التقدم")
                }
                if let goal {
                    Section {
                        Button(role: .destructive) {
                            context.delete(goal)
                            dismiss()
                        } label: { Label("حذف الهدف", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(goal == nil ? "هدف جديد" : "تعديل الهدف")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let goal {
                    title = goal.title; details = goal.details; targetDate = goal.targetDate; progress = goal.progress
                } else {
                    var c = DateComponents(); c.year = defaultYear; c.month = 12; c.day = 31
                    targetDate = Calendar.current.date(from: c) ?? Date()
                }
            }
        }
    }

    private func save() {
        let year = Calendar.current.component(.year, from: targetDate)
        if let goal {
            goal.title = title; goal.details = details; goal.targetDate = targetDate
            goal.progress = progress; goal.year = year
        } else {
            context.insert(GoalItem(title: title, details: details, year: year, targetDate: targetDate, progress: progress))
        }
        dismiss()
    }
}
