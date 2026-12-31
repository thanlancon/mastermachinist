import Foundation
import SwiftUI
import MachinistCore

/// Keeps the Feeds calculator's material edits, machines, saved setups, and current inputs.
/// Stored as JSON in UserDefaults; nothing leaves the phone.
final class FeedsStore: ObservableObject {
    static let shared = FeedsStore()

    private static let bookKey = "feedsMaterialBook.v1"
    private static let benchKey = "feedsWorkbench.v1"

    @Published var book: CutMaterialBook {
        didSet { UserDefaults.standard.set(book.encoded(), forKey: Self.bookKey) }
    }

    @Published var bench: FeedsWorkbench {
        didSet { UserDefaults.standard.set(bench.encoded(), forKey: Self.benchKey) }
    }

    /// The My Tools tool last picked into the calculator. Cleared when the tool type is changed by hand.
    @Published var pickedToolName: String? {
        didSet { UserDefaults.standard.set(pickedToolName, forKey: Self.pickedToolKey) }
    }

    private static let pickedToolKey = "feedsPickedTool.v1"
    private static let manufacturersKey = "manufacturers.v1"
    private static let machineFeedKey = "machineFeed.v1"
    private static let machineDefaultsKey = "machineDefaultsHandled.v1"
    private static let turningKey = "turning.v1"
    private static let speedFeedKey = "speedFeed.v1"

    /// The Manufacturers list (Settings > Manufacturers), A to Z.
    @Published var manufacturers: [String] {
        didSet { UserDefaults.standard.set(manufacturers, forKey: Self.manufacturersKey) }
    }

    /// What Speed & Feed last had picked, and the values typed there.
    @Published var speedFeed: SpeedFeedState {
        didSet {
            if let data = try? JSONEncoder().encode(speedFeed) {
                UserDefaults.standard.set(data, forKey: Self.speedFeedKey)
            }
        }
    }

    /// Adds a name to the Manufacturers list if it is not there yet.
    func addManufacturer(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ManufacturerList.contains(manufacturers, trimmed) else { return }
        manufacturers = ManufacturerList.normalized(manufacturers + [trimmed])
    }

    /// Adds every maker already typed on a tool, so older tools fill the list.
    func absorbManufacturers(_ names: [String]) {
        let merged = ManufacturerList.normalized(manufacturers + names)
        if merged != manufacturers { manufacturers = merged }
    }

    func machine(id: String?) -> MachineProfile? {
        guard let id else { return nil }
        return bench.machines.first { $0.id == id }
    }

    /// The machine a tool's saved material is for. Nil for any machine, or when that machine was deleted.
    func machine(for material: SDMaterial) -> MachineProfile? {
        material.machineID.isEmpty ? nil : machine(id: material.machineID)
    }

