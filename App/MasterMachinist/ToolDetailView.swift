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
                    HStack(spacing: 16) {
                        Button {
                            tool.isFavorite.toggle()
                            context.saveOrReport()
                        } label: {
                            Image(systemName: tool.isFavorite ? "star.fill" : "star")
                                .foregroundStyle(tool.isFavorite ? Theme.star : Theme.secondary)
                        }
                        .accessibilityLabel(tool.isFavorite ? "Unfavorite" : "Favorite")
                        Button("Edit") { editing = true }
                    }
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
                    ContentUnavailableView("No speeds yet", systemImage: "gauge.with.dots.needle.67percent", description: Text("Add a material and enter the speed you already run. \(ShopCopy.noRecommendedSpeeds)"))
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
                Text(tool.name.isEmpty ? "Untitled" : tool.name)
                    .font(.title.weight(.bold))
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

    private func geometryLine(_ tool: SDTool, unit: UnitSystem) -> String {
        switch tool.kind {
        case .endMill:
            var parts = ["End mill", "\(ShopFormat.length(tool.diameterInches, unit: unit, locale: .current)) \(unit.lengthUnit)"]
            if tool.fluteCount > 0 { parts.append("\(tool.fluteCount) flutes") }
            if tool.depthOfCutInches > 0 {
                parts.append("DOC \(ShopFormat.length(tool.depthOfCutInches, unit: unit, locale: .current)) \(unit.lengthUnit)")
            }
            if !tool.coating.isEmpty { parts.append(tool.coating) }
            return parts.joined(separator: " · ")
        case .drill:
            var parts = ["Drill", "\(ShopFormat.length(tool.diameterInches, unit: unit, locale: .current)) \(unit.lengthUnit)"]
            if tool.pointAngleDegrees > 0 { parts.append("\(ShopFormat.trimmed(tool.pointAngleDegrees, maxDigits: 1, minDigits: 0, locale: .current))°") }
            if tool.peckInches > 0 {
                parts.append("peck \(ShopFormat.length(tool.peckInches, unit: unit, locale: .current)) \(unit.lengthUnit)")
            }
            return parts.joined(separator: " · ")
        case .tap:
            var parts = ["Major Ø \(ShopFormat.length(tool.majorDiameterInches, unit: unit, locale: .current)) \(unit.lengthUnit)"]
            if unit == .inch, tool.threadsPerInch > 0 {
                parts.append("\(ShopFormat.trimmed(tool.threadsPerInch, maxDigits: 1, minDigits: 0, locale: .current)) TPI")
            }
            if tool.pitchInches > 0 {
                parts.append("pitch \(ShopFormat.length(tool.pitchInches, unit: unit, locale: .current)) \(unit.lengthUnit)")
            }
            return parts.joined(separator: " · ")
        }
    }

    private func tapDrills(_ tool: SDTool, unit: UnitSystem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tap drill")
                    .font(.headline)
                if tool.includesCut {
                    drillRow("Cut", inches: tool.hasCutDrill ? tool.cutDrillInches : nil, name: tool.cutDrillName, major: tool.majorDiameterInches, pitch: tool.pitchInches, style: .cut, unit: unit)
                }
                if tool.includesForm {
                    drillRow("Form", inches: tool.hasFormDrill ? tool.formDrillInches : nil, name: tool.formDrillName, major: tool.majorDiameterInches, pitch: tool.pitchInches, style: .form, unit: unit)
                }
                if !tool.includesCut && !tool.includesForm {
                    Text("Choose cut, form, or both when you edit this tap.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }

    private func drillRow(_ title: String, inches: Double?, name: String, major: Double, pitch: Double, style: TapStyle, unit: UnitSystem) -> some View {
        let percent = inches.flatMap { ShopMath.percentOfThread(major: major, pitch: pitch, drill: $0, style: style) }
        let size: String = {
            guard let inches else { return "—" }
            let label = name.isEmpty ? DrillCatalog.label(forInches: inches, family: unit == .metric ? .metric : .inch) : name
            let decimal = ShopFormat.drillSize(inches, unit: unit, locale: .current)
            if label == decimal || label.hasSuffix(unit.lengthUnit) {
                return "\(decimal) \(unit.lengthUnit)"
            }
            return "\(label) (\(decimal) \(unit.lengthUnit))"
        }()
        return HStack {
            Text(title).font(.body)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(size).font(.body.weight(.semibold))
                Text(percent == nil ? "Percent not set" : "\(ShopFormat.percent(percent, locale: .current)) of thread")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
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
                    valueRow(unit == .inch ? "SFM" : "SMM", "\(ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current)) \(unit.surfaceUnit)")
                    valueRow("RPM", "\(ShopFormat.rpm(derived.rpm, locale: .current)) rev/min")
                    valueRow("Pitch", tool.pitchInches > 0 ? "\(ShopFormat.fixed(unit == .metric ? UnitConversion.millimeters(inches: tool.pitchInches) : tool.pitchInches, fractionDigits: 4, locale: .current)) \(unit == .inch ? "in/rev" : "mm/rev")" : "—")
                    valueRow("Rigid feed", "\(ShopFormat.feed(derived.rigidTapInchesPerMinute, unit: unit, locale: .current)) \(unit.feedUnit)")
                    if material.hasDrill {
                        let style: TapStyle = tool.includesCut || !tool.includesForm ? .cut : .form
                        drillRow("Drill", inches: material.drillInches, name: material.drillName, major: tool.majorDiameterInches, pitch: tool.pitchInches, style: style, unit: unit)
                    }
                } else if tool.kind == .drill {
                    HStack(alignment: .top) {
                        MetricColumn(title: unit == .inch ? "SFM" : "SMM", value: ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current), unit: unit.surfaceUnit)
                        MetricColumn(title: "RPM", value: ShopFormat.rpm(derived.rpm, locale: .current), unit: "rev/min")
                        MetricColumn(title: unit == .inch ? "IPR" : "mm/rev", value: ShopFormat.chip(material.chipInches, unit: unit, locale: .current), unit: unit == .inch ? unit.revolutionUnit : "")
                        MetricColumn(title: unit == .inch ? "IPM" : "Feed", value: ShopFormat.feed(derived.inchesPerMinute, unit: unit, locale: .current), unit: unit.feedUnit)
                    }
                } else {
                    HStack(alignment: .top) {
                        MetricColumn(title: unit == .inch ? "SFM" : "SMM", value: ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current), unit: unit.surfaceUnit)
                        MetricColumn(title: "RPM", value: ShopFormat.rpm(derived.rpm, locale: .current), unit: "rev/min")
                        MetricColumn(title: "Chip load", value: ShopFormat.chip(material.chipInches, unit: unit, locale: .current), unit: unit.chipUnit)
                        MetricColumn(title: unit == .inch ? "IPM" : "Feed", value: ShopFormat.feed(derived.inchesPerMinute, unit: unit, locale: .current), unit: unit.feedUnit)
                    }
                    if let ipr = derived.inchesPerRevolution {
                        let amount = ShopFormat.chip(ipr, unit: unit, locale: .current)
                        Text(unit == .inch ? "IPR \(amount) \(unit.revolutionUnit)" : "\(amount) \(unit.revolutionUnit)")
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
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
            let pitch = ShopFormat.fixed(unit == .metric ? UnitConversion.millimeters(inches: tool.pitchInches) : tool.pitchInches, fractionDigits: 4, locale: .current)
            let feed = ShopFormat.feed(derived.rigidTapInchesPerMinute, unit: unit, locale: .current)
            let rpm = ShopFormat.rpm(derived.rpm, locale: .current)
            return "Rigid tapping feed is \(pitch) \(unit == .inch ? "in/rev" : "mm/rev") × \(rpm) RPM = \(feed) \(unit.feedUnit). \(ShopCopy.disclaimer)"
        }
        return ShopCopy.disclaimer
    }
}
