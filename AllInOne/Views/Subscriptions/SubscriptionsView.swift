import SwiftUI
import SwiftData

struct SubscriptionsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SubscriptionItem.name) private var subs: [SubscriptionItem]
    @State private var showNew = false
    @State private var editing: SubscriptionItem?

    private var sorted: [SubscriptionItem] { subs.sorted { $0.nextRenewal < $1.nextRenewal } }
    private var monthly: Double { subs.reduce(0) { $0 + $1.monthlyCost } }
    private var yearly: Double { subs.reduce(0) { $0 + $1.yearlyCost } }

    var body: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading) {
                        Text("شهرياً").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.money(monthly)).font(.title3.bold())
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("سنوياً").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.money(yearly)).font(.title3.bold())
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("العدد").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.localDigits(subs.count)).font(.title3.bold())
                    }
                }
                .padding(.vertical, 4)
            } footer: {
                Text("الاشتراك السنوي يُحسب شهرياً بقسمة سعره على ١٢.")
            }

            if subs.isEmpty {
                Section { Text("لا توجد اشتراكات. اضغط + لإضافة اشتراك.").foregroundStyle(.secondary) }
            } else {
                Section("حسب أقرب تجديد") {
                    ForEach(sorted) { sub in
                        SubscriptionRow(sub: sub)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = sub }
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let s = sorted[i]
                            NotificationManager.shared.cancelSubscription(s)
                            context.delete(s)
                        }
                    }
                }
            }
        }
        .navigationTitle("الاشتراكات")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showNew) { SubscriptionEditorView(sub: nil) }
        .sheet(item: $editing) { SubscriptionEditorView(sub: $0) }
    }
}

struct SubscriptionRow: View {
    let sub: SubscriptionItem

    private var daysLeft: Int {
        Calendar.current.dateComponents([.day], from: Date().startOfDay, to: sub.nextRenewal.startOfDay).day ?? 0
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(String(sub.name.prefix(1)))
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.blue.gradient, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(sub.name).font(.headline)
                Text("\(sub.cycle.title) • يتجدد \(Fmt.shortDate(sub.nextRenewal))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.money(sub.price)).font(.subheadline.bold())
                Text(daysLeft == 0 ? "اليوم" : "بعد \(Fmt.localDigits(daysLeft)) يوم")
                    .font(.caption2)
                    .foregroundStyle(daysLeft <= sub.remindDaysBefore ? .orange : .secondary)
            }
        }
    }
}

struct SubscriptionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let sub: SubscriptionItem?

    @State private var name = ""
    @State private var price: Double = 0
    @State private var cycle: BillingCycle = .monthly
    @State private var renewal = Date()
    @State private var remindDays = 2
    @State private var remindTime = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var sound = "default"
    @State private var loaded = false
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("اسم الاشتراك (مثل: Netflix)", text: $name)
                    AmountField(title: "السعر", value: $price)
                    Picker("دورة الدفع", selection: $cycle) {
                        ForEach(BillingCycle.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("تاريخ التجديد", selection: $renewal, displayedComponents: .date)
                }
                Section {
                    Stepper(remindDays == 0 ? "التذكير: يوم التجديد" : "التذكير قبل \(AlertLead.duration(remindDays * 1440, digits: Fmt.localDigits))",
                            value: $remindDays, in: 0...30)
                    DatePicker("وقت التذكير", selection: $remindTime, displayedComponents: .hourAndMinute)
                    SoundRow(selection: $sound)
                } footer: {
                    Text("يصلك إشعار قبل موعد التجديد بعدد الأيام المحدد، في الوقت والنغمة اللي تختارها.")
                }
                Section {
                    TextField("ملاحظات (اختياري)", text: $notes, axis: .vertical)
                }
                if let sub {
                    Section {
                        Button(role: .destructive) {
                            NotificationManager.shared.cancelSubscription(sub)
                            context.delete(sub)
                            dismiss()
                        } label: { Label("حذف الاشتراك", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(sub == nil ? "اشتراك جديد" : "تعديل الاشتراك")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || price <= 0)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let sub {
                    sound = sub.soundName
                    remindTime = Calendar.current.date(bySettingHour: sub.remindMinuteOfDay / 60,
                                                       minute: sub.remindMinuteOfDay % 60, second: 0, of: Date()) ?? remindTime
                    name = sub.name; price = sub.price; cycle = sub.cycle
                    renewal = sub.renewalDate; remindDays = sub.remindDaysBefore; notes = sub.notes
                }
            }
        }
    }

    private func save() {
        let item: SubscriptionItem
        if let sub {
            item = sub
            item.name = name; item.price = price; item.cycle = cycle
            item.renewalDate = renewal; item.remindDaysBefore = remindDays; item.notes = notes
        } else {
            item = SubscriptionItem(name: name, price: price, cycle: cycle, renewalDate: renewal,
                                    remindDaysBefore: remindDays, notes: notes)
            context.insert(item)
        }
        let hm = Calendar.current.dateComponents([.hour, .minute], from: remindTime)
        item.remindMinuteOfDay = (hm.hour ?? 9) * 60 + (hm.minute ?? 0)
        item.soundName = sound
        NotificationManager.shared.scheduleSubscription(item)
        dismiss()
    }
}
