import Foundation

/// The machine a Library tool runs on.
public enum ToolMachine: String, Codable, Sendable, CaseIterable, Identifiable {
    case mill
    case lathe

    public var id: String { rawValue }
    public var title: String { self == .mill ? "Mill" : "Lathe" }
    public var other: ToolMachine { self == .mill ? .lathe : .mill }
}

/// How the tool types are grouped in the Tool type list, like the NX tool library.
public enum ToolGroup: String, Sendable, CaseIterable, Identifiable {
    case millingCutters
    case holeMaking
    case lathe

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .millingCutters: return "Milling cutters"
        case .holeMaking: return "Hole making"
        case .lathe: return "Lathe tools"
        }
    }

    public var machine: ToolMachine { self == .lathe ? .lathe : .mill }

    public static func groups(for machine: ToolMachine) -> [ToolGroup] {
        allCases.filter { $0.machine == machine }
    }
}

/// One Library tool type. Names follow the Siemens NX tool library.
/// The raw value is saved. `endMill`, `drill`, and `tap` are the three types from before 1.32.
public enum ToolType: String, Codable, Sendable, CaseIterable, Identifiable {
    // Mill: milling cutters
    case endMill
    case bullNose
    case ballMill
    case faceMill
    case chamferMill
    case lollipop
    case tSlot
    case barrel
    case threadMill
    // Mill: hole making
    case drill
    case spotDrill
    case centerDrill
    case stepDrill
    case reamer
    case tap
    case countersink
    case counterbore
    case backSpotFace
    case boringBar
    // Lathe
    case odTurn
    case idTurn
    case button
    case odGroove
    case idGroove
    case faceGroove
    case parting
    case odThread
    case idThread
    case latheDrill
    case formTool

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .endMill: return "End mill"
        case .bullNose: return "Bull nose"
        case .ballMill: return "Ball mill"
        case .faceMill: return "Face mill"
        case .chamferMill: return "Chamfer mill"
        case .lollipop: return "Lollipop"
        case .tSlot: return "T-slot"
        case .barrel: return "Barrel"
        case .threadMill: return "Thread mill"
        case .drill: return "Drill"
        case .spotDrill: return "Spot drill"
        case .centerDrill: return "Center drill"
        case .stepDrill: return "Step drill"
        case .reamer: return "Reamer"
        case .tap: return "Tap"
        case .countersink: return "Countersink"
        case .counterbore: return "Counterbore"
        case .backSpotFace: return "Back spot face"
        case .boringBar: return "Boring bar"
        case .odTurn: return "OD turn"
        case .idTurn: return "ID turn"
        case .button: return "Button"
        case .odGroove: return "OD groove"
        case .idGroove: return "ID groove"
        case .faceGroove: return "Face groove"
        case .parting: return "Parting"
        case .odThread: return "OD thread"
        case .idThread: return "ID thread"
        case .latheDrill: return "Lathe drill"
        case .formTool: return "Form tool"
        }
    }

    /// The section heading in My Tools, such as "End mills" or "OD turning".
    public var sectionTitle: String {
        switch self {
        case .endMill: return "End mills"
        case .bullNose: return "Bull nose mills"
        case .ballMill: return "Ball mills"
        case .faceMill: return "Face mills"
        case .chamferMill: return "Chamfer mills"
        case .lollipop: return "Lollipop mills"
        case .tSlot: return "T-slot cutters"
        case .barrel: return "Barrel mills"
        case .threadMill: return "Thread mills"
        case .drill: return "Drills"
        case .spotDrill: return "Spot drills"
        case .centerDrill: return "Center drills"
        case .stepDrill: return "Step drills"
        case .reamer: return "Reamers"
        case .tap: return "Taps"
        case .countersink: return "Countersinks"
        case .counterbore: return "Counterbores"
        case .backSpotFace: return "Back spot face tools"
        case .boringBar: return "Boring bars"
        case .odTurn: return "OD turning"
        case .idTurn: return "ID turning"
        case .button: return "Button tools"
        case .odGroove: return "OD grooving"
        case .idGroove: return "ID grooving"
        case .faceGroove: return "Face grooving"
        case .parting: return "Parting"
        case .odThread: return "OD threading"
        case .idThread: return "ID threading"
        case .latheDrill: return "Lathe drills"
        case .formTool: return "Form tools"
        }
    }

    public var group: ToolGroup {
        switch self {
        case .endMill, .bullNose, .ballMill, .faceMill, .chamferMill, .lollipop, .tSlot, .barrel, .threadMill:
            return .millingCutters
        case .drill, .spotDrill, .centerDrill, .stepDrill, .reamer, .tap, .countersink, .counterbore, .backSpotFace, .boringBar:
            return .holeMaking
        default:
            return .lathe
        }
    }

    public var machine: ToolMachine { group.machine }

    /// How speeds and feeds are worked out: per tooth (end mill), per revolution (drill),
    /// by the pitch (tap), or surface speed and feed per revolution on the part (turning).
    public var kind: ToolKind {
        switch self {
        case .endMill, .bullNose, .ballMill, .faceMill, .chamferMill, .lollipop, .tSlot, .barrel:
            return .endMill
        case .tap, .threadMill:
            return .tap
        case .drill, .spotDrill, .centerDrill, .stepDrill, .reamer, .countersink, .counterbore, .backSpotFace, .boringBar, .latheDrill:
            return .drill
        case .odTurn, .idTurn, .button, .odGroove, .idGroove, .faceGroove, .parting, .odThread, .idThread, .formTool:
            return .turning
        }
    }

    /// True for the thread mill and tap: they carry a thread, its pitch, and a thread %.
    public var hasThread: Bool { kind == .tap }

    /// How the feed is worked out. A thread mill keeps its thread fields (kind tap) but feeds like an end mill:
    /// feed = RPM × flutes × FPT, as NX does. Every other type feeds by its kind.
    public var feedKind: ToolKind { self == .threadMill ? .endMill : kind }

    /// The type a bare kind stands for (backups and code from before 1.32).
    public static func base(_ kind: ToolKind) -> ToolType {
        switch kind {
        case .endMill: return .endMill
        case .drill: return .drill
        case .tap: return .tap
        case .turning: return .odTurn
        }
    }

    public static func types(in group: ToolGroup) -> [ToolType] {
        allCases.filter { $0.group == group }
    }

    public static func types(for machine: ToolMachine) -> [ToolType] {
        allCases.filter { $0.machine == machine }
    }

    /// The size and shape boxes for this type, in screen order. Taps and thread mills also show the thread.
    public var fields: [ToolField] {
        switch self {
        case .endMill, .bullNose:
            return [.diameter, .cornerRadius, .flutes, .fluteLength, .overallLength, .shankDiameter]
        case .ballMill:
            return [.diameter, .flutes, .fluteLength, .overallLength, .shankDiameter]
        case .faceMill:
            return [.diameter, ToolField(.flutes, "Inserts"), ToolField(.angle, "Lead angle"), ToolField(.cornerRadius, "Insert R")]
        case .chamferMill:
            return [.diameter, ToolField(.angle, "Included angle"), .tipDiameter, .flutes]
        case .lollipop:
            return [ToolField(.diameter, "Ball Ø"), .neckDiameter, ToolField(.fluteLength, "Reach"), .flutes]
        case .tSlot:
            return [.diameter, .width, .neckDiameter, .flutes]
        case .barrel:
            return [.diameter, .formRadius, .fluteLength, .flutes]
        case .threadMill:
            return [ToolField(.diameter, "Cutter Ø"), .flutes]
        case .drill:
            return [.diameter, ToolField(.angle, "Point angle"), .flutes, .fluteLength]
        case .spotDrill:
            return [.diameter, ToolField(.angle, "Point angle"), .flutes]
        case .centerDrill:
            return [ToolField(.diameter, "Body Ø"), ToolField(.pilotDiameter, "Pilot Ø"), ToolField(.angle, "Angle")]
        case .stepDrill:
            return [ToolField(.diameter, "Large Ø"), ToolField(.pilotDiameter, "Small Ø"), .stepLength, ToolField(.angle, "Point angle")]
        case .reamer:
            return [.diameter, .flutes, .fluteLength]
        case .tap:
            return []
        case .countersink:
            return [.diameter, ToolField(.angle, "Included angle"), .flutes]
        case .counterbore:
            return [.diameter, ToolField(.pilotDiameter, "Pilot Ø"), .flutes]
        case .backSpotFace:
            return [.diameter, ToolField(.pilotDiameter, "Bar Ø")]
        case .boringBar:
            return [ToolField(.diameter, "Max bore"), .minBore, ToolField(.cornerRadius, "Insert R")]
        case .odTurn:
            return [.insertShape, ToolField(.cornerRadius, "Nose R"), .icSize, .hand, .holder]
        case .idTurn:
            return [.insertShape, ToolField(.cornerRadius, "Nose R"), .icSize, .minBore, .hand, .holder]
        case .button:
            return [ToolField(.diameter, "Insert Ø"), .hand, .holder]
        case .odGroove:
            return [.width, .maxDepth, .cornerRadius, .hand, .holder]
        case .idGroove:
            return [.width, .maxDepth, .cornerRadius, .minBore, .holder]
        case .faceGroove:
            return [.width, .maxDepth, .faceDiameter, .holder]
        case .parting:
            return [.width, .maxDepth, .holder]
        case .odThread:
            return [.profile, .pitchRange, .hand, .holder]
        case .idThread:
            return [.profile, .pitchRange, .minBore, .holder]
        case .latheDrill:
            return [.diameter, ToolField(.angle, "Point angle"), .flutes]
        case .formTool:
            return [.width, .holder]
        }
    }

    /// The angle a new tool of this type starts with. Point angle, included angle, or lead angle.
    public var startingAngle: Double {
        switch self {
        case .spotDrill, .countersink, .chamferMill: return 90
        case .centerDrill: return 60
        case .faceMill: return 45
        case .latheDrill: return 140
        default: return 118
        }
    }

    /// The flutes a new tool of this type starts with. Zero where the type has no flutes box.
    public var startingFlutes: Int {
        switch self {
        case .endMill, .bullNose: return 4
        case .ballMill, .chamferMill, .lollipop, .drill, .spotDrill, .stepDrill, .latheDrill, .backSpotFace: return 2
        case .faceMill: return 5
        case .tSlot: return 6
        case .barrel, .countersink, .counterbore: return 3
        case .reamer: return 6
        case .threadMill: return 3
        default: return 0
        }
    }

    /// True when the type needs a diameter before it can be saved.
    public var needsDiameter: Bool { fields.contains { $0.key == .diameter } }
}

