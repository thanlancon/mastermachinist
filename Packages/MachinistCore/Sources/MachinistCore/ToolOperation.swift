import Foundation

/// The cut a tool's saved material is for, such as Facing. The same material can be saved once per operation,
/// each with its own speeds and depths. Raw values are saved.
public enum ToolOperation: String, Codable, Sendable, CaseIterable, Identifiable {
    // Mill
    case facing, profile, slot, adaptive
    // Mill and lathe
    case finish
    // Lathe
    case rough

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .facing: return "Facing"
        case .profile: return "Profile"
        case .slot: return "Slot"
        case .adaptive: return "Adaptive"
        case .finish: return "Finish"
        case .rough: return "Rough"
        }
    }

    /// Starting width of cut for a milling cutter, inches.
    public func startingWidth(type: ToolType, diameter d: Double) -> Double {
        switch self {
        case .facing: return d * 0.7
        case .slot: return d * MillOperation.slotting.widthFraction
        case .adaptive: return d * MillOperation.adaptive.widthFraction
        case .finish: return type == .faceMill ? d * 0.7 : d * MillOperation.finishing.widthFraction
        case .profile, .rough: return d * MillOperation.profiling.widthFraction
        }
    }

    /// Starting depth of cut for a milling cutter, inches.
    /// Inserts limit a face mill, so its depth does not keep growing with the diameter.
    public func startingDepth(type: ToolType, diameter d: Double) -> Double {
        switch self {
        case .facing: return type == .faceMill ? min(d * 0.1, 0.1) : d * 0.1
        case .slot: return d * MillOperation.slotting.depthFraction
        case .adaptive: return d * MillOperation.adaptive.depthFraction
        case .finish:
            switch type {
            case .faceMill: return min(d * 0.1, 0.02)
            case .ballMill: return d * 0.05
            default: return d * MillOperation.finishing.depthFraction
            }
        case .profile, .rough: return d * MillOperation.profiling.depthFraction
        }
    }

    /// Lathe: the pass the starting speed and feed come from.
    var turningPass: TurningOperation { self == .finish ? .finish : .rough }

    /// Lathe: starting depth of cut per side, inches.
    var turningDepth: Double { self == .facing ? 0.05 : turningPass.depthOfCut }
}

public extension ToolType {
    /// The operations a saved material can be for. The first is where a new material starts.
    /// Empty for tools that do one job, such as drills and taps.
    var operations: [ToolOperation] {
        switch self {
        case .endMill, .bullNose: return [.profile, .facing, .slot, .adaptive, .finish]
        case .ballMill: return [.profile, .slot, .finish]
        case .faceMill: return [.facing, .finish]
        case .odTurn: return [.rough, .finish, .facing]
        case .idTurn: return [.rough, .finish]
        default: return []
        }
    }

    /// The saved operation when this tool can do it. Nil when none was picked, or the tool's type changed since.
    func operation(saved raw: String) -> ToolOperation? {
        ToolOperation(rawValue: raw).flatMap { operations.contains($0) ? $0 : nil }
    }

    /// The Speed & Feed lathe cut for one of this tool's saved materials: Facing cuts the face.
    func latheCut(for operation: ToolOperation?) -> LatheCut? {
        operation == .facing && latheCut != nil ? .face : latheCut
    }

    /// True when a lathe tool can do this Speed & Feed cut. An OD turning tool also faces.
    func fits(_ cut: LatheCut) -> Bool {
        latheCut == cut || (cut == .face && machine == .lathe && operations.contains(.facing))
    }
}
