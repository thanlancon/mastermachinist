import Foundation

// MARK: - Material values

/// Every value one material carries in the Feeds calculator. All lengths are inches,
/// all speeds surface feet per minute. Every field can be edited, and each material
/// can be put back to the values it shipped with (or, for a custom material, the
/// values it was made with).
public struct CutMaterialValues: Codable, Equatable, Sendable {
    public var name: String
    public var group: String
    public var hardness: String
    /// Milling surface speed with a carbide tool.
    public var millCarbideSFM: Double
    /// Milling surface speed with an HSS tool. 0 means HSS is not suited.
    public var millHSSSFM: Double
    /// Milling chip load per tooth for a 1/2 inch tool. Other sizes scale from it.
    public var millChipAtHalfInch: Double
    public var drillCarbideSFM: Double
    public var drillHSSSFM: Double
    /// Drill feed per revolution for a 1/2 inch drill. Other sizes scale from it.
    public var drillFeedAtHalfInch: Double
    /// Tapping surface speed (HSS or HSS-E tap; carbide taps run about 2x).
    public var tapSFM: Double
    public var turnCarbideSFM: Double
    public var turnHSSSFM: Double
    /// Turning feed per revolution.
    public var turnFeed: Double
    /// Unit power: horsepower per cubic inch per minute removed.
    public var unitPower: Double
    /// Coolant and tool tips.
    public var notes: String

    public init(
        name: String,
        group: String,
        hardness: String = "",
        millCarbideSFM: Double,
        millHSSSFM: Double,
        millChipAtHalfInch: Double,
        drillCarbideSFM: Double,
        drillHSSSFM: Double,
        drillFeedAtHalfInch: Double,
        tapSFM: Double,
        turnCarbideSFM: Double,
        turnHSSSFM: Double,
        turnFeed: Double,
        unitPower: Double,
        notes: String = ""
    ) {
        self.name = name
        self.group = group
        self.hardness = hardness
        self.millCarbideSFM = millCarbideSFM
        self.millHSSSFM = millHSSSFM
        self.millChipAtHalfInch = millChipAtHalfInch
        self.drillCarbideSFM = drillCarbideSFM
        self.drillHSSSFM = drillHSSSFM
        self.drillFeedAtHalfInch = drillFeedAtHalfInch
        self.tapSFM = tapSFM
        self.turnCarbideSFM = turnCarbideSFM
        self.turnHSSSFM = turnHSSSFM
        self.turnFeed = turnFeed
        self.unitPower = unitPower
        self.notes = notes
    }

    /// The numeric fields, for editors and per-field restore.
    public enum Field: String, CaseIterable, Codable, Sendable {
        case millCarbideSFM, millHSSSFM, millChipAtHalfInch
        case drillCarbideSFM, drillHSSSFM, drillFeedAtHalfInch
        case tapSFM
        case turnCarbideSFM, turnHSSSFM, turnFeed
        case unitPower
    }

    public subscript(field: Field) -> Double {
        get {
            switch field {
            case .millCarbideSFM: return millCarbideSFM
            case .millHSSSFM: return millHSSSFM
            case .millChipAtHalfInch: return millChipAtHalfInch
            case .drillCarbideSFM: return drillCarbideSFM
            case .drillHSSSFM: return drillHSSSFM
            case .drillFeedAtHalfInch: return drillFeedAtHalfInch
            case .tapSFM: return tapSFM
            case .turnCarbideSFM: return turnCarbideSFM
            case .turnHSSSFM: return turnHSSSFM
            case .turnFeed: return turnFeed
            case .unitPower: return unitPower
            }
        }
        set {
            switch field {
            case .millCarbideSFM: millCarbideSFM = newValue
            case .millHSSSFM: millHSSSFM = newValue
            case .millChipAtHalfInch: millChipAtHalfInch = newValue
            case .drillCarbideSFM: drillCarbideSFM = newValue
            case .drillHSSSFM: drillHSSSFM = newValue
            case .drillFeedAtHalfInch: drillFeedAtHalfInch = newValue
            case .tapSFM: tapSFM = newValue
            case .turnCarbideSFM: turnCarbideSFM = newValue
            case .turnHSSSFM: turnHSSSFM = newValue
            case .turnFeed: turnFeed = newValue
            case .unitPower: unitPower = newValue
            }
        }
    }

    /// The fields that differ from `other` (text fields included as names).
    public func changedFields(from other: CutMaterialValues) -> Set<String> {
        var changed = Set<String>()
        for field in Field.allCases where abs(self[field] - other[field]) > 1e-12 {
            changed.insert(field.rawValue)
        }
        if name != other.name { changed.insert("name") }
        if group != other.group { changed.insert("group") }
        if hardness != other.hardness { changed.insert("hardness") }
        if notes != other.notes { changed.insert("notes") }
        return changed
    }
}

