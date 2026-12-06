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
        case .sineBar: return "Angle ↔ gauge block stack"
        case .taper: return "Angle and taper per foot"
        case .threadWire: return "Measurement over 3 wires"
        case .arc: return "Chord, sagitta, 3 points"
        }
    }

    var icon: String {
        switch self {
        case .triangle: return "triangle"
        case .boltCircle: return "circle.dotted"
        case .converter: return "arrow.left.arrow.right"
        case .countersink: return "arrowtriangle.down"
        case .edgeChamfer: return "square.bottomhalf.filled"
        case .sineBar: return "angle"
        case .taper: return "cone"
        case .threadWire: return "line.3.horizontal"
        case .arc: return "circle.lefthalf.filled"
        }
    }
}

struct MathScreen: View {
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(MathCard.allCases) { card in
                        NavigationLink(value: card) {
                            MathCardView(card: card)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("math-\(card.rawValue)")
                    }
                }
                .padding(16)
                Text("Lengths use whatever unit you type: keep every length on a card in the same unit. Angles are in degrees. \(ShopCopy.disclaimer)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }
            .background(Theme.background)
            .navigationTitle("Math")
            .navigationDestination(for: MathCard.self) { card in
                MathDetail(card: card)
            }
        }
    }
}

struct MathCardView: View {
    var card: MathCard

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: card.icon)
                .font(.title2)
                .foregroundStyle(Theme.blue)
            Text(card.title)
                .font(.headline)
                .foregroundStyle(Theme.label)
            Text(card.subtitle)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct MathDetail: View {
    var card: MathCard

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
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Shared pieces

enum MathFormat {
    static func length(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return ShopFormat.fixed(value, fractionDigits: 4, locale: .current)
    }

    static func angle(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return ShopFormat.trimmed(value, maxDigits: 4, minDigits: 1, locale: .current) + "°"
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

// MARK: Right triangle

struct TriangleCard: View {
    @State private var a = 0.0
    @State private var b = 0.0
    @State private var c = 0.0
    @State private var theta = 0.0

    private var solved: ShopGeometry.RightTriangle? {
        ShopGeometry.rightTriangle(a: a, b: b, c: c, theta: theta)
    }

    private var given: Int { [a, b, c, theta].filter { $0 > 0 }.count }

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    pen.fill([(0.12, 0.85), (0.85, 0.85), (0.85, 0.15)], color: Theme.blue.opacity(0.08))
                    pen.line([(0.12, 0.85), (0.85, 0.85), (0.85, 0.15)], closed: true)
                    pen.line([(0.80, 0.85), (0.80, 0.78), (0.85, 0.78)], width: 1)
                    pen.arc(0.12, 0.85, radius: 0.18, from: 0, to: 38)
                    pen.label("A", 0.49, 0.93)
                    pen.label("B", 0.91, 0.50)
                    pen.label("C", 0.43, 0.42)
                    pen.label("θ", 0.30, 0.78)
                }
            } footer: {
                Text("Fill in any two values, at least one a side. Leave the others at 0.")
            }
            Section("Inputs") {
                LetterField(letter: "A", title: "Side next to θ", value: $a)
                LetterField(letter: "B", title: "Side across from θ", value: $b)
                LetterField(letter: "C", title: "Hypotenuse", value: $c)
                LetterField(letter: "θ", title: "Angle", unit: "°", value: $theta)
                Button("Clear") { a = 0; b = 0; c = 0; theta = 0 }
            }
            Section("Results") {
                if given > 2 {
                    Text("Only two values are used. Clear the others to be sure which two.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if let solved {
                    LetterResult(letter: "A", title: "Side next to θ", value: MathFormat.length(solved.a))
                    LetterResult(letter: "B", title: "Side across from θ", value: MathFormat.length(solved.b))
                    LetterResult(letter: "C", title: "Hypotenuse", value: MathFormat.length(solved.c))
                    LetterResult(letter: "θ", title: "Angle", value: MathFormat.angle(solved.theta))
                    LetterResult(letter: "90−θ", title: "Other angle", value: MathFormat.angle(solved.otherAngle))
                    LabeledContent("Area", value: MathFormat.length(solved.area))
                } else {
                    Text(given < 2 ? "Enter two values." : "These values can't make a right triangle.")
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

// MARK: Bolt circle

struct BoltCircleCard: View {
    @State private var diameter = 0.0
    @State private var count = 6.0
    @State private var start = 0.0
    @State private var centerX = 0.0
    @State private var centerY = 0.0

    private var holes: [ShopGeometry.BoltHole] {
        ShopGeometry.boltCircle(diameter: diameter, count: Int(count.rounded()), startAngle: start, centerX: centerX, centerY: centerY)
    }

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    let shown = max(1, min(24, Int(count.rounded())))
                    let r = 0.36
                    // Keep the circle round: x spacing is scaled by height / width.
                    let sx = pen.size.height / max(pen.size.width, 1)
                    pen.line([(0.5 - 0.48 * sx * 1.3, 0.5), (0.5 + 0.48 * sx * 1.3, 0.5)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.5, 0.04), (0.5, 0.96)], width: 1, dashed: true, color: Theme.secondary)
                    pen.circle(0.5, 0.5, radius: r, dashed: true)
                    for index in 0..<shown {
                        let t = (start + 360 * Double(index) / Double(shown)) * .pi / 180
                        pen.circle(0.5 + r * cos(t) * sx, 0.5 - r * sin(t), radius: 0.045, color: index == 0 ? Theme.blue : Theme.label, filled: true)
                    }
                    let t0 = start * .pi / 180
                    pen.line([(0.5, 0.5), (0.5 + r * cos(t0) * sx, 0.5 - r * sin(t0))], width: 1, color: Theme.blue)
                    pen.arc(0.5, 0.5, radius: 0.12, from: 0, to: max(start, 0.1))
                    pen.label("S", 0.5 + 0.2 * sx, 0.42)
                    pen.label("D", 0.5 - r * 0.72 * sx, 0.5 - r * 0.72 - 0.08)
                    pen.label("1", 0.5 + (r + 0.11) * cos(t0) * sx, 0.5 - (r + 0.11) * sin(t0))
                    pen.label("X,Y", 0.5 + 0.09 * sx * 2.2, 0.58, color: Theme.secondary)
                }
            } footer: {
                Text("0° points right (+X) and angles go counterclockwise. Hole 1 is at the start angle S.")
            }
            Section("Inputs") {
                LetterField(letter: "D", title: "Bolt circle diameter", value: $diameter)
                LetterField(letter: "N", title: "Number of holes", value: $count, digits: 0)
                LetterField(letter: "S", title: "Start angle", unit: "°", value: $start)
                LetterField(letter: "X", title: "Center X", value: $centerX)
                LetterField(letter: "Y", title: "Center Y", value: $centerY)
            }
            Section("Holes") {
                if holes.isEmpty {
                    Text("Enter the diameter and number of holes.").foregroundStyle(Theme.secondary)
                } else {
                    if let spacing = ShopGeometry.boltSpacing(diameter: diameter, count: holes.count) {
                        LabeledContent("Hole to hole", value: MathFormat.length(spacing))
                    }
                    ForEach(holes, id: \.number) { hole in
                        HStack {
                            Text("\(hole.number)").font(.body.weight(.semibold)).frame(width: 28, alignment: .leading)
                            Text(MathFormat.angle(hole.angle)).foregroundStyle(Theme.secondary)
                            Spacer()
                            Text("X \(MathFormat.length(hole.x))   Y \(MathFormat.length(hole.y))").monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("hole-\(hole.number)")
                    }
                }
            }
        }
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
                NumberField(title: "Inches", unit: "in", value: $inches, digits: 4) {
                    millimeters = UnitConversion.millimeters(inches: inches)
                }
                NumberField(title: "Millimetres", unit: "mm", value: $millimeters, digits: 3) {
                    inches = UnitConversion.inches(millimeters: millimeters)
                }
            } header: {
                Text("Inch ↔ mm")
            } footer: {
                Text("Type in either field. 1 in = 25.4 mm.")
            }
            Section {
                NumberField(title: "Decimal", unit: "in", value: $decimal, digits: 4)
                let fraction = ShopGeometry.fraction(decimal)
                LabeledContent("Nearest 64th", value: decimal > 0 ? fraction.text : "—")
                    .accessibilityIdentifier("result-fraction")
                LabeledContent("Difference", value: decimal > 0 ? MathFormat.length(fraction.error) : "—")
            } header: {
                Text("Decimal → fraction")
            }
            Section {
                NumberField(title: "Decimal degrees", unit: "°", value: $degrees, digits: 4) {
                    let parts = ShopGeometry.dms(degrees)
                    d = Double(parts.degrees)
                    m = Double(parts.minutes)
                    s = parts.seconds
                }
                NumberField(title: "Degrees", unit: "°", value: $d, digits: 0) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
                NumberField(title: "Minutes", unit: "′", value: $m, digits: 0) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
                NumberField(title: "Seconds", unit: "″", value: $s, digits: 2) { degrees = ShopGeometry.decimalDegrees(degrees: d, minutes: m, seconds: s) }
            } header: {
                Text("Degrees ↔ degrees, minutes, seconds")
            }
        }
    }
}

