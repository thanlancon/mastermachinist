import SwiftUI
import MachinistCore

/// The Math cards. Each card opens its own screen with a simple drawing whose letters match the fields.
enum MathCard: String, CaseIterable, Identifiable, Hashable {
    case triangle, boltCircle, converter, countersink, edgeChamfer, sineBar, taper, threadWire, arc

    var id: String { rawValue }

    var title: String {
        switch self {
        case .triangle: return "Right Triangle"
        case .boltCircle: return "Bolt Circle"
        case .converter: return "Converter"
        case .countersink: return "Countersink"
        case .edgeChamfer: return "Edge Chamfer"
        case .sineBar: return "Sine Bar"
        case .taper: return "Taper"
        case .threadWire: return "Thread Wires"
        case .arc: return "Circle and Arc"
        }
    }

    var subtitle: String {
        switch self {
        case .triangle: return "Any two values solve the rest"
        case .boltCircle: return "Hole positions on a circle"
        case .converter: return "in ↔ mm, fractions, degrees"
        case .countersink: return "Diameter ↔ Z depth"
        case .edgeChamfer: return "Z depth → offset from edge"
        case .sineBar: return "Angle ↔ gauge blocks"
        case .taper: return "Angle and taper per foot"
        case .threadWire: return "Measurement over 3 wires"
        case .arc: return "Arc length, chord, 3-point circle"
        }
    }

    /// The icon color on the Math list.
    var color: Color {
        switch self {
        case .triangle: return Theme.blue
        case .boltCircle: return .orange
        case .converter: return .green
        case .countersink: return .purple
        case .edgeChamfer: return .red
        case .sineBar: return .indigo
        case .taper: return .orange
        case .threadWire: return Theme.blue
        case .arc: return .green
        }
    }

    var icon: String {
        switch self {
        case .triangle: return "triangle.fill"
        case .boltCircle: return "circle.circle"
        case .converter: return "arrow.left.arrow.right"
        case .countersink: return "arrowtriangle.down.fill"
        case .edgeChamfer: return "square.bottomhalf.filled"
        case .sineBar: return "angle"
        case .taper: return "righttriangle.fill"
        case .threadWire: return "line.3.horizontal"
        case .arc: return "circle.lefthalf.filled"
        }
    }
}

struct MathScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(MathCard.allCases) { card in
                        NavigationLink(value: card) {
                            HStack(spacing: 12) {
                                MenuIcon(symbol: card.icon, color: card.color)
                                TitleSubtitle(title: card.title, subtitle: card.subtitle)
                            }
                        }
                        .accessibilityIdentifier("math-\(card.rawValue)")
                    }
                } footer: {
                    Text("Lengths follow the in | mm switch at the top of each card. Angles are in degrees. \(ShopCopy.disclaimer)")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Math")
            .navigationDestination(for: MathCard.self) { card in
                MathDetail(card: card).backLink("Math")
            }
        }
    }
}

struct MathDetail: View {
    var card: MathCard
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    var body: some View {
        Group {
            switch card {
            case .triangle: TriangleCard()
            case .boltCircle: BoltCircleCard()
            case .converter: ConverterCard()
            case .countersink: CountersinkCard()
            case .edgeChamfer: EdgeChamferCard()
            case .sineBar: SineBarCard()
            case .taper: TaperCard()
            case .threadWire: ThreadWireCard()
            case .arc: ArcCard()
            }
        }
        .environment(\.lengthUnit, UnitSystem(rawValue: unitRaw) ?? .inch)
        .navigationTitle(card.title)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .accessibilityIdentifier("keyboard-done")
            }
        }
    }
}

// MARK: Shared pieces

enum MathFormat {
    /// A length kept in inches, shown in the app's in | mm unit.
    static func length(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return ShopFormat.fixed(value * AppUnit.current.lengthFactor, fractionDigits: 4, locale: .current)
    }

    /// An area kept in square inches, shown in the app's unit squared.
    static func area(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        let f = AppUnit.current.lengthFactor
        return ShopFormat.fixed(value * f * f, fractionDigits: 4, locale: .current)
    }

