import Foundation

/// Shop formulas for MasterMachinist.
///
/// Cutting speed uses the exact quotient 12/π, not the shop rounding 3.82.
/// RPM is then rounded to the nearest whole number, and feed is calculated
/// from that whole RPM, because a machine runs at an integer spindle speed.
///
/// Cut tap drill:  major − (% × pitch / 76.98)
/// Form tap drill: major − (0.0068 × % × pitch)
/// Pitch and diameters are in the same unit. Stored lengths in this module
/// are inches unless a function says otherwise.
public enum ShopMath {
    public static let cutThreadDivisor = 76.98
    public static let formThreadFactor = 0.0068
    /// OSG prints 0.01299, which is 1.299/100 rounded. 1/76.98 differs in the 7th digit.
    public static let osgCutFactor = 0.01299
    public static let millimetersPerInch = 25.4
    public static let metersPerFoot = 0.3048

    public static func rpm(surfaceFeetPerMinute sfm: Double, diameterInches: Double) -> Double? {
        guard diameterInches > 0, sfm >= 0, sfm.isFinite, diameterInches.isFinite else { return nil }
        return sfm * 12 / (Double.pi * diameterInches)
    }

    public static func surfaceFeetPerMinute(rpm: Double, diameterInches: Double) -> Double? {
        guard diameterInches > 0, rpm >= 0, rpm.isFinite, diameterInches.isFinite else { return nil }
        return rpm * diameterInches * Double.pi / 12
    }

    public static func wholeRPM(_ exact: Double) -> Int? {
        guard exact.isFinite, exact >= 0 else { return nil }
        return Int(exact.rounded(.toNearestOrAwayFromZero))
    }

    public static func drillDiameter(
        major: Double,
        pitch: Double,
        percent: Double,
        style: TapStyle
    ) -> Double? {
        guard major.isFinite, pitch > 0, percent.isFinite else { return nil }
        switch style {
        case .cut:
            return major - (percent * pitch / cutThreadDivisor)
        case .form:
            return major - (formThreadFactor * percent * pitch)
        }
    }

    public static func percentOfThread(
        major: Double,
        pitch: Double,
        drill: Double,
        style: TapStyle
    ) -> Double? {
        guard major.isFinite, pitch > 0, drill.isFinite else { return nil }
        switch style {
        case .cut:
            return (major - drill) * cutThreadDivisor / pitch
        case .form:
            return (major - drill) / (formThreadFactor * pitch)
        }
    }

    public static func pitchInches(threadsPerInch tpi: Double) -> Double? {
        guard tpi > 0, tpi.isFinite else { return nil }
        return 1 / tpi
    }

    public static func threadsPerInch(pitchInches pitch: Double) -> Double? {
        guard pitch > 0, pitch.isFinite else { return nil }
        return 1 / pitch
    }

    /// OSG's printed cut-tap constant, for cross-checks. Not used to ship numbers.
    public static func osgCutDrill(major: Double, pitch: Double, percent: Double) -> Double? {
        guard major.isFinite, pitch > 0, percent.isFinite else { return nil }
        return major - osgCutFactor * percent * pitch
    }
}

public enum UnitConversion {
    public static func millimeters(inches: Double) -> Double {
        inches * ShopMath.millimetersPerInch
    }

    public static func inches(millimeters: Double) -> Double {
        millimeters / ShopMath.millimetersPerInch
    }

    public static func metersPerMinute(surfaceFeetPerMinute sfm: Double) -> Double {
        sfm * ShopMath.metersPerFoot
    }

    public static func surfaceFeetPerMinute(metersPerMinute smm: Double) -> Double {
        smm / ShopMath.metersPerFoot
    }

    public static func millimetersPerMinute(inchesPerMinute ipm: Double) -> Double {
        ipm * ShopMath.millimetersPerInch
    }

    public static func inchesPerMinute(millimetersPerMinute mm: Double) -> Double {
        mm / ShopMath.millimetersPerInch
    }
}

public enum UnitSystem: String, Codable, Sendable, CaseIterable {
    case inch
    case metric

    public var lengthUnit: String { self == .inch ? "in" : "mm" }
    public var surfaceUnit: String { self == .inch ? "ft/min" : "m/min" }
    public var feedUnit: String { self == .inch ? "in/min" : "mm/min" }
    public var chipUnit: String { self == .inch ? "in/tooth" : "mm/tooth" }
    public var revolutionUnit: String { self == .inch ? "in/rev" : "mm/rev" }
}

public enum ToolKind: String, Codable, Sendable, CaseIterable {
    case tap
    case drill
    case endMill

