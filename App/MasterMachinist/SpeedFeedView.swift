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
        return tools.first { $0.id == id }
    }

    private var toolMaterial: SDMaterial? {
        guard let tool, let id = state.toolMaterialID else { return nil }
        return tool.materials.first { $0.id == id }
    }

    private var bookMaterial: CutMaterial? {
        guard tool == nil || kind == .lathe else { return nil }
        return state.bookMaterialID.flatMap { store.book.material(id: $0) }
    }

    private var resolved: SpeedFeedResolved {
        SpeedFeedResolved(state: state, tool: tool, toolMaterial: toolMaterial, bookMaterial: bookMaterial, book: store.book)
    }

    var body: some View {
        let r = resolved
        let result = SpeedFeedMath.solve(input: r.input, machine: machine, fit: state.fit)
        Form {
            UnitSwitchRow(unit: Binding(get: { unit }, set: { unitRaw = $0.rawValue }))
            kindSection
            chipsSection(r)
            if open.contains(.machine) { machineSection }
            if open.contains(.tool) { toolSection(r) }
            if open.contains(.material) { materialSection(r) }
            if let result { capacitySection(result) }
            operationSection
            resultSection(result)
            if r.input.isThread { threadSection(r) }
            inputSection(r, result)
            if let result { loadSection(r, result) }
            if kind == .lathe, let result, result.rpm > 0 { programSection(r, result) }
            Section {
                ForEach(result?.warnings ?? [], id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text("Tap any title with ⓘ to see what it is and how it is worked out. \(ShopCopy.disclaimer)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Speed & Feed")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MoreMenu(identifier: "sf-more") {
                    Picker("Tools from", selection: Binding(
                        get: { state.manufacturer },
                        set: { store.speedFeed.manufacturer = $0 }
                    )) {
                        Text("All manufacturers").tag("")
                        ForEach(store.manufacturers, id: \.self) { Text($0).tag($0) }
                    }
                    Button("Clear typed values") { change { $0.typed = [:]; $0.thread = ThreadEntry(standard: $0.thread.standard, side: $0.thread.side) } }
                }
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
        .onAppear(perform: fixPicks)
        .task { store.absorbManufacturers(tools.map(\.maker)) }
    }

    private func change(_ edit: (inout SpeedFeedState) -> Void) {
        var next = store.speedFeed
        edit(&next)
        if next != store.speedFeed { store.speedFeed = next }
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
            if let id = next.bookMaterialID, store.book.material(id: id) == nil { next.bookMaterialID = nil }
        }
    }

    private func infoContext(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> SpeedFeedInfoContext {
        SpeedFeedInfoContext(unit: unit, input: r.input, result: result, thread: r.thread, threadStandard: state.thread.standard,
                             threadSide: r.threadSide, machine: machine, sources: r.sourceText)
    }

    // MARK: Machine type and the three buttons

    private var kindSection: some View {
        Section {
            Picker("Machine type", selection: Binding(
                get: { kind },
                set: { newKind in
                    change { $0.kind = newKind; $0.fit = false }
                    open = []
                }
            )) {
                ForEach(SpeedFeedMachineKind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("sf-kind")
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        } header: {
            SectionTitle("Machine type")
        }
        .listSectionSpacing(8)
    }

    private func chipsSection(_ r: SpeedFeedResolved) -> some View {
        Section {
            HStack(spacing: 8) {
                chip(.machine, "Machine", machine.map { $0.name.isEmpty ? "Untitled" : $0.name })
                chip(.tool, "Tool", r.toolLabel)
                chip(.material, "Material", r.materialLabel)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(8)
    }

    private func chip(_ id: Chip, _ title: String, _ value: String?) -> some View {
        let isOpen = open.contains(id)
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                if isOpen { open.remove(id) } else { open.insert(id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
                }
                .foregroundStyle(Theme.blue)
                Text(value ?? "optional")
                    .font(value == nil ? .caption : .footnote)
                    .foregroundStyle(value == nil ? Theme.tertiary : Theme.label)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(isOpen ? Theme.blue.opacity(0.1) : Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isOpen ? Theme.blue : .clear, lineWidth: 1.5))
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
            change { $0.machineID = id }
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
                Picker("Insert", selection: Binding(get: { state.insert }, set: { value in change { $0.insert = value; $0.latheToolPicked = true } })) {
                    ForEach(CutToolMaterial.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("sf-insert")
                SpeedFeedNumberRow(field: .noseRadius, title: "Nose radius", unit: unit.lengthUnit,
                                   value: r.input.noseRadius * lengthFactor, digits: ShopFormat.lengthDigits(unit),
                                   source: r.sourceLabel[.noseRadius], typed: state.typed(.noseRadius) != nil,
                                   onInfo: { info = .noseRadius },
                                   onEdit: { value in change { $0.setTyped(.noseRadius, value / lengthFactor); $0.latheToolPicked = true } },
                                   onReset: { change { $0.setTyped(.noseRadius, nil) } })
            } header: {
                SectionTitle("Tool")
            }
        }
    }

    private func pick(tool id: UUID?) {
        change { next in
            next.toolID = id
            next.toolMaterialID = nil
            next.fit = false
            if let id, let tool = tools.first(where: { $0.id == id }) {
                next.millCut = MillCut.of(tool.kind, tapType: tool.tapType)
                next.toolMaterialID = materials(of: tool).first?.id
                if tool.kind == .tap {
                    next.thread = ThreadEntry(standard: tool.threadSeries?.family == .metric ? .metric : .imperial, side: .inside,
                                              sizeID: nil)
                }
                // Typed values for this operation would hide the tool's own numbers.
                let prefix = "mill.\(next.millCut.rawValue)."
                next.typed = next.typed.filter { !$0.key.hasPrefix(prefix) }
            }
        }
    }

    @ViewBuilder
    private func materialSection(_ r: SpeedFeedResolved) -> some View {
        Section {
            if let tool {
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
                        get: { state.toolMaterialID },
                        set: { value in change { $0.toolMaterialID = value; $0.fit = false } }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(list) { material in
                            Text(material.name.isEmpty ? "Untitled" : material.name).tag(UUID?.some(material.id))
                        }
                    }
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
                ValueRow(title: tool == nil ? "From list" : "From tool", value: summary)
            }
            if kind == .mill, r.input.millCut == .endMill, r.materialLabel != nil {
                ValueRow(title: "DOC / WOC", value: r.docWocText(unit: unit))
            }
        } header: {
            SectionTitle("Material")
        } footer: {
            Text(tool == nil ? "From Library > Materials." : "Only the materials saved on this tool are listed.")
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

    /// End mills, then drills, then taps, each A to Z.
    private var orderedTools: [SDTool] {
        [ToolKind.endMill, .drill, .tap].flatMap { kind in shownTools.filter { $0.kind == kind } }
    }

    private func toolLabel(_ tool: SDTool) -> String {
        let name = tool.name.isEmpty ? tool.kind.title : tool.name
        let label = "\(name) (\(tool.kind.title))"
        return tool.maker.isEmpty ? label : "\(label) · \(tool.maker)"
    }

    // MARK: Capacity

    @ViewBuilder
    private func capacitySection(_ result: SpeedFeedResult) -> some View {
        if let machine, !result.issues.isEmpty {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Over \(machine.name.isEmpty ? "machine" : machine.name) capacity", systemImage: "minus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                    ForEach(result.issues, id: \.reason) { issue in
                        Text(issue.text(machineName: machine.name, unit: unit))
                            .font(.footnote)
                            .foregroundStyle(Color(red: 0.55, green: 0.06, blue: 0.06))
                    }
                    if !state.fit || state.typed(.rpm) != nil || state.typed(.feed) != nil {
                        Button {
                            change { $0.fit = true; $0.setTyped(.rpm, nil); $0.setTyped(.feed, nil) }
                        } label: {
                            Text("Fit to machine")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.red, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                        .accessibilityIdentifier("sf-fit")
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("sf-capacity")
                .listRowBackground(Color.red.opacity(0.08))
            }
            .listSectionSpacing(8)
        } else if let machine, state.fit, !result.fitted.isEmpty {
            Section {
                HStack(alignment: .firstTextBaseline) {
                    Label("Fitted to \(machine.name.isEmpty ? "the machine" : machine.name): \(result.fitted.map(\.title).joined(separator: ", ")) held inside its limits.",
                          systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.label)
                    Spacer(minLength: 8)
                    Button("Undo") { change { $0.fit = false } }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("sf-unfit")
                }
                .accessibilityIdentifier("sf-fitted")
            }
            .listSectionSpacing(8)
        }
    }

    // MARK: Operation and result

    private var operationSection: some View {
        Section {
            HStack(spacing: 6) {
                if kind == .mill {
                    ForEach(MillCut.allCases) { cut in
                        opButton(cut.title, cut.rawValue, state.millCut == cut) {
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
                    }
                } else {
                    ForEach(LatheCut.allCases) { cut in
                        opButton(cut.title, cut.rawValue, state.latheCut == cut) {
                            change { $0.latheCut = cut; $0.fit = false }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        } header: {
            SectionTitle("Operation")
        }
        .listSectionSpacing(8)
    }

    private func opButton(_ title: String, _ id: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .foregroundStyle(on ? .white : Theme.label)
                .background(on ? Theme.blue : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sf-op-\(id)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func resultSection(_ result: SpeedFeedResult?) -> some View {
        Section {
            HStack(spacing: 8) {
                tile(.rpm, "RPM", result.map { SpeedFeedText.rpm($0.rpm) } ?? "—",
                     over: result.flatMap { r in r.issues.first { $0.reason == .maxRPM || $0.reason == .minRPM } }
                        .map { "\($0.reason == .maxRPM ? "max" : "min") \(SpeedFeedText.rpm($0.limit))" })
                tile(.feed, "Feed (\(SpeedFeedText.feedUnit(unit)))", result.map { SpeedFeedText.feed($0.feed, unit) } ?? "—",
                     over: result.flatMap { r in r.issues.first { $0.reason == .maxIPM } }
                        .map { "max \(SpeedFeedText.feed($0.limit, unit))" })
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        } header: {
            SectionTitle("Result")
        }
        .listSectionSpacing(8)
    }

    private func tile(_ field: SpeedFeedField, _ title: String, _ value: String, over: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            InfoTitle(title: title, font: .caption, color: over == nil ? Theme.secondary : .red) { info = field }
            Text(value)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(over == nil ? Theme.label : .red)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityIdentifier("sf-tile-\(field.rawValue)")
            if let over {
                Text(over).font(.caption2).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(over == nil ? Theme.card : Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(over == nil ? .clear : .red, lineWidth: 1.5))
    }

    // MARK: Thread

    private func threadSection(_ r: SpeedFeedResolved) -> some View {
        let entry = state.thread
        let tu = entry.standard.unit
        let factor = tu == .metric ? ShopMath.millimetersPerInch : 1
        let digits = ShopFormat.lengthDigits(tu)
        let t = r.thread
        let showSide = r.input.kind == .lathe || r.input.millCut == .threadMill
        let showDrill = r.input.kind == .mill && r.input.millCut == .tap
        return Section {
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
            sizeRow(r)
            threadField(.majorDiameter, "Major dia", tu.lengthUnit, (t?.major ?? r.threadMajor) * factor, digits, typed: entry.major != nil,
                        edit: { v in { $0.thread.major = v / factor; $0.thread.sizeID = nil } }, reset: { $0.thread.major = nil })
            if entry.standard == .imperial {
                threadField(.threadsPerInch, "Threads/in", "TPI", t?.threadsPerInch ?? 0, 2, fixed: false, typed: entry.pitch != nil,
                            edit: { v in { $0.thread.pitch = v > 0 ? 1 / v : nil; $0.thread.sizeID = nil } }, reset: { $0.thread.pitch = nil })
            }
            threadField(.pitch, "Pitch", tu.lengthUnit, (t?.pitch ?? r.threadPitch) * factor, digits, typed: entry.pitch != nil,
                        edit: { v in { $0.thread.pitch = v / factor; $0.thread.sizeID = nil } }, reset: { $0.thread.pitch = nil })
            if showDrill {
                threadField(.threadPercent, "Thread %", "%", t?.percent ?? 0, 1, fixed: false, typed: entry.percent != nil,
                            edit: { v in { $0.thread.percent = v; $0.thread.tapDrill = nil } }, reset: { $0.thread.percent = nil })
                threadField(.tapDrill, "Tap drill", tu.lengthUnit, (t?.tapDrill ?? 0) * factor, digits, typed: entry.tapDrill != nil,
                            edit: { v in { $0.thread.tapDrill = v / factor; $0.thread.percent = nil } }, reset: { $0.thread.tapDrill = nil })
                if let pair = t?.drills {
                    ValueRow(title: "Nearest drill", value: nearestDrillText(pair, standard: entry.standard))
                        .accessibilityIdentifier("sf-nearest-drill")
                }
            }
            if showSide {
                threadField(.threadDepth, "Thread depth", tu.lengthUnit, (t?.depth ?? 0) * factor, digits, typed: entry.depth != nil,
                            edit: { v in { $0.thread.depth = v / factor; $0.thread.minor = nil } }, reset: { $0.thread.depth = nil })
                threadField(.minorDiameter, "Minor dia", tu.lengthUnit, (t?.minor ?? 0) * factor, digits, typed: entry.minor != nil,
                            edit: { v in { $0.thread.minor = v / factor; $0.thread.depth = nil } }, reset: { $0.thread.minor = nil })
            }
        } header: {
            SectionTitle("Thread")
        } footer: {
            Text("Pick a size or type the numbers. Fields update each other; a number you type is kept. Yellow = just recalculated.")
        }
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

    private func sizeRow(_ r: SpeedFeedResolved) -> some View {
        let sizes = ThreadMath.sizes(state.thread.standard)
        let label = r.thread?.size?.designation ?? (r.threadMajor > 0 ? "Custom" : "Pick a size")
        return HStack {
            InfoTitle(title: "Size") { info = .threadSize }
            Spacer()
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
                    Text(label)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Theme.searchFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .accessibilityIdentifier("sf-thread-size")
        }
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

    private func threadField(_ field: SpeedFeedField, _ title: String, _ unitText: String, _ value: Double, _ digits: Int,
                             fixed: Bool = true, typed: Bool,
                             edit: @escaping (Double) -> (inout SpeedFeedState) -> Void,
                             reset: @escaping (inout SpeedFeedState) -> Void) -> some View {
        SpeedFeedNumberRow(field: field, title: title, unit: unitText, value: value, digits: digits, fixed: fixed,
                           source: nil, typed: typed, flash: true,
                           onInfo: { info = field },
                           onEdit: { v in change(edit(v)) },
                           onReset: { change(reset) })
    }

    // MARK: Inputs

    private var lengthFactor: Double { unit == .metric ? ShopMath.millimetersPerInch : 1 }
    private var speedFactor: Double { unit == .metric ? ShopMath.metersPerFoot : 1 }

    private func inputSection(_ r: SpeedFeedResolved, _ result: SpeedFeedResult?) -> some View {
        let input = r.input
        let mill = input.kind == .mill
        let lengthDigits = ShopFormat.lengthDigits(unit)
        let showDiameter = !(input.isThread && !(mill && input.millCut == .threadMill))
        let showFlutes = mill && (input.millCut == .endMill || input.millCut == .threadMill)
        let showChip = !input.isThread
        let showDOC = (mill && input.millCut == .endMill) || (!mill && !input.isThread)
        let rpmOver = result?.isOver(.maxRPM, .minRPM) ?? false
        let feedOver = result?.isOver(.maxIPM) ?? false
        return Section {
            if showDiameter {
                row(r, .diameter, mill ? "Diameter" : "Part diameter", unit.lengthUnit, input.diameter * lengthFactor, lengthDigits, scale: lengthFactor)
            }
            if showFlutes {
                row(r, .flutes, "Flutes", "", Double(input.flutes), 0, fixed: false, scale: 1)
            }
            row(r, .surfaceSpeed, "Surface speed", SpeedFeedText.surfaceUnit(unit), input.surfaceFeetPerMinute * speedFactor, 0, fixed: false, scale: speedFactor)
            if showChip {
                let isChip = mill && input.millCut == .endMill
                row(r, isChip ? .chipLoad : .feedPerRev, isChip ? "Chip load" : "Feed/rev", unit.lengthUnit,
                    (result?.chip ?? input.chip) * lengthFactor, unit == .metric ? 3 : 4, scale: lengthFactor,
                    sourceOverride: state.fit && (result?.fitted.contains { $0 == .maxIPM || $0 == .power || $0 == .torque } ?? false) ? "lowered" : nil)
            }
            if showDOC {
                row(r, .depthOfCut, "Depth of cut", mill ? unit.lengthUnit : "\(unit.lengthUnit)/side", input.depthOfCut * lengthFactor, lengthDigits, scale: lengthFactor)
            }
            if mill && input.millCut == .endMill {
                row(r, .widthOfCut, "Width of cut", unit.lengthUnit, input.widthOfCut * lengthFactor, lengthDigits, scale: lengthFactor)
            }
            if !mill && !input.isThread {
                row(r, .lengthOfCut, "Length of cut", unit.lengthUnit, input.lengthOfCut * lengthFactor, lengthDigits, scale: lengthFactor,
                    sourceOverride: input.lengthOfCut > 0 ? nil : "optional")
            }
            row(r, .rpm, "RPM", "rpm", result?.rpm ?? 0, 0, fixed: false, scale: 1, red: rpmOver)
            if mill && !input.isThread {
                row(r, .feed, "Feed", SpeedFeedText.feedUnit(unit), (result?.feed ?? 0) * lengthFactor, unit == .metric ? 0 : 1, scale: lengthFactor, red: feedOver)
            }
            if input.isThread, let result {
                ValueRow(title: "Feed = pitch × RPM", value: "\(SpeedFeedText.feed(result.feed, unit)) \(SpeedFeedText.feedUnit(unit))")
            }
        } header: {
            SectionTitle("Inputs")
        } footer: {
            if r.anyTyped(state) {
                Text("↻ puts a typed number back to the picked or calculated value.")
            }
        }
    }

    private func row(_ r: SpeedFeedResolved, _ field: SpeedFeedField, _ title: String, _ unitText: String, _ value: Double, _ digits: Int,
                     fixed: Bool = true, scale: Double, red: Bool = false, sourceOverride: String? = nil) -> some View {
        SpeedFeedNumberRow(field: field, title: title, unit: unitText, value: value, digits: digits, fixed: fixed,
                           source: sourceOverride ?? r.sourceLabel[field], typed: state.typed(field) != nil, red: red,
                           onInfo: { info = field },
                           onEdit: { v in
                               change { next in
                                   next.setTyped(field, scale > 0 ? v / scale : v)
                                   if field == .feed { next.setTyped(.chipLoad, nil); next.setTyped(.feedPerRev, nil) }
                               }
                           },
                           onReset: { change { $0.setTyped(field, nil) } })
    }

    // MARK: Load and program

    private func loadSection(_ r: SpeedFeedResolved, _ result: SpeedFeedResult) -> some View {
        Section {
            if r.input.isThread {
                ValueRow(title: "Power", value: "not checked for threads")
            } else {
                infoValue(.removal, "Removal", "\(SpeedFeedText.removal(result.removalRate, unit)) \(SpeedFeedText.removalUnit(unit))")
                if let hp = result.horsepower {
                    let over = result.isOver(.power, .torque)
                    infoValue(.power, "Power", loadText(SpeedFeedText.power(hp, unit), result.availableHorsepower.map { SpeedFeedText.power($0, unit) }, SpeedFeedText.powerUnit(unit)), red: over)
                    if let torque = result.torque {
                        infoValue(.torque, "Torque", loadText(SpeedFeedText.torque(torque, unit), result.availableTorque.map { SpeedFeedText.torque($0, unit) }, SpeedFeedText.torqueUnit(unit)), red: over)
                    }
                } else {
                    ValueRow(title: "Power", value: "pick a material")
                }
                if let minutes = result.cutMinutes {
                    ValueRow(title: "Cut time", value: "\(ShopFormat.fixed(minutes, fractionDigits: 2, locale: .current)) min")
                }
            }
        } header: {
            SectionTitle("Load")
        }
    }

    private func infoValue(_ field: SpeedFeedField, _ title: String, _ value: String, red: Bool = false) -> some View {
        HStack {
            InfoTitle(title: title) { info = field }
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(red ? .red : Theme.secondary)
                .fontWeight(red ? .semibold : .regular)
                .multilineTextAlignment(.trailing)
        }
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

    init(state: SpeedFeedState, tool: SDTool?, toolMaterial: SDMaterial?, bookMaterial: CutMaterial?, book: CutMaterialBook) {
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
            toolLabel = tool.name.isEmpty ? tool.kind.title : tool.name
            i.diameter = tool.cuttingDiameterInches
            i.flutes = tool.fluteCount
            let name = toolLabel ?? "The tool"
            set(.diameter, i.diameter, label: "tool", text: "\(name) in My Tools.")
            set(.flutes, Double(i.flutes), label: "tool", text: "\(name) in My Tools.")
        } else if !mill {
            toolLabel = state.latheToolPicked ? "\(state.insert.title) insert" : nil
            i.noseRadius = 1.0 / 32
            set(.noseRadius, 0, label: "default", text: "Default 1/32 in (0.8 mm). Type your insert's radius.")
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
        if mill, let tool, let material = toolMaterial {
            materialLabel = material.name.isEmpty ? "Untitled" : material.name
            let where_ = "\(materialLabel ?? "") saved on \(toolLabel ?? "this tool")."
            i.surfaceFeetPerMinute = material.surfaceFeetPerMinute
            i.chip = material.chipInches
            set(.surfaceSpeed, 0, label: "material", text: where_)
            set(.chipLoad, 0, label: "material", text: where_)
            set(.feedPerRev, 0, label: "material", text: where_)
            if tool.kind == .endMill {
                let d = i.diameter
                i.depthOfCut = material.depthOfCutInches > 0 ? material.depthOfCutInches : d * ToolSpeedDefaultsMath.millOperation.depthFraction
                i.widthOfCut = material.widthOfCutInches > 0 ? material.widthOfCutInches : d * ToolSpeedDefaultsMath.millOperation.widthFraction
                set(.depthOfCut, 0, label: material.depthOfCutInches > 0 ? "material" : "default",
                    text: material.depthOfCutInches > 0 ? where_ : "Default: 1 × D (the material has no depth of cut).")
                set(.widthOfCut, 0, label: material.widthOfCutInches > 0 ? "material" : "default",
                    text: material.widthOfCutInches > 0 ? where_ : "Default: 0.4 × D (the material has no width of cut).")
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
                if let defaults = ToolSpeedDefaultsMath.defaults(kind: kind, diameterInches: d > 0 ? d : 0.5,
                                                                 flutes: max(1, state.typed(.flutes).map { Int($0) } ?? i.flutes),
                                                                 pitchInches: i.pitch, toolMaterial: toolMat, material: v) {
                    i.surfaceFeetPerMinute = defaults.surfaceFeetPerMinute
                    i.chip = defaults.chipInches
                    if kind == .endMill, d > 0 {
                        i.depthOfCut = d * ToolSpeedDefaultsMath.millOperation.depthFraction
                        i.widthOfCut = d * ToolSpeedDefaultsMath.millOperation.widthFraction
                        set(.depthOfCut, 0, label: "default", text: "Default: 1 × D.")
                        set(.widthOfCut, 0, label: "default", text: "Default: 0.4 × D.")
                    }
                }
            } else {
                i.surfaceFeetPerMinute = toolMat == .carbide ? v.turnCarbideSFM : v.turnHSSSFM
                i.chip = v.turnFeed
                i.depthOfCut = TurningOperation.rough.depthOfCut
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
        typed(.chipLoad) { if mill && state.millCut == .endMill { i.chip = $0 } }
        typed(.feedPerRev) { if !(mill && state.millCut == .endMill) { i.chip = $0 } }
        typed(.depthOfCut) { i.depthOfCut = $0 }
        typed(.widthOfCut) { i.widthOfCut = $0 }
        typed(.lengthOfCut) { i.lengthOfCut = $0 }
        typed(.noseRadius) { i.noseRadius = $0 }
        if let rpm = state.typed(.rpm) { i.rpm = rpm }
        if let feed = state.typed(.feed), mill, !i.isThread { i.feed = feed }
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

/// An input row: tappable title, a gray source label, a number box, the unit, and ↻ when the number was typed.
/// The box turns red when the number is past the machine, and flashes yellow when it was recalculated.
struct SpeedFeedNumberRow: View {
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
    let onInfo: () -> Void
    let onEdit: (Double) -> Void
    let onReset: () -> Void

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var displayed = ""
    @State private var replacing = false
    @State private var lit = false

    var body: some View {
        HStack(spacing: 6) {
            InfoTitle(title: title, action: onInfo)
            Spacer(minLength: 4)
            if let source {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
            }
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .accessibilityIdentifier("field-\(title)")
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .foregroundStyle(red ? .red : Theme.label)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(lit ? Color.yellow.opacity(0.3) : Theme.searchFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(red ? Color.red : (typed ? Theme.blue : .clear), lineWidth: 1.5))
                .frame(maxWidth: 104)
                .onChange(of: text) { _, newValue in
                    if replacing {
                        replacing = false
                        return
                    }
                    guard focused else { return }
                    guard let parsed = NumberEntry.editedValue(text: newValue, displayed: displayed, locale: .current) else { return }
                    displayed = newValue
                    guard abs(parsed - value) > 1e-12 else { return }
                    onEdit(parsed)
                }
            Text(unit)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .frame(width: 40, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.footnote)
                    .foregroundStyle(typed ? Theme.blue : .clear)
            }
            .buttonStyle(.borderless)
            .disabled(!typed)
            .accessibilityLabel("Put back \(title)")
            .accessibilityIdentifier("reset-\(field.rawValue)")
        }
        .onAppear { show(rendered) }
        .onChange(of: value) { old, newValue in
            if !focused {
                show(rendered)
                if flash, abs(old - newValue) > 1e-9, old != 0 {
                    lit = true
                    withAnimation(.easeOut(duration: 1.2).delay(0.4)) { lit = false }
                }
                return
            }
            // While typing, the box keeps what was typed even when the worked-out value differs (a flute count
            // of 0 counts as 1, a blank diameter gives no RPM). It shows the value again when typing ends.
        }
        .onChange(of: focused) { _, isFocused in
            show(isFocused && value == 0 ? "" : rendered)
        }
    }

    private func show(_ next: String) {
        if text != next { replacing = true }
        displayed = next
        text = next
    }

    private var rendered: String {
        guard value != 0 else { return "" }
        if fixed { return ShopFormat.fixed(value, fractionDigits: digits, locale: .current) }
        return ShopFormat.trimmed(value, maxDigits: digits, minDigits: 0, locale: .current)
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
