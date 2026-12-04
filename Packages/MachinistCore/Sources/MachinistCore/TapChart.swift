import Foundation

public enum ThreadSeries: String, Codable, Sendable, CaseIterable {
    case unc
    case unf
    case metricCoarse
    case metricFine
    case custom

    public var title: String {
        switch self {
        case .unc: return "UNC"
        case .unf: return "UNF"
        case .metricCoarse: return "Metric coarse"
        case .metricFine: return "Metric fine"
        case .custom: return "Custom"
        }
    }

    public var family: DrillFamily {
        switch self {
        case .unc, .unf: return .inch
        case .metricCoarse, .metricFine, .custom: return .metric
        }
    }
}

public struct TapChartRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var series: ThreadSeries
    public var style: TapStyle
    public var designation: String
    public var majorInches: Double
    public var pitchInches: Double
    public var targetPercent: Double
    public var calculatedHoleInches: Double
    public var drill: StandardDrill
    public var actualPercent: Double
    public var isShipped: Bool
    public var isHidden: Bool
    public var note: String
    public var drillPinned: Bool
    public var family: DrillFamily

    public init(
        id: String,
        series: ThreadSeries,
        style: TapStyle,
        designation: String,
        majorInches: Double,
        pitchInches: Double,
        targetPercent: Double,
        calculatedHoleInches: Double,
        drill: StandardDrill,
        actualPercent: Double,
        isShipped: Bool,
        isHidden: Bool,
        note: String,
        drillPinned: Bool,
        family: DrillFamily
    ) {
        self.id = id
        self.series = series
        self.style = style
        self.designation = designation
        self.majorInches = majorInches
        self.pitchInches = pitchInches
        self.targetPercent = targetPercent
        self.calculatedHoleInches = calculatedHoleInches
        self.drill = drill
        self.actualPercent = actualPercent
        self.isShipped = isShipped
        self.isHidden = isHidden
        self.note = note
        self.drillPinned = drillPinned
        self.family = family
    }
}

public struct ChartOverride: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var targetPercent: Double?
    public var drillInches: Double?
    public var note: String?

    public init(id: String, targetPercent: Double? = nil, drillInches: Double? = nil, note: String? = nil) {
        self.id = id
        self.targetPercent = targetPercent
        self.drillInches = drillInches
        self.note = note
    }
}

public struct CustomChartRow: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var series: ThreadSeries
    public var style: TapStyle
    public var designation: String
    public var majorInches: Double
    public var pitchInches: Double
    public var targetPercent: Double
    public var drillInches: Double?
    public var note: String
    public var family: DrillFamily
    public var isHidden: Bool

    public init(
        id: String,
        series: ThreadSeries,
        style: TapStyle,
        designation: String,
        majorInches: Double,
        pitchInches: Double,
        targetPercent: Double,
        drillInches: Double? = nil,
        note: String = "",
        family: DrillFamily,
        isHidden: Bool = false
    ) {
        self.id = id
        self.series = series
        self.style = style
        self.designation = designation
        self.majorInches = majorInches
        self.pitchInches = pitchInches
        self.targetPercent = targetPercent
        self.drillInches = drillInches
        self.note = note
        self.family = family
        self.isHidden = isHidden
    }
}

public struct ChartSnapshot: Codable, Equatable, Sendable {
    public var hiddenIDs: [String]
    public var overrides: [ChartOverride]
    public var customRows: [CustomChartRow]

    public init(
        hiddenIDs: [String] = [],
        overrides: [ChartOverride] = [],
        customRows: [CustomChartRow] = []
    ) {
        self.hiddenIDs = hiddenIDs
        self.overrides = overrides
        self.customRows = customRows
    }

    public static let empty = ChartSnapshot()
}

public enum TapChart {
    public static let revision = 1
    public static let cutTargetPercent = 75.0
    public static let formTargetPercent = 65.0

    public static func shippedRows() -> [TapChartRow] {
        resolve(.empty).filter(\.isShipped)
    }

    public static func publishedDrill(id: String) -> StandardDrill? {
        publishedDrills[id]
    }

