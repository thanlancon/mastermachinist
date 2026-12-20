import Foundation

// MARK: - Turning

/// Rough or finish pass on the lathe. Picking one sets the starting surface speed, feed, and depth of cut,
/// which can then be typed over.
public enum TurningOperation: String, Codable, Sendable, CaseIterable, Identifiable {
    case rough, finish
    public var id: String { rawValue }

    public var title: String { self == .rough ? "Rough" : "Finish" }

    /// Applied to the material's turning surface speed. Finish passes run a little faster.
    public var speedFactor: Double { self == .rough ? 1.0 : 1.2 }

    /// Applied to the material's turning feed per revolution. Finish passes feed at about half.
    public var feedFactor: Double { self == .rough ? 1.0 : 0.5 }

    /// Starting depth of cut per side, inches.
    public var depthOfCut: Double { self == .rough ? 0.100 : 0.025 }
}

/// What the turning calculator starts from. Lengths inches, speed ft/min.
public struct TurningInput: Equatable, Sendable {
    /// Diameter of the part where the cut starts.
    public var diameter: Double
    /// The material's surface speed for this insert and pass.
    public var surfaceFeetPerMinute: Double
    /// The material's feed per revolution for this pass.
    public var feedPerRev: Double
    /// Depth of cut per side (radial).
    public var depthOfCut: Double
    /// Length of the cut along Z. 0 skips the cut time.
    public var lengthOfCut: Double
    /// Insert nose radius. 0 skips the surface finish.
    public var noseRadius: Double
    /// hp per in³/min from the Materials list. 0 skips power and torque.
    public var unitPower: Double

    public init(diameter: Double, surfaceFeetPerMinute: Double, feedPerRev: Double, depthOfCut: Double,
                lengthOfCut: Double = 0, noseRadius: Double = 0, unitPower: Double = 0) {
        self.diameter = diameter
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.feedPerRev = feedPerRev
        self.depthOfCut = depthOfCut
        self.lengthOfCut = lengthOfCut
        self.noseRadius = noseRadius
        self.unitPower = unitPower
    }

    /// The starting values for a material, insert, and pass.
    public static func starting(material: CutMaterialValues, insert: CutToolMaterial, operation: TurningOperation,
                                diameter: Double, lengthOfCut: Double = 0, noseRadius: Double = 0) -> TurningInput {
        let sfm = insert == .carbide ? material.turnCarbideSFM : material.turnHSSSFM
        return TurningInput(
            diameter: diameter,
            surfaceFeetPerMinute: sfm * operation.speedFactor,
            feedPerRev: material.turnFeed * operation.feedFactor,
            depthOfCut: operation.depthOfCut,
            lengthOfCut: lengthOfCut,
            noseRadius: noseRadius,
            unitPower: material.unitPower
        )
    }
}

/// Values typed by hand on the turning screen. Nil means "use the calculated value".
public struct TurningManual: Codable, Equatable, Sendable {
    public var surfaceFeetPerMinute: Double?
    public var rpm: Double?
    public var feedPerRev: Double?
    public var depthOfCut: Double?

    public init(surfaceFeetPerMinute: Double? = nil, rpm: Double? = nil, feedPerRev: Double? = nil, depthOfCut: Double? = nil) {
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.rpm = rpm
        self.feedPerRev = feedPerRev
        self.depthOfCut = depthOfCut
    }

    public var isEmpty: Bool { self == TurningManual() }
}

public struct TurningResult: Equatable, Sendable {
    /// What the material asks for with no machine (the reference values).
    public var materialRPM: Double
    public var materialFeedPerRev: Double

    /// The surface speed asked for (typed, or from the material).
    public var targetSurfaceFeetPerMinute: Double
    /// The surface speed really run at the start diameter (lower when the RPM is held at the machine's max).
    public var surfaceFeetPerMinute: Double
    public var rpm: Double
    public var feedPerRev: Double
    /// Inches per minute.
    public var feedRate: Double
    public var depthOfCut: Double
    /// Diameter after the pass: start diameter − 2 × depth of cut.
    public var finishDiameter: Double
    /// RPM the surface speed needs at the finish diameter (what G96 climbs to), before the machine clamp.
    public var finishRPM: Double

    /// Cubic inches per minute.
    public var removalRate: Double
    public var horsepower: Double?
    public var torque: Double?
    public var availableHorsepower: Double?
    public var availableTorque: Double?

    /// Minutes for one pass over the length of cut. Nil when no length was given.
    public var cutMinutes: Double?
    /// Theoretical surface roughness Ra, inches (f² / 32r). Nil when no nose radius was given.
    public var roughnessRa: Double?

    public var limitedBy: [MachineLimitReason]
    public var warnings: [String]
}

public enum TurningMath {
    /// Theoretical Ra from feed per rev and nose radius: f² / (32 r). Inches in, inches out.
    public static func roughnessRa(feedPerRev f: Double, noseRadius r: Double) -> Double? {
        guard r > 0, f > 0 else { return nil }
        return f * f / (32 * r)
    }

