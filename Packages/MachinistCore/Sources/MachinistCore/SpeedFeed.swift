import Foundation

// MARK: - Kinds

/// The Speed & Feed screen's machine type. Every machine that is not a lathe is listed under Mill.
public enum SpeedFeedMachineKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case mill, lathe
    public var id: String { rawValue }
    public var title: String { self == .mill ? "Mill" : "Lathe" }

    public static func of(_ type: MachineType) -> SpeedFeedMachineKind {
        type == .lathe ? .lathe : .mill
    }
}

/// What a mill is doing.
public enum MillCut: String, Codable, Sendable, CaseIterable, Identifiable {
    case endMill, drill, tap, threadMill
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .endMill: return "End mill"
        case .drill: return "Drill"
        case .tap: return "Tap"
        case .threadMill: return "Thread mill"
        }
    }

    public var hasThread: Bool { self == .tap || self == .threadMill }

    /// End mills and thread mills feed by chip load: feed = RPM × flutes × chip load (as NX).
    public var feedsPerTooth: Bool { self == .endMill || self == .threadMill }

    public static func of(_ kind: ToolKind, tapType: TapType) -> MillCut {
        switch kind {
        case .endMill: return .endMill
        case .drill: return .drill
        case .tap: return tapType == .threadMill ? .threadMill : .tap
        case .turning: return .endMill
        }
    }
}

/// What a lathe is doing.
public enum LatheCut: String, Codable, Sendable, CaseIterable, Identifiable {
    case turn, face, bore, thread
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .turn: return "Turn"
        case .face: return "Face"
        case .bore: return "Bore"
        case .thread: return "Thread"
        }
    }
}

public enum ThreadStandard: String, Codable, Sendable, CaseIterable, Identifiable {
    case imperial, metric
    public var id: String { rawValue }
    public var title: String { self == .imperial ? "Imperial" : "Metric" }
    /// Imperial threads are shown in inches and TPI, metric threads in millimetres, whatever the screen's unit.
    public var unit: UnitSystem { self == .imperial ? .inch : .metric }
}

public enum ThreadSide: String, Codable, Sendable, CaseIterable, Identifiable {
    case outside, inside
    public var id: String { rawValue }
    public var title: String { self == .outside ? "Outside (OD)" : "Inside (ID)" }
}

// MARK: - Thread details

/// The thread fields as typed. Lengths in inches. Of thread % and tap drill, only the last typed is set;
/// the same for thread depth and minor diameter. Nil means "work it out".
public struct ThreadInput: Codable, Equatable, Sendable {
    public var standard: ThreadStandard
    public var side: ThreadSide
    public var major: Double
    public var pitch: Double
    public var percent: Double?
    public var tapDrill: Double?
    public var depth: Double?
    public var minor: Double?

    public init(standard: ThreadStandard = .imperial, side: ThreadSide = .outside, major: Double = 0, pitch: Double = 0,
                percent: Double? = nil, tapDrill: Double? = nil, depth: Double? = nil, minor: Double? = nil) {
        self.standard = standard
        self.side = side
        self.major = major
        self.pitch = pitch
        self.percent = percent
        self.tapDrill = tapDrill
        self.depth = depth
        self.minor = minor
    }
}

public struct ThreadResult: Equatable, Sendable {
    public var major: Double
    public var pitch: Double
    public var threadsPerInch: Double
    public var percent: Double
    public var tapDrill: Double
    public var drills: TapDrillPair?
    public var depth: Double
    public var minor: Double
    /// The standard size with this major and pitch, or nil ("Custom").
    public var size: TapChartRow?
}

public enum ThreadMath {
    /// 60° threads (UN and ISO metric): outside thread depth 17/32 × H... = 0.61343 × P, inside 5/8 × H = 0.54127 × P.
    public static let outsideDepthFactor = 0.61343
    public static let insideDepthFactor = 0.54127
    public static let defaultPercent = 75.0

    public static func sizes(_ standard: ThreadStandard) -> [TapChartRow] {
        TapChart.rows.filter { ($0.family == .metric) == (standard == .metric) }
    }

    public static func size(id: String?) -> TapChartRow? {
        guard let id else { return nil }
        return TapChart.rows.first { $0.id == id }
    }

    /// The chart size with this major diameter and pitch (to 0.0001 in), in the given standard.
    public static func matchingSize(major: Double, pitch: Double, standard: ThreadStandard) -> TapChartRow? {
        guard major > 0, pitch > 0 else { return nil }
        return sizes(standard).first { abs($0.majorInches - major) < 0.0001 && abs($0.pitchInches - pitch) < 0.00001 }
    }

    public static func depth(pitch: Double, side: ThreadSide) -> Double {
        pitch * (side == .outside ? outsideDepthFactor : insideDepthFactor)
    }