/// What a size box holds and how it is shown.
public enum ToolFieldFormat: Sendable, Equatable {
    case length
    case angle
    case count
    case text
    case choice([String])
}

/// The saved key of a size box. Diameter, flutes, and angle use the tool's own columns; the rest live in `ToolSpecs`.
public enum ToolFieldKey: String, Codable, Sendable, CaseIterable {
    case diameter
    case flutes
    case angle
    case cornerRadius
    case fluteLength
    case overallLength
    case shankDiameter
    case tipDiameter
    case neckDiameter
    case width
    case formRadius
    case pilotDiameter
    case stepLength
    case minBore
    case maxDepth
    case icSize
    case faceDiameter
    case insertShape
    case hand
    case holder
    case profile
    case pitchRange

    public var format: ToolFieldFormat {
        switch self {
        case .flutes: return .count
        case .angle: return .angle
        case .insertShape: return .choice(ToolSpecs.insertShapes)
        case .hand: return .choice(ToolSpecs.hands)
        case .profile: return .choice(ToolSpecs.profiles)
        case .holder, .pitchRange: return .text
        default: return .length
        }
    }

    public var isText: Bool {
        switch format {
        case .text, .choice: return true
        default: return false
        }
    }

    /// The usual box title. A type can give it another name, such as "Inserts" for flutes on a face mill.
    public var title: String {
        switch self {
        case .diameter: return "Diameter"
        case .flutes: return "Flutes"
        case .angle: return "Angle"
        case .cornerRadius: return "Corner R"
        case .fluteLength: return "Flute length"
        case .overallLength: return "Overall length"
        case .shankDiameter: return "Shank Ø"
        case .tipDiameter: return "Tip Ø"
        case .neckDiameter: return "Neck Ø"
        case .width: return "Width"
        case .formRadius: return "Form R"
        case .pilotDiameter: return "Pilot Ø"
        case .stepLength: return "Step length"
        case .minBore: return "Min bore"
        case .maxDepth: return "Max depth"
        case .icSize: return "IC"
        case .faceDiameter: return "Min face Ø"
        case .insertShape: return "Insert"
        case .hand: return "Hand"
        case .holder: return "Holder"
        case .profile: return "Profile"
        case .pitchRange: return "Pitch range"
        }
    }
}

