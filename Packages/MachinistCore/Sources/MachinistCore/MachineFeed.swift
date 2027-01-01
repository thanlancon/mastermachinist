import Foundation

// MARK: - Machine type

public enum MachineType: String, Codable, Sendable, CaseIterable, Identifiable {
    case vmc, hmc, mill, router, lathe, drillPress, other
    public var id: String { rawValue }

    /// Reads "vmc", "VMC", or "Knee mill".
    public init?(text: String) {
        let key = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let found = Self.allCases.first(where: { $0.rawValue.lowercased() == key || $0.title.lowercased() == key }) else { return nil }
        self = found
    }

    public var title: String {
        switch self {
        case .vmc: return "VMC"
        case .hmc: return "HMC"
        case .mill: return "Knee mill"
        case .router: return "Router"
        case .lathe: return "Lathe"
        case .drillPress: return "Drill press"
        case .other: return "Other"
        }
    }
}

// MARK: - Spindle power

public enum SpindlePower {
    /// ft-lb × RPM / 5252 = hp.
    public static let torqueConstant = 5252.0
    public static let newtonMetersPerFootPound = 1.3558179483

    /// The power the spindle can give at an RPM. Below the peak-torque RPM the torque is flat at its peak,
    /// so power climbs with RPM; above it, power holds. The machine's rated horsepower caps both.
    /// Nil when the machine has neither horsepower nor torque set.
    public static func availableHorsepower(machine: MachineProfile, rpm: Double) -> Double? {
        var limit: Double?
        if machine.limits.maxHorsepower > 0 { limit = machine.limits.maxHorsepower }
        if machine.peakTorque > 0, rpm > 0 {
            let torqueRPM = machine.peakTorqueRPM > 0 ? min(rpm, machine.peakTorqueRPM) : rpm
            let fromTorque = machine.peakTorque * torqueRPM / torqueConstant
            limit = min(limit ?? fromTorque, fromTorque)
        }
        return limit
    }

    /// True when the torque curve, not the rated horsepower, sets the power at this RPM.
    public static func torqueBound(machine: MachineProfile, rpm: Double) -> Bool {
        guard machine.peakTorque > 0, rpm > 0 else { return false }
        let torqueRPM = machine.peakTorqueRPM > 0 ? min(rpm, machine.peakTorqueRPM) : rpm
        let fromTorque = machine.peakTorque * torqueRPM / torqueConstant
        return machine.limits.maxHorsepower <= 0 || fromTorque < machine.limits.maxHorsepower
    }

    public static func torque(horsepower: Double, rpm: Double) -> Double {
        rpm > 0 ? horsepower * torqueConstant / rpm : 0
    }
}

// MARK: - Machine & Feed

/// One Library tool in one of its materials: what Machine & Feed starts from. Lengths inches, speed ft/min.
public struct MachineCutInput: Equatable, Sendable {
    public var kind: ToolKind
    public var diameter: Double
    public var flutes: Int
    public var pitch: Double
    public var surfaceFeetPerMinute: Double
    /// End mill: feed per tooth. Drill: feed per revolution. Tap: unused (the feed is the pitch).
    public var chip: Double
    /// End mill: axial depth of cut.
    public var depthOfCut: Double
    /// End mill: radial width of cut.
    public var widthOfCut: Double
    /// hp per in³/min from the Materials list. 0 when unknown: power and torque are then not checked.
    public var unitPower: Double

    public init(kind: ToolKind, diameter: Double, flutes: Int, pitch: Double, surfaceFeetPerMinute: Double,
                chip: Double, depthOfCut: Double, widthOfCut: Double, unitPower: Double) {
        self.kind = kind
        self.diameter = diameter
        self.flutes = flutes
        self.pitch = pitch
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chip = chip
        self.depthOfCut = depthOfCut
        self.widthOfCut = widthOfCut
        self.unitPower = unitPower
    }

    /// Feed per revolution for a chip value.
    func feedPerRev(chip: Double) -> Double {
        switch kind {
        case .endMill: return chip * Double(max(1, flutes))
        case .drill, .turning: return chip
        case .tap: return pitch
        }
    }

    func chip(fromFeedPerRev ipr: Double) -> Double {
        switch kind {
        case .endMill: return ipr / Double(max(1, flutes))
        case .drill, .turning: return ipr
        case .tap: return 0
        }
    }

    /// Cubic inches per minute at a feed rate.
    func removal(feedRate: Double, depth: Double, width: Double) -> Double {
        switch kind {
        case .endMill: return max(0, min(width, diameter)) * max(0, depth) * feedRate
        case .drill: return Double.pi * diameter * diameter / 4 * feedRate
        case .tap, .turning: return 0
        }
    }
}

