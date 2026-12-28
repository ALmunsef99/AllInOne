import UIKit
import SwiftUI

enum Theme {
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let accent = Color.accentColor

    /// حركات موحدة في كل التطبيق
    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.82)
    static let bouncy = Animation.spring(response: 0.35, dampingFraction: 0.6)

    /// لون الخلفية حسب وقت اليوم (فجر، نهار، عصر، مغرب، ليل)
    static func skyColors(for date: Date = Date()) -> [Color] { SharedPalette.sky(for: date) }

    static func color(for category: ExpenseCategory) -> Color {
        switch category {
        case .food: return .orange
        case .transport: return .blue
        case .bills: return .red
        case .shopping: return .pink
        case .other: return .gray
        }
    }
}

/// بطاقة بعنوان
struct Card<Content: View>: View {
    var title: String?
    var icon: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 6) {
                    if let icon { Image(systemName: icon).foregroundStyle(Theme.accent) }
                    Text(title).font(.headline)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .cardSurface()
        .scrollReveal()
    }
}

extension View {
    /// سطح البطاقة: لون ناعم + حد خفيف + ظل هادئ
    func cardSurface(cornerRadius: CGFloat = 20) -> some View {
        self
            .background(Theme.card, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.primary.opacity(0.06), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.06), radius: 10, x: 0, y: 4)
    }

    /// تظهر العناصر بلطف عند دخولها للشاشة أثناء التمرير
    func scrollReveal() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.4)
                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                .blur(radius: phase.isIdentity ? 0 : 1.5)
        }
    }

    /// ظهور متتابع عند فتح الشاشة (index يحدد التأخير)
    func appearAnimation(index: Int = 0) -> some View {
        modifier(AppearModifier(delay: Double(index) * 0.06))
    }
}

extension View {
    /// انتقال "تكبير" من البطاقة إلى الصفحة (iOS 18+)، وفي iOS 17 الانتقال العادي
    @ViewBuilder
    func zoomSource(id: String, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    @ViewBuilder
    func zoomDestination(id: String, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            self.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }
}

private struct AppearModifier: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 18)
            .onAppear {
                guard !shown else { return }
                withAnimation(Theme.spring.delay(delay)) { shown = true }
            }
    }
}

/// زر يصغر قليلاً عند الضغط مع اهتزاز خفيف
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Theme.bouncy, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String = ""

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            if !message.isEmpty { Text(message) }
        }
    }
}

/// حقل إدخال رقم عشري يقبل الأرقام العربية والإنجليزية.
/// النص المكتوب يبقى ملك الحقل أثناء الكتابة (لا يُعاد ضبطه من الخارج وهو نشط)،
/// حتى تظهر الأرقام فوراً أثناء الكتابة.
struct AmountField: View {
    var title: String
    @Binding var value: Double
    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .focused($focused)
            .foregroundStyle(.primary)
            .environment(\.layoutDirection, .leftToRight)
            .multilineTextAlignment(.trailing)
            .onAppear { text = value == 0 ? "" : Self.plain(value) }
            .onChange(of: text) { _, newValue in
                let parsed = Self.parse(newValue) ?? 0
                if parsed != value { value = parsed }
            }
            .onChange(of: value) { _, newValue in
                // تعبئة من الخارج فقط (مثلاً عند فتح عنصر للتعديل)، وليس أثناء الكتابة
                guard !focused else { return }
                if (Self.parse(text) ?? 0) != newValue {
                    text = newValue == 0 ? "" : Self.plain(newValue)
                }
            }
            .toolbar {
                if focused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("تم") { focused = false }.bold()
                    }
                }
            }
    }

    static func plain(_ v: Double) -> String {
        let s = String(format: "%.3f", v)
        var trimmed = s
        while trimmed.contains(".") && (trimmed.hasSuffix("0") || trimmed.hasSuffix(".")) {
            trimmed.removeLast()
        }
        return trimmed
    }

    static func parse(_ s: String) -> Double? {
        let arabic = ["٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9", "٫": ".", ",": "."]
        var normalized = s
        for (k, v) in arabic { normalized = normalized.replacingOccurrences(of: k, with: v) }
        return Double(normalized.trimmingCharacters(in: .whitespaces))
    }
}

/// شريط تقدم دائري
struct RingProgress: View {
    var progress: Double  // 0...1
    var color: Color = Theme.accent
    var lineWidth: CGFloat = 8
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(AngularGradient(colors: [color.opacity(0.6), color], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.9).delay(0.15)) { shown = max(0, min(1, progress)) }
        }
        .onChange(of: progress) { _, p in
            withAnimation(Theme.spring) { shown = max(0, min(1, p)) }
        }
    }
}

/// نقش هندسي خفيف (نجوم ثمانية) يُستخدم كزخرفة خلفية
struct StarPattern: View {
    var spacing: CGFloat = 34
    var opacity: Double = 0.08

    var body: some View {
        Canvas { ctx, size in
            let r = spacing * 0.28
            var y: CGFloat = 0
            var row = 0
            while y < size.height + spacing {
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : spacing / 2
                while x < size.width + spacing {
                    var path = Path()
                    for i in 0..<16 {
                        let angle = Double(i) * .pi / 8
                        let radius = i.isMultiple(of: 2) ? r : r * 0.55
                        let p = CGPoint(x: x + radius * cos(angle), y: y + radius * sin(angle))
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    path.closeSubpath()
                    ctx.stroke(path, with: .color(.white.opacity(opacity)), lineWidth: 1)
                    x += spacing
                }
                y += spacing * 0.86
                row += 1
            }
        }
        .allowsHitTesting(false)
    }
}
