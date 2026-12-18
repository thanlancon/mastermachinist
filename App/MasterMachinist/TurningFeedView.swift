import SwiftUI
import MachinistCore

// MARK: - Turning

/// Speeds and feeds for a lathe: pick a lathe, a material from the Materials list, the insert, and rough or finish.
/// Type the part diameter and depth of cut; RPM, feed rate, power, cut time, and finish follow. Every speed and feed
/// can be typed over; the button beside it puts the calculated value back.
struct TurningFeedScreen: View {
    @ObservedObject private var store = FeedsStore.shared
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var state: TurningState { store.turning }
    private var machine: MachineProfile? { store.machine(id: state.machineID) }
    private var material: CutMaterial { store.book.material(id: state.materialID) ?? store.book.materials[0] }
    private var lengthFactor: Double { unit == .metric ? ShopMath.millimetersPerInch : 1 }
    private var speedFactor: Double { unit == .metric ? ShopMath.metersPerFoot : 1 }

    /// Lathes first, then every other machine, each A to Z.
    private var orderedMachines: [MachineProfile] {
        let sorted = store.bench.machines.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return sorted.filter { $0.type == .lathe } + sorted.filter { $0.type != .lathe }
    }

    private var input: TurningInput {
        TurningInput.starting(material: material.values, insert: state.insert, operation: state.operation,
                              diameter: state.diameter, lengthOfCut: state.lengthOfCut, noseRadius: state.noseRadius)
    }

    private var result: TurningResult? {
        TurningMath.solve(input: input, machine: machine, manual: state.manual)
    }