// MARK: Countersink

struct CountersinkCard: View {
    @State private var angle = 90.0
    @State private var tip = 0.0
    @State private var diameter = 0.0
    @State private var depth = 0.0

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    pen.fill([(0.05, 0.25), (0.25, 0.25), (0.45, 0.8), (0.55, 0.8), (0.75, 0.25), (0.95, 0.25), (0.95, 0.95), (0.05, 0.95)], color: Theme.secondary.opacity(0.15))
                    pen.line([(0.05, 0.25), (0.25, 0.25), (0.45, 0.8), (0.55, 0.8), (0.75, 0.25), (0.95, 0.25)])
                    pen.dimension(0.25, 0.12, 0.75, 0.12)
                    pen.label("D", 0.5, 0.05)
                    pen.dimension(0.86, 0.25, 0.86, 0.8)
                    pen.line([(0.55, 0.8), (0.9, 0.8)], width: 1, dashed: true, color: Theme.secondary)
                    pen.label("Z", 0.92, 0.52)
                    pen.label("T", 0.5, 0.88)
                    pen.line([(0.45, 0.8), (0.33, 0.47)], width: 1, dashed: true, color: Theme.blue)
                    pen.label("α", 0.5, 0.58)
                }
            } footer: {
                Text("α is the tool's included angle (82° for most inch flat-head screws, 90° for metric, 90° or 120° for spot drills). T is the tip diameter: 0 for a sharp point.")
            }
            Section("Tool") {
                LetterField(letter: "α", title: "Tool angle", unit: "°", value: $angle, digits: 1)
                LetterField(letter: "T", title: "Tip diameter", value: $tip)
            }
            Section {
                LetterField(letter: "D", title: "Top diameter", value: $diameter)
                LetterResult(letter: "Z", title: "Depth", value: diameter > 0 ? MathFormat.length(ShopGeometry.countersinkDepth(diameter: diameter, toolAngle: angle, tipDiameter: tip)) : "—")
            } header: {
                Text("Diameter → Z depth")
            }
            Section {
                LetterField(letter: "Z", title: "Depth", value: $depth)
                LetterResult(letter: "D", title: "Top diameter", value: depth > 0 ? MathFormat.length(ShopGeometry.countersinkDiameter(depth: depth, toolAngle: angle, tipDiameter: tip)) : "—")
            } header: {
                Text("Z depth → diameter")
            }
        }
    }
}