    public var title: String {
        switch self {
        case .tap: return "Tap"
        case .drill: return "Drill"
        case .endMill: return "End Mill"
        }
    }
}

public enum TapStyle: String, Codable, Sendable, CaseIterable {
    case cut
    case form

    public var title: String { self == .cut ? "Cut" : "Form" }
}

public struct DerivedCutting: Equatable, Sendable {
    public var rpmExact: Double?
    public var rpm: Int?
    public var inchesPerMinute: Double?
    public var inchesPerRevolution: Double?
    public var inchesPerTooth: Double?
    public var rigidTapInchesPerMinute: Double?

    public var metersPerMinute: Double?
    public var millimetersPerMinute: Double?
    public var millimetersPerTooth: Double?
    public var millimetersPerRevolution: Double?
}

public enum CuttingEdit: Equatable, Sendable {
    /// Surface speed in the given unit (ft/min or m/min).
    case surfaceSpeed(Double, UnitSystem)
    case rpm(Double)
    /// Chip load. End mills are per tooth. Drills are per revolution.
    case chip(Double, UnitSystem)
    /// Linear feed (in/min or mm/min).
    case feed(Double, UnitSystem)
}

public struct CuttingInputs: Equatable, Sendable {
    public var surfaceFeetPerMinute: Double
    public var chipInches: Double

    public init(surfaceFeetPerMinute: Double, chipInches: Double) {
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chipInches = chipInches
    }
}

public enum CuttingMath {
    public static func derive(
        kind: ToolKind,
        diameterInches: Double,
        flutes: Int,
        pitchInches: Double,
        inputs: CuttingInputs
    ) -> DerivedCutting {
        var result = DerivedCutting()
        let sfm = inputs.surfaceFeetPerMinute
        if let exact = ShopMath.rpm(surfaceFeetPerMinute: sfm, diameterInches: diameterInches) {
            result.rpmExact = exact
            result.rpm = ShopMath.wholeRPM(exact)
        }
        result.metersPerMinute = UnitConversion.metersPerMinute(surfaceFeetPerMinute: max(sfm, 0))
        guard let rpm = result.rpm else { return result }
        let chip = inputs.chipInches
        switch kind {
        case .endMill:
            guard flutes > 0, chip >= 0, chip.isFinite else { return result }
            let ipm = Double(rpm) * Double(flutes) * chip
            result.inchesPerMinute = ipm
            result.inchesPerTooth = chip
            result.inchesPerRevolution = chip * Double(flutes)
        case .drill:
            guard chip >= 0, chip.isFinite else { return result }
            result.inchesPerRevolution = chip
            result.inchesPerMinute = Double(rpm) * chip
        case .tap:
            guard pitchInches > 0 else { return result }
            result.rigidTapInchesPerMinute = Double(rpm) * pitchInches
            result.inchesPerMinute = result.rigidTapInchesPerMinute
            result.inchesPerRevolution = pitchInches
        }
        if let ipm = result.inchesPerMinute {
            result.millimetersPerMinute = UnitConversion.millimetersPerMinute(inchesPerMinute: ipm)
        }
        if let ipt = result.inchesPerTooth {
            result.millimetersPerTooth = UnitConversion.millimeters(inches: ipt)
        }
        if let ipr = result.inchesPerRevolution {
            result.millimetersPerRevolution = UnitConversion.millimeters(inches: ipr)
        }
        return result
    }

