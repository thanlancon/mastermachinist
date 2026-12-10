import SwiftUI
import SwiftData
import UIKit
import MachinistCore

/// The Feeds tab: a speeds and feeds calculator. Pick a tool from My Tools (or describe one) and a material
/// from the Materials list.
struct FeedsScreen: View {
    @ObservedObject private var store = FeedsStore.shared
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    @State private var savingName = ""
    @State private var showSave = false
    @State private var showSetups = false

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var setup: CutSetup { store.bench.current }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                FeedsResultCard(result: store.result, setup: setup, unit: unit)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                Form {
                    unitSection
                    toolSection
                    materialSection
                    if setup.toolType.isMilling {
                        cutSection
                    } else if setup.toolType == .turning {
                        turningSection
                    } else if setup.toolType == .tap {
                        tapSection
                    }
                    if setup.toolType != .tap {
                        Section {
                            Picker("Approach", selection: store.setup(\.aggression)) {
                                ForEach(CutAggression.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("feeds-aggression")
                        } header: {
                            Text("Approach")
                        } footer: {
                            Text("Conservative runs 80% of the material's speed and chip load, Aggressive 120%.")
                        }
                    }
                    machineSection
                    detailSection
                    tipsSection
                    Section {
                        Text("Material values are general starting points, not a tool maker's data. Every value can be edited and restored. \(ShopCopy.disclaimer)")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
            .background(Theme.background)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Feeds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSetups = true
                    } label: {
                        Label("Saved setups", systemImage: "list.star")
                    }
                    .accessibilityIdentifier("feeds-setups")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        savingName = "\(store.currentMaterial.values.name) · \(setup.toolType.title)"
                        showSave = true
                    } label: {
                        Label("Save setup", systemImage: "star")
                    }
                    .accessibilityIdentifier("feeds-save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { Self.endEditing() }
                        .accessibilityIdentifier("keyboard-done")
                }
            }
            .alert("Save this setup", isPresented: $showSave) {
                TextField("Name", text: $savingName)
                Button("Save") {
                    let name = savingName.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.bench.setups.append(SavedCutSetup(
                        name: name.isEmpty ? "Setup" : name,
                        machineID: store.bench.selectedMachineID,
                        setup: setup
                    ))
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(store.bench.selectedMachine.map { "Saved under \($0.name)." } ?? "Saved with no machine.")
            }
            .sheet(isPresented: $showSetups) {
                SavedSetupsView(unit: unit)
            }
        }
    }

    static func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: Sections

