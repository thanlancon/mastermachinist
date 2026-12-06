import SwiftUI
import MachinistCore

// The Math cards where every value is typed right on the drawing. A pencil marks a value you typed,
// an equals sign a value worked out from the others, and a question mark a value that still needs input.

private func degreesOf(_ y: Double, _ x: Double) -> Double { atan2(y, x) * 180 / .pi }

/// The Clear button every drawing card shows in its navigation bar.
private struct ClearButton: ToolbarContent {
    var action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Clear", action: action)
                .accessibilityIdentifier("math-clear")
        }
    }
}

// MARK: Right triangle

struct TriangleCard: View {
    private static let keys = ["a", "b", "c", "theta", "other", "h"]
    @State private var entry = DiagramEntry()

    private var solved: ShopGeometry.RightTriangle? {
        let theta = entry.has("other") ? 90 - entry["other"] : entry["theta"]
        return ShopGeometry.rightTriangle(a: entry["a"], b: entry["b"], c: entry["c"], theta: theta, h: entry["h"])
    }

    private func box(_ key: String, _ value: Double?, kind: BoxKind = .length) -> DiagramBox {
        DiagramBox(key: key, entry: $entry, result: value, kind: kind, group: Self.keys, keep: 2)
    }

    var body: some View {
        let t = solved
        Form {
            DrawingSection {
                DrawingInput(height: 300) { pen in
                    let left = (0.06, 0.78), corner = (0.70, 0.78), top = (0.70, 0.18)
                    pen.fill([left, corner, top], color: Theme.blue.opacity(0.08))
                    pen.line([left, corner, top], closed: true)
                    pen.squareMark(at: corner, toward: left, top)
                    let foot = pen.foot(of: corner, on: left, top)
                    pen.line([corner, foot], width: 1.5, dashed: true, color: Theme.blue)
                    pen.squareMark(at: foot, toward: corner, top, size: 7)
                    let w = Double(pen.size.width), h = Double(pen.size.height)
                    let thetaShown = degreesOf((left.1 - top.1) * h, (top.0 - left.0) * w)
                    pen.arc(left.0, left.1, radius: 0.16, from: 0, to: thetaShown)
                    pen.arc(top.0, top.1, radius: 0.13, from: 180 + thetaShown, to: 270)
                } boxes: {
                    box("a", t?.a).spot(0.38, 0.91)
                    box("b", t?.b).spot(0.86, 0.48)
                    box("c", t?.c).spot(0.27, 0.36)
                    box("theta", t?.theta, kind: .angle).spot(0.32, 0.72)
                    box("other", t?.otherAngle, kind: .angle).spot(0.52, 0.12)
                    box("h", t?.h).spot(0.57, 0.60)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let t {
                        Text("The dashed height splits the long side into \(MathFormat.length(t.segmentA)) at the bottom-left corner and \(MathFormat.length(t.segmentB)) at the top. Area \(MathFormat.length(t.area)).")
                            .accessibilityIdentifier("triangle-pieces")
                    }
                    Text("Type any two values, at least one a length. The last two you typed are used and the rest are worked out. The dashed line is the height from the square corner, square to the long side.")
                }
            }
        }
        .toolbar { ClearButton { entry = DiagramEntry() } }
    }
}

// MARK: Countersink

struct CountersinkCard: View {
    private static let linked = ["diameter", "depth"]
    private static let start = DiagramEntry([("angle", 90), ("tip", 0)])
    @State private var entry = CountersinkCard.start

    private var diameter: Double? {
        if entry.has("diameter") { return entry["diameter"] }
        guard entry.has("depth"), entry.has("angle") else { return nil }
        return ShopGeometry.countersinkDiameter(depth: entry["depth"], toolAngle: entry["angle"], tipDiameter: entry["tip"])
    }

    private var depth: Double? {
        if entry.has("depth") { return entry["depth"] }
        guard entry.has("diameter"), entry.has("angle") else { return nil }
        return ShopGeometry.countersinkDepth(diameter: entry["diameter"], toolAngle: entry["angle"], tipDiameter: entry["tip"])
    }