    /// Works out every thread field from the typed ones. Nil until there is a major diameter and a pitch.
    public static func solve(_ input: ThreadInput) -> ThreadResult? {
        let major = input.major
        let pitch = input.pitch
        guard major > 0, pitch > 0, major.isFinite, pitch.isFinite else { return nil }

        var percent = input.percent ?? defaultPercent
        var tapDrill = ShopMath.drillDiameter(major: major, pitch: pitch, percent: percent) ?? 0
        if input.percent == nil, let drill = input.tapDrill, drill > 0 {
            tapDrill = drill
            percent = ShopMath.percentOfThread(major: major, pitch: pitch, drill: drill) ?? percent
        }

        var depth = Self.depth(pitch: pitch, side: input.side)
        var minor = major - 2 * depth
        if let typed = input.depth, typed > 0 {
            depth = typed
            minor = major - 2 * depth
        } else if let typed = input.minor, typed > 0 {
            minor = typed
            depth = (major - minor) / 2
        }

        return ThreadResult(
            major: major,
            pitch: pitch,
            threadsPerInch: 1 / pitch,
            percent: percent,
            tapDrill: tapDrill,
            drills: TapChart.tapDrills(majorInches: major, pitchInches: pitch, percent: percent),
            depth: depth,
            minor: minor,
            size: matchingSize(major: major, pitch: pitch, standard: input.standard)
        )
    }
}

// MARK: - Machine capacity

/// One number past what the machine can do.
public struct CapacityIssue: Equatable, Sendable {
    public var reason: MachineLimitReason
    /// The number the cut needs (RPM, in/min, or hp).
    public var value: Double
    /// What the machine has.
    public var limit: Double

    public init(reason: MachineLimitReason, value: Double, limit: Double) {
        self.reason = reason
        self.value = value
        self.limit = limit
    }

    /// One line for the red card: "RPM 15,279, max is 10,000."
    public func text(machineName: String, unit: UnitSystem) -> String {
        let name = machineName.isEmpty ? "the machine" : machineName
        switch reason {
        case .maxRPM:
            return "RPM \(ShopFormat.integerGrouped(Int(value.rounded()))), max is \(ShopFormat.integerGrouped(Int(limit.rounded())))."
        case .minRPM:
            return "RPM \(ShopFormat.integerGrouped(Int(value.rounded()))), min is \(ShopFormat.integerGrouped(Int(limit.rounded())))."
        case .maxIPM:
            return "Feed \(SpeedFeedText.feed(value, unit)) \(SpeedFeedText.feedUnit(unit)), max is \(SpeedFeedText.feed(limit, unit)) \(SpeedFeedText.feedUnit(unit))."
        case .power:
            return "Needs \(SpeedFeedText.power(value, unit)) \(SpeedFeedText.powerUnit(unit)), \(name) has \(SpeedFeedText.power(limit, unit)) \(SpeedFeedText.powerUnit(unit))."
        case .torque:
            return "Needs \(SpeedFeedText.power(value, unit)) \(SpeedFeedText.powerUnit(unit)), \(name) has \(SpeedFeedText.power(limit, unit)) \(SpeedFeedText.powerUnit(unit)) at this RPM (torque)."
        }
    }
}

public enum MachineCapacity {
    /// Every number past the machine. Empty when nothing is over, or the machine has no limits set.
    public static func check(machine: MachineProfile, rpm: Double, feed: Double, horsepower: Double?) -> [CapacityIssue] {
        var issues: [CapacityIssue] = []
        if machine.limits.maxRPM > 0, rpm > machine.limits.maxRPM + 0.5 {
            issues.append(CapacityIssue(reason: .maxRPM, value: rpm, limit: machine.limits.maxRPM))
        }
        if machine.minRPM > 0, rpm > 0, rpm < machine.minRPM - 0.5 {
            issues.append(CapacityIssue(reason: .minRPM, value: rpm, limit: machine.minRPM))
        }
        if machine.maxIPM > 0, feed > machine.maxIPM * 1.0005 {
            issues.append(CapacityIssue(reason: .maxIPM, value: feed, limit: machine.maxIPM))
        }
        if let hp = horsepower, let available = SpindlePower.availableHorsepower(machine: machine, rpm: rpm), hp > available * 1.0005 {
            issues.append(CapacityIssue(reason: SpindlePower.torqueBound(machine: machine, rpm: rpm) ? .torque : .power,
                                        value: hp, limit: available))
        }
        return issues
    }
}

// MARK: - Speed & Feed

/// Everything the Speed & Feed screen works from, already resolved from the picks and the typed values.
/// Lengths inches, speed ft/min.
public struct SpeedFeedInput: Equatable, Sendable {
    public var kind: SpeedFeedMachineKind
    public var millCut: MillCut
    public var latheCut: LatheCut
    /// Tool diameter (mill) or part diameter (lathe). For a tap or lathe thread, the thread's major diameter.
    public var diameter: Double
    public var flutes: Int
    public var surfaceFeetPerMinute: Double
    /// End mill: feed per tooth. Drill and lathe: feed per revolution. Unused for threads.
    public var chip: Double
    public var depthOfCut: Double
    public var widthOfCut: Double
    public var lengthOfCut: Double
    public var noseRadius: Double
    /// Thread pitch, for taps, thread mills, and lathe threads.
    public var pitch: Double
    /// hp per in³/min. 0 skips the power check.
    public var unitPower: Double
    /// A typed RPM (overrides the surface speed).
    public var rpm: Double?
    /// A typed feed rate, in/min (end mill and drill only).
    public var feed: Double?