/// One material as the calculator sees it: its current values, and the values Restore puts back.
public struct CutMaterial: Identifiable, Equatable, Sendable {
    public var id: String
    public var isCustom: Bool
    public var values: CutMaterialValues
    public var defaults: CutMaterialValues

    public var isModified: Bool { values != defaults }
}

// MARK: - Shipped library

/// Starting values for common shop materials. They are general starting points for
/// coated carbide and HSS tools in a rigid setup, not a tool maker's data, and every
/// one can be edited in the app.
public enum CutMaterialLibrary {
    public static let revision = 1

    public static let groups = [
        "Aluminum", "Steels", "Stainless", "Cast iron", "Titanium", "Nickel alloys",
        "Brass, bronze, copper", "Plastics", "Wood and composites",
    ]

    private static func m(
        _ id: String, _ group: String, _ name: String, _ hardness: String,
        mill: (Double, Double, Double),
        drill: (Double, Double, Double),
        tap: Double,
        turn: (Double, Double, Double),
        kp: Double,
        _ notes: String
    ) -> (String, CutMaterialValues) {
        (id, CutMaterialValues(
            name: name, group: group, hardness: hardness,
            millCarbideSFM: mill.0, millHSSSFM: mill.1, millChipAtHalfInch: mill.2,
            drillCarbideSFM: drill.0, drillHSSSFM: drill.1, drillFeedAtHalfInch: drill.2,
            tapSFM: tap,
            turnCarbideSFM: turn.0, turnHSSSFM: turn.1, turnFeed: turn.2,
            unitPower: kp, notes: notes
        ))
    }

