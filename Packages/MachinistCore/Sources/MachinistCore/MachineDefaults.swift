import Foundation

/// Starting specs for the shop's machines, read from MachineSpecs.csv in the app bundle.
/// Each default machine is added once; a machine the user already has with the same name only gets its blank fields filled.
public enum MachineDefaults {
    /// Default machines keep a fixed id ("default-<ID>") so their specs can be restored later.
    public static let idPrefix = "default-"

    /// Reads the CSV. Columns are found by header name; unknown columns are ignored.
    /// Lengths are inches, feed is inches per minute, power is HP, torque is ft-lb.
    public static func parse(_ csv: String) -> [MachineProfile] {
        let rows = CSVReader.rows(csv)
        guard let header = rows.first else { return [] }
        let names = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func index(_ name: String) -> Int? { names.firstIndex(of: name) }
        guard let idIndex = index("id"), let nameIndex = index("name") else { return [] }
        return rows.dropFirst().compactMap { row in
            func text(_ column: String) -> String {
                guard let i = index(column), i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            func number(_ column: String) -> Double { Double(text(column).replacingOccurrences(of: ",", with: "")) ?? 0 }
            let id = idIndex < row.count ? row[idIndex].trimmingCharacters(in: .whitespaces) : ""
            let name = nameIndex < row.count ? row[nameIndex].trimmingCharacters(in: .whitespaces) : ""
            guard !id.isEmpty, !name.isEmpty else { return nil }
            return MachineProfile(
                id: idPrefix + id,
                name: name,
                limits: MachineLimits(maxRPM: number("max rpm"), maxHorsepower: number("power hp")),
                type: machineType(text("type")),
                minRPM: number("min rpm"),
                maxIPM: number("max feed ipm"),
                peakTorque: number("peak torque ft-lb"),
                peakTorqueRPM: number("peak torque rpm"),
                spindleTaper: text("spindle taper"),
                travelX: number("travel x in"),
                travelY: number("travel y in"),
                travelZ: number("travel z in"),
                notes: text("notes")
            )
        }
    }

    /// "VMC", "vmc", "Knee mill" or "mill" all work. Anything else is Other.
    static func machineType(_ text: String) -> MachineType {
        let key = text.lowercased()
        return MachineType.allCases.first { $0.rawValue.lowercased() == key || $0.title.lowercased() == key } ?? .other
    }

    /// Puts the default's value into every field that is still 0 or blank. Typed values stay.
    public static func fillBlanks(_ machine: inout MachineProfile, from spec: MachineProfile) {
        if machine.limits.maxRPM == 0 { machine.limits.maxRPM = spec.limits.maxRPM }
        if machine.limits.maxHorsepower == 0 { machine.limits.maxHorsepower = spec.limits.maxHorsepower }
        if machine.minRPM == 0 { machine.minRPM = spec.minRPM }
        if machine.maxIPM == 0 { machine.maxIPM = spec.maxIPM }
        if machine.peakTorque == 0 { machine.peakTorque = spec.peakTorque }
        if machine.peakTorqueRPM == 0 { machine.peakTorqueRPM = spec.peakTorqueRPM }
        if machine.spindleTaper.isEmpty { machine.spindleTaper = spec.spindleTaper }
        if machine.travelX == 0 { machine.travelX = spec.travelX }
        if machine.travelY == 0 { machine.travelY = spec.travelY }
        if machine.travelZ == 0 { machine.travelZ = spec.travelZ }
        if machine.notes.isEmpty { machine.notes = spec.notes }
    }

    /// Sets every spec back to the default. The id and name stay.
    public static func restore(_ machine: inout MachineProfile, from spec: MachineProfile) {
        let id = machine.id
        let name = machine.name
        machine = spec
        machine.id = id
        machine.name = name
    }

    /// Adds each default not handled before. A machine with the same name gets its blanks filled instead.
    /// Returns the new list and the ids now handled, so a deleted default does not come back.
    public static func merge(_ machines: [MachineProfile], defaults: [MachineProfile], handled: Set<String>) -> (machines: [MachineProfile], handled: Set<String>) {
        var list = machines
        var done = handled
        for spec in defaults where !done.contains(spec.id) {
            done.insert(spec.id)
            if list.contains(where: { $0.id == spec.id }) { continue }
            let key = spec.name.trimmingCharacters(in: .whitespaces).lowercased()
            if let i = list.firstIndex(where: { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == key }) {
                fillBlanks(&list[i], from: spec)
            } else {
                list.append(spec)
            }
        }
        return (list, done)
    }
}