    public init(kind: SpeedFeedMachineKind = .mill, millCut: MillCut = .endMill, latheCut: LatheCut = .turn,
                diameter: Double = 0, flutes: Int = 0, surfaceFeetPerMinute: Double = 0, chip: Double = 0,
                depthOfCut: Double = 0, widthOfCut: Double = 0, lengthOfCut: Double = 0, noseRadius: Double = 0,
                pitch: Double = 0, unitPower: Double = 0, rpm: Double? = nil, feed: Double? = nil) {
        self.kind = kind
        self.millCut = millCut
        self.latheCut = latheCut
        self.diameter = diameter
        self.flutes = flutes
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chip = chip
        self.depthOfCut = depthOfCut
        self.widthOfCut = widthOfCut
        self.lengthOfCut = lengthOfCut
        self.noseRadius = noseRadius
        self.pitch = pitch
        self.unitPower = unitPower
        self.rpm = rpm
        self.feed = feed
    }

    public var isThread: Bool {
        kind == .mill ? millCut.hasThread : latheCut == .thread
    }

    /// True when the feed follows the pitch (taps and lathe threads). A thread mill feeds by chip load.
    public var feedFollowsPitch: Bool { kind == .mill ? millCut == .tap : latheCut == .thread }

    /// Mill end mills and thread mills: feed = RPM × flutes × chip load.
    public var feedsPerTooth: Bool { kind == .mill && millCut.feedsPerTooth }
}

public struct SpeedFeedResult: Equatable, Sendable {
    public var rpm: Double
    /// in/min.
    public var feed: Double
    public var feedPerRev: Double
    /// End mill: the feed per tooth really run (lower when the feed was fitted to the machine).
    public var chip: Double
    /// The surface speed really run at this RPM.
    public var surfaceFeetPerMinute: Double
    public var removalRate: Double
    public var horsepower: Double?
    public var torque: Double?
    public var availableHorsepower: Double?
    public var availableTorque: Double?
    public var cutMinutes: Double?
    /// Numbers past the picked machine. Empty with no machine.
    public var issues: [CapacityIssue]
    /// What "Fit to machine" changed.
    public var fitted: [MachineLimitReason]
    /// Cautions that don't depend on the machine.
    public var warnings: [String]

    public func isOver(_ reasons: MachineLimitReason...) -> Bool {
        issues.contains { reasons.contains($0.reason) }
    }
}

public enum SpeedFeedMath {
    /// Works out RPM and feed. Without `fit`, numbers are worked out as asked and anything past the machine
    /// is listed in `issues` (shown red). With `fit`, the machine's limits are applied first (the same rules as
    /// Machine & Feed and Turning: RPM held at the max, feed held at the max, feed lowered to fit the power).
    public static func solve(input: SpeedFeedInput, machine: MachineProfile?, fit: Bool = false) -> SpeedFeedResult? {
        switch input.kind {
        case .mill: return solveMill(input, machine: machine, fit: fit)
        case .lathe: return solveLathe(input, machine: machine, fit: fit)
        }
    }

