import SwiftUI
import SwiftData
import MachinistCore

// MARK: - Machines library

/// The Machines list in Library.
struct MachinesListView: View {
    @ObservedObject private var store = FeedsStore.shared
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    @State private var opened: String?
    @State private var pendingDelete: MachineProfile?
    @State private var importing = false
    @State private var exporting = false

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    var body: some View {
        List {
            if store.bench.machines.isEmpty {
                ContentUnavailableView("No machines yet", systemImage: "gearshape.2",
                                       description: Text("Add your machines with their RPM, feed, power, and torque limits. Speed & Feed fits speeds and feeds to them."))
            }
            Section {
                ForEach(store.bench.machines) { machine in
                    Button {
                        opened = machine.id
                    } label: {
                        HStack {
                            TitleSubtitle(title: machine.name.isEmpty ? "Untitled machine" : machine.name,
                                          subtitle: MachineText.summary(machine, unit: unit))
                                .foregroundStyle(Theme.label)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("machine-row-\(machine.name)")
                    .swipeActions {
                        Button("Delete", role: .destructive) { pendingDelete = machine }
                    }
                }
            } header: {
                if !store.bench.machines.isEmpty {
                    SectionTitle(store.bench.machines.count == 1 ? "1 machine" : "\(store.bench.machines.count) machines")
                }
            } footer: {
                Text("Leave a limit at 0 for no limit. Speed & Feed keeps speeds and feeds inside these limits.")
            }
        }
        .navigationTitle("Machines")
        .dataTransfer(.machines, importing: $importing, exporting: $exporting)
        .navigationDestination(item: $opened) { id in
            MachineEditorView(machineID: id).backLink("Machines")
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                MoreMenu(identifier: "machines-more") {
                    TransferMenuItems(noun: "machines", importing: $importing, exporting: $exporting)
                }
                Button {
                    let machine = MachineProfile(name: "Machine \(store.bench.machines.count + 1)")
                    store.bench.machines.append(machine)
                    if store.bench.selectedMachineID == nil { store.bench.selectedMachineID = machine.id }
                    opened = machine.id
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add machine")
                .accessibilityIdentifier("add-machine")
            }
        }
        .confirmationDialog("Delete this machine?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let machine = pendingDelete { store.deleteMachine(id: machine.id) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Saved Feeds setups on this machine stay, with no machine.")
        }
    }
}

/// The Library tab's Machines sub menu.
struct LibraryMachinesScreen: View {
    var body: some View {
        MachinesListView()
    }
}

/// Edits one machine. Every change saves at once.
struct MachineEditorView: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("feedsUnit") private var unitRaw = UnitSystem.inch.rawValue
    var machineID: String
    @State private var confirmDelete = false
    @State private var confirmRestore = false

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    private var index: Int? { store.bench.machines.firstIndex { $0.id == machineID } }

    private func inUse(_ machine: MachineProfile) -> Bool {
        let state = store.speedFeed
        return state.kind == SpeedFeedMachineKind.of(machine.type) && state.machineID == machine.id
    }

