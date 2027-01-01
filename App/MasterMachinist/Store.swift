import Foundation
import SwiftData
import MachinistCore

@MainActor
enum LibraryController {
    static func preference(in context: ModelContext) -> SDPreference {
        let existing = (try? context.fetch(FetchDescriptor<SDPreference>())) ?? []
        if let first = existing.first {
            return first
        }
        let created = SDPreference()
        context.insert(created)
        context.saveOrReport()
        return created
    }

    static func insert(_ snapshot: ToolSnapshot, in context: ModelContext) {
        let tool = SDTool(id: snapshot.id, type: snapshot.type, name: snapshot.name)
        tool.apply(snapshot)
        context.insert(tool)
        for material in snapshot.materials {
            let row = SDMaterial()
            row.apply(material)
            row.tool = tool
            context.insert(row)
            tool.materials.append(row)
        }
    }

    static func duplicate(_ tool: SDTool, in context: ModelContext) -> UUID? {
        let ids = tool.materials.map { _ in UUID() }
        guard let copy = LibraryText.duplicate(tool.snapshot(), newToolID: UUID(), newMaterialIDs: ids, now: Timestamp.now()) else {
            return nil
        }
        insert(copy, in: context)
        context.saveOrReport()
        return copy.id
    }

    static func delete(_ tool: SDTool, in context: ModelContext) {
        context.delete(tool)
        context.saveOrReport()
    }

    enum AddFromChartResult {
        case added(name: String)
        case alreadyInLibrary(name: String)
    }

    /// Copies a tap chart row into a new Library straight tap: thread size and type, major, pitch, and 75% thread.
    /// The copy is independent: editing it never changes the chart, and the chart never changes it.
    /// A tap with the same major, pitch, and thread % already in the Library is not added twice.
    static func addTap(from row: TapChartRow, in context: ModelContext) -> AddFromChartResult {
        let name = row.designation
        let tools = (try? context.fetch(FetchDescriptor<SDTool>())) ?? []
        let duplicate = tools.contains { tool in
            tool.kind == .tap
                && abs(tool.majorDiameterInches - row.majorInches) <= 1e-6
                && abs(tool.pitchInches - row.pitchInches) <= 1e-6
                && abs(tool.threadPercent - TapChart.cutTargetPercent) <= 1e-6
        }
        if duplicate {
            return .alreadyInLibrary(name: name)
        }
        let tool = SDTool(kind: .tap, name: name)
        let preferred = preference(in: context).defaultUnit
        tool.unitOverride = row.unit == preferred ? nil : row.unit
        tool.threadSize = row.size
        tool.threadSeries = row.series
        tool.majorDiameterInches = row.majorInches
        tool.pitchInches = row.pitchInches
        tool.threadPercent = TapChart.cutTargetPercent
        context.insert(tool)
        context.saveOrReport()
        return .added(name: name)
    }

    /// Copies a drill chart size into a new Library drill. The same diameter is not added twice.
    static func addDrill(_ size: DrillSize, in context: ModelContext) -> AddFromChartResult {
        let name = "\(size.name) drill"
        let tools = (try? context.fetch(FetchDescriptor<SDTool>())) ?? []
        if tools.contains(where: { $0.kind == .drill && abs($0.diameterInches - size.inches) <= 1e-6 }) {
            return .alreadyInLibrary(name: name)
        }
        let tool = SDTool(kind: .drill, name: name)
        let preferred = preference(in: context).defaultUnit
        let unit: UnitSystem = size.series == .metric ? .metric : .inch
        tool.unitOverride = unit == preferred ? nil : unit
        tool.diameterInches = size.inches
        context.insert(tool)
        context.saveOrReport()
        return .added(name: name)
    }
}