    /// (id, values). The id never changes, so edits survive renames and app updates.
    public static let presets: [(String, CutMaterialValues)] = [
        m("al-6061", "Aluminum", "Aluminum 6061-T6", "95 HB",
          mill: (1000, 400, 0.0040), drill: (400, 250, 0.0080), tap: 60, turn: (1200, 600, 0.010), kp: 0.30,
          "Sharp uncoated, ZrN, or DLC carbide, 2 or 3 flutes. Flood or mist so chips don't weld to the tool."),
        m("al-7075", "Aluminum", "Aluminum 7075-T6", "150 HB",
          mill: (900, 350, 0.0040), drill: (350, 220, 0.0080), tap: 50, turn: (1100, 500, 0.010), kp: 0.35,
          "Machines cleaner than 6061. Polished flutes, flood or mist."),
        m("al-2024", "Aluminum", "Aluminum 2024-T3", "120 HB",
          mill: (900, 350, 0.0040), drill: (350, 220, 0.0080), tap: 50, turn: (1100, 500, 0.010), kp: 0.35,
          "Same tools as 6061. Clear chips from deep pockets."),
        m("al-cast", "Aluminum", "Cast aluminum (A356)", "80 HB",
          mill: (800, 300, 0.0035), drill: (300, 200, 0.0070), tap: 40, turn: (900, 400, 0.010), kp: 0.30,
          "Silicon wears edges: coated or diamond carbide lasts longer."),

        m("st-1018", "Steels", "1018 mild steel", "126 HB",
          mill: (400, 100, 0.0025), drill: (250, 80, 0.0060), tap: 35, turn: (600, 120, 0.010), kp: 1.0,
          "TiAlN or AlTiN carbide. Flood coolant for drilling and tapping."),
        m("st-1045", "Steels", "1045 medium carbon", "170 HB",
          mill: (350, 90, 0.0022), drill: (220, 70, 0.0055), tap: 30, turn: (500, 100, 0.009), kp: 1.1,
          "TiAlN carbide. Flood coolant."),
        m("st-4140-ann", "Steels", "4140 annealed", "200 HB",
          mill: (300, 70, 0.0020), drill: (200, 60, 0.0050), tap: 25, turn: (450, 90, 0.008), kp: 1.2,
          "AlTiN carbide. Flood coolant or air blast for HSM."),
        m("st-4140-ph", "Steels", "4140 pre-hard", "28-32 HRC",
          mill: (250, 50, 0.0018), drill: (160, 45, 0.0045), tap: 20, turn: (350, 70, 0.008), kp: 1.4,
          "AlTiN carbide. Keep chips moving; air blast suits adaptive paths."),
        m("st-a2", "Steels", "A2 tool steel, annealed", "225 HB",
          mill: (250, 50, 0.0018), drill: (150, 40, 0.0040), tap: 15, turn: (350, 60, 0.007), kp: 1.3,
          "AlTiN carbide. Light radial cuts with chip thinning work well."),
        m("st-d2", "Steels", "D2 tool steel, annealed", "250 HB",
          mill: (200, 40, 0.0015), drill: (120, 30, 0.0035), tap: 12, turn: (300, 50, 0.006), kp: 1.4,
          "Abrasive. AlTiN carbide, conservative speeds."),
        m("st-hard", "Steels", "Hardened steel", "45-55 HRC",
          mill: (150, 0, 0.0010), drill: (80, 0, 0.0020), tap: 0, turn: (250, 0, 0.004), kp: 1.8,
          "Carbide only (AlTiN or nACo). Light radial cuts, air blast, no HSS. Tapping not advised."),

        m("ss-303", "Stainless", "303 stainless", "160 HB",
          mill: (350, 90, 0.0020), drill: (200, 60, 0.0050), tap: 25, turn: (500, 100, 0.008), kp: 1.2,
          "Free machining. TiAlN carbide, flood coolant."),
        m("ss-304", "Stainless", "304 stainless", "150 HB",
          mill: (300, 60, 0.0018), drill: (150, 45, 0.0040), tap: 15, turn: (400, 80, 0.008), kp: 1.4,
          "Work hardens: keep a steady feed and never dwell. Flood coolant."),
        m("ss-316", "Stainless", "316 stainless", "160 HB",
          mill: (275, 55, 0.0018), drill: (140, 40, 0.0040), tap: 15, turn: (375, 75, 0.008), kp: 1.4,
          "Gummy and work hardens. Sharp coated carbide, steady feed, flood coolant."),
        m("ss-174", "Stainless", "17-4 PH stainless", "30-35 HRC",
          mill: (250, 50, 0.0016), drill: (120, 35, 0.0035), tap: 12, turn: (350, 60, 0.007), kp: 1.4,
          "AlTiN carbide. Flood coolant, rigid setup."),

        m("ci-gray", "Cast iron", "Gray cast iron", "200 HB",
          mill: (350, 80, 0.0025), drill: (250, 70, 0.0070), tap: 30, turn: (500, 100, 0.010), kp: 0.8,
          "Usually run dry with dust extraction. Coated carbide."),
        m("ci-ductile", "Cast iron", "Ductile cast iron", "180 HB",
          mill: (300, 70, 0.0022), drill: (200, 60, 0.0060), tap: 25, turn: (450, 90, 0.010), kp: 1.0,
          "Coated carbide. Dry or flood."),

        m("ti-gr2", "Titanium", "Titanium Grade 2", "200 HB",
          mill: (225, 50, 0.0020), drill: (100, 30, 0.0040), tap: 15, turn: (300, 60, 0.007), kp: 1.1,
          "Sharp TiAlN carbide, heavy steady chip, lots of coolant. Don't let the tool rub."),
        m("ti-64", "Titanium", "Ti-6Al-4V (Grade 5)", "36 HRC",
          mill: (175, 35, 0.0018), drill: (80, 25, 0.0035), tap: 10, turn: (225, 45, 0.006), kp: 1.2,
          "Low speed, steady feed, high-pressure flood. Light radial cuts with chip thinning."),

        m("ni-718", "Nickel alloys", "Inconel 718", "40 HRC",
          mill: (90, 15, 0.0012), drill: (50, 10, 0.0025), tap: 6, turn: (120, 20, 0.005), kp: 2.0,
          "Carbide or ceramic. Never dwell; it work hardens fast. High-pressure coolant."),
        m("ni-625", "Nickel alloys", "Inconel 625", "30 HRC",
          mill: (100, 18, 0.0012), drill: (55, 12, 0.0025), tap: 7, turn: (130, 25, 0.005), kp: 2.0,
          "Sharp coated carbide, steady feed, flood coolant."),

        m("cu-360", "Brass, bronze, copper", "360 brass", "80 HB",
          mill: (800, 300, 0.0040), drill: (400, 200, 0.0080), tap: 80, turn: (1000, 300, 0.010), kp: 0.6,
          "Zero or neutral rake so drills don't grab. Often run dry."),
        m("cu-932", "Brass, bronze, copper", "932 bearing bronze", "65 HB",
          mill: (500, 200, 0.0030), drill: (300, 120, 0.0070), tap: 50, turn: (700, 220, 0.009), kp: 0.7,
          "Sharp uncoated carbide. Light coolant."),
        m("cu-110", "Brass, bronze, copper", "Copper C110", "45 HB",
          mill: (500, 150, 0.0025), drill: (250, 100, 0.0060), tap: 40, turn: (700, 200, 0.008), kp: 0.9,
          "Gummy: sharp polished uncoated carbide and plenty of lubricant."),

        m("pl-delrin", "Plastics", "Delrin / acetal", "",
          mill: (1000, 500, 0.0050), drill: (400, 250, 0.0100), tap: 50, turn: (1000, 600, 0.012), kp: 0.10,
          "Sharp 1 or 2 flute tools. Air blast to clear chips."),
        m("pl-nylon", "Plastics", "Nylon", "",
          mill: (800, 400, 0.0040), drill: (350, 200, 0.0080), tap: 50, turn: (900, 500, 0.010), kp: 0.10,
          "Sharp tools and big chips so heat leaves with the chip."),
        m("pl-acrylic", "Plastics", "Acrylic", "",
          mill: (800, 400, 0.0035), drill: (300, 200, 0.0060), tap: 40, turn: (800, 400, 0.008), kp: 0.10,
          "Single flute, air or mist to stop melting and cracking."),
        m("pl-pc", "Plastics", "Polycarbonate", "",
          mill: (900, 450, 0.0040), drill: (350, 200, 0.0080), tap: 50, turn: (900, 500, 0.010), kp: 0.10,
          "Sharp tools, keep it cool."),
        m("pl-peek", "Plastics", "PEEK", "",
          mill: (600, 300, 0.0030), drill: (300, 150, 0.0060), tap: 30, turn: (700, 350, 0.008), kp: 0.15,
          "Sharp carbide. Anneal before and after heavy cuts."),
        m("pl-uhmw", "Plastics", "UHMW", "",
          mill: (1000, 500, 0.0050), drill: (400, 250, 0.0100), tap: 50, turn: (1000, 600, 0.012), kp: 0.08,
          "Very sharp single flute. Clamp lightly; it moves."),

        m("wd-hard", "Wood and composites", "Hardwood", "",
          mill: (1500, 800, 0.0060), drill: (500, 300, 0.0120), tap: 0, turn: (1000, 600, 0.015), kp: 0.05,
          "Upcut or compression bits. Dust extraction."),
        m("wd-mdf", "Wood and composites", "MDF / plywood", "",
          mill: (1500, 800, 0.0060), drill: (500, 300, 0.0120), tap: 0, turn: (1000, 600, 0.015), kp: 0.05,
          "Compression bits for clean edges. Dust extraction."),
        m("cp-g10", "Wood and composites", "G10 / FR4", "",
          mill: (500, 0, 0.0020), drill: (250, 0, 0.0040), tap: 0, turn: (500, 0, 0.006), kp: 0.40,
          "Abrasive and the dust is hazardous. Diamond-coated carbide and a vacuum."),
        m("cp-carbon", "Wood and composites", "Carbon fiber", "",
          mill: (600, 0, 0.0020), drill: (300, 0, 0.0040), tap: 0, turn: (600, 0, 0.006), kp: 0.40,
          "Diamond-coated compression tools. Vacuum the dust; it conducts electricity."),
    ]