    private var unitSection: some View {
        Section {
            Picker("Units", selection: $unitRaw) {
                Text("Inch").tag(UnitSystem.inch.rawValue)
                Text("Metric").tag(UnitSystem.metric.rawValue)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("feeds-unit")
        }
    }

    private var machineSection: some View {
        Section("Machine") {
            Picker("Machine", selection: Binding(
                get: { store.bench.selectedMachineID ?? "" },
                set: { store.bench.selectedMachineID = $0.isEmpty ? nil : $0 }
            )) {
                Text("No limits").tag("")
                ForEach(store.bench.machines) { machine in
                    Text(machine.name).tag(machine.id)
                }
            }
            if let machine = store.bench.selectedMachine {
                Text(machineSummary(machine.limits))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            NavigationLink("Machines") { MachinesView() }
                .accessibilityIdentifier("feeds-machines")
        }
    }

    private func machineSummary(_ limits: MachineLimits) -> String {
        let rpm = limits.maxRPM > 0 ? "Max \(ShopFormat.integerGrouped(Int(limits.maxRPM))) RPM" : "No RPM limit"
        let hp = limits.maxHorsepower > 0 ? "\(ShopFormat.trimmed(limits.maxHorsepower, maxDigits: 1, minDigits: 0, locale: .current)) hp" : "no power limit"
        return "\(rpm), \(hp)"
    }

    private var materialSection: some View {
        let material = store.currentMaterial
        return Section {
            NavigationLink {
                MaterialPickerView(unit: unit)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(material.values.name)
                            .font(.headline)
                        if material.isModified {
                            EditedBadge()
                        }
                    }
                    Text([material.values.group, material.values.hardness].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .accessibilityIdentifier("feeds-material")
            NavigationLink("Edit this material's values") {
                CutMaterialEditor(materialID: material.id)
            }
            .accessibilityIdentifier("feeds-edit-material")
        } header: {
            Text("2. Material")
        } footer: {
            Text("Tap the material to pick another from the Materials list.")
        }
    }

    private var toolSection: some View {
        Section {
            NavigationLink {
                LibraryToolPickerView()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.pickedToolName ?? "Pick from My Tools")
                        .font(.headline)
                    Text(store.pickedToolName == nil ? "Or just type the tool below. No need to save it." : "From My Tools. Change anything below for this calculation.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .accessibilityIdentifier("feeds-pick-tool")
            Picker("Tool", selection: Binding(
                get: { setup.toolType },
                set: { newType in
                    var next = store.bench.current
                    next.toolType = newType
                    if newType == .faceMill, next.flutes < 4 { next.flutes = 5 }
                    store.bench.current = next
                    store.pickedToolName = nil
                }
            )) {
                ForEach(CutToolType.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("feeds-tool-type")
            Picker("Tool material", selection: store.setup(\.toolMaterial)) {
                ForEach(CutToolMaterial.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            NumberField(
                title: diameterTitle,
                unit: unit.lengthUnit,
                value: FeedsUnits.length(store.setup(\.diameter), unit),
                digits: ShopFormat.lengthDigits(unit),
                fixed: true
            )
            if setup.toolType.isMilling {
                Stepper(value: store.setup(\.flutes), in: 1...20) {
                    HStack {
                        Text(setup.toolType == .faceMill ? "Inserts" : "Flutes")
                        Spacer()
                        Text("\(setup.flutes)")
                            .foregroundStyle(Theme.secondary)
                            .accessibilityIdentifier("feeds-flutes")
                    }
                }
            }
        } header: {
            Text("1. Tool")
        }
    }

    private var diameterTitle: String {
        switch setup.toolType {
        case .turning: return "Work diameter"
        case .tap: return "Major diameter"
        default: return "Diameter"
        }
    }

    private var cutSection: some View {
        Section {
            Picker("Operation", selection: Binding(
                get: { setup.operation },
                set: { store.choose(operation: $0) }
            )) {
                ForEach(MillOperation.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("feeds-operation")
            NumberField(
                title: "Width of cut",
                unit: unit.lengthUnit,
                value: FeedsUnits.length(store.setup(\.widthOfCut), unit),
                digits: ShopFormat.lengthDigits(unit),
                fixed: true
            )
            NumberField(
                title: "Depth of cut",
                unit: unit.lengthUnit,
                value: FeedsUnits.length(store.setup(\.depthOfCut), unit),
                digits: ShopFormat.lengthDigits(unit),
                fixed: true
            )
            if setup.diameter > 0 {
                Text("Width \(percentText(setup.widthOfCut / setup.diameter)) of diameter, depth \(percentText(setup.depthOfCut / setup.diameter)).")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        } header: {
            Text("Cut")
        } footer: {
            Text(setup.toolType == .ballMill
                 ? "A ball end mill cuts on a smaller diameter at shallow depth; RPM uses that diameter."
                 : "Picking an operation fills a typical width and depth. Under half the diameter wide, the chip load is raised for chip thinning.")
        }
    }

    private func percentText(_ fraction: Double) -> String {
        ShopFormat.trimmed(fraction * 100, maxDigits: 0, minDigits: 0, locale: .current) + "%"
    }

    private var turningSection: some View {
        Section("Cut") {
            NumberField(
                title: "Depth of cut",
                unit: unit.lengthUnit,
                value: FeedsUnits.length(store.setup(\.depthOfCut), unit),
                digits: ShopFormat.lengthDigits(unit),
                fixed: true
            )
            Text("Depth per side. RPM is for the work diameter; set constant surface speed (G96) to hold it as the diameter changes.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        }
    }

    private var tapSection: some View {
        Section {
            NavigationLink {
                ThreadPickerView()
            } label: {
                LabeledContent("Pick from tap chart", value: threadLabel)
            }
            .accessibilityIdentifier("feeds-pick-thread")
            NumberField(
                title: "Pitch",
                unit: unit.lengthUnit,
                value: FeedsUnits.length(store.setup(\.pitch), unit),
                digits: unit == .inch ? 5 : 3,
                fixed: false
            )
            if setup.pitch > 0, unit == .inch {
                LabeledContent("Threads per inch", value: ShopFormat.trimmed(1 / setup.pitch, maxDigits: 2, minDigits: 0, locale: .current))
            }
            if let drills = TapChart.tapDrills(majorInches: setup.diameter, pitchInches: setup.pitch, percent: TapChart.cutTargetPercent) {
                ForEach([drills.inch, drills.metric], id: \.drill.name) { choice in
                    Button {
                        var next = store.bench.current
                        next.toolType = .drill
                        next.diameter = choice.drill.inches
                        store.bench.current = next
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ShopFormat.drill(name: choice.drill.name, inches: choice.drill.inches, unit: unit, locale: .current))
                                    .foregroundStyle(Theme.label)
                                Text("\(ShopFormat.percent(choice.percent, locale: .current)) thread")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            Text("Drill it")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
            }
        } header: {
            Text("Thread")
        } footer: {
            Text("Tap feed is the pitch × RPM. A carbide tap runs twice the material's tap speed. Tap a drill to work out speeds for the tap drill.")
        }
    }

    private var threadLabel: String {
        TapChart.rows.first {
            abs($0.majorInches - setup.diameter) < 1e-6 && abs($0.pitchInches - setup.pitch) < 1e-7
        }?.designation ?? "None"
    }

    @ViewBuilder
    private var detailSection: some View {
        if let result = store.result, result.rpm > 0 {
            Section("Details") {
                row("Surface speed", ShopFormat.surface(result.actualSFM, unit: unit, locale: .current), unit.surfaceUnit)
                if result.rpmClamped {
                    row("Material speed", ShopFormat.surface(result.targetSFM, unit: unit, locale: .current), unit.surfaceUnit)
                }
                if setup.toolType == .ballMill {
                    row("Cutting diameter", ShopFormat.length(result.effectiveDiameter, unit: unit, locale: .current), unit.lengthUnit)
                }
                if setup.toolType.isMilling {
                    row("Chip load before thinning", FeedsUnits.chip(result.baseChipLoad, unit), unit.chipUnit)
                    row("Chip thinning", "× " + ShopFormat.fixed(result.chipThinningFactor, fractionDigits: 2, locale: .current), "")
                }
                row("Feed per rev", FeedsUnits.chip(result.feedPerRev, unit), unit.revolutionUnit)
                if setup.toolType != .tap {
                    row("Metal removal", FeedsUnits.removal(result.removalRate, unit), FeedsUnits.removalUnit(unit))
                    row("Power at the cutter", FeedsUnits.power(result.horsepower, unit), FeedsUnits.powerUnit(unit))
                }
            }
        }
    }

    private func row(_ title: String, _ value: String, _ unitText: String) -> some View {
        LabeledContent(title) {
            Text(unitText.isEmpty ? value : "\(value) \(unitText)")
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private var tipsSection: some View {
        let notes = store.currentMaterial.values.notes
        if !notes.isEmpty {
            Section("Tips for \(store.currentMaterial.values.name)") {
                Label(notes, systemImage: "drop")
                    .font(.subheadline)
            }
        }
    }
}

/// The pinned card at the top: RPM, feed, and chip load, plus any warnings.
struct FeedsResultCard: View {
    var result: CutResult?
    var setup: CutSetup
    var unit: UnitSystem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                metric("RPM", result.map { ShopFormat.integerGrouped($0.rpm, locale: .current) } ?? "—", result?.rpmClamped == true ? "held at max" : "", id: "feeds-rpm")
                metric("Feed", result.map { ShopFormat.feed($0.feedRate, unit: unit, locale: .current) } ?? "—", unit.feedUnit, id: "feeds-feed")
                if setup.toolType.isMilling {
                    metric("Chip load", result.map { FeedsUnits.chip($0.chipLoad, unit) } ?? "—", unit.chipUnit, id: "feeds-chip")
                } else {
                    metric("Feed/rev", result.map { FeedsUnits.chip($0.feedPerRev, unit) } ?? "—", unit.revolutionUnit, id: "feeds-ipr")
                }
            }
            if let result {
                ForEach(result.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } else {
                Text("Enter a diameter.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func metric(_ title: String, _ value: String, _ unitText: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            Text(value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityIdentifier(id)
            Text(unitText.isEmpty ? " " : unitText)
                .font(.caption2)
                .foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EditedBadge: View {
    var body: some View {
        Text("Edited")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(Theme.blue)
            .background(Theme.blue.opacity(0.12), in: Capsule())
    }
}

// MARK: - Material list

struct MaterialPickerView: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    var unit: UnitSystem
    /// True when shown from the Library tab: tapping a material opens its values instead of picking it for the calculator.
    var browsing = false
    @State private var query = ""
    @State private var confirmRestoreAll = false
    @State private var openedEditor: String?

    private var groups: [(String, [CutMaterial])] {
        let needle = LibraryText.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let all = store.book.materials.filter { material in
            needle.isEmpty || LibraryText.normalize(material.values.name + " " + material.values.group).contains(needle)
        }
        var order = CutMaterialLibrary.groups
        for material in all where !order.contains(material.values.group) {
            order.append(material.values.group)
        }
        return order.compactMap { group in
            let items = all.filter { $0.values.group == group }
            return items.isEmpty ? nil : (group, items)
        }
    }

    var body: some View {
        List {
            ForEach(groups, id: \.0) { group, items in
                Section(group) {
                    ForEach(items) { material in
                        HStack {
                            Button {
                                if browsing {
                                    openedEditor = material.id
                                } else {
                                    store.bench.current.materialID = material.id
                                    dismiss()
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(material.values.name)
                                                .foregroundStyle(Theme.label)
                                            if material.isModified { EditedBadge() }
                                        }
                                        Text("\(ShopFormat.surface(material.values.millCarbideSFM, unit: unit, locale: .current)) \(unit.surfaceUnit) carbide" + (material.values.hardness.isEmpty ? "" : " · \(material.values.hardness)"))
                                            .font(.caption)
                                            .foregroundStyle(Theme.secondary)
                                    }
                                    Spacer()
                                    if browsing {
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(Theme.secondary)
                                    } else if material.id == store.bench.current.materialID {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Theme.blue)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if !browsing {
                                Button {
                                    openedEditor = material.id
                                } label: {
                                    Image(systemName: "slider.horizontal.3")
                                        .foregroundStyle(Theme.blue)
                                        .frame(width: 36, height: 32)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Edit \(material.values.name)")
                                .accessibilityIdentifier("edit-material-\(material.id)")
                            }
                        }
                        .accessibilityIdentifier("material-\(material.id)")
                    }
                }
            }
            Section {
                Button {
                    let base = store.currentMaterial.values
                    openedEditor = store.book.addCustom(from: base, name: "My \(base.name)")
                } label: {
                    Label("New material from \(store.currentMaterial.values.name)", systemImage: "plus")
                }
                .accessibilityIdentifier("feeds-new-material")
                Button("Restore every material", role: .destructive) {
                    confirmRestoreAll = true
                }
                .disabled(!store.book.materials.contains { $0.isModified })
            } footer: {
                Text(browsing
                     ? "Tap a material to see or edit its values. These are the same materials the Feeds calculator uses, so a change here shows there too. A new material starts as a copy of the one picked in Feeds."
                     : "Tap a material to use it, or the sliders to edit its values. A new material starts as a copy of the current one.")
            }
        }
        .searchable(text: $query, prompt: "Search materials")
        .navigationTitle("Materials")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedEditor) { id in
            CutMaterialEditor(materialID: id)
        }
        .confirmationDialog("Restore every material?", isPresented: $confirmRestoreAll, titleVisibility: .visible) {
            Button("Restore all", role: .destructive) { store.book.restoreAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every edited value goes back to its default. Your own materials stay, back as they were made.")
        }
    }
}

// MARK: - Tool from My Tools

/// Lists the Library's tools. Picking one copies its type, size, flutes, pitch, and tool material into the calculator.
struct LibraryToolPickerView: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    @State private var query = ""

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    private var shown: [SDTool] {
        let needle = LibraryText.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return tools.filter { tool in
            needle.isEmpty || LibraryText.normalize("\(tool.name) \(tool.kind.title) \(tool.toolNumber)").contains(needle)
        }
    }

    var body: some View {
        List {
            if tools.isEmpty {
                ContentUnavailableView("No tools yet", systemImage: "wrench.and.screwdriver", description: Text("Add tools in Library > My Tool, then pick them here."))
            }
            ForEach([ToolKind.endMill, .drill, .tap], id: \.self) { kind in
                let items = shown.filter { $0.kind == kind }
                if !items.isEmpty {
                    Section(kind.title) {
                        ForEach(items) { tool in
                            Button {
                                store.use(tool: FeedsStore.ToolPick(
                                    name: tool.name.isEmpty ? tool.kind.title : tool.name,
                                    kind: tool.kind,
                                    diameterInches: tool.cuttingDiameterInches,
                                    flutes: tool.fluteCount,
                                    pitchInches: tool.pitchInches,
                                    toolMaterial: tool.toolMaterial
                                ))
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tool.name.isEmpty ? tool.kind.title : tool.name)
                                        .foregroundStyle(Theme.label)
                                    Text(summary(tool))
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            .accessibilityIdentifier("pick-tool-\(tool.id.uuidString)")
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Search tools")
        .navigationTitle("My Tools")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ tool: SDTool) -> String {
        let size = "\(ShopFormat.length(tool.cuttingDiameterInches, unit: unit, locale: .current)) \(unit.lengthUnit)"
        var parts = [size, tool.toolMaterial.title]
        if tool.kind == .endMill, tool.fluteCount > 0 { parts.insert(tool.fluteCount == 1 ? "1 flute" : "\(tool.fluteCount) flutes", at: 1) }
        if tool.kind == .tap, !tool.threadSize.isEmpty { parts.insert(ThreadName.display(size: tool.threadSize, series: tool.threadSeries), at: 0) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Library materials

/// The Library tab's Materials sub menu: the Feeds material list on its own, to look over and edit.
struct LibraryMaterialsScreen: View {
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue

    var body: some View {
        MaterialPickerView(unit: UnitSystem(rawValue: unitRaw) ?? .inch, browsing: true)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Units", selection: $unitRaw) {
                        Text("in").tag(UnitSystem.inch.rawValue)
                        Text("mm").tag(UnitSystem.metric.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 100)
                    .accessibilityIdentifier("materials-unit")
                }
            }
    }
}

// MARK: - Material editor

/// Edits one material. Every value can be changed; a changed value shows a restore button,
/// and Restore defaults puts the whole material back.
struct CutMaterialEditor: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    var materialID: String
    @State private var confirmRestore = false
    @State private var confirmDelete = false

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var material: CutMaterial? { store.book.material(id: materialID) }

    var body: some View {
        Group {
            if let material {
                form(material)
            } else {
                ContentUnavailableView("Material removed", systemImage: "trash")
            }
        }
        .navigationTitle(material?.values.name ?? "Material")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { FeedsScreen.endEditing() }
                    .accessibilityIdentifier("keyboard-done")
            }
        }
    }

    private func form(_ material: CutMaterial) -> some View {
        let values = store.values(for: materialID)
        let defaults = material.defaults
        return Form {
            Section {
                Picker("Units", selection: $unitRaw) {
                    Text("Inch").tag(UnitSystem.inch.rawValue)
                    Text("Metric").tag(UnitSystem.metric.rawValue)
                }
                .pickerStyle(.segmented)
            }
            Section("Material") {
                textRow("Name", values.name, defaults.name)
                if material.isCustom {
                    textRow("Group", values.group, defaults.group)
                }
                textRow("Hardness", values.hardness, defaults.hardness)
            }
            Section("Milling") {
                field("Carbide speed", .millCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .millHSSSFM, values, defaults, kind: .speed)
                field("Chip load at \(unit == .inch ? "1/2 in" : "12.7 mm")", .millChipAtHalfInch, values, defaults, kind: .chip)
            }
            Section("Drilling") {
                field("Carbide speed", .drillCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .drillHSSSFM, values, defaults, kind: .speed)
                field("Feed/rev at \(unit == .inch ? "1/2 in" : "12.7 mm")", .drillFeedAtHalfInch, values, defaults, kind: .feedPerRev)
            }
            Section {
                field("Tap speed", .tapSFM, values, defaults, kind: .speed)
            } header: {
                Text("Tapping")
            } footer: {
                Text("For an HSS tap. 0 means tapping is not advised.")
            }
            Section("Turning") {
                field("Carbide speed", .turnCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .turnHSSSFM, values, defaults, kind: .speed)
                field("Feed/rev", .turnFeed, values, defaults, kind: .feedPerRev)
            }
            Section {
                field("Unit power", .unitPower, values, defaults, kind: .power)
            } header: {
                Text("Power")
            } footer: {
                Text("Power needed per volume removed per minute. Used for the power estimate.")
            }
            Section {
                TextField("Coolant and tool tips", text: values.notes, axis: .vertical)
                    .lineLimit(2...6)
                if values.wrappedValue.notes != defaults.notes {
                    restoreButton("Restore tips") { values.wrappedValue.notes = defaults.notes }
                }
            } header: {
                Text("Tips")
            }
            Section {
                Button("Restore defaults", role: .destructive) { confirmRestore = true }
                    .disabled(!material.isModified)
                    .accessibilityIdentifier("material-restore")
                if material.isCustom {
                    Button("Delete material", role: .destructive) { confirmDelete = true }
                }
            } footer: {
                Text(material.isCustom
                     ? "Restore puts back the values this material was made with."
                     : "Restore puts back the values this material shipped with. Speeds are \(unit.surfaceUnit); sizes scale from the 1/2 inch values.")
            }
        }
        .confirmationDialog("Restore \(material.values.name)?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore", role: .destructive) { store.book.restore(id: materialID) }
                .accessibilityIdentifier("material-restore-confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every value of this material goes back to its default.")
        }
        .confirmationDialog("Delete \(material.values.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if store.bench.current.materialID == materialID {
                    store.bench.current.materialID = CutMaterialLibrary.presets[0].0
                }
                store.book.deleteCustom(id: materialID)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private enum Kind { case speed, chip, feedPerRev, power }

    private func field(
        _ title: String,
        _ key: CutMaterialValues.Field,
        _ values: Binding<CutMaterialValues>,
        _ defaults: CutMaterialValues,
        kind: Kind
    ) -> some View {
        let raw = Binding<Double>(
            get: { values.wrappedValue[key] },
            set: { values.wrappedValue[key] = max(0, $0) }
        )
        let shown: Binding<Double>
        let unitText: String
        let digits: Int
        switch kind {
        case .speed:
            shown = FeedsUnits.speed(raw, unit)
            unitText = unit.surfaceUnit
            digits = 1
        case .chip:
            shown = FeedsUnits.length(raw, unit)
            unitText = unit.chipUnit
            digits = unit == .inch ? 4 : 3
        case .feedPerRev:
            shown = FeedsUnits.length(raw, unit)
            unitText = unit.revolutionUnit
            digits = unit == .inch ? 4 : 3
        case .power:
            shown = FeedsUnits.power(raw, unit)
            unitText = FeedsUnits.unitPowerUnit(unit)
            digits = unit == .inch ? 2 : 4
        }
        let changed = abs(values.wrappedValue[key] - defaults[key]) > 1e-12
        return VStack(alignment: .leading, spacing: 4) {
            NumberField(title: title, unit: unitText, value: shown, digits: digits, fixed: kind != .speed)
            if changed {
                restoreButton("Default \(defaultText(defaults[key], kind: kind))") {
                    values.wrappedValue[key] = defaults[key]
                }
            }
        }
    }

    private func defaultText(_ value: Double, kind: Kind) -> String {
        switch kind {
        case .speed: return ShopFormat.surface(value, unit: unit, locale: .current)
        case .chip, .feedPerRev: return FeedsUnits.chip(value, unit)
        case .power:
            let shown = unit == .metric ? value * FeedsUnits.powerFactor : value
            return ShopFormat.fixed(shown, fractionDigits: unit == .inch ? 2 : 4, locale: .current)
        }
    }

    private func textRow(_ title: String, _ value: Binding<String>, _ original: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                TextField(title, text: value)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Theme.secondary)
            }
            if value.wrappedValue != original {
                restoreButton(original.isEmpty ? "Default: blank" : "Default: \(original)") { value.wrappedValue = original }
            }
        }
    }

    private func restoreButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "arrow.uturn.backward")
                .font(.caption)
        }
        .buttonStyle(.borderless)
    }
}

// MARK: - Machines

struct MachinesView: View {
    @ObservedObject private var store = FeedsStore.shared

    var body: some View {
        List {
            ForEach($store.bench.machines) { $machine in
                Section {
                    TextField("Name", text: $machine.name)
                        .font(.headline)
                    NumberField(title: "Max RPM", unit: "RPM", value: $machine.limits.maxRPM, digits: 0)
                    NumberField(title: "Max power", unit: "hp", value: $machine.limits.maxHorsepower, digits: 1)
                    Button(store.bench.selectedMachineID == machine.id ? "In use" : "Use this machine") {
                        store.bench.selectedMachineID = machine.id
                    }
                    .disabled(store.bench.selectedMachineID == machine.id)
                    Button("Delete machine", role: .destructive) {
                        let id = machine.id
                        DispatchQueue.main.async {
                            store.bench.machines.removeAll { $0.id == id }
                            if store.bench.selectedMachineID == id { store.bench.selectedMachineID = nil }
                            for index in store.bench.setups.indices where store.bench.setups[index].machineID == id {
                                store.bench.setups[index].machineID = nil
                            }
                        }
                    }
                }
            }
            Section {
                Button {
                    let machine = MachineProfile(name: "Machine \(store.bench.machines.count + 1)")
                    store.bench.machines.append(machine)
                    if store.bench.selectedMachineID == nil { store.bench.selectedMachineID = machine.id }
                } label: {
                    Label("Add machine", systemImage: "plus")
                }
                .accessibilityIdentifier("feeds-add-machine")
            } footer: {
                Text("RPM above the machine's maximum is held at the maximum, and the feed is scaled to keep the chip load. 0 means no limit. Power is checked against the cutter estimate.")
            }
        }
        .navigationTitle("Machines")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { FeedsScreen.endEditing() }
            }
        }
    }
}

// MARK: - Saved setups

struct SavedSetupsView: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    var unit: UnitSystem

    private var sections: [(String, String?, [SavedCutSetup])] {
        var result: [(String, String?, [SavedCutSetup])] = []
        for machine in store.bench.machines {
            let items = store.bench.setups(for: machine.id)
            if !items.isEmpty { result.append((machine.name, machine.id, items)) }
        }
        let loose = store.bench.setups.filter { setup in
            setup.machineID == nil || !store.bench.machines.contains { $0.id == setup.machineID }
        }
        if !loose.isEmpty { result.append(("No machine", nil, loose)) }
        return result
    }

    var body: some View {
        NavigationStack {
            List {
                if store.bench.setups.isEmpty {
                    ContentUnavailableView("No saved setups", systemImage: "star", description: Text("Tap the star on the Feeds screen to save the current setup."))
                }
                ForEach(sections, id: \.0) { title, machineID, items in
                    Section(title) {
                        ForEach(items) { saved in
                            Button {
                                store.bench.current = saved.setup
                                if let machineID { store.bench.selectedMachineID = machineID }
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(saved.name)
                                        .foregroundStyle(Theme.label)
                                    Text(summary(saved.setup))
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) {
                                    store.bench.setups.removeAll { $0.id == saved.id }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Saved setups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func summary(_ setup: CutSetup) -> String {
        let material = store.book.material(id: setup.materialID)?.values.name ?? "Missing material"
        let size = ShopFormat.length(setup.diameter, unit: unit, locale: .current) + " " + unit.lengthUnit
        return "\(material) · \(setup.toolType.title) · \(setup.toolMaterial.title) · \(size)"
    }
}

// MARK: - Thread picker

/// Picks a thread from the tap chart for the Tap calculator.
struct ThreadPickerView: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var rows: [TapChartRow] {
        let needle = LibraryText.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return TapChart.rows
            .filter { needle.isEmpty || LibraryText.normalize($0.designation).contains(needle) }
            .sorted { lhs, rhs in
                if lhs.series != rhs.series { return lhs.series.rawValue < rhs.series.rawValue }
                if lhs.majorInches != rhs.majorInches { return lhs.majorInches < rhs.majorInches }
                return lhs.pitchInches > rhs.pitchInches
            }
    }

    var body: some View {
        List(rows) { row in
            Button {
                var next = store.bench.current
                next.diameter = row.majorInches
                next.pitch = row.pitchInches
                store.bench.current = next
                dismiss()
            } label: {
                HStack {
                    Text(row.designation)
                        .foregroundStyle(Theme.label)
                    Spacer()
                    Text(row.series.title)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .searchable(text: $query, prompt: "Search threads")
        .navigationTitle("Tap chart")
        .navigationBarTitleDisplayMode(.inline)
    }
}
