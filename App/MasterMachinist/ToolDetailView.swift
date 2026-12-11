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

    var body: some View {
        Group {
            if let tool {
                detail(tool)
            } else {
                ContentUnavailableView("Tool removed", systemImage: "trash", description: Text("This tool is no longer in the library."))
            }
        }
        .navigationTitle(tool?.kind.title ?? "Tool")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let tool {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = true }
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let tool {
                ToolEditorView(existing: tool, defaultUnit: preference?.defaultUnit ?? .inch) { _ in }
            }
        }
        .sheet(isPresented: $addingMaterial) {
            if let tool {
                MaterialEditorView(tool: tool, existing: nil, unit: displayUnit(for: tool))
            }
        }
        .sheet(item: $editingMaterial) { material in
            if let tool {
                MaterialEditorView(tool: tool, existing: material, unit: displayUnit(for: tool))
            }
        }
        .navigationDestination(item: $openedCopy) { item in
            ToolDetailView(toolID: item.id)
        }
        .confirmationDialog("Delete this tool?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let tool { LibraryController.delete(tool, in: context) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func displayUnit(for tool: SDTool) -> UnitSystem {
        tool.unitOverride ?? preference?.defaultUnit ?? .inch
    }

    @ViewBuilder
    private func detail(_ tool: SDTool) -> some View {
        let unit = displayUnit(for: tool)
        ScrollView {
            VStack(spacing: 12) {
                header(tool, unit: unit)
                if tool.kind == .tap {
                    tapDrills(tool, unit: unit)
                }
                let materials = tool.materials.sorted { $0.sortIndex < $1.sortIndex }
                if materials.isEmpty {
                    ContentUnavailableView("No speeds yet", systemImage: "gauge.with.dots.needle.67percent", description: Text("Add a material. \(ShopCopy.noRecommendedSpeeds)"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                } else {
                    ForEach(materials) { material in
                        Button {
                            editingMaterial = material
                        } label: {
                            materialCard(material, tool: tool, unit: unit)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button {
                    addingMaterial = true
                } label: {
                    Label("Add material", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("add-material")
                Text(footer(tool, unit: unit))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Duplicate tool") {
                    if let id = LibraryController.duplicate(tool, in: context) {
                        openedCopy = OpenTool(id: id)
                    }
                }
                .accessibilityIdentifier("duplicate-tool")
                .font(.subheadline)
                Button("Delete tool", role: .destructive) {
                    confirmDelete = true
                }
                .font(.subheadline)
            }
            .padding(16)
        }
        .background(Theme.background)
    }

    private func header(_ tool: SDTool, unit: UnitSystem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                if !tool.toolNumber.isEmpty || !tool.maker.isEmpty {
                    Text([tool.toolNumber.isEmpty ? nil : "Tool \(tool.toolNumber)", tool.maker.isEmpty ? nil : tool.maker]
                        .compactMap { $0 }
                        .joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                HStack(alignment: .top, spacing: 12) {
                    Text(tool.name.isEmpty ? "Untitled" : tool.name)
                        .font(.title.weight(.bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        tool.isFavorite.toggle()
                        context.saveOrReport()
                    } label: {
                        Image(systemName: tool.isFavorite ? "star.fill" : "star")
                            .font(.title2)
                            .foregroundStyle(tool.isFavorite ? Theme.star : Theme.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tool.isFavorite ? "Unfavorite" : "Favorite")
                    .accessibilityIdentifier("tool-favorite")
                }
                Text(geometryLine(tool, unit: unit))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                if !tool.notes.isEmpty {
                    Text(tool.notes)
                        .font(.subheadline)
                }
                Picker("Units", selection: Binding(
                    get: { displayUnit(for: tool) },
                    set: { newValue in
                        tool.unitOverride = newValue
                        tool.updatedAt = Date()
                        context.saveOrReport()
                    }
                )) {
                    Text("Inch").tag(UnitSystem.inch)
                    Text("Metric").tag(UnitSystem.metric)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("tool-units")
                .padding(.top, 4)
            }
        }
    }

    private func size(_ inches: Double, unit: UnitSystem) -> String {
        "\(ShopFormat.length(inches, unit: unit, locale: .current)) \(unit.lengthUnit)"
    }

    private func geometryLine(_ tool: SDTool, unit: UnitSystem) -> String {
        switch tool.kind {
        case .endMill:
            var parts = ["End mill", size(tool.diameterInches, unit: unit)]
            if tool.fluteCount > 0 { parts.append(tool.fluteCount == 1 ? "1 flute" : "\(tool.fluteCount) flutes") }
            parts.append(tool.toolMaterial.title)
            if !tool.coating.isEmpty { parts.append(tool.coating) }
            return parts.joined(separator: " · ")
        case .drill:
            var parts = ["Drill", size(tool.diameterInches, unit: unit), tool.toolMaterial.title]
            if tool.pointAngleDegrees > 0 { parts.append("\(ShopFormat.trimmed(tool.pointAngleDegrees, maxDigits: 1, minDigits: 0, locale: .current))°") }
            return parts.joined(separator: " · ")
        case .tap:
            var parts: [String] = [tool.tapType.title, tool.toolMaterial.title]
            let thread = ThreadName.display(size: tool.threadSize, series: tool.threadSeries)
            if !thread.isEmpty { parts.append(thread) }
            parts.append("Major Ø \(size(tool.majorDiameterInches, unit: unit))")
            if unit == .inch, tool.pitchInches > 0 {
                parts.append("\(ShopFormat.trimmed(1 / tool.pitchInches, maxDigits: 1, minDigits: 0, locale: .current)) TPI")
            }
            if tool.pitchInches > 0 { parts.append("Pitch \(size(tool.pitchInches, unit: unit))") }
            return parts.joined(separator: " · ")
        }
    }

    private func tapDrills(_ tool: SDTool, unit: UnitSystem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tap drills")
                    .font(.headline)
                tapDrillRows(percent: tool.threadPercent, tool: tool, unit: unit, idPrefix: "detail-drill")
            }
        }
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

    private func materialCard(_ material: SDMaterial, tool: SDTool, unit: UnitSystem) -> some View {
        let inputs = CuttingInputs(surfaceFeetPerMinute: material.surfaceFeetPerMinute, chipInches: material.chipInches)
        let derived = CuttingMath.derive(
            kind: tool.kind,
            diameterInches: tool.cuttingDiameterInches,
            flutes: tool.fluteCount,
            pitchInches: tool.pitchInches,
            inputs: inputs
        )
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(material.name.isEmpty ? "Material" : material.name)
                    .font(.headline)
                    .foregroundStyle(Theme.label)
                if tool.kind == .tap {
                    HStack(alignment: .top) {
                        MetricColumn(title: unit == .inch ? "SFM" : "SMM", value: ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current), unit: unit.surfaceUnit)
                        MetricColumn(title: "Pitch", value: tool.pitchInches > 0 ? ShopFormat.length(tool.pitchInches, unit: unit, locale: .current) : "—", unit: unit.revolutionUnit)
                        MetricColumn(title: "RPM", value: ShopFormat.rpm(derived.rpm, locale: .current), unit: "rev/min")
                        MetricColumn(title: unit == .inch ? "IPM" : "MMPM", value: ShopFormat.feed(derived.rigidTapInchesPerMinute, unit: unit, locale: .current), unit: unit.feedUnit)
                    }
                    if let percent = material.threadPercent {
                        Text("Tap drills for this material")
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                        tapDrillRows(percent: percent, tool: tool, unit: unit, idPrefix: "material-detail-drill")
                    }
                } else {
                    HStack(alignment: .top) {
                        MetricColumn(title: unit == .inch ? "SFM" : "SMM", value: ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current), unit: unit.surfaceUnit)
                        if tool.kind == .drill {
                            MetricColumn(title: unit == .inch ? "IPR" : "MMPR", value: ShopFormat.chip(material.chipInches, unit: unit, locale: .current), unit: unit.revolutionUnit)
                        } else {
                            MetricColumn(title: "FPT", value: ShopFormat.chip(material.chipInches, unit: unit, locale: .current), unit: unit.chipUnit)
                        }
                        MetricColumn(title: "RPM", value: ShopFormat.rpm(derived.rpm, locale: .current), unit: "rev/min")
                        MetricColumn(title: unit == .inch ? "IPM" : "MMPM", value: ShopFormat.feed(derived.inchesPerMinute, unit: unit, locale: .current), unit: unit.feedUnit)
                    }
                    let cuts = cutLine(material, tool: tool, unit: unit)
                    if !cuts.isEmpty {
                        Text(cuts)
                            .font(.subheadline)
                            .foregroundStyle(Theme.label)
                    }
                }
                if !material.notes.isEmpty {
                    Text(material.notes)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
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
