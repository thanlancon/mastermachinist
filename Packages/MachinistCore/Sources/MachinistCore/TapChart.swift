import Foundation

/// Thread types. A tap in the Library can have one of these, or none ("Other").
public enum ThreadSeries: String, Codable, Sendable, CaseIterable {
    case unc
    case unf
    case metricCoarse
    case metricFine

    public var title: String {
        switch self {
        case .unc: return "UNC"
        case .unf: return "UNF"
        case .metricCoarse: return "Metric coarse"
        case .metricFine: return "Metric fine"
        }
    }

    public var family: DrillFamily {
        switch self {
        case .unc, .unf: return .inch
        case .metricCoarse, .metricFine: return .metric
        }
    }

    /// Thread types that match a unit: UNC and UNF for inch, coarse and fine for metric.
    public static func choices(for unit: UnitSystem) -> [ThreadSeries] {
        unit == .metric ? [.metricCoarse, .metricFine] : [.unc, .unf]
    }
}

/// What kind of tap a Library tap is.
public enum TapType: String, Codable, Sendable, CaseIterable {
    case straight
    case threadMill

    public var title: String {
        switch self {
        case .straight: return "Straight Tap"
        case .threadMill: return "Thread Milling Tap"
        }
    }
}

/// One tap drill and the thread percent it gives.
public struct TapDrillChoice: Equatable, Sendable {
    public var drill: StandardDrill
    public var percent: Double
    public var family: DrillFamily

    public init(drill: StandardDrill, percent: Double, family: DrillFamily) {
        self.drill = drill
        self.percent = percent
        self.family = family
    }
}

/// The inch drill and the millimetre drill nearest the hole for a thread percent.
public struct TapDrillPair: Equatable, Sendable {
    public var inch: TapDrillChoice
    public var metric: TapDrillChoice

    public init(inch: TapDrillChoice, metric: TapDrillChoice) {
        self.inch = inch
        self.metric = metric
    }

    /// Inch first, then millimetre: the order every screen shows them in.
    public var both: [TapDrillChoice] { [inch, metric] }
}

/// How a thread reads everywhere: the size, then UNC or UNF ("1/4-20 UNC").
/// Metric sizes already say what they are ("M8 × 1.25").
public enum ThreadName {
    public static func display(size: String, series: ThreadSeries?) -> String {
        let trimmed = size.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let series, series == .unc || series == .unf, !trimmed.isEmpty else { return trimmed }
        if trimmed.uppercased().hasSuffix(" " + series.title) { return trimmed }
        return trimmed + " " + series.title
    }

    /// Splits "1/4-20 UNC" into "1/4-20" and UNC. Text with no UNC or UNF ending is all size.
    public static func split(_ text: String) -> (size: String, series: ThreadSeries?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for series in [ThreadSeries.unc, .unf] {
            let suffix = " " + series.title
            if trimmed.uppercased().hasSuffix(suffix) {
                return (String(trimmed.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces), series)
            }
        }
        return (trimmed, nil)
    }
}

/// One row of the standard tap drill chart: a cut tap at 75% thread and its stock drill.
/// The chart is read-only reference data.
public struct TapChartRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var series: ThreadSeries
    /// The size without the series: "1/4-20" or "M8 × 1.25".
    public var size: String
    /// The size with the series: "1/4-20 UNC" or "M8 × 1.25".
    public var designation: String
    public var majorInches: Double
    public var pitchInches: Double
    /// The 75% hole.
    public var calculatedHoleInches: Double
    public var drill: StandardDrill
    /// The thread percent `drill` gives.
    public var actualPercent: Double
    public var family: DrillFamily
    /// The nearest inch drill and the nearest millimetre drill for 75% thread, each with its own percent.
    /// The one in the thread's own family is `drill`.
    public var drills: TapDrillPair

    public init(
        id: String,
        series: ThreadSeries,
        size: String,
        designation: String,
        majorInches: Double,
        pitchInches: Double,
        calculatedHoleInches: Double,
        drill: StandardDrill,
        actualPercent: Double,
        family: DrillFamily,
        drills: TapDrillPair
    ) {
        self.id = id
        self.series = series
        self.size = size
        self.designation = designation
        self.majorInches = majorInches
        self.pitchInches = pitchInches
        self.calculatedHoleInches = calculatedHoleInches
        self.drill = drill
        self.actualPercent = actualPercent
        self.family = family
        self.drills = drills
    }

    public var unit: UnitSystem { family == .metric ? .metric : .inch }
}

