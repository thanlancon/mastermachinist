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

public enum ToolSpeedDefaultsMath {
    /// The operation a Library end mill starts from.
    public static let millOperation = MillOperation.profiling

    /// Nil when the tool has no size yet. Surface speed is 0 when the material has no speed for this tool material.
    public static func defaults(
        kind: ToolKind,
        diameterInches: Double,
        flutes: Int,
        pitchInches: Double,
        toolMaterial: CutToolMaterial,
        material: CutMaterialValues
    ) -> ToolSpeedDefaults? {
        if kind == .turning { return turning(toolMaterial: toolMaterial, material: material) }
        guard diameterInches > 0, diameterInches.isFinite else { return nil }
        let d = diameterInches
        switch kind {
        case .endMill:
            let woc = d * millOperation.widthFraction
            let doc = d * millOperation.depthFraction
            let setup = CutSetup(toolType: .endMill, toolMaterial: toolMaterial, diameter: d, flutes: max(1, flutes),
                                 operation: millOperation, widthOfCut: woc, depthOfCut: doc)
            guard let result = FeedsSpeedsMath.calculate(setup: setup, material: material) else { return nil }
            return ToolSpeedDefaults(surfaceFeetPerMinute: result.targetSFM, chipInches: result.chipLoad,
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
            return turning(toolMaterial: toolMaterial, material: material)
        }
    }

    /// Lathe tools: the Materials list turning speed for the insert, its turning feed per revolution,
    /// and 0.100 in depth of cut. Surface speed is 0 when the material has no turning speed.
    public static func turning(toolMaterial: CutToolMaterial, material: CutMaterialValues) -> ToolSpeedDefaults {
        let sfm = toolMaterial == .hss ? material.turnHSSSFM : material.turnCarbideSFM
        return ToolSpeedDefaults(surfaceFeetPerMinute: max(0, sfm), chipInches: sfm > 0 ? max(0, material.turnFeed) : 0,
                                 depthOfCutInches: sfm > 0 ? 0.1 : nil)
    }

    /// The Materials list entry a saved material came from: by its saved id, else by the same name.
    public static func source(id: String, name: String, in book: CutMaterialBook) -> CutMaterial? {
        if !id.isEmpty, let found = book.material(id: id) { return found }
        let wanted = LibraryText.normalize(name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !wanted.isEmpty else { return nil }
        return book.materials.first { LibraryText.normalize($0.values.name) == wanted }
    }
}