/// Values typed by hand on Machine & Feed. Nil means "use the calculated value".
public struct MachineCutManual: Codable, Equatable, Sendable {
    public var rpm: Double?
    public var chip: Double?
    public var feedRate: Double?
    public var depthOfCut: Double?
    public var widthOfCut: Double?

    public init(rpm: Double? = nil, chip: Double? = nil, feedRate: Double? = nil, depthOfCut: Double? = nil, widthOfCut: Double? = nil) {
        self.rpm = rpm
        self.chip = chip
        self.feedRate = feedRate
        self.depthOfCut = depthOfCut
        self.widthOfCut = widthOfCut
    }

    public var isEmpty: Bool { self == MachineCutManual() }
}

/// Why a calculated number was lowered (or raised) to fit the machine.
public enum MachineLimitReason: String, Equatable, Sendable, CaseIterable {
    case maxRPM, minRPM, maxIPM, power, torque

    public var title: String {
        switch self {
        case .maxRPM: return "RPM"
        case .minRPM: return "Min RPM"
        case .maxIPM: return "Feed"
        case .power: return "HP"
        case .torque: return "Torque"
        }
    }
}

public struct MachineCutResult: Equatable, Sendable {
    /// What the tool and material ask for with no machine limits (the reference values).
    public var materialRPM: Double
    public var materialFeedRate: Double
    public var materialChip: Double

    /// The numbers to run: calculated to fit the machine, or typed by hand.
    public var rpm: Double
    public var chip: Double
    public var feedPerRev: Double
    public var feedRate: Double
    public var depthOfCut: Double
    public var widthOfCut: Double
    public var surfaceFeetPerMinute: Double

    public var removalRate: Double
    /// Nil when the material has no unit power (not linked to the Materials list).
    public var horsepower: Double?
    public var torque: Double?
    public var availableHorsepower: Double?
    public var availableTorque: Double?

    /// Limits the calculation adjusted for.
    public var limitedBy: [MachineLimitReason]
    /// Typed values that go past the machine, and other cautions.
    public var warnings: [String]
}

