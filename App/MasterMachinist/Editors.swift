import SwiftUI
import SwiftData
import MachinistCore

final class ToolEditorModel: ObservableObject {
    let original: ToolSnapshot
    @Published var name: String
    @Published var toolNumber: String
    @Published var maker: String
    @Published var notes: String
    @Published var kind: ToolKind
    @Published var isFavorite: Bool
    @Published var unit: UnitSystem
    @Published var diameter: Double
    @Published var flutes: Int
    @Published var coating: String
    @Published var customCoating: String
    @Published var doc: Double
    @Published var woc: Double
    @Published var pointAngle: Double
    @Published var customAngle: Bool
    @Published var peck: Double
    @Published var thread: String
    @Published var tpi: Double
    @Published var major: Double
    @Published var pitch: Double
    @Published var includesCut: Bool
    @Published var includesForm: Bool
    @Published var cutDrill: Double
    @Published var cutPercent: Double
    @Published var cutName: String
    @Published var formDrill: Double
    @Published var formPercent: Double
    @Published var formName: String
    /// The Settings default. A saved tool keeps a unit override only when the editor differs from this.
    let preferredUnit: UnitSystem

    init(tool: SDTool?, defaultUnit: UnitSystem, initialKind: ToolKind = .endMill) {
        let snapshot = tool?.snapshot() ?? ToolSnapshot(id: UUID(), kind: initialKind, name: "")
        original = snapshot
        preferredUnit = defaultUnit
        let unit = snapshot.unitOverride ?? defaultUnit
        self.unit = unit
        name = snapshot.name
        toolNumber = snapshot.toolNumber
        maker = snapshot.maker
        notes = snapshot.notes
        kind = snapshot.kind
        isFavorite = snapshot.isFavorite
        diameter = Self.length(snapshot.diameterInches, unit: unit)
        flutes = max(snapshot.fluteCount, snapshot.kind == .endMill ? 2 : 0)
        if MaterialCatalog.coatings.contains(snapshot.coating) || snapshot.coating.isEmpty {
            coating = snapshot.coating.isEmpty ? "Uncoated" : snapshot.coating
            customCoating = ""
        } else {
            coating = "Custom"
            customCoating = snapshot.coating
        }
        doc = Self.length(snapshot.depthOfCutInches, unit: unit)
        woc = Self.length(snapshot.widthOfCutInches, unit: unit)
        if snapshot.pointAngleDegrees == 118 || snapshot.pointAngleDegrees == 135 || snapshot.pointAngleDegrees == 0 {
            pointAngle = snapshot.pointAngleDegrees == 0 ? 118 : snapshot.pointAngleDegrees
            customAngle = false
        } else {
            pointAngle = snapshot.pointAngleDegrees
            customAngle = true
        }
        peck = Self.length(snapshot.peckInches, unit: unit)
        thread = snapshot.threadDesignation
        tpi = snapshot.threadsPerInch
        major = Self.length(snapshot.majorDiameterInches, unit: unit)
        pitch = Self.length(snapshot.pitchInches, unit: unit)
        includesCut = snapshot.kind == .tap ? snapshot.includesCut || tool == nil : snapshot.includesCut
        includesForm = snapshot.includesForm
        cutDrill = Self.length(snapshot.cutDrillInches ?? 0, unit: unit)
        formDrill = Self.length(snapshot.formDrillInches ?? 0, unit: unit)
        cutName = snapshot.cutDrillName
        formName = snapshot.formDrillName
        cutPercent = 0
        formPercent = 0
        if let drill = snapshot.cutDrillInches {
            cutPercent = ShopMath.percentOfThread(major: snapshot.majorDiameterInches, pitch: snapshot.pitchInches, drill: drill, style: .cut) ?? 75
        } else if snapshot.kind == .tap {
            cutPercent = 75
        }
        if let drill = snapshot.formDrillInches {
            formPercent = ShopMath.percentOfThread(major: snapshot.majorDiameterInches, pitch: snapshot.pitchInches, drill: drill, style: .form) ?? 65
        } else if snapshot.kind == .tap {
            formPercent = 65
        }
    }

