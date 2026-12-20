import SwiftUI
import MachinistCore

/// The Comparator cards: point measurements read off an optical comparator (or any X/Y readout).
enum ComparatorCard: String, CaseIterable, Identifiable, Hashable {
    case circle, intersection, pointToPoint, pointToLine, lineToLine, circleToCircle, bestFit, boltHoles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .circle: return "Circle, 3 Points"
        case .intersection: return "Line Intersection"
        case .pointToPoint: return "Point to Point"
        case .pointToLine: return "Point to Line"
        case .lineToLine: return "Line to Line"
        case .circleToCircle: return "Circle to Circle"
        case .bestFit: return "Best-Fit Circle"
        case .boltHoles: return "Bolt Circle from Holes"
        }
    }

    var subtitle: String {
        switch self {
        case .circle: return "Diameter and center"
        case .intersection: return "Corner X/Y and angle"
        case .pointToPoint: return "Distance, ΔX, ΔY, angle"
        case .pointToLine: return "Square distance to an edge"
        case .lineToLine: return "Gap and parallelism"
        case .circleToCircle: return "Center distance, edge gap"
        case .bestFit: return "4+ points, roundness"
        case .boltHoles: return "3 hole centers"
        }
    }

    var icon: String {
        switch self {
        case .circle: return "circle.circle"
        case .intersection: return "xmark"
        case .pointToPoint: return "arrow.left.and.right"
        case .pointToLine: return "arrow.down.to.line"
        case .lineToLine: return "equal"
        case .circleToCircle: return "circle.grid.2x1"
        case .bestFit: return "circle.dashed"
        case .boltHoles: return "circle.dotted"
        }
    }

    /// The icon color on the Comparator list.
    var color: Color {
        switch self {
        case .circle: return Theme.blue
        case .intersection: return .orange
        case .pointToPoint: return .green
        case .pointToLine: return .purple
        case .lineToLine: return .red
        case .circleToCircle: return .indigo
        case .bestFit: return .orange
        case .boltHoles: return Theme.blue
        }
    }
}

struct ComparatorScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ComparatorCard.allCases) { card in
                        NavigationLink(value: card) {
                            HStack(spacing: 12) {
                                MenuIcon(symbol: card.icon, color: card.color)
                                TitleSubtitle(title: card.title, subtitle: card.subtitle)
                            }
                        }
                        .accessibilityIdentifier("comparator-\(card.rawValue)")
                    }
                } footer: {
                    Text("Type the X and Y readings for each point. Lengths follow the in | mm switch at the top of each card. Angles are in degrees, counterclockwise from +X.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Comparator")
            .navigationDestination(for: ComparatorCard.self) { card in
                ComparatorDetail(card: card).backLink("Comparator")
            }
        }
    }
}

