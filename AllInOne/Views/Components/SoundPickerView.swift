import SwiftUI
import UniformTypeIdentifiers

/// شاشة اختيار صوت: الأصوات المدمجة + المستوردة، مع تجربة الصوت واستيراد ملف من الجوال
struct SoundPickerView: View {
    enum Kind {
        case alarm, prayer, reminder

        var title: String {
            switch self {
            case .alarm: return "صوت المنبه"
            case .prayer: return "صوت الأذان"
            case .reminder: return "نغمة التنبيه"
            }
        }
    }

    let kind: Kind
    @Binding var selection: String

    @StateObject private var preview = SoundPreview()
    @State private var options: [SoundOption] = []
    @State private var showImporter = false
    @State private var pending: PendingFile?
    @State private var importError: String?
    @State private var importing = false

    private var builtIns: [SoundOption] {
        switch kind {
        case .alarm: return SoundLibrary.builtInAlarms + SoundLibrary.builtInPrayer + SoundLibrary.builtInReminders
        case .prayer: return SoundLibrary.builtInPrayer + SoundLibrary.builtInAlarms + SoundLibrary.builtInReminders
        case .reminder: return SoundLibrary.builtInReminders + SoundLibrary.builtInAlarms + SoundLibrary.builtInPrayer
        }
    }
    private var customs: [SoundOption] { options.filter(\.isCustom) }

    var body: some View {
        List {
            Section {
                Button {
                    showImporter = true
                } label: {
                    Label("استيراد صوت من ملفاتي", systemImage: "square.and.arrow.down")
                        .font(.headline)
                }
                if importing {
                    HStack { ProgressView(); Text("جاري التحويل...").foregroundStyle(.secondary) }
                }
                if let importError {
                    Text(importError).font(.caption).foregroundStyle(.red)
                }
            } footer: {
                Text(kind == .prayer
                     ? "اختر مقطع أذان من تطبيق الملفات (صوت أو فيديو). يُقص تلقائياً لـ ٢٩ ثانية لأن iOS لا يشغّل أطول من ٣٠ ثانية في الإشعار."
                     : "يمكنك استيراد أي ملف صوت أو فيديو، ويُقص تلقائياً لـ ٢٩ ثانية.")
            }

            if !customs.isEmpty {
                Section("أصواتي") {
                    ForEach(customs) { row($0) }
                        .onDelete { offsets in
                            for i in offsets {
                                let option = customs[i]
                                if selection == option.fileName {
                                    selection = builtIns[0].fileName
                                }
                                SoundLibrary.delete(option)
                            }
                            reload()
                        }
                }
            }

            Section("أصوات التطبيق") {
                ForEach(builtIns) { row($0) }
            }

            Section {
                row(SoundLibrary.systemOption)
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .onDisappear { preview.stop() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio, .movie, .mpeg4Movie, .quickTimeMovie]) { result in
            if case .success(let url) = result { pending = PendingFile(url: url) }
        }
        .sheet(item: $pending) { file in
            let url = file.url
            ImportSoundSheet(url: url) { name, start in
                pending = nil
                Task { await runImport(url: url, name: name, start: start) }
            }
        }
        .animation(.smooth, value: options)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func row(_ option: SoundOption) -> some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) { selection = option.fileName }
            } label: {
                HStack {
                    Image(systemName: selection == option.fileName ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selection == option.fileName ? Theme.accent : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                    Text(option.title).foregroundStyle(.primary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if option.fileName != SoundLibrary.systemDefault {
                Button {
                    preview.toggle(option.fileName)
                } label: {
                    Image(systemName: preview.playing == option.fileName ? "stop.circle.fill" : "play.circle")
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.variableColor.iterative, isActive: preview.playing == option.fileName)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func reload() {
        options = SoundLibrary.customSounds()
    }

    private func runImport(url: URL, name: String, start: Double) async {
        importing = true
        importError = nil
        do {
            let file = try await SoundLibrary.importSound(from: url, displayName: name, startAt: start)
            reload()
            selection = file
        } catch {
            importError = error.localizedDescription
        }
        importing = false
    }
}

private struct PendingFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// تأكيد الاستيراد: اسم الصوت ونقطة البداية (لتخطي الصمت في أول المقطع)
private struct ImportSoundSheet: View {
    let url: URL
    let onImport: (String, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var start: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("اسم الصوت") {
                    TextField("مثال: أذان الحرم", text: $name)
                }
                Section {
                    Stepper("البداية من الثانية \(Fmt.localDigits(Int(start)))", value: $start, in: 0...600, step: 1)
                } header: {
                    Text("نقطة البداية")
                } footer: {
                    Text("إذا كان في أول المقطع صمت أو مقدمة، اختر الثانية اللي يبدأ منها الصوت. سيؤخذ ٢٩ ثانية من هذه النقطة.")
                }
            }
            .navigationTitle("استيراد صوت")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("استيراد") {
                        onImport(name.isEmpty ? url.deletingPathExtension().lastPathComponent : name, start)
                    }
                }
            }
            .onAppear { name = url.deletingPathExtension().lastPathComponent }
        }
        .presentationDetents([.medium])
    }
}
