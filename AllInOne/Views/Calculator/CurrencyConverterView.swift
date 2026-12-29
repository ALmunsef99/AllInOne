import SwiftUI

struct CurrencyConverterView: View {
    /// رقم من الحاسبة لبدء التحويل به
    var initialAmount: Double = 0

    @ObservedObject private var rates = RatesService.shared
    @AppStorage("converter.from") private var from = "OMR"
    @AppStorage("converter.to") private var to = "AED"
    @State private var amount: Double = 1

    var body: some View {
        Form {
            Section {
                AmountField(title: "المبلغ", value: $amount)
                    .font(.title.bold())
                currencyPicker("من", selection: $from)
                Button {
                    withAnimation(Theme.spring) { (from, to) = (to, from) }
                } label: {
                    Label("تبديل", systemImage: "arrow.up.arrow.down").frame(maxWidth: .infinity)
                }
                currencyPicker("إلى", selection: $to)
            }

            Section {
                if let result = rates.table.convert(amount, from: from, to: to) {
                    Text("\(Self.format(result, to)) \(name(to))")
                        .font(.title2.bold())
                        .contentTransition(.numericText(value: result))
                    if let one = rates.table.convert(1, from: from, to: to) {
                        Text("١ \(name(from)) = \(Fmt.number(one, maxFraction: 4)) \(name(to))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("سعر هذه العملة يحتاج إنترنت لأول مرة. اضغط تحديث.").foregroundStyle(.secondary)
                }
            } header: {
                Text("النتيجة")
            }

            Section("نفس المبلغ بعملات ثانية") {
                ForEach(CurrencyInfo.all.filter { $0.id != from && $0.id != to }) { c in
                    if let value = rates.table.convert(amount, from: from, to: c.id) {
                        HStack {
                            Text("\(c.flag) \(c.name)")
                            Spacer()
                            Text(Self.format(value, c.id)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }

            Section {
                Button {
                    Task { await rates.refresh() }
                } label: {
                    HStack {
                        Label("تحديث الأسعار", systemImage: "arrow.clockwise")
                        if rates.isLoading { Spacer(); ProgressView() }
                    }
                }
                .disabled(rates.isLoading)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(rates.hasLiveRates ? "أسعار يوم \(rates.table.date)." : "أسعار ثابتة لعملات الخليج والدولار. اتصل بالإنترنت لبقية العملات.")
                    if rates.failed { Text("تعذر التحديث، نستخدم آخر أسعار محفوظة.").foregroundStyle(.orange) }
                    Text("هذه أسعار السوق، والبنك أو الصراف قد يضيف فرقاً.")
                }
            }
        }
        .animation(Theme.spring, value: amount)
        .onAppear { if initialAmount > 0 { amount = initialAmount } }
        .task { await rates.refreshIfNeeded() }
    }

    private func currencyPicker(_ title: String, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            ForEach(CurrencyInfo.all) { c in Text("\(c.flag) \(c.name)").tag(c.id) }
        }
    }

    private func name(_ id: String) -> String { CurrencyInfo.all.first { $0.id == id }?.name ?? id }

    private static func format(_ value: Double, _ currency: String) -> String {
        Fmt.number(value, maxFraction: ["OMR", "BHD", "KWD", "JOD"].contains(currency) ? 3 : 2)
    }
}
