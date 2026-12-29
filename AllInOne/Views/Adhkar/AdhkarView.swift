import SwiftUI
import UIKit

/// بطاقة ذكر اليوم في الرئيسية
struct DhikrCard: View {
    @State private var shift = 0

    var body: some View {
        let dhikr = Adhkar.ofDay(shift: shift)
        Card(title: "ذكر اليوم", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 6) {
                Text(dhikr.text)
                    .font(.title3.weight(.medium))
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(dhikr.source).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        withAnimation(Theme.spring) { shift += 1 }
                    } label: {
                        Label("ذكر آخر", systemImage: "shuffle").font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .id(dhikr.id)
            .transition(.opacity)
        }
        .sensoryFeedback(.selection, trigger: shift)
    }
}

struct AdhkarView: View {
    @AppStorage(Adhkar.Keys.enabled) private var enabled = true
    @AppStorage(Adhkar.Keys.perDay) private var perDay = 1
    @AppStorage(Adhkar.Keys.fromHour) private var fromHour = 8
    @AppStorage(Adhkar.Keys.toHour) private var toHour = 21
    @AppStorage(Adhkar.Keys.sound) private var sound = "reminder_drop.caf"

    var body: some View {
        List {
            Section {
                Toggle("أذكار عشوائية خلال اليوم", isOn: $enabled)
                if enabled {
                    Stepper("عدد المرات في اليوم: \(Fmt.localDigits(perDay))", value: $perDay, in: 1...3)
                    hourPicker("من الساعة", selection: $fromHour, range: 4...21)
                    hourPicker("إلى الساعة", selection: $toHour, range: (fromHour + 1)...23)
                    SoundRow(selection: $sound)
                }
            } header: {
                Text("الإشعارات")
            } footer: {
                Text("يختار التطبيق ذكراً ووقتاً عشوائياً بين الساعتين لكل يوم من الأسبوع، ويغيّرها كلما فتحته.")
            }
            Section("كل الأذكار") {
                ForEach(Adhkar.all) { dhikr in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dhikr.text).lineSpacing(4)
                        Text(dhikr.source).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                    .contextMenu {
                        Button { UIPasteboard.general.string = dhikr.text } label: { Label("نسخ", systemImage: "doc.on.doc") }
                    }
                }
            }
        }
        .navigationTitle("الأذكار")
        .animation(Theme.spring, value: enabled)
        .onChange(of: fromHour) { _, hour in if toHour <= hour { toHour = hour + 1 } }
        .onChange(of: "\(enabled)|\(perDay)|\(fromHour)|\(toHour)|\(sound)") { _, _ in
            NotificationManager.shared.scheduleAdhkar()
        }
    }

    private func hourPicker(_ title: String, selection: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Array(range), id: \.self) { hour in
                Text(Fmt.time(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date())).tag(hour)
            }
        }
    }
}
