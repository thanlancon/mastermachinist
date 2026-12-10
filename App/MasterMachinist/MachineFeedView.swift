import SwiftUI
import SwiftData
import MachinistCore

// MARK: - Feeds tab with its sub menu

/// The Feeds sub menus: the Feeds calculator and Machine & Feed.
enum FeedsSection: String, CaseIterable, Identifiable {
    case calculator, machineFeed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calculator: return "Feeds"
        case .machineFeed: return "Machine & Feed"
        }
    }
}

struct FeedsTab: View {
    @AppStorage("feedsSubmenu") private var sectionRaw = FeedsSection.calculator.rawValue

    private var section: FeedsSection { FeedsSection(rawValue: sectionRaw) ?? .calculator }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch section {
                case .calculator: FeedsScreen()
                case .machineFeed: MachineFeedScreen()
                }
            }
            .frame(maxHeight: .infinity)
            Divider()
            HStack(spacing: 8) {
                ForEach(FeedsSection.allCases) { item in
                    Button {
                        sectionRaw = item.rawValue
                    } label: {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .foregroundStyle(section == item ? Color.white : Theme.blue)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(section == item ? Theme.blue : Theme.blue.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(section == item ? .isSelected : [])
                    .accessibilityIdentifier("feeds-section-\(item.rawValue)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.background)
        }
    }
}

// MARK: - Machine & Feed

/// Pick a machine, a tool from My Tools, and one of that tool's materials. Speeds and feeds come from the
/// tool's saved values and are fitted to the machine. Every number can be typed over; the button beside it
/// puts the calculated value back.
struct MachineFeedScreen: View {
    @ObservedObject private var store = FeedsStore.shared
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    @State private var addingMaterial: SDTool?

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var state: MachineFeedState { store.machineFeed }
    private var machine: MachineProfile? { store.machine(id: state.machineID) }

    private var shownTools: [SDTool] {
        guard !state.manufacturer.isEmpty else { return tools }
        return tools.filter { $0.maker.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(state.manufacturer) == .orderedSame }
    }

    private var tool: SDTool? {
        guard let id = state.toolID else { return nil }
        return tools.first { $0.id == id }
    }

    private func materials(of tool: SDTool) -> [SDMaterial] {
        tool.materials.sorted { lhs, rhs in
            if lhs.sortIndex != rhs.sortIndex { return lhs.sortIndex < rhs.sortIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private var material: SDMaterial? {
        guard let tool, let id = state.materialID else { return nil }
        return tool.materials.first { $0.id == id }
    }

    private var input: MachineCutInput? {
        guard let tool, let material else { return nil }
        let d = tool.cuttingDiameterInches
        var doc = material.depthOfCutInches
        var woc = material.widthOfCutInches
        if tool.kind == .endMill {
            if doc <= 0 { doc = d * ToolSpeedDefaultsMath.millOperation.depthFraction }
            if woc <= 0 { woc = d * ToolSpeedDefaultsMath.millOperation.widthFraction }
        }
        let source = ToolSpeedDefaultsMath.source(id: material.sourceMaterialID, name: material.name, in: store.book)
        return MachineCutInput(
            kind: tool.kind,
            diameter: d,
            flutes: tool.fluteCount,
            pitch: tool.pitchInches,
            surfaceFeetPerMinute: material.surfaceFeetPerMinute,
            chip: material.chipInches,
            depthOfCut: doc,
            widthOfCut: woc,
            unitPower: source?.values.unitPower ?? 0
        )
    }

    private var result: MachineCutResult? {
        input.flatMap { MachineFeedMath.solve(input: $0, machine: machine, manual: state.manual) }
    }

    var body: some View {
        NavigationStack {
            Form {
                machineSection
                toolSection
                materialSection
                if let tool, let input, let result {
                    resultSection(tool: tool, input: input, result: result)
                    loadSection(input: input, result: result)
                }
                Section {
                    Text("Numbers start from the speeds and feeds saved on the tool for this material, then fit the machine. \(ShopCopy.disclaimer)")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .background(Theme.background)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Machine & Feed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Units", selection: $unitRaw) {
                        Text("in").tag(UnitSystem.inch.rawValue)
                        Text("mm").tag(UnitSystem.metric.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 100)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { FeedsScreen.endEditing() }
                        .accessibilityIdentifier("keyboard-done")
                }
            }
            .sheet(item: $addingMaterial) { tool in
                MaterialEditorView(tool: tool, existing: nil, unit: unit)
            }
            .onAppear(perform: fixPicks)
            .onChange(of: tools.count) { _, _ in fixPicks() }
            .onChange(of: tool?.materials.count ?? 0) { _, _ in fixPicks() }
            .task { store.absorbManufacturers(tools.map(\.maker)) }
        }
    }

    /// Drops picks that no longer exist, and picks the tool's first material when none is picked.
    private func fixPicks() {
        var next = store.machineFeed
        if let id = next.machineID, store.machine(id: id) == nil { next.machineID = nil }
        if let id = next.toolID, !tools.contains(where: { $0.id == id }) {
            next.toolID = nil
            next.materialID = nil
        }
        if let tool = next.toolID.flatMap({ id in tools.first { $0.id == id } }) {
            if next.materialID.map({ id in !tool.materials.contains { $0.id == id } }) ?? true {
                next.materialID = materials(of: tool).first?.id
                next.manual = MachineCutManual()
            }
        }
        if next != store.machineFeed { store.machineFeed = next }
    }

    // MARK: Pickers

    private var machineSection: some View {
        Section {
            Picker("Machine", selection: Binding(
                get: { state.machineID ?? "" },
                set: { store.machineFeed.machineID = $0.isEmpty ? nil : $0 }
            )) {
                Text("No machine").tag("")
                ForEach(store.bench.machines) { machine in
                    Text(machine.name.isEmpty ? "Untitled machine" : machine.name).tag(machine.id)
                }
            }
            .accessibilityIdentifier("mf-machine")
            if let machine {
                Text(MachineText.summary(machine, unit: unit))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            NavigationLink(store.bench.machines.isEmpty ? "Add a machine" : "Machines") { MachinesListView() }
                .accessibilityIdentifier("mf-machines")
        } header: {
            Text("1. Machine")
        }
    }

    private var toolSection: some View {
        Section {
            Picker("Manufacturer", selection: Binding(
                get: { state.manufacturer },
                set: { store.machineFeed.manufacturer = $0 }
            )) {
                Text("All").tag("")
                ForEach(store.manufacturers, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("mf-manufacturer")
            Picker("Tool", selection: Binding(
                get: { state.toolID },
                set: { newID in
                    var next = store.machineFeed
                    next.toolID = newID
                    next.materialID = newID.flatMap { id in tools.first { $0.id == id } }.flatMap { materials(of: $0).first?.id }
                    next.manual = MachineCutManual()
                    store.machineFeed = next
                }
            )) {
                Text("Pick a tool").tag(UUID?.none)
                ForEach(orderedTools) { tool in
                    Text(toolLabel(tool)).tag(UUID?.some(tool.id))
                }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("mf-tool")
            if let tool {
                Text(toolSummary(tool))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        } header: {
            Text("2. Tool")
        } footer: {
            if tools.isEmpty {
                Text("Add tools in Library > My Tool first.")
            } else if shownTools.isEmpty {
                Text("No tools from \(state.manufacturer). Pick All to see every tool.")
            }
        }
    }

    @ViewBuilder
    private var materialSection: some View {
        if let tool {
            let list = materials(of: tool)
            Section {
                if list.isEmpty {
                    Label("This tool has no materials yet. Add one to get speeds and feeds.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                } else {
                    Picker("Material", selection: Binding(
                        get: { state.materialID },
                        set: { newID in
                            var next = store.machineFeed
                            next.materialID = newID
                            next.manual = MachineCutManual()
                            store.machineFeed = next
                        }
                    )) {
                        ForEach(list) { material in
                            Text(material.name.isEmpty ? "Untitled" : material.name).tag(UUID?.some(material.id))
                        }
                    }
                    .accessibilityIdentifier("mf-material")
                }
                if list.isEmpty {
                    Button {
                        addingMaterial = tool
                    } label: {
                        Label("Add a material", systemImage: "plus")
                    }
                    .accessibilityIdentifier("mf-add-material")
                }
            } header: {
                Text("3. Material")
            } footer: {
                Text("Only the materials saved on this tool are listed.")
            }
        }
    }

    /// End mills, then drills, then taps, each A to Z.
    private var orderedTools: [SDTool] {
        [ToolKind.endMill, .drill, .tap].flatMap { kind in shownTools.filter { $0.kind == kind } }
    }

    private func toolLabel(_ tool: SDTool) -> String {
        let name = tool.name.isEmpty ? tool.kind.title : tool.name
        let label = "\(name) (\(tool.kind.title))"
        return tool.maker.isEmpty ? label : "\(label) · \(tool.maker)"
    }

    private func toolSummary(_ tool: SDTool) -> String {
        var parts = ["\(ShopFormat.length(tool.cuttingDiameterInches, unit: unit, locale: .current)) \(unit.lengthUnit)", tool.toolMaterial.title]
        if tool.kind == .endMill, tool.fluteCount > 0 { parts.insert(tool.fluteCount == 1 ? "1 flute" : "\(tool.fluteCount) flutes", at: 1) }
        if tool.kind == .tap, !tool.threadSize.isEmpty { parts.insert(ThreadName.display(size: tool.threadSize, series: tool.threadSeries), at: 0) }
        if !tool.maker.isEmpty { parts.append(tool.maker) }
        return parts.joined(separator: " · ")
    }

    // MARK: Results

    private func edit(_ change: (inout MachineCutManual) -> Void) {
        var manual = store.machineFeed.manual
        change(&manual)
        store.machineFeed.manual = manual
    }

    private func resultSection(tool: SDTool, input: MachineCutInput, result: MachineCutResult) -> some View {
        let manual = state.manual
        let lengthFactor = unit == .metric ? ShopMath.millimetersPerInch : 1
        return Section {
            if !result.limitedBy.isEmpty {
                Label("Limited by machine: \(result.limitedBy.map(\.title).joined(separator: ", "))", systemImage: "gauge.with.dots.needle.bottom.50percent")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("mf-limited")
            }
            MachineFeedField(
                title: "RPM", unit: "RPM", value: result.rpm, digits: 0, manual: manual.rpm != nil,
                reference: abs(result.materialRPM - result.rpm) > 0.5 ? "Material: \(ShopFormat.integerGrouped(Int(result.materialRPM.rounded()))) RPM" : nil,
                key: "rpm",
                onEdit: { value in edit { $0.rpm = value } },
                onRecalc: { edit { $0.rpm = nil } }
            )
            if tool.kind == .tap {
                LabeledContent("Feed", value: "\(ShopFormat.feed(result.feedRate, unit: unit, locale: .current)) \(unit.feedUnit)")
                    .accessibilityIdentifier("mf-tap-feed")
                Text("A tap's feed is the pitch × RPM, so change the RPM to change it.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            } else {
                MachineFeedField(
                    title: tool.kind == .endMill ? "Chip load" : "Feed/rev",
                    unit: tool.kind == .endMill ? unit.chipUnit : unit.revolutionUnit,
                    value: result.chip * lengthFactor, digits: unit == .metric ? 3 : 4, manual: manual.chip != nil,
                    reference: abs(result.materialChip - result.chip) > 1e-6 ? "Material: \(FeedsUnits.chip(result.materialChip, unit))" : nil,
                    key: "chip",
                    onEdit: { value in edit { $0.chip = value / lengthFactor; $0.feedRate = nil } },
                    onRecalc: { edit { $0.chip = nil } }
                )
                MachineFeedField(
                    title: "Feed", unit: unit.feedUnit,
                    value: result.feedRate * lengthFactor, digits: unit == .metric ? 0 : 2, manual: manual.feedRate != nil,
                    reference: abs(result.materialFeedRate - result.feedRate) > 0.005 ? "Material: \(ShopFormat.feed(result.materialFeedRate, unit: unit, locale: .current)) \(unit.feedUnit)" : nil,
                    key: "feed",
                    onEdit: { value in edit { $0.feedRate = value / lengthFactor; $0.chip = nil } },
                    onRecalc: { edit { $0.feedRate = nil } }
                )
            }
            if tool.kind == .endMill {
                MachineFeedField(
                    title: "Depth of cut", unit: unit.lengthUnit,
                    value: result.depthOfCut * lengthFactor, digits: ShopFormat.lengthDigits(unit), manual: manual.depthOfCut != nil,
                    reference: nil, key: "doc",
                    onEdit: { value in edit { $0.depthOfCut = value / lengthFactor } },
                    onRecalc: { edit { $0.depthOfCut = nil } }
                )
                MachineFeedField(
                    title: "Width of cut", unit: unit.lengthUnit,
                    value: result.widthOfCut * lengthFactor, digits: ShopFormat.lengthDigits(unit), manual: manual.widthOfCut != nil,
                    reference: nil, key: "woc",
                    onEdit: { value in edit { $0.widthOfCut = value / lengthFactor } },
                    onRecalc: { edit { $0.widthOfCut = nil } }
                )
            }
            if let material, tool.kind == .drill, material.peckInches > 0 {
                LabeledContent("Peck", value: "\(ShopFormat.length(material.peckInches, unit: unit, locale: .current)) \(unit.lengthUnit)")
            }
            LabeledContent("Surface speed", value: "\(ShopFormat.surface(result.surfaceFeetPerMinute, unit: unit, locale: .current)) \(unit.surfaceUnit)")
            ForEach(result.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Button {
                store.machineFeed.manual = MachineCutManual()
            } label: {
                Label("Reset all to calculated", systemImage: "arrow.counterclockwise")
            }
            .disabled(manual.isEmpty)
            .accessibilityIdentifier("mf-reset")
        } header: {
            Text("Speeds and feeds")
        } footer: {
            Text(machine == nil
                 ? "Pick a machine to fit these to its limits. Type over any number; the circle arrow beside it puts the calculated value back."
                 : "Calculated to fit the machine. When RPM is held, the feed drops with it so the chip load stays the same. Type over any number; the circle arrow beside it puts the calculated value back.")
        }
    }

    private func loadSection(input: MachineCutInput, result: MachineCutResult) -> some View {
        Section {
            if tool?.kind != .tap {
                LabeledContent("Removal", value: "\(FeedsUnits.removal(result.removalRate, unit)) \(FeedsUnits.removalUnit(unit))")
            }
            if let hp = result.horsepower {
                LabeledContent("Power", value: loadText(FeedsUnits.power(hp, unit), result.availableHorsepower.map { FeedsUnits.power($0, unit) }, FeedsUnits.powerUnit(unit)))
                    .accessibilityIdentifier("mf-power")
                if let torque = result.torque {
                    LabeledContent("Torque", value: loadText(MachineText.torque(torque, unit), result.availableTorque.map { MachineText.torque($0, unit) }, MachineText.torqueUnit(unit)))
                        .accessibilityIdentifier("mf-torque")
                }
            } else if tool?.kind == .tap {
                Text("Tapping power and torque aren't checked.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            } else {
                Text("Power and torque aren't checked: this material isn't linked to the Materials list. Edit the material on the tool and pick it from the Materials list to link it.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        } header: {
            Text("Load")
        } footer: {
            if result.horsepower != nil, machine != nil, result.availableHorsepower != nil {
                Text("Shown as needed of available at this RPM.")
            }
        }
    }

    private func loadText(_ needed: String, _ available: String?, _ unitText: String) -> String {
        if let available { return "\(needed) of \(available) \(unitText)" }
        return "\(needed) \(unitText)"
    }
}

/// A number on Machine & Feed with a recalc button beside it. The button is lit when the value was typed.
struct MachineFeedField: View {
    var title: String
    var unit: String
    var value: Double
    var digits: Int
    var manual: Bool
    var reference: String?
    var key: String
    var onEdit: (Double) -> Void
    var onRecalc: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                NumberField(title: title, unit: unit, value: Binding(get: { value }, set: { onEdit($0) }), digits: digits, fixed: true)
                Button(action: onRecalc) {
                    Image(systemName: manual ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.triangle.2.circlepath.circle")
                        .font(.title3)
                        .foregroundStyle(manual ? Theme.blue : Theme.tertiary)
                }
                .buttonStyle(.borderless)
                .disabled(!manual)
                .accessibilityLabel("Recalculate \(title)")
                .accessibilityIdentifier("recalc-\(key)")
            }
            if manual {
                Text("Typed by hand")
                    .font(.caption2)
                    .foregroundStyle(Theme.blue)
            }
            if let reference {
                Text(reference)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityIdentifier("ref-\(key)")
            }
        }
    }
}
