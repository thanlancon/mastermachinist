import SwiftUI
import MachinistCore

/// What a value box on a drawing is showing.
enum BoxState: Equatable {
    /// A value the person typed.
    case input
    /// A value worked out from the typed ones.
    case calculated
    /// Not typed, and it can't be worked out yet.
    case needed

    var icon: String {
        switch self {
        case .input: return "pencil"
        case .calculated: return "equal"
        case .needed: return "questionmark"
        }
    }

    var color: Color {
        switch self {
        case .input: return Theme.blue
        case .calculated: return .green
        case .needed: return .orange
        }
    }

    var spoken: String {
        switch self {
        case .input: return "typed"
        case .calculated: return "calculated"
        case .needed: return "needs a value"
        }
    }
}

/// The values typed on a drawing, and the order they were typed in.
struct DiagramEntry: Equatable {
    private(set) var values: [String: Double] = [:]
    private(set) var order: [String] = []

    init(_ defaults: [(String, Double)] = []) {
        for (key, value) in defaults {
            values[key] = value
            order.append(key)
        }
    }

    func has(_ key: String) -> Bool { values[key] != nil }
    func value(_ key: String) -> Double? { values[key] }
    /// The typed value, or 0 when the box wasn't typed in (the "missing" value for the solvers).
    subscript(_ key: String) -> Double { values[key] ?? 0 }

    /// Records a typed value; nil clears the box. In a linked `group`, only the last `keep` typed boxes stay typed:
    /// older ones turn into calculated values. A 0 in a group counts as cleared.
    mutating func set(_ key: String, _ value: Double?, group: [String] = [], keep: Int = 0) {
        order.removeAll { $0 == key }
        let inGroup = group.contains(key)
        guard let value, value.isFinite, !(inGroup && value <= 0) else {
            values[key] = nil
            return
        }
        values[key] = value
        order.append(key)
        guard inGroup, keep > 0 else { return }
        let typed = order.filter { group.contains($0) }
        for old in typed.dropLast(keep) {
            values[old] = nil
            order.removeAll { $0 == old }
        }
    }

    /// Keeps only the last `keep` typed boxes of `group`; older ones turn into calculated values.
    mutating func limit(_ group: [String], keep: Int) {
        let typed = order.filter { group.contains($0) }
        for old in typed.dropLast(keep) {
            values[old] = nil
            order.removeAll { $0 == old }
        }
    }

    func state(_ key: String, result: Double?) -> BoxState {
        if has(key) { return .input }
        if let result, result.isFinite { return .calculated }
        return .needed
    }
}

/// How a box shows its value: every Math value has 4 decimal places, except angles (2) and counts (whole numbers).
enum BoxKind {
    case length, angle, number, count

    func text(_ value: Double) -> String {
        switch self {
        case .length, .number: return ShopFormat.fixed(value, fractionDigits: 4, locale: .current)
        case .angle: return ShopFormat.fixed(value, fractionDigits: 2, locale: .current)
        case .count: return ShopFormat.fixed(value, fractionDigits: 0, locale: .current)
        }
    }
}

/// A value box that sits on a drawing. Tap it to type; leave it to see the value. A typed box keeps its value;
/// any other box shows what was worked out from the typed ones. The icon says which.
struct DiagramBox: View {
    var key: String
    @Binding var entry: DiagramEntry
    var result: Double?
    var kind: BoxKind = .length
    var caption: String? = nil
    var group: [String] = []
    var keep = 0
    /// A result only: it can't be typed in.
    var readOnly = false
    /// Wide enough for values like 1234.5678; angle boxes can be narrower (123.45°).
    var width: CGFloat = 94
    /// A second, wider group: only the last `outerKeep` typed boxes in it stay typed (the taper's three givens).
    var outerGroup: [String] = []
    var outerKeep = 0

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var programmatic: String?
    @Environment(\.lengthUnit) private var lengthUnit

    /// Lengths are kept in inches and shown in the app's unit; angles and plain numbers are never scaled.
    private var factor: Double { kind == .length ? lengthUnit.lengthFactor : 1 }

    private var state: BoxState { entry.state(key, result: result) }
    private var shown: Double? {
        if let typed = entry.value(key) { return typed * factor }
        if let result, result.isFinite { return result * factor }
        return nil
    }
    private var rendered: String { shown.map(kind.text) ?? "" }

