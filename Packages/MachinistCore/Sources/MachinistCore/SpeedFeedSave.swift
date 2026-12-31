import Foundation

/// What Speed & Feed saves to a Library tool: the numbers really run (fitted or typed), in the form a tool's
/// material keeps them. Lengths inches, speed ft/min.
public struct SpeedFeedSaved: Equatable, Sendable {
    public var surfaceFeetPerMinute: Double
    /// Mill cutters: feed per tooth. Drills and lathe tools: feed per revolution. 0 when the feed follows the pitch.
    public var chipInches: Double
    /// 0 when the cut has none.
    public var depthOfCutInches: Double
    public var widthOfCutInches: Double

    /// Nil until there is a speed, and a feed for cuts that need one. A lathe cut with no part diameter has no
    /// result yet: its surface speed and feed per rev can still be saved.
    public init?(input: SpeedFeedInput, result: SpeedFeedResult?) {
        let run = result.flatMap { $0.rpm > 0 ? $0 : nil }
        // On the lathe an RPM held at the machine's max does not change the surface speed asked for (G96 with a clamp).
        let heldLathe = input.kind == .lathe && input.rpm == nil
        var speed = input.surfaceFeetPerMinute
        if let run, !heldLathe, input.diameter > 0 {
            // The result's speed comes from a whole RPM (999.9 for 1000): keep the speed asked for unless RPM moved.
            let asked = (input.surfaceFeetPerMinute * 12 / (Double.pi * input.diameter)).rounded()
            if input.surfaceFeetPerMinute <= 0 || abs(asked - run.rpm) > 0.5 { speed = run.surfaceFeetPerMinute }
        }
        var chip = 0.0
        if !input.feedFollowsPitch {
            chip = input.chip
            if let run {
                let used = input.feedsPerTooth ? run.chip : run.feedPerRev
                if abs(used - input.chip) > 1e-9 { chip = used }
            }
            guard chip > 0, chip.isFinite else { return nil }
        }
        guard speed > 0, speed.isFinite else { return nil }
        surfaceFeetPerMinute = speed
        chipInches = chip
        let cutsSideways = input.kind == .mill ? input.millCut == .endMill : input.latheCut != .thread
        depthOfCutInches = cutsSideways ? max(0, input.depthOfCut) : 0
        widthOfCutInches = input.kind == .mill && input.millCut == .endMill ? max(0, input.widthOfCut) : 0
    }
}

public extension ToolType {
    /// The tool types a Speed & Feed cut can be saved as when it makes a new tool. The first is the usual one.
    static func types(for input: SpeedFeedInput) -> [ToolType] {
        switch input.kind {
        case .mill:
            return allCases.filter {
                $0.kind != .turning && $0.machine == .mill && MillCut.of($0.kind, tapType: $0 == .threadMill ? .threadMill : .straight) == input.millCut
            }
        case .lathe:
            return allCases.filter { $0.fits(input.latheCut) }
        }
    }

    /// True when a saved tool of this type runs the cut on screen.
    func runs(_ input: SpeedFeedInput) -> Bool {
        switch input.kind {
        case .mill: return kind != .turning && MillCut.of(kind, tapType: self == .threadMill ? .threadMill : .straight) == input.millCut
        case .lathe: return fits(input.latheCut)
        }
    }
}
