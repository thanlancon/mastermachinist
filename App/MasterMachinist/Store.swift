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

    static func snapshot(
        tools: [SDTool],
        customMaterials: [SDCustomMaterial],
        edits: [SDChartEdit],
        preference: SDPreference
    ) -> LibrarySnapshot {
        LibrarySnapshot(
            exportedAt: Timestamp.now(),
            defaultUnit: preference.defaultUnit,
            customMaterials: customMaterials.map {
                CustomMaterialSnapshot(id: $0.id, group: $0.groupName, name: $0.name)
            },
            tools: tools.map { $0.snapshot() },
            chart: chartSnapshot(edits)
        )
    }

    static func chartSnapshot(_ edits: [SDChartEdit]) -> ChartSnapshot {
        var hidden: [String] = []
        var overrides: [ChartOverride] = []
        var custom: [CustomChartRow] = []
        for edit in edits {
            if edit.isCustom {
                custom.append(CustomChartRow(
                    id: edit.rowID,
                    series: ThreadSeries(rawValue: edit.seriesRaw) ?? .custom,
                    style: TapStyle(rawValue: edit.styleRaw) ?? .cut,
                    designation: edit.designation,
                    majorInches: edit.majorInches,
                    pitchInches: edit.pitchInches,
                    targetPercent: edit.targetPercent,
                    drillInches: edit.hasDrillOverride ? edit.drillInches : nil,
                    note: edit.note,
                    family: DrillFamily(rawValue: edit.familyRaw) ?? .inch,
                    isHidden: edit.isHidden
                ))
            } else {
                if edit.isHidden {
                    hidden.append(edit.rowID)
                }
                if edit.hasTargetOverride || edit.hasDrillOverride || !edit.note.isEmpty {
                    overrides.append(ChartOverride(
                        id: edit.rowID,
                        targetPercent: edit.hasTargetOverride ? edit.targetPercent : nil,
                        drillInches: edit.hasDrillOverride ? edit.drillInches : nil,
                        note: edit.note.isEmpty ? nil : edit.note
                    ))
                }
            }
        }
        return ChartSnapshot(hiddenIDs: hidden, overrides: overrides, customRows: custom)
    }

    static func apply(_ snapshot: LibrarySnapshot, mode: ImportMode, in context: ModelContext) throws {
        let currentTools = (try? context.fetch(FetchDescriptor<SDTool>())) ?? []
        let currentMaterials = (try? context.fetch(FetchDescriptor<SDCustomMaterial>())) ?? []
        let currentEdits = (try? context.fetch(FetchDescriptor<SDChartEdit>())) ?? []
        let preference = preference(in: context)
        let base = self.snapshot(
            tools: currentTools,
            customMaterials: currentMaterials,
            edits: currentEdits,
            preference: preference
        )
        let result = LibraryMerge.apply(existing: base, incoming: snapshot, mode: mode)
        if mode == .replace {
            preference.defaultUnit = result.defaultUnit
        }
        for tool in currentTools { context.delete(tool) }
        for material in currentMaterials { context.delete(material) }
        for edit in currentEdits { context.delete(edit) }
        for material in result.customMaterials {
            let row = SDCustomMaterial(id: material.id, groupName: material.group, name: material.name)
            context.insert(row)
        }
        for tool in result.tools {
            insert(tool, in: context)
        }
        insertChart(result.chart, in: context)
        try context.save()
    }

    static func insert(_ snapshot: ToolSnapshot, in context: ModelContext) {
        let tool = SDTool(id: snapshot.id, kind: snapshot.kind, name: snapshot.name)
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

    static func insertChart(_ chart: ChartSnapshot, in context: ModelContext) {
        var seen = Set<String>()
        for id in chart.hiddenIDs {
            let edit = SDChartEdit(rowID: id, isCustom: false)
            edit.isHidden = true
            if let override = chart.overrides.first(where: { $0.id == id }) {
                apply(override, to: edit)
            }
            context.insert(edit)
            seen.insert(id)
        }
        for override in chart.overrides where !seen.contains(override.id) {
            let edit = SDChartEdit(rowID: override.id, isCustom: false)
            apply(override, to: edit)
            context.insert(edit)
        }
        for row in chart.customRows {
            let edit = SDChartEdit(rowID: row.id, isCustom: true)
            edit.seriesRaw = row.series.rawValue
            edit.styleRaw = row.style.rawValue
            edit.designation = row.designation
            edit.majorInches = row.majorInches
            edit.pitchInches = row.pitchInches
            edit.targetPercent = row.targetPercent
            edit.hasTargetOverride = true
            edit.hasDrillOverride = row.drillInches != nil
            edit.drillInches = row.drillInches ?? 0
            edit.note = row.note
            edit.familyRaw = row.family.rawValue
            edit.isHidden = row.isHidden
            context.insert(edit)
        }
    }

    static func apply(_ override: ChartOverride, to edit: SDChartEdit) {
        edit.hasTargetOverride = override.targetPercent != nil
        edit.targetPercent = override.targetPercent ?? 0
        edit.hasDrillOverride = override.drillInches != nil
        edit.drillInches = override.drillInches ?? 0
        edit.note = override.note ?? ""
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

    /// Adds a cut tap for a chart row to the library, with the row's thread and drill.
    /// A tap with the same thread, pitch, and cut drill already in the library is not added twice.
    static func addTap(from row: TapChartRow, in context: ModelContext) -> AddFromChartResult {
        let name = row.designation
        let tools = (try? context.fetch(FetchDescriptor<SDTool>())) ?? []
        let duplicate = tools.contains { tool in
            tool.kind == .tap
                && abs(tool.majorDiameterInches - row.majorInches) <= 1e-6
                && abs(tool.pitchInches - row.pitchInches) <= 1e-6
                && tool.hasCutDrill
                && abs(tool.cutDrillInches - row.drill.inches) <= 1e-6
        }
        if duplicate {
            return .alreadyInLibrary(name: name)
        }
        let tool = SDTool(kind: .tap, name: name)
        let preferred = preference(in: context).defaultUnit
        let unit: UnitSystem = row.family == .metric ? .metric : .inch
        tool.unitOverride = unit == preferred ? nil : unit
        tool.threadDesignation = name
        tool.majorDiameterInches = row.majorInches
        tool.pitchInches = row.pitchInches
        tool.threadsPerInch = row.pitchInches > 0 ? 1 / row.pitchInches : 0
        tool.includesCut = true
        tool.includesForm = false
        tool.hasCutDrill = true
        tool.cutDrillInches = row.drill.inches
        tool.cutDrillName = row.drill.name
        context.insert(tool)
        context.saveOrReport()
        return .added(name: name)
    }

    /// Adds a drill from the drill size chart to the library. The same diameter is not added twice.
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

    static func upsertChartEdit(for row: TapChartRow, in context: ModelContext) -> SDChartEdit {
        let edits = (try? context.fetch(FetchDescriptor<SDChartEdit>())) ?? []
        if let existing = edits.first(where: { $0.rowID == row.id }) {
            return existing
        }
        let created = SDChartEdit(rowID: row.id, isCustom: !row.isShipped)
        context.insert(created)
        return created
    }
}