struct ComparatorDetail: View {
    var card: ComparatorCard
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    var body: some View {
        Group {
            switch card {
            case .circle: ThreePointCircleCard()
            case .intersection: IntersectionCard()
            case .pointToPoint: PointToPointCard()
            case .pointToLine: PointToLineCard()
            case .lineToLine: LineToLineCard()
            case .circleToCircle: CircleToCircleCard()
            case .bestFit: BestFitCircleCard()
            case .boltHoles: BoltHolesCard()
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

private struct ClearAll: ToolbarContent {
    var action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Clear", action: action)
                .accessibilityIdentifier("comparator-clear")
        }
    }
}

private extension DiagramPen {
    /// A measured point: a solid dot `size` points across its radius.
    func mark(_ p: (Double, Double), color: Color = Theme.blue, size: CGFloat = 5) {
        let c = point(p.0, p.1)
        context.fill(Path(ellipseIn: CGRect(x: c.x - size, y: c.y - size, width: size * 2, height: size * 2)), with: .color(color))
    }

    /// The point at `degrees` on a circle around (cx, cy); the radius is a fraction of the height, so circles stay round.
    func around(_ cx: Double, _ cy: Double, radius: Double, degrees: Double) -> (Double, Double) {
        let t = degrees * .pi / 180
        let sx = Double(size.height) / max(Double(size.width), 1)
        return (cx + radius * cos(t) * sx, cy - radius * sin(t))
    }

    /// Direction of b from a on screen, in degrees counterclockwise from right.
    func direction(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        atan2((a.1 - b.1) * Double(size.height), (b.0 - a.0) * Double(size.width)) * 180 / .pi
    }

    /// A small center cross.
    func cross(_ c: (Double, Double), arm: Double = 0.04) {
        let sx = Double(size.height) / max(Double(size.width), 1)
        line([(c.0 - arm * sx, c.1), (c.0 + arm * sx, c.1)], width: 1, color: Theme.secondary)
        line([(c.0, c.1 - arm), (c.0, c.1 + arm)], width: 1, color: Theme.secondary)
    }
}

private typealias Spots = [String: (Double, Double)]

private func pointBox(_ name: String, _ caption: String, _ entry: Binding<DiagramEntry>, _ spots: Spots) -> some View {
    PointBox(name: name, caption: caption, entry: entry).spot(spots[name]!)
}

// MARK: 1. Circle from 3 points

struct ThreePointCircleCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "p1": (0.155, 0.09), "p2": (0.845, 0.09), "p3": (0.155, 0.91), "center": (0.845, 0.91), "diameter": (0.5, 0.37),
    ]
    @State private var entry = DiagramEntry()

    private var circle: ShopGeometry.Circle? {
        guard let a = entry.point("p1"), let b = entry.point("p2"), let c = entry.point("p3") else { return nil }
        return ComparatorGeometry.circle(a, b, c)
    }

    private var allTyped: Bool { ["p1", "p2", "p3"].allSatisfy { entry.point($0) != nil } }