    static func length(_ inches: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.millimeters(inches: inches) : inches
    }

    static func inches(_ value: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.inches(millimeters: value) : value
    }

    var family: DrillFamily { unit == .metric ? .metric : .inch }
    var lengthUnit: String { unit.lengthUnit }

    func changeUnit(to newUnit: UnitSystem) {
        guard newUnit != unit else { return }
        func convert(_ value: Double) -> Double {
            let inches = Self.inches(value, unit: unit)
            return Self.length(inches, unit: newUnit)
        }
        diameter = convert(diameter)
        doc = convert(doc)
        woc = convert(woc)
        peck = convert(peck)
        major = convert(major)
        pitch = convert(pitch)
        cutDrill = convert(cutDrill)
        formDrill = convert(formDrill)
        unit = newUnit
    }

    func editedTPI() {
        guard tpi > 0 else { return }
        let inches = 1 / tpi
        pitch = Self.length(inches, unit: unit)
        editedPercent(style: .cut)
        editedPercent(style: .form)
    }

    func editedPitch() {
        let inches = Self.inches(pitch, unit: unit)
        if inches > 0 { tpi = 1 / inches }
        editedPercent(style: .cut)
        editedPercent(style: .form)
    }

    func editedPercent(style: TapStyle, preferChart: Bool = true) {
        let majorIn = Self.inches(major, unit: unit)
        let pitchIn = Self.inches(pitch, unit: unit)
        let percent = style == .cut ? cutPercent : formPercent
        guard let seeded = TapChart.seededDrill(
            majorInches: majorIn,
            pitchInches: pitchIn,
            style: style,
            targetPercent: percent,
            family: family,
            preferChart: preferChart
        ) else { return }
        let shown = Self.length(seeded.inches, unit: unit)
        if style == .cut {
            cutDrill = shown
            cutName = seeded.name
            cutPercent = seeded.percent
        } else {
            formDrill = shown
            formName = seeded.name
            formPercent = seeded.percent
        }
    }

    func editedDrill(style: TapStyle) {
        let majorIn = Self.inches(major, unit: unit)
        let pitchIn = Self.inches(pitch, unit: unit)
        let shown = style == .cut ? cutDrill : formDrill
        let drill = Self.inches(shown, unit: unit)
        let name = DrillCatalog.label(forInches: drill, family: family)
        let percent = ShopMath.percentOfThread(major: majorIn, pitch: pitchIn, drill: drill, style: style) ?? 0
        if style == .cut {
            cutPercent = percent
            cutName = name
        } else {
            formPercent = percent
            formName = name
        }
    }