    var body: some View {
        VStack(spacing: 1) {
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 3) {
                Image(systemName: state.icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(state.color)
                    .frame(width: 12)
                TextField(rendered.isEmpty ? "–" : rendered, text: $text)
                    .keyboardType(.decimalPad)
                    .font(.footnote.weight(state == .input ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(state == .calculated ? Color.green : Theme.label)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .focused($focused)
                    .disabled(readOnly)
                    .accessibilityIdentifier("box-\(key)")
                    .accessibilityLabel(caption ?? key)
                    .accessibilityHint(state.spoken)
                if kind == .angle {
                    Text("°").font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 5)
        .frame(width: width)
        // Solid, so the leader line that runs to the box's center is hidden under it.
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(focused ? Theme.blue : state.color.opacity(0.7), lineWidth: focused ? 2 : 1)
        )
        .onAppear { show(rendered) }
        .onChange(of: rendered) { _, next in
            if !focused { show(next) }
        }
        .onChange(of: focused) { _, isFocused in
            // Typing starts from an empty box (the old value shows faintly behind); leaving shows the value again.
            show(isFocused ? "" : rendered)
        }
        .onChange(of: text) { _, newValue in
            if programmatic == newValue {
                programmatic = nil
                return
            }
            guard focused else { return }
            if newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                entry.set(key, nil, group: group, keep: keep)
            } else if let parsed = ShopFormat.parseDecimal(newValue, locale: .current) {
                entry.set(key, parsed / factor, group: group, keep: keep)
                if outerKeep > 0 { entry.limit(outerGroup, keep: outerKeep) }
            }
        }
    }

    private func show(_ next: String) {
        if text != next { programmatic = next }
        text = next
    }
}

/// Where a box sits on a drawing: 0...1 across and 0...1 down.
private struct DiagramSpot: LayoutValueKey {
    static let defaultValue = CGPoint(x: 0.5, y: 0.5)
}

extension View {
    /// Places a view on a drawing at (x, y), 0...1 across and down. Boxes near an edge are pushed inside.
    func spot(_ x: Double, _ y: Double) -> some View {
        layoutValue(key: DiagramSpot.self, value: CGPoint(x: x, y: y))
    }

    func spot(_ point: (Double, Double)) -> some View {
        spot(point.0, point.1)
    }
}

/// Lays out boxes over a drawing by their spots.
struct DiagramLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let spot = subview[DiagramSpot.self]
            let size = subview.sizeThatFits(.unspecified)
            let halfW = min(size.width / 2, bounds.width / 2)
            let halfH = min(size.height / 2, bounds.height / 2)
            let x = min(max(bounds.minX + spot.x * bounds.width, bounds.minX + halfW), bounds.maxX - halfW)
            let y = min(max(bounds.minY + spot.y * bounds.height, bounds.minY + halfH), bounds.maxY - halfH)
            subview.place(at: CGPoint(x: x, y: y), anchor: .center, proposal: .unspecified)
        }
    }
}

/// A drawing with value boxes on it.
struct DrawingInput<Boxes: View>: View {
    var height: CGFloat
    var draw: (inout DiagramPen) -> Void
    var boxes: Boxes

    init(height: CGFloat, draw: @escaping (inout DiagramPen) -> Void, @ViewBuilder boxes: () -> Boxes) {
        self.height = height
        self.draw = draw
        self.boxes = boxes()
    }

    var body: some View {
        MathDiagram(height: height, draw: draw)
            .overlay {
                DiagramLayout { boxes }
            }
    }
}

/// The key to the box icons, shown under each drawing.
struct DiagramLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            item(.input, "You typed")
            item(.calculated, "Calculated")
            item(.needed, "Needs a value")
        }
        .font(.caption)
        .foregroundStyle(Theme.secondary)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func item(_ state: BoxState, _ title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: state.icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(state.color)
            Text(title)
        }
    }
}

/// Puts a drawing in its own form row, nearly edge to edge, with the icon key under it.
struct DrawingSection<Content: View, Footer: View>: View {
    var title: String?
    var content: Content
    var footer: Footer

