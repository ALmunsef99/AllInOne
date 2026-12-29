import Foundation
import AVFoundation
import Combine
import UserNotifications

/// خيار صوت (مدمج داخل التطبيق، أو مستورد من ملفات المستخدم، أو صوت النظام)
struct SoundOption: Identifiable, Hashable {
    let fileName: String     // الاسم الذي يُعطى لـ UNNotificationSoundName، أو "default"
    let title: String
    let isCustom: Bool
    var id: String { fileName }
}

/// مكتبة الأصوات:
/// - الأصوات المدمجة موجودة داخل الـ bundle.
/// - الأصوات المستوردة تُحفظ في Library/Sounds داخل حاوية التطبيق،
///   وهذا هو المكان الذي يبحث فيه iOS عن أصوات الإشعارات المخصصة.
/// - iOS يشغّل صوت الإشعار لحد 30 ثانية، لذلك نقص الملف لـ 29 ثانية.
enum SoundLibrary {
    static let systemDefault = "default"
    static let maxSeconds: Double = 29

    static let builtInAlarms: [SoundOption] = [
        SoundOption(fileName: "alarm_classic.caf", title: "كلاسيكي", isCustom: false),
        SoundOption(fileName: "alarm_soft.caf", title: "هادئ متصاعد", isCustom: false),
        SoundOption(fileName: "alarm_birds.caf", title: "عصافير", isCustom: false),
        SoundOption(fileName: "alarm_bells.caf", title: "أجراس", isCustom: false),
        SoundOption(fileName: "alarm_rising.caf", title: "تصاعدي سريع", isCustom: false),
        SoundOption(fileName: "alarm_digital.caf", title: "رقمي", isCustom: false)
    ]

    static let builtInPrayer: [SoundOption] = [
        SoundOption(fileName: "prayer.caf", title: "نغمة هادئة", isCustom: false),
        SoundOption(fileName: "prayer_soft.caf", title: "نغمة عود", isCustom: false)
    ]

    static let builtInReminders: [SoundOption] = [
        SoundOption(fileName: "reminder_chime.caf", title: "رنة قصيرة", isCustom: false),
        SoundOption(fileName: "reminder_double.caf", title: "نقرتين", isCustom: false),
        SoundOption(fileName: "reminder_drop.caf", title: "قطرة", isCustom: false),
        SoundOption(fileName: "reminder_melody.caf", title: "لحن خفيف", isCustom: false)
    ]

    static let systemOption = SoundOption(fileName: systemDefault, title: "صوت النظام الافتراضي", isCustom: false)

    // MARK: - مجلد الأصوات المستوردة

