import SwiftUI
import MachinistCore

/// Line drawings of each tool type, drawn from a 40 × 40 grid with the cutting end down.
/// The same drawing is the list icon and, larger and with D, LOC, and OAL marked, the sketch on the tool page.
enum ToolDrawing {
    static func pathData(_ type: ToolType) -> String {
        switch type {
        case .endMill: return "M15 3V14M25 3V14M15 3H25 M14 14H26V36H14Z M14 20L26 25M14 27L26 32"
        case .bullNose: return "M15 3V14M25 3V14M15 3H25 M14 14H26V32Q26 36 22 36H18Q14 36 14 32Z M14 20L26 25"
        case .ballMill: return "M15 3V14M25 3V14M15 3H25 M14 14H26V30Q26 36 20 36Q14 36 14 30Z M14 20L26 25"
        case .faceMill: return "M17 3V14M23 3V14 M6 14H34V24H6Z M6 24L9 28H31L34 24"
        case .chamferMill: return "M15 3V14M25 3V14M15 3H25 M14 14H26V24L22 34H18L14 24Z"
        case .lollipop: return "M15 3V14M25 3V14M15 3H25 M17 14V24M23 14V24 M27 30Q27 37 20 37Q13 37 13 30Q13 23 20 23Q27 23 27 30Z"
        case .tSlot: return "M15 3V14M25 3V14M15 3H25 M17 14V26M23 14V26 M8 26H32V34H8Z"
        case .barrel: return "M15 3V14M25 3V14M15 3H25 M15 14Q8 25 15 36H25Q32 25 25 14Z"
        case .threadMill: return "M15 3V14M25 3V14M15 3H25 M14 14H26M14 14L11 17L14 20L11 23L14 26L11 29L14 32L11 35H29L26 32L29 29L26 26L29 23L26 20L29 17L26 14"
        case .drill: return "M15 3H25V28L20 37L15 28Z M15 12L25 17M15 20L25 25"
        case .spotDrill: return "M14 3H26V24L20 34L14 24Z"
        case .centerDrill: return "M13 3H27V22L23 28V36H17V28L13 22Z"
        case .stepDrill: return "M13 3H27V18H23V30L20 36L17 30V18H13Z"
        case .reamer: return "M15 3H25V36H15Z M18 14V36M22 14V36"
        case .tap: return "M16 3H24V14 M16 3V14M24 14L27 17L24 20L27 23L24 26L27 29L24 32L22 36H18L16 32L13 29L16 26L13 23L16 20L13 17L16 14"
        case .countersink: return "M15 3V14M25 3V14M15 3H25 M15 14V18L8 18L20 35L32 18H25V14"
        case .counterbore: return "M15 3V14M25 3V14M15 3H25 M12 14H28V26H23V34H17V26H12Z"
        case .backSpotFace: return "M17 3V30M23 3V30 M10 26H30V32H10Z M17 32V37H23V32"
        case .boringBar: return "M14 3H26V10H14Z M17 10V34H25 M25 30L29 34L25 36Z"
        case .odTurn: return "M4 8H22V28H4 M22 18L34 22L26 34L20 28Z"
        case .idTurn: return "M3 30H26 M3 26H26 M26 24L34 26L30 34L24 30Z"
        case .button: return "M4 8H22V24H4 M35 27Q35 35 27 35Q19 35 19 27Q19 19 27 19Q35 19 35 27Z"
        case .odGroove: return "M4 8H22V20H4 M14 20H22V34H18Q14 34 14 30Z"
        case .idGroove: return "M3 24H22V30H3 M22 18H28V30H22Z"
        case .faceGroove: return "M6 4H26V16H6 M14 16H20V36H14Z"
        case .parting: return "M4 8H24V20H4 M18 20H24V37H20L18 35Z"
        case .odThread: return "M4 8H22V20H4 M14 20H26V26L20 36L14 26Z"
        case .idThread: return "M3 24H22V30H3 M22 20H28L34 27L28 34H22Z"
        case .latheDrill: return "M3 15H24V25H3 M24 15L36 20L24 25"
        case .formTool: return "M4 8H24V20H4 M10 20V30Q14 26 17 32Q20 26 24 32V20"
        }
    }

