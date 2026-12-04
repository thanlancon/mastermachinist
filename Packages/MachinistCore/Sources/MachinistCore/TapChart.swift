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

    public static func resolve(_ state: ChartSnapshot) -> [TapChartRow] {
        let overrides = Dictionary(state.overrides.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        let hidden = Set(state.hiddenIDs)
        var rows: [TapChartRow] = []
        for definition in definitions {
            let override = overrides[definition.id]
            let target = override?.targetPercent ?? definition.target
            let pinned = override?.drillInches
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
                hidden: hidden.contains(definition.id)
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
        hidden: Bool
    ) -> TapChartRow? {
        guard let calculated = ShopMath.drillDiameter(major: major, pitch: pitch, percent: target, style: style) else {
            return nil
        }
        let drill: StandardDrill
        let pinnedDrill: Bool
        if let pinned {
            drill = StandardDrill(name: DrillCatalog.label(forInches: pinned, family: family), inches: pinned)
            pinnedDrill = true
        } else if shipped, let published = publishedDrill(id: id) {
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


    /// Published drill diameters in millimetres, keyed by shipped row id.
    /// Cut rows are the single drill OSG Europe prints. Form rows are the
    /// midpoint of OSG's 6HX window, or the 65% formula hole when neither
    /// OSG nor Tapmatic prints that size. See CHART_SOURCES.md.
    static let publishedDrillMillimeters: [String: Double] = [
        "unc-cut-2-56": 1.85,
        "unc-form-2-56": 1.98,
        "unc-cut-3-48": 2.0,
        "unc-form-3-48": 2.28,
        "unc-cut-4-40": 2.35,
        "unc-form-4-40": 2.56,
        "unc-cut-5-40": 2.65,
        "unc-form-5-40": 2.9,
        "unc-cut-6-32": 2.7,
        "unc-form-6-32": 3.13,
        "unc-cut-8-32": 3.5,
        "unc-form-8-32": 3.8,
        "unc-cut-10-24": 3.8,
        "unc-form-10-24": 4.31,
        "unc-cut-12-24": 4.5,
        "unc-form-12-24": 5.02,
        "unc-cut-1_4-20": 5.1,
        "unc-form-1_4-20": 5.71,
        "unc-cut-5_16-18": 6.5,
        "unc-form-5_16-18": 7.24,
        "unc-cut-3_8-16": 7.9,
        "unc-form-3_8-16": 8.72,
        "unc-cut-7_16-14": 9.3,
        "unc-form-7_16-14": 10.2,
        "unc-cut-1_2-13": 10.7,
        "unc-form-1_2-13": 11.7,
        "unc-cut-9_16-12": 12.3,
        "unc-form-9_16-12": 13.21,
        "unc-cut-5_8-11": 13.5,
        "unc-form-5_8-11": 14.69,
        "unc-cut-3_4-10": 16.5,
        "unc-form-3_4-10": 17.73,
        "unc-cut-7_8-9": 19.3,
        "unc-form-7_8-9": 20.75,
        "unc-cut-1-8": 22.25,
        "unc-form-1-8": 23.74,
        "unf-cut-2-64": 1.85,
        "unf-form-2-64": 2.01,
        "unf-cut-3-56": 2.15,
        "unf-form-3-56": 2.31,
        "unf-cut-4-48": 2.4,
        "unf-form-4-48": 2.61,
        "unf-cut-5-44": 2.7,
        "unf-form-5-44": 2.92,
        "unf-cut-6-40": 2.95,
        "unf-form-6-40": 3.23,
        "unf-cut-8-36": 3.5,
        "unf-form-8-36": 3.85,
        "unf-cut-10-32": 4.1,
        "unf-form-10-32": 4.44,
        "unf-cut-12-28": 4.6,
        "unf-form-12-28": 5.09,
        "unf-cut-1_4-28": 5.5,
        "unf-form-1_4-28": 5.91,
        "unf-cut-5_16-24": 6.9,
        "unf-form-5_16-24": 7.43,
        "unf-cut-3_8-24": 8.5,
        "unf-form-3_8-24": 9.02,
        "unf-cut-7_16-20": 9.9,
        "unf-form-7_16-20": 10.5,
        "unf-cut-1_2-20": 11.5,
        "unf-form-1_2-20": 12.09,
        "unf-cut-9_16-18": 12.9,
        "unf-form-9_16-18": 13.6,
        "unf-cut-5_8-18": 14.5,
        "unf-form-5_8-18": 15.19,
        "unf-cut-3_4-16": 17.5,
        "unf-form-3_4-16": 18.26,
        "unf-cut-7_8-14": 20.4,
        "unf-form-7_8-14": 21.33,
        "unf-cut-1-12": 23.25,
        "unf-form-1-12": 24.32,
        "mc-cut-M2x0.4": 1.6,
        "mc-form-M2x0.4": 1.83,
        "mc-cut-M2.5x0.45": 2.05,
        "mc-form-M2.5x0.45": 2.33,
        "mc-cut-M3x0.5": 2.5,
        "mc-form-M3x0.5": 2.79,
        "mc-cut-M3.5x0.6": 2.9,
        "mc-form-M3.5x0.6": 3.25,
        "mc-cut-M4x0.7": 3.3,
        "mc-form-M4x0.7": 3.69,
        "mc-cut-M5x0.8": 4.2,
        "mc-form-M5x0.8": 4.65,
        "mc-cut-M6x1": 5.0,
        "mc-form-M6x1": 5.55,
        "mc-cut-M8x1.25": 6.8,
        "mc-form-M8x1.25": 7.41,
        "mc-cut-M10x1.5": 8.5,
        "mc-form-M10x1.5": 9.29,
        "mc-cut-M12x1.75": 10.2,
        "mc-form-M12x1.75": 11.15,
        "mc-cut-M14x2": 12.0,
        "mc-form-M14x2": 13.02,
        "mc-cut-M16x2": 14.0,
        "mc-form-M16x2": 15.02,
        "mc-cut-M18x2.5": 15.5,
        "mc-form-M18x2.5": 16.74,
        "mc-cut-M20x2.5": 17.5,
        "mc-form-M20x2.5": 18.74,
        "mc-cut-M22x2.5": 19.5,
        "mc-form-M22x2.5": 20.74,
        "mc-cut-M24x3": 21.0,
        "mc-form-M24x3": 22.48,
        "mf-cut-M6x0.75": 5.25,
        "mf-form-M6x0.75": 5.68,
        "mf-cut-M8x1": 7.0,
        "mf-form-M8x1": 7.55,
        "mf-cut-M10x1.25": 8.75,
        "mf-form-M10x1.25": 9.41,
        "mf-cut-M10x1": 9.0,
        "mf-form-M10x1": 9.55,
        "mf-cut-M12x1.5": 10.5,
        "mf-form-M12x1.5": 11.3,
        "mf-cut-M12x1.25": 10.75,
        "mf-form-M12x1.25": 11.43,
        "mf-cut-M14x1.5": 12.5,
        "mf-form-M14x1.5": 13.3,
        "mf-cut-M16x1.5": 14.5,
        "mf-form-M16x1.5": 15.3,
        "mf-cut-M18x1.5": 16.5,
        "mf-form-M18x1.5": 17.3,
        "mf-cut-M20x1.5": 18.5,
        "mf-form-M20x1.5": 19.3,
        "mf-cut-M22x1.5": 20.5,
        "mf-form-M22x1.5": 21.3,
        "mf-cut-M24x2": 22.0,
        "mf-form-M24x2": 23.12,
    ]

    static func publishedDrill(id: String) -> StandardDrill? {
        guard let millimeters = publishedDrillMillimeters[id] else { return nil }
        let name = ShopFormat.trimmed(millimeters, maxDigits: 2, minDigits: 0) + " mm"
        let inches = millimeters / ShopMath.millimetersPerInch
        return StandardDrill(name: name, inches: inches)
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
