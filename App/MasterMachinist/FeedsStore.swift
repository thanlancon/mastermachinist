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

    private init() {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            defaults.removeObject(forKey: Self.bookKey)
            defaults.removeObject(forKey: Self.benchKey)
            defaults.removeObject(forKey: "feedsUnit")
        }
        book = CutMaterialBook.decode(defaults.data(forKey: Self.bookKey))
        bench = FeedsWorkbench.decode(defaults.data(forKey: Self.benchKey))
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