    /// The drill a new tap should start from. A shipped chart row for this major, pitch, and
    /// style wins. Otherwise the nearest stock drill within 0.0015 in or 0.03 mm of the
    /// target-percent hole, with the percent recomputed for that drill.
    public static func seededDrill(
        majorInches: Double,
        pitchInches: Double,
        style: TapStyle,
        targetPercent: Double,
        family: DrillFamily,
        preferChart: Bool = true
    ) -> (name: String, inches: Double, percent: Double)? {
        guard majorInches > 0, pitchInches > 0 else { return nil }
        if preferChart,
           let row = shippedRows().first(where: {
               $0.style == style
                   && abs($0.majorInches - majorInches) <= 1e-6
                   && abs($0.pitchInches - pitchInches) <= 1e-6
           }) {
            return (row.drill.name, row.drill.inches, row.actualPercent)
        }
        guard let hole = ShopMath.drillDiameter(major: majorInches, pitch: pitchInches, percent: targetPercent, style: style) else {
            return nil
        }
        let nearest = DrillCatalog.nearest(toInches: hole, family: family)
        let limit = family == .metric ? 0.03 / ShopMath.millimetersPerInch : 0.0015
        if abs(nearest.inches - hole) <= limit {
            let percent = ShopMath.percentOfThread(
                major: majorInches,
                pitch: pitchInches,
                drill: nearest.inches,
                style: style
            ) ?? targetPercent
            return (nearest.name, nearest.inches, percent)
        }
        return (DrillCatalog.label(forInches: hole, family: family), hole, targetPercent)
    }

    public static func resolve(_ state: ChartSnapshot) -> [TapChartRow] {
        let overrides = Dictionary(state.overrides.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        let hidden = Set(state.hiddenIDs)
        var rows: [TapChartRow] = []
        for definition in definitions {
            let override = overrides[definition.id]
            let target = override?.targetPercent ?? definition.target
            let pinned = override?.drillInches
            guard let published = publishedDrills[definition.id] else { continue }
            guard let row = make(
                id: definition.id,
                series: definition.series,
                style: definition.style,
                designation: definition.designation,
                major: definition.major,
                pitch: definition.pitch,
                target: target,
                family: definition.family,
                pinned: pinned,
                note: override?.note ?? "",
                shipped: true,
                hidden: hidden.contains(definition.id),
                published: published
            ) else { continue }
            rows.append(row)
        }
        for custom in state.customRows {
            guard let row = make(
                id: custom.id,
                series: custom.series,
                style: custom.style,
                designation: custom.designation,
                major: custom.majorInches,
                pitch: custom.pitchInches,
                target: custom.targetPercent,
                family: custom.family,
                pinned: custom.drillInches,
                note: custom.note,
                shipped: false,
                hidden: custom.isHidden
            ) else { continue }
            rows.append(row)
        }
        return rows
    }

    public static func make(
        id: String,
        series: ThreadSeries,
        style: TapStyle,
        designation: String,
        major: Double,
        pitch: Double,
        target: Double,
        family: DrillFamily,
        pinned: Double?,
        note: String,
        shipped: Bool,
        hidden: Bool,
        published: StandardDrill? = nil
    ) -> TapChartRow? {
        guard let calculated = ShopMath.drillDiameter(major: major, pitch: pitch, percent: target, style: style) else {
            return nil
        }
        let drill: StandardDrill
        let pinnedDrill: Bool
        if let pinned {
            drill = StandardDrill(name: DrillCatalog.label(forInches: pinned, family: family), inches: pinned)
            pinnedDrill = true
        } else if let published {
            drill = published
            pinnedDrill = false
        } else {
            drill = DrillCatalog.nearest(toInches: calculated, family: family)
            pinnedDrill = false
        }
        let actual = ShopMath.percentOfThread(major: major, pitch: pitch, drill: drill.inches, style: style) ?? 0
        return TapChartRow(
            id: id,
            series: series,
            style: style,
            designation: designation,
            majorInches: major,
            pitchInches: pitch,
            targetPercent: target,
            calculatedHoleInches: calculated,
            drill: drill,
            actualPercent: actual,
            isShipped: shipped,
            isHidden: hidden,
            note: note,
            drillPinned: pinnedDrill,
            family: family
        )
    }

    struct Definition {
        var id: String
        var series: ThreadSeries
        var style: TapStyle
        var designation: String
        var major: Double
        var pitch: Double
        var target: Double
        var family: DrillFamily
    }

    static let definitions: [Definition] = inchDefinitions() + metricDefinitions()

    static func inchDefinitions() -> [Definition] {
        let unc: [(String, Double, Int)] = [
            ("#2", 0.086, 56), ("#3", 0.099, 48), ("#4", 0.112, 40), ("#5", 0.125, 40),
            ("#6", 0.138, 32), ("#8", 0.164, 32), ("#10", 0.190, 24), ("#12", 0.216, 24),
            ("1/4", 0.250, 20), ("5/16", 0.3125, 18), ("3/8", 0.375, 16), ("7/16", 0.4375, 14),
            ("1/2", 0.500, 13), ("9/16", 0.5625, 12), ("5/8", 0.625, 11), ("3/4", 0.750, 10),
            ("7/8", 0.875, 9), ("1", 1.000, 8),
        ]
        let unf: [(String, Double, Int)] = [
            ("#2", 0.086, 64), ("#3", 0.099, 56), ("#4", 0.112, 48), ("#5", 0.125, 44),
            ("#6", 0.138, 40), ("#8", 0.164, 36), ("#10", 0.190, 32), ("#12", 0.216, 28),
            ("1/4", 0.250, 28), ("5/16", 0.3125, 24), ("3/8", 0.375, 24), ("7/16", 0.4375, 20),
            ("1/2", 0.500, 20), ("9/16", 0.5625, 18), ("5/8", 0.625, 18), ("3/4", 0.750, 16),
            ("7/8", 0.875, 14), ("1", 1.000, 12),
        ]
        return expandInch("unc", .unc, "UNC", unc) + expandInch("unf", .unf, "UNF", unf)
    }

    static func expandInch(
        _ key: String,
        _ series: ThreadSeries,
        _ label: String,
        _ threads: [(String, Double, Int)]
    ) -> [Definition] {
        var out: [Definition] = []
        for (size, major, tpi) in threads {
            let pitch = 1.0 / Double(tpi)
            let token = size.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: "/", with: "_")
            let designation = "\(size)-\(tpi) \(label)"
            for style in [TapStyle.cut, TapStyle.form] {
                let target = style == .form ? formTargetPercent : cutTargetPercent
                out.append(Definition(
                    id: "\(key)-\(style.rawValue)-\(token)-\(tpi)",
                    series: series,
                    style: style,
                    designation: designation,
                    major: major,
                    pitch: pitch,
                    target: target,
                    family: .inch
                ))
            }
        }
        return out
    }