    var body: some View {
        Form {
            UnitSwitchRow(unit: Binding(get: { unit }, set: { unitRaw = $0.rawValue }))
            machineSection
            materialSection
            cutSection
            if let result {
                resultSection(result)
                loadSection(result)
                programSection(result)
            }
            Section {
                Text("Surface speed and feed start from the Materials list turning values. Finish runs 20% faster and at half the feed. RPM is worked out at the start diameter. \(ShopCopy.disclaimer)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Turning")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.endEditing() }
                    .accessibilityIdentifier("keyboard-done")
            }
        }
        .onAppear(perform: fixPicks)
    }

    /// Picks the first lathe the first time, and drops a machine or material that no longer exists.
    private func fixPicks() {
        var next = store.turning
        if let id = next.machineID, store.machine(id: id) == nil { next.machineID = nil }
        if !next.machinePicked {
            next.machineID = orderedMachines.first { $0.type == .lathe }?.id
            next.machinePicked = true
        }
        if store.book.material(id: next.materialID) == nil, let first = store.book.materials.first {
            next.materialID = first.id
            next.manual = TurningManual()
        }
        if next != store.turning { store.turning = next }
    }

    private func edit(_ change: (inout TurningManual) -> Void) {
        var manual = store.turning.manual
        change(&manual)
        store.turning.manual = manual
    }

    /// Changes a pick that sets new starting values, and drops what was typed.
    private func pick(_ change: (inout TurningState) -> Void) {
        var next = store.turning
        change(&next)
        next.manual = TurningManual()
        store.turning = next
    }

    // MARK: Picks

    private var machineSection: some View {
        Section {
            Picker("Machine", selection: Binding(
                get: { state.machineID ?? "" },
                set: { id in
                    store.turning.machineID = id.isEmpty ? nil : id
                    store.turning.machinePicked = true
                }
            )) {
                Text("No machine").tag("")
                ForEach(orderedMachines) { machine in
                    Text(machine.name.isEmpty ? "Untitled machine" : machine.name).tag(machine.id)
                }
            }
            .accessibilityIdentifier("tf-machine")
            if let machine {
                Text(MachineText.summary(machine, unit: unit))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        } header: {
            SectionTitle("1. Lathe")
        } footer: {
            if !store.bench.machines.contains(where: { $0.type == .lathe }) {
                Text("Add a lathe in Library > Machines to fit the numbers to it.")
            } else if let machine, machine.type != .lathe {
                Text("\(machine.name) is not a lathe.")
            }
        }
    }

    private var materialSection: some View {
        let groups = materialGroups
        return Section {
            Picker("Material", selection: Binding(
                get: { state.materialID },
                set: { id in pick { $0.materialID = id } }
            )) {
                ForEach(groups, id: \.0) { group, materials in
                    Section(group) {
                        ForEach(materials) { material in
                            Text(material.values.name).tag(material.id)
                        }
                    }
                }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("tf-material")
            Picker("Insert", selection: Binding(
                get: { state.insert },
                set: { insert in pick { $0.insert = insert } }
            )) {
                ForEach(CutToolMaterial.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("tf-insert")
        } header: {
            SectionTitle("2. Material and insert")
        } footer: {
            Text("Edit the turning speed and feed in Library > Materials.")
        }
    }

    /// The Materials list in its groups, in list order.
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

    private var cutSection: some View {
        Section {
            Picker("Pass", selection: Binding(
                get: { state.operation },
                set: { operation in pick { $0.operation = operation } }
            )) {
                ForEach(TurningOperation.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("tf-operation")
            NumberField(title: "Diameter", unit: unit.lengthUnit,
                        value: lengthBinding(\.diameter), digits: ShopFormat.lengthDigits(unit), fixed: true)
            MachineFeedField(
                title: "Depth of cut", unit: "\(unit.lengthUnit)/side",
                value: (result?.depthOfCut ?? input.depthOfCut) * lengthFactor, digits: ShopFormat.lengthDigits(unit),
                manual: state.manual.depthOfCut != nil, reference: nil, key: "tf-doc",
                onEdit: { value in edit { $0.depthOfCut = value / lengthFactor } },
                onRecalc: { edit { $0.depthOfCut = nil } }
            )
            NumberField(title: "Length of cut", unit: unit.lengthUnit,
                        value: lengthBinding(\.lengthOfCut), digits: ShopFormat.lengthDigits(unit), fixed: true)
            NumberField(title: "Nose radius", unit: unit.lengthUnit,
                        value: lengthBinding(\.noseRadius), digits: ShopFormat.lengthDigits(unit), fixed: true)
        } header: {
            SectionTitle("3. Cut")
        } footer: {
            Text("Diameter is the part where the cut starts. Length of cut gives the cut time; nose radius gives the finish. Leave either at 0 to skip it.")
        }
    }

    private func lengthBinding(_ keyPath: WritableKeyPath<TurningState, Double>) -> Binding<Double> {
        Binding(
            get: { store.turning[keyPath: keyPath] * lengthFactor },
            set: { store.turning[keyPath: keyPath] = max(0, $0 / lengthFactor) }
        )
    }

    // MARK: Results

    private func resultSection(_ result: TurningResult) -> some View {
        let manual = state.manual
        return Section {
            if !result.limitedBy.isEmpty {
                Label("Limited by machine: \(result.limitedBy.map(\.title).joined(separator: ", "))", systemImage: "gauge.with.dots.needle.bottom.50percent")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("tf-limited")
            }
            MachineFeedField(
                title: "Surface speed", unit: unit.surfaceUnit,
                value: (manual.rpm == nil ? result.targetSurfaceFeetPerMinute : result.surfaceFeetPerMinute) * speedFactor,
                digits: 0,
                manual: manual.surfaceFeetPerMinute != nil && manual.rpm == nil,
                reference: manual.rpm == nil && abs(result.surfaceFeetPerMinute - result.targetSurfaceFeetPerMinute) > 0.5
                    ? "Runs at \(ShopFormat.surface(result.surfaceFeetPerMinute, unit: unit, locale: .current)) \(unit.surfaceUnit) at this diameter"
                    : nil,
                key: "tf-sfm",
                onEdit: { value in edit { $0.surfaceFeetPerMinute = value / speedFactor; $0.rpm = nil } },
                onRecalc: { edit { $0.surfaceFeetPerMinute = nil; $0.rpm = nil } }
            )
            MachineFeedField(
                title: "RPM", unit: "RPM", value: result.rpm, digits: 0, manual: manual.rpm != nil,
                reference: abs(result.materialRPM - result.rpm) > 0.5
                    ? "Material: \(ShopFormat.integerGrouped(Int(result.materialRPM.rounded()))) RPM"
                    : nil,
                key: "tf-rpm",
                onEdit: { value in edit { $0.rpm = value } },
                onRecalc: { edit { $0.rpm = nil } }
            )
            MachineFeedField(
                title: "Feed/rev", unit: unit.revolutionUnit,
                value: result.feedPerRev * lengthFactor, digits: unit == .metric ? 3 : 4, manual: manual.feedPerRev != nil,
                reference: abs(result.materialFeedPerRev - result.feedPerRev) > 1e-6
                    ? "Material: \(FeedsUnits.chip(result.materialFeedPerRev, unit)) \(unit.revolutionUnit)"
                    : nil,
                key: "tf-ipr",
                onEdit: { value in edit { $0.feedPerRev = value / lengthFactor } },
                onRecalc: { edit { $0.feedPerRev = nil } }
            )
            ValueRow(title: "Feed", value: "\(ShopFormat.feed(result.feedRate, unit: unit, locale: .current)) \(unit.feedUnit)")
                .accessibilityIdentifier("tf-feed")
            if result.finishDiameter > 0, manual.rpm == nil, result.finishRPM > result.rpm + 0.5 {
                ValueRow(title: "RPM at \(ShopFormat.length(result.finishDiameter, unit: unit, locale: .current)) \(unit.lengthUnit)",
                         value: finishRPMText(result))
            }
            ForEach(result.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Button {
                store.turning.manual = TurningManual()
            } label: {
                Label("Reset all to calculated", systemImage: "arrow.counterclockwise")
            }
            .disabled(manual.isEmpty)
            .accessibilityIdentifier("tf-reset")
        } header: {
            SectionTitle("Speeds and feeds")
        } footer: {
            Text(machine == nil
                 ? "Pick a lathe to fit these to its limits. Type over any number; the circle arrow beside it puts the calculated value back."
                 : "Fitted to the lathe. When RPM is held at the max, feed per rev stays and the surface speed drops. Type over any number; the circle arrow beside it puts the calculated value back.")
        }
    }

    /// What G96 climbs to at the end of the pass, held at the machine's max RPM.
    private func finishRPMText(_ result: TurningResult) -> String {
        let maxRPM = machine?.limits.maxRPM ?? 0
        if maxRPM > 0, result.finishRPM > maxRPM {
            return "\(ShopFormat.integerGrouped(Int(maxRPM.rounded()))) (max)"
        }
        return ShopFormat.integerGrouped(Int(result.finishRPM.rounded()))
    }

    private func loadSection(_ result: TurningResult) -> some View {
        Section {
            ValueRow(title: "Removal", value: "\(FeedsUnits.removal(result.removalRate, unit)) \(FeedsUnits.removalUnit(unit))")
            if let hp = result.horsepower {
                ValueRow(title: "Power", value: loadText(FeedsUnits.power(hp, unit), result.availableHorsepower.map { FeedsUnits.power($0, unit) }, FeedsUnits.powerUnit(unit)))
                    .accessibilityIdentifier("tf-power")
                if let torque = result.torque {
                    ValueRow(title: "Torque", value: loadText(MachineText.torque(torque, unit), result.availableTorque.map { MachineText.torque($0, unit) }, MachineText.torqueUnit(unit)))
                }
            }
            if let minutes = result.cutMinutes {
                ValueRow(title: "Cut time", value: Self.time(minutes))
                    .accessibilityIdentifier("tf-time")
            }
            if let ra = result.roughnessRa {
                ValueRow(title: "Finish (Ra)", value: unit == .metric
                         ? "\(ShopFormat.fixed(ra * 25_400, fractionDigits: 2, locale: .current)) µm"
                         : "\(ShopFormat.fixed(ra * 1_000_000, fractionDigits: 0, locale: .current)) µin")
                    .accessibilityIdentifier("tf-finish")
            }
        } header: {
            SectionTitle("Load and finish")
        } footer: {
            Text("Cut time is one pass at this feed. Finish is the theoretical Ra from feed and nose radius (f² ÷ 32r); real finish is usually a little rougher.")
        }
    }

    private func programSection(_ result: TurningResult) -> some View {
        Section {
            CopyableCode(text: TurningMath.program(result: result, machine: machine, unit: unit, fixedRPM: state.manual.rpm != nil),
                         identifier: "tf-copy")
        } header: {
            SectionTitle("Program")
        } footer: {
            Text(state.manual.rpm != nil
                 ? "G97 runs the typed RPM. G99 feeds per rev."
                 : "G50 caps the RPM at the lathe's max, G96 holds the surface speed as the diameter gets smaller, G99 feeds per rev.")
        }
    }

    private func loadText(_ needed: String, _ available: String?, _ unitText: String) -> String {
        if let available { return "\(needed) of \(available) \(unitText)" }
        return "\(needed) \(unitText)"
    }

    /// 0:45 min, or 1 h 05 min.
    static func time(_ minutes: Double) -> String {
        let seconds = Int((minutes * 60).rounded())
        if seconds >= 3600 {
            return String(format: "%d h %02d min", seconds / 3600, (seconds % 3600) / 60)
        }
        return String(format: "%d:%02d min", seconds / 60, seconds % 60)
    }
}
