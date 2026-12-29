import SwiftUI
import SwiftData
import Charts

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ExpenseItem.date, order: .reverse) private var expenses: [ExpenseItem]
    @AppStorage(AppKeys.monthlyBudget) private var budget: Double = 0
    @AppStorage(AppKeys.budgetWarnPercent) private var warnPercent: Double = 80

    @State private var month = Date()
    @State private var showNew = false
    @State private var editing: ExpenseItem?
    @State private var showBudget = false

    private var monthExpenses: [ExpenseItem] {
        expenses.filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
    }
    private var monthTotal: Double { monthExpenses.reduce(0) { $0 + $1.amount } }
    private var todayTotal: Double { expenses.filter { $0.date.isSameDay(Date()) }.reduce(0) { $0 + $1.amount } }
    private var isCurrentMonth: Bool { Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) }

    struct DayGroup: Identifiable {
        let day: Date
        let items: [ExpenseItem]
        var id: Date { day }
    }

    private var groupedByDay: [DayGroup] {
        let groups = Dictionary(grouping: monthExpenses) { $0.date.startOfDay }
        return groups.keys.sorted(by: >).map { DayGroup(day: $0, items: groups[$0] ?? []) }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { shiftMonth(-1) } label: { Image(systemName: "chevron.right") }
                    Spacer()
                    Text(Fmt.monthYear(month)).font(.headline)
                    Spacer()
                    Button { shiftMonth(1) } label: { Image(systemName: "chevron.left") }
                        .disabled(isCurrentMonth)
                }
                .buttonStyle(.borderless)

                summary
            }

            Section {
                NavigationLink {
                    ExpenseReportView(month: month, expenses: monthExpenses)
                } label: {
                    Label("التقرير حسب الفئة", systemImage: "chart.pie")
                }
                NavigationLink {
                    ApplePaySetupView()
                } label: {
                    Label("تسجيل Apple Pay تلقائياً", systemImage: "wave.3.right.circle")
                }
            }

            if groupedByDay.isEmpty {
                Section {
                    Text("لا توجد مصاريف في هذا الشهر").foregroundStyle(.secondary)
                }
            }

            ForEach(groupedByDay) { group in
                Section {
                    ForEach(group.items) { e in
                        ExpenseRow(expense: e)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = e }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(group.items[i]) }
                    }
                } header: {
                    HStack {
                        Text(Fmt.dayMonth(group.day))
                        Spacer()
                        Text(Fmt.money(group.items.reduce(0) { $0 + $1.amount }))
                    }
                }
            }
        }
        .navigationTitle("المصاريف")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button { showBudget = true } label: { Label("الميزانية الشهرية", systemImage: "banknote") }
            }
        }
        .sheet(isPresented: $showNew) { ExpenseEditorView(expense: nil) }
        .sheet(item: $editing) { ExpenseEditorView(expense: $0) }
        .sheet(isPresented: $showBudget) { BudgetSettingsView() }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if isCurrentMonth {
                    VStack(alignment: .leading) {
                        Text("اليوم").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.money(todayTotal)).font(.title3.bold())
                    }
                    Spacer()
                }
                VStack(alignment: .leading) {
                    Text("مجموع الشهر").font(.caption).foregroundStyle(.secondary)
                    Text(Fmt.money(monthTotal)).font(.title3.bold())
                }
                Spacer()
            }
            if budget > 0 {
                let ratio = monthTotal / budget
                ProgressView(value: min(ratio, 1))
                    .tint(ratio >= 1 ? .red : ratio * 100 >= warnPercent ? .orange : .green)
                HStack {
                    Text("الميزانية: \(Fmt.money(budget))")
                    Spacer()
                    Text(ratio >= 1 ? "تجاوزت بـ \(Fmt.money(monthTotal - budget))" : "المتبقي: \(Fmt.money(budget - monthTotal))")
                        .foregroundStyle(ratio >= 1 ? .red : .secondary)
                }
                .font(.caption)
            } else {
                Button("حدد ميزانية شهرية") { showBudget = true }.font(.caption).buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }

    private func shiftMonth(_ v: Int) {
        month = Calendar.current.date(byAdding: .month, value: v, to: month) ?? month
    }
}

struct ExpenseRow: View {
    let expense: ExpenseItem
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: expense.category.symbol)
                .foregroundStyle(Theme.color(for: expense.category))
                .frame(width: 36, height: 36)
                .background(Theme.color(for: expense.category).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.category.title)
                if !expense.note.isEmpty {
                    Text(expense.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Text(Fmt.money(expense.amount)).font(.body.monospacedDigit().weight(.semibold))
        }
    }
}

struct ExpenseEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let expense: ExpenseItem?

    @State private var amount: Double = 0
    @State private var category: ExpenseCategory = .food
    @State private var date = Date()
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("المبلغ") {
                    AmountField(title: "0.000", value: $amount)
                        .font(.title.bold())
                }
                Section("الفئة") {
                    Picker("الفئة", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { c in
                            Label(c.title, systemImage: c.symbol).tag(c)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    DatePicker("التاريخ", selection: $date)
                    TextField("ملاحظة (اختياري)", text: $note)
                }
                if let expense {
                    Section {
                        Button(role: .destructive) {
                            context.delete(expense)
                            dismiss()
                        } label: { Label("حذف", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(expense == nil ? "مصروف جديد" : "تعديل المصروف")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }.disabled(amount <= 0)
                }
            }
            .onAppear {
                if let expense {
                    amount = expense.amount
                    category = expense.category
                    date = expense.date
                    note = expense.note
                }
            }
        }
    }

    private func save() {
        if let expense {
            expense.amount = amount
            expense.category = category
            expense.date = date
            expense.note = note
        } else {
            context.insert(ExpenseItem(amount: amount, category: category, date: date, note: note))
        }
        try? context.save()
        BudgetMonitor.check(context: context)
        dismiss()
    }
}