    var body: some View {
        let c = circle
        Form {
            DrawingSection {
                DrawingInput(height: 400) { pen in
                    let cx = 0.5, cy = 0.5, r = 0.25
                    pen.circle(cx, cy, radius: r)
                    pen.cross((cx, cy))
                    let points = [155.0, 25, 245].map { pen.around(cx, cy, radius: r, degrees: $0) }
                    for p in points { pen.mark(p) }
                    pen.mark((cx, cy), color: Theme.label, size: 3.5)
                    for (key, target) in zip(["p1", "p2", "p3"], points) { pen.leader(from: Self.spots[key]!, to: target) }
                    pen.leader(from: Self.spots["center"]!, to: (cx, cy))
                } boxes: {
                    pointBox("p1", "point 1", $entry, Self.spots)
                    pointBox("p2", "point 2", $entry, Self.spots)
                    pointBox("p3", "point 3", $entry, Self.spots)
                    PointBox(name: "center", caption: "center", entry: $entry, resultX: c?.centerX, resultY: c?.centerY, readOnly: true)
                        .spot(Self.spots["center"]!)
                    DiagramBox(key: "diameter", entry: $entry, result: c?.diameter, caption: "diameter", readOnly: true)
                        .spot(Self.spots["diameter"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let c {
                        Text("Radius \(MathFormat.length(c.radius)).")
                    } else if allTyped {
                        Text("These three points are in a line.")
                    }
                    Text("Type X and Y for three points on the circle, spread around it as far as you can.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 2. Line intersection

struct IntersectionCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "p1": (0.47, 0.09), "p2": (0.845, 0.09), "p3": (0.47, 0.91), "p4": (0.845, 0.91), "corner": (0.155, 0.30), "angle": (0.14, 0.80),
    ]
    @State private var entry = DiagramEntry()

    private var result: ComparatorGeometry.Intersection? {
        guard let a1 = entry.point("p1"), let a2 = entry.point("p2"), let b1 = entry.point("p3"), let b2 = entry.point("p4") else { return nil }
        return ComparatorGeometry.intersection(a1, a2, b1, b2)
    }

    private var allTyped: Bool { ["p1", "p2", "p3", "p4"].allSatisfy { entry.point($0) != nil } }

    var body: some View {
        let r = result
        Form {
            DrawingSection {
                DrawingInput(height: 400) { pen in
                    let corner = (0.30, 0.55), endA = (0.93, 0.28), endB = (0.93, 0.80)
                    pen.line([corner, endA])
                    pen.line([corner, endB])
                    func at(_ end: (Double, Double), _ t: Double) -> (Double, Double) {
                        (corner.0 + (end.0 - corner.0) * t, corner.1 + (end.1 - corner.1) * t)
                    }
                    let points = [at(endA, 0.35), at(endA, 0.80), at(endB, 0.35), at(endB, 0.80)]
                    for p in points { pen.mark(p) }
                    pen.mark(corner, color: Theme.label, size: 4)
                    let a = pen.direction(corner, endA), b = pen.direction(corner, endB)
                    pen.arc(corner.0, corner.1, radius: 0.12, from: b, to: a)
                    let onArc = pen.around(corner.0, corner.1, radius: 0.12, degrees: (a + b) / 2 + 8)
                    for (key, target) in zip(["p1", "p2", "p3", "p4"], points) { pen.leader(from: Self.spots[key]!, to: target) }
                    pen.leader(from: Self.spots["corner"]!, to: corner)
                    pen.leader(from: Self.spots["angle"]!, to: onArc)
                } boxes: {
                    pointBox("p1", "line 1, point 1", $entry, Self.spots)
                    pointBox("p2", "line 1, point 2", $entry, Self.spots)
                    pointBox("p3", "line 2, point 1", $entry, Self.spots)
                    pointBox("p4", "line 2, point 2", $entry, Self.spots)
                    PointBox(name: "corner", caption: "intersection", entry: $entry, resultX: r?.point.x, resultY: r?.point.y, readOnly: true)
                        .spot(Self.spots["corner"]!)
                    DiagramBox(key: "angle", entry: $entry, result: r?.angle, kind: .angle, caption: "angle", readOnly: true, width: 82)
                        .spot(Self.spots["angle"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let r {
                        Text("The other side of the corner is \(MathFormat.angle(180 - r.angle)).")
                    } else if allTyped {
                        Text("These lines are parallel, so they don't meet.")
                    }
                    Text("Type two points on each line (edge). The angle is the corner angle on the side where you measured.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 3. Point to point

struct PointToPointCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "p1": (0.155, 0.89), "p2": (0.845, 0.11), "distance": (0.34, 0.24), "dx": (0.55, 0.89), "dy": (0.86, 0.50), "angle": (0.13, 0.50),
    ]
    @State private var entry = DiagramEntry()

    private var result: ComparatorGeometry.PointToPoint? {
        guard let a = entry.point("p1"), let b = entry.point("p2") else { return nil }
        return ComparatorGeometry.pointToPoint(a, b)
    }

    var body: some View {
        let r = result
        Form {
            DrawingSection {
                DrawingInput(height: 340) { pen in
                    let a = (0.27, 0.70), b = (0.68, 0.30)
                    pen.line([a, b])
                    pen.line([a, (b.0, a.1)], width: 1, color: Theme.secondary)
                    pen.line([(b.0, a.1), b], width: 1, color: Theme.secondary)
                    pen.mark(a)
                    pen.mark(b)
                    let shown = pen.direction(a, b)
                    pen.arc(a.0, a.1, radius: 0.16, from: 0, to: shown)
                    let onArc = pen.around(a.0, a.1, radius: 0.16, degrees: shown / 2)
                    let targets: Spots = [
                        "p1": a, "p2": b, "distance": ((a.0 + b.0) / 2, (a.1 + b.1) / 2),
                        "dx": (0.55, a.1), "dy": (b.0, 0.50), "angle": onArc,
                    ]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    pointBox("p1", "point 1", $entry, Self.spots)
                    pointBox("p2", "point 2", $entry, Self.spots)
                    DiagramBox(key: "distance", entry: $entry, result: r?.distance, caption: "distance", readOnly: true).spot(Self.spots["distance"]!)
                    DiagramBox(key: "dx", entry: $entry, result: r?.dx, caption: "ΔX", readOnly: true).spot(Self.spots["dx"]!)
                    DiagramBox(key: "dy", entry: $entry, result: r?.dy, caption: "ΔY", readOnly: true).spot(Self.spots["dy"]!)
                    DiagramBox(key: "angle", entry: $entry, result: r?.angle, kind: .angle, caption: "angle", readOnly: true, width: 82)
                        .spot(Self.spots["angle"]!)
                }
            } footer: {
                Text("ΔX and ΔY are point 2 minus point 1. The angle is the direction from point 1 to point 2, counterclockwise from +X.")
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 4. Point to line

struct PointToLineCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "p1": (0.155, 0.90), "p2": (0.70, 0.90), "point": (0.155, 0.13), "distance": (0.86, 0.30),
    ]
    @State private var entry = DiagramEntry()

    private var result: ComparatorGeometry.PointToLine? {
        guard let a = entry.point("p1"), let b = entry.point("p2"), let p = entry.point("point") else { return nil }
        return ComparatorGeometry.pointToLine(p, a, b)
    }

    var body: some View {
        let r = result
        Form {
            DrawingSection {
                DrawingInput(height: 340) { pen in
                    let start = (0.10, 0.78), end = (0.97, 0.52)
                    func on(_ x: Double) -> (Double, Double) {
                        (x, start.1 + (end.1 - start.1) * (x - start.0) / (end.0 - start.0))
                    }
                    pen.line([start, end])
                    let a = on(0.22), b = on(0.74), q = (0.50, 0.24)
                    let foot = pen.foot(of: q, on: start, end)
                    pen.line([q, foot], width: 1.5, color: Theme.blue)
                    pen.squareMark(at: foot, toward: q, end)
                    for p in [a, b, q] { pen.mark(p) }
                    let targets: Spots = ["p1": a, "p2": b, "point": q, "distance": ((q.0 + foot.0) / 2, (q.1 + foot.1) / 2)]
                    for (key, target) in targets { pen.leader(from: Self.spots[key]!, to: target) }
                } boxes: {
                    pointBox("p1", "line, point 1", $entry, Self.spots)
                    pointBox("p2", "line, point 2", $entry, Self.spots)
                    pointBox("point", "point", $entry, Self.spots)
                    DiagramBox(key: "distance", entry: $entry, result: r?.distance, caption: "distance", readOnly: true).spot(Self.spots["distance"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let r {
                        Text("The square line meets the edge at X \(MathFormat.length(r.foot.x)), Y \(MathFormat.length(r.foot.y)).")
                    }
                    Text("Type two points on the edge, then the point. The distance is measured square to the edge.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 5. Line to line

struct LineToLineCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "p1": (0.25, 0.11), "p2": (0.75, 0.11), "p3": (0.25, 0.89), "p4": (0.75, 0.89), "gap": (0.36, 0.51), "off": (0.74, 0.51),
    ]
    @State private var entry = DiagramEntry()

    private var result: ComparatorGeometry.LineToLine? {
        guard let a1 = entry.point("p1"), let a2 = entry.point("p2"), let b1 = entry.point("p3"), let b2 = entry.point("p4") else { return nil }
        return ComparatorGeometry.lineToLine(a1, a2, b1, b2)
    }

    var body: some View {
        let r = result
        Form {
            DrawingSection {
                DrawingInput(height: 360) { pen in
                    let a0 = (0.04, 0.36), a1 = (0.96, 0.31), b0 = (0.04, 0.66), b1 = (0.96, 0.70)
                    func on(_ s: (Double, Double), _ e: (Double, Double), _ x: Double) -> (Double, Double) {
                        (x, s.1 + (e.1 - s.1) * (x - s.0) / (e.0 - s.0))
                    }
                    pen.line([a0, a1])
                    pen.line([b0, b1])
                    let points = [on(a0, a1, 0.25), on(a0, a1, 0.75), on(b0, b1, 0.25), on(b0, b1, 0.75)]
                    for p in points { pen.mark(p) }
                    pen.dimension(0.07, on(a0, a1, 0.07).1, 0.07, on(b0, b1, 0.07).1)
                    for (key, target) in zip(["p1", "p2", "p3", "p4"], points) { pen.leader(from: Self.spots[key]!, to: target) }
                    pen.leader(from: Self.spots["gap"]!, to: (0.07, 0.51))
                } boxes: {
                    pointBox("p1", "line 1, point 1", $entry, Self.spots)
                    pointBox("p2", "line 1, point 2", $entry, Self.spots)
                    pointBox("p3", "line 2, point 1", $entry, Self.spots)
                    pointBox("p4", "line 2, point 2", $entry, Self.spots)
                    DiagramBox(key: "gap", entry: $entry, result: r?.gap, caption: "gap", readOnly: true).spot(Self.spots["gap"]!)
                    DiagramBox(key: "off", entry: $entry, result: r?.offParallel, caption: "off parallel", readOnly: true).spot(Self.spots["off"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let r {
                        Text("Angle between the lines \(MathFormat.angle(r.angle)).")
                    }
                    Text("Type two points on each edge. Gap is the average distance from line 2's points to line 1. Off parallel is how much farther one of line 2's points is than the other, over the length you measured.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 6. Circle to circle

struct CircleToCircleCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "a1": (0.155, 0.10), "a2": (0.845, 0.10), "a3": (0.845, 0.37),
        "b1": (0.155, 0.70), "b2": (0.845, 0.63), "b3": (0.155, 0.90),
        "centers": (0.845, 0.50), "gap": (0.155, 0.50),
    ]
    @State private var entry = DiagramEntry()

    private func circle(_ names: [String]) -> ShopGeometry.Circle? {
        let points = names.compactMap { entry.point($0) }
        guard points.count == 3 else { return nil }
        return ComparatorGeometry.circle(points[0], points[1], points[2])
    }

    var body: some View {
        let a = circle(["a1", "a2", "a3"]), b = circle(["b1", "b2", "b3"])
        let r = a.flatMap { a in b.map { ComparatorGeometry.circleToCircle(a, $0) } }
        Form {
            DrawingSection {
                DrawingInput(height: 560) { pen in
                    let ca = (0.5, 0.27), cb = (0.5, 0.73), radius = 0.085
                    pen.circle(ca.0, ca.1, radius: radius)
                    pen.circle(cb.0, cb.1, radius: radius)
                    pen.mark(ca, color: Theme.label, size: 3.5)
                    pen.mark(cb, color: Theme.label, size: 3.5)
                    let pa = [150.0, 30, 300].map { pen.around(ca.0, ca.1, radius: radius, degrees: $0) }
                    let pb = [120.0, 60, 210].map { pen.around(cb.0, cb.1, radius: radius, degrees: $0) }
                    for p in pa + pb { pen.mark(p) }
                    // Center distance on the right, edge gap along the line between centers.
                    pen.line([(0.66, ca.1), (0.70, ca.1)], width: 1, color: Theme.secondary)
                    pen.line([(0.66, cb.1), (0.70, cb.1)], width: 1, color: Theme.secondary)
                    pen.line([ca, (0.62, ca.1)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([cb, (0.62, cb.1)], width: 1, dashed: true, color: Theme.secondary)
                    pen.dimension(0.67, ca.1, 0.67, cb.1)
                    pen.dimension(0.5, ca.1 + radius, 0.5, cb.1 - radius)
                    for (key, target) in zip(["a1", "a2", "a3", "b1", "b2", "b3"], pa + pb) { pen.leader(from: Self.spots[key]!, to: target) }
                    pen.leader(from: Self.spots["centers"]!, to: (0.67, 0.5))
                    pen.leader(from: Self.spots["gap"]!, to: (0.5, 0.5))
                } boxes: {
                    pointBox("a1", "circle 1, point 1", $entry, Self.spots)
                    pointBox("a2", "circle 1, point 2", $entry, Self.spots)
                    pointBox("a3", "circle 1, point 3", $entry, Self.spots)
                    pointBox("b1", "circle 2, point 1", $entry, Self.spots)
                    pointBox("b2", "circle 2, point 2", $entry, Self.spots)
                    pointBox("b3", "circle 2, point 3", $entry, Self.spots)
                    DiagramBox(key: "centers", entry: $entry, result: r?.centerDistance, caption: "center distance", readOnly: true).spot(Self.spots["centers"]!)
                    DiagramBox(key: "gap", entry: $entry, result: r?.edgeGap, caption: "edge gap", readOnly: true).spot(Self.spots["gap"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let a {
                        Text("Circle 1: diameter \(MathFormat.length(a.diameter)), center X \(MathFormat.length(a.centerX)), Y \(MathFormat.length(a.centerY)).")
                    }
                    if let b {
                        Text("Circle 2: diameter \(MathFormat.length(b.diameter)), center X \(MathFormat.length(b.centerX)), Y \(MathFormat.length(b.centerY)).")
                    }
                    if let r {
                        Text("ΔX \(MathFormat.length(r.dx)), ΔY \(MathFormat.length(r.dy)).\(r.edgeGap < 0 ? " The circles overlap." : "")")
                    }
                    Text("Type three points on each circle. Edge gap is measured along the line between the centers.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}

// MARK: 7. Best-fit circle

struct BestFitCircleCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = ["diameter": (0.5, 0.40), "center": (0.5, 0.665), "roundness": (0.845, 0.07)]
    @State private var entry = DiagramEntry()
    @State private var count = 4

    private var points: [ComparatorGeometry.Point] { (0..<count).compactMap { entry.point("pt\($0)") } }

    var body: some View {
        let fit = ComparatorGeometry.bestFitCircle(points)
        Form {
            DrawingSection {
                DrawingInput(height: 340) { pen in
                    let cx = 0.5, cy = 0.52, r = 0.30
                    pen.circle(cx, cy, radius: r)
                    for i in 0..<8 {
                        let off = r * (1 + (i % 3 == 0 ? 0.03 : -0.02))
                        pen.mark(pen.around(cx, cy, radius: off, degrees: Double(i) * 45 + 25), size: 4)
                    }
                    pen.mark((cx, cy), color: Theme.label, size: 3.5)
                    pen.leader(from: Self.spots["center"]!, to: (cx, cy))
                } boxes: {
                    DiagramBox(key: "diameter", entry: $entry, result: fit?.circle.diameter, caption: "diameter", readOnly: true)
                        .spot(Self.spots["diameter"]!)
                    PointBox(name: "center", caption: "center", entry: $entry, resultX: fit?.circle.centerX, resultY: fit?.circle.centerY, readOnly: true)
                        .spot(Self.spots["center"]!)
                    DiagramBox(key: "roundness", entry: $entry, result: fit?.roundness, caption: "roundness", readOnly: true)
                        .spot(Self.spots["roundness"]!)
                }
            } footer: {
                Text(points.count >= 3 && fit == nil
                     ? "These points are in a line."
                     : "Type the points below: at least 3, more for a better fit. Roundness is the largest minus the smallest distance from the center to the points.")
            }
            Section {
                ForEach(0..<count, id: \.self) { i in
                    HStack(spacing: 8) {
                        Text("\(i + 1)")
                            .font(.body.weight(.semibold))
                            .frame(width: 24, alignment: .leading)
                        PointField(axis: "X", key: "pt\(i)x", entry: $entry, result: nil, spokenName: "point \(i + 1)")
                        PointField(axis: "Y", key: "pt\(i)y", entry: $entry, result: nil, spokenName: "point \(i + 1)")
                    }
                }
                Button {
                    count += 1
                } label: {
                    Label("Add point", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("bestfit-add")
                if count > 3 {
                    Button(role: .destructive) {
                        entry.set("pt\(count - 1)x", nil)
                        entry.set("pt\(count - 1)y", nil)
                        count -= 1
                    } label: {
                        Label("Remove last point", systemImage: "minus.circle")
                    }
                }
            } header: {
                SectionTitle("Points")
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry(); count = 4 } }
    }
}

// MARK: 8. Bolt circle from holes

struct BoltHolesCard: View {
    /// Read so the footers redraw when the in | mm switch changes.
    @Environment(\.lengthUnit) private var lengthUnit
    private static let spots: Spots = [
        "h1": (0.155, 0.09), "h2": (0.155, 0.91), "h3": (0.845, 0.91), "diameter": (0.845, 0.08), "center": (0.5, 0.64),
    ]
    @State private var entry = DiagramEntry()

    private var holes: [ComparatorGeometry.Point] { ["h1", "h2", "h3"].compactMap { entry.point($0) } }

    var body: some View {
        let h = holes
        let c = h.count == 3 ? ComparatorGeometry.circle(h[0], h[1], h[2]) : nil
        Form {
            DrawingSection {
                DrawingInput(height: 400) { pen in
                    let cx = 0.5, cy = 0.5, r = 0.28
                    let sx = Double(pen.size.height) / max(Double(pen.size.width), 1)
                    pen.line([(cx - 0.36 * sx, cy), (cx + 0.36 * sx, cy)], width: 1, dashed: true, color: Theme.secondary)
                    pen.line([(cx, cy - 0.36), (cx, cy + 0.04)], width: 1, dashed: true, color: Theme.secondary)
                    pen.circle(cx, cy, radius: r, dashed: true)
                    let spots = [90.0, 210, 330].map { pen.around(cx, cy, radius: r, degrees: $0) }
                    for p in spots { pen.circle(p.0, p.1, radius: 0.03, filled: true) }
                    pen.mark((cx, cy), color: Theme.label, size: 3.5)
                    for (key, target) in zip(["h1", "h2", "h3"], spots) { pen.leader(from: Self.spots[key]!, to: target) }
                    pen.leader(from: Self.spots["diameter"]!, to: pen.around(cx, cy, radius: r, degrees: 45))
                    pen.leader(from: Self.spots["center"]!, to: (cx, cy))
                } boxes: {
                    pointBox("h1", "hole 1", $entry, Self.spots)
                    pointBox("h2", "hole 2", $entry, Self.spots)
                    pointBox("h3", "hole 3", $entry, Self.spots)
                    DiagramBox(key: "diameter", entry: $entry, result: c?.diameter, caption: "bolt circle dia", readOnly: true)
                        .spot(Self.spots["diameter"]!)
                    PointBox(name: "center", caption: "center", entry: $entry, resultX: c?.centerX, resultY: c?.centerY, readOnly: true)
                        .spot(Self.spots["center"]!)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let c {
                        let angles = h.map { ComparatorGeometry.angle(of: $0, from: c.centerX, c.centerY) }
                        ForEach(Array(angles.enumerated()), id: \.offset) { index, angle in
                            Text("Hole \(index + 1) at \(MathFormat.angle(angle)) from the center.")
                        }
                        let spacing = zip(angles, angles.dropFirst() + [angles[0]]).map { a, b -> Double in
                            let d = (b - a).truncatingRemainder(dividingBy: 360)
                            return d < 0 ? d + 360 : d
                        }
                        Text("Hole 1 to 2 \(MathFormat.angle(spacing[0])), 2 to 3 \(MathFormat.angle(spacing[1])), 3 to 1 \(MathFormat.angle(spacing[2])), counterclockwise.")
                    } else if h.count == 3 {
                        Text("These three holes are in a line.")
                    }
                    Text("Type the center X and Y of three holes on the bolt circle.")
                }
            }
        }
        .toolbar { ClearAll { entry = DiagramEntry() } }
    }
}
