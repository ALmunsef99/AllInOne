import SwiftUI
import SwiftData
import AVFoundation

struct AlarmsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\AlarmItem.hour), SortDescriptor(\AlarmItem.minute)]) private var alarms: [AlarmItem]
    @State private var editing: AlarmItem?
    @State private var showNew = false

    var body: some View {
        Group {
            if alarms.isEmpty {
                EmptyStateView(icon: "alarm", title: "لا توجد منبهات", message: "اضغط + لإضافة منبه")
            } else {
                List {
                    ForEach(alarms) { alarm in
                        AlarmRow(alarm: alarm)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = alarm }
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let alarm = alarms[i]
                            Task { await NotificationManager.shared.cancelAlarm(alarm) }
                            context.delete(alarm)
                        }
                    }
                    Section {
                    } footer: {
                        Text("المنبه يعمل كإشعار محلي حتى لو التطبيق مغلق. يرن الصوت حتى ٣٠ ثانية، ويتكرر حسب عدد التنبيهات الإضافية. تأكد أن الجوال ليس على الوضع الصامت وأن وضع التركيز لا يحجب إشعارات التطبيق.")
                    }
                }
            }
        }
        .navigationTitle("المنبه")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showNew) { AlarmEditorView(alarm: nil) }
        .sheet(item: $editing) { AlarmEditorView(alarm: $0) }
    }
}

struct AlarmRow: View {
    @Bindable var alarm: AlarmItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(timeText)
                    .font(.system(size: 40, weight: .light, design: .rounded))
                    .foregroundStyle(alarm.isEnabled ? .primary : .secondary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $alarm.isEnabled)
                .labelsHidden()
                .onChange(of: alarm.isEnabled) { _, on in
                    if on && alarm.repeatDays.isEmpty { alarm.scheduledFire = alarm.nextOneShotDate() }
                    Task { await NotificationManager.shared.scheduleAlarm(alarm) }
                }
        }
    }

    private var timeText: String {
        let date = Calendar.current.date(bySettingHour: alarm.hour, minute: alarm.minute, second: 0, of: Date()) ?? Date()
        return Fmt.time(date)
    }

    private var subtitle: String {
        let label = alarm.label.isEmpty ? "منبه" : alarm.label
        return "\(label) • \(AlarmEditorView.daysText(alarm.repeatDays))"
    }
}

struct AlarmEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let alarm: AlarmItem?

    @State private var time = Calendar.current.date(bySettingHour: 6, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var label = ""
    @State private var days: Set<Int> = []
    @State private var sound: AlarmSound = .classic
    @State private var followUps = 2
    @StateObject private var preview = SoundPreview()

    /// ترتيب الأيام بدءاً من السبت
    static let orderedDays = [7, 1, 2, 3, 4, 5, 6]
    static func dayName(_ d: Int) -> String {
        ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"][d - 1]
    }
    static func daysText(_ days: [Int]) -> String {
        if days.isEmpty { return "مرة واحدة" }
        if days.count == 7 { return "كل يوم" }
        if Set(days) == Set([1, 2, 3, 4, 5]) { return "أيام العمل" }
        return orderedDays.filter { days.contains($0) }.map(dayName).joined(separator: "، ")
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("الوقت", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)

                Section {
                    TextField("اسم المنبه (اختياري)", text: $label)
                }

                Section("التكرار") {
                    ForEach(Self.orderedDays, id: \.self) { d in
                        Button {
                            if days.contains(d) { days.remove(d) } else { days.insert(d) }
                        } label: {
                            HStack {
                                Text(Self.dayName(d)).foregroundStyle(.primary)
                                Spacer()
                                if days.contains(d) { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                        }
                    }
                }

                Section {
                    Picker("الصوت", selection: $sound) {
                        ForEach(AlarmSound.allCases) { Text($0.title).tag($0) }
                    }
                    Button {
                        preview.toggle(sound)
                    } label: {
                        Label(preview.isPlaying ? "إيقاف التجربة" : "تجربة الصوت",
                              systemImage: preview.isPlaying ? "stop.circle" : "play.circle")
                    }
                    .disabled(sound == .system)
                    Stepper("تنبيهات إضافية: \(Fmt.localDigits(followUps))", value: $followUps, in: 0...4)
                } header: {
                    Text("الصوت")
                } footer: {
                    Text("التنبيهات الإضافية ترن كل دقيقة بعد التنبيه الأول، حتى لا يفوتك المنبه. يمكنك الضغط مطولاً على الإشعار واختيار «غفوة ٥ دقائق».")
                }

                if let alarm {
                    Section {
                        Button(role: .destructive) {
                            Task { await NotificationManager.shared.cancelAlarm(alarm) }
                            context.delete(alarm)
                            dismiss()
                        } label: { Label("حذف المنبه", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle(alarm == nil ? "منبه جديد" : "تعديل المنبه")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("حفظ") { save() } }
            }
            .onAppear(perform: load)
            .onDisappear { preview.stop() }
        }
    }

    private func load() {
        guard let alarm else { return }
        time = Calendar.current.date(bySettingHour: alarm.hour, minute: alarm.minute, second: 0, of: Date()) ?? Date()
        label = alarm.label
        days = Set(alarm.repeatDays)
        sound = AlarmSound(rawValue: alarm.soundName) ?? .classic
        followUps = alarm.followUps
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let item = alarm ?? AlarmItem(hour: 0, minute: 0)
        item.hour = c.hour ?? 6
        item.minute = c.minute ?? 0
        item.label = label
        item.repeatDays = Array(days).sorted()
        item.soundName = sound.rawValue
        item.followUps = followUps
        item.isEnabled = true
        item.scheduledFire = item.repeatDays.isEmpty ? item.nextOneShotDate() : nil
        if alarm == nil { context.insert(item) }
        Task {
            await NotificationManager.shared.requestAuthorization()
            await NotificationManager.shared.scheduleAlarm(item)
        }
        dismiss()
    }
}

/// تشغيل تجريبي لصوت المنبه داخل التطبيق
final class SoundPreview: ObservableObject {
    @Published var isPlaying = false
    private var player: AVAudioPlayer?

    func toggle(_ sound: AlarmSound) {
        if isPlaying { stop(); return }
        let name = (sound.rawValue as NSString).deletingPathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
        isPlaying = player != nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.stop() }
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}