public struct ToolField: Sendable, Equatable, Identifiable {
    public var key: ToolFieldKey
    public var title: String
    public var id: String { key.rawValue }
    public var format: ToolFieldFormat { key.format }

    public init(_ key: ToolFieldKey, _ title: String? = nil) {
        self.key = key
        self.title = title ?? key.title
    }

    public static let diameter = ToolField(.diameter)
    public static let flutes = ToolField(.flutes)
    public static let cornerRadius = ToolField(.cornerRadius)
    public static let fluteLength = ToolField(.fluteLength)
    public static let overallLength = ToolField(.overallLength)
    public static let shankDiameter = ToolField(.shankDiameter)
    public static let tipDiameter = ToolField(.tipDiameter)
    public static let neckDiameter = ToolField(.neckDiameter)
    public static let width = ToolField(.width)
    public static let formRadius = ToolField(.formRadius)
    public static let stepLength = ToolField(.stepLength)
    public static let minBore = ToolField(.minBore)
    public static let maxDepth = ToolField(.maxDepth)
    public static let icSize = ToolField(.icSize)
    public static let faceDiameter = ToolField(.faceDiameter)
    public static let insertShape = ToolField(.insertShape)
    public static let hand = ToolField(.hand)
    public static let holder = ToolField(.holder)
    public static let profile = ToolField(.profile)
    public static let pitchRange = ToolField(.pitchRange)
}

