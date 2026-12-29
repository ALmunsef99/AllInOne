import SwiftUI
import WidgetKit

struct PrayerView: View {
    @AppStorage(SharedStore.Keys.cityName, store: SharedStore.defaults) private var cityName: String = "مسقط"
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.longitude, store: SharedStore.defaults) private var lng: Double = 58.3829
    @AppStorage(SharedStore.Keys.method, store: SharedStore.defaults) private var methodRaw: String = PrayerMethod.rayyan.rawValue
    @AppStorage(SharedStore.Keys.asrMethod, store: SharedStore.defaults) private var asrRaw: String = AsrMethod.standard.rawValue
    @AppStorage(SharedStore.Keys.offsets, store: SharedStore.defaults) private var offsets: String = "0,0,0,0,0,0"
    @AppStorage(SharedStore.Keys.prayerNotifications, store: SharedStore.defaults) private var notificationsOn: Bool = true
    @AppStorage(SharedStore.Keys.iqamaMinutes, store: SharedStore.defaults) private var iqamaMinutes: String = "20,0,20,30,10,20"
    @AppStorage(SharedStore.Keys.iqamaFixed, store: SharedStore.defaults) private var iqamaFixed: String = ",,,,,"
    @AppStorage(SharedStore.Keys.mosqueName, store: SharedStore.defaults) private var mosqueName: String = "جامع الريان"
    @AppStorage(SharedStore.Keys.hijriOffset, store: SharedStore.defaults) private var hijriOffset = 0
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
            .onChange(of: "\(iqamaMinutes)\(iqamaFixed)\(mosqueName)") { _, _ in WidgetCenter.shared.reloadAllTimelines() }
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
                Text(Fmt.hijri(selectedDay)).font(.caption).foregroundStyle(.secondary).id(hijriOffset)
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
            HStack {
                Label(config.mosqueName.isEmpty ? "أوقات الصلاة" : config.mosqueName, systemImage: "building.columns")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.accent)
                Spacer()
                Text("الأذان").frame(width: 76)
                Text("الإقامة").frame(width: 76)
            }
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .padding(.horizontal)
            .padding(.vertical, 10)

            ForEach(times) { time in
                let isNext = next?.prayer == time.prayer && next?.date.isSameDay(time.date) == true
                HStack {
                    Image(systemName: time.prayer.symbol)
                        .frame(width: 28)
                        .foregroundStyle(isNext ? .white : Theme.accent)
                    Text(time.prayer.name).font(.body.weight(isNext ? .bold : .regular))
                    Spacer()
                    Text(Fmt.time(time.date))
                        .font(.body.monospacedDigit())
                        .frame(width: 76)
                    Group {
                        if let iq = time.iqama {
                            Text(Fmt.time(iq))
                        } else {
                            Text("—")
                        }
                    }
                    .font(.body.monospacedDigit().weight(.semibold))
                    .foregroundStyle(isNext ? .white : Theme.accent)
                    .frame(width: 76)
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
                .foregroundStyle(isNext ? .white : (time.prayer.isPrayer ? .primary : .secondary))
                .background {
                    if isNext {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: Theme.skyColors(), startPoint: .leading, endPoint: .trailing))
                    }
                }
            }
        }
        .padding(6)
        .cardSurface()
        .animation(Theme.spring, value: dayOffset)
    }
}

