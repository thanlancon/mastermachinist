import SwiftUI
import SwiftData
import MachinistCore

// MARK: - Speed & Feed

/// One screen for mills and lathes. Pick the machine type first; the inputs follow it. Machine, tool, and material
/// are optional and folded into three buttons. Anything past the picked machine turns red, and Fit to machine
/// brings it inside. Every field title opens a card that says what it is and how it is worked out.
struct SpeedFeedScreen: View {
    @ObservedObject private var store = FeedsStore.shared
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    @State private var open: Set<Chip> = []
    @State private var info: SpeedFeedField?
    @State private var addingMaterial: SDTool?
    @State private var savingToTool = false
    /// "Saved to Half carbide", until something changes.
    @State private var savedNote: String?

    enum Chip: String, Hashable { case machine, tool, material }

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var state: SpeedFeedState { store.speedFeed }
    private var kind: SpeedFeedMachineKind { state.kind }
    private var machine: MachineProfile? { store.machine(id: state.machineID) }

    private var machines: [MachineProfile] {
        store.bench.machines
            .filter { SpeedFeedMachineKind.of($0.type) == kind }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var tool: SDTool? {
        guard kind == .mill, let id = state.toolID else { return nil }
        return tools.first { $0.id == id && $0.kind != .turning }
    }

    private var latheTool: SDTool? {
        guard kind == .lathe, let id = state.latheToolID else { return nil }
        return tools.first { $0.id == id && $0.kind == .turning }
    }

    /// The picked tool whose own materials are listed. A lathe tool with none uses the Materials list.
    private var materialTool: SDTool? {
        tool ?? latheTool.flatMap { $0.materials.isEmpty ? nil : $0 }
    }

    private var toolMaterialID: UUID? { kind == .mill ? state.toolMaterialID : state.latheMaterialID }

    private var toolMaterial: SDMaterial? {
        guard let materialTool, let id = toolMaterialID else { return nil }
        return materialTool.materials.first { $0.id == id }
    }

    private var bookMaterial: CutMaterial? {
        guard materialTool == nil else { return nil }
        return state.bookMaterialID.flatMap { store.book.material(id: $0) }
    }

    private var resolved: SpeedFeedResolved {
        SpeedFeedResolved(state: state, tool: tool, latheTool: latheTool, toolMaterial: toolMaterial, bookMaterial: bookMaterial, book: store.book, unit: unit)
    }

    var body: some View {
        let r = resolved
        let result = SpeedFeedMath.solve(input: r.input, machine: machine, fit: state.fit)
        Form {
            if open.contains(.machine) { machineSection }
            if open.contains(.tool) { toolSection(r) }
            if open.contains(.material) { materialSection(r) }
            inputSections(r, result)
            if let result { loadSection(r, result) }
            if kind == .lathe, let result, result.rpm > 0 { programSection(r, result) }
            saveSection(r, result)
            Section {
                ForEach(result?.warnings ?? [], id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text("Tap any name with ⓘ to see what it is and how it is worked out. \(ShopCopy.disclaimer)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .listSectionSpacing(6)
        .contentMargins(.top, 4, for: .scrollContent)
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        // The top stays put: machine type, operation, the three buttons, the red card, and RPM / Feed.
        .safeAreaInset(edge: .top, spacing: 0) {
            header(r, result)
        }
        .navigationTitle("Speed & Feed")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Picker("Units", selection: Binding(get: { unit }, set: { unitRaw = $0.rawValue })) {
                    Text("in").tag(UnitSystem.inch)
                    Text("mm").tag(UnitSystem.metric)
                }
                .pickerStyle(.segmented)
                .frame(width: 92)
                .accessibilityIdentifier("unit-switch")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.endEditing() }
                    .accessibilityIdentifier("keyboard-done")
            }
        }
        .sheet(item: $info) { field in
            SpeedFeedInfoSheet(info: SpeedFeedExplain.info(field, infoContext(r, result)))
        }
        .sheet(item: $addingMaterial) { tool in
            MaterialEditorView(tool: tool, existing: nil, unit: unit)
        }
        .sheet(isPresented: $savingToTool) {
            if let numbers = SpeedFeedSaved(input: r.input, result: result) {
                SpeedFeedSaveView(input: r.input, numbers: numbers, thread: r.thread,
                                  toolMaterial: tool?.toolMaterial ?? state.insert, unit: unit,
                                  tools: tools.filter { $0.toolType.runs(r.input) }, tool: tool ?? latheTool,
                                  saved: toolMaterial, materialName: bookMaterial?.values.name ?? "", machineID: state.machineID, onSave: usedSaved)
            }
        }
        .onAppear(perform: fixPicks)
        .task { store.absorbManufacturers(tools.map(\.maker)) }
    }

    private func change(_ edit: (inout SpeedFeedState) -> Void) {
        var next = store.speedFeed
        edit(&next)
        if next != store.speedFeed {
            store.speedFeed = next
            savedNote = nil
        }
    }

    private func saveSection(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> some View {
        Section {
            Button {
                savingToTool = true
            } label: {
                Text("Save to tool")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .disabled(SpeedFeedSaved(input: r.input, result: result) == nil)
            .accessibilityIdentifier("sf-save-to-tool")
        } footer: {
            if let savedNote {
                Text(savedNote).accessibilityIdentifier("sf-saved-note")
            }
        }
    }

    /// After saving, the screen shows the tool and material just saved. The part's own sizes stay typed.
    private func usedSaved(_ tool: SDTool, _ material: SDMaterial) {
        let r = resolved.input
        change { next in
            let machineID = next.machineID
            let kept = next.typed(.lengthOfCut)
            next = SpeedFeedState.picking(tool, from: next, book: store.book, cut: kind == .lathe ? next.latheCut : nil)
            if next.kind == .lathe { next.latheMaterialID = material.id } else { next.toolMaterialID = material.id }
            next.machineID = machineID
            next.useMachine(of: material)
            next.setTyped(.lengthOfCut, kept)
            // The saved numbers were worked out at this diameter, so show the same RPM.
            if kind == .mill, !r.isThread, abs(tool.cuttingDiameterInches - r.diameter) > 1e-6 { next.setTyped(.diameter, r.diameter) }
        }
        savedNote = "Saved to \(tool.name.isEmpty ? tool.toolType.title : tool.name): \(store.title(material))."
    }

    /// Drops picks that no longer exist.
    private func fixPicks() {
        change { next in
            if let id = next.millMachineID, store.machine(id: id) == nil { next.millMachineID = nil }
            if let id = next.latheMachineID, store.machine(id: id) == nil { next.latheMachineID = nil }
            if let id = next.toolID, !tools.contains(where: { $0.id == id }) {
                next.toolID = nil
                next.toolMaterialID = nil
            }
            if let id = next.latheToolID, !tools.contains(where: { $0.id == id }) {
                next.latheToolID = nil
                next.latheMaterialID = nil
            }
            if let id = next.bookMaterialID, store.book.material(id: id) == nil { next.bookMaterialID = nil }
        }
    }

    private func infoContext(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> SpeedFeedInfoContext {
        SpeedFeedInfoContext(unit: unit, input: r.input, result: result, thread: r.thread, threadStandard: state.thread.standard,
                             threadSide: r.threadSide, machine: machine, sources: r.sourceText)
    }

    // MARK: The top (stays on screen)

    private func header(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                kindButton
                operationMenu
            }
            HStack(spacing: 6) {
                chip(.machine, "Machine", machine.map { $0.name.isEmpty ? "Untitled" : $0.name })
                chip(.tool, "Tool", r.toolLabel)
                chip(.material, "Material", toolMaterial.map(chipTitle) ?? r.materialLabel)
            }
            if let result { capacityCard(r, result) }
            resultBar(result)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(Theme.background)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sf-header")
    }

    /// One button: a tap switches Mill ⇄ Lathe.
    private var kindButton: some View {
        Button {
            change { next in
                next.kind = next.kind == .mill ? .lathe : .mill
                next.fit = false
            }
            open = []
        } label: {
            topLabel("Machine type", "\(kind.title) ⇄")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sf-kind")
        .accessibilityValue(kind.title)
    }

    private var operationMenu: some View {
        Menu {
            if kind == .mill {
                ForEach(MillCut.allCases) { cut in
                    Button { pick(millCut: cut) } label: {
                        if state.millCut == cut { Label(cut.title, systemImage: "checkmark") } else { Text(cut.title) }
                    }
                }
            } else {
                ForEach(LatheCut.allCases) { cut in
                    Button { pick(latheCut: cut) } label: {
                        if state.latheCut == cut { Label(cut.title, systemImage: "checkmark") } else { Text(cut.title) }
                    }
                }
            }
        } label: {
            topLabel("Operation", "\(kind == .mill ? state.millCut.title : state.latheCut.title) ▾", fill: true)
        }
        .accessibilityIdentifier("sf-operation")
    }

    private func pick(millCut cut: MillCut) {
        change { next in
            guard next.millCut != cut else { return }
            next.millCut = cut
            next.fit = false
            // A picked tool does one operation; another operation drops it.
            if let tool, MillCut.of(tool.kind, tapType: tool.tapType) != cut {
                next.toolID = nil
                next.toolMaterialID = nil
            }
        }
    }

    /// "Held for TRM20: RPM 10,000 (calculated 15,279), feed 120.0 ipm (calculated 183.3)."
    private func fittedText(_ machine: MachineProfile, _ r: SpeedFeedResolved, _ result: SpeedFeedResult) -> String {
        let name = FeedsStore.name(machine)
        var parts: [String] = []
        if let free = SpeedFeedMath.solve(input: r.input, machine: machine, fit: false) {
            let rpm = (SpeedFeedText.rpm(result.rpm), SpeedFeedText.rpm(free.rpm))
            if rpm.0 != rpm.1 { parts.append("RPM \(rpm.0) (calculated \(rpm.1))") }
            let feed = (SpeedFeedText.feed(result.feed, unit), SpeedFeedText.feed(free.feed, unit))
            if feed.0 != feed.1 { parts.append("feed \(feed.0) \(SpeedFeedText.feedUnit(unit)) (calculated \(feed.1))") }
        }
        if parts.isEmpty { return "\(result.fitted.map(\.title).joined(separator: ", ")) held inside \(name)'s limits." }
        return "Held for \(name): \(parts.joined(separator: ", "))."
    }

    private func pick(latheCut cut: LatheCut) {
        change { next in
            guard next.latheCut != cut else { return }
            next.latheCut = cut
            next.fit = false
            guard let latheTool else { return }
            if !latheTool.toolType.fits(cut) {
                next.latheToolID = nil
                next.latheMaterialID = nil
            } else if let match = materials(of: latheTool).first(where: { latheTool.toolType.latheCut(for: $0.operation) == cut }) {
                // Turn and Face each start from a material saved for that cut, when the tool has one.
                next.latheMaterialID = match.id
            }
        }
    }

    /// Picks one of the tool's saved materials. On the lathe, a Facing material also switches the cut to Face.
    private func pick(savedMaterial id: UUID?) {
        change { next in
            next.fit = false
            if let material = materialTool?.materials.first(where: { $0.id == id }) { next.useMachine(of: material) }
            guard kind == .lathe else {
                next.toolMaterialID = id
                return
            }
            next.latheMaterialID = id
            if let latheTool, let material = latheTool.materials.first(where: { $0.id == id }), let operation = material.operation,
               let cut = latheTool.toolType.latheCut(for: operation) {
                next.latheCut = cut
            }
        }
    }

    private func topLabel(_ caption: String, _ value: String, fill: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption).font(.caption2).foregroundStyle(Theme.secondary)
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
        }
        .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// The button is narrow, so the operation comes first: "Facing · Aluminum 6061-T6".
    private func chipTitle(_ material: SDMaterial) -> String {
        let name = material.name.isEmpty ? "Untitled" : material.name
        return material.operation.map { "\($0.title) · \(name)" } ?? name
    }

    private func chip(_ id: Chip, _ title: String, _ value: String?) -> some View {
        let isOpen = open.contains(id)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                if isOpen { open.remove(id) } else { open.insert(id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    Text(title).font(.caption.weight(.semibold))
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Theme.blue)
                Text(value ?? "optional")
                    .font(.caption2)
                    .foregroundStyle(value == nil ? Theme.tertiary : Theme.label)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isOpen ? Theme.blue.opacity(0.1) : Theme.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(isOpen ? Theme.blue : .clear, lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sf-chip-\(id.rawValue)")
    }

    // MARK: Opened parts

    private var machineSection: some View {
        Section {
            machineRow(nil, "None")
            ForEach(machines) { machine in
                machineRow(machine.id, machine.name.isEmpty ? "Untitled machine" : machine.name)
            }
            if let machine {
                ValueRow(title: "Max RPM", value: machine.limits.maxRPM > 0 ? SpeedFeedText.rpm(machine.limits.maxRPM) : "—")
                if machine.minRPM > 0 { ValueRow(title: "Min RPM", value: SpeedFeedText.rpm(machine.minRPM)) }
                ValueRow(title: "Max feed", value: machine.maxIPM > 0 ? "\(SpeedFeedText.feed(machine.maxIPM, unit)) \(SpeedFeedText.feedUnit(unit))" : "—")
                ValueRow(title: "Power", value: machine.limits.maxHorsepower > 0 ? "\(SpeedFeedText.power(machine.limits.maxHorsepower, unit)) \(SpeedFeedText.powerUnit(unit))" : "—")
            }
        } header: {
            SectionTitle(kind == .mill ? "Mill machines" : "Lathe machines")
        } footer: {
            Text(kind == .mill ? "Lathes show only under Lathe. Add machines in Library > Machines." : "Mills show only under Mill. Add machines in Library > Machines.")
        }
    }

    private func machineRow(_ id: String?, _ name: String) -> some View {
        Button {
            change { next in
                next.machineID = id
                // The same material and operation saved for this machine has its own numbers: use those.
                if let id, let current = toolMaterial, current.machineID != id,
                   let match = materialTool?.materials.first(where: { $0.machineID == id && $0.title == current.title }) {
                    if kind == .mill { next.toolMaterialID = match.id } else { next.latheMaterialID = match.id }
                }
            }
        } label: {
            HStack {
                Text(name).foregroundStyle(Theme.label)
                Spacer()
                if state.machineID == id {
                    Image(systemName: "checkmark").foregroundStyle(Theme.blue)
                }
            }
        }
        .accessibilityIdentifier("sf-machine-\(id == nil ? "none" : name)")
    }

    @ViewBuilder
    private func toolSection(_ r: SpeedFeedResolved) -> some View {
        if kind == .mill {
            Section {
                Picker("Tool", selection: Binding(
                    get: { state.toolID },
                    set: { pick(tool: $0) }
                )) {
                    Text("None").tag(UUID?.none)
                    ForEach(orderedTools) { tool in
                        Text(toolLabel(tool)).tag(UUID?.some(tool.id))
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("sf-tool")
                if store.manufacturers.count > 1 {
                    Picker("Tools from", selection: Binding(
                        get: { state.manufacturer },
                        set: { store.speedFeed.manufacturer = $0 }
                    )) {
                        Text("All manufacturers").tag("")
                        ForEach(store.manufacturers, id: \.self) { Text($0).tag($0) }
                    }
                    .accessibilityIdentifier("sf-manufacturer")
                }
                if let tool {
                    ValueRow(title: "Diameter", value: "\(SpeedFeedText.length(tool.cuttingDiameterInches, unit)) \(unit.lengthUnit)")
                    if tool.kind == .endMill { ValueRow(title: "Flutes", value: "\(tool.fluteCount)") }
                    if tool.kind == .tap { ValueRow(title: "Thread", value: ThreadName.display(size: tool.threadSize, series: tool.threadSeries)) }
                    ValueRow(title: "Tool material", value: tool.toolMaterial.title)
                } else {
                    Picker("Tool material", selection: Binding(get: { state.insert }, set: { value in change { $0.insert = value } })) {
                        ForEach(CutToolMaterial.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            } header: {
                SectionTitle("Tool")
            } footer: {
                Text(tools.isEmpty ? "Add tools in Library > My Tools, or just type the numbers below." : "Picking a tool fills in its size and sets the operation.")
            }
        } else {
            Section {
                Picker("Insert", selection: Binding(get: { state.insert }, set: { value in change { $0.insert = value; $0.latheToolPicked = true; $0.latheToolID = nil; $0.latheMaterialID = nil } })) {
                    ForEach(CutToolMaterial.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("sf-insert")
                HStack(spacing: 8) {
                    SpeedFeedCellView(cell: SpeedFeedCell(field: .noseRadius, title: "Nose radius", unit: unit.lengthUnit,
                                                          value: r.input.noseRadius * lengthFactor, digits: ShopFormat.lengthDigits(unit),
                                                          source: r.sourceLabel[.noseRadius], typed: state.typed(.noseRadius) != nil,
                                                          onEdit: { value in change { $0.setTyped(.noseRadius, value / lengthFactor); $0.latheToolPicked = true } },
                                                          onReset: { change { $0.setTyped(.noseRadius, nil) } }),
                                      onInfo: { info = .noseRadius })
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
                .gridRowStyle()
                if latheMakers.count > 1 || state.latheManufacturer != nil {
                    Picker("Tools from", selection: Binding(
                        get: { state.latheManufacturer ?? "" },
                        set: { store.speedFeed.latheManufacturer = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("All manufacturers").tag("")
                        ForEach(latheMakers, id: \.self) { choice in
                            if case .named(let name) = choice { Text(name).tag(name) }
                        }
                    }
                    .accessibilityIdentifier("sf-lathe-manufacturer")
                }
                if shownLatheTools.isEmpty, !latheTools.isEmpty, let maker = state.latheManufacturer {
                    Text("No \(maker) tools for this operation.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                if !shownLatheTools.isEmpty || latheTool != nil {
                    Menu {
                        ForEach(shownLatheTools) { tool in
                            Button {
                                change { $0 = SpeedFeedState.picking(tool, from: $0, book: store.book, cut: $0.latheCut) }
                            } label: {
                                Text("\(tool.name.isEmpty ? tool.toolType.title : tool.name) (\(tool.toolType.title))")
                            }
                        }
                        if latheTool != nil {
                            Button("None") { change { $0.latheToolID = nil; $0.latheMaterialID = nil } }
                        }
                    } label: {
                        Label(latheTool.map { $0.name.isEmpty ? $0.toolType.title : $0.name } ?? "Fill from My Tools", systemImage: "wrench.and.screwdriver")
                    }
                    .accessibilityIdentifier("sf-lathe-tool")
                }
            } header: {
                SectionTitle("Tool")
            } footer: {
                Text(latheTools.isEmpty ? "Add lathe tools in Library > My Tools (Machine type Lathe) to fill these from a tool." : "Picking a lathe tool sets the insert and nose radius, and uses its saved materials.")
            }
        }
    }

    private func pick(tool id: UUID?) {
        if let id, let tool = tools.first(where: { $0.id == id }) {
            change { $0 = SpeedFeedState.picking(tool, from: $0, book: store.book) }
        } else {
            change { next in
                next.toolID = nil
                next.toolMaterialID = nil
                next.fit = false
            }
        }
    }

    /// Lathe tools from My Tools that fit the operation. Picking one sets the insert and nose radius.
    private var latheTools: [SDTool] {
        tools.filter { $0.kind == .turning && $0.toolType.fits(state.latheCut) }
    }

    private var shownLatheTools: [SDTool] {
        guard let maker = state.latheManufacturer else { return latheTools }
        return latheTools.filter { ManufacturerFilter.named(maker).matches($0.maker) }
    }

    /// The manufacturers on the lathe tools in My Tools (and "Not set" when one has none).
    private var latheMakers: [ManufacturerFilter] {
        ManufacturerFilter.choices(for: tools.filter { $0.kind == .turning }.map(\.maker),
                                   current: state.latheManufacturer.map(ManufacturerFilter.named) ?? .all)
    }

    @ViewBuilder
    private func materialSection(_ r: SpeedFeedResolved) -> some View {
        Section {
            if let tool = materialTool {
                let list = materials(of: tool)
                if list.isEmpty {
                    Label("This tool has no materials yet.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                    Button {
                        addingMaterial = tool
                    } label: {
                        Label("Add a material", systemImage: "plus")
                    }
                    .accessibilityIdentifier("sf-add-material")
                } else {
                    Picker("Material", selection: Binding(
                        get: { toolMaterialID },
                        set: { pick(savedMaterial: $0) }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(list) { material in
                            Text(store.title(material)).tag(UUID?.some(material.id))
                        }
                    }
                    // The section title already says Material; the whole row is for the name.
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("sf-material")
                }
            } else {
                Picker("Material", selection: Binding(
                    get: { state.bookMaterialID ?? "" },
                    set: { value in change { $0.bookMaterialID = value.isEmpty ? nil : value; $0.fit = false } }
                )) {
                    Text("None").tag("")
                    ForEach(materialGroups, id: \.0) { group, materials in
                        Section(group) {
                            ForEach(materials) { material in
                                Text(material.values.name).tag(material.id)
                            }
                        }
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("sf-material")
            }
            if let summary = r.materialSummary(unit: unit) {
                ValueRow(title: materialTool == nil ? "From list" : "From tool", value: summary)
            }
            if kind == .mill, r.input.millCut == .endMill, r.materialLabel != nil {
                ValueRow(title: "DOC / WOC", value: r.docWocText(unit: unit))
            }
        } header: {
            SectionTitle("Material")
        } footer: {
            Text(materialTool == nil ? "From Library > Materials." : "Only the materials saved on this tool are listed.")
        }
    }

    private func materials(of tool: SDTool) -> [SDMaterial] {
        tool.materials.sorted { lhs, rhs in
            if lhs.sortIndex != rhs.sortIndex { return lhs.sortIndex < rhs.sortIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private var materialGroups: [(String, [CutMaterial])] {
        var order: [String] = []
        var byGroup: [String: [CutMaterial]] = [:]
        for material in store.book.materials {
            let group = material.values.group.isEmpty ? "Other" : material.values.group
            if byGroup[group] == nil { order.append(group) }
            byGroup[group, default: []].append(material)
        }
        return order.map { ($0, byGroup[$0] ?? []) }
    }

    private var shownTools: [SDTool] {
        guard !state.manufacturer.isEmpty else { return tools }
        return tools.filter { $0.maker.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(state.manufacturer) == .orderedSame }
    }

    /// Mill tools in the NX type order (end mills first), each A to Z. Lathe turning tools are left out.
    private var orderedTools: [SDTool] {
        ToolType.allCases.filter { $0.kind != .turning }.flatMap { type in shownTools.filter { $0.toolType == type } }
    }

    private func toolLabel(_ tool: SDTool) -> String {
        let name = tool.name.isEmpty ? tool.toolType.title : tool.name
        let label = "\(name) (\(tool.toolType.title))"
        return tool.maker.isEmpty ? label : "\(label) · \(tool.maker)"
    }

    // MARK: Capacity and result

    @ViewBuilder
    private func capacityCard(_ r: SpeedFeedResolved, _ result: SpeedFeedResult) -> some View {
        if let machine, !result.issues.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "minus.circle.fill").foregroundStyle(.red).font(.caption)
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(result.issues, id: \.reason) { issue in
                        Text(issue.text(machineName: machine.name, unit: unit).replacingOccurrences(of: "max is", with: "\(machine.name.isEmpty ? "machine" : machine.name) max"))
                            .font(.caption)
                            .foregroundStyle(Color(red: 0.55, green: 0.06, blue: 0.06))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 4)
                if !state.fit || state.typed(.rpm) != nil || state.typed(.feed) != nil {
                    Button {
                        change { $0.fit = true; $0.setTyped(.rpm, nil); $0.setTyped(.feed, nil) }
                    } label: {
                        Text("Fit to machine")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.red, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sf-fit")
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.red, lineWidth: 1.2))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("sf-capacity")
        } else if let machine, state.fit, !result.fitted.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
                Text(fittedText(machine, r, result))
                    .font(.caption)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button("Undo") { change { $0.fit = false } }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("sf-unfit")
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("sf-fitted")
        }
    }

    private func resultBar(_ result: SpeedFeedResult?) -> some View {
        let rpmIssue = result.flatMap { r in r.issues.first { $0.reason == .maxRPM || $0.reason == .minRPM } }
        let feedIssue = result.flatMap { r in r.issues.first { $0.reason == .maxIPM } }
        return HStack(spacing: 0) {
            resultCell(.rpm, "RPM", result.map { SpeedFeedText.rpm($0.rpm) } ?? "—",
                       over: rpmIssue.map { "\($0.reason == .maxRPM ? "max" : "min") \(SpeedFeedText.rpm($0.limit))" })
            Divider().frame(height: 34)
            resultCell(.feed, "Feed \(SpeedFeedText.feedUnit(unit))", result.map { SpeedFeedText.feed($0.feed, unit) } ?? "—",
                       over: feedIssue.map { "max \(SpeedFeedText.feed($0.limit, unit))" })
            if let result, result.rpm > 0 {
                Divider().frame(height: 34)
                resultCell(.surfaceSpeed, "Surface \(SpeedFeedText.surfaceUnit(unit))", SpeedFeedText.surface(result.surfaceFeetPerMinute, unit), over: nil)
            }
        }
        .padding(.vertical, 6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func resultCell(_ field: SpeedFeedField, _ title: String, _ value: String, over: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            InfoTitle(title: title, font: .caption2, color: over == nil ? Theme.secondary : .red) { info = field }
            Text(value)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(over == nil ? Theme.label : .red)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityIdentifier("sf-tile-\(field.rawValue)")
            if let over {
                Text(over).font(.system(size: 10)).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    // MARK: Thread

    /// Imperial | Metric and, where it matters, OD | ID, side by side.
    private func threadSwitches(_ r: SpeedFeedResolved, showSide: Bool) -> some View {
        let entry = state.thread
        return HStack(spacing: 8) {
            Picker("Standard", selection: Binding(
                get: { entry.standard },
                set: { value in change { $0.thread = ThreadEntry(standard: value, side: $0.thread.side) } }
            )) {
                ForEach(ThreadStandard.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("sf-thread-standard")
            if showSide {
                Picker("Side", selection: Binding(
                    get: { r.threadSide },
                    set: { value in change { $0.thread.side = value; $0.thread.depth = nil; $0.thread.minor = nil } }
                )) {
                    ForEach(ThreadSide.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("sf-thread-side")
            }
        }
    }

    private func threadCells(_ r: SpeedFeedResolved) -> [SpeedFeedCell] {
        let entry = state.thread
        let tu = entry.standard.unit
        let factor = tu == .metric ? ShopMath.millimetersPerInch : 1
        let digits = ShopFormat.lengthDigits(tu)
        let t = r.thread
        let showSide = r.input.kind == .lathe || r.input.millCut == .threadMill
        let showDrill = r.input.kind == .mill && r.input.millCut == .tap
        var cells: [SpeedFeedCell] = []
        func add(_ field: SpeedFeedField, _ title: String, _ unitText: String, _ value: Double, _ digits: Int, fixed: Bool = true,
                 typed: Bool, edit: @escaping (Double) -> (inout SpeedFeedState) -> Void,
                 reset: @escaping (inout SpeedFeedState) -> Void) {
            cells.append(SpeedFeedCell(field: field, title: title, unit: unitText, value: value, digits: digits, fixed: fixed,
                                       source: nil, typed: typed, flash: true,
                                       onEdit: { v in change(edit(v)) }, onReset: { change(reset) }))
        }
        add(.majorDiameter, "Major dia", tu.lengthUnit, (t?.major ?? r.threadMajor) * factor, digits, typed: entry.major != nil,
            edit: { v in { $0.thread.major = v / factor; $0.thread.sizeID = nil } }, reset: { $0.thread.major = nil })
        if entry.standard == .imperial {
            add(.threadsPerInch, "Threads/in", "TPI", t?.threadsPerInch ?? 0, 2, fixed: false, typed: entry.pitch != nil,
                edit: { v in { $0.thread.pitch = v > 0 ? 1 / v : nil; $0.thread.sizeID = nil } }, reset: { $0.thread.pitch = nil })
        }
        add(.pitch, "Pitch", tu.lengthUnit, (t?.pitch ?? r.threadPitch) * factor, digits, typed: entry.pitch != nil,
            edit: { v in { $0.thread.pitch = v / factor; $0.thread.sizeID = nil } }, reset: { $0.thread.pitch = nil })
        if showDrill {
            add(.threadPercent, "Thread %", "%", t?.percent ?? 0, 1, fixed: false, typed: entry.percent != nil,
                edit: { v in { $0.thread.percent = v; $0.thread.tapDrill = nil } }, reset: { $0.thread.percent = nil })
            add(.tapDrill, "Tap drill", tu.lengthUnit, (t?.tapDrill ?? 0) * factor, digits, typed: entry.tapDrill != nil,
                edit: { v in { $0.thread.tapDrill = v / factor; $0.thread.percent = nil } }, reset: { $0.thread.tapDrill = nil })
        }
        if showSide {
            add(.threadDepth, "Thread depth", tu.lengthUnit, (t?.depth ?? 0) * factor, digits, typed: entry.depth != nil,
                edit: { v in { $0.thread.depth = v / factor; $0.thread.minor = nil } }, reset: { $0.thread.depth = nil })
            add(.minorDiameter, "Minor dia", tu.lengthUnit, (t?.minor ?? 0) * factor, digits, typed: entry.minor != nil,
                edit: { v in { $0.thread.minor = v / factor; $0.thread.depth = nil } }, reset: { $0.thread.minor = nil })
        }
        return cells
    }

    private func nearestDrillText(_ pair: TapDrillPair, standard: ThreadStandard) -> String {
        let own = standard == .metric ? pair.metric : pair.inch
        let other = standard == .metric ? pair.inch : pair.metric
        func text(_ choice: TapDrillChoice) -> String {
            let size = choice.family == .metric
                ? "\(choice.drill.name)"
                : "\(choice.drill.name) (\(SpeedFeedText.length(choice.drill.inches, .inch)))"
            return "\(size) · \(ShopFormat.trimmed(choice.percent, maxDigits: 0, minDigits: 0, locale: .current))%"
        }
        return "\(text(own)) · \(text(other))"
    }

    /// The thread size as one full-width box with a drop-down.
    private func sizeCell(_ r: SpeedFeedResolved) -> some View {
        let sizes = ThreadMath.sizes(state.thread.standard)
        let label = r.thread?.size?.designation ?? (r.threadMajor > 0 ? "Custom" : "Pick a size")
        return VStack(alignment: .leading, spacing: 2) {
            InfoTitle(title: "Size", font: .caption2, color: Theme.secondary) { info = .threadSize }
            Menu {
                ForEach(seriesGroups(sizes), id: \.0) { title, rows in
                    Section(title) {
                        ForEach(rows) { row in
                            Button(row.designation) {
                                change { next in
                                    next.thread.sizeID = row.id
                                    next.thread.major = nil
                                    next.thread.pitch = nil
                                    next.thread.tapDrill = nil
                                    next.thread.depth = nil
                                    next.thread.minor = nil
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(label).font(.body.weight(.medium)).foregroundStyle(Theme.label)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.blue)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("sf-thread-size")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func seriesGroups(_ rows: [TapChartRow]) -> [(String, [TapChartRow])] {
        var order: [String] = []
        var groups: [String: [TapChartRow]] = [:]
        for row in rows {
            let title = row.series.title
            if groups[title] == nil { order.append(title) }
            groups[title, default: []].append(row)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    // MARK: Inputs (two columns)

    private var lengthFactor: Double { unit == .metric ? ShopMath.millimetersPerInch : 1 }
    private var speedFactor: Double { unit == .metric ? ShopMath.metersPerFoot : 1 }

    private func inputCells(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> [SpeedFeedCell] {
        let input = r.input
        let mill = input.kind == .mill
        let lengthDigits = ShopFormat.lengthDigits(unit)
        let showDiameter = !(input.isThread && !(mill && input.millCut == .threadMill))
        let showFlutes = mill && (input.millCut == .endMill || input.millCut == .threadMill)
        let showChip = !input.isThread || input.feedsPerTooth
        let showDOC = (mill && input.millCut == .endMill) || (!mill && !input.isThread)
        let rpmOver = result?.isOver(.maxRPM, .minRPM) ?? false
        let feedOver = result?.isOver(.maxIPM) ?? false
        var cells: [SpeedFeedCell] = []
        func add(_ field: SpeedFeedField, _ title: String, _ unitText: String, _ value: Double, _ digits: Int,
                 fixed: Bool = true, scale: Double, red: Bool = false, sourceOverride: String? = nil) {
            cells.append(SpeedFeedCell(field: field, title: title, unit: unitText, value: value, digits: digits, fixed: fixed,
                                       source: sourceOverride ?? r.sourceLabel[field], typed: state.typed(field) != nil, red: red,
                                       onEdit: { v in
                                           change { next in
                                               next.setTyped(field, scale > 0 ? v / scale : v)
                                               if field == .feed { next.setTyped(.chipLoad, nil); next.setTyped(.feedPerRev, nil) }
                                           }
                                       },
                                       onReset: { change { $0.setTyped(field, nil) } }))
        }
        if showDiameter {
            add(.diameter, mill ? "Diameter" : "Part diameter", unit.lengthUnit, input.diameter * lengthFactor, lengthDigits, scale: lengthFactor)
        }
        if showFlutes {
            add(.flutes, "Flutes", "", Double(input.flutes), 0, fixed: false, scale: 1)
        }
        add(.surfaceSpeed, "Surface speed", SpeedFeedText.surfaceUnit(unit), input.surfaceFeetPerMinute * speedFactor, 0, fixed: false, scale: speedFactor)
        if showChip {
            let isChip = input.feedsPerTooth
            add(isChip ? .chipLoad : .feedPerRev, isChip ? "Chip load" : "Feed/rev", unit.lengthUnit,
                (result?.chip ?? input.chip) * lengthFactor, unit == .metric ? 3 : 4, scale: lengthFactor,
                sourceOverride: state.fit && (result?.fitted.contains { $0 == .maxIPM || $0 == .power || $0 == .torque } ?? false) ? "lowered" : nil)
        }
        if showDOC {
            add(.depthOfCut, "Depth of cut", mill ? unit.lengthUnit : "\(unit.lengthUnit)/side", input.depthOfCut * lengthFactor, lengthDigits, scale: lengthFactor)
        }
        if mill && input.millCut == .endMill {
            add(.widthOfCut, "Width of cut", unit.lengthUnit, input.widthOfCut * lengthFactor, lengthDigits, scale: lengthFactor)
        }
        if !mill && !input.isThread {
            add(.lengthOfCut, "Length of cut", unit.lengthUnit, input.lengthOfCut * lengthFactor, lengthDigits, scale: lengthFactor,
                sourceOverride: input.lengthOfCut > 0 ? nil : "optional")
        }
        add(.rpm, "RPM", "rpm", result?.rpm ?? 0, 0, fixed: false, scale: 1, red: rpmOver)
        if mill && !input.feedFollowsPitch {
            add(.feed, "Feed", SpeedFeedText.feedUnit(unit), (result?.feed ?? 0) * lengthFactor, unit == .metric ? 0 : 1, scale: lengthFactor, red: feedOver)
        }
        return cells
    }

    /// Boxes two to a row; each pair is one list row so the list can scroll to it.
    @ViewBuilder
    private func gridRows(_ cells: [SpeedFeedCell]) -> some View {
        let pairs = stride(from: 0, to: cells.count, by: 2).map { Array(cells[$0..<min($0 + 2, cells.count)]) }
        ForEach(pairs, id: \.first!.id) { pair in
            HStack(spacing: 8) {
                ForEach(pair) { cell in
                    SpeedFeedCellView(cell: cell, onInfo: { info = cell.field })
                }
                if pair.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
            .gridRowStyle()
        }
    }

    private func inputSections(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> some View {
        let input = r.input
        let showSide = input.kind == .lathe || input.millCut == .threadMill
        let showDrill = input.kind == .mill && input.millCut == .tap
        return Group {
            if input.isThread {
                Section {
                    threadSwitches(r, showSide: showSide).gridRowStyle()
                }
                .listSectionSpacing(6)
                Section {
                    sizeCell(r).gridRowStyle()
                    gridRows(threadCells(r) + inputCells(r, result))
                    if showDrill, let pair = r.thread?.drills {
                        HStack {
                            Text("Nearest drill").font(.caption).foregroundStyle(Theme.secondary)
                            Spacer(minLength: 8)
                            Text(nearestDrillText(pair, standard: state.thread.standard)).font(.caption)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .gridRowStyle()
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("sf-nearest-drill")
                    }
                } header: {
                    SectionTitle("Thread")
                } footer: {
                    footerText(r, "Pick a size or type the numbers; fields update each other. Yellow = just recalculated.")
                }
            } else {
                Section {
                    gridRows(inputCells(r, result))
                } header: {
                    SectionTitle("Inputs")
                } footer: {
                    footerText(r, nil)
                }
            }
        }
    }

    @ViewBuilder
    private func footerText(_ r: SpeedFeedResolved, _ lead: String?) -> some View {
        let typed = r.anyTyped(state)
        if lead != nil || typed {
            VStack(alignment: .leading, spacing: 4) {
                if let lead { Text(lead) }
                if typed {
                    HStack(spacing: 4) {
                        Text("↻ puts a typed number back.")
                        Button("Clear all typed") {
                            change { $0.typed = [:]; $0.thread = ThreadEntry(standard: $0.thread.standard, side: $0.thread.side) }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("sf-clear-typed")
                    }
                }
            }
        }
    }

    // MARK: Load and program

    private func loadSection(_ r: SpeedFeedResolved, _ result: SpeedFeedResult) -> some View {
        Section {
            Group {
                if r.input.isThread {
                    Text("Power is not checked for threads.").font(.caption).foregroundStyle(Theme.secondary)
                } else {
                    let items = loadItems(result)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { ForEach(items, id: \.title) { loadItem($0) } }
                        VStack(alignment: .leading, spacing: 4) { ForEach(items, id: \.title) { loadItem($0) } }
                    }
                }
            }
            .padding(.vertical, -2)
        } header: {
            SectionTitle("Load")
        }
    }

    private struct LoadItem {
        let field: SpeedFeedField?
        let title: String
        let value: String
        var red = false
    }

    private func loadItems(_ result: SpeedFeedResult) -> [LoadItem] {
        var items = [LoadItem(field: .removal, title: "Removal", value: "\(SpeedFeedText.removal(result.removalRate, unit)) \(SpeedFeedText.removalUnit(unit))")]
        if let hp = result.horsepower {
            let over = result.isOver(.power, .torque)
            items.append(LoadItem(field: .power, title: "Power", value: loadText(SpeedFeedText.power(hp, unit), result.availableHorsepower.map { SpeedFeedText.power($0, unit) }, SpeedFeedText.powerUnit(unit)), red: over))
            if let torque = result.torque {
                items.append(LoadItem(field: .torque, title: "Torque", value: loadText(SpeedFeedText.torque(torque, unit), result.availableTorque.map { SpeedFeedText.torque($0, unit) }, SpeedFeedText.torqueUnit(unit)), red: over))
            }
        } else {
            items.append(LoadItem(field: nil, title: "Power", value: "pick a material"))
        }
        if let minutes = result.cutMinutes {
            items.append(LoadItem(field: nil, title: "Cut time", value: "\(ShopFormat.fixed(minutes, fractionDigits: 2, locale: .current)) min"))
        }
        return items
    }

    private func loadItem(_ item: LoadItem) -> some View {
        HStack(spacing: 3) {
            if let field = item.field {
                InfoTitle(title: item.title, font: .caption, color: Theme.secondary) { info = field }
            } else {
                Text(item.title).font(.caption).foregroundStyle(Theme.secondary)
            }
            Text(item.value)
                .font(.caption.weight(item.red ? .semibold : .regular))
                .foregroundStyle(item.red ? .red : Theme.label)
                .lineLimit(1)
        }
        .fixedSize()
    }

    private func loadText(_ needed: String, _ available: String?, _ unitText: String) -> String {
        if let available { return "\(needed) of \(available) \(unitText)" }
        return "\(needed) \(unitText)"
    }

    private func programSection(_ r: SpeedFeedResolved, _ result: SpeedFeedResult) -> some View {
        let fixed = state.typed(.rpm) != nil || r.input.isThread
        return Section {
            CopyableCode(text: SpeedFeedMath.latheProgram(result: result, surfaceFeetPerMinute: r.input.surfaceFeetPerMinute, machine: machine, unit: unit, fixedRPM: fixed), identifier: "sf-copy")
        } header: {
            SectionTitle("Program")
        } footer: {
            Text(fixed ? "G97: fixed RPM." : "G50 clamps the top RPM, G96 holds the surface speed, G99 feeds per rev.")
        }
    }
}

private extension View {
    /// A list row with no card behind it, so boxes sit on the screen background.
    func gridRowStyle() -> some View {
        listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

// MARK: - Resolved inputs

/// The numbers Speed & Feed works from: typed values first, then the picked tool and material, then defaults.
struct SpeedFeedResolved {
    var input = SpeedFeedInput()
    var thread: ThreadResult?
    var threadMajor = 0.0
    var threadPitch = 0.0
    var threadSide = ThreadSide.outside
    /// Short gray labels beside inputs: "tool", "material", "default".
    var sourceLabel: [SpeedFeedField: String] = [:]
    /// Sentences for the info cards.
    var sourceText: [SpeedFeedField: String] = [:]
    var toolLabel: String?
    var materialLabel: String?
    private var materialSFM = 0.0
    private var materialChip = 0.0
    private var docText = ""

    init(state: SpeedFeedState, tool: SDTool?, latheTool: SDTool? = nil, toolMaterial: SDMaterial?, bookMaterial: CutMaterial?, book: CutMaterialBook,
         unit: UnitSystem = .inch) {
        // Filled-in values are rounded to the digits shown, so the result is what the numbers on screen give.
        let shown = { (inches: Double) in ShownNumber.length(inches, unit) }
        var i = SpeedFeedInput(kind: state.kind, millCut: state.millCut, latheCut: state.latheCut)
        let mill = state.kind == .mill

        var labels: [SpeedFeedField: String] = [:]
        var texts: [SpeedFeedField: String] = [:]
        func set(_ field: SpeedFeedField, _ value: Double, label: String, text: String) {
            labels[field] = label
            texts[field] = text
        }

        // Tool
        if mill, let tool {
            toolLabel = tool.name.isEmpty ? tool.toolType.title : tool.name
            i.diameter = tool.cuttingDiameterInches
            i.flutes = tool.fluteCount
            let name = toolLabel ?? "The tool"
            set(.diameter, i.diameter, label: "tool", text: "\(name) in My Tools.")
            set(.flutes, Double(i.flutes), label: "tool", text: "\(name) in My Tools.")
        } else if !mill {
            toolLabel = latheTool.map { $0.name.isEmpty ? $0.toolType.title : $0.name }
                ?? (state.latheToolPicked ? "\(state.insert.title) insert" : nil)
            let radius = latheTool?.specs.number(.cornerRadius) ?? 0
            i.noseRadius = radius > 0 ? radius : 1.0 / 32
            set(.noseRadius, 0, label: radius > 0 ? "tool" : "default",
                text: radius > 0 ? "\(toolLabel ?? "The tool") in My Tools." : "Default 1/32 in (0.8 mm). Type your insert's radius.")
        }

        // Thread
        let entry = state.thread
        threadSide = mill && state.millCut == .tap ? .inside : entry.side
        if i.isThread {
            let size = ThreadMath.size(id: entry.sizeID)
            let toolMajor = mill && tool?.kind == .tap ? tool?.majorDiameterInches : nil
            let toolPitch = mill && tool?.kind == .tap ? tool?.pitchInches : nil
            threadMajor = entry.major ?? size?.majorInches ?? toolMajor ?? 0
            threadPitch = entry.pitch ?? size?.pitchInches ?? toolPitch ?? 0
            let toolPercent = mill && tool?.kind == .tap ? tool?.threadPercent : nil
            let percent = entry.percent ?? (entry.tapDrill == nil ? toolPercent : nil)
            thread = ThreadMath.solve(ThreadInput(standard: entry.standard, side: threadSide, major: threadMajor, pitch: threadPitch,
                                                  percent: percent, tapDrill: entry.tapDrill, depth: entry.depth, minor: entry.minor))
            i.pitch = threadPitch
            if !(mill && state.millCut == .threadMill) { i.diameter = threadMajor }
        }

        // Material
        let toolMat: CutToolMaterial = (mill ? tool?.toolMaterial : nil) ?? state.insert
        if let tool = mill ? tool : latheTool, let material = toolMaterial {
            materialLabel = material.title
            let where_ = "\(materialLabel ?? "") saved on \(toolLabel ?? "this tool")."
            i.surfaceFeetPerMinute = material.surfaceFeetPerMinute
            i.chip = material.chipInches
            set(.surfaceSpeed, 0, label: "material", text: where_)
            set(.chipLoad, 0, label: "material", text: where_)
            set(.feedPerRev, 0, label: "material", text: where_)
            if tool.kind == .endMill {
                let d = i.diameter
                let cut = material.operation ?? .profile
                i.depthOfCut = material.depthOfCutInches > 0 ? material.depthOfCutInches : shown(cut.startingDepth(type: tool.toolType, diameter: d))
                i.widthOfCut = material.widthOfCutInches > 0 ? material.widthOfCutInches : shown(cut.startingWidth(type: tool.toolType, diameter: d))
                set(.depthOfCut, 0, label: material.depthOfCutInches > 0 ? "material" : "default",
                    text: material.depthOfCutInches > 0 ? where_ : "\(cut.title) starting value (the material has no depth of cut).")
                set(.widthOfCut, 0, label: material.widthOfCutInches > 0 ? "material" : "default",
                    text: material.widthOfCutInches > 0 ? where_ : "\(cut.title) starting value (the material has no width of cut).")
            } else if tool.kind == .turning {
                i.depthOfCut = material.depthOfCutInches > 0 ? material.depthOfCutInches : shown(TurningOperation.rough.depthOfCut)
                set(.depthOfCut, 0, label: material.depthOfCutInches > 0 ? "material" : "default",
                    text: material.depthOfCutInches > 0 ? where_ : "Default: 0.100 in per side, a roughing pass.")
            }
            if let source = ToolSpeedDefaultsMath.source(id: material.sourceMaterialID, name: material.name, in: book) {
                i.unitPower = source.values.unitPower
            }
            materialSFM = i.surfaceFeetPerMinute
            materialChip = i.chip
        } else if let bookMaterial {
            let v = bookMaterial.values
            materialLabel = v.name
            let where_ = "\(v.name) in the Materials list (\(toolMat.title))."
            i.unitPower = v.unitPower
            if mill {
                let d = state.typed(.diameter) ?? i.diameter
                let kind: ToolKind = state.millCut == .drill ? .drill : (state.millCut == .tap ? .tap : .endMill)
                let threadMill = state.millCut == .threadMill
                if let defaults = ToolSpeedDefaultsMath.defaults(kind: kind, diameterInches: d > 0 ? d : 0.5,
                                                                 flutes: max(1, state.typed(.flutes).map { Int($0) } ?? i.flutes),
                                                                 pitchInches: i.pitch, toolMaterial: toolMat, material: v, unit: unit,
                                                                 threadMill: threadMill) {
                    i.surfaceFeetPerMinute = defaults.surfaceFeetPerMinute
                    i.chip = defaults.chipInches
                    if kind == .endMill, !threadMill, d > 0 {
                        i.depthOfCut = shown(d * ToolSpeedDefaultsMath.millOperation.depthFraction)
                        i.widthOfCut = shown(d * ToolSpeedDefaultsMath.millOperation.widthFraction)
                        set(.depthOfCut, 0, label: "default", text: "Default: 1 × D.")
                        set(.widthOfCut, 0, label: "default", text: "Default: 0.4 × D.")
                    }
                }
            } else {
                i.surfaceFeetPerMinute = ShownNumber.surface(toolMat == .carbide ? v.turnCarbideSFM : v.turnHSSSFM, unit)
                i.chip = shown(v.turnFeed)
                i.depthOfCut = shown(TurningOperation.rough.depthOfCut)
                set(.depthOfCut, 0, label: "default", text: "Default: 0.100 in per side, a roughing pass.")
            }
            set(.surfaceSpeed, 0, label: "material", text: where_)
            set(.chipLoad, 0, label: "material", text: where_)
            set(.feedPerRev, 0, label: "material", text: where_)
            materialSFM = i.surfaceFeetPerMinute
            materialChip = i.chip
        }
        if mill, state.millCut == .endMill, materialLabel != nil {
            docText = "\(Self.fraction(i.depthOfCut, i.diameter)) / \(Self.fraction(i.widthOfCut, i.diameter))"
        }

        // Typed values win.
        func typed(_ field: SpeedFeedField, _ apply: (Double) -> Void) {
            if let value = state.typed(field) {
                apply(value)
                labels[field] = nil
                texts[field] = "Typed by you. ↻ puts back the picked or calculated value."
            }
        }
        typed(.diameter) { i.diameter = $0 }
        typed(.flutes) { i.flutes = max(1, Int($0.rounded())) }
        typed(.surfaceSpeed) { i.surfaceFeetPerMinute = $0 }
        typed(.chipLoad) { if mill && state.millCut.feedsPerTooth { i.chip = $0 } }
        typed(.feedPerRev) { if !(mill && state.millCut.feedsPerTooth) { i.chip = $0 } }
        typed(.depthOfCut) { i.depthOfCut = $0 }
        typed(.widthOfCut) { i.widthOfCut = $0 }
        typed(.lengthOfCut) { i.lengthOfCut = $0 }
        typed(.noseRadius) { i.noseRadius = $0 }
        if let rpm = state.typed(.rpm) { i.rpm = rpm }
        if let feed = state.typed(.feed), mill, !i.feedFollowsPitch { i.feed = feed }
        input = i
        sourceLabel = labels
        sourceText = texts
    }

    private static func fraction(_ value: Double, _ d: Double) -> String {
        guard d > 0 else { return "—" }
        return "\(ShopFormat.trimmed(value / d, maxDigits: 2, minDigits: 1, locale: .current)) × D"
    }

    func materialSummary(unit: UnitSystem) -> String? {
        guard materialLabel != nil, materialSFM > 0 else { return nil }
        let speed = "\(SpeedFeedText.surface(materialSFM, unit)) \(SpeedFeedText.surfaceUnit(unit))"
        guard materialChip > 0 else { return speed }
        let per = input.kind == .mill && input.millCut == .endMill ? "/tooth" : "/rev"
        return "\(speed) · \(SpeedFeedText.chip(materialChip, unit)) \(unit.lengthUnit)\(per)"
    }

    func docWocText(unit: UnitSystem) -> String { docText }

    func anyTyped(_ state: SpeedFeedState) -> Bool {
        state.typed.keys.contains { $0.hasPrefix(state.mode + ".") }
    }
}

// MARK: - Pieces

/// A field title with a dotted underline and ⓘ. Tapping it opens the field's info card.
struct InfoTitle: View {
    let title: String
    var font: Font = .body
    var color: Color = Theme.label
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(font)
                    .foregroundStyle(color)
                    .overlay(alignment: .bottom) {
                        Line()
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [1.5, 2]))
                            .foregroundStyle(Theme.secondary)
                            .frame(height: 1)
                            .offset(y: 2)
                    }
                Image(systemName: "info.circle")
                    .font(.caption2)
                    .foregroundStyle(Theme.blue)
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(title) info")
        .accessibilityIdentifier("info-\(title)")
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

/// One input box for the two-column grid.
struct SpeedFeedCell: Identifiable {
    let field: SpeedFeedField
    let title: String
    let unit: String
    let value: Double
    let digits: Int
    var fixed = true
    var source: String?
    var typed = false
    var red = false
    var flash = false
    let onEdit: (Double) -> Void
    let onReset: () -> Void
    var id: String { field.rawValue }
}

/// A compact box: the tappable name and where the number came from on top, the number and its unit below.
/// A typed number gets a blue outline and ↻; a number past the machine turns red; a recalculated one flashes yellow.
struct SpeedFeedCellView: View {
    let cell: SpeedFeedCell
    let onInfo: () -> Void

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var displayed = ""
    @State private var replacing = false
    @State private var lit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                InfoTitle(title: cell.title, font: .caption2, color: cell.red ? .red : Theme.secondary, action: onInfo)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if let source = cell.source, !cell.typed {
                    Text(source)
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }
                Button(action: cell.onReset) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(cell.typed ? Theme.blue : .clear)
                }
                .buttonStyle(.borderless)
                .disabled(!cell.typed)
                .frame(width: cell.typed ? 16 : 0)
                .accessibilityLabel("Put back \(cell.title)")
                .accessibilityIdentifier("reset-\(cell.field.rawValue)")
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("—", text: $text)
                    .keyboardType(.decimalPad)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(cell.red ? .red : Theme.label)
                    .focused($focused)
                    .accessibilityIdentifier("field-\(cell.title)")
                    .onChange(of: text) { _, newValue in
                        if replacing {
                            replacing = false
                            return
                        }
                        guard focused else { return }
                        guard let parsed = NumberEntry.editedValue(text: newValue, displayed: displayed, locale: .current) else { return }
                        displayed = newValue
                        guard abs(parsed - cell.value) > 1e-12 else { return }
                        cell.onEdit(parsed)
                    }
                if !cell.unit.isEmpty {
                    Text(cell.unit)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(lit ? Color.yellow.opacity(0.3) : (cell.red ? Color.red.opacity(0.06) : Theme.card),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(cell.red ? Color.red : (cell.typed ? Theme.blue : .clear), lineWidth: 1.3))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { show(rendered) }
        .onChange(of: cell.value) { old, newValue in
            // While typing, the box keeps what was typed even when the worked-out value differs (a flute count
            // of 0 counts as 1, a blank diameter gives no RPM). It shows the value again when typing ends.
            guard !focused else { return }
            show(rendered)
            if cell.flash, abs(old - newValue) > 1e-9, old != 0 {
                lit = true
                withAnimation(.easeOut(duration: 1.2).delay(0.4)) { lit = false }
            }
        }
        .onChange(of: focused) { _, isFocused in
            show(isFocused && cell.value == 0 ? "" : rendered)
        }
    }

    private func show(_ next: String) {
        if text != next { replacing = true }
        displayed = next
        text = next
    }

    private var rendered: String {
        guard cell.value != 0 else { return "" }
        if cell.fixed { return ShopFormat.fixed(cell.value, fractionDigits: cell.digits, locale: .current) }
        return ShopFormat.trimmed(cell.value, maxDigits: cell.digits, minDigits: 0, locale: .current)
    }
}

/// The card that opens from a field title.
struct SpeedFeedInfoSheet: View {
    let info: SpeedFeedInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(info.title)
                        .font(.title2.bold())
                        .accessibilityIdentifier("info-sheet-title")
                    Spacer()
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("info-done")
                }
                .padding(.bottom, 4)
                part("What it is") { Text(info.what) }
                if let source = info.source {
                    part("Where it comes from") { Text(source) }
                }
                if let formula = info.formula {
                    part(info.formulaTitle) { code(formula, Theme.searchFill.opacity(0.6), Theme.label) }
                }
                if let numbers = info.numbers {
                    part("With your numbers") { code(numbers, Theme.blue.opacity(0.1), Theme.blue) }
                        .accessibilityIdentifier("info-numbers")
                }
                if let extra = info.extra {
                    part(info.extraTitle ?? "") { Text(extra) }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func part<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .textCase(.uppercase)
            content()
        }
        .padding(.top, 8)
    }

    private func code(_ text: String, _ fill: Color, _ color: Color) -> some View {
        Text(text)
            .font(.system(.subheadline, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

extension SpeedFeedState {
    /// Picks the machine a saved material is for. A material for any machine leaves the machine alone.
    mutating func useMachine(of material: SDMaterial?) {
        guard let material, let machine = FeedsStore.shared.machine(for: material),
              SpeedFeedMachineKind.of(machine.type) == kind else { return }
        machineID = machine.id
    }

    /// The state after picking a My Tools tool. A mill tool (or a lathe drill) becomes the picked tool with its first
    /// material and sets the operation. A lathe tool switches to Lathe and its operation, sets the insert and the
    /// nose radius, and picks its first saved material, or the first one saved for `wanted` when that cut is given.
    static func picking(_ tool: SDTool, from current: SpeedFeedState, book: CutMaterialBook, cut wanted: LatheCut? = nil) -> SpeedFeedState {
        var next = current
        next.fit = false
        let materials = tool.materials.sorted { lhs, rhs in
            if lhs.sortIndex != rhs.sortIndex { return lhs.sortIndex < rhs.sortIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        if tool.kind == .turning, let cut = tool.toolType.latheCut {
            next.kind = .lathe
            next.latheCut = cut
            next.insert = tool.toolMaterial
            next.latheToolPicked = true
            if cut == .thread {
                next.thread.side = tool.toolType.isInside ? .inside : .outside
            }
            next.latheToolID = tool.id
            let fitting = materials.filter { wanted == nil || tool.toolType.latheCut(for: $0.operation) == wanted }
            let picked = fitting.first { $0.machineID == next.machineID } ?? fitting.first ?? materials.first
            next.latheMaterialID = picked?.id
            next.useMachine(of: picked)
            next.latheCut = wanted ?? tool.toolType.latheCut(for: picked?.operation) ?? cut
            // Typed values for this cut would hide the tool's own numbers. The part's diameter and length stay.
            for field in [SpeedFeedField.surfaceSpeed, .feedPerRev, .depthOfCut, .noseRadius, .rpm] { next.setTyped(field, nil) }
            if let first = picked,
               let source = ToolSpeedDefaultsMath.source(id: first.sourceMaterialID, name: first.name, in: book) {
                next.bookMaterialID = source.id
            }
            return next
        }
        next.kind = .mill
        next.toolID = tool.id
        next.millCut = MillCut.of(tool.kind, tapType: tool.tapType)
        // A material saved for the machine already picked comes first.
        let picked = materials.first { $0.machineID == next.machineID } ?? materials.first
        next.toolMaterialID = picked?.id
        next.useMachine(of: picked)
        if tool.kind == .tap {
            next.thread = ThreadEntry(standard: tool.threadSeries?.family == .metric ? .metric : .imperial, side: .inside, sizeID: nil)
        }
        // Typed values for this operation would hide the tool's own numbers.
        let prefix = "mill.\(next.millCut.rawValue)."
        next.typed = next.typed.filter { !$0.key.hasPrefix(prefix) }
        return next
    }
}
