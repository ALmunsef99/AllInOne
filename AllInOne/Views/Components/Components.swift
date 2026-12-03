import UIKit
import SwiftUI

enum Theme {
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let accent = Color.accentColor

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
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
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

/// حقل إدخال رقم عشري يقبل الأرقام العربية والإنجليزية
struct AmountField: View {
    var title: String
    @Binding var value: Double
    @State private var text: String = ""

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .onAppear { text = value == 0 ? "" : Self.plain(value) }
            .onChange(of: text) { _, newValue in
                value = Self.parse(newValue) ?? 0
            }
            .onChange(of: value) { _, newValue in
                // عند تعبئة القيمة من الخارج (مثلاً عند التعديل)
                if (Self.parse(text) ?? 0) != newValue {
                    text = newValue == 0 ? "" : Self.plain(newValue)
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

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
