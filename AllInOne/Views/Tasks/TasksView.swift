import SwiftUI
import SwiftData

struct TasksView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case today = "اليوم", upcoming = "القادمة", done = "المكتملة"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.createdAt, order: .reverse) private var tasks: [TaskItem]
    @State private var filter: Filter = .today
    @State private var editing: TaskItem?
    @State private var showNew = false

    private var filtered: [TaskItem] {
        let startToday = Date().startOfDay
        let endToday = Calendar.current.date(byAdding: .day, value: 1, to: startToday) ?? startToday
        switch filter {
        case .today:
            return tasks.filter { !$0.isDone && ($0.dueDate.map { $0 < endToday } ?? false) }
                .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        case .upcoming:
            return tasks.filter { !$0.isDone && ($0.dueDate.map { $0 >= endToday } ?? true) }
                .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        case .done:
            return tasks.filter { $0.isDone }
                .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("التصنيف", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding()

                if filtered.isEmpty {
                    EmptyStateView(icon: "checklist", title: "لا توجد مهام",
                                   message: filter == .done ? "المهام المكتملة تظهر هنا" : "اضغط + لإضافة مهمة جديدة")
                    Spacer()
                } else {
                    List {
                        ForEach(filtered) { task in
                            TaskRow(task: task)
                                .contentShape(Rectangle())
                                .onTapGesture { editing = task }
                        }
                        .onDelete { offsets in
                            for i in offsets {
                                let task = filtered[i]
                                NotificationManager.shared.cancelTask(task)
                                context.delete(task)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .background(Theme.background)
            .navigationTitle("المهام")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNew) { TaskEditorView(task: nil) }
            .sheet(item: $editing) { TaskEditorView(task: $0) }
        }
    }
}

struct TaskRow: View {
    @Bindable var task: TaskItem

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(Theme.spring) {
                    task.toggleDone()
                }
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.isDone ? .green : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: task.isDone)
            }
            .buttonStyle(PressableStyle())
            .sensoryFeedback(.success, trigger: task.isDone) { _, done in done }

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                HStack(spacing: 8) {
                    if let due = task.dueDate {
                        Label(Fmt.dateTime(due), systemImage: "calendar")
                            .foregroundStyle(!task.isDone && due < Date() ? .red : .secondary)
                    }
                    if task.hasReminder, task.reminderDate != nil {
                        Image(systemName: "bell.fill").foregroundStyle(.orange)
                    }
                    if task.repeatRule != .none {
                        Label(task.repeatRule == .custom ? Fmt.weekdays(task.repeatDays) : task.repeatRule.title,
                              systemImage: "repeat")
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}

struct TaskEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let task: TaskItem?
    /// موعد مبدئي للمهمة الجديدة (من التقويم)
    var initialDate: Date? = nil

    @State private var title = ""
    @State private var notes = ""
    @State private var hasDue = true
    @State private var dueDate = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    @State private var hasReminder = true
    @State private var leads: [Int] = [0]
    @State private var sound = "default"
    @State private var rule: RepeatRule = .none
    @State private var days: Set<Int> = []
    @State private var loaded = false

    private var hasDate: Bool { hasDue || hasReminder }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && !(hasDate && rule == .custom && days.isEmpty)
    }

    /// أول موعد فعلي (في "أيام محددة" ينتقل لأول يوم مختار)
    private var firstDate: Date {
        let base = ReminderPlanner.floorToMinute(dueDate)
        let rec = Recurrence(rule: rule, weekdays: days, anchor: base)
        return rec.next(after: base.addingTimeInterval(-1)) ?? base
    }

    private var keepsAnchor: Bool {
        guard let task, let base = task.baseDate, task.repeatAnchor != nil else { return false }
        return base == firstDate && task.repeatRule == rule && task.repeatDays == days
    }

    private var nextAlert: Date? {
        let anchor = keepsAnchor ? (task?.repeatAnchor ?? firstDate) : firstDate
        let rec = Recurrence(rule: rule, weekdays: days, anchor: anchor)
        return ReminderPlanner.plan(base: firstDate, recurrence: rec, leads: leads, now: Date()).first?.fire
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("عنوان المهمة", text: $title)
                    TextField("ملاحظات (اختياري)", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }
                Section("الموعد") {
                    Toggle("تاريخ الاستحقاق", isOn: $hasDue)
                    if hasDate {
                        DatePicker(hasDue ? "الموعد" : "وقت التذكير", selection: $dueDate)
                    }
                }
                if hasDate {
                    Section {
                        Picker("التكرار", selection: $rule) {
                            ForEach(RepeatRule.allCases) { Text($0.title).tag($0) }
                        }
                        if rule == .custom { WeekdayPicker(days: $days) }
                    } header: {
                        Text("التكرار")
                    } footer: {
                        if rule != .none {
                            Text(rule == .custom && days.isEmpty
                                 ? "اختر يوم واحد على الأقل."
                                 : "لما تنجز المهمة تتسجل مكتملة، وينتقل موعدها للمرة القادمة.")
                        }
                    }
                }
                Section {
                    Toggle("تذكير بإشعار", isOn: $hasReminder)
                    if hasReminder {
                        NavigationLink {
                            AlertLeadsView(leads: $leads)
                        } label: {
                            LabeledContent("وقت التنبيه", value: AlertLeadsView.summary(leads))
                        }
                        SoundRow(selection: $sound)
                    }
                } header: {
                    Text("التذكير")
                } footer: {
                    if hasReminder {
                        if let nextAlert {
                            Text("التنبيه القادم: \(Fmt.dayMonth(nextAlert)) \(Fmt.time(nextAlert))")
                        } else {
                            Text("وقت التنبيه مضى، فلن يصلك إشعار. غيّر الموعد أو وقت التنبيه.").foregroundStyle(.red)
                        }
                    }
                }
                if let task {
                    Section {
                        Button(role: .destructive) {
                            NotificationManager.shared.cancelTask(task)
                            context.delete(task)
                            dismiss()
                        } label: {
                            Label("حذف المهمة", systemImage: "trash")
                        }
                    }
                }
            }
            .animation(Theme.spring, value: rule)
            .navigationTitle(task == nil ? "مهمة جديدة" : "تعديل المهمة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }.disabled(!canSave)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        // onAppear يتكرر عند الرجوع من شاشة النغمات، فلا نمسح ما اختاره المستخدم
        guard !loaded else { return }
        loaded = true
        guard let task else {
            if let initialDate { dueDate = initialDate }
            return
        }
        title = task.title
        notes = task.notes
        hasDue = task.dueDate != nil
        if let base = task.baseDate { dueDate = base }
        hasReminder = task.hasReminder
        leads = task.alertLeads
        sound = task.soundName
        rule = task.repeatRule
        days = task.repeatDays
    }

    private func save() {
        let first = firstDate
        let keep = keepsAnchor
        let item = task ?? TaskItem(title: "")
        item.title = title.trimmingCharacters(in: .whitespaces)
        item.notes = notes
        item.dueDate = hasDue ? first : nil
        item.hasReminder = hasReminder
        item.reminderDate = hasReminder ? first : nil
        item.alertsText = AlertLead.encode(leads)
        item.soundName = sound
        item.repeatRaw = (hasDate ? rule : .none).rawValue
        item.repeatDaysText = rule == .custom ? AlertLead.encode(Array(days)) : ""
        if !keep { item.repeatAnchor = hasDate && rule != .none ? first : nil }
        if task == nil { context.insert(item) }
        NotificationManager.shared.scheduleTask(item)
        dismiss()
    }
}