    public static func preset(id: String) -> CutMaterialValues? {
        presets.first { $0.0 == id }?.1
    }
}

// MARK: - User edits

/// A material the user made. `original` is what Restore puts back.
public struct CustomCutMaterial: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var values: CutMaterialValues
    public var original: CutMaterialValues

    public init(id: String = "custom-" + UUID().uuidString, values: CutMaterialValues) {
        self.id = id
        self.values = values
        self.original = values
    }
}

/// The user's edits on top of the shipped library, saved as JSON.
public struct CutMaterialBook: Codable, Equatable, Sendable {
    /// Edited shipped materials, by preset id. A preset with no entry uses its shipped values.
    public var overrides: [String: CutMaterialValues]
    public var customs: [CustomCutMaterial]

    public init(overrides: [String: CutMaterialValues] = [:], customs: [CustomCutMaterial] = []) {
        self.overrides = overrides
        self.customs = customs
    }

    public var materials: [CutMaterial] {
        let shipped = CutMaterialLibrary.presets.map { id, defaults in
            CutMaterial(id: id, isCustom: false, values: overrides[id] ?? defaults, defaults: defaults)
        }
        let mine = customs.map { CutMaterial(id: $0.id, isCustom: true, values: $0.values, defaults: $0.original) }
        return shipped + mine
    }

    public func material(id: String) -> CutMaterial? {
        materials.first { $0.id == id }
    }

    /// Saves new values. Values equal to the defaults clear the override.
    public mutating func set(_ values: CutMaterialValues, for id: String) {
        if let defaults = CutMaterialLibrary.preset(id: id) {
            overrides[id] = values == defaults ? nil : values
        } else if let index = customs.firstIndex(where: { $0.id == id }) {
            customs[index].values = values
        }
    }

