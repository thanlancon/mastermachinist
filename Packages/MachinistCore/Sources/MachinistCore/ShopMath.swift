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

public enum ShopFormat {
    public static func parseDecimal(_ text: String) -> Double? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        raw = raw.replacingOccurrences(of: " ", with: "")
        if raw.contains(","), raw.contains(".") {
            if let comma = raw.lastIndex(of: ","), let dot = raw.lastIndex(of: ".") {
                if comma > dot {
                    raw = raw.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                } else {
                    raw = raw.replacingOccurrences(of: ",", with: "")
                }
            }
        } else if raw.contains(",") {
            let parts = raw.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2, parts[0] == "0" || parts[0].isEmpty || (parts[1].count != 3) {
                raw = raw.replacingOccurrences(of: ",", with: ".")
            } else {
                raw = raw.replacingOccurrences(of: ",", with: "")
            }
        }
        return Double(raw)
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
        return sign + String(whole) + "." + fracText
    }

    /// Up to `maxDigits` fraction digits, keeping at least `minDigits`.
    public static func trimmed(_ value: Double, maxDigits: Int, minDigits: Int) -> String {
        let text = fixed(value, fractionDigits: maxDigits)
        guard text.contains("."), maxDigits > minDigits else { return text }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return text }
        var frac = String(parts[1])
        while frac.count > minDigits, frac.last == "0" {
            frac.removeLast()
        }
        if frac.isEmpty { return String(parts[0]) }
        return String(parts[0]) + "." + frac
    }

    public static func integerGrouped(_ value: Int) -> String {
        let negative = value < 0
        let digits = Array(String(abs(value)))
        var reversed: [Character] = []
        for (index, character) in digits.reversed().enumerated() {
            if index > 0, index % 3 == 0 { reversed.append(",") }
            reversed.append(character)
        }
        return (negative ? "-" : "") + String(reversed.reversed())
    }

    public static func rpm(_ value: Int?) -> String {
        guard let value else { return "—" }
        return integerGrouped(value)
    }

    public static func surface(_ sfm: Double, unit: UnitSystem) -> String {
        switch unit {
        case .inch:
            return trimmed(sfm, maxDigits: 1, minDigits: 0)
        case .metric:
            return trimmed(UnitConversion.metersPerMinute(surfaceFeetPerMinute: sfm), maxDigits: 1, minDigits: 0)
        }
    }

    public static func chip(_ inches: Double, unit: UnitSystem) -> String {
        let value = unit == .metric ? UnitConversion.millimeters(inches: inches) : inches
        return fixed(value, fractionDigits: 4)
    }

    public static func feed(_ inchesPerMinute: Double?, unit: UnitSystem) -> String {
        guard let inchesPerMinute else { return "—" }
        let value = unit == .metric
            ? UnitConversion.millimetersPerMinute(inchesPerMinute: inchesPerMinute)
            : inchesPerMinute
        return fixed(value, fractionDigits: 2)
    }

    public static func length(_ inches: Double, unit: UnitSystem) -> String {
        switch unit {
        case .inch:
            return trimmed(inches, maxDigits: 4, minDigits: 3)
        case .metric:
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 1)
        }
    }

    public static func drillSize(_ inches: Double, unit: UnitSystem) -> String {
        switch unit {
        case .inch:
            return fixed(inches, fractionDigits: 4)
        case .metric:
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 1)
        }
    }

    public static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return trimmed(value, maxDigits: 1, minDigits: 1) + "%"
    }

    public static func calculatedHole(_ inches: Double, metric: Bool) -> String {
        if metric {
            return trimmed(UnitConversion.millimeters(inches: inches), maxDigits: 3, minDigits: 3)
        }
        return fixed(inches, fractionDigits: 4)
    }
}

public enum ShopCopy {
    public static let disclaimer = "Speeds, feeds, and tap drill sizes are entered by you or calculated from what you entered. They are not recommendations."
    public static let chartNote = "Cut taps target 75% thread: hole = major − (% × pitch / 76.98). Form taps target 65% thread: hole = major − (0.0068 × % × pitch). The drill is the size printed on the OSG and Tapmatic tap drill charts. Where those charts disagree, the row uses OSG. A forming tap uses a 0.05 mm drill inside OSG's published 6HX range, because Tapmatic's chart does not list forming taps. Actual percent is for that drill and often differs from the target. These are hole sizes, not cutting speeds. Edit or hide a row, or add your own."
    public static let chartFootnote = "Cut taps, 75% thread target. The drill follows the OSG and Tapmatic charts, and OSG when they differ. Actual percent may differ. Edit or hide a row, or add your own."
    public static let chartFormFootnote = "Form taps target 65% thread and use a larger pre-hole. The drill is a 0.05 mm size inside OSG's 6HX range. Actual percent is for that drill. Edit or hide a row, or add your own."
    public static let backupHint = "These numbers stay on this iPhone. Export a backup from Settings."
    public static let noRecommendedSpeeds = "MasterMachinist does not ship recommended cutting speeds."
}