    /// Fills the tap from a tap chart row: thread, major, pitch, and its 75% cut drill.
    func pickTap(_ row: TapChartRow) {
        let newUnit: UnitSystem = row.family == .metric ? .metric : .inch
        if newUnit != unit { changeUnit(to: newUnit) }
        thread = row.designation
        major = Self.length(row.majorInches, unit: unit)
        pitch = Self.length(row.pitchInches, unit: unit)
        tpi = row.pitchInches > 0 ? 1 / row.pitchInches : 0
        includesCut = true
        cutDrill = Self.length(row.drill.inches, unit: unit)
        cutName = row.drill.name
        cutPercent = row.actualPercent
        if includesForm { editedPercent(style: .form) }
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = row.designation }
    }

    /// Sets a drill or end mill diameter from a list.
    func pickDiameter(_ size: DrillSize, suffix: String) {
        diameter = Self.length(size.inches, unit: unit)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = "\(size.name) \(suffix)" }
    }

    func seedTapStyle(_ style: TapStyle) {
        if style == .cut {
            if cutPercent <= 0 { cutPercent = 75 }
        } else if formPercent <= 0 {
            formPercent = 65
        }
        if major > 0, pitch > 0 {
            editedPercent(style: style)
        }
    }

    func snapshot() -> ToolSnapshot {
        var copy = original
        copy.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.toolNumber = toolNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.maker = maker.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.notes = notes
        copy.kind = kind
        copy.isFavorite = isFavorite
        copy.unitOverride = unit == preferredUnit ? nil : unit
        copy.diameterInches = Self.inches(diameter, unit: unit)
        copy.fluteCount = flutes
        copy.coating = coating == "Custom" ? customCoating : (coating == "Uncoated" ? "Uncoated" : coating)
        copy.depthOfCutInches = Self.inches(doc, unit: unit)
        copy.widthOfCutInches = Self.inches(woc, unit: unit)
        copy.pointAngleDegrees = pointAngle
        copy.peckInches = Self.inches(peck, unit: unit)
        copy.threadDesignation = thread.trimmingCharacters(in: .whitespacesAndNewlines)
        let pitchInches = Self.inches(pitch, unit: unit)
        copy.pitchInches = pitchInches
        copy.threadsPerInch = pitchInches > 0 ? 1 / pitchInches : tpi
        copy.majorDiameterInches = Self.inches(major, unit: unit)
        copy.includesCut = kind == .tap ? includesCut : false
        copy.includesForm = kind == .tap ? includesForm : false
        if kind == .tap && includesCut && cutDrill > 0 {
            copy.cutDrillInches = Self.inches(cutDrill, unit: unit)
            copy.cutDrillName = cutName
        } else {
            copy.cutDrillInches = nil
            copy.cutDrillName = ""
        }
        if kind == .tap && includesForm && formDrill > 0 {
            copy.formDrillInches = Self.inches(formDrill, unit: unit)
            copy.formDrillName = formName
        } else {
            copy.formDrillInches = nil
            copy.formDrillName = ""
        }
        if copy.name.isEmpty, kind == .tap, !copy.threadDesignation.isEmpty {
            copy.name = copy.threadDesignation
        }
        copy.updatedAt = Timestamp.now()
        if copy.createdAt.isEmpty { copy.createdAt = copy.updatedAt }
        return copy
    }
}