    /// Works out speeds and feeds for one turning pass and fits them to the machine:
    /// - RPM over the machine's max is held at the max (the surface speed drops; feed per rev stays).
    /// - RPM under the min is raised to the min.
    /// - Feed over the max feed rate lowers the feed per rev.
    /// - Power or torque over what the spindle gives at that RPM lowers the feed per rev until the cut fits.
    /// Typed values are kept as typed. A typed RPM wins over a typed surface speed.
    public static func solve(input: TurningInput, machine: MachineProfile?, manual: TurningManual = TurningManual()) -> TurningResult? {
        let d = input.diameter
        guard d > 0, d.isFinite else { return nil }
        var limited: [MachineLimitReason] = []
        var warnings: [String] = []

        let doc = max(0, manual.depthOfCut ?? input.depthOfCut)
        let targetSFM = manual.surfaceFeetPerMinute ?? input.surfaceFeetPerMinute
        let materialRPM = input.surfaceFeetPerMinute > 0 ? (input.surfaceFeetPerMinute * 12 / (Double.pi * d)).rounded() : 0

        // RPM
        var rpm: Double
        if let typed = manual.rpm {
            rpm = typed
        } else {
            rpm = targetSFM > 0 ? (targetSFM * 12 / (Double.pi * d)).rounded() : 0
            if let machine {
                if machine.limits.maxRPM > 0, rpm > machine.limits.maxRPM {
                    rpm = machine.limits.maxRPM
                    limited.append(.maxRPM)
                }
                if machine.minRPM > 0, rpm > 0, rpm < machine.minRPM {
                    rpm = machine.minRPM
                    limited.append(.minRPM)
                    warnings.append("The machine's lowest RPM is faster than this surface speed needs.")
                }
            }
        }
        let sfm = rpm * Double.pi * d / 12

        // Feed
        var ipr = manual.feedPerRev ?? input.feedPerRev
        let meanDiameter = max(0, d - doc)
        func removal(_ ipr: Double) -> Double { Double.pi * meanDiameter * min(doc, d / 2) * ipr * rpm }
        if manual.feedPerRev == nil, let machine, rpm > 0 {
            if machine.maxIPM > 0, ipr * rpm > machine.maxIPM {
                ipr = machine.maxIPM / rpm
                limited.append(.maxIPM)
            }
            if input.unitPower > 0, let available = SpindlePower.availableHorsepower(machine: machine, rpm: rpm) {
                let hp = removal(ipr) * input.unitPower
                if hp > available, hp > 0 {
                    ipr *= available / hp
                    limited.append(SpindlePower.torqueBound(machine: machine, rpm: rpm) ? .torque : .power)
                }
            }
        }
        let feed = ipr * rpm
        let mrr = removal(ipr)
        let hp: Double? = input.unitPower > 0 ? mrr * input.unitPower : nil
        let torque = hp.map { SpindlePower.torque(horsepower: $0, rpm: rpm) }
        let available = machine.flatMap { SpindlePower.availableHorsepower(machine: $0, rpm: rpm) }
        let availableTorque = available.map { SpindlePower.torque(horsepower: $0, rpm: rpm) }

        let finishDiameter = max(0, d - 2 * doc)
        let finishRPM = finishDiameter > 0 && sfm > 0 ? (sfm * 12 / (Double.pi * finishDiameter)).rounded() : 0

        // Cautions.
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
        }
        if doc * 2 >= d { warnings.append("Depth of cut per side is more than the radius.") }
        if input.noseRadius > 0, ipr > input.noseRadius * 2 / 3 {
            warnings.append("Feed per rev is more than 2/3 of the nose radius. The finish will be rough and the insert may chip.")
        }
        if input.noseRadius > 0, doc > 0, doc < input.noseRadius * 2 / 3 {
            warnings.append("Depth of cut is less than 2/3 of the nose radius. The insert may rub and chatter.")
        }
        if targetSFM <= 0, manual.rpm == nil {
            warnings.append("This material has no turning speed for this insert. Type a surface speed, or pick the other insert.")
        }

        return TurningResult(
            materialRPM: materialRPM,
            materialFeedPerRev: input.feedPerRev,
            targetSurfaceFeetPerMinute: targetSFM,
            surfaceFeetPerMinute: sfm,
            rpm: rpm,
            feedPerRev: ipr,
            feedRate: feed,
            depthOfCut: doc,
            finishDiameter: finishDiameter,
            finishRPM: finishRPM,
            removalRate: mrr,
            horsepower: hp,
            torque: torque,
            availableHorsepower: available,
            availableTorque: availableTorque,
            cutMinutes: input.lengthOfCut > 0 && feed > 0 ? input.lengthOfCut / feed : nil,
            roughnessRa: roughnessRa(feedPerRev: ipr, noseRadius: input.noseRadius),
            limitedBy: limited,
            warnings: warnings
        )
    }

    /// The lines to start the cut on a Fanuc-style lathe (Milltronics 9000T too): clamp the top RPM with G50,
    /// constant surface speed with G96, feed per rev with G99. With a typed RPM it is G97 (fixed RPM) instead.
    /// Metric uses m/min and mm/rev.
    public static func program(result: TurningResult, machine: MachineProfile?, unit: UnitSystem, fixedRPM: Bool = false) -> String {
        var lines: [String] = []
        if fixedRPM {
            lines.append("G97 S\(Int(result.rpm.rounded())) M3")
        } else {
            let clamp = machine.map(\.limits.maxRPM) ?? 0
            if clamp > 0 { lines.append("G50 S\(Int(clamp.rounded()))") }
            let sfm = result.targetSurfaceFeetPerMinute
            let speed = unit == .metric ? UnitConversion.metersPerMinute(surfaceFeetPerMinute: sfm) : sfm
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