    /// Parses absolute M, L, H, V, Q, and Z commands into a path on the 40-unit grid.
    static func path(_ type: ToolType) -> Path {
        var path = Path()
        let scanner = Array(pathData(type))
        var index = 0
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero

        func skip() {
            while index < scanner.count, scanner[index] == " " || scanner[index] == "," { index += 1 }
        }
        func number() -> CGFloat? {
            skip()
            var text = ""
            while index < scanner.count, scanner[index].isNumber || scanner[index] == "." || (scanner[index] == "-" && text.isEmpty) {
                text.append(scanner[index])
                index += 1
            }
            return Double(text).map { CGFloat($0) }
        }
        while true {
            skip()
            guard index < scanner.count else { break }
            if scanner[index].isLetter {
                command = scanner[index]
                index += 1
                if command == "Z" {
                    path.closeSubpath()
                    current = start
                    continue
                }
            }
            switch command {
            case "M":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y)
                start = current
                path.move(to: current)
                command = "L"
            case "L":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y)
                path.addLine(to: current)
            case "H":
                guard let x = number() else { return path }
                current = CGPoint(x: x, y: current.y)
                path.addLine(to: current)
            case "V":
                guard let y = number() else { return path }
                current = CGPoint(x: current.x, y: y)
                path.addLine(to: current)
            case "Q":
                guard let cx = number(), let cy = number(), let x = number(), let y = number() else { return path }
                current = CGPoint(x: x, y: y)
                path.addQuadCurve(to: current, control: CGPoint(x: cx, y: cy))
            default:
                return path
            }
        }
        return path
    }

    /// The cutting part on the grid: left and right edge, and top and bottom of the flutes. Nil for lathe tools.
    static func cutter(_ type: ToolType) -> (x0: CGFloat, x1: CGFloat, y0: CGFloat, y1: CGFloat)? {
        switch type {
        case .endMill, .bullNose, .ballMill: return (14, 26, 14, 36)
        case .faceMill: return (6, 34, 14, 28)
        case .chamferMill: return (14, 26, 14, 34)
        case .lollipop: return (13, 27, 14, 37)
        case .tSlot: return (8, 32, 26, 34)
        case .barrel: return (9, 31, 14, 36)
        case .threadMill: return (11, 29, 14, 35)
        case .drill: return (15, 25, 10, 37)
        case .spotDrill: return (14, 26, 10, 34)
        case .centerDrill: return (13, 27, 10, 36)
        case .stepDrill: return (13, 27, 10, 36)
        case .reamer: return (15, 25, 14, 36)
        case .tap: return (13, 27, 14, 36)
        case .countersink: return (8, 32, 14, 35)
        case .counterbore: return (12, 28, 14, 34)
        case .backSpotFace: return (10, 30, 26, 32)
        case .boringBar: return (17, 29, 10, 36)
        default: return nil
        }
    }

    /// Where a lathe tool's nose (R) and width (W) are marked.
    static func latheMarks(_ type: ToolType) -> (nose: CGPoint?, width: (CGFloat, CGFloat, CGFloat)?) {
        switch type {
        case .odTurn: return (CGPoint(x: 26, y: 34), nil)
        case .idTurn: return (CGPoint(x: 31, y: 34), nil)
        case .button: return (CGPoint(x: 27, y: 35), nil)
        case .odGroove: return (CGPoint(x: 22, y: 34), (14, 22, 38))
        case .idGroove: return (CGPoint(x: 28, y: 30), (22, 28, 34))
        case .faceGroove: return (nil, (14, 20, 39))
        case .parting: return (nil, (18, 24, 40))
        case .formTool: return (nil, (10, 24, 35))
        default: return (nil, nil)
        }
    }
}

/// A small line icon for a tool type.
struct ToolIcon: View {
    let type: ToolType
    var size: CGFloat = 26
    var color: Color = Theme.blue

    var body: some View {
        Canvas { context, canvas in
            let scale = min(canvas.width, canvas.height) / 40
            let path = ToolDrawing.path(type).applying(CGAffineTransform(scaleX: scale, y: scale))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1.2, 2 * scale * 0.75), lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The tool drawn larger, with its main sizes marked like the NX tool dialog: D under the cutter,
/// LOC (or Reach) and OAL on the right, R and W on lathe tools. Only marks the type has are drawn.
struct ToolSketch: View {
    let type: ToolType

    var body: some View {
        Canvas { context, canvas in
            let scale = min(canvas.width / 54, canvas.height / 46)
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            let tool = ToolDrawing.path(type).applying(transform)
            context.stroke(tool, with: .color(Theme.label.opacity(0.8)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            let keys = Set(type.fields.map(\.key))
            let titles = Dictionary(type.fields.map { ($0.key, $0.title) }, uniquingKeysWith: { first, _ in first })
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * scale, y: y * scale) }
            func line(_ a: CGPoint, _ b: CGPoint) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(Theme.blue), lineWidth: 1)
            }
            func label(_ text: String, at p: CGPoint, rotate: Bool = false) {
                let resolved = context.resolve(Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.blue))
                if rotate {
                    var copy = context
                    copy.translateBy(x: p.x, y: p.y)
                    copy.rotate(by: .degrees(-90))
                    copy.draw(resolved, at: .zero)
                } else {
                    context.draw(resolved, at: p)
                }
            }
            if let cut = ToolDrawing.cutter(type) {
                if keys.contains(.diameter) {
                    line(point(cut.x0, 40), point(cut.x1, 40))
                    line(point(cut.x0, 38.5), point(cut.x0, 41.5))
                    line(point(cut.x1, 38.5), point(cut.x1, 41.5))
                    let title = titles[.diameter] ?? "D"
                    label(title == ToolFieldKey.diameter.title ? "D" : title, at: point((cut.x0 + cut.x1) / 2, 43.5))
                }
                if keys.contains(.fluteLength) {
                    let x = max(cut.x1, 30) + 4
                    line(point(x, cut.y0), point(x, cut.y1))
                    label(titles[.fluteLength] == "Reach" ? "Reach" : "LOC", at: point(x + 3.2, (cut.y0 + cut.y1) / 2), rotate: true)
                }
                if keys.contains(.overallLength) {
                    let x = max(cut.x1, 30) + 11
                    line(point(x, 3), point(x, cut.y1))
                    label("OAL", at: point(x + 3.2, (3 + cut.y1) / 2), rotate: true)
                }
                if keys.contains(.cornerRadius), type != .faceMill, type != .boringBar {
                    label("R", at: point(cut.x0 - 4, cut.y1))
                }
            } else {
                let marks = ToolDrawing.latheMarks(type)
                if let nose = marks.nose, keys.contains(.cornerRadius) {
                    label("R", at: point(nose.x + 4, nose.y + 4))
                }
                if let width = marks.width, keys.contains(.width) {
                    line(point(width.0, width.2), point(width.1, width.2))
                    label("W", at: point((width.0 + width.1) / 2, width.2 + 3.5))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