    /// Puts one material back to its defaults.
    public mutating func restore(id: String) {
        if CutMaterialLibrary.preset(id: id) != nil {
            overrides[id] = nil
        } else if let index = customs.firstIndex(where: { $0.id == id }) {
            customs[index].values = customs[index].original
        }
    }

    /// Puts one field of one material back to its default.
    public mutating func restore(field: CutMaterialValues.Field, id: String) {
        guard let material = material(id: id) else { return }
        var values = material.values
        values[field] = material.defaults[field]
        set(values, for: id)
    }

    /// Puts every shipped material back. Custom materials go back to how they were made.
    public mutating func restoreAll() {
        overrides = [:]
        for index in customs.indices { customs[index].values = customs[index].original }
    }

    /// Adds a material copied from `base`, and returns its id.
    @discardableResult
    public mutating func addCustom(from base: CutMaterialValues, name: String) -> String {
        var values = base
        values.name = name
        values.group = "Custom"
        let item = CustomCutMaterial(values: values)
        customs.append(item)
        return item.id
    }

    public mutating func deleteCustom(id: String) {
        customs.removeAll { $0.id == id }
    }

    public static func decode(_ data: Data?) -> CutMaterialBook {
        guard let data, let book = try? JSONDecoder().decode(CutMaterialBook.self, from: data) else {
            return CutMaterialBook()
        }
        return book
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }
}

// MARK: - Calculator

public enum CutToolType: String, Codable, Sendable, CaseIterable, Identifiable {
    case endMill, ballMill, faceMill, drill, tap, turning
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .endMill: return "End mill"
        case .ballMill: return "Ball end mill"
        case .faceMill: return "Face mill"
        case .drill: return "Drill"
        case .tap: return "Tap"
        case .turning: return "Lathe insert"
        }
    }

    public var isMilling: Bool { self == .endMill || self == .ballMill || self == .faceMill }
}

public enum CutToolMaterial: String, Codable, Sendable, CaseIterable, Identifiable {
    case carbide, hss
    public var id: String { rawValue }
    public var title: String { self == .carbide ? "Carbide" : "HSS" }
}

/// Milling operations. Picking one fills a typical width and depth of cut, which can then be edited.
public enum MillOperation: String, Codable, Sendable, CaseIterable, Identifiable {
    case slotting, profiling, adaptive, finishing
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .slotting: return "Slot"
        case .profiling: return "Profile"
        case .adaptive: return "Adaptive"
        case .finishing: return "Finish"
        }
    }

    /// Typical width of cut as a fraction of the tool diameter.
    public var widthFraction: Double {
        switch self {
        case .slotting: return 1.0
        case .profiling: return 0.4
        case .adaptive: return 0.1
        case .finishing: return 0.05
        }
    }

    /// Typical depth of cut as a fraction of the tool diameter.
    public var depthFraction: Double {
        switch self {
        case .slotting: return 0.5
        case .profiling: return 1.0
        case .adaptive: return 2.0
        case .finishing: return 1.0
        }
    }
}

public enum CutAggression: String, Codable, Sendable, CaseIterable, Identifiable {
    case conservative, normal, aggressive
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .conservative: return "Conservative"
        case .normal: return "Normal"
        case .aggressive: return "Aggressive"
        }
    }

    /// Applied to both surface speed and chip load.
    public var factor: Double {
        switch self {
        case .conservative: return 0.8
        case .normal: return 1.0
        case .aggressive: return 1.2
        }
    }
}

/// Everything the calculator needs. Lengths are inches.
public struct CutSetup: Codable, Equatable, Sendable {
    public var materialID: String
    public var toolType: CutToolType
    public var toolMaterial: CutToolMaterial
    /// Tool diameter; for turning, the work diameter; for a tap, the major diameter.
    public var diameter: Double
    public var flutes: Int
    public var operation: MillOperation
    /// Radial width of cut (milling).
    public var widthOfCut: Double
    /// Axial depth of cut (milling) or depth of cut per side (turning).
    public var depthOfCut: Double
    /// Tap pitch.
    public var pitch: Double
    public var aggression: CutAggression

    public init(
        materialID: String = "al-6061",
        toolType: CutToolType = .endMill,
        toolMaterial: CutToolMaterial = .carbide,
        diameter: Double = 0.5,
        flutes: Int = 3,
        operation: MillOperation = .profiling,
        widthOfCut: Double = 0.2,
        depthOfCut: Double = 0.5,
        pitch: Double = 0,
        aggression: CutAggression = .normal
    ) {
        self.materialID = materialID
        self.toolType = toolType
        self.toolMaterial = toolMaterial
        self.diameter = diameter
        self.flutes = flutes
        self.operation = operation
        self.widthOfCut = widthOfCut
        self.depthOfCut = depthOfCut
        self.pitch = pitch
        self.aggression = aggression
    }
}