    private static func solveMill(_ input: SpeedFeedInput, machine: MachineProfile?, fit: Bool) -> SpeedFeedResult? {
        let kind: ToolKind
        switch input.millCut {
        case .endMill, .threadMill: kind = .endMill
        case .drill: kind = .drill
        case .tap: kind = .tap
        }
        let cut = MachineCutInput(kind: kind, diameter: input.diameter, flutes: input.flutes, pitch: input.pitch,
                                  surfaceFeetPerMinute: input.surfaceFeetPerMinute, chip: input.chip,
                                  depthOfCut: input.depthOfCut, widthOfCut: input.widthOfCut,
                                  unitPower: input.isThread ? 0 : input.unitPower)
        let manual = MachineCutManual(rpm: input.rpm, feedRate: kind == .tap ? nil : input.feed)
        guard let free = MachineFeedMath.solve(input: cut, machine: nil, manual: manual) else { return nil }
        let used = fit && machine != nil ? MachineFeedMath.solve(input: cut, machine: machine, manual: manual) ?? free : free
        var warnings = free.warnings.filter { !$0.contains("no surface speed") && !$0.contains("no pitch") }
        if input.surfaceFeetPerMinute <= 0, input.rpm == nil { warnings.append("Type a surface speed or an RPM.") }
        if input.isThread, input.pitch <= 0 { warnings.append("Pick a thread size or type the pitch.") }
        let hp = used.horsepower
        return SpeedFeedResult(
            rpm: used.rpm,
            feed: used.feedRate,
            feedPerRev: used.feedPerRev,
            chip: used.chip,
            surfaceFeetPerMinute: used.surfaceFeetPerMinute,
            removalRate: used.removalRate,
            horsepower: hp,
            torque: used.torque,
            availableHorsepower: machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: used.rpm) },
            availableTorque: machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: used.rpm) }
                .map { SpindlePower.torque(horsepower: $0, rpm: used.rpm) },
            cutMinutes: nil,
            issues: machine.map { MachineCapacity.check(machine: $0, rpm: used.rpm, feed: used.feedRate, horsepower: hp) } ?? [],
            fitted: fit && machine != nil ? used.limitedBy : [],
            warnings: warnings
        )
    }

    private static func solveLathe(_ input: SpeedFeedInput, machine: MachineProfile?, fit: Bool) -> SpeedFeedResult? {
        let thread = input.latheCut == .thread
        let turning = TurningInput(
            diameter: input.diameter,
            surfaceFeetPerMinute: input.surfaceFeetPerMinute,
            feedPerRev: thread ? input.pitch : input.chip,
            depthOfCut: thread ? 0 : input.depthOfCut,
            lengthOfCut: input.lengthOfCut,
            noseRadius: thread ? 0 : input.noseRadius,
            unitPower: thread ? 0 : input.unitPower
        )
        var manual = TurningManual(rpm: input.rpm)
        guard let free = TurningMath.solve(input: turning, machine: nil, manual: manual) else { return nil }
        var used = free
        if fit, let machine {
            if thread {
                // A thread's feed per rev is the pitch, so a feed over the max lowers the RPM instead.
                var noFeedLimit = machine
                noFeedLimit.maxIPM = 0
                used = TurningMath.solve(input: turning, machine: noFeedLimit, manual: manual) ?? free
                if machine.maxIPM > 0, input.pitch > 0, used.feedRate > machine.maxIPM {
                    manual.rpm = (machine.maxIPM / input.pitch).rounded(.down)
                    used = TurningMath.solve(input: turning, machine: noFeedLimit, manual: manual) ?? used
                    used.limitedBy.append(.maxIPM)
                }
            } else {
                used = TurningMath.solve(input: turning, machine: machine, manual: manual) ?? free
            }
        }
        var warnings = free.warnings.filter { !$0.contains("no turning speed") }
        if input.surfaceFeetPerMinute <= 0, input.rpm == nil { warnings.append("Type a surface speed or an RPM.") }
        if thread, input.pitch <= 0 { warnings.append("Pick a thread size or type the pitch.") }
        let hp = used.horsepower
        return SpeedFeedResult(
            rpm: used.rpm,
            feed: used.feedRate,
            feedPerRev: used.feedPerRev,
            chip: used.feedPerRev,
            surfaceFeetPerMinute: used.surfaceFeetPerMinute,
            removalRate: thread ? 0 : used.removalRate,
            horsepower: hp,
            torque: used.torque,
            availableHorsepower: machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: used.rpm) },
            availableTorque: machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: used.rpm) }
                .map { SpindlePower.torque(horsepower: $0, rpm: used.rpm) },
            cutMinutes: used.cutMinutes,
            issues: machine.map { MachineCapacity.check(machine: $0, rpm: used.rpm, feed: used.feedRate, horsepower: hp) } ?? [],
            fitted: fit && machine != nil ? used.limitedBy : [],
            warnings: warnings
        )
    }
}