/// إعدادات الموقع وطريقة الحساب
struct PrayerSettingsView: View {
    @StateObject private var location = LocationManager()
    @AppStorage(SharedStore.Keys.cityName, store: SharedStore.defaults) private var cityName: String = "مسقط"
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.longitude, store: SharedStore.defaults) private var lng: Double = 58.3829
    @AppStorage(SharedStore.Keys.method, store: SharedStore.defaults) private var methodRaw: String = PrayerMethod.rayyan.rawValue
    @AppStorage(SharedStore.Keys.asrMethod, store: SharedStore.defaults) private var asrRaw: String = AsrMethod.standard.rawValue
    @AppStorage(SharedStore.Keys.offsets, store: SharedStore.defaults) private var offsetsText: String = "0,0,0,0,0,0"
    @AppStorage(SharedStore.Keys.prayerNotifications, store: SharedStore.defaults) private var notificationsOn: Bool = true
    @AppStorage(SharedStore.Keys.prayerSound, store: SharedStore.defaults) private var prayerSound: String = "prayer.caf"
    @AppStorage(SharedStore.Keys.mosqueName, store: SharedStore.defaults) private var mosqueName: String = "جامع الريان"
    @AppStorage(SharedStore.Keys.iqamaMinutes, store: SharedStore.defaults) private var iqamaMinutesText: String = "20,0,20,30,10,20"
    @AppStorage(SharedStore.Keys.iqamaFixed, store: SharedStore.defaults) private var iqamaFixedText: String = ",,,,,"

    @AppStorage(SharedStore.Keys.preAdhanMinutes, store: SharedStore.defaults) private var preAdhan = 0
    @AppStorage(SharedStore.Keys.preIqamaMinutes, store: SharedStore.defaults) private var preIqama = 0
    @AppStorage(SharedStore.Keys.prePrayerSound, store: SharedStore.defaults) private var preSound = "reminder_chime.caf"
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

            Section {
                Picker("الطريقة", selection: $methodRaw) {
                    ForEach(PrayerMethod.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("العصر", selection: $asrRaw) {
                    ForEach(AsrMethod.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .disabled(methodRaw == PrayerMethod.rayyan.rawValue)
            } header: {
                Text("طريقة الحساب")
            } footer: {
                Text("«جدول جامع الريان» يعرض أوقات مسقط المنشورة لكل يوم، ولا يتأثر بالموقع. إذا سافرت اختر طريقة ثانية.")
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
                TextField("اسم المسجد", text: $mosqueName)
                ForEach(Prayer.allCases.filter(\.isPrayer)) { prayer in
                    IqamaRow(prayer: prayer,
                             minutes: iqamaMinutesBinding(prayer.rawValue),
                             fixed: iqamaFixedBinding(prayer.rawValue))
                }
            } header: {
                Text("الإقامة")
            } footer: {
                Text("حدد كم دقيقة بين الأذان والإقامة لكل صلاة، أو فعّل «وقت ثابت» إذا المسجد يقيم بوقت محدد (مثل الظهر ١:١٥).")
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

            Section {
                PreAlertPicker(title: "قبل الأذان", minutes: $preAdhan)
                PreAlertPicker(title: "قبل الإقامة", minutes: $preIqama, choices: [5, 10, 15, 20])
                if preAdhan > 0 || preIqama > 0 { SoundRow(title: "نغمة التنبيه المسبق", selection: $preSound) }
            } header: {
                Text("تنبيه مسبق")
            } footer: {
                Text("تُجدول ليومين قادمين وتتجدد كلما فتحت التطبيق، لأن iOS يحدد عدد الإشعارات. تنبيه الإقامة يُتجاوز إذا كان وقته قبل الأذان.")
            }
            .disabled(!notificationsOn)
        }
        .navigationTitle("إعدادات الصلاة")
        .scrollDismissesKeyboard(.interactively)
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

    private func iqamaMinutesBinding(_ index: Int) -> Binding<Int> {
        Binding(
            get: { PrayerConfig.parseInts(iqamaMinutesText, fallback: SharedStore.defaultIqamaMinutes)[index] },
            set: { newValue in
                var arr = PrayerConfig.parseInts(iqamaMinutesText, fallback: SharedStore.defaultIqamaMinutes)
                arr[index] = newValue
                iqamaMinutesText = arr.map(String.init).joined(separator: ",")
            }
        )
    }

    private func iqamaFixedBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { PrayerConfig.parseFixed(iqamaFixedText)[index] },
            set: { newValue in
                var arr = PrayerConfig.parseFixed(iqamaFixedText)
                arr[index] = newValue
                iqamaFixedText = arr.joined(separator: ",")
            }
        )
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

/// صف إعداد الإقامة لصلاة واحدة: دقائق بعد الأذان أو وقت ثابت
private struct IqamaRow: View {
    let prayer: Prayer
    @Binding var minutes: Int
    @Binding var fixed: String

    private var isFixed: Binding<Bool> {
        Binding(
            get: { !fixed.isEmpty },
            set: { on in fixed = on ? Self.format(defaultFixedDate) : "" }
        )
    }

    private var defaultFixedDate: Date {
        let hour: Int
        switch prayer {
        case .fajr: hour = 5
        case .dhuhr: hour = 12
        case .asr: hour = 15
        case .maghrib: hour = 18
        default: hour = 19
        }
        return Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: Date()) ?? Date()
    }

    private var fixedDate: Binding<Date> {
        Binding(
            get: {
                let p = fixed.split(separator: ":").compactMap { Int($0) }
                guard p.count == 2 else { return defaultFixedDate }
                return Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) ?? defaultFixedDate
            },
            set: { fixed = Self.format($0) }
        )
    }

    static func format(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(prayer.name, systemImage: prayer.symbol)
                    .font(.headline)
                Spacer()
                Toggle("وقت ثابت", isOn: isFixed.animation(Theme.spring))
                    .labelsHidden()
                Text("وقت ثابت").font(.caption).foregroundStyle(.secondary)
            }
            if fixed.isEmpty {
                Stepper(value: $minutes, in: 0...60) {
                    Text("بعد الأذان بـ \(Fmt.localDigits(minutes)) دقيقة")
                }
            } else {
                DatePicker("الإقامة الساعة", selection: fixedDate, displayedComponents: .hourAndMinute)
            }
        }
        .padding(.vertical, 4)
    }
}
