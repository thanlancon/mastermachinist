import SwiftUI
import UIKit
import MachinistCore

enum Theme {
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let label = Color(uiColor: .label)
    static let secondary = Color(uiColor: .secondaryLabel)
    static let tertiary = Color(uiColor: .tertiaryLabel)
    static let separator = Color(uiColor: .separator)
    static let blue = Color(red: 0, green: 122.0 / 255.0, blue: 1)
    static let star = Color(red: 1, green: 0.8, blue: 0)
    static let searchFill = Color(uiColor: .systemGray5)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct NumberField: View {
    var title: String
    var unit: String
    @Binding var value: Double
    var digits: Int
    /// Shows every decimal place (0.2500) instead of trimming zeros (0.25).
    var fixed = false
    var onEdit: () -> Void = {}

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var displayed = ""
    @State private var replacing = false

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .foregroundStyle(Theme.label)
            Spacer(minLength: 8)
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .accessibilityIdentifier("field-\(title)")
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .frame(maxWidth: 140)
                .onChange(of: text) { _, newValue in
                    if replacing {
                        replacing = false
                        return
                    }
                    guard focused else { return }
                    guard let parsed = NumberEntry.editedValue(text: newValue, displayed: displayed, locale: .current) else { return }
                    displayed = newValue
                    guard parsed != value else { return }
                    value = parsed
                    onEdit()
                }
            Text(unit)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .frame(width: 78, alignment: .leading)
        }
        .onAppear { show(rendered) }
        .onChange(of: value) { _, newValue in
            if !focused {
                show(rendered)
                return
            }
            // Changed from outside while this field has focus, such as an Inch/Metric switch or a calculator:
            // show the new value. A value that came from typing here matches the text and is left alone.
            let typed = ShopFormat.parseDecimal(text, locale: .current) ?? 0
            if abs(typed - newValue) > 1e-9 { show(rendered) }
        }
        .onChange(of: focused) { _, isFocused in
            show(isFocused && value == 0 ? "" : rendered)
        }
    }

    private func show(_ next: String) {
        if text != next { replacing = true }
        displayed = next
        text = next
    }

    private var rendered: String {
        if fixed {
            return ShopFormat.fixed(value, fractionDigits: digits, locale: .current)
        }
        return ShopFormat.trimmed(value, maxDigits: digits, minDigits: min(1, digits), locale: .current)
    }
}

/// A size field: 4 decimal places in inches, 3 in millimetres, like every size on screen.
struct LengthField: View {
    var title: String
    var unit: UnitSystem
    @Binding var value: Double
    var onEdit: () -> Void = {}

    var body: some View {
        NumberField(title: title, unit: unit.lengthUnit, value: $value, digits: ShopFormat.lengthDigits(unit), fixed: true, onEdit: onEdit)
    }
}

/// A speed or feed field with a calculate button beside it, like NX's Feeds and Speeds dialog.
/// Typing changes only this field. The button works out the other values from it.
struct CalcField: View {
    var title: String
    var unit: String
    @Binding var value: Double
    var digits: Int
    var fixed = false
    var pending = false
    var onEdit: () -> Void
    var onCalculate: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            NumberField(title: title, unit: unit, value: $value, digits: digits, fixed: fixed, onEdit: onEdit)
            Button(action: onCalculate) {
                Image(systemName: "function")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(pending ? Color.white : Theme.blue)
                    .frame(width: 34, height: 30)
                    .background(pending ? Theme.blue : Theme.searchFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Calculate from \(title)")
            .accessibilityIdentifier("calc-\(title)")
        }
    }
}

struct MetricColumn: View {
    var title: String
    var value: String
    var unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            if !unit.isEmpty {
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SharePayload: Identifiable {
    let id = UUID()
    let urls: [URL]
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    var onDone: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            onDone()
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct OpenTool: Identifiable, Hashable {
    var id: UUID
}