/// The machine the numbers must fit. 0 means no limit.
public struct MachineLimits: Codable, Equatable, Sendable {
    public var maxRPM: Double
    public var maxHorsepower: Double

    public init(maxRPM: Double = 0, maxHorsepower: Double = 0) {
        self.maxRPM = maxRPM
        self.maxHorsepower = maxHorsepower
    }
}

public struct CutResult: Equatable, Sendable {
    /// Surface speed from the material, after the aggression factor.
    public var targetSFM: Double
    /// Surface speed actually run (lower than target if RPM was clamped).
    public var actualSFM: Double
    public var rpm: Int
    public var rpmClamped: Bool
    /// Diameter used for the speed: the ball's cutting diameter at depth for a ball end mill.
    public var effectiveDiameter: Double
    /// Chip load per tooth before chip thinning (milling).
    public var baseChipLoad: Double
    /// Chip load to program after chip thinning (milling).
    public var chipLoad: Double
    /// Radial chip thinning factor (1 when none).
    public var chipThinningFactor: Double
    /// Feed per revolution.
    public var feedPerRev: Double
    /// Feed rate, inches per minute.
    public var feedRate: Double
    /// Cubic inches per minute.
    public var removalRate: Double
    /// Horsepower at the cutter.
    public var horsepower: Double
    public var warnings: [String]
}

public enum FeedsSpeedsMath {
    public static let horsepowerToKilowatts = 0.745699872
    public static let cubicCentimetersPerCubicInch = 16.387064

    /// How chip load and drill feed scale with size, relative to a 1/2 inch tool:
    /// in proportion below 1/2 inch, then more slowly (power 0.75) above it.
    public static func sizeFactor(diameter: Double) -> Double {
        guard diameter > 0, diameter.isFinite else { return 0 }
        let ratio = diameter / 0.5
        return ratio <= 1 ? ratio : pow(ratio, 0.75)
    }

    /// Radial chip thinning: when the width of cut is under half the diameter, the chip is thinner
    /// than the feed per tooth, so the feed per tooth goes up by D / (2·√(WOC·D − WOC²)). Capped at 5.
    public static func chipThinningFactor(diameter: Double, widthOfCut: Double) -> Double {
        guard diameter > 0, widthOfCut > 0, widthOfCut < diameter / 2 else { return 1 }
        let root = (widthOfCut * diameter - widthOfCut * widthOfCut).squareRoot()
        guard root > 0 else { return 1 }
        return min(5, diameter / (2 * root))
    }

    /// The cutting diameter of a ball end mill at an axial depth: 2·√(D·ap − ap²). Full diameter at ap ≥ D/2.
    public static func ballEffectiveDiameter(diameter: Double, depth: Double) -> Double {
        guard diameter > 0 else { return 0 }
        guard depth > 0, depth < diameter / 2 else { return diameter }
        return 2 * (diameter * depth - depth * depth).squareRoot()
    }