public enum TapChart {
    public static let revision = 2
    public static let cutTargetPercent = 75.0

    /// Every chart row, built once from the definitions and the published drills.
    public static let rows: [TapChartRow] = TapChart.definitions.compactMap { definition in
        guard let drill = TapChart.publishedDrills[definition.id],
              let hole = ShopMath.drillDiameter(major: definition.major, pitch: definition.pitch, percent: TapChart.cutTargetPercent)
        else { return nil }
        let actual = ShopMath.percentOfThread(major: definition.major, pitch: definition.pitch, drill: drill.inches) ?? 0
        let own = TapDrillChoice(drill: drill, percent: actual, family: definition.family)
        let otherFamily: DrillFamily = definition.family == .inch ? .metric : .inch
        guard let found = TapChart.tapDrill(majorInches: definition.major, pitchInches: definition.pitch, percent: TapChart.cutTargetPercent, family: otherFamily) else { return nil }
        let other = TapDrillChoice(drill: found.drill, percent: found.percent, family: otherFamily)
        return TapChartRow(
            id: definition.id,
            series: definition.series,
            size: definition.size,
            designation: definition.designation,
            majorInches: definition.major,
            pitchInches: definition.pitch,
            calculatedHoleInches: hole,
            drill: drill,
            actualPercent: actual,
            family: definition.family,
            drills: definition.family == .inch ? TapDrillPair(inch: own, metric: other) : TapDrillPair(inch: other, metric: own)
        )
    }

    /// Same as `rows`.
    public static func shippedRows() -> [TapChartRow] { rows }

    public static func publishedDrill(id: String) -> StandardDrill? {
        publishedDrills[id]
    }

    /// The stock drill nearest the hole for `percent` thread, and the percent that drill gives.
    /// Inch threads use US number, letter, and fraction drills. Metric threads use millimetre drills.
    public static func tapDrill(
        majorInches: Double,
        pitchInches: Double,
        percent: Double,
        family: DrillFamily
    ) -> (drill: StandardDrill, percent: Double)? {
        guard majorInches > 0, pitchInches > 0, percent > 0,
              let hole = ShopMath.drillDiameter(major: majorInches, pitch: pitchInches, percent: percent),
              hole > 0 else { return nil }
        let drill = DrillCatalog.nearest(toInches: hole, family: family)
        let actual = ShopMath.percentOfThread(major: majorInches, pitch: pitchInches, drill: drill.inches) ?? percent
        return (drill, actual)
    }

    /// The nearest inch drill and the nearest millimetre drill for `percent` thread, each with
    /// the percent it gives. Nil when the major, pitch, or percent is missing.
    public static func tapDrills(majorInches: Double, pitchInches: Double, percent: Double) -> TapDrillPair? {
        guard let inch = tapDrill(majorInches: majorInches, pitchInches: pitchInches, percent: percent, family: .inch),
              let metric = tapDrill(majorInches: majorInches, pitchInches: pitchInches, percent: percent, family: .metric)
        else { return nil }
        return TapDrillPair(
            inch: TapDrillChoice(drill: inch.drill, percent: inch.percent, family: .inch),
            metric: TapDrillChoice(drill: metric.drill, percent: metric.percent, family: .metric)
        )
    }

    /// A thread percent rounded to the one decimal place the screens show.
    public static func roundedPercent(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    /// The thread percent a drill gives, rounded to one decimal place. Used to carry an old saved drill over.
    public static func percent(forDrill drill: Double?, majorInches: Double, pitchInches: Double) -> Double? {
        guard let drill, drill > 0,
              let percent = ShopMath.percentOfThread(major: majorInches, pitch: pitchInches, drill: drill),
              percent > 0 else { return nil }
        return roundedPercent(percent)
    }

    struct Definition {
        var id: String
        var series: ThreadSeries
        var size: String
        var designation: String
        var major: Double
        var pitch: Double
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
            out.append(Definition(
                id: "\(key)-cut-\(token)-\(tpi)",
                series: series,
                size: "\(size)-\(tpi)",
                designation: "\(size)-\(tpi) \(label)",
                major: major,
                pitch: pitch,
                family: .inch
            ))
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
            out.append(Definition(
                id: "\(key)-cut-M\(majorToken)x\(pitchToken)",
                series: series,
                size: designation,
                designation: designation,
                major: major,
                pitch: pitch,
                family: .metric
            ))
        }
        return out
    }
}
