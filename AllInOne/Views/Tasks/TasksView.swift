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
                    task.isDone.toggle()
                    task.completedAt = task.isDone ? Date() : nil
                    NotificationManager.shared.scheduleTask(task)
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

    @State private var title = ""
    @State private var notes = ""
    @State private var hasDue = true
    @State private var dueDate = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    @State private var hasReminder = true
    @State private var reminderDate = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    @State private var reminderTouched = false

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
                    if hasDue {
                        DatePicker("الموعد", selection: $dueDate)
                            .onChange(of: dueDate) { _, newValue in
                                if !reminderTouched { reminderDate = newValue }
                            }
                    }
                }
                Section("التذكير") {
                    Toggle("تذكير بإشعار", isOn: $hasReminder)
                    if hasReminder {
                        DatePicker("وقت التذكير", selection: $reminderDate, in: Date()...)
                            .onChange(of: reminderDate) { _, _ in reminderTouched = true }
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
            .navigationTitle(task == nil ? "مهمة جديدة" : "تعديل المهمة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let task else { return }
        title = task.title
        notes = task.notes
        hasDue = task.dueDate != nil
        if let d = task.dueDate { dueDate = d }
        hasReminder = task.hasReminder
        if let r = task.reminderDate { reminderDate = r; reminderTouched = true }
    }

    private func save() {
        let item = task ?? TaskItem(title: "")
        item.title = title.trimmingCharacters(in: .whitespaces)
        item.notes = notes
        item.dueDate = hasDue ? dueDate : nil
        item.hasReminder = hasReminder
        item.reminderDate = hasReminder ? reminderDate : nil
        if task == nil { context.insert(item) }
        NotificationManager.shared.scheduleTask(item)
        dismiss()
    }
}
