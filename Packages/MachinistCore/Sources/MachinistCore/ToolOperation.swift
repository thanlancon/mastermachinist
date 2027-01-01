import Foundation

/// The cut a tool's saved material is for, such as Facing. The same material can be saved once per operation,
/// each with its own speeds and depths. Raw values are saved.
public enum ToolOperation: String, Codable, Sendable, CaseIterable, Identifiable {
    // Mill
    case facing, profile, pocket, slot, adaptive, helical, plunge, finishFloor
    // Mill and lathe
    case finish
    // Lathe
    case rough, semiFinish, finishFacing

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .facing: return "Facing"
        case .profile: return "Profile"
        case .pocket: return "Pocket"
        case .slot: return "Slot"
        case .adaptive: return "Adaptive"
        case .helical: return "Helical entry"
        case .plunge: return "Plunge"
        case .finish: return "Finish"
        case .finishFloor: return "Finish floor"
        case .rough: return "Rough"
        case .semiFinish: return "Semi-finish"
        case .finishFacing: return "Finish facing"
        }
    }

    /// Starting width of cut for a milling cutter, inches.
    public func startingWidth(type: ToolType, diameter d: Double) -> Double {
        switch self {
        case .facing: return d * 0.7
        case .pocket, .plunge, .finishFloor: return d * 0.5
        // A helix cuts the full width of the tool, like a slot.
        case .slot, .helical: return d * MillOperation.slotting.widthFraction
        case .adaptive: return d * MillOperation.adaptive.widthFraction
        case .finish: return type == .faceMill ? d * 0.7 : d * MillOperation.finishing.widthFraction
        case .profile, .rough, .semiFinish, .finishFacing: return d * MillOperation.profiling.widthFraction
        }
    }

    /// Starting depth of cut for a milling cutter, inches.
    /// Inserts limit a face mill, so its depth does not keep growing with the diameter.
    public func startingDepth(type: ToolType, diameter d: Double) -> Double {
        switch self {
        case .facing: return type == .faceMill ? min(d * 0.1, 0.1) : d * 0.1
        case .pocket: return d * 0.5
        // Helical entry: the depth per turn.
        case .helical: return d * 0.1
        case .finishFloor: return min(d * 0.05, 0.01)
        case .slot: return d * MillOperation.slotting.depthFraction
        case .adaptive: return d * MillOperation.adaptive.depthFraction
        case .finish:
            switch type {
            case .faceMill: return min(d * 0.1, 0.02)
            case .ballMill: return d * 0.05
            default: return d * MillOperation.finishing.depthFraction
            }
        case .profile, .plunge, .rough, .semiFinish, .finishFacing: return d * MillOperation.profiling.depthFraction
        }
    }

    /// Milling: applied to the starting feed per tooth. Cuts that go down into the part start at half feed.
    var chipFactor: Double { self == .helical || self == .plunge ? 0.5 : 1 }

    /// Lathe: applied to the material's turning speed.
    var turningSpeedFactor: Double {
        switch self {
        case .semiFinish: return 1.1
        case .finish, .finishFacing: return TurningOperation.finish.speedFactor
        default: return TurningOperation.rough.speedFactor
        }
    }

    /// Lathe: applied to the material's turning feed per revolution.
    var turningFeedFactor: Double {
        switch self {
        case .semiFinish: return 0.75
        case .finish, .finishFacing: return TurningOperation.finish.feedFactor
        default: return TurningOperation.rough.feedFactor
        }
    }

    /// Lathe: starting depth of cut per side, inches.
    var turningDepth: Double {
        switch self {
        case .facing, .semiFinish: return 0.05
        case .finish, .finishFacing: return TurningOperation.finish.depthOfCut
        default: return TurningOperation.rough.depthOfCut
        }
    }
}

public extension ToolType {
    /// The operations a saved material can be for. The first is where a new material starts.
    /// Empty for tools that do one job, such as drills and taps.
    var operations: [ToolOperation] {
        switch self {
        case .endMill, .bullNose: return [.profile, .facing, .pocket, .slot, .adaptive, .helical, .plunge, .finish, .finishFloor]
        case .ballMill: return [.profile, .pocket, .slot, .finish]
        case .faceMill: return [.facing, .finish]
        case .odTurn: return [.rough, .semiFinish, .finish, .facing, .finishFacing]
        case .idTurn, .button: return [.rough, .semiFinish, .finish]
        default: return []
        }
    }

    /// The saved operation when this tool can do it. Nil when none was picked, or the tool's type changed since.
    func operation(saved raw: String) -> ToolOperation? {
        ToolOperation(rawValue: raw).flatMap { operations.contains($0) ? $0 : nil }
    }

    /// The Speed & Feed lathe cut for one of this tool's saved materials: Facing cuts the face.
    func latheCut(for operation: ToolOperation?) -> LatheCut? {
        (operation == .facing || operation == .finishFacing) && latheCut != nil ? .face : latheCut
    }

    /// True when a lathe tool can do this Speed & Feed cut. An OD turning tool also faces.
    func fits(_ cut: LatheCut) -> Bool {
        latheCut == cut || (cut == .face && machine == .lathe && operations.contains(.facing))
    }
}