    public static func calculate(setup: CutSetup, material: CutMaterialValues, machine: MachineLimits = MachineLimits()) -> CutResult? {
        let d = setup.diameter
        guard d > 0, d.isFinite else { return nil }
        let k = setup.aggression.factor
        let carbide = setup.toolMaterial == .carbide
        var warnings: [String] = []

        // Surface speed
        let baseSFM: Double
        switch setup.toolType {
        case .endMill, .ballMill, .faceMill:
            baseSFM = carbide ? material.millCarbideSFM : material.millHSSSFM
        case .drill:
            baseSFM = carbide ? material.drillCarbideSFM : material.drillHSSSFM
        case .tap:
            baseSFM = carbide ? material.tapSFM * 2 : material.tapSFM
        case .turning:
            baseSFM = carbide ? material.turnCarbideSFM : material.turnHSSSFM
        }
        if baseSFM <= 0 {
            warnings.append(setup.toolType == .tap
                ? "This material has no tapping speed. Enter one in the material to use it."
                : "This material has no \(setup.toolMaterial.title) speed for this tool. Enter one in the material, or switch tool material.")
            return CutResult(targetSFM: 0, actualSFM: 0, rpm: 0, rpmClamped: false, effectiveDiameter: d,
                             baseChipLoad: 0, chipLoad: 0, chipThinningFactor: 1, feedPerRev: 0, feedRate: 0,
                             removalRate: 0, horsepower: 0, warnings: warnings)
        }
        // A tap runs the same speed whatever the aggression; it must follow the pitch.
        let targetSFM = setup.toolType == .tap ? baseSFM : baseSFM * k

        let effective = setup.toolType == .ballMill
            ? ballEffectiveDiameter(diameter: d, depth: setup.depthOfCut)
            : d
        var rpmExact = targetSFM * 12 / (Double.pi * effective)
        var clamped = false
        if machine.maxRPM > 0, rpmExact > machine.maxRPM {
            rpmExact = machine.maxRPM
            clamped = true
            warnings.append("RPM is held at the machine's maximum. Feed is scaled to keep the chip load.")
        }
        let rpm = Int(rpmExact.rounded(.toNearestOrAwayFromZero))
        let rpmD = Double(rpm)
        let actualSFM = rpmD * Double.pi * effective / 12

        var baseChip = 0.0
        var chip = 0.0
        var thinning = 1.0
        var ipr = 0.0
        var mrr = 0.0

        switch setup.toolType {
        case .endMill, .ballMill, .faceMill:
            let flutes = max(1, setup.flutes)
            baseChip = material.millChipAtHalfInch * sizeFactor(diameter: d) * k
            let woc = setup.widthOfCut
            if setup.toolType != .ballMill {
                thinning = chipThinningFactor(diameter: d, widthOfCut: woc)
            }
            chip = baseChip * thinning
            ipr = chip * Double(flutes)
            if woc > d + 1e-9, setup.toolType != .faceMill {
                warnings.append("Width of cut is wider than the tool.")
            }
            if setup.toolType == .endMill, setup.depthOfCut > 3 * d {
                warnings.append("Depth of cut is over 3 × diameter. Check tool stick-out and deflection.")
            }
            if thinning >= 5 {
                warnings.append("Very light width of cut: chip thinning is capped at 5×.")
            }
        case .drill:
            ipr = material.drillFeedAtHalfInch * sizeFactor(diameter: d) * k
        case .tap:
            ipr = setup.pitch
            if setup.pitch <= 0 { warnings.append("Enter the thread pitch to get the tap feed.") }
        case .turning:
            ipr = material.turnFeed * k
        }

        let ipm = ipr * rpmD
        switch setup.toolType {
        case .endMill, .ballMill, .faceMill:
            mrr = max(0, min(setup.widthOfCut, setup.toolType == .faceMill ? setup.widthOfCut : d)) * max(0, setup.depthOfCut) * ipm
        case .drill:
            mrr = Double.pi * d * d / 4 * ipm
        case .tap:
            mrr = 0
        case .turning:
            // 12 · SFM · feed · depth of cut, using the speed actually run.
            mrr = 12 * actualSFM * ipr * max(0, setup.depthOfCut)
            if setup.depthOfCut * 2 >= d { warnings.append("Depth of cut per side is more than the radius.") }
        }
        let hp = mrr * max(0, material.unitPower)
        if machine.maxHorsepower > 0, hp > machine.maxHorsepower {
            warnings.append("Needs more power than the machine has. Lower the depth or width of cut.")
        } else if machine.maxHorsepower > 0, hp > machine.maxHorsepower * 0.8 {
            warnings.append("Over 80% of the machine's power.")
        }

        return CutResult(
            targetSFM: targetSFM, actualSFM: actualSFM, rpm: rpm, rpmClamped: clamped,
            effectiveDiameter: effective, baseChipLoad: baseChip, chipLoad: chip,
            chipThinningFactor: thinning, feedPerRev: ipr, feedRate: ipm,
            removalRate: mrr, horsepower: hp, warnings: warnings
        )
    }
}

// MARK: - Machines and saved setups