    /// A plain number with 4 decimal places, never scaled.
    static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return ShopFormat.fixed(value, fractionDigits: 4, locale: .current)
    }

    static func angle(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return ShopFormat.fixed(value, fractionDigits: 2, locale: .current) + "°"
    }
}

/// A field named by its letter on the drawing: "A  Adjacent side".
struct LetterField: View {
    var letter: String
    var title: String
    var unit: String = ""
    @Binding var value: Double
    var digits = 4

    var body: some View {
        NumberField(title: "\(letter)  \(title)", unit: unit, value: $value, digits: digits)
    }
}

/// A result named by its letter on the drawing.
struct LetterResult: View {
    var letter: String
    var title: String
    var value: String

    var body: some View {
        LabeledContent("\(letter)  \(title)") {
            Text(value)
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("result-\(letter)")
    }
}

/// A simple line drawing. Coordinates are 0...1 across and 0...1 down, scaled to the box.
struct MathDiagram: View {
    var height: CGFloat = 190
    var draw: (inout DiagramPen) -> Void

    var body: some View {
        Canvas { context, size in
            var pen = DiagramPen(context: context, size: size)
            draw(&pen)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

struct DiagramPen {
    var context: GraphicsContext
    var size: CGSize

    func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x * size.width, y: y * size.height)
    }

    func line(_ points: [(Double, Double)], width: CGFloat = 2, dashed: Bool = false, color: Color = Theme.label, closed: Bool = false) {
        guard let first = points.first else { return }
        var path = Path()
        path.move(to: point(first.0, first.1))
        for next in points.dropFirst() { path.addLine(to: point(next.0, next.1)) }
        if closed { path.closeSubpath() }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dashed ? [5, 4] : []))
    }

    func fill(_ points: [(Double, Double)], color: Color) {
        guard let first = points.first else { return }
        var path = Path()
        path.move(to: point(first.0, first.1))
        for next in points.dropFirst() { path.addLine(to: point(next.0, next.1)) }
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    /// A circle; the radius is a fraction of the box height so circles stay round.
    func circle(_ x: Double, _ y: Double, radius: Double, width: CGFloat = 2, color: Color = Theme.label, filled: Bool = false, dashed: Bool = false) {
        let r = radius * size.height
        let center = point(x, y)
        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        let path = Path(ellipseIn: rect)
        if filled {
            context.fill(path, with: .color(color))
        } else {
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, dash: dashed ? [5, 4] : []))
        }
    }

    /// An arc around (x, y), angles in degrees with 0° pointing right and positive going up (counterclockwise on screen).
    func arc(_ x: Double, _ y: Double, radius: Double, from start: Double, to end: Double, width: CGFloat = 1.5, color: Color = Theme.blue) {
        var path = Path()
        path.addArc(center: point(x, y), radius: radius * size.height, startAngle: .degrees(-start), endAngle: .degrees(-end), clockwise: true)
        context.stroke(path, with: .color(color), lineWidth: width)
    }

    /// A letter label in the accent color.
    func label(_ text: String, _ x: Double, _ y: Double, color: Color = Theme.blue) {
        context.draw(Text(text).font(.headline.weight(.bold)).foregroundColor(color), at: point(x, y))
    }

    /// A thin line from a value box (drawn from the box's spot, so the box hides its start) to what the value measures,
    /// with a dot on the target.
    func leader(from box: (Double, Double), to target: (Double, Double)) {
        line([box, target], width: 1, color: Theme.secondary)
        let p = point(target.0, target.1)
        context.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(Theme.secondary))
    }

    /// A small word on the drawing, such as "spindle".
    func caption(_ text: String, _ x: Double, _ y: Double, color: Color = Theme.secondary) {
        context.draw(Text(text).font(.caption2).foregroundColor(color), at: point(x, y))
    }

    /// The foot of the line from p square to the line through a and b, worked out on screen so the corner looks square.
    func foot(of p: (Double, Double), on a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) {
        let w = Double(max(size.width, 1)), h = Double(max(size.height, 1))
        let ax = a.0 * w, ay = a.1 * h, bx = b.0 * w, by = b.1 * h, px = p.0 * w, py = p.1 * h
        let dx = bx - ax, dy = by - ay
        let t = ((px - ax) * dx + (py - ay) * dy) / max(dx * dx + dy * dy, 1e-9)
        return ((ax + t * dx) / w, (ay + t * dy) / h)
    }

    /// A small square mark at corner c, between the directions to p and q.
    func squareMark(at c: (Double, Double), toward p: (Double, Double), _ q: (Double, Double), size mark: Double = 9) {
        let w = Double(max(size.width, 1)), h = Double(max(size.height, 1))
        func unit(_ to: (Double, Double)) -> (Double, Double) {
            let dx = (to.0 - c.0) * w, dy = (to.1 - c.1) * h
            let l = max((dx * dx + dy * dy).squareRoot(), 1e-9)
            return (dx / l * mark / w, dy / l * mark / h)
        }
        let u = unit(p), v = unit(q)
        line([(c.0 + u.0, c.1 + u.1), (c.0 + u.0 + v.0, c.1 + u.1 + v.1), (c.0 + v.0, c.1 + v.1)], width: 1)
    }

    /// Moves point p by d screen points along the unit normal of a→b (to the left of the direction of travel on screen).
    func offset(_ p: (Double, Double), from a: (Double, Double), _ b: (Double, Double), by d: Double) -> (Double, Double) {
        let w = Double(max(size.width, 1)), h = Double(max(size.height, 1))
        let dx = (b.0 - a.0) * w, dy = (b.1 - a.1) * h
        let l = max((dx * dx + dy * dy).squareRoot(), 1e-9)
        return (p.0 + dy / l * d / w, p.1 - dx / l * d / h)
    }

    /// A dimension line with ticks at both ends.
    func dimension(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        line([(x1, y1), (x2, y2)], width: 1, color: Theme.blue)
        let dx = x2 - x1, dy = y2 - y1
        let length = max((dx * dx + dy * dy).squareRoot(), 1e-9)
        // Short ticks across the line, in box units.
        let nx = -dy / length * 0.03, ny = dx / length * 0.03
        line([(x1 - nx, y1 - ny), (x1 + nx, y1 + ny)], width: 1, color: Theme.blue)
        line([(x2 - nx, y2 - ny), (x2 + nx, y2 + ny)], width: 1, color: Theme.blue)
    }
}