    var body: some View {
        Form {
            DrawingSection {
                DrawingInput(height: 270) { pen in
                    let part: [(Double, Double)] = [(0.03, 0.40), (0.22, 0.40), (0.44, 0.78), (0.56, 0.78), (0.78, 0.40), (0.97, 0.40), (0.97, 0.98), (0.03, 0.98)]
                    pen.fill(part, color: Theme.secondary.opacity(0.15))
                    pen.line(Array(part.prefix(6)))
                    pen.line([(0.22, 0.40), (0.22, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.78, 0.40), (0.78, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.22, 0.20, 0.78, 0.20)
                    pen.line([(0.78, 0.40), (0.95, 0.40)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.56, 0.78), (0.95, 0.78)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.90, 0.40, 0.90, 0.78)
                    pen.line([(0.5, 0.30), (0.5, 0.86)], width: 1, dashed: true, color: Theme.blue)
                } boxes: {
                    DiagramBox(key: "diameter", entry: $entry, result: diameter, caption: "top diameter", group: Self.linked, keep: 1).spot(0.5, 0.18)
                    DiagramBox(key: "depth", entry: $entry, result: depth, caption: "Z depth", group: Self.linked, keep: 1).spot(0.86, 0.59)
                    DiagramBox(key: "angle", entry: $entry, result: nil, kind: .angle, caption: "tool angle").spot(0.5, 0.58)
                    DiagramBox(key: "tip", entry: $entry, result: nil, caption: "tip").spot(0.5, 0.91)
                }
            } footer: {
                Text("Type the top diameter to get the Z depth, or the Z depth to get the diameter: the one you typed last drives the other. Tool angle: 82° for most inch flat-head screws, 90° for metric, 90° or 120° for spot drills. Tip is the flat on the tool: 0 for a sharp point.")
            }
        }
        .toolbar { ClearButton { entry = Self.start } }
    }
}

// MARK: Edge chamfer

struct EdgeChamferCard: View {
    private static let linked = ["depth", "offset"]
    private static let start = DiagramEntry([("angle", 90), ("tip", 0)])
    @State private var entry = EdgeChamferCard.start

    private var depth: Double? {
        if entry.has("depth") { return entry["depth"] }
        guard entry.has("offset"), entry.has("size"), entry.has("angle") else { return nil }
        return ShopGeometry.edgeChamferDepth(size: entry["size"], toolAngle: entry["angle"], tipDiameter: entry["tip"], offset: entry["offset"])
    }

    private var chamfer: ShopGeometry.EdgeChamfer? {
        guard let depth, entry.has("angle") else { return nil }
        return ShopGeometry.edgeChamfer(size: entry["size"], toolAngle: entry["angle"], tipDiameter: entry["tip"], depth: depth)
    }

    private var offset: Double? {
        if entry.has("offset") { return entry["offset"] }
        return chamfer?.offset
    }

    var body: some View {
        let result = chamfer
        Form {
            DrawingSection {
                DrawingInput(height: 330) { pen in
                    // The part: top face at y 0.62, wall at x 0.36, chamfer from (0.28, 0.62) to (0.36, 0.70).
                    let part: [(Double, Double)] = [(0.0, 0.62), (0.28, 0.62), (0.36, 0.70), (0.36, 1.0), (0.0, 1.0)]
                    pen.fill(part, color: Theme.secondary.opacity(0.18))
                    pen.line(Array(part.prefix(4)))
                    pen.line([(0.28, 0.62), (0.36, 0.62), (0.36, 0.70)], width: 1, dashed: true, color: Theme.secondary)
                    // The tool: body, cone, and flat tip at Z below the top. The left side of the cone lies on the chamfer.
                    let tool: [(Double, Double)] = [(0.14, 0.06), (0.80, 0.06), (0.80, 0.48), (0.50, 0.78), (0.44, 0.78), (0.14, 0.48)]
                    pen.fill(tool, color: Theme.blue.opacity(0.10))
                    pen.line(tool, color: Theme.blue, closed: true)
                    pen.line([(0.14, 0.48), (0.80, 0.48)], width: 1, color: Theme.blue)
                    pen.line([(0.47, 0.02), (0.47, 0.99)], width: 1, dashed: true, color: Theme.blue)
                    // Tool diameter.
                    pen.dimension(0.14, 0.26, 0.80, 0.26)
                    // Chamfer width on the top face, with a leader to its box.
                    pen.dimension(0.28, 0.575, 0.36, 0.575)
                    pen.line([(0.32, 0.575), (0.20, 0.70)], width: 1, color: Theme.secondary)
                    // Z: top face to tip.
                    pen.line([(0.36, 0.62), (0.96, 0.62)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.50, 0.78), (0.96, 0.78)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.93, 0.62, 0.93, 0.78)
                    // Tip leader and X: wall to tool center.
                    pen.line([(0.48, 0.78), (0.62, 0.84)], width: 1, color: Theme.secondary)
                    pen.dimension(0.36, 0.95, 0.47, 0.95)
                } boxes: {
                    DiagramBox(key: "diameter", entry: $entry, result: nil, caption: "tool diameter").spot(0.47, 0.26)
                    DiagramBox(key: "angle", entry: $entry, result: nil, kind: .angle, caption: "tool angle").spot(0.62, 0.60)
                    DiagramBox(key: "tip", entry: $entry, result: nil, caption: "tip").spot(0.74, 0.86)
                    DiagramBox(key: "size", entry: $entry, result: nil, caption: "chamfer").spot(0.13, 0.77)
                    DiagramBox(key: "depth", entry: $entry, result: depth, caption: "Z depth", group: Self.linked, keep: 1).spot(0.86, 0.70)
                    DiagramBox(key: "offset", entry: $entry, result: offset, caption: "X offset", group: Self.linked, keep: 1).spot(0.42, 0.93)
                }
                if let result, result.tipCutsChamfer {
                    Label("Z is too shallow: the tool tip would cut into the chamfer and leave a step. Go at least \(MathFormat.length(result.minimumDepth)) deep.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("chamfer-warning")
                }
                if let result, result.coneTooWide(toolDiameter: entry["diameter"]) {
                    Label("Z is too deep for this tool: the cone at the top face is \(MathFormat.length(result.topRadius * 2)) across, wider than the tool diameter.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("chamfer-cone-warning")
                }
            } footer: {
                Text("The chamfer angle is the tool angle. Chamfer is the width on the top face. Type Z depth to get the X offset of the tool center from the part wall (positive is away from the part), or type X to get Z: the one you typed last drives the other. Tool diameter is only used to check the cone reaches.")
            }
        }
        .toolbar { ClearButton { entry = Self.start } }
    }
}

// MARK: Sine bar

struct SineBarCard: View {
    private static let linked = ["angle", "stack"]
    private static let start = DiagramEntry([("length", 5)])
    @State private var entry = SineBarCard.start

    private var angle: Double? {
        if entry.has("angle") { return entry["angle"] }
        guard entry.has("stack"), entry.has("length") else { return nil }
        return ShopGeometry.sineBarAngle(length: entry["length"], stack: entry["stack"])
    }

    private var stack: Double? {
        if entry.has("stack") { return entry["stack"] }
        guard entry.has("angle"), entry.has("length") else { return nil }
        return ShopGeometry.sineBarStack(length: entry["length"], angle: entry["angle"])
    }

    var body: some View {
        Form {
            DrawingSection {
                DrawingInput(height: 270) { pen in
                    let low = (0.18, 0.78), high = (0.80, 0.40)
                    let roll = 0.07
                    // Surface plate and gauge block stack under the high roll.
                    pen.line([(0.02, 0.85), (0.98, 0.85)], width: 3, color: Theme.secondary)
                    pen.fill([(0.73, 0.85), (0.87, 0.85), (0.87, 0.47), (0.73, 0.47)], color: Theme.secondary.opacity(0.25))
                    pen.line([(0.73, 0.85), (0.87, 0.85), (0.87, 0.47), (0.73, 0.47)], width: 1, closed: true)
                    // The bar sits on top of both rolls.
                    let dx = high.0 - low.0, dy = high.1 - low.1
                    let start = (low.0 - dx * 0.14, low.1 - dy * 0.14), end = (high.0 + dx * 0.14, high.1 + dy * 0.14)
                    let r = roll * Double(pen.size.height)
                    let bar = [
                        pen.offset(start, from: low, high, by: r), pen.offset(end, from: low, high, by: r),
                        pen.offset(end, from: low, high, by: r + 14), pen.offset(start, from: low, high, by: r + 14),
                    ]
                    pen.fill(bar, color: Theme.secondary.opacity(0.35))
                    pen.line(bar, width: 1.5, closed: true)
                    pen.circle(low.0, low.1, radius: roll)
                    pen.circle(high.0, high.1, radius: roll)
                    pen.circle(low.0, low.1, radius: 0.008, filled: true)
                    pen.circle(high.0, high.1, radius: 0.008, filled: true)
                    // L runs along the center line through both roll centers.
                    pen.line([(low.0 - dx * 0.1, low.1 - dy * 0.1), (high.0 + dx * 0.1, high.1 + dy * 0.1)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(low.0, low.1, high.0, high.1)
                    // H: plate to the bottom of the high roll.
                    pen.line([(0.87, 0.47), (0.97, 0.47)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.94, 0.47, 0.94, 0.85)
                    // Angle from the plate, at the low roll.
                    pen.line([low, (0.62, 0.78)], width: 1, dashed: true, color: Theme.secondary)
                    let shown = degreesOf(-dy * Double(pen.size.height), dx * Double(pen.size.width))
                    pen.arc(low.0, low.1, radius: 0.24, from: 0, to: shown)
                } boxes: {
                    DiagramBox(key: "length", entry: $entry, result: nil, caption: "length").spot(0.49, 0.56)
                    DiagramBox(key: "stack", entry: $entry, result: stack, caption: "block stack", group: Self.linked, keep: 1).spot(0.86, 0.66)
                    DiagramBox(key: "angle", entry: $entry, result: angle, kind: .angle, caption: "angle", group: Self.linked, keep: 1).spot(0.40, 0.76)
                }
            } footer: {
                Text("Length is the distance between the roll centers (often 5 in or 100 mm). Type the angle to get the block stack, or the stack to get the angle: the one you typed last drives the other.")
            }
        }
        .toolbar { ClearButton { entry = Self.start } }
    }
}

// MARK: Taper

struct TaperCard: View {
    @State private var entry = DiagramEntry()

    private var taper: ShopGeometry.Taper? {
        ShopGeometry.taper(large: entry["large"], small: entry["small"], length: entry["length"])
    }

    var body: some View {
        let t = taper
        Form {
            DrawingSection {
                DrawingInput(height: 250) { pen in
                    let shape: [(Double, Double)] = [(0.28, 0.15), (0.70, 0.32), (0.70, 0.68), (0.28, 0.85)]
                    pen.fill(shape, color: Theme.secondary.opacity(0.15))
                    pen.line(shape, closed: true)
                    pen.line([(0.20, 0.5), (0.80, 0.5)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.28, 0.15), (0.17, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.28, 0.85), (0.17, 0.85)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.20, 0.15, 0.20, 0.85)
                    pen.line([(0.70, 0.32), (0.81, 0.32)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.70, 0.68), (0.81, 0.68)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.78, 0.32, 0.78, 0.68)
                    pen.line([(0.28, 0.85), (0.28, 0.97)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.70, 0.68), (0.70, 0.97)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.28, 0.94, 0.70, 0.94)
                    pen.line([(0.28, 0.15), (0.62, 0.15)], width: 1, dashed: true, color: Theme.secondary)
                    let w = Double(pen.size.width), h = Double(pen.size.height)
                    pen.arc(0.28, 0.15, radius: 0.3, from: -degreesOf(0.17 * h, 0.42 * w), to: 0)
                } boxes: {
                    DiagramBox(key: "large", entry: $entry, result: nil, caption: "large dia").spot(0.14, 0.5)
                    DiagramBox(key: "small", entry: $entry, result: nil, caption: "small dia").spot(0.86, 0.5)
                    DiagramBox(key: "length", entry: $entry, result: nil, caption: "length").spot(0.49, 0.92)
                    DiagramBox(key: "angle", entry: $entry, result: t?.includedAngle, kind: .angle, caption: "included angle", readOnly: true).spot(0.49, 0.5)
                    DiagramBox(key: "perFoot", entry: $entry, result: t?.perFoot, caption: "taper per foot", readOnly: true).spot(0.49, 0.08)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let t {
                        Text("Angle per side \(MathFormat.angle(t.halfAngle)). Taper per unit \(MathFormat.length(t.perUnit)).")
                    }
                    Text("Type the large diameter, small diameter and length. Taper per foot is the change in diameter over 12 units, so it is per foot when you type inches.")
                }
            }
        }
        .toolbar { ClearButton { entry = DiagramEntry() } }
    }
}

// MARK: Thread wires

struct ThreadWireCard: View {
    private static let pitchKeys = ["pitch", "tpi"]
    private static let sizeKeys = ["major", "pitchDia", "overWires"]
    @State private var entry = DiagramEntry()

    private var pitch: Double? {
        if entry.has("pitch") { return entry["pitch"] }
        return entry["tpi"] > 0 ? 1 / entry["tpi"] : nil
    }

    private var tpi: Double? {
        if entry.has("tpi") { return entry["tpi"] }
        return entry["pitch"] > 0 ? 1 / entry["pitch"] : nil
    }

    private var wire: Double? {
        if entry.has("wire") { return entry["wire"] }
        return pitch.flatMap { ShopGeometry.bestWire(pitch: $0) }
    }

    /// Pitch diameter E from whichever of major diameter, pitch diameter or over-wires was typed.
    private var pitchDiameter: Double? {
        if entry.has("pitchDia") { return entry["pitchDia"] }
        guard let pitch else { return nil }
        if entry.has("major") { return ShopGeometry.basicPitchDiameter(major: entry["major"], pitch: pitch) }
        if entry.has("overWires"), let wire { return ShopGeometry.pitchDiameter(overWires: entry["overWires"], pitch: pitch, wire: wire) }
        return nil
    }

    private var major: Double? {
        if entry.has("major") { return entry["major"] }
        guard let pitch, let e = pitchDiameter else { return nil }
        return ShopGeometry.majorDiameter(pitchDiameter: e, pitch: pitch)
    }

    private var overWires: Double? {
        if entry.has("overWires") { return entry["overWires"] }
        guard let pitch, let wire, let e = pitchDiameter else { return nil }
        return ShopGeometry.overWires(pitchDiameter: e, pitch: pitch, wire: wire)
    }

    var body: some View {
        Form {
            DrawingSection {
                DrawingInput(height: 350) { pen in
                    // Micrometer spindle and anvil.
                    pen.fill([(0.30, 0.02), (0.70, 0.02), (0.70, 0.13), (0.30, 0.13)], color: Theme.secondary.opacity(0.35))
                    pen.fill([(0.30, 0.87), (0.70, 0.87), (0.70, 0.98), (0.30, 0.98)], color: Theme.secondary.opacity(0.35))
                    pen.caption("spindle", 0.5, 0.075)
                    pen.caption("anvil", 0.5, 0.925)
                    // The thread, side on: crests and roots top and bottom, half a pitch apart.
                    var top: [(Double, Double)] = []
                    var bottom: [(Double, Double)] = []
                    for i in 0...8 {
                        let x = 0.02 + Double(i) * 0.12
                        top.append((x, i % 2 == 0 ? 0.22 : 0.34))
                        bottom.append((x, i % 2 == 0 ? 0.66 : 0.78))
                    }
                    pen.fill(top + bottom.reversed(), color: Theme.secondary.opacity(0.15))
                    pen.line(top)
                    pen.line(bottom)
                    pen.line([(0.02, 0.28), (0.98, 0.28)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.02, 0.72), (0.98, 0.72)], width: 1, dashed: true, color: Theme.secondary)
                    // Three wires: two in the top grooves one pitch apart, one in the bottom groove between them.
                    let r = 0.085
                    for (x, y) in [(0.38, 0.13 + r), (0.62, 0.13 + r), (0.50, 0.87 - r)] {
                        pen.circle(x, y, radius: r, color: Theme.blue.opacity(0.25), filled: true)
                        pen.circle(x, y, radius: r, width: 1.5, color: Theme.blue)
                    }
                    // Over wires: spindle face to anvil face.
                    pen.line([(0.70, 0.13), (0.96, 0.13)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.70, 0.87), (0.96, 0.87)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.93, 0.13, 0.93, 0.87)
                    // Major diameter crest to crest, and pitch diameter on the dashed pitch lines.
                    pen.dimension(0.035, 0.22, 0.035, 0.78)
                    pen.dimension(0.10, 0.28, 0.10, 0.72)
                    // Pitch between the two top wires.
                    pen.line([(0.38, 0.13 + r), (0.38, 0.40)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.62, 0.13 + r), (0.62, 0.40)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.38, 0.38, 0.62, 0.38)
                    // Wire leader.
                    pen.line([(0.56, 0.74), (0.70, 0.65)], width: 1, color: Theme.secondary)
                } boxes: {
                    DiagramBox(key: "overWires", entry: $entry, result: overWires, caption: "over wires", group: Self.sizeKeys, keep: 1).spot(0.86, 0.30)
                    DiagramBox(key: "major", entry: $entry, result: major, caption: "major dia", group: Self.sizeKeys, keep: 1).spot(0.14, 0.30)
                    DiagramBox(key: "pitchDia", entry: $entry, result: pitchDiameter, caption: "pitch dia", group: Self.sizeKeys, keep: 1).spot(0.14, 0.66)
                    DiagramBox(key: "pitch", entry: $entry, result: pitch, caption: "pitch", group: Self.pitchKeys, keep: 1).spot(0.5, 0.47)
                    DiagramBox(key: "tpi", entry: $entry, result: tpi, kind: .number, caption: "TPI", group: Self.pitchKeys, keep: 1).spot(0.5, 0.585)
                    DiagramBox(key: "wire", entry: $entry, result: wire, caption: "wire").spot(0.79, 0.62)
                }
            } footer: {
                Text("60° threads (UN and metric): pitch dia = over wires − 3 × wire + 0.866025 × pitch. Type the pitch or TPI, then the major diameter, pitch diameter or the reading over the wires: the one you typed last drives the other two. Major and pitch diameter are basic sizes. Leave wire empty to use the best wire size.")
            }
        }
        .toolbar { ClearButton { entry = DiagramEntry() } }
    }
}

// MARK: Circle and arc

struct ArcCard: View {
    private static let arcKeys = ["radius", "angle", "chord", "height", "length"]
    @State private var arcEntry = DiagramEntry()
    @State private var points = DiagramEntry()

    private var arc: ShopGeometry.Arc? {
        ShopGeometry.arc(radius: arcEntry["radius"], angle: arcEntry["angle"], chord: arcEntry["chord"], sagitta: arcEntry["height"], length: arcEntry["length"])
    }

    private static let pointKeys = ["x1", "y1", "x2", "y2", "x3", "y3"]

    private var circle: ShopGeometry.Circle? {
        guard Self.pointKeys.allSatisfy(points.has) else { return nil }
        return ShopGeometry.circle(x1: points["x1"], y1: points["y1"], x2: points["x2"], y2: points["y2"], x3: points["x3"], y3: points["y3"])
    }

    private func arcBox(_ key: String, _ value: Double?, kind: BoxKind = .length, caption: String) -> DiagramBox {
        DiagramBox(key: key, entry: $arcEntry, result: value, kind: kind, caption: caption, group: Self.arcKeys, keep: 2)
    }

    private func pointBox(_ key: String) -> DiagramBox {
        DiagramBox(key: key, entry: $points, result: nil, caption: key.uppercased())
    }

    var body: some View {
        let a = arc
        let c = circle
        Form {
            DrawingSection {
                DrawingInput(height: 300) { pen in
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let cx = 0.5, cy = 0.92, r = 0.55
                    let a1 = 35.0 * .pi / 180, a2 = 145.0 * .pi / 180
                    let p1 = (cx + r * cos(a1) * sx, cy - r * sin(a1))
                    let p2 = (cx + r * cos(a2) * sx, cy - r * sin(a2))
                    pen.arc(cx, cy, radius: r, from: 35, to: 145, width: 2.5, color: Theme.label)
                    pen.line([p1, p2], width: 1.5, color: Theme.blue)
                    pen.line([(cx, cy), p1], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(cx, cy), p2], width: 1, dashed: true, color: Theme.secondary)
                    pen.circle(cx, cy, radius: 0.01, filled: true)
                    pen.dimension(cx, p1.1, cx, cy - r)
                    pen.arc(cx, cy, radius: 0.14, from: 35, to: 145)
                } boxes: {
                    arcBox("length", a?.arcLength, caption: "arc length").spot(0.5, 0.24)
                    arcBox("height", a?.sagitta, caption: "height").spot(0.5, 0.49)
                    arcBox("chord", a?.chord, caption: "chord").spot(0.26, 0.60)
                    arcBox("angle", a?.angle, kind: .angle, caption: "angle").spot(0.5, 0.73)
                    arcBox("radius", a?.radius, caption: "radius").spot(0.21, 0.84)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let a {
                        Text("Diameter \(MathFormat.length(a.radius * 2)).")
                    }
                    Text("Type any two values. The last two you typed are used and the rest are worked out. Height is the arc's rise above the chord.")
                }
            }
            DrawingSection("Circle through 3 points") {
                DrawingInput(height: 330) { pen in
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let r = 0.34
                    pen.circle(0.5, 0.5, radius: r, dashed: true)
                    pen.circle(0.5, 0.5, radius: 0.012, color: Theme.blue, filled: true)
                    for degrees in [150.0, 30.0, 270.0] {
                        let t = degrees * .pi / 180
                        let p = (0.5 + r * cos(t) * sx, 0.5 - r * sin(t))
                        pen.line([(0.5, 0.5), p], width: 1, dashed: true, color: Theme.secondary)
                        pen.circle(p.0, p.1, radius: 0.022, color: Theme.blue, filled: true)
                    }
                } boxes: {
                    pointBox("x1").spot(0.13, 0.08)
                    pointBox("y1").spot(0.13, 0.23)
                    pointBox("x2").spot(0.87, 0.08)
                    pointBox("y2").spot(0.87, 0.23)
                    pointBox("x3").spot(0.24, 0.93)
                    pointBox("y3").spot(0.76, 0.93)
                    DiagramBox(key: "cx", entry: $points, result: c?.centerX, caption: "center X", readOnly: true).spot(0.5, 0.37)
                    DiagramBox(key: "cy", entry: $points, result: c?.centerY, caption: "center Y", readOnly: true).spot(0.5, 0.525)
                    DiagramBox(key: "diameter", entry: $points, result: c?.diameter, caption: "diameter", readOnly: true).spot(0.5, 0.68)
                }
            } footer: {
                Text(c == nil && Self.pointKeys.allSatisfy(points.has) ? "These three points are in a line." : "Type X and Y for three points on the circle to get its center and diameter.")
            }
        }
        .toolbar { ClearButton { arcEntry = DiagramEntry(); points = DiagramEntry() } }
    }
}