public enum MachineFeedMath {
    /// Works out the numbers for a tool, material, and machine. Typed values are kept as typed; every other
    /// value is calculated around them and fitted to the machine:
    /// - RPM over the max is held at the max and the feed drops with it, so the chip load stays the same.
    /// - RPM under the min is raised to the min.
    /// - Feed over the max IPM is held at the max (for a tap, RPM drops instead, since the feed must follow the pitch).
    /// - Power or torque over what the spindle gives at that RPM lowers the feed until the cut fits.
    public static func solve(input: MachineCutInput, machine: MachineProfile?, manual: MachineCutManual = MachineCutManual()) -> MachineCutResult? {
        let d = input.diameter
        guard d > 0, d.isFinite else { return nil }
        var limited: [MachineLimitReason] = []
        var warnings: [String] = []

        let doc = manual.depthOfCut ?? input.depthOfCut
        let woc = manual.widthOfCut ?? input.widthOfCut

        // Reference: the material's own numbers, no machine.
        // A whole RPM, as the control runs it and NX shows it, so the feed is the RPM shown × the chip shown.
        let materialRPM = input.surfaceFeetPerMinute > 0 ? (input.surfaceFeetPerMinute * 12 / (Double.pi * d)).rounded() : 0
        let materialChip = input.kind == .tap ? 0 : input.chip
        let materialFeed = materialRPM * input.feedPerRev(chip: materialChip)

        // RPM
        var rpm: Double
        if let typed = manual.rpm {
            rpm = typed
        } else {
            rpm = materialRPM
            if let machine {
                if machine.limits.maxRPM > 0, rpm > machine.limits.maxRPM {
                    rpm = machine.limits.maxRPM
                    limited.append(.maxRPM)
                }
                if machine.minRPM > 0, rpm > 0, rpm < machine.minRPM {
                    rpm = machine.minRPM
                    limited.append(.minRPM)
                    warnings.append("The machine's lowest RPM is faster than this material wants. Surface speed runs above the material's value.")
                }
            }
        }

        // Feed
        var chip: Double
        var feed: Double
        if input.kind == .tap {
            chip = 0
            feed = rpm * input.pitch
            if manual.rpm == nil, let machine, machine.maxIPM > 0, feed > machine.maxIPM, input.pitch > 0 {
                rpm = (machine.maxIPM / input.pitch).rounded(.down)
                feed = rpm * input.pitch
                limited.append(.maxIPM)
                if machine.minRPM > 0, rpm < machine.minRPM {
                    warnings.append("The machine can't feed fast enough to tap this pitch at its lowest RPM.")
                }
            }
            if input.pitch <= 0 { warnings.append("The tap has no pitch, so there is no feed.") }
        } else if let typedFeed = manual.feedRate {
            feed = typedFeed
            chip = rpm > 0 ? input.chip(fromFeedPerRev: typedFeed / rpm) : 0
        } else {
            chip = manual.chip ?? input.chip
            feed = rpm * input.feedPerRev(chip: chip)
            if manual.chip == nil, let machine {
                if machine.maxIPM > 0, feed > machine.maxIPM {
                    chip *= machine.maxIPM / feed
                    feed = machine.maxIPM
                    limited.append(.maxIPM)
                }
                if input.unitPower > 0, let available = SpindlePower.availableHorsepower(machine: machine, rpm: rpm) {
                    let hp = input.removal(feedRate: feed, depth: doc, width: woc) * input.unitPower
                    if hp > available, hp > 0 {
                        let scale = available / hp
                        chip *= scale
                        feed *= scale
                        limited.append(SpindlePower.torqueBound(machine: machine, rpm: rpm) ? .torque : .power)
                    }
                }
            }
        }

        let ipr = rpm > 0 ? feed / rpm : 0
        let removal = input.removal(feedRate: feed, depth: doc, width: woc)
        let hp: Double? = input.unitPower > 0 && input.kind != .tap ? removal * input.unitPower : nil
        let torque = hp.map { SpindlePower.torque(horsepower: $0, rpm: rpm) }
        let available = machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: rpm) }
        let availableTorque = available.map { SpindlePower.torque(horsepower: $0, rpm: rpm) }

        // Typed values past the machine.
        if let machine {
            if machine.limits.maxRPM > 0, rpm > machine.limits.maxRPM + 0.5 {
                warnings.append("RPM is over the machine's max of \(Int(machine.limits.maxRPM.rounded())).")
            }
            if machine.minRPM > 0, rpm > 0, rpm < machine.minRPM - 0.5 {
                warnings.append("RPM is under the machine's min of \(Int(machine.minRPM.rounded())).")
            }
            if machine.maxIPM > 0, feed > machine.maxIPM * 1.0005 {
                warnings.append("Feed is over the machine's max feed rate.")
            }
            if let hp, let available, hp > available * 1.0005 {
                warnings.append(SpindlePower.torqueBound(machine: machine, rpm: rpm)
                    ? "The cut needs more torque than the spindle has at this RPM."
                    : "The cut needs more power than the machine has.")
            }
            if input.kind == .endMill, machine.travelZ > 0, doc > machine.travelZ {
                warnings.append("Depth of cut is more than the Z travel.")
            }
        }
        if input.kind == .endMill, woc > d + 1e-9 { warnings.append("Width of cut is wider than the tool.") }
        if input.surfaceFeetPerMinute <= 0, manual.rpm == nil {
            warnings.append("This material has no surface speed on the tool. Edit the material on the tool, or type an RPM.")
        }

        return MachineCutResult(
            materialRPM: materialRPM,
            materialFeedRate: materialFeed,
            materialChip: materialChip,
            rpm: rpm,
            chip: chip,
            feedPerRev: ipr,
            feedRate: feed,
            depthOfCut: doc,
            widthOfCut: woc,
            surfaceFeetPerMinute: rpm * Double.pi * d / 12,
            removalRate: removal,
            horsepower: hp,
            torque: torque,
            availableHorsepower: available,
            availableTorque: availableTorque,
            limitedBy: limited,
            warnings: warnings
        )
    }
}

// MARK: - Manufacturers

public enum ManufacturerList {
    /// Trims, drops blanks, and removes repeats (ignoring case), sorted A to Z.
    public static func normalized(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in names {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = name.lowercased()
            if seen.insert(key).inserted { result.append(name) }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    public static func contains(_ names: [String], _ name: String) -> Bool {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return names.contains { $0.lowercased() == key }
    }
}

/// The Manufacturer drop-down on My Tools.
public enum ManufacturerFilter: Hashable, Sendable {
    case all
    /// Tools with the manufacturer left blank.
    case unnamed
    case named(String)

    public func matches(_ maker: String) -> Bool {
        let name = maker.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .all: return true
        case .unnamed: return name.isEmpty
        case .named(let wanted): return ManufacturerList.contains([wanted], name)
        }
    }

    public var title: String {
        switch self {
        case .all: return "All"
        case .unnamed: return "Not set"
        case .named(let name): return name
        }
    }

    /// The manufacturers found on these tools, A to Z, then "Not set" when a tool has none.
    /// The current pick stays in the list even when no tool matches it.
    public static func choices(for makers: [String], current: ManufacturerFilter = .all) -> [ManufacturerFilter] {
        var names = makers
        if case .named(let name) = current { names.append(name) }
        var result = ManufacturerList.normalized(names).map(ManufacturerFilter.named)
        if current == .unnamed || makers.contains(where: { ManufacturerFilter.unnamed.matches($0) }) {
            result.append(.unnamed)
        }
        return result
    }
}
