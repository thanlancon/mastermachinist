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
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let keys = ["a", "b", "c", "theta", "other", "h"]
    // Where each box sits; every box is outside the triangle and has a leader line to its side or angle.
    // Every box the same size and lined up: a column on the right with straight across leaders, a row along the bottom
    // with straight up leaders, and the long side's box at the upper left.
    private static let spots: [String: (Double, Double)] = [
        "other": (0.86, 0.30), "b": (0.86, 0.44), "h": (0.86, 0.58), "c": (0.17, 0.20), "theta": (0.18, 0.86), "a": (0.47, 0.86),
    ]
    @State private var entry = DiagramEntry()

    private var solved: ShopGeometry.RightTriangle? {
        let theta = entry.has("other") ? 90 - entry["other"] : entry["theta"]
        return ShopGeometry.rightTriangle(a: entry["a"], b: entry["b"], c: entry["c"], theta: theta, h: entry["h"])
    }

    private func box(_ key: String, _ value: Double?, kind: BoxKind = .length) -> some View {
        DiagramBox(key: key, entry: $entry, result: value, kind: kind, group: Self.keys, keep: 2).spot(Self.spots[key]!)
    }

    var body: some View {
        let t = solved
        Form {
            DrawingSection {
                DrawingInput(height: 320) { pen in
                    let left = (0.10, 0.66), corner = (0.62, 0.66), top = (0.62, 0.20)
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
                    // Leaders run straight across from the right column and straight up from the bottom row.
                    let hAlong = (corner.1 - 0.58) / (corner.1 - foot.1)
                    let hx = corner.0 + hAlong * (foot.0 - corner.0)
                    let hypotenuseAt = { (y: Double) -> Double in left.0 + (left.1 - y) / (left.1 - top.1) * (top.0 - left.0) }
                    let targets: [String: (Double, Double)] = [
                        "other": ((hypotenuseAt(0.30) + top.0) / 2, 0.30),
                        "b": (top.0, 0.44),
                        "h": (hx, 0.58),
                        "c": ((left.0 + top.0) / 2, (left.1 + top.1) / 2),
                        "theta": (0.18, 0.63),
                        "a": (0.47, left.1),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    box("a", t?.a)
                    box("b", t?.b)
                    box("c", t?.c)
                    box("theta", t?.theta, kind: .angle)
                    box("other", t?.otherAngle, kind: .angle)
                    box("h", t?.h)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let t {
                        Text("The dashed height splits the long side into \(MathFormat.length(t.segmentA)) at the bottom-left corner and \(MathFormat.length(t.segmentB)) at the top. Area \(MathFormat.area(t.area)).")
                            .accessibilityIdentifier("triangle-pieces")
                    }
                    Text("Type any two values, at least one a length. The last two you typed are used and the rest are worked out. The dashed line is the height from the square corner, square to the long side.")
                }
            }
        }
        .toolbar { ClearButton { entry = DiagramEntry() } }
    }
}

// MARK: Bolt circle