    static var soundsDirectory: URL {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let dir = lib.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// الأصوات التي استوردها المستخدم
    static func customSounds() -> [SoundOption] {
        let files = (try? FileManager.default.contentsOfDirectory(at: soundsDirectory, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "caf" }
            .sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
            .map { url in
                let title = url.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "custom_", with: "")
                    .replacingOccurrences(of: "_", with: " ")
                return SoundOption(fileName: url.lastPathComponent, title: title, isCustom: true)
            }
    }

    static func allOptions() -> [SoundOption] {
        builtInReminders + builtInAlarms + builtInPrayer + customSounds() + [systemOption]
    }

    static func title(for fileName: String) -> String {
        (allOptions().first { $0.fileName == fileName })?.title ?? "صوت النظام الافتراضي"
    }

    /// رابط الملف للتشغيل التجريبي
    static func url(for fileName: String) -> URL? {
        guard fileName != systemDefault else { return nil }
        let custom = soundsDirectory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: custom.path) { return custom }
        let name = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext.isEmpty ? "caf" : ext)
    }

    /// صوت الإشعار (إذا الملف المستورد انحذف، نرجع لصوت النظام)
    static func notificationSound(named fileName: String) -> UNNotificationSound {
        guard fileName != systemDefault, url(for: fileName) != nil else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(fileName))
    }

    static func delete(_ option: SoundOption) {
        guard option.isCustom else { return }
        try? FileManager.default.removeItem(at: soundsDirectory.appendingPathComponent(option.fileName))
    }

    // MARK: - الاستيراد والتحويل

    enum ImportError: LocalizedError {
        case unreadable, conversionFailed
        var errorDescription: String? {
            switch self {
            case .unreadable: return "تعذر قراءة الملف. جرّب ملف صوت بصيغة mp3 أو m4a أو wav."
            case .conversionFailed: return "تعذر تحويل الملف إلى صيغة مناسبة للإشعارات."
            }
        }
    }

    /// يستورد ملف صوت/فيديو من جهاز المستخدم: يقص أول 29 ثانية (من نقطة بداية اختيارية)،
    /// يحوله لـ CAF أحادي 16-bit، ويضيف تلاشي في آخره. يرجع اسم الملف الجديد.
    static func importSound(from sourceURL: URL, displayName: String, startAt: Double = 0) async throws -> String {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }

        // نسخ مؤقت (بعض المصادر مثل iCloud لا تسمح بالقراءة المباشرة الطويلة)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + sourceURL.pathExtension)
        try? FileManager.default.removeItem(at: tmp)
        try FileManager.default.copyItem(at: sourceURL, to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // إذا الملف فيديو أو صيغة غير مدعومة مباشرة، نستخرج الصوت أولاً إلى m4a
        var readable = tmp
        if (try? AVAudioFile(forReading: tmp)) == nil {
            readable = try await extractAudio(from: tmp)
        }
        defer { if readable != tmp { try? FileManager.default.removeItem(at: readable) } }

        guard let input = try? AVAudioFile(forReading: readable) else { throw ImportError.unreadable }
        let inFormat = input.processingFormat
        let startFrame = AVAudioFramePosition(max(0, startAt) * inFormat.sampleRate)
        guard startFrame < input.length else { throw ImportError.unreadable }
        input.framePosition = startFrame
        let framesToRead = AVAudioFrameCount(min(Double(input.length - startFrame), maxSeconds * inFormat.sampleRate))
        guard framesToRead > 0,
              let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: framesToRead) else { throw ImportError.unreadable }
        try input.read(into: inBuffer, frameCount: framesToRead)

        // تحويل إلى أحادي 16-bit بتردد 22050 (حجم صغير وجودة كافية للإشعار)
        guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 22050, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: inFormat, to: outFormat) else { throw ImportError.conversionFailed }
        let ratio = outFormat.sampleRate / inFormat.sampleRate
        let outCapacity = AVAudioFrameCount(Double(inBuffer.frameLength) * ratio) + 1024
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCapacity) else { throw ImportError.conversionFailed }

        var fed = false
        var convError: NSError?
        let status = converter.convert(to: outBuffer, error: &convError) { _, outStatus in
            if fed { outStatus.pointee = .endOfStream; return nil }
            fed = true
            outStatus.pointee = .haveData
            return inBuffer
        }
        guard status != .error, convError == nil, outBuffer.frameLength > 0 else { throw ImportError.conversionFailed }

        // تلاشي ثانيتين في النهاية
        if let samples = outBuffer.int16ChannelData?[0] {
            let total = Int(outBuffer.frameLength)
            let fade = min(total, Int(outFormat.sampleRate * 2))
            for i in 0..<fade {
                let idx = total - fade + i
                samples[idx] = Int16(Double(samples[idx]) * Double(fade - i) / Double(fade))
            }
        }

        let safeName = displayName
            .components(separatedBy: CharacterSet.alphanumerics.union(.init(charactersIn: " ")).inverted).joined()
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
        let base = safeName.isEmpty ? "sound" : String(safeName.prefix(40))
        let fileName = "custom_\(base)_\(Int(Date().timeIntervalSince1970)).caf"
        let dest = soundsDirectory.appendingPathComponent(fileName)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 22050,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        do {
            let output = try AVAudioFile(forWriting: dest, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
            try output.write(from: outBuffer)
        } catch {
            try? FileManager.default.removeItem(at: dest)
            throw ImportError.conversionFailed
        }
        return fileName
    }

    private static func extractAudio(from url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ImportError.unreadable
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        export.outputURL = out
        export.outputFileType = .m4a
        await export.export()
        guard export.status == .completed else { throw ImportError.unreadable }
        return out
    }
}

private extension URL {
    var creationDate: Date? { (try? resourceValues(forKeys: [.creationDateKey]))?.creationDate }
}

/// تشغيل تجريبي للأصوات داخل التطبيق
final class SoundPreview: ObservableObject {
    @Published var playing: String?
    private var player: AVAudioPlayer?
    private var stopWork: DispatchWorkItem?

    func toggle(_ fileName: String) {
        if playing == fileName { stop(); return }
        stop()
        guard let url = SoundLibrary.url(for: fileName) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
        playing = player == nil ? nil : fileName
        let work = DispatchWorkItem { [weak self] in self?.stop() }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
    }

    func stop() {
        stopWork?.cancel()
        player?.stop()
        player = nil
        playing = nil
    }
}
