import SwiftUI
import WidgetKit

/// تعديل التاريخ الهجري بيوم أو أكثر حسب إعلان الهلال
struct HijriOffsetStepper: View {
    @AppStorage(SharedStore.Keys.hijriOffset, store: SharedStore.defaults) private var offset = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Stepper("تعديل الهجري: \(label)", value: $offset, in: -3...3)
            Text("اليوم: \(Fmt.hijri(Date())) هـ").font(.caption).foregroundStyle(.secondary).id(offset)
        }
        .onChange(of: offset) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
    }

    private var label: String {
        if offset == 0 { return "بدون" }
        return (offset > 0 ? "زيادة " : "نقص ") + AlertLead.duration(abs(offset) * 1440, digits: Fmt.localDigits)
    }
}

/// تحويل بين الهجري والميلادي في الاتجاهين
struct DateConverterView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    private var hijriCalendar: Calendar {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.locale = Fmt.locale
        return c
    }

    /// نفس التاريخ لكن معروض بعد تعديل المستخدم للهجري
    private var hijriBinding: Binding<Date> {
        Binding(get: { HijriDate.adjusted(date) }, set: { date = HijriDate.original($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("ميلادي") {
                    DatePicker("التاريخ", selection: $date, displayedComponents: .date)
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                    Text(Fmt.fullDate(date)).font(.headline)
                }
                Section("هجري") {
                    DatePicker("التاريخ الهجري", selection: hijriBinding, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .environment(\.calendar, hijriCalendar)
                    Text(Fmt.hijri(date) + " هـ").font(.headline)
                }
                Section {
                    HijriOffsetStepper()
                } footer: {
                    Text("إذا كان التاريخ الهجري عندك يسبق أو يتأخر عن المعلن في بلدك، عدّله من هنا ويتغير في كل التطبيق والويدجت.")
                }
            }
            .navigationTitle("هجري وميلادي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
    }
}