    public static func apply(
        _ edit: CuttingEdit,
        kind: ToolKind,
        diameterInches: Double,
        flutes: Int,
        pitchInches: Double,
        current: CuttingInputs
    ) -> CuttingInputs {
        switch edit {
        case .surfaceSpeed(let value, let unit):
            guard value >= 0, value.isFinite else { return current }
            let sfm = unit == .metric
                ? UnitConversion.surfaceFeetPerMinute(metersPerMinute: value)
                : value
            return CuttingInputs(surfaceFeetPerMinute: sfm, chipInches: current.chipInches)
        case .rpm(let value):
            guard let sfm = ShopMath.surfaceFeetPerMinute(rpm: value, diameterInches: diameterInches) else {
                return current
            }
            return CuttingInputs(surfaceFeetPerMinute: sfm, chipInches: current.chipInches)
        case .chip(let value, let unit):
            guard value >= 0, value.isFinite else { return current }
            let inches = unit == .metric ? UnitConversion.inches(millimeters: value) : value
            return CuttingInputs(surfaceFeetPerMinute: current.surfaceFeetPerMinute, chipInches: inches)
        case .feed(let value, let unit):
            guard value >= 0, value.isFinite else { return current }
            let ipm = unit == .metric ? UnitConversion.inchesPerMinute(millimetersPerMinute: value) : value
            if kind == .tap {
                guard pitchInches > 0 else { return current }
                let rpm = ipm / pitchInches
                guard let sfm = ShopMath.surfaceFeetPerMinute(rpm: rpm, diameterInches: diameterInches) else {
                    return current
                }
                return CuttingInputs(surfaceFeetPerMinute: sfm, chipInches: current.chipInches)
            }
            let derived = derive(
                kind: kind,
                diameterInches: diameterInches,
                flutes: flutes,
                pitchInches: pitchInches,
                inputs: current
            )
            guard let rpm = derived.rpm, rpm > 0 else { return current }
            switch kind {
            case .endMill:
                guard flutes > 0 else { return current }
                let ipt = ipm / (Double(rpm) * Double(flutes))
                return CuttingInputs(surfaceFeetPerMinute: current.surfaceFeetPerMinute, chipInches: ipt)
            case .drill:
                let ipr = ipm / Double(rpm)
                return CuttingInputs(surfaceFeetPerMinute: current.surfaceFeetPerMinute, chipInches: ipr)
            case .tap:
                return current
            }
        }
    }
}

public enum NumberEntry {
    /// The number to store after `text` replaces the string the field was showing.
    /// Nil keeps the stored value: focus and blur assign that same string, and a malformed
    /// entry is not a number.
    public static func editedValue(text: String, displayed: String, locale: Locale = .current) -> Double? {
        guard text != displayed else { return nil }
        return ShopFormat.parseDecimal(text, locale: locale)
    }
}