    var body: some View {
        Group {
            if let index {
                form(index)
            } else {
                ContentUnavailableView("Machine removed", systemImage: "trash")
            }
        }
        .navigationTitle(index.map { store.bench.machines[$0].name.isEmpty ? "Machine" : store.bench.machines[$0].name } ?? "Machine")
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.endEditing() }
                    .accessibilityIdentifier("keyboard-done")
            }
        }
        .confirmationDialog("Delete this machine?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                let id = machineID
                dismiss()
                DispatchQueue.main.async { store.deleteMachine(id: id) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Restore the default specs?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore") { store.restoreDefaultSpecs(id: machineID) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your changes to this machine's limits, travel and notes are replaced.")
        }
    }

    private func binding<T>(_ index: Int, _ keyPath: WritableKeyPath<MachineProfile, T>) -> Binding<T> {
        Binding(
            get: { store.bench.machines.indices.contains(index) ? store.bench.machines[index][keyPath: keyPath] : MachineProfile(name: "")[keyPath: keyPath] },
            set: { if store.bench.machines.indices.contains(index) { store.bench.machines[index][keyPath: keyPath] = $0 } }
        )
    }

    private func form(_ index: Int) -> some View {
        let machine = store.bench.machines[index]
        return Form {
            UnitSwitchRow(unit: Binding(get: { unit }, set: { unitRaw = $0.rawValue }))
            Section {
                TextField("Name", text: binding(index, \.name))
                    .font(.headline)
                    .accessibilityIdentifier("machine-name")
                Picker("Type", selection: binding(index, \.type)) {
                    ForEach(MachineType.allCases) { Text($0.title).tag($0) }
                }
                HStack {
                    Text("Spindle taper")
                    Spacer()
                    TextField("CAT40", text: binding(index, \.spindleTaper))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 120)
                    Menu {
                        ForEach(MachineText.tapers, id: \.self) { taper in
                            Button(taper) { store.bench.machines[index].spindleTaper = taper }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                    }
                }
            } header: {
                SectionTitle("Machine")
            }
            Section {
                NumberField(title: "Min RPM", unit: "RPM", value: binding(index, \.minRPM), digits: 0)
                NumberField(title: "Max RPM", unit: "RPM", value: binding(index, \.limits.maxRPM), digits: 0)
                NumberField(title: "Max feed", unit: unit.feedUnit,
                            value: FeedsUnits.length(binding(index, \.maxIPM), unit), digits: unit == .metric ? 0 : 1)
            } header: {
                SectionTitle("Speed and feed")
            } footer: {
                Text("Max feed is the cutting feed (G1) the machine or your post allows, not rapid.")
            }
            Section {
                NumberField(title: "Power", unit: FeedsUnits.powerUnit(unit),
                            value: FeedsUnits.scaled(binding(index, \.limits.maxHorsepower), unit == .metric ? FeedsSpeedsMath.horsepowerToKilowatts : 1),
                            digits: 1)
                NumberField(title: "Peak torque", unit: MachineText.torqueUnit(unit),
                            value: FeedsUnits.scaled(binding(index, \.peakTorque), unit == .metric ? SpindlePower.newtonMetersPerFootPound : 1),
                            digits: 0)
                NumberField(title: "Peak torque to", unit: "RPM", value: binding(index, \.peakTorqueRPM), digits: 0)
            } header: {
                SectionTitle("Spindle")
            } footer: {
                Text("Peak torque holds up to its RPM; above that the spindle gives its rated power. Leave the torque RPM at 0 if you don't know it. Low RPM cuts are checked against torque, fast ones against power.")
            }
            Section {
                NumberField(title: "X", unit: unit.lengthUnit, value: FeedsUnits.length(binding(index, \.travelX), unit), digits: unit == .metric ? 0 : 2)
                NumberField(title: "Y", unit: unit.lengthUnit, value: FeedsUnits.length(binding(index, \.travelY), unit), digits: unit == .metric ? 0 : 2)
                NumberField(title: "Z", unit: unit.lengthUnit, value: FeedsUnits.length(binding(index, \.travelZ), unit), digits: unit == .metric ? 0 : 2)
            } header: {
                SectionTitle("Travel")
            }
            Section {
                TextField("Control, coolant, quirks", text: binding(index, \.notes), axis: .vertical)
                    .lineLimit(3...6)
            } header: {
                SectionTitle("Notes")
            }
            Section {
                Button(inUse(machine) ? "In use on Speed & Feed" : "Use on Speed & Feed") {
                    let kind = SpeedFeedMachineKind.of(machine.type)
                    store.speedFeed.kind = kind
                    store.speedFeed.machineID = machine.id
                    store.bench.selectedMachineID = machine.id
                }
                .disabled(inUse(machine))
                if store.defaultSpec(for: machine.id) != nil {
                    Button("Restore default specs") { confirmRestore = true }
                        .accessibilityIdentifier("restore-machine-specs")
                }
                Button("Delete machine", role: .destructive) { confirmDelete = true }
                    .accessibilityIdentifier("delete-machine")
            } footer: {
                if store.defaultSpec(for: machine.id) != nil {
                    Text("This machine started with specs from your manuals and machine backups. Restore puts them back; the name stays.")
                }
            }
        }
    }
}

enum MachineText {
    static let tapers = ["CAT40", "CAT50", "BT30", "BT40", "BT50", "HSK63A", "HSK100A", "R8", "NMTB40", "ER collet", "5C collet", "Chuck"]

    static func torqueUnit(_ unit: UnitSystem) -> String { unit == .metric ? "N·m" : "ft-lb" }

    static func torque(_ footPounds: Double, _ unit: UnitSystem) -> String {
        let value = unit == .metric ? footPounds * SpindlePower.newtonMetersPerFootPound : footPounds
        return ShopFormat.trimmed(value, maxDigits: 1, minDigits: 0, locale: .current)
    }

    static func feed(_ ipm: Double, _ unit: UnitSystem) -> String {
        unit == .metric
            ? ShopFormat.integerGrouped(Int((ipm * ShopMath.millimetersPerInch).rounded()))
            : ShopFormat.fixed(ipm, fractionDigits: 1, locale: .current)
    }

    /// The list subtitle: type, then up to two specs, such as "VMC · 20,000 rpm · 787 ipm".
    static func summary(_ machine: MachineProfile, unit: UnitSystem) -> String {
        var specs: [String] = []
        if machine.limits.maxRPM > 0 { specs.append("\(ShopFormat.integerGrouped(Int(machine.limits.maxRPM))) rpm") }
        if machine.maxIPM > 0 {
            let value = unit == .metric ? machine.maxIPM * ShopMath.millimetersPerInch : machine.maxIPM
            specs.append("\(ShopFormat.integerGrouped(Int(value.rounded()))) \(unit == .metric ? "mm/min" : "ipm")")
        }
        if machine.limits.maxHorsepower > 0 {
            let power = unit == .metric ? machine.limits.maxHorsepower * FeedsSpeedsMath.horsepowerToKilowatts : machine.limits.maxHorsepower
            specs.append("\(ShopFormat.trimmed(power, maxDigits: 1, minDigits: 0, locale: .current)) \(FeedsUnits.powerUnit(unit))")
        }
        if !machine.spindleTaper.isEmpty { specs.append(machine.spindleTaper) }
        return ([machine.type.title] + specs.prefix(2)).joined(separator: " · ")
    }
}