    static func metricDefinitions() -> [Definition] {
        let coarse: [(Double, Double)] = [
            (2, 0.4), (2.5, 0.45), (3, 0.5), (3.5, 0.6), (4, 0.7), (5, 0.8), (6, 1),
            (8, 1.25), (10, 1.5), (12, 1.75), (14, 2), (16, 2), (18, 2.5), (20, 2.5),
            (22, 2.5), (24, 3),
        ]
        let fine: [(Double, Double)] = [
            (6, 0.75), (8, 1), (10, 1.25), (10, 1), (12, 1.5), (12, 1.25), (14, 1.5),
            (16, 1.5), (18, 1.5), (20, 1.5), (22, 1.5), (24, 2),
        ]
        return expandMetric("mc", .metricCoarse, coarse) + expandMetric("mf", .metricFine, fine)
    }

    static func expandMetric(_ key: String, _ series: ThreadSeries, _ threads: [(Double, Double)]) -> [Definition] {
        var out: [Definition] = []
        for (majorMM, pitchMM) in threads {
            let majorToken = ShopFormat.trimmed(majorMM, maxDigits: 4, minDigits: 0)
            let pitchToken = ShopFormat.trimmed(pitchMM, maxDigits: 4, minDigits: 0)
            let designation = "M\(majorToken) × \(pitchToken)"
            let major = majorMM / ShopMath.millimetersPerInch
            let pitch = pitchMM / ShopMath.millimetersPerInch
            for style in [TapStyle.cut, TapStyle.form] {
                let target = style == .form ? formTargetPercent : cutTargetPercent
                out.append(Definition(
                    id: "\(key)-\(style.rawValue)-M\(majorToken)x\(pitchToken)",
                    series: series,
                    style: style,
                    designation: designation,
                    major: major,
                    pitch: pitch,
                    target: target,
                    family: .metric
                ))
            }
        }
        return out
    }
}
