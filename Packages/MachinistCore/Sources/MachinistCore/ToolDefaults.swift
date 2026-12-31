import Foundation

/// Starting speeds and feeds for one material on a Library tool, worked out from the Materials list
/// with the same math as the Feeds tab. Every value can be changed afterwards.
public struct ToolSpeedDefaults: Equatable, Sendable {
    public var surfaceFeetPerMinute: Double
    /// End mill: feed per tooth. Drill: feed per revolution. Tap: 0 (the feed is the pitch).
    public var chipInches: Double
    /// End mill: axial depth of cut (1 × D, the Feeds Profile setting).
    public var depthOfCutInches: Double?
    /// End mill: radial width of cut (0.4 × D, the Feeds Profile setting).
    public var widthOfCutInches: Double?
    /// Drill: peck depth (1 × D).
    public var peckInches: Double?

    public init(surfaceFeetPerMinute: Double, chipInches: Double, depthOfCutInches: Double? = nil, widthOfCutInches: Double? = nil, peckInches: Double? = nil) {
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chipInches = chipInches
        self.depthOfCutInches = depthOfCutInches
        self.widthOfCutInches = widthOfCutInches
        self.peckInches = peckInches
    }
}

extension ToolSpeedDefaults {
    /// The same values rounded to what the screens show in `unit`: surface speed to a whole sfm (or m/min),
    /// chip and lengths to 4 decimals in inches (3 in mm). A filled-in value then works out exactly like
    /// typing the number on screen, with no hidden decimals.
    public func shown(in unit: UnitSystem) -> ToolSpeedDefaults {
        ToolSpeedDefaults(
            surfaceFeetPerMinute: ShownNumber.surface(surfaceFeetPerMinute, unit),
            chipInches: ShownNumber.length(chipInches, unit),
            depthOfCutInches: depthOfCutInches.map { ShownNumber.length($0, unit) },
            widthOfCutInches: widthOfCutInches.map { ShownNumber.length($0, unit) },
            peckInches: peckInches.map { ShownNumber.length($0, unit) }
        )
    }
}

/// Rounds a worked-out value to the digits the screens show, so what you see is what is used.
public enum ShownNumber {
    /// Inches in, inches out: rounded to 4 decimals in inches, or to 3 decimals of a millimetre.
    public static func length(_ inches: Double, _ unit: UnitSystem) -> Double {
        guard inches.isFinite else { return inches }
        switch unit {
        case .inch:
            return (inches * 10_000).rounded() / 10_000
        case .metric:
            let mm = (UnitConversion.millimeters(inches: inches) * 1000).rounded() / 1000
            return UnitConversion.inches(millimeters: mm)
        }
    }

    /// ft/min in, ft/min out: a whole sfm, or a whole m/min.
    public static func surface(_ sfm: Double, _ unit: UnitSystem) -> Double {
        guard sfm.isFinite else { return sfm }
        switch unit {
        case .inch:
            return sfm.rounded()
        case .metric:
            return UnitConversion.surfaceFeetPerMinute(metersPerMinute: UnitConversion.metersPerMinute(surfaceFeetPerMinute: sfm).rounded())
        }
    }
}

public enum ToolSpeedDefaultsMath {
    /// The operation a Library end mill starts from.
    public static let millOperation = MillOperation.profiling

    /// Nil when the tool has no size yet. Surface speed is 0 when the material has no speed for this tool material.
    /// Values are rounded to what the screens show in `unit` (see `ToolSpeedDefaults.shown(in:)`).
    public static func defaults(
        kind: ToolKind,
        diameterInches: Double,
        flutes: Int,
        pitchInches: Double,
        toolMaterial: CutToolMaterial,
        material: CutMaterialValues,
        unit: UnitSystem = .inch,
        threadMill: Bool = false,
        type: ToolType = .endMill,
        operation: ToolOperation? = nil
    ) -> ToolSpeedDefaults? {
        exactDefaults(kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches,
                      toolMaterial: toolMaterial, material: material, threadMill: threadMill,
                      type: type, operation: operation)?.shown(in: unit)
    }