struct ToolEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var tools: [SDTool]
    @Query private var preferences: [SDPreference]
    @StateObject private var model: ToolEditorModel
    var existingID: UUID?
    var onSaved: (UUID) -> Void

    init(existing: SDTool?, defaultUnit: UnitSystem, initialKind: ToolKind = .endMill, onSaved: @escaping (UUID) -> Void) {
        _model = StateObject(wrappedValue: ToolEditorModel(tool: existing, defaultUnit: defaultUnit, initialKind: initialKind))
        existingID = existing?.id
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tool") {
                    TextField("Name", text: $model.name)
                        .accessibilityIdentifier("tool-name")
                    TextField("Tool number", text: $model.toolNumber)
                    TextField("Maker", text: $model.maker)
                    Picker("Type", selection: $model.kind) {
                        ForEach(ToolKind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("tool-type")
                    .onChange(of: model.kind) { _, newKind in
                        if newKind == .tap {
                            if !model.includesCut && !model.includesForm {
                                model.includesCut = true
                            }
                            if model.includesCut { model.seedTapStyle(.cut) }
                            model.seedTapStyle(.form)
                        }
                        if newKind == .endMill && model.flutes < 1 {
                            model.flutes = 4
                        }
                    }
                    Toggle("Favorite", isOn: $model.isFavorite)
                    Picker("Units", selection: Binding(get: { model.unit }, set: { model.changeUnit(to: $0) })) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                }
                if model.kind == .endMill {
                    endMillSection
                } else if model.kind == .drill {
                    drillSection
                } else {
                    tapSection
                }
                Section("Notes") {
                    TextField("What worked, what to watch", text: $model.notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                if !issues.isEmpty {
                    Section {
                        ForEach(issues, id: \.self) { issue in
                            Text(issue).foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle(existingID == nil ? "New tool" : "Edit tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!issues.isEmpty)
                        .accessibilityIdentifier("save-tool")
                }
            }
        }
    }

    private var issues: [String] { LibraryText.toolIssues(model.snapshot()) }

    private var endMillSection: some View {
        Section("End mill") {
            NumberField(title: "Diameter", unit: model.lengthUnit, value: $model.diameter, digits: 4)
            ChooseSizeButton(
                title: "Choose a common size",
                listTitle: model.unit == .metric ? "Metric end mills" : "Inch end mills",
                sizes: model.unit == .metric ? EndMillSizes.metric : EndMillSizes.inch
            ) { model.pickDiameter($0, suffix: "end mill") }
            .accessibilityIdentifier("choose-endmill-size")
            Stepper("Flutes: \(model.flutes)", value: $model.flutes, in: 1...20)
            Picker("Coating", selection: $model.coating) {
                ForEach(MaterialCatalog.coatings, id: \.self) { Text($0).tag($0) }
                Text("Custom").tag("Custom")
            }
            if model.coating == "Custom" {
                TextField("Coating name", text: $model.customCoating)
            }
            NumberField(title: "DOC", unit: model.lengthUnit, value: $model.doc, digits: 4)
            NumberField(title: "WOC", unit: model.lengthUnit, value: $model.woc, digits: 4)
        }
    }

    private var drillSection: some View {
        Section("Drill") {
            NumberField(title: "Diameter", unit: model.lengthUnit, value: $model.diameter, digits: 4)
            ChooseDrillButton(metric: model.unit == .metric) { model.pickDiameter($0, suffix: "drill") }
                .accessibilityIdentifier("choose-drill-size")
            Picker("Point angle", selection: $model.pointAngle) {
                Text("118°").tag(118.0)
                Text("135°").tag(135.0)
            }
            .onChange(of: model.pointAngle) { _, _ in model.customAngle = false }
            Toggle("Custom angle", isOn: $model.customAngle)
            if model.customAngle {
                NumberField(title: "Angle", unit: "°", value: $model.pointAngle, digits: 1)
            }
            NumberField(title: "Peck", unit: model.lengthUnit, value: $model.peck, digits: 4)
        }
    }

    private var tapSection: some View {
        Section("Tap") {
            TextField("Thread, such as 1/4-20 or M8 × 1.25", text: $model.thread)
            ChooseTapButton(metric: model.unit == .metric) { model.pickTap($0) }
                .accessibilityIdentifier("choose-tap")
            NumberField(title: "Major Ø", unit: model.lengthUnit, value: $model.major, digits: 4) {
                model.editedPercent(style: .cut)
                model.editedPercent(style: .form)
            }
            if model.unit == .inch {
                NumberField(title: "TPI", unit: "tpi", value: $model.tpi, digits: 2) { model.editedTPI() }
            }
            NumberField(title: "Pitch", unit: model.lengthUnit, value: $model.pitch, digits: 4) { model.editedPitch() }
            Toggle("Cut tap", isOn: $model.includesCut)
                .onChange(of: model.includesCut) { _, on in
                    if on { model.seedTapStyle(.cut) }
                }
            if model.includesCut {
                NumberField(title: "Cut drill", unit: model.lengthUnit, value: $model.cutDrill, digits: 4) {
                    model.editedDrill(style: .cut)
                }
                NumberField(title: "Cut thread", unit: "%", value: $model.cutPercent, digits: 1) {
                    model.editedPercent(style: .cut, preferChart: false)
                }
                if !model.cutName.isEmpty {
                    Text(model.cutName).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            Toggle("Form tap", isOn: $model.includesForm)
                .onChange(of: model.includesForm) { _, on in
                    if on { model.seedTapStyle(.form) }
                }
            if model.includesForm {
                NumberField(title: "Form drill", unit: model.lengthUnit, value: $model.formDrill, digits: 4) {
                    model.editedDrill(style: .form)
                }
                NumberField(title: "Form thread", unit: "%", value: $model.formPercent, digits: 1) {
                    model.editedPercent(style: .form, preferChart: false)
                }
                if !model.formName.isEmpty {
                    Text(model.formName).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
        }
    }

    private func save() {
        let snapshot = model.snapshot()
        guard LibraryText.toolIssues(snapshot).isEmpty else { return }
        if let existingID, let existing = tools.first(where: { $0.id == existingID }) {
            existing.apply(snapshot)
            existing.updatedAt = Date()
            context.saveOrReport()
        } else {
            LibraryController.insert(snapshot, in: context)
            context.saveOrReport()
        }
        onSaved(snapshot.id)
        dismiss()
    }
}

final class MaterialEditorModel: ObservableObject {
    let materialID: UUID
    var group: String
    @Published var name: String
    @Published var notes: String
    @Published var unit: UnitSystem
    @Published var surface: Double
    @Published var rpm: Double
    @Published var chip: Double
    @Published var feed: Double
    private var inputs: CuttingInputs
    let kind: ToolKind
    let diameterInches: Double
    let flutes: Int
    let pitchInches: Double
    let majorInches: Double
    let tapStyle: TapStyle
    /// Tap only: a drill for this material instead of the tool's drill.
    @Published var useOwnDrill: Bool
    @Published var drill: Double
    @Published var drillName: String
    /// Helper only: type a thread % to set the nearest stock drill. Not saved.
    @Published var findPercent: Double

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem) {
        majorInches = tool.majorDiameterInches
        tapStyle = tool.includesCut || !tool.includesForm ? .cut : .form
        let toolDrill = tapStyle == .cut ? (tool.hasCutDrill ? tool.cutDrillInches : 0) : (tool.hasFormDrill ? tool.formDrillInches : 0)
        let toolDrillName = tapStyle == .cut ? tool.cutDrillName : tool.formDrillName
        useOwnDrill = existing?.hasDrill ?? false
        let startInches = (existing?.hasDrill ?? false) ? (existing?.drillInches ?? 0) : toolDrill
        drill = unit == .metric ? UnitConversion.millimeters(inches: startInches) : startInches
        drillName = (existing?.hasDrill ?? false) ? (existing?.drillName ?? "") : toolDrillName
        let startPercent = startInches > 0
            ? ShopMath.percentOfThread(major: tool.majorDiameterInches, pitch: tool.pitchInches, drill: startInches, style: tapStyle)
            : nil
        findPercent = startPercent.map { ($0 * 10).rounded() / 10 } ?? (tapStyle == .cut ? TapChart.cutTargetPercent : TapChart.formTargetPercent)
        materialID = existing?.id ?? UUID()
        group = existing?.groupName ?? ""
        name = existing?.name ?? ""
        notes = existing?.notes ?? ""
        self.unit = unit
        kind = tool.kind
        diameterInches = tool.cuttingDiameterInches
        flutes = tool.fluteCount
        pitchInches = tool.pitchInches
        inputs = CuttingInputs(
            surfaceFeetPerMinute: existing?.surfaceFeetPerMinute ?? 0,
            chipInches: existing?.chipInches ?? 0
        )
        surface = 0
        rpm = 0
        chip = 0
        feed = 0
        refresh(keeping: nil)
    }

    func pick(_ option: MaterialOption) {
        name = option.name
        group = option.group
    }

    var drillInches: Double {
        unit == .metric ? UnitConversion.inches(millimeters: drill) : drill
    }

    /// Thread percent for this material's drill, worked out from the tap's major and pitch.
    var drillPercent: Double? {
        guard drillInches > 0 else { return nil }
        return ShopMath.percentOfThread(major: majorInches, pitch: pitchInches, drill: drillInches, style: tapStyle)
    }

    func pickDrill(_ size: DrillSize) {
        drill = unit == .metric ? size.millimeters : size.inches
        drillName = size.name
        useOwnDrill = true
    }

    /// Sets the drill to the stock drill nearest the hole for findPercent.
    func typedPercent() {
        let family: DrillFamily = unit == .metric ? .metric : .inch
        guard findPercent > 0,
              let hole = ShopMath.drillDiameter(major: majorInches, pitch: pitchInches, percent: findPercent, style: tapStyle),
              hole > 0 else { return }
        let nearest = DrillCatalog.nearest(toInches: hole, family: family)
        drill = unit == .metric ? UnitConversion.millimeters(inches: nearest.inches) : nearest.inches
        drillName = nearest.name
    }

    func editedSurface() {
        inputs = CuttingMath.apply(.surfaceSpeed(surface, unit), kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        refresh(keeping: .surface)
    }

    func editedRPM() {
        inputs = CuttingMath.apply(.rpm(rpm), kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        refresh(keeping: .rpm)
    }

    func editedChip() {
        inputs = CuttingMath.apply(.chip(chip, unit), kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        refresh(keeping: .chip)
    }

    func editedFeed() {
        inputs = CuttingMath.apply(.feed(feed, unit), kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        refresh(keeping: .feed)
    }

    private enum Field { case surface, rpm, chip, feed }

    private func refresh(keeping: Field?) {
        let derived = CuttingMath.derive(kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, inputs: inputs)
        if keeping != .surface {
            surface = unit == .metric
                ? UnitConversion.metersPerMinute(surfaceFeetPerMinute: inputs.surfaceFeetPerMinute)
                : inputs.surfaceFeetPerMinute
        }
        if keeping != .rpm {
            rpm = Double(derived.rpm ?? 0)
        }
        if keeping != .chip {
            chip = unit == .metric ? UnitConversion.millimeters(inches: inputs.chipInches) : inputs.chipInches
        }
        if keeping != .feed {
            let ipm = kind == .tap ? derived.rigidTapInchesPerMinute : derived.inchesPerMinute
            feed = unit == .metric
                ? UnitConversion.millimetersPerMinute(inchesPerMinute: ipm ?? 0)
                : (ipm ?? 0)
        }
    }

    func makeSnapshot(sortIndex: Int) -> MaterialSnapshot {
        MaterialSnapshot(
            id: materialID,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            group: group,
            surfaceFeetPerMinute: inputs.surfaceFeetPerMinute,
            chipInches: inputs.chipInches,
            notes: notes,
            sortIndex: sortIndex,
            drillInches: kind == .tap && useOwnDrill && drillInches > 0 ? drillInches : nil,
            drillName: kind == .tap && useOwnDrill && drillInches > 0 ? drillName : nil
        )
    }
}

struct MaterialEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @StateObject private var model: MaterialEditorModel
    var tool: SDTool
    var existing: SDMaterial?
    @Query private var customs: [SDCustomMaterial]
    @State private var showMaterials = false
    @State private var customName = ""

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem) {
        self.tool = tool
        self.existing = existing
        _model = StateObject(wrappedValue: MaterialEditorModel(tool: tool, existing: existing, unit: unit))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Material") {
                    TextField("Name", text: $model.name)
                        .accessibilityIdentifier("material-name")
                    Button("Choose from the list") { showMaterials = true }
                    if !model.group.isEmpty {
                        Text(model.group).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                }
                Section(tool.kind == .tap ? "Speed" : "Speed and feed") {
                    NumberField(title: model.unit == .inch ? "SFM" : "SMM", unit: model.unit.surfaceUnit, value: $model.surface, digits: 1) {
                        model.editedSurface()
                    }
                    NumberField(title: "RPM", unit: "rev/min", value: $model.rpm, digits: 0) {
                        model.editedRPM()
                    }
                    if tool.kind == .endMill {
                        NumberField(title: "Chip load", unit: model.unit.chipUnit, value: $model.chip, digits: 4) {
                            model.editedChip()
                        }
                        NumberField(title: model.unit == .inch ? "IPM" : "Feed", unit: model.unit.feedUnit, value: $model.feed, digits: 2) {
                            model.editedFeed()
                        }
                    } else if tool.kind == .drill {
                        NumberField(title: model.unit == .inch ? "IPR" : "mm/rev", unit: model.unit.revolutionUnit, value: $model.chip, digits: 4) {
                            model.editedChip()
                        }
                        NumberField(title: model.unit == .inch ? "IPM" : "Feed", unit: model.unit.feedUnit, value: $model.feed, digits: 2) {
                            model.editedFeed()
                        }
                    } else {
                        LabeledContent("Rigid feed") {
                            Text("\(ShopFormat.fixed(model.feed, fractionDigits: 2, locale: .current)) \(model.unit.feedUnit)")
                        }
                        .accessibilityIdentifier("rigid-feed")
                        Text("Rigid feed is pitch × RPM. It is not a suggested cutting feed.")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                if tool.kind == .tap {
                    Section {
                        Toggle("Use a different drill for this material", isOn: $model.useOwnDrill)
                            .accessibilityIdentifier("material-own-drill")
                        if model.useOwnDrill {
                            ChooseDrillButton(metric: model.unit == .metric) { model.pickDrill($0) }
                                .accessibilityIdentifier("material-choose-drill")
                            NumberField(title: "Thread %", unit: "%", value: $model.findPercent, digits: 1) {
                                model.typedPercent()
                            }
                            LabeledContent("Drill size") {
                                Text(model.drillName.isEmpty ? "—" : model.drillName)
                            }
                            .accessibilityIdentifier("material-drill-size")
                            LabeledContent("Actual thread") {
                                Text(model.drillPercent == nil ? "—" : ShopFormat.percent(model.drillPercent, locale: .current))
                            }
                            .accessibilityIdentifier("material-drill-percent")
                        }
                    } header: {
                        Text("Drill")
                    } footer: {
                        Text(model.useOwnDrill
                             ? "Type a thread % to get the nearest stock drill, or choose a drill from the list. Actual thread is the percent that drill gives."
                             : "This material uses the tap's drill.")
                    }
                }
                Section("Notes") {
                    TextField("What worked, what to watch", text: $model.notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                Text(ShopCopy.disclaimer)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                if existing != nil {
                    Section {
                        Button("Delete material", role: .destructive) { deleteMaterial() }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Add material" : "Edit material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(model.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("save-material")
                }
            }
            .sheet(isPresented: $showMaterials) { materialPicker }
        }
    }

    private var materialPicker: some View {
        NavigationStack {
            List {
                ForEach(MaterialCatalog.groupOrder, id: \.self) { group in
                    let options = MaterialCatalog.options(custom: customs.map {
                        CustomMaterialSnapshot(id: $0.id, group: $0.groupName, name: $0.name)
                    }).filter { $0.group == group }
                    if !options.isEmpty {
                        Section(group) {
                            ForEach(options) { option in
                                Button(option.name) {
                                    model.pick(option)
                                    showMaterials = false
                                }
                            }
                        }
                    }
                }
                Section("Add your own") {
                    TextField("Material name", text: $customName)
                    Button("Add") { addCustom() }
                        .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Materials")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { showMaterials = false } }
            }
        }
    }

    private func addCustom() {
        let trimmed = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let row = SDCustomMaterial(groupName: "Custom", name: trimmed)
        context.insert(row)
        context.saveOrReport()
        model.pick(MaterialOption(group: "Custom", name: trimmed))
        customName = ""
        showMaterials = false
    }

    private func save() {
        let index = existing?.sortIndex ?? ((tool.materials.map(\.sortIndex).max() ?? -1) + 1)
        let snapshot = model.makeSnapshot(sortIndex: index)
        if let existing {
            existing.apply(snapshot)
        } else {
            let row = SDMaterial()
            row.apply(snapshot)
            row.tool = tool
            context.insert(row)
            tool.materials.append(row)
        }
        tool.updatedAt = Date()
        context.saveOrReport()
        dismiss()
    }

    private func deleteMaterial() {
        if let existing {
            context.delete(existing)
            tool.updatedAt = Date()
            context.saveOrReport()
        }
        dismiss()
    }
}