extension SpeedFeedMath {
    /// The lines to start a lathe cut (Fanuc style, Milltronics 9000T too): G50 clamp, G96 surface speed, G99 feed per rev.
    /// With a fixed RPM (typed, or a thread) it is G97 instead.
    public static func latheProgram(result: SpeedFeedResult, surfaceFeetPerMinute: Double, machine: MachineProfile?,
                                    unit: UnitSystem, fixedRPM: Bool) -> String {
        var lines: [String] = []
        if fixedRPM {
            lines.append("G97 S\(Int(result.rpm.rounded())) M3")
        } else {
            let clamp = machine.map(\.limits.maxRPM) ?? 0
            if clamp > 0 { lines.append("G50 S\(Int(clamp.rounded()))") }
            let speed = unit == .metric ? UnitConversion.metersPerMinute(surfaceFeetPerMinute: surfaceFeetPerMinute) : surfaceFeetPerMinute
            lines.append("G96 S\(Int(speed.rounded())) M3")
        }
        let feed = unit == .metric ? UnitConversion.millimeters(inches: result.feedPerRev) : result.feedPerRev
        var feedText = String(format: unit == .metric ? "%.3f" : "%.4f", locale: Locale(identifier: "en_US_POSIX"), feed)
        while feedText.hasSuffix("0") { feedText.removeLast() }
        if feedText.hasPrefix("0.") { feedText.removeFirst() }
        if feedText.isEmpty || feedText == "." { feedText = "0" }
        lines.append("G99 F\(feedText)")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Text

/// Numbers as the Speed & Feed screen shows them. Values come in inch units and are shown in `unit`.
public enum SpeedFeedText {
    static let posix = Locale(identifier: "en_US_POSIX")

    public static func length(_ inches: Double, _ unit: UnitSystem) -> String {
        ShopFormat.length(inches, unit: unit, locale: posix)
    }

    public static func feed(_ ipm: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.fixed(ipm * ShopMath.millimetersPerInch, fractionDigits: 0, locale: posix)
            : ShopFormat.fixed(ipm, fractionDigits: 1, locale: posix)
    }

    public static func feedUnit(_ unit: UnitSystem) -> String { unit == .metric ? "mm/min" : "ipm" }

    public static func surface(_ sfm: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.fixed(sfm * ShopMath.metersPerFoot, fractionDigits: 0, locale: posix)
            : ShopFormat.fixed(sfm, fractionDigits: 0, locale: posix)
    }

    public static func surfaceUnit(_ unit: UnitSystem) -> String { unit == .metric ? "m/min" : "sfm" }

    public static func chip(_ inches: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.fixed(inches * ShopMath.millimetersPerInch, fractionDigits: 3, locale: posix)
            : ShopFormat.fixed(inches, fractionDigits: 4, locale: posix)
    }

    public static func power(_ hp: Double, _ unit: UnitSystem) -> String {
        ShopFormat.fixed(unit == .metric ? hp * FeedsSpeedsMath.horsepowerToKilowatts : hp, fractionDigits: 1, locale: posix)
    }

    public static func powerUnit(_ unit: UnitSystem) -> String { unit == .metric ? "kW" : "hp" }

    public static func rpm(_ value: Double) -> String {
        ShopFormat.integerGrouped(Int(value.rounded()))
    }

    public static func removal(_ cubicInches: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.fixed(cubicInches * FeedsSpeedsMath.cubicCentimetersPerCubicInch, fractionDigits: 1, locale: posix)
            : ShopFormat.fixed(cubicInches, fractionDigits: 2, locale: posix)
    }

    public static func removalUnit(_ unit: UnitSystem) -> String { unit == .metric ? "cm³/min" : "in³/min" }

    public static func torque(_ footPounds: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.fixed(footPounds * SpindlePower.newtonMetersPerFootPound, fractionDigits: 1, locale: posix)
            : ShopFormat.fixed(footPounds, fractionDigits: 1, locale: posix)
    }

    public static func torqueUnit(_ unit: UnitSystem) -> String { unit == .metric ? "N·m" : "ft-lb" }

    public static func threadLength(_ inches: Double, _ standard: ThreadStandard) -> String {
        length(inches, standard.unit)
    }

    public static func tpi(_ pitch: Double) -> String {
        guard pitch > 0 else { return "0" }
        return ShopFormat.trimmed(1 / pitch, maxDigits: 2, minDigits: 0, locale: posix)
    }
}

// MARK: - Field info

/// The fields that open an info card when their title is tapped.
public enum SpeedFeedField: String, Sendable, CaseIterable, Identifiable {
    case diameter, flutes, surfaceSpeed, chipLoad, feedPerRev, depthOfCut, widthOfCut, lengthOfCut, noseRadius
    case rpm, feed, removal, power, torque
    case threadSize, majorDiameter, threadsPerInch, pitch, threadPercent, tapDrill, threadDepth, minorDiameter
    public var id: String { rawValue }
}

/// What an info card shows.
public struct SpeedFeedInfo: Equatable, Sendable {
    public var title: String
    public var what: String
    /// "How it is worked out" (for calculated values) or "Used in" (for inputs).
    public var formulaTitle: String
    public var formula: String?
    public var numbers: String?
    /// Where an input came from: "6061-T6 saved on this tool".
    public var source: String?
    public var extraTitle: String?
    public var extra: String?
}

/// What the info cards need to fill in "With your numbers".
public struct SpeedFeedInfoContext: Sendable {
    public var unit: UnitSystem
    public var input: SpeedFeedInput
    public var result: SpeedFeedResult?
    public var thread: ThreadResult?
    public var threadStandard: ThreadStandard
    public var threadSide: ThreadSide
    public var machine: MachineProfile?
    /// Where each input came from, for inputs that were filled from a pick.
    public var sources: [SpeedFeedField: String]

    public init(unit: UnitSystem, input: SpeedFeedInput, result: SpeedFeedResult?, thread: ThreadResult?,
                threadStandard: ThreadStandard, threadSide: ThreadSide, machine: MachineProfile?,
                sources: [SpeedFeedField: String] = [:]) {
        self.unit = unit
        self.input = input
        self.result = result
        self.thread = thread
        self.threadStandard = threadStandard
        self.threadSide = threadSide
        self.machine = machine
        self.sources = sources
    }
}

public enum SpeedFeedExplain {
    public static func info(_ field: SpeedFeedField, _ c: SpeedFeedInfoContext) -> SpeedFeedInfo {
        let u = c.unit
        let metric = u == .metric
        let L = { (inches: Double) in SpeedFeedText.length(inches, u) }
        let input = c.input
        let r = c.result
        let mill = input.kind == .mill
        let d = input.diameter
        let sourceText = c.sources[field] ?? "Typed by you. Pick a tool or material to fill it in."
        let info: SpeedFeedInfo

        // The RPM formula in the screen's units.
        let rpmFormula = metric ? "RPM = surface speed (m/min) × 1000 ÷ (π × D)" : "RPM = surface speed × 12 ÷ (π × D)"
        func rpmNumbers() -> String? {
            guard d > 0, input.surfaceFeetPerMinute > 0 else { return nil }
            let free = input.surfaceFeetPerMinute * 12 / (Double.pi * d)
            let speed = SpeedFeedText.surface(input.surfaceFeetPerMinute, u)
            return metric
                ? "\(speed) × 1000 ÷ (3.1416 × \(L(d))) = \(SpeedFeedText.rpm(free))"
                : "\(speed) × 12 ÷ (3.1416 × \(L(d))) = \(SpeedFeedText.rpm(free))"
        }
        let feedFormula: String
        if input.feedFollowsPitch {
            feedFormula = "Feed = RPM × pitch"
        } else if input.feedsPerTooth {
            feedFormula = "Feed = RPM × flutes × chip load"
        } else {
            feedFormula = "Feed = RPM × feed per rev"
        }
        func feedNumbers() -> String? {
            guard let r, r.rpm > 0 else { return nil }
            let rpm = SpeedFeedText.rpm(r.rpm)
            let out = "\(SpeedFeedText.feed(r.feed, u)) \(SpeedFeedText.feedUnit(u))"
            if input.feedFollowsPitch { return "\(rpm) × \(L(input.pitch)) = \(out)" }
            if input.feedsPerTooth {
                return "\(rpm) × \(max(1, input.flutes)) × \(SpeedFeedText.chip(r.chip, u)) = \(out)"
            }
            return "\(rpm) × \(SpeedFeedText.chip(r.feedPerRev, u)) = \(out)"
        }

        switch field {
        case .diameter:
            info = SpeedFeedInfo(title: mill ? "Diameter" : "Part diameter",
                                 what: mill ? "The cutting diameter of the tool (D)." : "The diameter of the part where the cut starts (D). For a bore, the bore diameter.",
                                 formulaTitle: "Used in", formula: rpmFormula, numbers: rpmNumbers(), source: sourceText)
        case .flutes:
            info = SpeedFeedInfo(title: "Flutes", what: "How many cutting edges the end mill has.",
                                 formulaTitle: "Used in", formula: "Feed = RPM × flutes × chip load", numbers: feedNumbers(), source: sourceText)
        case .surfaceSpeed:
            info = SpeedFeedInfo(title: "Surface speed",
                                 what: "How fast the cutting edge moves past the material, in \(metric ? "metres" : "feet") per minute. It sets the RPM.",
                                 formulaTitle: "Used in", formula: rpmFormula, numbers: rpmNumbers(), source: sourceText)
        case .chipLoad:
            info = SpeedFeedInfo(title: "Chip load",
                                 what: "How thick a chip each cutting edge takes per turn. Too low rubs, too high breaks tools.",
                                 formulaTitle: "Used in", formula: "Feed = RPM × flutes × chip load", numbers: feedNumbers(), source: sourceText)
        case .feedPerRev:
            info = SpeedFeedInfo(title: "Feed per rev",
                                 what: mill ? "How far the drill moves down each turn." : "How far the tool moves along the part each turn of the spindle.",
                                 formulaTitle: "Used in", formula: "Feed = RPM × feed per rev", numbers: feedNumbers(), source: sourceText)
        case .depthOfCut:
            let numbers: String? = {
                guard let r, r.removalRate > 0 else { return nil }
                return mill
                    ? "\(L(input.widthOfCut)) × \(L(input.depthOfCut)) × \(SpeedFeedText.feed(r.feed, u)) = \(SpeedFeedText.removal(r.removalRate, u)) \(SpeedFeedText.removalUnit(u))"
                    : "Removal = \(SpeedFeedText.removal(r.removalRate, u)) \(SpeedFeedText.removalUnit(u))"
            }()
            info = SpeedFeedInfo(title: "Depth of cut",
                                 what: mill ? "How deep the end mill cuts along Z (axial). Blank on the material means 1 × D." : "How much comes off each side in one pass (radial). The diameter drops by 2 × depth.",
                                 formulaTitle: "Used in", formula: mill ? "Removal = WOC × DOC × feed" : "Removal = π × (D − DOC) × DOC × feed",
                                 numbers: numbers, source: sourceText)
        case .widthOfCut:
            info = SpeedFeedInfo(title: "Width of cut", what: "How much of the tool's side is in the cut (radial). Blank on the material means 0.4 × D.",
                                 formulaTitle: "Used in", formula: "Removal = WOC × DOC × feed", numbers: nil, source: sourceText)
        case .lengthOfCut:
            let numbers: String? = {
                guard let r, let minutes = r.cutMinutes, r.feed > 0 else { return nil }
                return "\(L(input.lengthOfCut)) ÷ \(SpeedFeedText.feed(r.feed, u)) = \(ShopFormat.fixed(minutes, fractionDigits: 2, locale: SpeedFeedText.posix)) min"
            }()
            info = SpeedFeedInfo(title: "Length of cut", what: "How long the cut is along Z. Optional: it only gives the cut time.",
                                 formulaTitle: "Used in", formula: "Cut time = length ÷ feed", numbers: numbers, source: nil)
        case .noseRadius:
            info = SpeedFeedInfo(title: "Nose radius", what: "The radius on the insert's tip. With the feed per rev it sets the finish.",
                                 formulaTitle: "Used in", formula: "Finish Ra = feed² ÷ (32 × nose radius)", numbers: nil, source: sourceText)
        case .rpm:
            var extra: String?
            if let m = c.machine {
                let name = m.name.isEmpty ? "The machine" : m.name
                if m.limits.maxRPM > 0 {
                    let over = r?.isOver(.maxRPM) ?? false
                    extra = "\(name) max \(SpeedFeedText.rpm(m.limits.maxRPM)) RPM. " + (over ? "Over the max." : "OK.")
                }
            }
            info = SpeedFeedInfo(title: "RPM", what: "How many turns the spindle makes each minute.",
                                 formulaTitle: "How it is worked out", formula: rpmFormula, numbers: rpmNumbers(), source: nil,
                                 extraTitle: extra == nil ? nil : "Machine", extra: extra)
        case .feed:
            var extra: String?
            if let m = c.machine, m.maxIPM > 0 {
                let name = m.name.isEmpty ? "The machine" : m.name
                let over = r?.isOver(.maxIPM) ?? false
                extra = "\(name) max \(SpeedFeedText.feed(m.maxIPM, u)) \(SpeedFeedText.feedUnit(u)). " + (over ? "Over the max." : "OK.")
            }
            info = SpeedFeedInfo(title: "Feed", what: "How fast the tool moves, in \(metric ? "millimetres" : "inches") per minute. This is the F in the program.",
                                 formulaTitle: "How it is worked out", formula: feedFormula, numbers: feedNumbers(), source: nil,
                                 extraTitle: extra == nil ? nil : "Machine", extra: extra)
        case .removal:
            let formula = mill ? (input.millCut == .drill ? "Removal = π × D² ÷ 4 × feed" : "Removal = WOC × DOC × feed") : "Removal = π × (D − DOC) × DOC × feed"
            info = SpeedFeedInfo(title: "Removal", what: "How much material comes off each minute.",
                                 formulaTitle: "How it is worked out", formula: formula,
                                 numbers: r.map { "= \(SpeedFeedText.removal($0.removalRate, u)) \(SpeedFeedText.removalUnit(u))" }, source: nil)
        case .power:
            var extra: String?
            if let available = r?.availableHorsepower {
                extra = "Available at this RPM: \(SpeedFeedText.power(available, u)) \(SpeedFeedText.powerUnit(u)) (the smaller of rated power and peak torque × RPM ÷ 5252)."
            }
            info = SpeedFeedInfo(title: "Power", what: "How much spindle power the cut needs. Unit power comes from the material in the Materials list.",
                                 formulaTitle: "How it is worked out", formula: "Power = removal × unit power",
                                 numbers: r.flatMap { result in result.horsepower.map { "\(SpeedFeedText.removal(result.removalRate, .inch)) × \(ShopFormat.trimmed(input.unitPower, maxDigits: 2, minDigits: 1, locale: SpeedFeedText.posix)) = \(SpeedFeedText.power($0, .inch)) hp" } },
                                 source: nil, extraTitle: extra == nil ? nil : "Machine", extra: extra)
        case .torque:
            info = SpeedFeedInfo(title: "Torque", what: "The twist the spindle must give at this RPM.",
                                 formulaTitle: "How it is worked out", formula: "Torque (ft-lb) = hp × 5252 ÷ RPM",
                                 numbers: r.flatMap { result in result.horsepower.flatMap { hp in result.torque.map { "\(SpeedFeedText.power(hp, .inch)) × 5252 ÷ \(SpeedFeedText.rpm(result.rpm)) = \(SpeedFeedText.torque($0, .inch)) ft-lb" } } },
                                 source: nil)
        case .threadSize:
            info = SpeedFeedInfo(title: "Size", what: "A standard thread size. Picking one fills in the major diameter and pitch. Shows Custom when they match no standard size.",
                                 formulaTitle: "Fills in", formula: c.threadStandard == .imperial ? "Major dia and threads per inch" : "Major dia and pitch",
                                 numbers: c.thread?.size.map(\.designation), source: nil)
        case .majorDiameter:
            info = SpeedFeedInfo(title: "Major dia", what: "The largest diameter of the thread: the bolt's outside diameter.",
                                 formulaTitle: "Used in", formula: "Minor dia = major − 2 × depth", numbers: threadMinorNumbers(c), source: nil)
        case .threadsPerInch:
            info = SpeedFeedInfo(title: "Threads per inch", what: "How many threads there are in one inch. Linked to pitch: type either one.",
                                 formulaTitle: "How it is worked out", formula: "TPI = 1 ÷ pitch",
                                 numbers: c.thread.map { "1 ÷ \(SpeedFeedText.length($0.pitch, .inch)) = \(SpeedFeedText.tpi($0.pitch))" }, source: nil)
        case .pitch:
            let numbers: String? = c.thread.map { t in
                c.threadStandard == .imperial
                    ? "1 ÷ \(SpeedFeedText.tpi(t.pitch)) = \(SpeedFeedText.length(t.pitch, .inch)) in"
                    : "\(SpeedFeedText.length(t.pitch, .metric)) mm"
            }
            info = SpeedFeedInfo(title: "Pitch", what: "The distance from one thread to the next. The tool moves this much each turn, so it sets the feed.",
                                 formulaTitle: c.threadStandard == .imperial ? "How it is worked out" : "Used in",
                                 formula: c.threadStandard == .imperial ? "Pitch = 1 ÷ TPI" : "Feed = RPM × pitch",
                                 numbers: numbers, source: nil, extraTitle: "Feed", extra: feedNumbers())
        case .threadPercent:
            info = SpeedFeedInfo(title: "Thread %", what: "How much of a full thread the tap cuts. 75% is the usual choice for cut taps. Linked to the tap drill.",
                                 formulaTitle: "How it is worked out", formula: "% = (major − drill) × 76.98 ÷ pitch",
                                 numbers: c.thread.map { t in "(\(SpeedFeedText.threadLength(t.major, c.threadStandard)) − \(SpeedFeedText.threadLength(t.tapDrill, c.threadStandard))) × 76.98 ÷ \(SpeedFeedText.threadLength(t.pitch, c.threadStandard)) = \(ShopFormat.percent(t.percent))" },
                                 source: nil)
        case .tapDrill:
            var extra: String?
            if let pair = c.thread?.drills {
                extra = "\(pair.inch.drill.name) gives \(ShopFormat.percent(pair.inch.percent)). \(pair.metric.drill.name) gives \(ShopFormat.percent(pair.metric.percent))."
            }
            info = SpeedFeedInfo(title: "Tap drill", what: "The hole size before tapping, for the thread % you want.",
                                 formulaTitle: "How it is worked out", formula: "Tap drill = major − 1.299 × pitch × % ÷ 100",
                                 numbers: c.thread.map { t in "\(SpeedFeedText.threadLength(t.major, c.threadStandard)) − 1.299 × \(SpeedFeedText.threadLength(t.pitch, c.threadStandard)) × \(ShopFormat.trimmed(t.percent, maxDigits: 1, minDigits: 0, locale: SpeedFeedText.posix)) ÷ 100 = \(SpeedFeedText.threadLength(t.tapDrill, c.threadStandard))" },
                                 source: nil, extraTitle: extra == nil ? nil : "Nearest drills", extra: extra)
        case .threadDepth:
            let factor = c.threadSide == .outside ? "0.6134" : "0.5413"
            info = SpeedFeedInfo(title: "Thread depth", what: "How deep the thread is on each side (\(c.threadSide == .outside ? "outside" : "inside") thread). Linked to minor dia.",
                                 formulaTitle: "How it is worked out", formula: "Depth = \(factor) × pitch",
                                 numbers: c.thread.map { t in "\(factor) × \(SpeedFeedText.threadLength(t.pitch, c.threadStandard)) = \(SpeedFeedText.threadLength(t.depth, c.threadStandard))" },
                                 source: nil)
        case .minorDiameter:
            info = SpeedFeedInfo(title: "Minor dia", what: "The smallest diameter of the thread. Linked to thread depth.",
                                 formulaTitle: "How it is worked out", formula: "Minor dia = major − 2 × depth", numbers: threadMinorNumbers(c), source: nil)
        }
        return info
    }

    private static func threadMinorNumbers(_ c: SpeedFeedInfoContext) -> String? {
        c.thread.map { t in
            "\(SpeedFeedText.threadLength(t.major, c.threadStandard)) − 2 × \(SpeedFeedText.threadLength(t.depth, c.threadStandard)) = \(SpeedFeedText.threadLength(t.minor, c.threadStandard))"
        }
    }
}