    /// The defaults as worked out, before rounding (what versions before 1.33 saved).
    public static func exactDefaults(
        kind: ToolKind,
        diameterInches: Double,
        flutes: Int,
        pitchInches: Double,
        toolMaterial: CutToolMaterial,
        material: CutMaterialValues,
        threadMill: Bool = false,
        type: ToolType = .endMill,
        operation: ToolOperation? = nil
    ) -> ToolSpeedDefaults? {
        if threadMill {
            // A thread mill: the milling speed and the base chip load for its size (no chip thinning,
            // no DOC/WOC). Feed = RPM × flutes × FPT.
            guard diameterInches > 0, diameterInches.isFinite else { return nil }
            let d = diameterInches
            let setup = CutSetup(toolType: .endMill, toolMaterial: toolMaterial, diameter: d, flutes: max(1, flutes),
                                 operation: millOperation, widthOfCut: d / 2, depthOfCut: d)
            guard let result = FeedsSpeedsMath.calculate(setup: setup, material: material) else { return nil }
            return ToolSpeedDefaults(surfaceFeetPerMinute: result.targetSFM, chipInches: result.baseChipLoad)
        }
        if kind == .turning { return turning(toolMaterial: toolMaterial, material: material, operation: operation) }
        guard diameterInches > 0, diameterInches.isFinite else { return nil }
        let d = diameterInches
        switch kind {
        case .endMill:
            // No operation (materials saved before 1.34) starts from Profile.
            let cut = operation ?? .profile
            let woc = cut.startingWidth(type: type, diameter: d)
            let doc = cut.startingDepth(type: type, diameter: d)
            let setup = CutSetup(toolType: .endMill, toolMaterial: toolMaterial, diameter: d, flutes: max(1, flutes),
                                 operation: millOperation, widthOfCut: woc, depthOfCut: doc)
            guard let result = FeedsSpeedsMath.calculate(setup: setup, material: material) else { return nil }
            return ToolSpeedDefaults(surfaceFeetPerMinute: result.targetSFM, chipInches: result.chipLoad * cut.chipFactor,
                                     depthOfCutInches: doc, widthOfCutInches: woc)
        case .drill:
            let setup = CutSetup(toolType: .drill, toolMaterial: toolMaterial, diameter: d, flutes: 2)
            guard let result = FeedsSpeedsMath.calculate(setup: setup, material: material) else { return nil }
            return ToolSpeedDefaults(surfaceFeetPerMinute: result.targetSFM, chipInches: result.targetSFM > 0 ? result.feedPerRev : 0,
                                     peckInches: d)
        case .tap:
            let setup = CutSetup(toolType: .tap, toolMaterial: toolMaterial, diameter: d, flutes: 1, pitch: pitchInches)
            guard let result = FeedsSpeedsMath.calculate(setup: setup, material: material) else { return nil }
            return ToolSpeedDefaults(surfaceFeetPerMinute: result.targetSFM, chipInches: 0)
        case .turning:
            return turning(toolMaterial: toolMaterial, material: material, operation: operation)
        }
    }

    /// Lathe tools: the Materials list turning speed for the insert and its turning feed per revolution,
    /// adjusted for the operation (Finish: 1.2 × speed, half the feed), and the operation's depth of cut.
    /// Surface speed is 0 when the material has no turning speed.
    public static func turning(toolMaterial: CutToolMaterial, material: CutMaterialValues, operation: ToolOperation? = nil) -> ToolSpeedDefaults {
        let sfm = toolMaterial == .hss ? material.turnHSSSFM : material.turnCarbideSFM
        let cut = operation ?? .rough
        return ToolSpeedDefaults(surfaceFeetPerMinute: max(0, sfm) * cut.turningSpeedFactor,
                                 chipInches: sfm > 0 ? max(0, material.turnFeed) * cut.turningFeedFactor : 0,
                                 depthOfCutInches: sfm > 0 ? cut.turningDepth : nil)
    }

    /// The Materials list entry a saved material came from: by its saved id, else by the same name.
    public static func source(id: String, name: String, in book: CutMaterialBook) -> CutMaterial? {
        if !id.isEmpty, let found = book.material(id: id) { return found }
        let wanted = LibraryText.normalize(name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !wanted.isEmpty else { return nil }
        return book.materials.first { LibraryText.normalize($0.values.name) == wanted }
    }

    /// Saved values that are still the unrounded Materials list defaults (filled before 1.33) are rounded to what
    /// the screens show, so the numbers on screen give the RPM and feed. Values the user typed are left alone.
    /// True when something changed.
    @discardableResult
    public static func roundUntouchedDefaults(_ material: inout MaterialSnapshot, exact: ToolSpeedDefaults, unit: UnitSystem) -> Bool {
        let shown = exact.shown(in: unit)
        var changed = false
        func fix(_ value: inout Double, _ exactValue: Double?, _ shownValue: Double?, tolerance: Double) {
            guard let exactValue, let shownValue, value != 0, abs(value - exactValue) <= tolerance, value != shownValue else { return }
            value = shownValue
            changed = true
        }
        fix(&material.surfaceFeetPerMinute, exact.surfaceFeetPerMinute, shown.surfaceFeetPerMinute, tolerance: 1e-6)
        fix(&material.chipInches, exact.chipInches, shown.chipInches, tolerance: 1e-9)
        fix(&material.depthOfCutInches, exact.depthOfCutInches, shown.depthOfCutInches, tolerance: 1e-9)
        fix(&material.widthOfCutInches, exact.widthOfCutInches, shown.widthOfCutInches, tolerance: 1e-9)
        fix(&material.peckInches, exact.peckInches, shown.peckInches, tolerance: 1e-9)
        return changed
    }

    /// Before 1.33 a thread mill fed like a tap (pitch × RPM) and started from the tapping speed with no chip load.
    /// It now feeds by FPT: a speed still at the old tapping default moves to the thread mill default, and an
    /// empty chip load gets the default FPT. A typed speed or chip load is kept. True when something changed.
    @discardableResult
    public static func moveThreadMillToFeedPerTooth(_ material: inout MaterialSnapshot, oldTap: ToolSpeedDefaults?,
                                                   threadMill: ToolSpeedDefaults) -> Bool {
        var changed = false
        if let oldTap, oldTap.surfaceFeetPerMinute > 0, abs(material.surfaceFeetPerMinute - oldTap.surfaceFeetPerMinute) < 1e-6,
           threadMill.surfaceFeetPerMinute > 0 {
            material.surfaceFeetPerMinute = threadMill.surfaceFeetPerMinute
            changed = true
        }
        if material.chipInches <= 0, threadMill.chipInches > 0 {
            material.chipInches = threadMill.chipInches
            changed = true
        }
        return changed
    }
}
