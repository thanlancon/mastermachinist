import Foundation

/// The kinds of stock drill in the drill size chart.
public enum DrillSeries: String, CaseIterable, Sendable, Identifiable {
    case number
    case letter
    case fraction
    case metric

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .number: return "Number"
        case .letter: return "Letter"
        case .fraction: return "Fraction"
        case .metric: return "Metric"
        }
    }
}

/// One row of the drill size chart: a stock drill and its size in inches and millimetres.
public struct DrillSize: Equatable, Sendable, Identifiable {
    public var series: DrillSeries
    public var name: String
    public var inches: Double

    public init(series: DrillSeries, name: String, inches: Double) {
        self.series = series
        self.name = name
        self.inches = inches
    }

    public var id: String { "\(series.rawValue)-\(name)" }
    public var millimeters: Double { UnitConversion.millimeters(inches: inches) }
}

/// Reference chart of number, letter, fractional, and metric drills.
/// Uses the same sizes the tap drill chart picks from.
public enum DrillSizeChart {
    /// Metric drills in 0.1 mm steps from 0.3 mm to 13 mm, then 0.5 mm steps to 25 mm.
    static let metricMillimeters: [Double] = {
        var out: [Double] = (3...130).map { Double($0) / 10 }
        out += stride(from: 13.5, through: 25.0, by: 0.5).map { $0 }
        return out
    }()

    /// Inch drills (number #80–#1, letter A–Z, fractions 1/64–1 1/2), smallest first.
    public static let inchRows: [DrillSize] = {
        var rows: [DrillSize] = []
        for (number, inches) in DrillCatalog.numberDrills {
            rows.append(DrillSize(series: .number, name: "#\(number)", inches: inches))
        }
        for (letter, inches) in DrillCatalog.letterDrills {
            rows.append(DrillSize(series: .letter, name: letter, inches: inches))
        }
        for n in 1...96 {
            if let name = DrillCatalog.fractionName(sixtyFourths: n) {
                rows.append(DrillSize(series: .fraction, name: name, inches: Double(n) / 64))
            }
        }
        return sorted(rows)
    }()

    public static let metricRows: [DrillSize] = metricMillimeters.map { mm in
        DrillSize(
            series: .metric,
            name: ShopFormat.trimmed(mm, maxDigits: 1, minDigits: 1) + " mm",
            inches: UnitConversion.inches(millimeters: mm)
        )
    }

    /// All rows in the given series, smallest first. An empty set means every inch series.
    public static func rows(_ series: Set<DrillSeries>) -> [DrillSize] {
        if series == [.metric] { return metricRows }
        let wanted = series.isEmpty ? Set([DrillSeries.number, .letter, .fraction]) : series
        var rows = inchRows.filter { wanted.contains($0.series) }
        if wanted.contains(.metric) {
            rows = sorted(rows + metricRows)
        }
        return rows
    }

    /// Filters rows by drill name ("#7", "7", "F", "1/4") or by a decimal size.
    /// A decimal matches drills within 0.0055 in (inches) or 0.15 mm (when `metric` is true).
    public static func search(_ rows: [DrillSize], query: String, metric: Bool = false) -> [DrillSize] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return rows }
        let isMM = needle.hasSuffix("mm")
        let bare = (isMM ? String(needle.dropLast(2)) : needle)
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        if bare.contains(".") || isMM, let value = Double(bare), value > 0 {
            let useMetric = metric || isMM || value >= 2
            let target = useMetric ? UnitConversion.inches(millimeters: value) : value
            let tolerance = useMetric ? UnitConversion.inches(millimeters: 0.15) : 0.0055
            return rows.filter { abs($0.inches - target) <= tolerance + 1e-9 }
        }
        let plain = needle.replacingOccurrences(of: "#", with: "")
        return rows.filter { row in
            let name = row.name.lowercased()
            if name == needle { return true }
            if row.series == .number, name.dropFirst() == plain { return true }
            if row.series == .metric, name.hasPrefix(plain) { return true }
            return row.series == .fraction && needle.contains("/") && name.hasPrefix(needle)
        }
    }

    static func sorted(_ rows: [DrillSize]) -> [DrillSize] {
        rows.sorted { lhs, rhs in
            if abs(lhs.inches - rhs.inches) > 1e-9 { return lhs.inches < rhs.inches }
            return order(lhs.series) < order(rhs.series)
        }
    }

    private static func order(_ series: DrillSeries) -> Int {
        switch series {
        case .fraction: return 0
        case .letter: return 1
        case .number: return 2
        case .metric: return 3
        }
    }
}

/// Common end mill diameters for the choose-from-list picker.
public enum EndMillSizes {
    public static let inchSixtyFourths = [2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 80, 96]
    public static let metricMillimeters: [Double] = [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20, 25]

    public static let inch: [DrillSize] = inchSixtyFourths.compactMap { n in
        DrillCatalog.fractionName(sixtyFourths: n).map { DrillSize(series: .fraction, name: "\($0) in", inches: Double(n) / 64) }
    }

    public static let metric: [DrillSize] = metricMillimeters.map { mm in
        DrillSize(
            series: .metric,
            name: ShopFormat.trimmed(mm, maxDigits: 1, minDigits: 0) + " mm",
            inches: UnitConversion.inches(millimeters: mm)
        )
    }
}