    /// "Facing · TRM20", or "" when neither is picked.
    func useLine(_ material: SDMaterial) -> String {
        [material.operation?.title, machine(for: material).map(Self.name)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Aluminum 6061-T6 · Facing · TRM20".
    func title(_ material: SDMaterial) -> String {
        machine(for: material).map { "\(material.title) · \(Self.name($0))" } ?? material.title
    }

    static func name(_ machine: MachineProfile) -> String { machine.name.isEmpty ? "Untitled machine" : machine.name }

    func deleteMachine(id: String) {
        bench.machines.removeAll { $0.id == id }
        if bench.selectedMachineID == id { bench.selectedMachineID = nil }
        for index in bench.setups.indices where bench.setups[index].machineID == id {
            bench.setups[index].machineID = nil
        }
        if speedFeed.millMachineID == id { speedFeed.millMachineID = nil }
        if speedFeed.latheMachineID == id { speedFeed.latheMachineID = nil }
    }

    /// What the calculator takes from a Library tool.
    struct ToolPick {
        var name: String
        var kind: ToolKind
        var diameterInches: Double
        var flutes: Int
        var pitchInches: Double
        var toolMaterial: CutToolMaterial
    }

    /// Copies a Library tool into the current setup. An end mill starts on the Profile cut.
    func use(tool: ToolPick) {
        var setup = bench.current
        switch tool.kind {
        case .endMill: setup.toolType = .endMill
        case .drill: setup.toolType = .drill
        case .tap: setup.toolType = .tap
        case .turning: return
        }
        setup.toolMaterial = tool.toolMaterial
        if tool.diameterInches > 0 { setup.diameter = tool.diameterInches }
        if tool.flutes > 0 { setup.flutes = tool.flutes }
        if tool.kind == .tap { setup.pitch = tool.pitchInches }
        bench.current = setup
        if tool.kind == .endMill { choose(operation: .profiling) }
        pickedToolName = tool.name
    }

    private init() {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            defaults.removeObject(forKey: Self.bookKey)
            defaults.removeObject(forKey: Self.benchKey)
            defaults.removeObject(forKey: "feedsUnit")
            defaults.removeObject(forKey: Self.pickedToolKey)
            defaults.removeObject(forKey: Self.manufacturersKey)
            defaults.removeObject(forKey: Self.machineFeedKey)
            defaults.removeObject(forKey: "feedsSubmenu")
            defaults.removeObject(forKey: Self.machineDefaultsKey)
            defaults.removeObject(forKey: Self.turningKey)
            defaults.removeObject(forKey: Self.speedFeedKey)
            defaults.removeObject(forKey: "libraryMachine")
        }
        book = CutMaterialBook.decode(defaults.data(forKey: Self.bookKey))
        bench = FeedsWorkbench.decode(defaults.data(forKey: Self.benchKey))
        pickedToolName = defaults.string(forKey: Self.pickedToolKey)
        manufacturers = ManufacturerList.normalized(defaults.stringArray(forKey: Self.manufacturersKey) ?? [])
        speedFeed = defaults.data(forKey: Self.speedFeedKey)
            .flatMap { try? JSONDecoder().decode(SpeedFeedState.self, from: $0) } ?? SpeedFeedState()
        // The old Machine & Feed and Turning screens are now one Speed & Feed screen.
        defaults.removeObject(forKey: Self.machineFeedKey)
        defaults.removeObject(forKey: Self.turningKey)
        addDefaultMachines()
    }

    /// The default machines from MachineSpecs.csv in the app bundle (specs found in the shop's manuals and backups).
    static let defaultMachines: [MachineProfile] = {
        guard let url = Bundle.main.url(forResource: "MachineSpecs", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return MachineDefaults.parse(text)
    }()

    /// Adds each default machine once. A machine already named the same only gets its blank fields filled.
    private func addDefaultMachines() {
        let defaults = UserDefaults.standard
        let handled = Set(defaults.stringArray(forKey: Self.machineDefaultsKey) ?? [])
        let result = MachineDefaults.merge(bench.machines, defaults: Self.defaultMachines, handled: handled)
        if result.machines != bench.machines { bench.machines = result.machines }
        if result.handled != handled { defaults.set(result.handled.sorted(), forKey: Self.machineDefaultsKey) }
    }

    /// The default specs a machine came from, if it is one of the default machines.
    func defaultSpec(for id: String) -> MachineProfile? {
        Self.defaultMachines.first { $0.id == id }
    }

    /// Puts a default machine's specs back. Its name stays.
    func restoreDefaultSpecs(id: String) {
        guard let spec = defaultSpec(for: id), let index = bench.machines.firstIndex(where: { $0.id == id }) else { return }
        MachineDefaults.restore(&bench.machines[index], from: spec)
    }

    var currentMaterial: CutMaterial {
        book.material(id: bench.current.materialID) ?? book.materials[0]
    }

    var result: CutResult? {
        FeedsSpeedsMath.calculate(setup: bench.current, material: currentMaterial.values, machine: bench.limits)
    }

    /// A binding to one material's values. Writing saves at once.
    func values(for id: String) -> Binding<CutMaterialValues> {
        Binding(
            get: { self.book.material(id: id)?.values ?? self.currentMaterial.values },
            set: { self.book.set($0, for: id) }
        )
    }

    /// A binding to one field of the current setup.
    func setup<T>(_ keyPath: WritableKeyPath<CutSetup, T>) -> Binding<T> {
        Binding(
            get: { self.bench.current[keyPath: keyPath] },
            set: { self.bench.current[keyPath: keyPath] = $0 }
        )
    }

    /// Picks an operation and fills its typical width and depth of cut.
    func choose(operation: MillOperation) {
        var setup = bench.current
        setup.operation = operation
        setup.widthOfCut = setup.diameter * operation.widthFraction
        setup.depthOfCut = setup.diameter * operation.depthFraction
        bench.current = setup
    }
}

/// Speed & Feed's picks and typed values (remembered between launches). Lengths inches, speeds ft/min.
struct SpeedFeedState: Codable, Equatable {
    var kind = SpeedFeedMachineKind.mill
    var millMachineID: String?
    var latheMachineID: String?
    /// Empty shows tools from every manufacturer.
    var manufacturer = ""
    /// The same for lathe tools. Nil shows them all. Optional, so older saved picks still load.
    var latheManufacturer: String?
    /// A My Tools tool (mill only).
    var toolID: UUID?
    /// One of the picked tool's own materials.
    var toolMaterialID: UUID?
    /// A Materials list id, used when no tool is picked, and on the lathe.
    var bookMaterialID: String?
    /// Tool material when no tool is picked (mill), or the insert (lathe).
    var insert = CutToolMaterial.carbide
    /// True once a lathe insert was picked by hand (the Tool button then shows it).
    var latheToolPicked = false
    /// A My Tools lathe tool (1.34), and one of its saved materials.
    var latheToolID: UUID?
    var latheMaterialID: UUID?
    var millCut = MillCut.endMill
    var latheCut = LatheCut.turn
    /// Typed values by "<mode>.<field>", in inch units.
    var typed: [String: Double] = [:]
    var thread = ThreadEntry()
    /// Holds RPM and feed inside the machine's limits.
    var fit = false

    var machineID: String? {
        get { kind == .mill ? millMachineID : latheMachineID }
        set { if kind == .mill { millMachineID = newValue } else { latheMachineID = newValue } }
    }

    /// The typed-values key prefix for the current machine type and operation.
    var mode: String { kind == .mill ? "mill.\(millCut.rawValue)" : "lathe.\(latheCut.rawValue)" }

    func typed(_ field: SpeedFeedField) -> Double? { typed["\(mode).\(field.rawValue)"] }

    mutating func setTyped(_ field: SpeedFeedField, _ value: Double?) {
        typed["\(mode).\(field.rawValue)"] = value
    }
}

/// The thread fields as picked or typed. Nil means "from the size, the tool, or worked out".
struct ThreadEntry: Codable, Equatable {
    var standard = ThreadStandard.imperial
    var side = ThreadSide.outside
    var sizeID: String?
    var major: Double?
    var pitch: Double?
    var percent: Double?
    var tapDrill: Double?
    var depth: Double?
    var minor: Double?
}

/// Unit helpers for the Feeds screens. Values are stored in inch units and shown in the picked unit.
enum FeedsUnits {
    static func length(_ value: Binding<Double>, _ unit: UnitSystem) -> Binding<Double> {
        scaled(value, unit == .metric ? ShopMath.millimetersPerInch : 1)
    }

    static func speed(_ value: Binding<Double>, _ unit: UnitSystem) -> Binding<Double> {
        scaled(value, unit == .metric ? ShopMath.metersPerFoot : 1)
    }

    /// hp per in³/min shown as kW per cm³/min in metric.
    static func power(_ value: Binding<Double>, _ unit: UnitSystem) -> Binding<Double> {
        scaled(value, unit == .metric ? powerFactor : 1)
    }

    static let powerFactor = FeedsSpeedsMath.horsepowerToKilowatts / FeedsSpeedsMath.cubicCentimetersPerCubicInch

    static func scaled(_ value: Binding<Double>, _ factor: Double) -> Binding<Double> {
        guard factor != 1 else { return value }
        return Binding(
            get: { value.wrappedValue * factor },
            set: { value.wrappedValue = $0 / factor }
        )
    }

    static func powerUnit(_ unit: UnitSystem) -> String { unit == .metric ? "kW" : "hp" }
    static func unitPowerUnit(_ unit: UnitSystem) -> String { unit == .metric ? "kW/cm³/min" : "hp/in³/min" }
    static func removalUnit(_ unit: UnitSystem) -> String { unit == .metric ? "cm³/min" : "in³/min" }

    static func removal(_ cubicInches: Double, _ unit: UnitSystem) -> String {
        let value = unit == .metric ? cubicInches * FeedsSpeedsMath.cubicCentimetersPerCubicInch : cubicInches
        return ShopFormat.fixed(value, fractionDigits: 2, locale: .current)
    }

    static func power(_ horsepower: Double, _ unit: UnitSystem) -> String {
        let value = unit == .metric ? horsepower * FeedsSpeedsMath.horsepowerToKilowatts : horsepower
        return ShopFormat.fixed(value, fractionDigits: 2, locale: .current)
    }

    static func chip(_ inches: Double, _ unit: UnitSystem) -> String {
        let value = unit == .metric ? inches * ShopMath.millimetersPerInch : inches
        return ShopFormat.fixed(value, fractionDigits: unit == .metric ? 3 : 4, locale: .current)
    }
}
