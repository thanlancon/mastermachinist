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
        }
        book = CutMaterialBook.decode(defaults.data(forKey: Self.bookKey))
        bench = FeedsWorkbench.decode(defaults.data(forKey: Self.benchKey))
        pickedToolName = defaults.string(forKey: Self.pickedToolKey)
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