// MARK: Edge chamfer

struct EdgeChamferCard: View {
    @State private var angle = 90.0
    @State private var tip = 0.0
    @State private var size = 0.0
    @State private var depth = 0.0

    private var result: ShopGeometry.EdgeChamfer? {
        ShopGeometry.edgeChamfer(size: size, toolAngle: angle, tipDiameter: tip, depth: depth)
    }

    var body: some View {
        Form {
            Section {
                MathDiagram(height: 210) { pen in
                    // The part: top face at y 0.3, side wall at x 0.5, chamfer from (0.38, 0.3) to (0.5, 0.42).
                    pen.fill([(0.04, 0.3), (0.38, 0.3), (0.5, 0.42), (0.5, 0.97), (0.04, 0.97)], color: Theme.secondary.opacity(0.15))
                    pen.line([(0.04, 0.3), (0.38, 0.3), (0.5, 0.42), (0.5, 0.97)])
                    pen.line([(0.38, 0.3), (0.5, 0.3), (0.5, 0.42)], width: 1, dashed: true, color: Theme.secondary)
                    // The tool: cone tip at depth Z, center line at X from the edge.
                    pen.line([(0.62, 0.05), (0.62, 0.8)], width: 1, dashed: true, color: Theme.blue)
                    pen.line([(0.26, 0.06), (0.56, 0.62), (0.68, 0.62), (0.98, 0.06)], width: 2, color: Theme.blue)
                    pen.dimension(0.38, 0.22, 0.5, 0.22)
                    pen.label("C", 0.44, 0.15)
                    pen.dimension(0.5, 0.7, 0.62, 0.7)
                    pen.label("X", 0.56, 0.78)
                    pen.dimension(0.86, 0.3, 0.86, 0.62)
                    pen.line([(0.5, 0.3), (0.9, 0.3)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.68, 0.62), (0.9, 0.62)], width: 1, dashed: true, color: Theme.secondary)
                    pen.label("Z", 0.92, 0.46)
                    pen.label("T", 0.62, 0.55)
                    pen.label("α", 0.62, 0.3)
                }
            } footer: {
                Text("The chamfer angle is the tool angle α. C is the chamfer width on the top face. Z is how far the tool tip goes below the top. X is the tool center's distance from the edge, away from the part.")
            }
            Section("Tool") {
                LetterField(letter: "α", title: "Tool angle", unit: "°", value: $angle, digits: 1)
                LetterField(letter: "T", title: "Tip diameter", value: $tip)
            }
            Section("Chamfer") {
                LetterField(letter: "C", title: "Chamfer size", value: $size)
                LetterField(letter: "Z", title: "Z depth", value: $depth)
            }
            Section("Results") {
                if let result {
                    LetterResult(letter: "X", title: "Offset from edge", value: MathFormat.length(result.offset))
                    LabeledContent("Smallest Z", value: MathFormat.length(result.minimumDepth))
                    LabeledContent("Chamfer face", value: MathFormat.length(result.faceWidth))
                    if result.tipCutsChamfer {
                        Label("Z is too shallow: the tool tip would cut into the chamfer and leave a step. Go at least \(MathFormat.length(result.minimumDepth)) deep.", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("chamfer-warning")
                    }
                    if result.offset < 0 {
                        Text("A negative X puts the tool center over the part.")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                } else {
                    Text("Enter the chamfer size and Z depth.").foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

// MARK: Sine bar

struct SineBarCard: View {
    @State private var length = 5.0
    @State private var angle = 0.0
    @State private var stack = 0.0

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    pen.line([(0.04, 0.9), (0.96, 0.9)], width: 2, color: Theme.secondary)
                    pen.fill([(0.72, 0.9), (0.86, 0.9), (0.86, 0.55), (0.72, 0.55)], color: Theme.secondary.opacity(0.25))
                    pen.line([(0.72, 0.9), (0.86, 0.9), (0.86, 0.55), (0.72, 0.55)], width: 1, closed: true)
                    pen.circle(0.2, 0.84, radius: 0.06)
                    pen.circle(0.79, 0.49, radius: 0.06)
                    pen.line([(0.12, 0.78), (0.86, 0.34)], width: 6, color: Theme.label)
                    pen.dimension(0.2, 0.68, 0.79, 0.33)
                    pen.label("L", 0.47, 0.42)
                    pen.label("H", 0.93, 0.72)
                    pen.arc(0.2, 0.84, radius: 0.3, from: 0, to: 30)
                    pen.label("θ", 0.42, 0.8)
                }
            } footer: {
                Text("L is the distance between roller centers (often 5 in or 100 mm).")
            }
            Section {
                LetterField(letter: "L", title: "Sine bar length", value: $length)
            }
            Section {
                LetterField(letter: "θ", title: "Angle", unit: "°", value: $angle)
                LetterResult(letter: "H", title: "Gauge block stack", value: angle > 0 ? MathFormat.length(ShopGeometry.sineBarStack(length: length, angle: angle)) : "—")
            } header: {
                Text("Angle → stack")
            }
            Section {
                LetterField(letter: "H", title: "Gauge block stack", value: $stack)
                LetterResult(letter: "θ", title: "Angle", value: stack > 0 ? MathFormat.angle(ShopGeometry.sineBarAngle(length: length, stack: stack)) : "—")
            } header: {
                Text("Stack → angle")
            }
        }
    }
}

// MARK: Taper

struct TaperCard: View {
    @State private var large = 0.0
    @State private var small = 0.0
    @State private var length = 0.0

    private var taper: ShopGeometry.Taper? {
        ShopGeometry.taper(large: large, small: small, length: length)
    }

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    pen.fill([(0.15, 0.15), (0.8, 0.32), (0.8, 0.68), (0.15, 0.85)], color: Theme.secondary.opacity(0.15))
                    pen.line([(0.15, 0.15), (0.8, 0.32), (0.8, 0.68), (0.15, 0.85)], closed: true)
                    pen.line([(0.08, 0.5), (0.92, 0.5)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.08, 0.15, 0.08, 0.85)
                    pen.label("D", 0.03, 0.5)
                    pen.dimension(0.88, 0.32, 0.88, 0.68)
                    pen.label("d", 0.95, 0.42)
                    pen.dimension(0.15, 0.94, 0.8, 0.94)
                    pen.label("L", 0.47, 0.88)
                    pen.line([(0.15, 0.15), (0.6, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    pen.arc(0.15, 0.15, radius: 0.35, from: -14, to: 0)
                    pen.label("½α", 0.62, 0.1)
                }
            }
            Section("Inputs") {
                LetterField(letter: "D", title: "Large diameter", value: $large)
                LetterField(letter: "d", title: "Small diameter", value: $small)
                LetterField(letter: "L", title: "Length", value: $length)
            }
            Section("Results") {
                if let taper {
                    LetterResult(letter: "α", title: "Included angle", value: MathFormat.angle(taper.includedAngle))
                    LetterResult(letter: "½α", title: "Angle per side", value: MathFormat.angle(taper.halfAngle))
                    LabeledContent("Taper per unit", value: MathFormat.length(taper.perUnit))
                    LabeledContent("Taper per foot (12 units)", value: MathFormat.length(taper.perFoot))
                } else {
                    Text("Enter D larger than d, and L.").foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

// MARK: Thread wires

struct ThreadWireCard: View {
    @State private var pitch = 0.0
    @State private var pitchDiameter = 0.0
    @State private var wire = 0.0
    @State private var measured = 0.0

    private var usedWire: Double { wire > 0 ? wire : (ShopGeometry.bestWire(pitch: pitch) ?? 0) }

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    // Thread teeth on top and bottom, three wires, and the measurement M across them.
                    var top: [(Double, Double)] = []
                    var bottom: [(Double, Double)] = []
                    for i in 0...6 {
                        let x = 0.1 + Double(i) * 0.13
                        top.append((x, i % 2 == 0 ? 0.32 : 0.2))
                        bottom.append((x, i % 2 == 0 ? 0.68 : 0.8))
                    }
                    pen.line(top)
                    pen.line(bottom)
                    pen.circle(0.36, 0.26, radius: 0.055, color: Theme.blue)
                    pen.circle(0.62, 0.26, radius: 0.055, color: Theme.blue)
                    pen.circle(0.49, 0.74, radius: 0.055, color: Theme.blue)
                    pen.line([(0.25, 0.15), (0.75, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.25, 0.85), (0.75, 0.85)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.9, 0.15, 0.9, 0.85)
                    pen.label("M", 0.95, 0.5)
                    pen.label("W", 0.36, 0.06)
                    pen.dimension(0.36, 0.42, 0.62, 0.42)
                    pen.label("P", 0.49, 0.5)
                    pen.line([(0.1, 0.5), (0.85, 0.5)], width: 1, dashed: true, color: Theme.secondary)
                    pen.label("E", 0.14, 0.58, color: Theme.secondary)
                }
            } footer: {
                Text("60° threads (UN and metric). E is the pitch diameter. Leave W at 0 to use the best wire size.")
            }
            Section("Thread") {
                LetterField(letter: "P", title: "Pitch (1 ÷ TPI)", value: $pitch)
                LetterField(letter: "W", title: "Wire size", value: $wire)
                LabeledContent("Best wire", value: pitch > 0 ? MathFormat.length(ShopGeometry.bestWire(pitch: pitch)) : "—")
                    .accessibilityIdentifier("result-best-wire")
            }
            Section {
                LetterField(letter: "E", title: "Pitch diameter", value: $pitchDiameter)
                LetterResult(letter: "M", title: "Over wires", value: pitchDiameter > 0 && pitch > 0 ? MathFormat.length(ShopGeometry.overWires(pitchDiameter: pitchDiameter, pitch: pitch, wire: usedWire)) : "—")
            } header: {
                Text("Pitch diameter → measurement")
            }
            Section {
                LetterField(letter: "M", title: "Measured over wires", value: $measured)
                LetterResult(letter: "E", title: "Pitch diameter", value: measured > 0 && pitch > 0 ? MathFormat.length(ShopGeometry.pitchDiameter(overWires: measured, pitch: pitch, wire: usedWire)) : "—")
            } header: {
                Text("Measurement → pitch diameter")
            }
        }
    }
}

// MARK: Circle and arc

struct ArcCard: View {
    @State private var radius = 0.0
    @State private var angle = 0.0
    @State private var chord = 0.0
    @State private var sagitta = 0.0
    @State private var x1 = 0.0
    @State private var y1 = 0.0
    @State private var x2 = 0.0
    @State private var y2 = 0.0
    @State private var x3 = 0.0
    @State private var y3 = 0.0

    var body: some View {
        Form {
            Section {
                MathDiagram { pen in
                    let sx = pen.size.height / max(pen.size.width, 1)
                    let cx = 0.5, cy = 0.95, r = 0.75
                    // Arc from 40° to 140°.
                    pen.arc(cx, cy, radius: r, from: 40, to: 140, width: 2, color: Theme.label)
                    let a1 = 40.0 * .pi / 180, a2 = 140.0 * .pi / 180
                    let p1 = (cx + r * cos(a1) * sx, cy - r * sin(a1))
                    let p2 = (cx + r * cos(a2) * sx, cy - r * sin(a2))
                    pen.line([p1, p2], width: 1.5, color: Theme.blue)
                    pen.line([(cx, cy), p1], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(cx, cy), p2], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(cx, cy - r * sin(a1), cx, cy - r)
                    pen.label("C", cx + 0.08, p1.1 + 0.07)
                    pen.label("H", cx + 0.05, cy - r + 0.12)
                    pen.label("R", cx + 0.2, 0.7)
                    pen.arc(cx, cy, radius: 0.18, from: 40, to: 140)
                    pen.label("θ", cx, 0.68)
                    pen.label("S", cx - 0.28, 0.2)
                }
            } footer: {
                Text("C is the chord, H the arc height (sagitta), R the radius, θ the arc angle, and S the arc length.")
            }
            Section {
                LetterField(letter: "R", title: "Radius", value: $radius)
                LetterField(letter: "θ", title: "Arc angle", unit: "°", value: $angle)
                if let arc = ShopGeometry.arc(radius: radius, angle: angle) {
                    LetterResult(letter: "C", title: "Chord", value: MathFormat.length(arc.chord))
                    LetterResult(letter: "H", title: "Arc height", value: MathFormat.length(arc.sagitta))
                    LetterResult(letter: "S", title: "Arc length", value: MathFormat.length(arc.arcLength))
                }
            } header: {
                Text("Radius and angle")
            }
            Section {
                LetterField(letter: "C", title: "Chord", value: $chord)
                LetterField(letter: "H", title: "Arc height", value: $sagitta)
                if let arc = ShopGeometry.arc(chord: chord, sagitta: sagitta) {
                    LetterResult(letter: "R", title: "Radius", value: MathFormat.length(arc.radius))
                    LabeledContent("Diameter", value: MathFormat.length(arc.radius * 2))
                    LabeledContent("θ  Arc angle", value: MathFormat.angle(arc.angle))
                    LabeledContent("S  Arc length", value: MathFormat.length(arc.arcLength))
                }
            } header: {
                Text("Chord and height → radius")
            }
            Section {
                NumberField(title: "X1", unit: "", value: $x1, digits: 4)
                NumberField(title: "Y1", unit: "", value: $y1, digits: 4)
                NumberField(title: "X2", unit: "", value: $x2, digits: 4)
                NumberField(title: "Y2", unit: "", value: $y2, digits: 4)
                NumberField(title: "X3", unit: "", value: $x3, digits: 4)
                NumberField(title: "Y3", unit: "", value: $y3, digits: 4)
                if let circle = ShopGeometry.circle(x1: x1, y1: y1, x2: x2, y2: y2, x3: x3, y3: y3) {
                    LabeledContent("Center", value: "X \(MathFormat.length(circle.centerX))  Y \(MathFormat.length(circle.centerY))")
                    LetterResult(letter: "R", title: "Radius", value: MathFormat.length(circle.radius))
                    LabeledContent("Diameter", value: MathFormat.length(circle.diameter))
                } else {
                    Text("Enter three points that are not in a line.").foregroundStyle(Theme.secondary)
                }
            } header: {
                Text("Circle through 3 points")
            }
        }
    }
}