/// The sizes a tool type has beyond diameter, flutes, and angle. Lengths are inches.
/// Only entered values are kept, so a blank box reads back blank.
public struct ToolSpecs: Codable, Equatable, Sendable {
    public var numbers: [String: Double]
    public var texts: [String: String]

    public static let insertShapes = ["C 80°", "D 55°", "V 35°", "T 60°", "W 80°", "S 90°", "R round", "K 55°"]
    public static let hands = ["Right", "Left", "Neutral"]
    public static let profiles = ["60°", "55°", "Acme 29°", "Trapezoid 30°", "Buttress"]

    public init(numbers: [String: Double] = [:], texts: [String: String] = [:]) {
        self.numbers = numbers
        self.texts = texts
    }

    public var isEmpty: Bool { numbers.isEmpty && texts.isEmpty }

    public func number(_ key: ToolFieldKey) -> Double { numbers[key.rawValue] ?? 0 }
    public func text(_ key: ToolFieldKey) -> String { texts[key.rawValue] ?? "" }

    public mutating func set(_ key: ToolFieldKey, number: Double) {
        if number == 0 || !number.isFinite { numbers[key.rawValue] = nil } else { numbers[key.rawValue] = number }
    }

    public mutating func set(_ key: ToolFieldKey, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        texts[key.rawValue] = trimmed.isEmpty ? nil : trimmed
    }