/// مراقبة الميزانية وإرسال تنبيه عند الاقتراب منها أو تجاوزها
enum BudgetMonitor {
    @MainActor
    static func check(context: ModelContext) {
        let defaults = UserDefaults.standard
        let budget = defaults.double(forKey: AppKeys.monthlyBudget)
        guard budget > 0 else { return }
        let warn = defaults.double(forKey: AppKeys.budgetWarnPercent)
        let all = (try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []
        let total = all.filter { Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
        let ratio = total / budget * 100
        let comps = Calendar.current.dateComponents([.year, .month], from: Date())
        let monthKey = "\(comps.year ?? 0)-\(comps.month ?? 0)"
        let last = defaults.string(forKey: AppKeys.lastBudgetAlert) ?? ""

        if ratio >= 100, last != "\(monthKey)-100" {
            defaults.set("\(monthKey)-100", forKey: AppKeys.lastBudgetAlert)
            NotificationManager.shared.notifyNow(id: "budget-\(monthKey)-100", title: "تجاوزت الميزانية ⚠️",
                body: "مصاريف هذا الشهر \(Fmt.money(total)) من أصل \(Fmt.money(budget)).")
        } else if ratio >= warn, ratio < 100, last != "\(monthKey)-warn", last != "\(monthKey)-100" {
            defaults.set("\(monthKey)-warn", forKey: AppKeys.lastBudgetAlert)
            NotificationManager.shared.notifyNow(id: "budget-\(monthKey)-warn", title: "الميزانية قربت تخلص",
                body: "صرفت \(Fmt.percent(ratio)) من ميزانية الشهر. المتبقي \(Fmt.money(budget - total)).")
        }
    }
}

struct BudgetSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppKeys.monthlyBudget) private var budget: Double = 0
    @AppStorage(AppKeys.budgetWarnPercent) private var warnPercent: Double = 80
    @AppStorage(AppKeys.expenseSound) private var alertSound = "default"
    @State private var value: Double = 0
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(title: "مثال: 300", value: $value)
                } header: {
                    Text("الميزانية الشهرية")
                } footer: {
                    Text("اتركها صفر لإلغاء الميزانية.")
                }
                Section("التنبيه عند") {
                    Stepper("\(Fmt.percent(warnPercent)) من الميزانية", value: $warnPercent, in: 50...95, step: 5)
                }
                Section {
                    SoundRow(selection: $alertSound)
                } footer: {
                    Text("لتنبيه الميزانية، وإشعار تسجيل دفعات Apple Pay.")
                }
            }
            .navigationTitle("الميزانية")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        budget = value
                        UserDefaults.standard.removeObject(forKey: AppKeys.lastBudgetAlert)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                value = budget
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ExpenseReportView: View {
    let month: Date
    let expenses: [ExpenseItem]

    struct CategoryTotal: Identifiable {
        let category: ExpenseCategory
        let total: Double
        var id: String { category.rawValue }
    }

    private var totals: [CategoryTotal] {
        ExpenseCategory.allCases.map { c in
            CategoryTotal(category: c, total: expenses.filter { $0.category == c }.reduce(0) { $0 + $1.amount })
        }
        .filter { $0.total > 0 }
        .sorted { $0.total > $1.total }
    }
    private var sum: Double { totals.reduce(0) { $0 + $1.total } }

    var body: some View {
        List {
            if totals.isEmpty {
                Text("لا توجد بيانات لهذا الشهر").foregroundStyle(.secondary)
            } else {
                Section {
                    Chart(totals) { item in
                        SectorMark(angle: .value("المبلغ", item.total), innerRadius: .ratio(0.6), angularInset: 2)
                            .foregroundStyle(Theme.color(for: item.category))
                            .cornerRadius(4)
                    }
                    .frame(height: 220)
                    .overlay {
                        VStack {
                            Text("المجموع").font(.caption).foregroundStyle(.secondary)
                            Text(Fmt.money(sum)).font(.headline)
                        }
                    }
                    .padding(.vertical)
                }
                Section("حسب الفئة") {
                    ForEach(totals) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(item.category.title, systemImage: item.category.symbol)
                                    .foregroundStyle(Theme.color(for: item.category))
                                Spacer()
                                Text(Fmt.money(item.total)).bold()
                                Text(Fmt.percent(item.total / sum * 100)).font(.caption).foregroundStyle(.secondary)
                            }
                            ProgressView(value: item.total / sum).tint(Theme.color(for: item.category))
                        }
                    }
                }
                Section("إحصائيات") {
                    let days = Double(max(1, daysElapsed))
                    LabeledContent("متوسط الصرف اليومي", value: Fmt.money(sum / days))
                    LabeledContent("عدد العمليات", value: Fmt.localDigits(expenses.count))
                    if let maxItem = expenses.max(by: { $0.amount < $1.amount }) {
                        LabeledContent("أكبر مصروف", value: "\(Fmt.money(maxItem.amount)) (\(maxItem.category.title))")
                    }
                }
            }
        }
        .navigationTitle("تقرير \(Fmt.monthYear(month))")
    }

    private var daysElapsed: Int {
        let cal = Calendar.current
        if cal.isDate(month, equalTo: Date(), toGranularity: .month) {
            return cal.component(.day, from: Date())
        }
        return cal.range(of: .day, in: .month, for: month)?.count ?? 30
    }
}
