import SwiftUI
import SwiftData
import MachinistCore

/// Save to tool: puts the numbers on Speed & Feed on a My Tools tool, under a material, operation, and machine.
/// When that combination already has numbers, the old and new ones show side by side and Save becomes Replace.
struct SpeedFeedSaveView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @ObservedObject private var store = FeedsStore.shared

    let input: SpeedFeedInput
    let numbers: SpeedFeedSaved
    let thread: ThreadResult?
    let toolMaterial: CutToolMaterial
    let unit: UnitSystem
    /// My Tools tools that run this cut.
    let tools: [SDTool]
    var onSave: (SDTool, SDMaterial) -> Void

    @State private var toolID: UUID?
    @State private var newType: ToolType
    @State private var newName: String
    @State private var material: String
    @State private var operation: ToolOperation?
    @State private var machineID: String

    init(input: SpeedFeedInput, numbers: SpeedFeedSaved, thread: ThreadResult?, toolMaterial: CutToolMaterial, unit: UnitSystem,
         tools: [SDTool], tool: SDTool?, saved: SDMaterial?, materialName: String, machineID: String?,
         onSave: @escaping (SDTool, SDMaterial) -> Void) {
        self.input = input
        self.numbers = numbers
        self.thread = thread
        self.toolMaterial = toolMaterial
        self.unit = unit
        self.tools = tools
        self.onSave = onSave
        let type = tool?.toolType ?? ToolType.types(for: input).first ?? .endMill
        _toolID = State(initialValue: tool?.id)
        _newType = State(initialValue: type)
        _newName = State(initialValue: Self.suggestedName(type, input: input, thread: thread, unit: unit))
        _material = State(initialValue: saved?.name ?? materialName)
        // A picked saved material keeps its own operation, even none, so saving again replaces it.
        _operation = State(initialValue: saved.map(\.operation) ?? Self.usualOperation(type, input: input))
        _machineID = State(initialValue: machineID ?? "")
    }

    private var tool: SDTool? { toolID.flatMap { id in tools.first { $0.id == id } } }
    private var type: ToolType { tool?.toolType ?? newType }
    private var name: String { material.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var machines: [MachineProfile] {
        store.bench.machines
            .filter { SpeedFeedMachineKind.of($0.type) == input.kind }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var pickedMachineID: String { machines.contains { $0.id == machineID } ? machineID : "" }

    /// The material already saved for this name, operation, and machine.
    private var existing: SDMaterial? {
        let wanted = LibraryText.normalize(name)
        guard !wanted.isEmpty else { return nil }
        return tool?.materials.sorted { $0.sortIndex < $1.sortIndex }.first {
            LibraryText.normalize($0.name) == wanted && $0.operation == operation && (store.machine(for: $0)?.id ?? "") == pickedMachineID
        }
    }

    private var problem: String? {
        if name.isEmpty { return "Pick or type a material." }
        guard tool == nil else { return nil }
        if newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Name the new tool." }
        if newType == .tap || newType == .threadMill, thread == nil { return "Pick a thread size on Speed & Feed first." }
        if newType != .tap, input.kind == .mill, input.diameter <= 0 { return "Type the tool diameter on Speed & Feed first." }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Save to", selection: Binding(get: { toolID }, set: pick(tool:))) {
                        Text("New tool").tag(UUID?.none)
                        ForEach(tools) { Text($0.name.isEmpty ? $0.toolType.title : $0.name).tag(UUID?.some($0.id)) }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("save-tool-picker")
                    if tool == nil {
                        let types = ToolType.types(for: input)
                        if types.count > 1 {
                            Picker("Tool type", selection: Binding(get: { newType }, set: pick(type:))) {
                                ForEach(types) { Text($0.title).tag($0) }
                            }
                            .accessibilityIdentifier("save-tool-type")
                        }
                        TextField("Tool name", text: $newName)
                            .accessibilityIdentifier("save-tool-name")
                    }
                } header: {
                    SectionTitle("Tool")
                }
                Section {
                    HStack {
                        TextField("Material", text: $material)
                            .accessibilityIdentifier("save-tool-material")
                        materialMenu
                    }
                    if !type.operations.isEmpty {
                        Picker("Operation", selection: $operation) {
                            Text("None").tag(ToolOperation?.none)
                            ForEach(type.operations) { Text($0.title).tag(ToolOperation?.some($0)) }
                        }
                        .accessibilityIdentifier("save-tool-operation")
                    }
                    if !machines.isEmpty {
                        Picker("Machine", selection: Binding(get: { pickedMachineID }, set: { machineID = $0 })) {
                            Text("Any machine").tag("")
                            ForEach(machines) { Text(FeedsStore.name($0)).tag($0.id) }
                        }
                        .accessibilityIdentifier("save-tool-machine")
                    }
                } header: {
                    SectionTitle("Saved for")
                }
                Section {
                    if existing != nil { numberRow("", "Saved now", "New", heading: true) }
                    ForEach(rows, id: \.title) { row in numberRow(row.title, row.old, row.new) }
                } header: {
                    SectionTitle("Numbers")
                } footer: {
                    if let problem {
                        Text(problem)
                    } else if existing != nil {
                        Text("This material already has numbers for this operation and machine. Replace overwrites them.")
                            .accessibilityIdentifier("save-tool-replace-note")
                    } else if let tool, input.kind == .mill, abs(tool.cuttingDiameterInches - input.diameter) > 1e-6 {
                        Text("The diameter on Speed & Feed is not this tool's. RPM will be worked out from the tool's own diameter.")
                    }
                }
            }
            .navigationTitle("Save to tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Save" : "Replace", action: save)
                        .disabled(problem != nil)
                        .accessibilityIdentifier("save-tool-confirm")
                }
            }
        }
    }

    /// The tool's own materials first, then the Materials list by group.
    private var materialMenu: some View {
        Menu {
            if let tool {
                let names = Set(tool.materials.map(\.name)).filter { !$0.isEmpty }.sorted()
                if !names.isEmpty {
                    Section("On this tool") {
                        ForEach(names, id: \.self) { name in Button(name) { material = name } }
                    }
                }
            }
            ForEach(CutMaterialLibrary.groups + otherGroups, id: \.self) { group in
                let items = store.book.materials.filter { $0.values.group == group }
                if !items.isEmpty {
                    Menu(group) {
                        ForEach(items) { item in Button(item.values.name) { material = item.values.name } }
                    }
                }
            }
        } label: {
            Image(systemName: "list.bullet")
        }
        .accessibilityLabel("Choose a material")
        .accessibilityIdentifier("save-tool-material-list")
    }

    private var otherGroups: [String] {
        Set(store.book.materials.map(\.values.group)).subtracting(CutMaterialLibrary.groups).sorted()
    }

    private struct Row {
        let title: String
        let old: String?
        let new: String
    }

    private var rows: [Row] {
        func length(_ inches: Double) -> String { inches > 0 ? SpeedFeedText.length(inches, unit) : "—" }
        let old = existing
        var rows = [Row(title: unit == .inch ? "SFM" : "m/min", old: old.map { SpeedFeedText.surface($0.surfaceFeetPerMinute, unit) },
                        new: SpeedFeedText.surface(numbers.surfaceFeetPerMinute, unit))]
        if !input.feedFollowsPitch {
            let title = input.feedsPerTooth ? "Feed per tooth" : "Feed per rev"
            rows.append(Row(title: title, old: old.map { SpeedFeedText.chip($0.chipInches, unit) }, new: SpeedFeedText.chip(numbers.chipInches, unit)))
        }
        if numbers.depthOfCutInches > 0 {
            rows.append(Row(title: "DOC", old: old.map { length($0.depthOfCutInches) }, new: length(numbers.depthOfCutInches)))
        }
        if numbers.widthOfCutInches > 0 {
            rows.append(Row(title: "WOC", old: old.map { length($0.widthOfCutInches) }, new: length(numbers.widthOfCutInches)))
        }
        return rows
    }

    private func numberRow(_ title: String, _ old: String?, _ new: String, heading: Bool = false) -> some View {
        HStack {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            if let old {
                Text(old).foregroundStyle(Theme.secondary).frame(width: 84, alignment: .trailing)
            }
            Text(new).fontWeight(heading ? .regular : .semibold).frame(width: 84, alignment: .trailing)
        }
        .font(heading ? .caption : .subheadline.monospacedDigit())
        .foregroundStyle(heading ? Theme.secondary : Theme.label)
        .accessibilityElement(children: .combine)
    }

    private func pick(tool id: UUID?) {
        toolID = id
        fixOperation()
    }

    private func pick(type: ToolType) {
        // A name the user typed stays; the suggested one follows the type.
        if newName == Self.suggestedName(newType, input: input, thread: thread, unit: unit) {
            newName = Self.suggestedName(type, input: input, thread: thread, unit: unit)
        }
        newType = type
        fixOperation()
    }

    /// Drops an operation the tool can't do.
    private func fixOperation() {
        if operation.map({ !type.operations.contains($0) }) ?? true { operation = Self.usualOperation(type, input: input) }
    }

    private static func usualOperation(_ type: ToolType, input: SpeedFeedInput) -> ToolOperation? {
        if input.kind == .lathe, input.latheCut == .face, type.operations.contains(.facing) { return .facing }
        return type.operations.first
    }

    private static func suggestedName(_ type: ToolType, input: SpeedFeedInput, thread: ThreadResult?, unit: UnitSystem) -> String {
        if type == .tap || type == .threadMill, let size = thread?.size { return "\(size.designation) \(type.title.lowercased())" }
        guard input.kind == .mill, input.diameter > 0 else { return type.title }
        let shown = unit == .metric ? UnitConversion.millimeters(inches: input.diameter) : input.diameter
        let text = ShopFormat.trimmed(shown, maxDigits: ShopFormat.lengthDigits(unit), minDigits: 0, locale: .current)
        return "\(text) \(unit.lengthUnit) \(type.title.lowercased())"
    }

    private func save() {
        guard problem == nil else { return }
        let target = tool ?? makeTool()
        let row: SDMaterial
        if let existing {
            row = existing
        } else {
            row = SDMaterial(name: name, sortIndex: (target.materials.map(\.sortIndex).max() ?? -1) + 1)
            row.operationRaw = operation?.rawValue ?? ""
            row.machineID = pickedMachineID
            if let source = ToolSpeedDefaultsMath.source(id: "", name: name, in: store.book) {
                row.sourceMaterialID = source.id
                row.groupName = source.values.group
            }
            row.tool = target
            context.insert(row)
            target.materials.append(row)
        }
        // Only what this cut has: a drill's peck and depth, notes, and thread % stay as saved.
        row.surfaceFeetPerMinute = numbers.surfaceFeetPerMinute
        if !input.feedFollowsPitch { row.chipInches = numbers.chipInches }
        if numbers.depthOfCutInches > 0 { row.depthOfCutInches = numbers.depthOfCutInches }
        if numbers.widthOfCutInches > 0 { row.widthOfCutInches = numbers.widthOfCutInches }
        target.updatedAt = Date()
        context.saveOrReport()
        onSave(target, row)
        dismiss()
    }

    private func makeTool() -> SDTool {
        let made = SDTool(type: newType, name: newName.trimmingCharacters(in: .whitespacesAndNewlines))
        made.toolMaterial = toolMaterial
        if input.kind == .mill {
            if newType != .tap { made.diameterInches = input.diameter }
            if input.flutes > 0, newType != .tap { made.fluteCount = input.flutes }
            if made.kind == .tap, let thread {
                made.majorDiameterInches = thread.major
                made.pitchInches = thread.pitch
                made.threadPercent = thread.percent
                made.threadSize = thread.size?.size ?? ""
                made.threadSeries = thread.size?.series
            }
        } else if input.noseRadius > 0, newType.fields.contains(where: { $0.key == .cornerRadius }) {
            var specs = made.specs
            specs.set(.cornerRadius, number: input.noseRadius)
            made.specs = specs
        }
        context.insert(made)
        return made
    }
}