struct BoltCircleCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let start = DiagramEntry([("count", 6), ("start", 0), ("cx", 0), ("cy", 0)])
    private static let spots: [String: (Double, Double)] = [
        "diameter": (0.138, 0.08), "start": (0.862, 0.19),
        "cx": (0.138, 0.93), "count": (0.5, 0.93), "cy": (0.862, 0.93),
    ]
    @State private var entry = BoltCircleCard.start

    private var count: Int { Int(entry["count"].rounded()) }

    private var holes: [ShopGeometry.BoltHole] {
        ShopGeometry.boltCircle(diameter: entry["diameter"], count: count, startAngle: entry["start"], centerX: entry["cx"], centerY: entry["cy"])
    }

    private func box(_ key: String, _ value: Double?, kind: BoxKind = .length, caption: String) -> some View {
        DiagramBox(key: key, entry: $entry, result: value, kind: kind, caption: caption).spot(Self.spots[key]!)
    }

    var body: some View {
        let list = holes
        Form {
            DrawingSection {
                DrawingInput(height: 340) { pen in
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let cx = 0.5, cy = 0.52, r = 0.30
                    func at(_ degrees: Double, _ radius: Double) -> (Double, Double) {
                        let t = degrees * .pi / 180
                        return (cx + radius * cos(t) * sx, cy - radius * sin(t))
                    }
                    pen.line([(cx - 0.36 * sx, cy), (cx + 0.36 * sx, cy)], width: 1, dashed: true, color: Theme.secondary)
                    // The vertical center line stops short of the holes box below the circle.
                    pen.line([(cx, cy - 0.36), (cx, cy + 0.34)], width: 1, dashed: true, color: Theme.secondary)
                    pen.circle(cx, cy, radius: r, dashed: true)
                    // Hole 1 sits at the start angle and the rest follow, counterclockwise.
                    let shown = max(1, min(24, count > 0 ? count : 6))
                    let first = entry["start"], step = 360.0 / Double(shown)
                    for index in 0..<shown {
                        let p = at(first + step * Double(index), r)
                        pen.circle(p.0, p.1, radius: 0.03, color: index == 0 ? Theme.blue : Theme.label, filled: true)
                    }
                    pen.line([(cx, cy), at(first, r)], width: 1.5, color: Theme.blue)
                    if abs(first) > 0.01 { pen.arc(cx, cy, radius: 0.12, from: min(0, first), to: max(0, first)) }
                    pen.circle(cx, cy, radius: 0.01, filled: true)
                    let targets: [String: (Double, Double)] = [
                        "diameter": at(135, r),
                        "start": at(first / 2, 0.12),
                        "cx": (cx, cy), "cy": (cx, cy),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    box("diameter", nil, caption: "bolt circle dia")
                    box("count", nil, kind: .count, caption: "holes")
                    box("start", nil, kind: .angle, caption: "start angle")
                    box("cx", nil, caption: "center X")
                    box("cy", nil, caption: "center Y")
                }
            } footer: {
                Text("0° points right (+X) and angles go counterclockwise. Hole 1 (blue) is at the start angle.")
            }
            Section {
                if list.isEmpty {
                    Text("Type the bolt circle diameter and number of holes.").foregroundStyle(Theme.secondary)
                } else {
                    ForEach(list, id: \.number) { hole in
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
            } header: {
                SectionTitle("Holes")
            }
        }
        .toolbar { ClearButton { entry = Self.start } }
    }
}

// MARK: Countersink

struct CountersinkCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let linked = ["diameter", "depth"]
    private static let start = DiagramEntry([("angle", 90), ("tip", 0)])
    private static let spots: [String: (Double, Double)] = [
        "tool": (0.44, 0.064), "diameter": (0.862, 0.39), "angle": (0.44, 0.65), "tip": (0.44, 0.94), "depth": (0.76, 0.74),
    ]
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
        let top = diameter
        Form {
            DrawingSection {
                DrawingInput(height: 390) { pen in
                    // Drawn on a 0...1 grid, then moved down to leave room for the tool diameter box on top.
                    func y(_ v: Double) -> Double { (v * 340 + 50) / 390 }
                    // Everything sits 0.02 left of the grid so the countersink box fits on the right.
                    func x(_ v: Double) -> Double { v - 0.02 }
                    func at(_ points: [(Double, Double)]) -> [(Double, Double)] { points.map { (x($0.0), y($0.1)) } }
                    // The part, with the countersink cut into its top surface.
                    let part = at([(0.02, 0.55), (0.265, 0.55), (0.40, 0.82), (0.52, 0.82), (0.655, 0.55), (1.02, 0.55), (1.02, 1.0), (0.02, 1.0)])
                    pen.fill(part, color: Theme.secondary.opacity(0.15))
                    pen.line(Array(part.prefix(6)))
                    // The tool: body, and a cone that starts a little above the surface and ends in a flat tip.
                    let tool = at([(0.20, 0.16), (0.72, 0.16), (0.72, 0.42), (0.52, 0.82), (0.40, 0.82), (0.20, 0.42)])
                    pen.fill(tool, color: Theme.blue.opacity(0.10))
                    pen.line(tool, color: Theme.blue, closed: true)
                    pen.line(at([(0.20, 0.42), (0.72, 0.42)]), width: 1, color: Theme.blue)
                    // Tool diameter across the top, its box right above it.
                    pen.line(at([(0.20, 0.16), (0.20, 0.07)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.line(at([(0.72, 0.16), (0.72, 0.07)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(x(0.20), y(0.10), x(0.72), y(0.10))
                    // Countersink diameter: drawn inside the tool just above the cone, projected up from where the cone meets the surface.
                    pen.line(at([(0.265, 0.55), (0.265, 0.35)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.line(at([(0.655, 0.55), (0.655, 0.35)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(x(0.265), y(0.37), x(0.655), y(0.37))
                    // Z: surface to tip.
                    pen.line(at([(0.655, 0.55), (0.96, 0.55)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.line(at([(0.52, 0.82), (0.96, 0.82)]), width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(x(0.93), y(0.55), x(0.93), y(0.82))
                    // The tool angle arc, centered where the cone's sides would meet.
                    let side = degreesOf((y(0.94) - y(0.42)) * Double(pen.size.height), (0.46 - 0.20) * Double(pen.size.width))
                    pen.arc(x(0.46), y(0.94), radius: 0.25 * 340 / 390, from: side, to: 180 - side)
                    let targets: [String: (Double, Double)] = [
                        "tool": (x(0.46), y(0.10)), "diameter": (x(0.56), y(0.37)), "tip": (x(0.46), y(0.82)), "depth": (x(0.93), y(0.70)),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    DiagramBox(key: "tool", entry: $entry, result: nil, caption: "tool diameter").spot(Self.spots["tool"]!)
                    DiagramBox(key: "diameter", entry: $entry, result: top, caption: "countersink dia", group: Self.linked, keep: 1).spot(Self.spots["diameter"]!)
                    DiagramBox(key: "depth", entry: $entry, result: depth, caption: "Z depth", group: Self.linked, keep: 1).spot(Self.spots["depth"]!)
                    DiagramBox(key: "angle", entry: $entry, result: nil, kind: .angle, caption: "tool angle", width: 82).spot(Self.spots["angle"]!)
                    DiagramBox(key: "tip", entry: $entry, result: nil, caption: "tip").spot(Self.spots["tip"]!)
                }
                if let top, entry["tool"] > 0, top > entry["tool"] + 1e-12 {
                    Label("The countersink is wider than the tool: this tool can only reach \(MathFormat.length(entry["tool"])) across.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("countersink-warning")
                }
            } footer: {
                Text("Type the countersink diameter to get the Z depth, or the Z depth to get the diameter: the one you typed last drives the other. Tool angle: 82° for most inch flat-head screws, 90° for metric, 90° or 120° for spot drills. Tip is the flat on the tool: 0 for a sharp point. Tool diameter is only used to check the tool is big enough.")
            }
        }
        .toolbar { ClearButton { entry = Self.start } }
    }
}

// MARK: Edge chamfer

struct EdgeChamferCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let linked = ["depth", "offset"]
    private static let start = DiagramEntry([("angle", 90), ("tip", 0)])
    private static let spots: [String: (Double, Double)] = [
        "diameter": (0.49, 0.06), "angle": (0.862, 0.38), "size": (0.138, 0.72),
        "depth": (0.81, 0.68), "tip": (0.83, 0.90), "offset": (0.52, 0.93),
    ]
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
                DrawingInput(height: 360) { pen in
                    // The part: top face at y 0.60, wall at x 0.37, chamfer from (0.30, 0.60) to (0.37, 0.67).
                    let part: [(Double, Double)] = [(0.0, 0.60), (0.30, 0.60), (0.37, 0.67), (0.37, 1.0), (0.0, 1.0)]
                    pen.fill(part, color: Theme.secondary.opacity(0.18))
                    pen.line(Array(part.prefix(4)))
                    pen.line([(0.30, 0.60), (0.37, 0.60), (0.37, 0.67)], width: 1, dashed: true, color: Theme.secondary)
                    // The tool: body, cone, and flat tip at Z below the top. The left side of the cone lies on the chamfer.
                    let tool: [(Double, Double)] = [(0.28, 0.22), (0.70, 0.22), (0.70, 0.58), (0.52, 0.76), (0.46, 0.76), (0.28, 0.58)]
                    pen.fill(tool, color: Theme.blue.opacity(0.10))
                    pen.line(tool, color: Theme.blue, closed: true)
                    pen.line([(0.28, 0.58), (0.70, 0.58)], width: 1, color: Theme.blue)
                    pen.line([(0.49, 0.17), (0.49, 0.86)], width: 1, dashed: true, color: Theme.blue)
                    // Tool diameter.
                    pen.line([(0.28, 0.22), (0.28, 0.12)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.70, 0.22), (0.70, 0.12)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.28, 0.15, 0.70, 0.15)
                    // Chamfer width on the top face.
                    pen.dimension(0.30, 0.565, 0.37, 0.565)
                    // Z: top face to tip.
                    pen.line([(0.37, 0.60), (0.99, 0.60)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.52, 0.76), (0.99, 0.76)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.97, 0.60, 0.97, 0.76)
                    // X: part wall to tool center.
                    pen.dimension(0.37, 0.83, 0.49, 0.83)
                    let targets: [String: (Double, Double)] = [
                        "diameter": (0.49, 0.15), "angle": (0.66, 0.62), "size": (0.335, 0.565),
                        "depth": (0.97, 0.68), "tip": (0.50, 0.76), "offset": (0.43, 0.83),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    DiagramBox(key: "diameter", entry: $entry, result: nil, caption: "tool diameter").spot(Self.spots["diameter"]!)
                    DiagramBox(key: "angle", entry: $entry, result: nil, kind: .angle, caption: "tool angle").spot(Self.spots["angle"]!)
                    DiagramBox(key: "tip", entry: $entry, result: nil, caption: "tip").spot(Self.spots["tip"]!)
                    DiagramBox(key: "size", entry: $entry, result: nil, caption: "chamfer").spot(Self.spots["size"]!)
                    DiagramBox(key: "depth", entry: $entry, result: depth, caption: "Z depth", group: Self.linked, keep: 1).spot(Self.spots["depth"]!)
                    DiagramBox(key: "offset", entry: $entry, result: offset, caption: "X offset", group: Self.linked, keep: 1).spot(Self.spots["offset"]!)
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
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let linked = ["angle", "stack"]
    private static let start = DiagramEntry([("length", 5)])
    private static let spots: [String: (Double, Double)] = ["length": (0.22, 0.22), "angle": (0.40, 0.91), "stack": (0.86, 0.91)]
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
                DrawingInput(height: 300) { pen in
                    let low = (0.16, 0.74), high = (0.70, 0.40)
                    let roll = 0.06
                    // Surface plate and gauge block stack under the high roll.
                    pen.line([(0.02, 0.80), (0.98, 0.80)], width: 3, color: Theme.secondary)
                    let block: [(Double, Double)] = [(0.64, 0.80), (0.76, 0.80), (0.76, 0.46), (0.64, 0.46)]
                    pen.fill(block, color: Theme.secondary.opacity(0.25))
                    pen.line(block, width: 1, closed: true)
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
                    // Length runs along the center line through both roll centers.
                    pen.line([(low.0 - dx * 0.1, low.1 - dy * 0.1), (high.0 + dx * 0.1, high.1 + dy * 0.1)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(low.0, low.1, high.0, high.1)
                    // Stack: plate to the bottom of the high roll.
                    pen.line([(0.76, 0.46), (0.83, 0.46)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.80, 0.46, 0.80, 0.80)
                    // Angle from the plate, at the low roll.
                    pen.line([low, (0.50, 0.74)], width: 1, dashed: true, color: Theme.secondary)
                    let shown = degreesOf(-dy * Double(pen.size.height), dx * Double(pen.size.width))
                    pen.arc(low.0, low.1, radius: 0.24, from: 0, to: shown)
                    let half = shown / 2 * .pi / 180
                    let aspect = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let targets: [String: (Double, Double)] = [
                        "length": ((low.0 + high.0) / 2, (low.1 + high.1) / 2),
                        "angle": (low.0 + 0.24 * aspect * cos(half), low.1 - 0.24 * sin(half)),
                        "stack": (0.80, 0.63),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    DiagramBox(key: "length", entry: $entry, result: nil, caption: "length").spot(Self.spots["length"]!)
                    DiagramBox(key: "stack", entry: $entry, result: stack, caption: "block stack", group: Self.linked, keep: 1).spot(Self.spots["stack"]!)
                    DiagramBox(key: "angle", entry: $entry, result: angle, kind: .angle, caption: "angle", group: Self.linked, keep: 1).spot(Self.spots["angle"]!)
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
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let slope = ["angle", "perFoot"]
    private static let givens = ["large", "small", "length", "angle", "perFoot"]
    private static let spots: [String: (Double, Double)] = [
        "large": (0.14, 0.10), "small": (0.86, 0.50), "length": (0.42, 0.93), "angle": (0.50, 0.08), "perFoot": (0.86, 0.80),
    ]
    @State private var entry = DiagramEntry()

    /// Taper per unit from whichever of angle or taper per foot was typed (0 when neither).
    private var perUnit: Double {
        if entry.has("angle") { return ShopGeometry.taperPerUnit(includedAngle: entry["angle"]) ?? 0 }
        if entry.has("perFoot") { return entry["perFoot"] / 12 }
        return 0
    }

    private var taper: ShopGeometry.TaperSolution? {
        ShopGeometry.taper(large: entry["large"], small: entry["small"], length: entry["length"], perUnit: perUnit)
    }

    private func box(_ key: String, _ value: Double?, kind: BoxKind = .length, caption: String, linked: Bool = false) -> some View {
        DiagramBox(key: key, entry: $entry, result: value, kind: kind, caption: caption,
                   group: linked ? Self.slope : [], keep: linked ? 1 : 0, outerGroup: Self.givens, outerKeep: 3)
            .spot(Self.spots[key]!)
    }

    var body: some View {
        let t = taper
        Form {
            DrawingSection {
                DrawingInput(height: 300) { pen in
                    let shape: [(Double, Double)] = [(0.24, 0.24), (0.60, 0.37), (0.60, 0.63), (0.24, 0.76)]
                    pen.fill(shape, color: Theme.secondary.opacity(0.15))
                    pen.line(shape, closed: true)
                    pen.line([(0.16, 0.5), (0.68, 0.5)], width: 1, dashed: true, color: Theme.secondary)
                    // Large diameter, left.
                    pen.line([(0.24, 0.24), (0.13, 0.24)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.24, 0.76), (0.13, 0.76)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.16, 0.24, 0.16, 0.76)
                    // Small diameter, right.
                    pen.line([(0.60, 0.37), (0.71, 0.37)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.60, 0.63), (0.71, 0.63)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.68, 0.37, 0.68, 0.63)
                    // Length, below.
                    pen.line([(0.24, 0.76), (0.24, 0.83)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.60, 0.63), (0.60, 0.83)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.24, 0.80, 0.60, 0.80)
                    // Included angle: one arc from the top taper line to the bottom one, centered where they meet.
                    let w = Double(pen.size.width), h = Double(pen.size.height)
                    let apex = (0.96, 0.5), r = 0.5
                    let top = degreesOf((0.5 - 0.24) * h, (0.24 - 0.96) * w)
                    pen.arc(apex.0, apex.1, radius: r, from: top, to: 360 - top)
                    let lean = (top + 3) * .pi / 180
                    let onArc = (apex.0 + r * h / w * cos(lean), apex.1 - r * sin(lean))
                    let targets: [String: (Double, Double)] = [
                        "large": (0.16, 0.40), "small": (0.68, 0.47), "length": (0.42, 0.80), "angle": onArc,
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    box("large", t?.large, caption: "large dia")
                    box("small", t?.small, caption: "small dia")
                    box("length", t?.length, caption: "length")
                    box("angle", t?.includedAngle, kind: .angle, caption: "included angle", linked: true)
                    box("perFoot", t?.perFoot, kind: .number, caption: "taper per foot", linked: true)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let t {
                        Text("Angle per side \(MathFormat.angle(t.includedAngle / 2)). Taper per unit \(MathFormat.number(t.perUnit)).")
                    }
                    Text("Type any three of large diameter, small diameter, length and the taper (included angle or taper per foot). The last three you typed are used and the rest are worked out. Taper per foot is the change in diameter over 12 units, so it is per foot when you type inches.")
                }
            }
        }
        .toolbar { ClearButton { entry = DiagramEntry() } }
    }
}

// MARK: Thread wires

struct ThreadWireCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let pitchKeys = ["pitch", "tpi"]
    private static let sizeKeys = ["major", "pitchDia", "overWires"]
    private static let spots: [String: (Double, Double)] = [
        "overWires": (0.862, 0.50), "major": (0.138, 0.08), "pitchDia": (0.138, 0.93),
        "pitch": (0.47, 0.475), "tpi": (0.47, 0.595), "wire": (0.862, 0.78),
    ]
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
                DrawingInput(height: 380) { pen in
                    // Micrometer spindle and anvil.
                    pen.fill([(0.29, 0.02), (0.65, 0.02), (0.65, 0.13), (0.29, 0.13)], color: Theme.secondary.opacity(0.35))
                    pen.fill([(0.29, 0.87), (0.65, 0.87), (0.65, 0.98), (0.29, 0.98)], color: Theme.secondary.opacity(0.35))
                    pen.caption("spindle", 0.47, 0.075)
                    pen.caption("anvil", 0.47, 0.925)
                    // The thread, side on: crests and roots top and bottom, half a pitch apart.
                    var top: [(Double, Double)] = []
                    var bottom: [(Double, Double)] = []
                    for i in 0...4 {
                        let x = 0.25 + Double(i) * 0.11
                        top.append((x, i % 2 == 0 ? 0.22 : 0.34))
                        bottom.append((x, i % 2 == 0 ? 0.66 : 0.78))
                    }
                    pen.fill(top + bottom.reversed(), color: Theme.secondary.opacity(0.15))
                    pen.line(top)
                    pen.line(bottom)
                    pen.line([(0.25, 0.28), (0.69, 0.28)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.25, 0.72), (0.69, 0.72)], width: 1, dashed: true, color: Theme.secondary)
                    // Three wires: two in the top grooves one pitch apart, one in the bottom groove between them.
                    let r = 0.07
                    for (x, y) in [(0.36, 0.13 + r), (0.58, 0.13 + r), (0.47, 0.87 - r)] {
                        pen.circle(x, y, radius: r, color: Theme.blue.opacity(0.25), filled: true)
                        pen.circle(x, y, radius: r, width: 1.5, color: Theme.blue)
                    }
                    // Over wires: spindle face to anvil face.
                    pen.line([(0.65, 0.13), (0.72, 0.13)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.65, 0.87), (0.72, 0.87)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.715, 0.13, 0.715, 0.87)
                    // Major diameter crest to crest, and pitch diameter on the dashed pitch lines.
                    pen.line([(0.25, 0.22), (0.14, 0.22)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.25, 0.78), (0.14, 0.78)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.17, 0.22, 0.17, 0.78)
                    pen.line([(0.25, 0.28), (0.06, 0.28)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.25, 0.72), (0.06, 0.72)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.09, 0.28, 0.09, 0.72)
                    // Pitch between the two top wires.
                    pen.line([(0.36, 0.13 + r), (0.36, 0.39)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(0.58, 0.13 + r), (0.58, 0.39)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.36, 0.37, 0.58, 0.37)
                    let targets: [String: (Double, Double)] = [
                        "overWires": (0.715, 0.50), "major": (0.17, 0.40), "pitchDia": (0.09, 0.60), "pitch": (0.47, 0.37), "wire": (0.52, 0.80),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    DiagramBox(key: "overWires", entry: $entry, result: overWires, caption: "over wires", group: Self.sizeKeys, keep: 1).spot(Self.spots["overWires"]!)
                    DiagramBox(key: "major", entry: $entry, result: major, caption: "major dia", group: Self.sizeKeys, keep: 1).spot(Self.spots["major"]!)
                    DiagramBox(key: "pitchDia", entry: $entry, result: pitchDiameter, caption: "pitch dia", group: Self.sizeKeys, keep: 1).spot(Self.spots["pitchDia"]!)
                    DiagramBox(key: "pitch", entry: $entry, result: pitch, caption: "pitch", group: Self.pitchKeys, keep: 1).spot(Self.spots["pitch"]!)
                    DiagramBox(key: "tpi", entry: $entry, result: tpi, kind: .number, caption: "TPI", group: Self.pitchKeys, keep: 1).spot(Self.spots["tpi"]!)
                    DiagramBox(key: "wire", entry: $entry, result: wire, caption: "wire").spot(Self.spots["wire"]!)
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
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let arcKeys = ["radius", "angle", "chord", "height", "length"]
    private static let arcSpots: [String: (Double, Double)] = [
        "length": (0.17, 0.12), "height": (0.83, 0.12), "chord": (0.138, 0.86), "radius": (0.862, 0.86), "angle": (0.5, 0.75),
    ]
    private static let pointSpots: [String: (Double, Double)] = [
        "x1": (0.138, 0.065), "y1": (0.138, 0.19), "x2": (0.862, 0.065), "y2": (0.862, 0.19), "x3": (0.25, 0.94), "y3": (0.75, 0.94),
        "cx": (0.5, 0.29), "cy": (0.5, 0.42), "diameter": (0.5, 0.64),
    ]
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

    private func arcBox(_ key: String, _ value: Double?, kind: BoxKind = .length, caption: String, width: CGFloat = 94) -> DiagramBox {
        DiagramBox(key: key, entry: $arcEntry, result: value, kind: kind, caption: caption, group: Self.arcKeys, keep: 2, width: width)
    }

    private func pointBox(_ key: String) -> some View {
        DiagramBox(key: key, entry: $points, result: nil, caption: key.uppercased()).spot(Self.pointSpots[key]!)
    }

    var body: some View {
        let a = arc
        let c = circle
        Form {
            DrawingSection {
                DrawingInput(height: 320) { pen in
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let cx = 0.5, cy = 0.95, r = 0.52
                    func at(_ degrees: Double) -> (Double, Double) {
                        let t = degrees * .pi / 180
                        return (cx + r * cos(t) * sx, cy - r * sin(t))
                    }
                    let p1 = at(40), p2 = at(140)
                    pen.arc(cx, cy, radius: r, from: 40, to: 140, width: 2.5, color: Theme.label)
                    pen.line([p1, p2], width: 1.5, color: Theme.blue)
                    pen.line([(cx, cy), p1], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(cx, cy), p2], width: 1, dashed: true, color: Theme.secondary)
                    pen.circle(cx, cy, radius: 0.01, filled: true)
                    pen.dimension(cx, p1.1, cx, cy - r)
                    pen.arc(cx, cy, radius: 0.12, from: 40, to: 140)
                    let targets: [String: (Double, Double)] = [
                        "length": at(118), "height": (cx, 0.52), "chord": (0.30, p1.1),
                        "radius": ((cx + p1.0) / 2, (cy + p1.1) / 2), "angle": (cx, cy - 0.12),
                    ]
                    for (key, target) in targets { pen.leader(from: Self.arcSpots[key]!, to: target) }
                } boxes: {
                    arcBox("length", a?.arcLength, caption: "arc length").spot(Self.arcSpots["length"]!)
                    arcBox("height", a?.sagitta, caption: "height").spot(Self.arcSpots["height"]!)
                    arcBox("chord", a?.chord, caption: "chord").spot(Self.arcSpots["chord"]!)
                    arcBox("angle", a?.angle, kind: .angle, caption: "angle", width: 82).spot(Self.arcSpots["angle"]!)
                    arcBox("radius", a?.radius, caption: "radius").spot(Self.arcSpots["radius"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let a {
                        Text("Diameter \(MathFormat.length(a.radius * 2)).")
                    }
                    Text("Type any two values. The last two you typed are used and the rest are worked out. Height is the arc's rise above the chord.")
                }
            }
            DrawingSection {
                DrawingInput(height: 340) { pen in
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    let r = 0.32
                    pen.circle(0.5, 0.5, radius: r)
                    pen.circle(0.5, 0.5, radius: 0.012, color: Theme.blue, filled: true)
                    var marks: [(Double, Double)] = []
                    for degrees in [150.0, 30.0, 270.0] {
                        let t = degrees * .pi / 180
                        let p = (0.5 + r * cos(t) * sx, 0.5 - r * sin(t))
                        marks.append(p)
                        pen.circle(p.0, p.1, radius: 0.018, color: Theme.blue, filled: true)
                    }
                    pen.leader(from: Self.pointSpots["y1"]!, to: marks[0])
                    pen.leader(from: Self.pointSpots["y2"]!, to: marks[1])
                    pen.leader(from: Self.pointSpots["x3"]!, to: marks[2])
                    pen.leader(from: Self.pointSpots["y3"]!, to: marks[2])
                } boxes: {
                    pointBox("x1")
                    pointBox("y1")
                    pointBox("x2")
                    pointBox("y2")
                    pointBox("x3")
                    pointBox("y3")
                    DiagramBox(key: "cx", entry: $points, result: c?.centerX, caption: "center X", readOnly: true).spot(Self.pointSpots["cx"]!)
                    DiagramBox(key: "cy", entry: $points, result: c?.centerY, caption: "center Y", readOnly: true).spot(Self.pointSpots["cy"]!)
                    DiagramBox(key: "diameter", entry: $points, result: c?.diameter, caption: "diameter", readOnly: true).spot(Self.pointSpots["diameter"]!)
                }
            } header: {
                SectionTitle("Circle through 3 points")
            } footer: {
                Text(c == nil && Self.pointKeys.allSatisfy(points.has) ? "These three points are in a line." : "Type X and Y for three points on the circle to get its center and diameter.")
            }
        }
        .toolbar { ClearButton { arcEntry = DiagramEntry(); points = DiagramEntry() } }
    }
}
