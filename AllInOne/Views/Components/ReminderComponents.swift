import SwiftUI

/// صف اختيار النغمة، موحد لكل التنبيهات في التطبيق
struct SoundRow: View {
    var title = "النغمة"
    var kind: SoundPickerView.Kind = .reminder
    @Binding var selection: String

    var body: some View {
        NavigationLink {
            SoundPickerView(kind: kind, selection: $selection)
        } label: {
            LabeledContent(title, value: SoundLibrary.title(for: selection))
        }
    }
}

/// اختيار أيام الأسبوع بأزرار دائرية (السبت أولاً)
struct WeekdayPicker: View {
    @Binding var days: Set<Int>

    private static let order = [7, 1, 2, 3, 4, 5, 6]
    private static let names = ["أحد", "اثن", "ثلا", "أرب", "خمي", "جمع", "سبت"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.order, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    withAnimation(Theme.bouncy) {
                        if on { days.remove(day) } else { days.insert(day) }
                    }
                } label: {
                    Text(Self.names[day - 1])
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? Theme.accent : Color.secondary.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: days)
        .padding(.vertical, 4)
    }
}

/// اختيار أوقات التنبيه: في وقت الموعد، قبله بدقائق أو ساعات أو أيام (يمكن اختيار أكثر من واحد)
struct AlertLeadsView: View {
    @Binding var leads: [Int]
    @State private var amount = 1
    @State private var unit: AlertLead.Unit = .days

    private var options: [Int] {
        Array(Set(AlertLead.presets + leads)).sorted()
    }

    var body: some View {
        List {
            Section {
                ForEach(options, id: \.self) { lead in
                    Button { toggle(lead) } label: {
                        HStack {
                            Text(AlertLead.title(lead, digits: Fmt.localDigits)).foregroundStyle(Color.primary)
                            Spacer()
                            if leads.contains(lead) {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            } footer: {
                Text("اختر واحد أو أكثر. مثلاً: قبل يوم، ومرة ثانية في وقت الموعد.")
            }

            Section("وقت مخصص") {
                Stepper("قبل \(AlertLead.duration(amount * unit.rawValue, digits: Fmt.localDigits))", value: $amount, in: 1...60)
                Picker("الوحدة", selection: $unit) {
                    ForEach(AlertLead.Unit.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Button("إضافة هذا التنبيه") {
                    let lead = amount * unit.rawValue
                    if !leads.contains(lead) { toggle(lead) }
                }
            }
        }
        .navigationTitle("وقت التنبيه")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ lead: Int) {
        withAnimation(Theme.spring) {
            if let index = leads.firstIndex(of: lead) {
                if leads.count > 1 { leads.remove(at: index) }   // لازم يبقى تنبيه واحد على الأقل
            } else {
                leads = (leads + [lead]).sorted()
            }
        }
    }

    static func summary(_ leads: [Int]) -> String {
        leads.sorted().map { AlertLead.title($0, digits: Fmt.localDigits) }.joined(separator: "، ")
    }
}

/// قائمة منسدلة لتنبيه مسبق واحد بالدقائق (0 = بدون)
struct PreAlertPicker: View {
    let title: String
    @Binding var minutes: Int
    var choices = [5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        Picker(title, selection: $minutes) {
            Text("بدون").tag(0)
            ForEach(choices, id: \.self) { m in
                Text("قبل \(AlertLead.duration(m, digits: Fmt.localDigits))").tag(m)
            }
        }
    }
}