/// A machine in the Machines library. Max RPM and horsepower live in `limits` (what the Feeds calculator checks).
/// Every other field was added in 1.20 and reads as 0 or empty from older data. 0 means not set (no limit).
public struct MachineProfile: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var limits: MachineLimits
    public var type: MachineType
    public var minRPM: Double
    /// Max feed rate, inches per minute.
    public var maxIPM: Double
    /// Peak spindle torque, ft-lb.
    public var peakTorque: Double
    /// The RPM where the peak torque ends (base speed). Above it the spindle holds constant power.
    public var peakTorqueRPM: Double
    public var spindleTaper: String
    /// Travels, inches.
    public var travelX: Double
    public var travelY: Double
    public var travelZ: Double
    public var notes: String

    public init(
        id: String = UUID().uuidString,
        name: String,
        limits: MachineLimits = MachineLimits(),
        type: MachineType = .vmc,
        minRPM: Double = 0,
        maxIPM: Double = 0,
        peakTorque: Double = 0,
        peakTorqueRPM: Double = 0,
        spindleTaper: String = "",
        travelX: Double = 0,
        travelY: Double = 0,
        travelZ: Double = 0,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.limits = limits
        self.type = type
        self.minRPM = minRPM
        self.maxIPM = maxIPM
        self.peakTorque = peakTorque
        self.peakTorqueRPM = peakTorqueRPM
        self.spindleTaper = spindleTaper
        self.travelX = travelX
        self.travelY = travelY
        self.travelZ = travelZ
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, name, limits, type, minRPM, maxIPM, peakTorque, peakTorqueRPM, spindleTaper, travelX, travelY, travelZ, notes
    }

    /// Max RPM and horsepower written straight on the machine, as in the sample files.
    private enum FlatKeys: String, CodingKey { case maxRPM, horsepower }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let flat = try decoder.container(keyedBy: FlatKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        limits = try c.decodeIfPresent(MachineLimits.self, forKey: .limits)
            ?? MachineLimits(maxRPM: try flat.decodeIfPresent(Double.self, forKey: .maxRPM) ?? 0,
                             maxHorsepower: try flat.decodeIfPresent(Double.self, forKey: .horsepower) ?? 0)
        type = MachineType(text: (try? c.decodeIfPresent(String.self, forKey: .type)) ?? "") ?? .vmc
        minRPM = try c.decodeIfPresent(Double.self, forKey: .minRPM) ?? 0
        maxIPM = try c.decodeIfPresent(Double.self, forKey: .maxIPM) ?? 0
        peakTorque = try c.decodeIfPresent(Double.self, forKey: .peakTorque) ?? 0
        peakTorqueRPM = try c.decodeIfPresent(Double.self, forKey: .peakTorqueRPM) ?? 0
        spindleTaper = try c.decodeIfPresent(String.self, forKey: .spindleTaper) ?? ""
        travelX = try c.decodeIfPresent(Double.self, forKey: .travelX) ?? 0
        travelY = try c.decodeIfPresent(Double.self, forKey: .travelY) ?? 0
        travelZ = try c.decodeIfPresent(Double.self, forKey: .travelZ) ?? 0
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        // Only what was entered: limits left at 0 and blank text are left out (they read back as 0 and blank).
        if limits != MachineLimits() { try c.encode(limits, forKey: .limits) }
        try c.encode(type.rawValue, forKey: .type)
        if minRPM != 0 { try c.encode(minRPM, forKey: .minRPM) }
        if maxIPM != 0 { try c.encode(maxIPM, forKey: .maxIPM) }
        if peakTorque != 0 { try c.encode(peakTorque, forKey: .peakTorque) }
        if peakTorqueRPM != 0 { try c.encode(peakTorqueRPM, forKey: .peakTorqueRPM) }
        if !spindleTaper.isEmpty { try c.encode(spindleTaper, forKey: .spindleTaper) }
        if travelX != 0 { try c.encode(travelX, forKey: .travelX) }
        if travelY != 0 { try c.encode(travelY, forKey: .travelY) }
        if travelZ != 0 { try c.encode(travelZ, forKey: .travelZ) }
        if !notes.isEmpty { try c.encode(notes, forKey: .notes) }
    }
}

public struct SavedCutSetup: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var machineID: String?
    public var setup: CutSetup

    public init(id: String = UUID().uuidString, name: String, machineID: String?, setup: CutSetup) {
        self.id = id
        self.name = name
        self.machineID = machineID
        self.setup = setup
    }
}

/// Machines and saved setups, kept together as JSON.
public struct FeedsWorkbench: Codable, Equatable, Sendable {
    public var machines: [MachineProfile]
    public var setups: [SavedCutSetup]
    public var selectedMachineID: String?
    public var current: CutSetup

    public init(machines: [MachineProfile] = [], setups: [SavedCutSetup] = [], selectedMachineID: String? = nil, current: CutSetup = CutSetup()) {
        self.machines = machines
        self.setups = setups
        self.selectedMachineID = selectedMachineID
        self.current = current
    }

    public var selectedMachine: MachineProfile? {
        machines.first { $0.id == selectedMachineID }
    }

    public var limits: MachineLimits { selectedMachine?.limits ?? MachineLimits() }

    public func setups(for machineID: String?) -> [SavedCutSetup] {
        setups.filter { $0.machineID == machineID }
    }

    public static func decode(_ data: Data?) -> FeedsWorkbench {
        guard let data, let bench = try? JSONDecoder().decode(FeedsWorkbench.self, from: data) else {
            return FeedsWorkbench()
        }
        return bench
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }
}
