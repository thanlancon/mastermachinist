import Foundation

public enum TransferError: Error, Equatable, CustomStringConvertible {
    case empty
    case notJSON

    public var description: String {
        switch self {
        case .empty: return "The file is empty."
        case .notJSON: return "This is not a JSON file. Use a file exported from this app."
        }
    }
}

/// Which machine and list a CNC code file is for.
public struct CodeTarget: Hashable, Sendable {
    public var machine: String
    public var kind: CodeKind

    public init(machine: String, kind: CodeKind) {
        self.machine = machine
        self.kind = kind
    }
}

public struct PickedFile: Sendable {
    public var name: String
    public var data: Data

    public init(name: String, data: Data) {
        self.name = name
        self.data = data
    }
}

/// What the app found in the picked file.
public struct ReadResult: Sendable {
    /// "Exported 2026-12-31 · 4 categories".
    public var detail = ""
    /// Why the file cannot be used. Nothing is imported from it then.
    public var problem: String?
    public var incoming = LibrarySnapshot()
    public var warnings: [String] = []

    public init() {}
}

/// The number columns of a material and a machine, by the names the import screens show.
enum TransferNumbers {
    static let material: [(column: String, field: CutMaterialValues.Field)] = [
        ("Mill carbide sfm", .millCarbideSFM), ("Mill HSS sfm", .millHSSSFM), ("Mill feed per tooth at 1/2 in", .millChipAtHalfInch),
        ("Drill carbide sfm", .drillCarbideSFM), ("Drill HSS sfm", .drillHSSSFM), ("Drill feed per rev at 1/2 in", .drillFeedAtHalfInch),
        ("Tap sfm", .tapSFM), ("Turn carbide sfm", .turnCarbideSFM), ("Turn HSS sfm", .turnHSSSFM), ("Turn feed per rev", .turnFeed),
        ("Power hp per in3/min", .unitPower),
    ]

    static let machine: [(column: String, path: WritableKeyPath<MachineProfile, Double> & Sendable)] = [
        ("Min RPM", \.minRPM), ("Max RPM", \.limits.maxRPM), ("Max feed IPM", \.maxIPM), ("Power HP", \.limits.maxHorsepower),
        ("Peak torque ft-lb", \.peakTorque), ("Peak torque RPM", \.peakTorqueRPM),
        ("Travel X in", \.travelX), ("Travel Y in", \.travelY), ("Travel Z in", \.travelZ),
    ]
}

public enum TransferReader {
    public static let maxBytes = 30_000_000

    private static func decode(_ data: Data) throws -> LibrarySnapshot {
        guard !data.isEmpty else { throw TransferError.empty }
        guard data.count <= maxBytes, let text = String(data: data, encoding: .utf8) else { throw TransferError.notJSON }
        let start = text.drop { $0.isWhitespace || $0 == "\u{feff}" }
        guard !start.isEmpty else { throw TransferError.empty }
        guard start.first == "{" else { throw TransferError.notJSON }
        return try BackupCodec.decodeJSON(Data(start.utf8))
    }

    /// Reads the one file that holds the app's data. It can hold every category or only some.
    public static func read(_ file: PickedFile, machines codeMachines: [CodeMachine]) -> ReadResult {
        var result = ReadResult()
        do {
            var snapshot = try decode(file.data)
            let known = (snapshot.codes ?? []).filter { code in codeMachines.contains { $0.id == code.machine && $0.kinds.contains(code.kind) } }
            for code in known { _ = try CodeReference.entries(kind: code.kind, csv: code.csv) }
            for code in snapshot.codes ?? [] where !known.contains(code) {
                result.warnings.append("This app has no \(code.kind.listTitle) for a machine called \(code.machine), so that part is left out.")
            }
            snapshot.codes = known
            let count = [!snapshot.tools.isEmpty, snapshot.materialList?.isEmpty == false, snapshot.machines?.isEmpty == false,
                         snapshot.manufacturers?.isEmpty == false, snapshot.nxShortcuts?.isEmpty == false].filter { $0 }.count + Set(known.map(\.machine)).count
            result.detail = [snapshot.exportedAt.map { "Exported \($0.prefix(10))" }, count == 1 ? "1 category" : "\(count) categories"]
                .compactMap { $0 }.joined(separator: " · ")
            result.incoming = snapshot
        } catch let error as CustomStringConvertible & Error {
            result.problem = error.description
        } catch {
            result.problem = "The file could not be read."
        }
        return result
    }
}
