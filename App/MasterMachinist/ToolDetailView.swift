import SwiftUI
import SwiftData
import MachinistCore

struct ToolDetailView: View {
    @Environment(\.modelContext) private var context
    @Query private var tools: [SDTool]
    @Query private var preferences: [SDPreference]
    var toolID: UUID

    @State private var editing = false
    @State private var addingMaterial = false
    @State private var editingMaterial: SDMaterial?
    @State private var confirmDelete = false
    @State private var openedCopy: OpenTool?

    private var tool: SDTool? { tools.first { $0.id == toolID } }
    private var preference: SDPreference? { preferences.first }

    /// The one in | mm choice for the whole app.
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    private var appUnit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    var body: some View {
        Group {
            if let tool {
                detail(tool)
            } else {
                ContentUnavailableView("Tool removed", systemImage: "trash", description: Text("This tool is no longer in the library."))
            }
        }
        .navigationTitle(tool.map { $0.name.isEmpty ? "Untitled" : $0.name } ?? "Tool")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The big title with its star is the first row, so the bar shows only Back and Edit.
            ToolbarItem(placement: .principal) { Text("") }
            if tool != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = true }
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let tool {
                ToolEditorView(existing: tool, defaultUnit: appUnit) { _ in }
            }
        }
        .sheet(isPresented: $addingMaterial) {
            if let tool {
                MaterialEditorView(tool: tool, existing: nil, unit: appUnit)
            }
        }
        .sheet(item: $editingMaterial) { material in
            if let tool {
                MaterialEditorView(tool: tool, existing: material, unit: appUnit)
            }
        }
        .navigationDestination(item: $openedCopy) { item in
            ToolDetailView(toolID: item.id).backLink(tool?.name ?? "Tool")
        }
        .confirmationDialog("Delete this tool?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let tool { LibraryController.delete(tool, in: context) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func detail(_ tool: SDTool) -> some View {
        let unit = appUnit
        List {
            StarTitleRow(title: tool.name.isEmpty ? "Untitled" : tool.name, starred: tool.isFavorite, identifier: "tool-title", starIdentifier: "tool-favorite") {
                tool.isFavorite.toggle()
                context.saveOrReport()
            }
            UnitSwitchRow(unit: Binding(get: { appUnit }, set: { unitRaw = $0.rawValue }))
            Section {
                toolRows(tool, unit: unit)
            } header: {
                SectionTitle("Tool")
            }
            if tool.kind == .tap {
                Section {
                    tapDrillRows(percent: tool.threadPercent, tool: tool, unit: unit, idPrefix: "detail-drill")
                } header: {
                    SectionTitle("Tap drills")
                }
            }
            let materials = tool.materials.sorted { $0.sortIndex < $1.sortIndex }
            Section {
                ForEach(materials) { material in
                    Button {
                        editingMaterial = material
                    } label: {
                        materialRow(material, tool: tool, unit: unit)
                    }
                    .foregroundStyle(Theme.label)
                    .accessibilityIdentifier("tool-material-\(material.name)")
                }
                Button {
                    addingMaterial = true
                } label: {
                    Label("Add material", systemImage: "plus")
                }
                .accessibilityIdentifier("add-material")
            } header: {
                SectionTitle("Speeds and feeds")
            } footer: {
                Text(materials.isEmpty ? "Add a material. \(ShopCopy.noRecommendedSpeeds)" : footer(tool, unit: unit))
            }
            if !tool.notes.isEmpty {
                Section {
                    Text(tool.notes)
                } header: {
                    SectionTitle("Notes")
                }
            }
            Section {
                Button("Duplicate tool") {
                    if let id = LibraryController.duplicate(tool, in: context) {
                        openedCopy = OpenTool(id: id)
                    }
                }
                .accessibilityIdentifier("duplicate-tool")
                Button("Delete tool", role: .destructive) {
                    confirmDelete = true
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
    }

    /// Type, sizes, flutes, tool material, and manufacturer as key and value rows.
    @ViewBuilder
    private func toolRows(_ tool: SDTool, unit: UnitSystem) -> some View {
        ValueRow(title: "Type", value: tool.kind == .tap ? tool.tapType.title : tool.kind.title)
        switch tool.kind {
        case .endMill:
            ValueRow(title: "Diameter", value: size(tool.diameterInches, unit: unit))
            ValueRow(title: "Flutes", value: tool.fluteCount > 0 ? "\(tool.fluteCount)" : "—")
        case .drill:
            ValueRow(title: "Diameter", value: size(tool.diameterInches, unit: unit))
            if tool.pointAngleDegrees > 0 {
                ValueRow(title: "Point angle", value: "\(ShopFormat.trimmed(tool.pointAngleDegrees, maxDigits: 1, minDigits: 0, locale: .current))°")
            }
        case .tap:
            let thread = ThreadName.display(size: tool.threadSize, series: tool.threadSeries)
            if !thread.isEmpty { ValueRow(title: "Thread", value: thread) }
            ValueRow(title: "Major Ø", value: size(tool.majorDiameterInches, unit: unit))
            if tool.pitchInches > 0 {
                if unit == .inch {
                    ValueRow(title: "TPI", value: ShopFormat.trimmed(1 / tool.pitchInches, maxDigits: 1, minDigits: 0, locale: .current))
                }
                ValueRow(title: "Pitch", value: size(tool.pitchInches, unit: unit))
            }
        }
        ValueRow(title: "Tool material", value: tool.toolMaterial.title)
        if !tool.coating.isEmpty { ValueRow(title: "Coating", value: tool.coating) }
        ValueRow(title: "Manufacturer", value: tool.maker.isEmpty ? "—" : tool.maker)
        if !tool.toolNumber.isEmpty { ValueRow(title: "Tool number", value: tool.toolNumber) }
    }

    /// One material: its name, then RPM and feed, then DOC, WOC, or peck.
    private func materialRow(_ material: SDMaterial, tool: SDTool, unit: UnitSystem) -> some View {
        let derived = CuttingMath.derive(
            kind: tool.kind,
            diameterInches: tool.cuttingDiameterInches,
            flutes: tool.fluteCount,
            pitchInches: tool.pitchInches,
            inputs: CuttingInputs(surfaceFeetPerMinute: material.surfaceFeetPerMinute, chipInches: material.chipInches)
        )
        let feed = tool.kind == .tap ? derived.rigidTapInchesPerMinute : derived.inchesPerMinute
        var parts = ["\(ShopFormat.rpm(derived.rpm, locale: .current)) rpm", "\(ShopFormat.feed(feed, unit: unit, locale: .current)) \(unit == .inch ? "ipm" : "mm/min")"]
        let cuts = cutLine(material, tool: tool, unit: unit)
        if !cuts.isEmpty { parts.append(cuts) }
        if tool.kind == .tap, let percent = material.threadPercent {
            parts.append("Thread \(ShopFormat.percent(percent, locale: .current))")
        }
        return HStack {
            TitleSubtitle(title: material.name.isEmpty ? "Material" : material.name, subtitle: parts.joined(separator: " · "))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func size(_ inches: Double, unit: UnitSystem) -> String {
        "\(ShopFormat.length(inches, unit: unit, locale: .current)) \(unit.lengthUnit)"
    }

    /// Thread % above the inch and metric drills, the same order as every editor.
    @ViewBuilder
    private func tapDrillRows(percent: Double, tool: SDTool, unit: UnitSystem, idPrefix: String) -> some View {
        valueRow("Thread %", ShopFormat.percent(percent, locale: .current))
        if let drills = TapChart.tapDrills(majorInches: tool.majorDiameterInches, pitchInches: tool.pitchInches, percent: percent) {
            ForEach(drills.both, id: \.family) { choice in
                HStack(alignment: .firstTextBaseline) {
                    Text(choice.family == .inch ? "Inch drill" : "Metric drill").foregroundStyle(Theme.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ShopFormat.drill(name: choice.drill.name, inches: choice.drill.inches, unit: unit, locale: .current))
                            .font(.body.weight(.semibold))
                        Text("\(ShopFormat.percent(choice.percent, locale: .current)) thread")
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("\(idPrefix)-\(choice.family.rawValue)")
            }
        } else {
            Text("No tap drill. Edit the tap and enter the major diameter and pitch.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
    }

    /// DOC, WOC, and peck for a material, in the tool's units. Empty when none are set.
    private func cutLine(_ material: SDMaterial, tool: SDTool, unit: UnitSystem) -> String {
        var parts: [String] = []
        if tool.kind != .tap, material.depthOfCutInches > 0 { parts.append("DOC \(size(material.depthOfCutInches, unit: unit))") }
        if tool.kind == .endMill, material.widthOfCutInches > 0 { parts.append("WOC \(size(material.widthOfCutInches, unit: unit))") }
        if tool.kind == .drill, material.peckInches > 0 { parts.append("Peck \(size(material.peckInches, unit: unit))") }
        return parts.joined(separator: " · ")
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.secondary)
            Spacer()
            Text(value).font(.body.weight(.semibold))
        }
    }

    private func footer(_ tool: SDTool, unit: UnitSystem) -> String {
        if tool.kind == .tap, let material = tool.materials.sorted(by: { $0.sortIndex < $1.sortIndex }).first, tool.pitchInches > 0 {
            let derived = CuttingMath.derive(
                kind: .tap,
                diameterInches: tool.majorDiameterInches,
                flutes: 0,
                pitchInches: tool.pitchInches,
                inputs: CuttingInputs(surfaceFeetPerMinute: material.surfaceFeetPerMinute, chipInches: 0)
            )
            let pitch = ShopFormat.length(tool.pitchInches, unit: unit, locale: .current)
            let feed = ShopFormat.feed(derived.rigidTapInchesPerMinute, unit: unit, locale: .current)
            let rpm = ShopFormat.rpm(derived.rpm, locale: .current)
            return "Rigid tapping feed is \(pitch) \(unit.revolutionUnit) × \(rpm) RPM = \(feed) \(unit.feedUnit). \(ShopCopy.disclaimer)"
        }
        return ShopCopy.disclaimer
    }
}
