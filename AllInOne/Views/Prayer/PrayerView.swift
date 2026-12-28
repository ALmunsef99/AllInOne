import SwiftUI

struct PrayerView: View {
    @AppStorage(SharedStore.Keys.cityName, store: SharedStore.defaults) private var cityName: String = "مسقط"
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.longitude, store: SharedStore.defaults) private var lng: Double = 58.3829
    @AppStorage(SharedStore.Keys.method, store: SharedStore.defaults) private var methodRaw: String = PrayerMethod.ummAlQura.rawValue
    @AppStorage(SharedStore.Keys.asrMethod, store: SharedStore.defaults) private var asrRaw: String = AsrMethod.standard.rawValue
    @AppStorage(SharedStore.Keys.offsets, store: SharedStore.defaults) private var offsets: String = "0,0,0,0,0,0"
    @AppStorage(SharedStore.Keys.prayerNotifications, store: SharedStore.defaults) private var notificationsOn: Bool = true
    @State private var dayOffset = 0

    private var config: PrayerConfig { PrayerConfig.load() }
    private var selectedDay: Date { Calendar.current.date(byAdding: .day, value: dayOffset, to: Date()) ?? Date() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    NextPrayerCard()
                    dayPicker
                    timesList
                    Card {
                        Toggle(isOn: $notificationsOn) {
                            Label("إشعار الأذان لكل صلاة", systemImage: "bell.badge")
                        }
                        .onChange(of: notificationsOn) { _, _ in reschedule() }
                    }
                    NavigationLink {
                        QiblaView()
                    } label: {
                        Card {
                            HStack {
                                Label("اتجاه القبلة", systemImage: "location.north.line")
                                Spacer()
                                Text("\(Fmt.number(Qibla.bearing(latitude: lat, longitude: lng), maxFraction: 0))°")
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.left").font(.footnote).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    VStack(spacing: 4) {
                        Text("\(cityName) • \(config.method.title)")
                        Text("يمكن تعديل الموقع وطريقة الحساب من الإعدادات")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("أوقات الصلاة")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { PrayerSettingsView() } label: { Image(systemName: "slider.horizontal.3") }
                }
            }
            .onChange(of: "\(lat)\(lng)\(methodRaw)\(asrRaw)\(offsets)") { _, _ in reschedule() }
        }
    }

    private func reschedule() {
        let cfg = PrayerConfig.load()
        let on = notificationsOn
        Task { await NotificationManager.shared.schedulePrayers(config: cfg, enabled: on) }
    }

    private var dayPicker: some View {
        HStack {
            Button { dayOffset -= 1 } label: { Image(systemName: "chevron.right") }
            Spacer()
            VStack {
                Text(dayOffset == 0 ? "اليوم" : Fmt.dayMonth(selectedDay)).font(.headline)
                Text(Fmt.hijri(selectedDay)).font(.caption).foregroundStyle(.secondary)
            }
            .onTapGesture { dayOffset = 0 }
            Spacer()
            Button { dayOffset += 1 } label: { Image(systemName: "chevron.left") }
        }
        .padding(.horizontal)
    }

    private var timesList: some View {
        let calc = PrayerCalculator(config: config)
        let times = calc.times(for: selectedDay)
        let next = calc.nextPrayer()
        return VStack(spacing: 0) {
            ForEach(times) { time in
                let isNext = next?.prayer == time.prayer && next?.date.isSameDay(time.date) == true
                HStack {
                    Image(systemName: time.prayer.symbol)
                        .frame(width: 28)
                        .foregroundStyle(isNext ? .white : Theme.accent)
                    Text(time.prayer.name).font(.body.weight(isNext ? .bold : .regular))
                    Spacer()
                    Text(Fmt.time(time.date)).font(.body.monospacedDigit())
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
                .foregroundStyle(isNext ? .white : (time.prayer.isPrayer ? .primary : .secondary))
                .background(isNext ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// إعدادات الموقع وطريقة الحساب
struct PrayerSettingsView: View {
    @StateObject private var location = LocationManager()
    @AppStorage(SharedStore.Keys.cityName, store: SharedStore.defaults) private var cityName: String = "مسقط"
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.longitude, store: SharedStore.defaults) private var lng: Double = 58.3829
    @AppStorage(SharedStore.Keys.method, store: SharedStore.defaults) private var methodRaw: String = PrayerMethod.ummAlQura.rawValue
    @AppStorage(SharedStore.Keys.asrMethod, store: SharedStore.defaults) private var asrRaw: String = AsrMethod.standard.rawValue
    @AppStorage(SharedStore.Keys.offsets, store: SharedStore.defaults) private var offsetsText: String = "0,0,0,0,0,0"
    @AppStorage(SharedStore.Keys.prayerNotifications, store: SharedStore.defaults) private var notificationsOn: Bool = true
    @AppStorage(SharedStore.Keys.prayerSound, store: SharedStore.defaults) private var prayerSound: String = "prayer.caf"

    @State private var latText = ""
    @State private var lngText = ""

    private var offsets: [Int] {
        var arr = offsetsText.split(separator: ",").map { Int($0) ?? 0 }
        while arr.count < 6 { arr.append(0) }
        return arr
    }

    var body: some View {
        Form {
            Section("الموقع") {
                TextField("اسم المدينة", text: $cityName)
                HStack {
                    Text("خط العرض")
                    TextField("23.588", text: $latText)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.leading)
                        .environment(\.layoutDirection, .leftToRight)
                }
                HStack {
                    Text("خط الطول")
                    TextField("58.3829", text: $lngText)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.leading)
                        .environment(\.layoutDirection, .leftToRight)
                }
                Button("حفظ الإحداثيات") { applyCoordinates() }
                Button {
                    location.requestLocation()
                } label: {
                    Label("استخدام موقعي الحالي", systemImage: "location.fill")
                }
                Button("إعادة الضبط إلى مسقط") {
                    cityName = "مسقط"; lat = 23.5880; lng = 58.3829
                    latText = "\(lat)"; lngText = "\(lng)"
                }
                if let err = location.errorMessage {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
            }

            Section("طريقة الحساب") {
                Picker("الطريقة", selection: $methodRaw) {
                    ForEach(PrayerMethod.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("العصر", selection: $asrRaw) {
                    ForEach(AsrMethod.allCases) { Text($0.title).tag($0.rawValue) }
                }
            }

            Section {
                ForEach(Prayer.allCases) { prayer in
                    Stepper(value: offsetBinding(prayer.rawValue), in: -30...30) {
                        HStack {
                            Text(prayer.name)
                            Spacer()
                            Text("\(Fmt.localDigits(offsets[prayer.rawValue])) د").foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("تعديل يدوي بالدقائق")
            } footer: {
                Text("استخدم هذا لمطابقة تقويم وزارة الأوقاف أو المسجد القريب منك.")
            }

            Section {
                Toggle("إشعار الأذان", isOn: $notificationsOn)
                NavigationLink {
                    SoundPickerView(kind: .prayer, selection: $prayerSound)
                } label: {
                    LabeledContent("صوت الأذان", value: SoundLibrary.title(for: prayerSound))
                }
                .disabled(!notificationsOn)
            } footer: {
                Text("تُجدول إشعارات الأذان لـ \(Fmt.localDigits(NotificationManager.prayerDaysToSchedule)) أيام قادمة، وتتجدد تلقائياً كلما فتحت التطبيق.")
            }
        }
        .navigationTitle("إعدادات الصلاة")
        .onAppear {
            latText = "\(lat)"
            lngText = "\(lng)"
        }
        .onChange(of: location.location) { _, loc in
            guard let loc else { return }
            lat = (loc.coordinate.latitude * 10000).rounded() / 10000
            lng = (loc.coordinate.longitude * 10000).rounded() / 10000
            latText = "\(lat)"; lngText = "\(lng)"
            cityName = "موقعي الحالي"
        }
        .onChange(of: location.placeName) { _, name in
            if let name { cityName = name }
        }
        .onDisappear {
            let cfg = PrayerConfig.load()
            let on = notificationsOn
            Task { await NotificationManager.shared.schedulePrayers(config: cfg, enabled: on) }
        }
    }

    private func applyCoordinates() {
        if let a = AmountField.parse(latText), (-90...90).contains(a) { lat = a }
        if let b = AmountField.parse(lngText), (-180...180).contains(b) { lng = b }
        latText = "\(lat)"; lngText = "\(lng)"
    }

    private func offsetBinding(_ index: Int) -> Binding<Int> {
        Binding(
            get: { offsets[index] },
            set: { newValue in
                var arr = offsets
                arr[index] = newValue
                offsetsText = arr.map(String.init).joined(separator: ",")
            }
        )
    }
}