// MARK: Converter

struct ConverterCard: View {
    @State private var inches = 0.0
    @State private var millimeters = 0.0
    @State private var decimal = 0.0
    @State private var degrees = 0.0
    @State private var d = 0.0
    @State private var m = 0.0
    @State private var s = 0.0

    var body: some View {
        Form {
            Section {
                NumberField(title: "Inches", unit: "in", value: $inches, digits: 4, fixed: true) {
                    millimeters = UnitConversion.millimeters(inches: inches)
                }
                NumberField(title: "Millimetres", unit: "mm", value: $millimeters, digits: 4, fixed: true) {
                    inches = UnitConversion.inches(millimeters: millimeters)
                }
            } header: {
                SectionTitle("Inch ↔ mm")
            } footer: {
                Text("Type in either field. 1 in = 25.4 mm.")
            }
            Section {
                NumberField(title: "Decimal", unit: "in", value: $decimal, digits: 4, fixed: true)
                let fraction = ShopGeometry.fraction(decimal)
                LabeledContent("Nearest 64th", value: decimal > 0 ? fraction.text : "—")
                    .accessibilityIdentifier("result-fraction")
                LabeledContent("Difference", value: decimal > 0 ? MathFormat.number(fraction.error) : "—")
            } header: {
                SectionTitle("Decimal → fraction")
            }
            Section {
                NumberField(title: "Decimal degrees", unit: "°", value: $degrees, digits: 4, fixed: true) {
                    let parts = ShopGeometry.dms(degrees)
                    d = Double(parts.degrees)
                    m = Double(parts.minutes)
                    s = parts.seconds
                }
                NumberField(title: "Degrees", unit: "°", value: $d, digits: 0) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
                NumberField(title: "Minutes", unit: "′", value: $m, digits: 0) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
                NumberField(title: "Seconds", unit: "″", value: $s, digits: 2) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
            } header: {
                SectionTitle("Degrees ↔ degrees, minutes, seconds")
            }
        }
    }
}
