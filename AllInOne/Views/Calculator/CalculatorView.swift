import UIKit
import SwiftUI

/// منطق الحاسبة (يستخدم Decimal لتفادي أخطاء الكسور مثل 0.1 + 0.2)
final class CalculatorModel: ObservableObject {
    enum Op: String { case add = "+", sub = "−", mul = "×", div = "÷" }

    @Published private(set) var display = "0"
    @Published private(set) var expression = ""
    @Published private(set) var activeOp: Op?

    private var accumulator: Decimal?
    private var pendingOp: Op?
    private var typingNew = true

    private var current: Decimal { Decimal(string: display) ?? 0 }

    func digit(_ d: String) {
        if display == "خطأ" { clear() }
        if typingNew {
            display = d == "." ? "0." : d
            typingNew = false
        } else {
            if d == "." && display.contains(".") { return }
            if display == "0" && d != "." { display = d } else if display.count < 16 { display += d }
        }
        activeOp = nil
    }

    func operation(_ op: Op) {
        if display == "خطأ" { return }
        if let acc = accumulator, let p = pendingOp, !typingNew {
            guard let r = compute(acc, p, current) else { return error() }
            accumulator = r
            display = format(r)
        } else if accumulator == nil || !typingNew {
            accumulator = current
        }
        pendingOp = op
        activeOp = op
        expression = "\(format(accumulator ?? 0)) \(op.rawValue)"
        typingNew = true
    }

    func equals() {
        guard let acc = accumulator, let p = pendingOp else { return }
        let rhs = current
        guard let r = compute(acc, p, rhs) else { return error() }
        expression = "\(format(acc)) \(p.rawValue) \(format(rhs)) ="
        display = format(r)
        accumulator = nil
        pendingOp = nil
        activeOp = nil
        typingNew = true
    }

    /// النسبة: إذا كانت هناك عملية جمع/طرح تُحسب كنسبة من الرقم الأول (مثل 200 + 10% = 220)
    func percent() {
        let v = current
        let result: Decimal
        if let acc = accumulator, let p = pendingOp, p == .add || p == .sub {
            result = acc * v / 100
        } else {
            result = v / 100
        }
        display = format(result)
        typingNew = false
    }

    func toggleSign() {
        guard display != "0", display != "خطأ" else { return }
        display = display.hasPrefix("-") ? String(display.dropFirst()) : "-" + display
    }

    func backspace() {
        guard !typingNew, display != "خطأ" else { return }
        display.removeLast()
        if display.isEmpty || display == "-" { display = "0"; typingNew = true }
    }

    func clear() {
        display = "0"; expression = ""; accumulator = nil; pendingOp = nil; activeOp = nil; typingNew = true
    }

    private func error() {
        display = "خطأ"; expression = ""; accumulator = nil; pendingOp = nil; activeOp = nil; typingNew = true
    }

    private func compute(_ a: Decimal, _ op: Op, _ b: Decimal) -> Decimal? {
        switch op {
        case .add: return a + b
        case .sub: return a - b
        case .mul: return a * b
        case .div: return b == 0 ? nil : a / b
        }
    }

    private func format(_ value: Decimal) -> String {
        var v = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &v, 10, .plain)
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 10
        return f.string(from: rounded as NSDecimalNumber) ?? "0"
    }
}

struct CalculatorView: View {
    @StateObject private var model = CalculatorModel()
    @State private var converting = false

    private enum Key: Hashable {
        case digit(String), op(CalculatorModel.Op), clear, back, percent, sign, equals

        var label: String {
            switch self {
            case .digit(let d): return d
            case .op(let o): return o.rawValue
            case .clear: return "AC"
            case .back: return "⌫"
            case .percent: return "%"
            case .sign: return "±"
            case .equals: return "="
            }
        }
    }

    private let rows: [[Key]] = [
        [.clear, .back, .percent, .op(.div)],
        [.digit("7"), .digit("8"), .digit("9"), .op(.mul)],
        [.digit("4"), .digit("5"), .digit("6"), .op(.sub)],
        [.digit("1"), .digit("2"), .digit("3"), .op(.add)],
        [.sign, .digit("0"), .digit("."), .equals]
    ]

    var body: some View {
        VStack(spacing: 0) {
            Picker("النوع", selection: $converting) {
                Text("حاسبة").tag(false)
                Text("تحويل عملات").tag(true)
            }
            .pickerStyle(.segmented)
            .padding()
            if converting {
                // الرقم الموجود في الحاسبة ينتقل للتحويل
                CurrencyConverterView(initialAmount: Double(model.display) ?? 0)
            } else {
                keypad
            }
        }
        .background(Theme.background)
        .animation(Theme.spring, value: converting)
        .navigationTitle("الحاسبة")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var keypad: some View {
        VStack(spacing: 12) {
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(model.expression)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(model.display)
                    .font(.system(size: 64, weight: .light, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contextMenu {
                        Button { UIPasteboard.general.string = model.display } label: { Label("نسخ", systemImage: "doc.on.doc") }
                    }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 24)

            ForEach(rows, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { key in
                        button(key)
                    }
                }
            }
        }
        .padding()
        .padding(.bottom, 8)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func button(_ key: Key) -> some View {
        let isOp: Bool
        let isActive: Bool
        switch key {
        case .op(let o): isOp = true; isActive = model.activeOp == o
        case .equals: isOp = true; isActive = false
        default: isOp = false; isActive = false
        }
        let isFunc: Bool = {
            switch key { case .clear, .back, .percent, .sign: return true; default: return false }
        }()

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            switch key {
            case .digit(let d): model.digit(d)
            case .op(let o): model.operation(o)
            case .clear: model.clear()
            case .back: model.backspace()
            case .percent: model.percent()
            case .sign: model.toggleSign()
            case .equals: model.equals()
            }
        } label: {
            Text(key.label)
                .font(.system(size: 28, weight: .medium, design: .rounded))
                .frame(maxWidth: .infinity)
                .frame(height: 72)
                .foregroundStyle(isActive ? Theme.accent : (isOp ? .white : .primary))
                .background(
                    isActive ? Color.white : (isOp ? Theme.accent : (isFunc ? Color(.systemGray4) : Theme.card)),
                    in: RoundedRectangle(cornerRadius: 20)
                )
        }
        .buttonStyle(.plain)
    }
}