public enum ShopFormat {
    /// `locale` chooses the decimal mark. In `de_DE`, `1,250` is 1.25. In `en_US`, it is 1,250.
    /// A lone comma in a dot-decimal locale, or a lone dot in a comma-decimal locale, is read as a
    /// decimal when a leading zero or a non-group length would make the thousands reading nonsense.
    /// `0,125` in `en_US` is 0.125. A 3-digit group after a non-zero whole number stays grouping.
    /// Any other grouping must be thousands groups of exactly 3 digits. `1,2,3` and `1,25.5` are rejected.
    public static func parseDecimal(_ text: String, locale: Locale = .current) -> Double? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        raw = raw.replacingOccurrences(of: " ", with: "")
        raw = raw.replacingOccurrences(of: "\u{00a0}", with: "")
        raw = raw.replacingOccurrences(of: "\u{202f}", with: "")
        let decimal = locale.decimalSeparator.flatMap { $0.isEmpty ? nil : $0 } ?? "."
        let grouping = locale.groupingSeparator ?? ""
        if let alternate = alternateDecimal(raw, decimal: decimal) {
            return alternate
        }
        let group = grouping.isEmpty || grouping == decimal ? "" : grouping
        return groupedDecimal(raw, decimal: decimal, grouping: group)
    }

    /// Thousands groups are an optional 1–3 digit head and then groups of exactly 3. Anything else is nil.
    private static func groupedDecimal(_ raw: String, decimal: String, grouping: String) -> Double? {
        let pieces = decimal.isEmpty ? [raw] : raw.components(separatedBy: decimal)
        guard pieces.count <= 2 else { return nil }
        var whole = pieces[0]
        let fraction = pieces.count == 2 ? pieces[1] : ""
        guard fraction.allSatisfy(\.isNumber) else { return nil }
        if !grouping.isEmpty, fraction.contains(grouping) { return nil }
        var negative = false
        if whole.hasPrefix("-") {
            negative = true
            whole.removeFirst()
        } else if whole.hasPrefix("+") {
            whole.removeFirst()
        }
        if whole.isEmpty, fraction.isEmpty { return nil }
        let digits: String
        if grouping.isEmpty || !whole.contains(grouping) {
            guard whole.isEmpty || whole.allSatisfy(\.isNumber) else { return nil }
            digits = whole.isEmpty ? "0" : whole
        } else {
            let groups = whole.components(separatedBy: grouping)
            guard let first = groups.first, (1...3).contains(first.count), first.allSatisfy(\.isNumber) else { return nil }
            for group in groups.dropFirst() {
                guard group.count == 3, group.allSatisfy(\.isNumber) else { return nil }
            }
            digits = groups.joined()
        }
        let number = (negative ? "-" : "") + digits + (fraction.isEmpty ? "" : "." + fraction)
        return Double(number)
    }

    /// The other separator is a decimal mark when it is not a normal thousands group.
    private static func alternateDecimal(_ raw: String, decimal: String) -> Double? {
        let other: Character = decimal == "," ? "." : ","
        guard raw.contains(other), !raw.contains(decimal) else { return nil }
        let parts = raw.split(separator: other, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let whole = String(parts[0])
        let fraction = String(parts[1])
        guard (1...4).contains(fraction.count), fraction.allSatisfy(\.isNumber) else { return nil }
        let negative = whole.hasPrefix("-")
        let digits = negative ? String(whole.dropFirst()) : whole
        guard digits.isEmpty || digits.allSatisfy(\.isNumber) else { return nil }
        let leadingZero = digits.isEmpty || digits.allSatisfy { $0 == "0" }
        if fraction.count == 3, !leadingZero { return nil }
        let wholeDigits = digits.isEmpty ? "0" : digits
        return Double((negative ? "-" : "") + wholeDigits + "." + fraction)
    }

    public static func fixed(_ value: Double, fractionDigits: Int) -> String {
        guard value.isFinite else { return "—" }
        let digits = max(0, fractionDigits)
        let negative = value < 0
        let factor = pow(10.0, Double(digits))
        let scaled = (abs(value) * factor + 1e-9).rounded(.toNearestOrAwayFromZero)
        let wholeScaled = Int(scaled.rounded(.toNearestOrAwayFromZero))
        let sign = negative ? "-" : ""
        if digits == 0 {
            return sign + String(wholeScaled)
        }
        let denom = Int(factor.rounded(.toNearestOrAwayFromZero))
        let whole = wholeScaled / denom
        let frac = wholeScaled % denom
        var fracText = String(frac)
        while fracText.count < digits {
            fracText = "0" + fracText
        }
        return applyingDecimalSeparator(sign + String(whole) + "." + fracText, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Same digits as `fixed`, with `locale`'s decimal separator.
    public static func fixed(_ value: Double, fractionDigits: Int, locale: Locale) -> String {
        let text = fixed(value, fractionDigits: fractionDigits)
        return applyingDecimalSeparator(text, locale: locale)
    }

    /// Up to `maxDigits` fraction digits, keeping at least `minDigits`.
    public static func trimmed(_ value: Double, maxDigits: Int, minDigits: Int) -> String {
        trimmed(value, maxDigits: maxDigits, minDigits: minDigits, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Up to `maxDigits` fraction digits, using `locale`'s decimal separator.
    public static func trimmed(_ value: Double, maxDigits: Int, minDigits: Int, locale: Locale) -> String {
        let text = fixed(value, fractionDigits: maxDigits)
        guard text.contains("."), maxDigits > minDigits else {
            return applyingDecimalSeparator(text, locale: locale)
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return applyingDecimalSeparator(text, locale: locale) }
        var frac = String(parts[1])
        while frac.count > minDigits, frac.last == "0" {
            frac.removeLast()
        }
        let trimmed = frac.isEmpty ? String(parts[0]) : String(parts[0]) + "." + frac
        return applyingDecimalSeparator(trimmed, locale: locale)
    }

    private static func applyingDecimalSeparator(_ text: String, locale: Locale) -> String {
        let decimal = locale.decimalSeparator.flatMap { $0.isEmpty ? nil : $0 } ?? "."
        if decimal == "." { return text }
        return text.replacingOccurrences(of: ".", with: decimal)
    }

    public static func integerGrouped(_ value: Int, locale: Locale = Locale(identifier: "en_US")) -> String {
        let grouping = locale.groupingSeparator.flatMap { $0.isEmpty ? nil : $0 } ?? ","
        let negative = value < 0
        let digits = Array(String(abs(value)))
        var reversed: [String] = []
        for (index, character) in digits.reversed().enumerated() {
            if index > 0, index % 3 == 0 { reversed.append(grouping) }
            reversed.append(String(character))
        }
        return (negative ? "-" : "") + reversed.reversed().joined()
    }

    public static func rpm(_ value: Int?, locale: Locale = Locale(identifier: "en_US")) -> String {
        guard let value else { return "—" }
        return integerGrouped(value, locale: locale)
    }

    public static func surface(_ sfm: Double, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        switch unit {
        case .inch:
            return trimmed(sfm, maxDigits: 1, minDigits: 0, locale: locale)
        case .metric:
            return trimmed(UnitConversion.metersPerMinute(surfaceFeetPerMinute: sfm), maxDigits: 1, minDigits: 0, locale: locale)
        }
    }

    public static func chip(_ inches: Double, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        let value = unit == .metric ? UnitConversion.millimeters(inches: inches) : inches
        return fixed(value, fractionDigits: 4, locale: locale)
    }

    public static func feed(_ inchesPerMinute: Double?, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        guard let inchesPerMinute else { return "—" }
        let value = unit == .metric
            ? UnitConversion.millimetersPerMinute(inchesPerMinute: inchesPerMinute)
            : inchesPerMinute
        return fixed(value, fractionDigits: 2, locale: locale)
    }

    public static func length(_ inches: Double, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        switch unit {
        case .inch:
            return trimmed(inches, maxDigits: 4, minDigits: 3, locale: locale)
        case .metric:
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 1, locale: locale)
        }
    }

    public static func drillSize(_ inches: Double, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        switch unit {
        case .inch:
            return fixed(inches, fractionDigits: 4, locale: locale)
        case .metric:
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 1, locale: locale)
        }
    }

    public static func percent(_ value: Double?, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        guard let value, value.isFinite else { return "—" }
        return trimmed(value, maxDigits: 1, minDigits: 1, locale: locale) + "%"
    }

    public static func calculatedHole(_ inches: Double, metric: Bool, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        if metric {
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 3, locale: locale)
        }
        return fixed(inches, fractionDigits: 4, locale: locale)
    }
}

public enum ShopCopy {
    public static let disclaimer = "Speeds, feeds, and tap drill sizes are entered by you or calculated from what you entered. They are not recommendations."
    public static let chartNote = "The drill on each shipped row comes from the OSG and Tapmatic charts. Inch cut rows use the US number, letter, or fraction drill nearest OSG USA's 75% hole, checked against Tapmatic's US chart. Inch form rows use the US drill inside OSG USA's A-XPF List 26250 window (±0.0005 in), within 55–75%, closest to 65%. Otherwise a US drill within 55–75% closest to 65%. If no US drill leaves 55–75%, the nearest 0.1 mm stock drill of any series (fractional, number, letter, or 0.1 mm metric) to the recommended form hole. Actual percent is computed from that drill: hole = major − (% × pitch / 76.98) for a cut tap, and hole = major − (0.0068 × % × pitch) for a form tap. Where the charts disagree, the row uses OSG. These are hole sizes, not cutting speeds. Edit or hide a row, or add your own."
    public static let chartFootnote = "Cut taps. Inch rows use the US drill nearest OSG USA's 75% hole, checked against Tapmatic. Actual percent is for that drill. Edit or hide a row, or add your own."
    public static let chartFormFootnote = "Form taps use a larger pre-hole than cut taps. Inch rows use the US drill inside OSG USA's A-XPF List 26250 window (±0.0005 in), within 55–75%, closest to 65%. Otherwise a US drill within 55–75% closest to 65%. If no US drill leaves 55–75%, the nearest 0.1 mm stock drill of any series (fractional, number, letter, or 0.1 mm metric) to the recommended form hole. Actual percent is for that drill. Edit or hide a row, or add your own."
    public static let chartMetricNote = "The drill on each shipped row comes from the OSG and Tapmatic charts. Metric rows use the millimetre drill OSG prints. Actual percent is computed from that drill: hole = major − (% × pitch / 76.98) for a cut tap, and hole = major − (0.0068 × % × pitch) for a form tap. Where the charts disagree, the row uses OSG. A metric forming tap uses a 0.05 mm drill inside OSG's 6HX range, nearest the midpoint, because Tapmatic's chart does not list forming taps. M2×0.4 and M2.5×0.45 use the 0.01 mm midpoint (1.83 mm and 2.33 mm) because those windows have no 0.05 mm step. M24×2, which has no 6HX row, uses the 0.05 mm step nearest the 65% hole (23.1 mm). These are hole sizes, not cutting speeds. Edit or hide a row, or add your own."
    public static let chartMetricFootnote = "Cut taps. Metric rows use OSG's millimetre drill. Actual percent is for that drill. Edit or hide a row, or add your own."
    public static let chartMetricFormFootnote = "Form taps use a larger pre-hole than cut taps. Metric rows use a 0.05 mm drill inside OSG's 6HX range, nearest the midpoint. M2×0.4 and M2.5×0.45 use the 0.01 mm midpoint (1.83 mm and 2.33 mm) because those windows have no 0.05 mm step. M24×2, which has no 6HX row, uses the 0.05 mm step nearest the 65% hole (23.1 mm). Actual percent is for that drill. Edit or hide a row, or add your own."
    public static let backupHint = "These numbers stay on this iPhone. Export a backup from Settings."
    public static let noRecommendedSpeeds = "MasterMachinist does not ship recommended cutting speeds."
}
