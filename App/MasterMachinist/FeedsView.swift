import SwiftUI
import SwiftData
import UIKit
import MachinistCore

/// Marks a material value that differs from its default.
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
    @State private var importing = false
    @State private var exporting = false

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
                Section {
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
                                        Text("\(ShopFormat.surface(material.values.millCarbideSFM, unit: unit, locale: .current)) \(unit == .inch ? "sfm" : "m/min") carbide" + (material.values.hardness.isEmpty ? "" : " · \(material.values.hardness)"))
                                            .font(.footnote)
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
                } header: {
                    SectionTitle(group)
                }
            }
            Section {
                Button("Restore every material", role: .destructive) {
                    confirmRestoreAll = true
                }
                .disabled(!store.book.materials.contains { $0.isModified })
            } footer: {
                Text(browsing
                     ? "Tap a material to see or edit its values. These are the same materials Speed & Feed uses, so a change here shows there too. Tap + for a new material; it starts as a copy of the one picked in Feeds."
                     : "Tap a material to use it, or the sliders to edit its values. Tap + for a new material; it starts as a copy of the current one.")
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search materials")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if browsing {
                    MoreMenu(identifier: "materials-more") {
                        TransferMenuItems(noun: "materials", importing: $importing, exporting: $exporting)
                    }
                }
                Button {
                    let base = store.currentMaterial.values
                    openedEditor = store.book.addCustom(from: base, name: "My \(base.name)")
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New material")
                .accessibilityIdentifier("feeds-new-material")
            }
        }
        .navigationTitle("Materials")
        .dataTransfer(.materials, importing: $importing, exporting: $exporting)
        .navigationDestination(item: $openedEditor) { id in
            CutMaterialEditor(materialID: id).backLink("Materials")
        }
        .confirmationDialog("Restore every material?", isPresented: $confirmRestoreAll, titleVisibility: .visible) {
            Button("Restore all", role: .destructive) { store.book.restoreAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every edited value goes back to its default. Your own materials stay, back as they were made.")
        }
    }
}

// MARK: - Library materials

/// The Library tab's Materials sub menu: the Feeds material list on its own, to look over and edit.
struct LibraryMaterialsScreen: View {
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    var body: some View {
        MaterialPickerView(unit: UnitSystem(rawValue: unitRaw) ?? .inch, browsing: true)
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
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.endEditing() }
                    .accessibilityIdentifier("keyboard-done")
            }
        }
    }

    private func form(_ material: CutMaterial) -> some View {
        let values = store.values(for: materialID)
        let defaults = material.defaults
        return Form {
            UnitSwitchRow(unit: Binding(get: { unit }, set: { unitRaw = $0.rawValue }))
            Section {
                textRow("Name", values.name, defaults.name)
                if material.isCustom {
                    textRow("Group", values.group, defaults.group)
                }
                textRow("Hardness", values.hardness, defaults.hardness)
            } header: {
                SectionTitle("Material")
            }
            Section {
                field("Carbide speed", .millCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .millHSSSFM, values, defaults, kind: .speed)
                field("Chip load at \(unit == .inch ? "1/2 in" : "12.7 mm")", .millChipAtHalfInch, values, defaults, kind: .chip)
            } header: {
                SectionTitle("Milling")
            }
            Section {
                field("Carbide speed", .drillCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .drillHSSSFM, values, defaults, kind: .speed)
                field("Feed/rev at \(unit == .inch ? "1/2 in" : "12.7 mm")", .drillFeedAtHalfInch, values, defaults, kind: .feedPerRev)
            } header: {
                SectionTitle("Drilling")
            }
            Section {
                field("Tap speed", .tapSFM, values, defaults, kind: .speed)
            } header: {
                SectionTitle("Tapping")
            } footer: {
                Text("For an HSS tap. 0 means tapping is not advised.")
            }
            Section {
                field("Carbide speed", .turnCarbideSFM, values, defaults, kind: .speed)
                field("HSS speed", .turnHSSSFM, values, defaults, kind: .speed)
                field("Feed/rev", .turnFeed, values, defaults, kind: .feedPerRev)
            } header: {
                SectionTitle("Turning")
            }
            Section {
                field("Unit power", .unitPower, values, defaults, kind: .power)
            } header: {
                SectionTitle("Power")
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
                SectionTitle("Tips")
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

/// Closes the keyboard.
enum Keyboard {
    @MainActor static func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
