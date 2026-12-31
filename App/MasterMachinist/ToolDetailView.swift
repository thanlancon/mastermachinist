import SwiftUI
import SwiftData
import MachinistCore

/// One tool: a header with its icon and type, a sketch with its sizes in two columns, then a table
/// with one row per material. Duplicate and Delete live in ⋯; Open in Speed & Feed takes it to the calculator.
struct ToolDetailView: View {
    @Environment(\.modelContext) private var context
    @Query private var tools: [SDTool]
    var toolID: UUID

    @State private var editing = false
    @State private var addingMaterial = false
    @State private var editingMaterial: SDMaterial?
    /// Picked with Copy in the material form; its copy opens once that form closes.
    @State private var nextCopy: SDMaterial?
    @State private var copyingMaterial: SDMaterial?
    @State private var confirmDelete = false
    @State private var openedCopy: OpenTool?
    @State private var openSpeedFeed = false

    private var tool: SDTool? { tools.first { $0.id == toolID } }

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
            // The name is the first row, so the bar shows only Back, the star, ⋯, and Edit.
            ToolbarItem(placement: .principal) { Text("") }
            if let tool {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        tool.isFavorite.toggle()
                        context.saveOrReport()
                    } label: {
                        Image(systemName: tool.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(tool.isFavorite ? Theme.star : Theme.blue)
                    }
                    .accessibilityLabel(tool.isFavorite ? "Unfavorite" : "Favorite")
                    .accessibilityIdentifier("tool-favorite")
                    MoreMenu(identifier: "tool-more") {
                        Button {
                            if let id = LibraryController.duplicate(tool, in: context) {
                                openedCopy = OpenTool(id: id)
                            }
                        } label: {
                            Label("Duplicate tool", systemImage: "plus.square.on.square")
                        }
                        .accessibilityIdentifier("duplicate-tool")
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete tool", systemImage: "trash")
                        }
                    }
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
        .sheet(item: $editingMaterial, onDismiss: {
            copyingMaterial = nextCopy
            nextCopy = nil
        }) { material in
            if let tool {
                MaterialEditorView(tool: tool, existing: material, unit: appUnit) { nextCopy = $0 }
            }
        }
        .sheet(item: $copyingMaterial) { material in
            if let tool {
                MaterialEditorView(tool: tool, existing: nil, unit: appUnit, copying: material)
            }
        }
        .navigationDestination(item: $openedCopy) { item in
            ToolDetailView(toolID: item.id).backLink(tool?.name ?? "Tool")
        }
        .navigationDestination(isPresented: $openSpeedFeed) {
            SpeedFeedScreen().backLink(tool?.name ?? "Tool")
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
        let materials = tool.materials.sorted { $0.sortIndex < $1.sortIndex }
        List {
            Section {
                header(tool)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            .listSectionSpacing(6)
            Section {
                sizes(tool, unit: unit)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            if tool.kind == .tap {
                Section {
                    tapDrillRows(percent: tool.threadPercent, tool: tool, unit: unit, idPrefix: "detail-drill")
                } header: {
                    SectionTitle("Tap drills")
                }
            }
            Section {
                speedHeader(tool)
                ForEach(materials) { material in
                    Button {
                        editingMaterial = material
                    } label: {
                        materialRow(material, tool: tool, unit: unit)
                    }
                    .foregroundStyle(Theme.label)
                    .accessibilityIdentifier("tool-material-\(FeedsStore.shared.title(material))")
                }
                Button {
                    addingMaterial = true
                } label: {
                    Label("Add material", systemImage: "plus")
                        .font(.subheadline)
                }
                .accessibilityIdentifier("add-material")
            } header: {
                SectionTitle("Speeds and feeds")
            } footer: {
                Text(materials.isEmpty ? "Add a material. \(ShopCopy.noRecommendedSpeeds)" : footer(tool, unit: unit))
            }
            Section {
                Button {
                    openInSpeedFeed(tool)
                } label: {
                    Text("Open in Speed & Feed")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("tool-open-speed-feed")
            }
            if !tool.notes.isEmpty {
                Section {
                    Text(tool.notes).font(.subheadline)
                } header: {
                    SectionTitle("Notes")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .environment(\.defaultMinListRowHeight, 34)
        .contentMargins(.top, 0, for: .scrollContent)
    }

    /// Icon, name, and a gray line: type, machine, T number, tool material, coating, manufacturer. The in | mm switch on the right.
    private func header(_ tool: SDTool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            ToolIcon(type: tool.toolType, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.name.isEmpty ? "Untitled" : tool.name)
                    .font(.title3.bold())
                    .lineLimit(2)
                    .accessibilityIdentifier("tool-title")
                Text(headerLine(tool))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                    .accessibilityIdentifier("tool-type-line")
            }
            Spacer(minLength: 6)
            Picker("Units", selection: Binding(get: { appUnit }, set: { unitRaw = $0.rawValue })) {
                Text("in").tag(UnitSystem.inch)
                Text("mm").tag(UnitSystem.metric)
            }
            .pickerStyle(.segmented)
            .frame(width: 86)
            .accessibilityIdentifier("unit-switch")
        }
    }

    private func headerLine(_ tool: SDTool) -> String {
        var parts = [tool.kind == .tap && tool.toolType == .tap ? tool.tapType.title : tool.toolType.title, tool.toolType.machine.title]
        if !tool.toolNumber.isEmpty { parts.append("T\(tool.toolNumber)") }
        parts.append(tool.toolMaterial.title)
        if !tool.coating.isEmpty, tool.coating != "Uncoated" { parts.append(tool.coating) }
        if !tool.maker.isEmpty { parts.append(tool.maker) }
        return parts.joined(separator: " · ")
    }

    /// The sketch on the left and the sizes in two columns on the right.
    private func sizes(_ tool: SDTool, unit: UnitSystem) -> some View {
        let boxes = sizeBoxes(tool, unit: unit)
        return HStack(alignment: .center, spacing: 8) {
            ToolSketch(type: tool.toolType)
                .frame(width: 104, height: 112)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(boxes, id: \.title) { box in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(box.title)
                            .font(.caption2)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                        Text(box.value.isEmpty ? "—" : box.value)
                            .font(.subheadline.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func sizeBoxes(_ tool: SDTool, unit: UnitSystem) -> [(title: String, value: String)] {
        let snapshot = tool.snapshot()
        var boxes: [(title: String, value: String)] = []
        if tool.kind == .tap {
            let thread = ThreadName.display(size: tool.threadSize, series: tool.threadSeries)
            boxes.append(("Thread", thread))
            boxes.append(("Major Ø", size(tool.majorDiameterInches, unit: unit)))
            if tool.pitchInches > 0 {
                if unit == .inch {
                    boxes.append(("TPI", ShopFormat.trimmed(1 / tool.pitchInches, maxDigits: 1, minDigits: 0, locale: .current)))
                }
                boxes.append(("Pitch", size(tool.pitchInches, unit: unit)))
            }
        }
        for field in tool.toolType.fields {
            let value = snapshot.display(field, unit: unit, locale: .current)
            let shown = field.format == .length && !value.isEmpty ? "\(value) \(unit.lengthUnit)" : value
            boxes.append((field.title, shown))
        }
        return boxes
    }

    /// Column titles for the speeds table.
    private func speedHeader(_ tool: SDTool) -> some View {
        let titles = columnTitles(tool)
        return HStack(spacing: 4) {
            Text("Material").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(titles, id: \.self) { title in
                Text(title).frame(width: 64, alignment: .trailing)
            }
            Color.clear.frame(width: 8)
        }
        .font(.caption2)
        .foregroundStyle(Theme.secondary)
        .textCase(.uppercase)
        .accessibilityHidden(true)
    }

    private func columnTitles(_ tool: SDTool) -> [String] {
        let unit = appUnit
        switch tool.kind {
        case .endMill: return ["RPM", unit == .inch ? "IPM" : "mm/min", "DOC / WOC"]
        case .drill: return ["RPM", unit == .inch ? "IPM" : "mm/min", "Peck"]
        case .tap: return ["RPM", unit == .inch ? "IPM" : "mm/min", "Thread"]
        case .turning: return [unit == .inch ? "SFM" : "m/min", unit == .inch ? "IPR" : "mm/rev", "DOC"]
        }
    }

    /// One material as one row: name, then the three columns. Its spoken label reads like the old two-line row.
    private func materialRow(_ material: SDMaterial, tool: SDTool, unit: UnitSystem) -> some View {
        let derived = CuttingMath.derive(
            kind: tool.feedKind,
            diameterInches: tool.cuttingDiameterInches,
            flutes: tool.fluteCount,
            pitchInches: tool.pitchInches,
            inputs: CuttingInputs(surfaceFeetPerMinute: material.surfaceFeetPerMinute, chipInches: material.chipInches)
        )
        let feed = tool.feedKind == .tap ? derived.rigidTapInchesPerMinute : derived.inchesPerMinute
        let rpmText = ShopFormat.rpm(derived.rpm, locale: .current)
        let feedText = ShopFormat.feed(feed, unit: unit, locale: .current)
        let digits = ShopFormat.lengthDigits(unit)
        func short(_ inches: Double) -> String {
            inches > 0 ? ShopFormat.fixed(unit == .metric ? UnitConversion.millimeters(inches: inches) : inches, fractionDigits: digits - 1, locale: .current) : "—"
        }
        var columns: [String]
        var spoken = [material.name.isEmpty ? "Material" : material.name]
        switch tool.kind {
        case .turning:
            let sfm = ShopFormat.surface(material.surfaceFeetPerMinute, unit: unit, locale: .current)
            let ipr = material.chipInches > 0 ? ShopFormat.fixed(unit == .metric ? UnitConversion.millimeters(inches: material.chipInches) : material.chipInches, fractionDigits: digits, locale: .current) : "—"
            columns = [sfm, ipr, short(material.depthOfCutInches)]
            spoken.append("\(sfm) \(unit.surfaceUnit)")
            spoken.append("\(ipr) \(unit.revolutionUnit)")
        default:
            columns = [rpmText, feedText]
            spoken.append("\(rpmText) rpm")
            spoken.append("\(feedText) \(unit == .inch ? "ipm" : "mm/min")")
            switch tool.kind {
            case .endMill:
                columns.append(material.depthOfCutInches > 0 || material.widthOfCutInches > 0
                               ? "\(short(material.depthOfCutInches)) / \(short(material.widthOfCutInches))" : "—")
            case .drill:
                columns.append(short(material.peckInches))
            default:
                columns.append(ShopFormat.percent(material.threadPercent ?? tool.threadPercent, locale: .current))
            }
        }
        let use = FeedsStore.shared.useLine(material)
        if !use.isEmpty { spoken.insert(use, at: 1) }
        let cuts = cutLine(material, tool: tool, unit: unit)
        if !cuts.isEmpty { spoken.append(cuts) }
        if tool.kind == .tap, let percent = material.threadPercent {
            spoken.append("Thread \(ShopFormat.percent(percent, locale: .current))")
        }
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text(material.name.isEmpty ? "Material" : material.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if !use.isEmpty {
                    Text(use)
                        .lineLimit(1)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
            }
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(columns.enumerated()), id: \.offset) { _, text in
                Text(text)
                    .font(.subheadline.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 64, alignment: .trailing)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 8)
        }
        .contentShape(Rectangle())
        .accessibilityLabel(spoken.joined(separator: " · "))
    }

    private func size(_ inches: Double, unit: UnitSystem) -> String {
        inches > 0 ? "\(ShopFormat.length(inches, unit: unit, locale: .current)) \(unit.lengthUnit)" : ""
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
                    Text(ShopFormat.drill(name: choice.drill.name, inches: choice.drill.inches, unit: unit, locale: .current))
                        .font(.subheadline.weight(.semibold))
                    Text("\(ShopFormat.percent(choice.percent, locale: .current))")
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
                .font(.subheadline)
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
            Text(value).font(.subheadline.weight(.semibold))
        }
        .font(.subheadline)
    }

    private func footer(_ tool: SDTool, unit: UnitSystem) -> String {
        if tool.kind == .turning {
            return "On the lathe the RPM comes from the part diameter, so open Speed & Feed and type it there. \(ShopCopy.disclaimer)"
        }
        if tool.feedKind == .tap, let material = tool.materials.sorted(by: { $0.sortIndex < $1.sortIndex }).first, tool.pitchInches > 0 {
            let derived = CuttingMath.derive(
                kind: .tap,
                diameterInches: tool.cuttingDiameterInches,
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

    /// Sets Speed & Feed up for this tool, then opens it: machine type, operation, the tool or its insert, and its first material.
    private func openInSpeedFeed(_ tool: SDTool) {
        let store = FeedsStore.shared
        store.speedFeed = SpeedFeedState.picking(tool, from: store.speedFeed, book: store.book)
        openSpeedFeed = true
    }
}