    init(_ title: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.content = content()
        self.footer = footer()
    }

    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    var body: some View {
        // Every drawing card starts with the app's in | mm switch. A second, titled drawing on the same card doesn't repeat it.
        if title == nil {
            UnitSwitchRow(unit: Binding(get: { UnitSystem(rawValue: unitRaw) ?? .inch }, set: { unitRaw = $0.rawValue }))
        }
        Section {
            VStack(spacing: 8) {
                content
                DiagramLegend()
            }
            .listRowInsets(EdgeInsets(top: 10, leading: 6, bottom: 10, trailing: 6))
        } header: {
            if let title { SectionTitle(title) }
        } footer: {
            footer
        }
    }
}

// MARK: Point boxes

/// One coordinate in a point box: "X" or "Y" and its value. A coordinate of 0 is a real value, and the keyboard
/// has a minus sign, because readout positions can be negative.
struct PointField: View {
    var axis: String
    var key: String
    @Binding var entry: DiagramEntry
    var result: Double?
    var readOnly = false
    var spokenName: String

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var programmatic: String?
    @Environment(\.lengthUnit) private var lengthUnit

    private var state: BoxState { entry.state(key, result: result) }
    private var rendered: String {
        if let typed = entry.value(key) { return BoxKind.length.text(typed * lengthUnit.lengthFactor) }
        if let result, result.isFinite { return BoxKind.length.text(result * lengthUnit.lengthFactor) }
        return ""
    }

    var body: some View {
        HStack(spacing: 3) {
            Text(axis)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 10)
            Image(systemName: state.icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(state.color)
                .frame(width: 11)
            TextField(rendered.isEmpty ? "–" : rendered, text: $text)
                .keyboardType(.numbersAndPunctuation)
                .font(.footnote.weight(state == .input ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(state == .calculated ? Color.green : Theme.label)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .focused($focused)
                .disabled(readOnly)
                .accessibilityIdentifier("box-\(key)")
                .accessibilityLabel("\(spokenName) \(axis)")
                .accessibilityHint(state.spoken)
        }
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(focused ? Theme.blue : .clear, lineWidth: 1.5)
        )
        .onAppear { show(rendered) }
        .onChange(of: rendered) { _, next in
            if !focused { show(next) }
        }
        .onChange(of: focused) { _, isFocused in
            show(isFocused ? "" : rendered)
        }
        .onChange(of: text) { _, newValue in
            if programmatic == newValue {
                programmatic = nil
                return
            }
            guard focused else { return }
            if newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                entry.set(key, nil)
            } else if let parsed = ShopFormat.parseDecimal(newValue, locale: .current) {
                entry.set(key, parsed / lengthUnit.lengthFactor)
            }
        }
    }

    private func show(_ next: String) {
        if text != next { programmatic = next }
        text = next
    }
}

/// A point on a drawing: one box with its X and Y. Keys are `<name>x` and `<name>y`.
struct PointBox: View {
    var name: String
    var caption: String
    @Binding var entry: DiagramEntry
    var resultX: Double? = nil
    var resultY: Double? = nil
    var readOnly = false
    var width: CGFloat = 104

    private var state: BoxState {
        let x = entry.state(name + "x", result: resultX), y = entry.state(name + "y", result: resultY)
        if x == .input && y == .input { return .input }
        if x == .needed || y == .needed { return .needed }
        return .calculated
    }

    var body: some View {
        VStack(spacing: 1) {
            Text(caption)
                .font(.caption2)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            PointField(axis: "X", key: name + "x", entry: $entry, result: resultX, readOnly: readOnly, spokenName: caption)
            PointField(axis: "Y", key: name + "y", entry: $entry, result: resultY, readOnly: readOnly, spokenName: caption)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .frame(width: width)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(state.color.opacity(0.7), lineWidth: 1)
        )
    }
}

extension DiagramEntry {
    /// The point typed in the point box `name`, once both its X and Y are typed.
    func point(_ name: String) -> ComparatorGeometry.Point? {
        guard has(name + "x"), has(name + "y") else { return nil }
        return ComparatorGeometry.Point(self[name + "x"], self[name + "y"])
    }
}

/// The unit lengths on a Math or Comparator card are shown in. Values are always kept in inches.
private struct LengthUnitKey: EnvironmentKey {
    static let defaultValue = UnitSystem.inch
}

extension EnvironmentValues {
    var lengthUnit: UnitSystem {
        get { self[LengthUnitKey.self] }
        set { self[LengthUnitKey.self] = newValue }
    }
}

extension UnitSystem {
    /// Multiply inches by this to show them in this unit.
    var lengthFactor: Double { self == .metric ? ShopMath.millimetersPerInch : 1 }
}