// MARK: - Manufacturers

/// The Manufacturers list in Library, also opened from the tool's Manufacturer picker: the list the tool Manufacturer picker shows. Renaming updates every tool with that name.
struct ManufacturersView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var store = FeedsStore.shared
    @Query private var tools: [SDTool]
    @State private var newName = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var pendingDelete: String?
    @State private var importing = false
    @State private var exporting = false

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("New manufacturer", text: $newName)
                        .accessibilityIdentifier("new-manufacturer")
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("add-manufacturer")
                }
            }
            Section {
                if store.manufacturers.isEmpty {
                    Text("No manufacturers yet.")
                        .foregroundStyle(Theme.secondary)
                }
                ForEach(store.manufacturers, id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        let count = toolCount(name)
                        if count > 0 {
                            Text(count == 1 ? "1 tool" : "\(count) tools")
                                .font(.caption)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    .accessibilityIdentifier("manufacturer-\(name)")
                    .swipeActions {
                        Button("Delete", role: .destructive) { pendingDelete = name }
                        Button("Rename") {
                            renameText = name
                            renaming = name
                        }
                        .tint(Theme.blue)
                    }
                    .contextMenu {
                        Button("Rename") {
                            renameText = name
                            renaming = name
                        }
                        Button("Delete", role: .destructive) { pendingDelete = name }
                    }
                }
            } footer: {
                Text("Swipe left on a name to rename or delete it. Renaming changes it on every tool.")
            }
        }
        .navigationTitle("Manufacturers")
        .dataTransfer(.manufacturers, importing: $importing, exporting: $exporting)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MoreMenu(identifier: "manufacturers-more") {
                    TransferMenuItems(noun: "manufacturers", importing: $importing, exporting: $exporting)
                }
            }
        }
        .task { store.absorbManufacturers(tools.map(\.maker)) }
        .alert("Rename manufacturer", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Rename") { rename() }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete this manufacturer?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            let count = pendingDelete.map(toolCount) ?? 0
            Text(count == 0 ? "It is not on any tool." : "It is cleared from \(count == 1 ? "1 tool" : "\(count) tools"). The tools stay.")
        }
    }

    private func toolCount(_ name: String) -> Int {
        tools.filter { $0.maker.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(name) == .orderedSame }.count
    }

    private func add() {
        store.addManufacturer(newName)
        newName = ""
    }

    private func rename() {
        guard let old = renaming else { return }
        renaming = nil
        let next = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !next.isEmpty, next != old else { return }
        for tool in tools where tool.maker.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(old) == .orderedSame {
            tool.maker = next
        }
        context.saveOrReport()
        store.manufacturers = ManufacturerList.normalized(store.manufacturers.filter { $0 != old } + [next])
        if store.speedFeed.manufacturer == old { store.speedFeed.manufacturer = next }
    }

    private func delete() {
        guard let name = pendingDelete else { return }
        pendingDelete = nil
        for tool in tools where tool.maker.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(name) == .orderedSame {
            tool.maker = ""
        }
        context.saveOrReport()
        store.manufacturers.removeAll { $0 == name }
        if store.speedFeed.manufacturer == name { store.speedFeed.manufacturer = "" }
    }
}

/// The tool editor's Manufacturer row: opens a list to pick from, with "Add new" at the top.
struct ManufacturerPickerRow: View {
    @Binding var maker: String

    var body: some View {
        NavigationLink {
            ManufacturerChooser(maker: $maker)
        } label: {
            LabeledContent("Manufacturer", value: maker.isEmpty ? "None" : maker)
        }
        .accessibilityIdentifier("tool-manufacturer")
    }
}

struct ManufacturerChooser: View {
    @ObservedObject private var store = FeedsStore.shared
    @Environment(\.dismiss) private var dismiss
    @Binding var maker: String
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Add new manufacturer", text: $newName)
                        .accessibilityIdentifier("new-manufacturer")
                        .onSubmit(addAndPick)
                    Button("Add", action: addAndPick)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("add-manufacturer")
                }
            }
            Section {
                row("None", value: "")
                ForEach(store.manufacturers, id: \.self) { name in
                    row(name, value: name)
                }
            }
            Section {
                NavigationLink("Manage manufacturers") { ManufacturersView() }
                    .accessibilityIdentifier("manage-manufacturers")
            } footer: {
                Text("Rename or delete names. A rename changes it on every tool.")
            }
        }
        .navigationTitle("Manufacturer")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, value: String) -> some View {
        Button {
            maker = value
            dismiss()
        } label: {
            HStack {
                Text(title).foregroundStyle(Theme.label)
                Spacer()
                if maker.caseInsensitiveCompare(value) == .orderedSame {
                    Image(systemName: "checkmark").foregroundStyle(Theme.blue)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pick-manufacturer-\(title)")
    }

    private func addAndPick() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        store.addManufacturer(name)
        maker = store.manufacturers.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name
        newName = ""
        dismiss()
    }
}