    /// Keeps only keys that belong to `type`, so switching type and saving drops boxes the new type hides.
    public func kept(for type: ToolType) -> ToolSpecs {
        let keys = Set(type.fields.map(\.key.rawValue))
        return ToolSpecs(numbers: numbers.filter { keys.contains($0.key) }, texts: texts.filter { keys.contains($0.key) })
    }

    enum CodingKeys: String, CodingKey { case numbers, texts }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        numbers = try values.decodeIfPresent([String: Double].self, forKey: .numbers) ?? [:]
        texts = try values.decodeIfPresent([String: String].self, forKey: .texts) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        if !numbers.isEmpty { try values.encode(numbers, forKey: .numbers) }
        if !texts.isEmpty { try values.encode(texts, forKey: .texts) }
    }

    /// Saved form on the phone: compact JSON, empty string when nothing is entered.
    public var stored: String {
        guard !isEmpty else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    public init(stored: String) {
        guard !stored.isEmpty, let data = stored.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ToolSpecs.self, from: data) else {
            self.init()
            return
        }
        self = decoded
    }

    /// CSV form: `key=value` pairs split by `;`. Text values have `;` and `=` replaced, so they read back.
    public var csv: String {
        var parts = numbers.keys.sorted().map { "\($0)=\(BackupCodec.number(numbers[$0] ?? 0))" }
        parts += texts.keys.sorted().map { key in
            let value = (texts[key] ?? "").replacingOccurrences(of: ";", with: ",").replacingOccurrences(of: "=", with: "-")
            return "\(key)=\(value)"
        }
        return parts.joined(separator: ";")
    }

    public init(csv: String) {
        self.init()
        for part in csv.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard pair.count == 2, let key = ToolFieldKey(rawValue: pair[0].trimmingCharacters(in: .whitespaces)) else { continue }
            if key.isText {
                set(key, text: pair[1])
            } else if let value = ShopFormat.parseDecimal(pair[1], locale: Locale(identifier: "en_US_POSIX")) {
                set(key, number: value)
            }
        }
    }
}

public extension ToolSnapshot {
    /// The number in a size box: diameter, flutes, and angle from their own columns, the rest from specs.
    func number(_ key: ToolFieldKey) -> Double {
        switch key {
        case .diameter: return diameterInches
        case .flutes: return Double(fluteCount)
        case .angle: return pointAngleDegrees
        default: return specs.number(key)
        }
    }

    mutating func set(_ key: ToolFieldKey, number: Double) {
        switch key {
        case .diameter: diameterInches = number
        case .flutes: fluteCount = max(0, Int(number.rounded()))
        case .angle: pointAngleDegrees = number
        default: specs.set(key, number: number)
        }
    }

    /// The text a size box shows, in the given unit. Blank when nothing is entered.
    func display(_ field: ToolField, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        switch field.format {
        case .text, .choice:
            return specs.text(field.key)
        case .count:
            let value = number(field.key)
            return value > 0 ? String(Int(value)) : ""
        case .angle:
            let value = number(field.key)
            return value > 0 ? ShopFormat.trimmed(value, maxDigits: 1, minDigits: 0, locale: locale) + "°" : ""
        case .length:
            let value = number(field.key)
            return value > 0 ? ShopFormat.length(value, unit: unit, locale: locale) : ""
        }
    }
}

public extension ToolType {
    /// The Speed & Feed lathe operation a lathe tool does. Nil for mill tools and the lathe drill.
    var latheCut: LatheCut? {
        switch self {
        case .odTurn, .button, .odGroove, .parting, .formTool: return .turn
        case .faceGroove: return .face
        case .idTurn, .idGroove: return .bore
        case .odThread, .idThread: return .thread
        default: return nil
        }
    }

    /// True for lathe tools that cut inside a bore.
    var isInside: Bool { self == .idTurn || self == .idGroove || self == .idThread }
}
