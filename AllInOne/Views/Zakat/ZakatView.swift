import SwiftUI

struct ZakatView: View {
    /// كل ما أدخله المستخدم، يُحفظ على الجهاز
    private struct Saved: Codable, Equatable {
        var madhhab: Madhhab = .ibadi
        var rules = ZakatRules()
        var input = ZakatInput()
        /// المستخدم كتب السعر بنفسه، فلا نستبدله بالسعر المحدّث
        var manualPrices = false
    }

    @AppStorage("zakat.state") private var stored = Data()
    @AppStorage(AppKeys.currency) private var currency = "OMR"
    @ObservedObject private var rates = RatesService.shared
    @State private var s = Saved()
    @State private var loaded = false

    private var result: ZakatResult { ZakatEngine.calculate(s.input, rules: s.rules) }

    var body: some View {
        Form {
            resultSection

            Section {
                Picker("المذهب", selection: madhhabBinding) {
                    ForEach(Madhhab.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text(s.madhhab.note)
            }

            Section {
                amount("نقد وحسابات بنكية", $s.input.cash)
                amount("بضاعة للتجارة (بسعر البيع اليوم)", $s.input.trade)
                amount("أسهم واستثمارات", $s.input.investments)
                amount("ديون لك تتوقع سدادها", $s.input.receivables)
                amount("ديون عليك مستحقة الآن", $s.input.debts)
            } header: {
                Text("أموالك التي مرت عليها سنة")
            } footer: {
                if !s.rules.deductDebts && s.input.debts > 0 { Text("الديون لا تُخصم حسب الأحكام المختارة.") }
            }

            Section {
                amount("ذهب عيار ٢٤", $s.input.gold24)
                amount("ذهب عيار ٢٢", $s.input.gold22)
                amount("ذهب عيار ٢١", $s.input.gold21)
                amount("ذهب عيار ١٨", $s.input.gold18)
                amount("فضة", $s.input.silver)
                Toggle("هذا حلي للبس", isOn: $s.input.isWorn)
            } header: {
                Text("الذهب والفضة (بالجرام)")
            } footer: {
                if s.input.isWorn && !s.rules.includeWornJewelry {
                    Text("الحلي الملبوس لا يُحسب حسب الأحكام المختارة.")
                } else {
                    Text("قيمتها: \(Fmt.money(result.metals))")
                }
            }

            Section {
                amount("جرام الذهب الخالص (٢٤)", manual($s.input.goldPrice))
                amount("جرام الفضة", manual($s.input.silverPrice))
                Button {
                    s.manualPrices = false
                    Task { await rates.refresh(); applyPrices() }
                } label: {
                    HStack {
                        Label("جلب سعر السوق", systemImage: "arrow.clockwise")
                        if rates.isLoading { Spacer(); ProgressView() }
                    }
                }
                .disabled(rates.isLoading)
            } header: {
                Text("الأسعار (\(currency))")
            } footer: {
                if rates.failed {
                    Text("تعذر جلب السعر. اكتبه بنفسك أو جرّب مرة ثانية.").foregroundStyle(.orange)
                } else {
                    Text(s.manualPrices ? "تستخدم السعر الذي كتبته." : "سعر السوق ليوم \(rates.table.date). يمكنك كتابة سعر محلك.")
                }
            }

            Section {
                Picker("النصاب على", selection: rule(\.useSilverNisab)) {
                    Text("الذهب").tag(false)
                    Text("الفضة").tag(true)
                }
                amount("نصاب الذهب بالجرام", rule(\.goldNisabGrams))
                amount("نصاب الفضة بالجرام", rule(\.silverNisabGrams))
                Toggle("زكاة الحلي الملبوس", isOn: rule(\.includeWornJewelry))
                Toggle("خصم الديون المستحقة عليك", isOn: rule(\.deductDebts))
                Picker("السنة", selection: rule(\.solarYear)) {
                    Text("هجرية ٢٫٥٪").tag(false)
                    Text("ميلادية ٢٫٥٧٧٪").tag(true)
                }
            } header: {
                Text("تخصيص الأحكام")
            } footer: {
                Text("أي تغيير هنا يحوّل المذهب إلى «مخصص».")
            }

            Section {
                Text("هذا حساب مساعد لزكاة المال والذهب والفضة والتجارة، ولا يشمل الزروع والمواشي وزكاة الفطر. داخل كل مذهب أقوال وتفاصيل، فراجع أهل العلم في الحالات الخاصة.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("مسح المبالغ", role: .destructive) {
                    let gold = s.input.goldPrice, silver = s.input.silverPrice
                    s.input = ZakatInput(goldPrice: gold, silverPrice: silver)
                }
            }
        }
        .navigationTitle("حساب الزكاة")
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: load)
        .onChange(of: s) { _, value in
            if loaded { stored = (try? JSONEncoder().encode(value)) ?? Data() }
        }
        .task {
            await rates.refreshIfNeeded()
            applyPrices()
        }
    }

    private var resultSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("الزكاة الواجبة").font(.caption).foregroundStyle(.white.opacity(0.85))
                Text(Fmt.money(result.due))
                    .font(.largeTitle.bold())
                    .contentTransition(.numericText(value: result.due))
                    .animation(.snappy, value: result.due)
                if result.nisab <= 0 {
                    Text("أدخل سعر الذهب أو الفضة لحساب النصاب.")
                } else if result.reached {
                    Text("المجموع \(Fmt.money(result.total)) بلغ النصاب (\(Fmt.money(result.nisab))).")
                } else {
                    Text("المجموع \(Fmt.money(result.total)) أقل من النصاب (\(Fmt.money(result.nisab)))، فلا زكاة عليه.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.white)
            .padding(.vertical, 6)
        }
        .listRowBackground(LinearGradient(colors: [Color(red: 0.12, green: 0.40, blue: 0.36), Color(red: 0.24, green: 0.56, blue: 0.48)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func amount(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            AmountField(title: "0", value: value).frame(minWidth: 90)
        }
    }

    // MARK: - الربط والحفظ

    private var madhhabBinding: Binding<Madhhab> {
        Binding(get: { s.madhhab }, set: { value in
            withAnimation(Theme.spring) {
                s.madhhab = value
                if let rules = value.rules { s.rules = rules }
            }
        })
    }

    /// تعديل حكم معين يحوّل المذهب إلى "مخصص"
    private func rule<T: Equatable>(_ path: WritableKeyPath<ZakatRules, T>) -> Binding<T> {
        Binding(get: { s.rules[keyPath: path] }, set: { value in
            guard s.rules[keyPath: path] != value else { return }
            s.rules[keyPath: path] = value
            s.madhhab = .custom
        })
    }

    private func manual(_ value: Binding<Double>) -> Binding<Double> {
        Binding(get: { value.wrappedValue }, set: { new in
            guard new != value.wrappedValue else { return }
            value.wrappedValue = new
            s.manualPrices = true
        })
    }

    private func load() {
        guard !loaded else { return }
        if let saved = try? JSONDecoder().decode(Saved.self, from: stored) { s = saved }
        loaded = true
        applyPrices()
    }

    private func applyPrices() {
        guard !s.manualPrices else { return }
        if let gold = rates.table.gramPrice("xau", currency: currency) { s.input.goldPrice = (gold * 1000).rounded() / 1000 }
        if let silver = rates.table.gramPrice("xag", currency: currency) { s.input.silverPrice = (silver * 1000).rounded() / 1000 }
    }
}
