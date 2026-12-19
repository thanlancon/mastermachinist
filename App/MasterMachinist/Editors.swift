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
    /// HSS or carbide. Picks which speeds the Materials list fills in.
    @Published var toolMaterial: CutToolMaterial
    @Published var pointAngle: Double
    @Published var customAngle: Bool
    /// Tap: straight tap or thread milling tap.
    @Published var tapType: TapType
    /// Tap: the size without the type, such as 1/4-20 or M8 × 1.25.
    @Published var threadSize: String
    /// Tap: UNC, UNF, metric coarse, or metric fine. Nil is any other thread.
    @Published var threadSeries: ThreadSeries?
    @Published var tpi: Double
    @Published var major: Double
    @Published var pitch: Double
    /// Tap: the thread percent. The inch and metric tap drills are worked out from it.
    @Published var threadPercent: Double
    /// The Settings default. A saved tool keeps a unit override only when the editor differs from this.
    let preferredUnit: UnitSystem

    init(tool: SDTool?, defaultUnit: UnitSystem, initialKind: ToolKind = .endMill) {
        let snapshot = tool?.snapshot() ?? ToolSnapshot(id: UUID(), kind: initialKind, name: "")
        original = snapshot
        preferredUnit = defaultUnit
        // Screens follow the one in | mm choice for the whole app, so the editor opens in it too.
        let unit = defaultUnit
        self.unit = unit
        name = snapshot.name
        toolNumber = snapshot.toolNumber
        maker = snapshot.maker
        notes = snapshot.notes
        kind = snapshot.kind
        isFavorite = snapshot.isFavorite
        diameter = Self.length(snapshot.diameterInches, unit: unit)
        toolMaterial = snapshot.toolMaterial
        flutes = max(snapshot.fluteCount, snapshot.kind == .endMill ? 2 : 0)
        if MaterialCatalog.coatings.contains(snapshot.coating) || snapshot.coating.isEmpty {
            coating = snapshot.coating.isEmpty ? "Uncoated" : snapshot.coating
            customCoating = ""
        } else {
            coating = "Custom"
            customCoating = snapshot.coating
        }
        if snapshot.pointAngleDegrees == 118 || snapshot.pointAngleDegrees == 135 || snapshot.pointAngleDegrees == 0 {
            pointAngle = snapshot.pointAngleDegrees == 0 ? 118 : snapshot.pointAngleDegrees
            customAngle = false
        } else {
            pointAngle = snapshot.pointAngleDegrees
            customAngle = true
        }
        tapType = snapshot.tapType
        threadSize = snapshot.threadSize
        threadSeries = snapshot.threadSeries
        tpi = snapshot.threadsPerInch
        major = Self.length(snapshot.majorDiameterInches, unit: unit)
        pitch = Self.length(snapshot.pitchInches, unit: unit)
        threadPercent = snapshot.threadPercent
    }

    static func length(_ inches: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.millimeters(inches: inches) : inches
    }

    static func inches(_ value: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.inches(millimeters: value) : value
    }

    var family: DrillFamily { unit == .metric ? .metric : .inch }
    var lengthUnit: String { unit.lengthUnit }
    var majorInches: Double { Self.inches(major, unit: unit) }
    var pitchInches: Double { Self.inches(pitch, unit: unit) }

    func changeUnit(to newUnit: UnitSystem) {
        guard newUnit != unit else { return }
        func convert(_ value: Double) -> Double {
            let inches = Self.inches(value, unit: unit)
            return Self.length(inches, unit: newUnit)
        }
        diameter = convert(diameter)
        major = convert(major)
        pitch = convert(pitch)
        unit = newUnit
        if let series = threadSeries, !ThreadSeries.choices(for: newUnit).contains(series) {
            threadSeries = nil
        }
    }

    func editedTPI() {
        guard tpi > 0 else { return }
        pitch = Self.length(1 / tpi, unit: unit)
    }

    func editedPitch() {
        let inches = pitchInches
        if inches > 0 { tpi = 1 / inches }
    }

    /// The nearest inch and metric tap drills for Thread %, each with the percent it gives.
    var drills: TapDrillPair? {
        TapChart.tapDrills(majorInches: majorInches, pitchInches: pitchInches, percent: threadPercent)
    }

    /// Fills the tap from a standard tap chart row: size, type, major, pitch, and 75% thread.
    /// Every value can still be changed. The tool keeps its own copy.
    func pickTap(_ row: TapChartRow) {
        if row.unit != unit { changeUnit(to: row.unit) }
        threadSize = row.size
        threadSeries = row.series
        major = Self.length(row.majorInches, unit: unit)
        pitch = Self.length(row.pitchInches, unit: unit)
        tpi = row.pitchInches > 0 ? 1 / row.pitchInches : 0
        threadPercent = TapChart.cutTargetPercent
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = row.designation }
    }

    /// Sets a drill or end mill diameter from a list.
    func pickDiameter(_ size: DrillSize, suffix: String) {
        diameter = Self.length(size.inches, unit: unit)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = "\(size.name) \(suffix)" }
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
        copy.toolMaterial = toolMaterial
        copy.coating = coating == "Custom" ? customCoating : (coating == "Uncoated" ? "Uncoated" : coating)
        copy.pointAngleDegrees = pointAngle
        let isTap = kind == .tap
        copy.tapType = isTap ? tapType : .straight
        copy.threadSize = isTap ? threadSize.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        copy.threadSeries = isTap ? threadSeries : nil
        copy.pitchInches = pitchInches
        copy.majorDiameterInches = majorInches
        copy.threadPercent = isTap ? threadPercent : TapChart.cutTargetPercent
        if copy.name.isEmpty, isTap, !copy.threadName.isEmpty {
            copy.name = copy.threadName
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
                Section {
                    TextField("Name", text: $model.name)
                        .accessibilityIdentifier("tool-name")
                    TextField("Tool number", text: $model.toolNumber)
                    ManufacturerPickerRow(maker: $model.maker)
                    Picker("Type", selection: $model.kind) {
                        ForEach(ToolKind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("tool-type")
                    .onChange(of: model.kind) { _, newKind in
                        if newKind == .endMill && model.flutes < 1 {
                            model.flutes = 4
                        }
                    }
                    Picker("Tool material", selection: $model.toolMaterial) {
                        Text("HSS").tag(CutToolMaterial.hss)
                        Text("Carbide").tag(CutToolMaterial.carbide)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("tool-material")
                    Picker("Units", selection: Binding(get: { model.unit }, set: { model.changeUnit(to: $0) })) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                } header: {
                    SectionTitle("Tool")
                }
                if model.kind == .endMill {
                    endMillSection
                } else if model.kind == .drill {
                    drillSection
                } else {
                    tapSection
                }
                Section {
                    TextField("What worked, what to watch", text: $model.notes, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    SectionTitle("Notes")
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
        Section {
            LengthField(title: "Diameter", unit: model.unit, value: $model.diameter)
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
        } header: {
            SectionTitle("End mill")
        }
    }

    private var drillSection: some View {
        Section {
            LengthField(title: "Diameter", unit: model.unit, value: $model.diameter)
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
        } header: {
            SectionTitle("Drill")
        }
    }

    @ViewBuilder
    private var tapSection: some View {
        Section {
            Picker("Tap type", selection: $model.tapType) {
                ForEach(TapType.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("tap-type")
            ChooseTapButton(metric: model.unit == .metric) { model.pickTap($0) }
                .accessibilityIdentifier("choose-tap")
            TextField("Thread size, such as 1/4-20 or M8 × 1.25", text: $model.threadSize)
                .accessibilityIdentifier("thread-size")
            Picker("Thread type", selection: $model.threadSeries) {
                ForEach(ThreadSeries.choices(for: model.unit), id: \.self) { series in
                    Text(series.title).tag(Optional(series))
                }
                Text("Other").tag(ThreadSeries?.none)
            }
            .accessibilityIdentifier("thread-type")
            LengthField(title: "Major Ø", unit: model.unit, value: $model.major)
            if model.unit == .inch {
                NumberField(title: "TPI", unit: "tpi", value: $model.tpi, digits: 2) { model.editedTPI() }
            }
            LengthField(title: "Pitch", unit: model.unit, value: $model.pitch) { model.editedPitch() }
        } header: {
            SectionTitle("Tap")
        } footer: {
            Text("Choose from the tap chart to fill in standard values, then change any of them for this tool. The chart is not changed.")
        }
        Section {
            NumberField(title: "Thread %", unit: "%", value: $model.threadPercent, digits: 1)
            TapDrillRows(drills: model.drills, unit: model.unit, idPrefix: "tap-drill")
        } header: {
            SectionTitle("Tap drills")
        } footer: {
            Text(ShopCopy.tapDrillFooter)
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
        FeedsStore.shared.addManufacturer(snapshot.maker)
        onSaved(snapshot.id)
        dismiss()
    }
}

final class MaterialEditorModel: ObservableObject {
    let materialID: UUID
    var group: String
    /// The Materials list entry the speeds came from. Empty when none.
    @Published var sourceID: String
    /// True while the speeds are the Materials list defaults, untouched.
    @Published var showingDefaults = false
    let toolMaterial: CutToolMaterial
    @Published var name: String
    @Published var notes: String
    /// Inch or metric for this form. Switching converts what is on screen; values are saved in inches.
    @Published private(set) var unit: UnitSystem
    @Published var surface: Double
    @Published var rpm: Double
    @Published var chip: Double
    @Published var feed: Double
    /// End mill and drill: depth of cut, in the form's units.
    @Published var doc: Double
    /// End mill: width of cut, in the form's units.
    @Published var woc: Double
    /// Drill: peck depth, in the form's units.
    @Published var peck: Double
    private var inputs: CuttingInputs
    let kind: ToolKind
    let diameterInches: Double
    let flutes: Int
    let pitchInches: Double
    let majorInches: Double
    /// The tap's own thread percent, used when this material has none.
    let toolPercent: Double
    /// Tap only: a thread percent for this material instead of the tap's.
    @Published var useOwnPercent: Bool
    /// This material's thread percent. Its drills are worked out from it.
    @Published var threadPercent: Double

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem) {
        majorInches = tool.majorDiameterInches
        pitchInches = tool.pitchInches
        toolPercent = tool.threadPercent
        useOwnPercent = existing?.threadPercent != nil
        threadPercent = existing?.threadPercent ?? tool.threadPercent
        materialID = existing?.id ?? UUID()
        group = existing?.groupName ?? ""
        sourceID = existing?.sourceMaterialID ?? ""
        toolMaterial = tool.toolMaterial
        name = existing?.name ?? ""
        notes = existing?.notes ?? ""
        self.unit = unit
        kind = tool.kind
        diameterInches = tool.cuttingDiameterInches
        flutes = tool.fluteCount
        doc = Self.length(existing?.depthOfCutInches ?? 0, unit: unit)
        woc = Self.length(existing?.widthOfCutInches ?? 0, unit: unit)
        peck = Self.length(existing?.peckInches ?? 0, unit: unit)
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

    static func length(_ inches: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.millimeters(inches: inches) : inches
    }

    static func inches(_ value: Double, unit: UnitSystem) -> Double {
        unit == .metric ? UnitConversion.inches(millimeters: value) : value
    }

    /// Switches the form between inch and metric. Every value on screen, typed or not, is converted.
    func changeUnit(to newUnit: UnitSystem) {
        guard newUnit != unit else { return }
        let old = unit
        func length(_ value: Double) -> Double { Self.length(Self.inches(value, unit: old), unit: newUnit) }
        surface = newUnit == .metric
            ? UnitConversion.metersPerMinute(surfaceFeetPerMinute: surface)
            : UnitConversion.surfaceFeetPerMinute(metersPerMinute: surface)
        chip = length(chip)
        feed = length(feed)
        doc = length(doc)
        woc = length(woc)
        peck = length(peck)
        unit = newUnit
    }

    func pick(_ option: MaterialOption) {
        name = option.name
        group = option.group
        sourceID = ""
        showingDefaults = false
    }

    /// Picks a material from the Materials list and fills its default speeds and feeds for this tool.
    func pick(_ material: CutMaterial) {
        name = material.values.name
        group = material.values.group
        sourceID = material.id
        applyDefaults(material.values)
    }

    /// The Materials list values for this tool's size and tool material, or nil when the tool has no size yet.
    func defaults(for values: CutMaterialValues) -> ToolSpeedDefaults? {
        ToolSpeedDefaultsMath.defaults(kind: kind, diameterInches: diameterInches, flutes: flutes,
                                       pitchInches: pitchInches, toolMaterial: toolMaterial, material: values)
    }

    /// Puts back the default speed, feed, DOC, WOC, and peck. Name, notes, and thread % stay.
    func applyDefaults(_ values: CutMaterialValues) {
        guard let start = defaults(for: values) else { return }
        inputs = CuttingInputs(surfaceFeetPerMinute: start.surfaceFeetPerMinute, chipInches: start.chipInches)
        if let depth = start.depthOfCutInches { doc = Self.length(depth, unit: unit) }
        if let width = start.widthOfCutInches { woc = Self.length(width, unit: unit) }
        if let peckDepth = start.peckInches { peck = Self.length(peckDepth, unit: unit) }
        pending = []
        refresh(keeping: nil)
        showingDefaults = true
    }

    /// The thread percent this material taps at: its own, or the tap's.
    var shownPercent: Double { useOwnPercent ? threadPercent : toolPercent }

    /// The nearest inch and metric drills for the shown thread percent.
    var drills: TapDrillPair? {
        TapChart.tapDrills(majorInches: majorInches, pitchInches: pitchInches, percent: shownPercent)
    }

    /// The four linked values, in NX order.
    enum Field: Hashable { case surface, chip, rpm, feed }

    /// Fields typed since their last calculation. Their calculate button is highlighted.
    @Published var pending: Set<Field> = []

    /// A field was typed in. Nothing else changes until its calculate button is tapped.
    func edited(_ field: Field) {
        pending.insert(field)
        showingDefaults = false
    }

    /// Like NX: the tapped field is the source, and the others are worked out from it.
    /// Surface speed or RPM: the other speed updates, and the feed rate follows at the same chip load.
    /// Chip load: the feed rate updates. Feed rate: the chip load updates (for a tap, the speed).
    func calculate(from field: Field) {
        let edit: CuttingEdit
        switch field {
        case .surface: edit = .surfaceSpeed(surface, unit)
        case .rpm: edit = .rpm(rpm)
        case .chip: edit = .chip(chip, unit)
        case .feed: edit = .feed(feed, unit)
        }
        inputs = CuttingMath.apply(edit, kind: kind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        pending = []
        refresh(keeping: nil)
    }

    /// Save calculates from the last typed field, so a typed value is never silently dropped.
    func calculatePending() {
        guard !pending.isEmpty else { return }
        for field in [Field.surface, .rpm, .chip, .feed] where pending.contains(field) {
            calculate(from: field)
            return
        }
    }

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
            depthOfCutInches: kind == .tap ? 0 : Self.inches(doc, unit: unit),
            widthOfCutInches: kind == .endMill ? Self.inches(woc, unit: unit) : 0,
            peckInches: kind == .drill ? Self.inches(peck, unit: unit) : 0,
            threadPercent: kind == .tap && useOwnPercent ? threadPercent : nil,
            sourceID: sourceID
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
    @ObservedObject private var feeds = FeedsStore.shared
    @State private var showMaterials = false
    @State private var customName = ""
    @State private var materialQuery = ""

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem) {
        self.tool = tool
        self.existing = existing
        _model = StateObject(wrappedValue: MaterialEditorModel(tool: tool, existing: existing, unit: unit))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $model.name)
                        .accessibilityIdentifier("material-name")
                    Button("Choose from the Materials list") { showMaterials = true }
                        .accessibilityIdentifier("material-choose")
                    if !model.group.isEmpty {
                        Text(model.group).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    Picker("Units", selection: Binding(get: { model.unit }, set: { model.changeUnit(to: $0) })) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("material-units")
                } header: {
                    SectionTitle("Material")
                }
                Section {
                    CalcField(
                        title: model.unit == .inch ? "SFM" : "SMM",
                        unit: model.unit.surfaceUnit,
                        value: $model.surface,
                        digits: 1,
                        pending: model.pending.contains(.surface),
                        onEdit: { model.edited(.surface) },
                        onCalculate: { model.calculate(from: .surface) }
                    )
                    if tool.kind == .tap {
                        LabeledContent("Pitch") {
                            Text("\(ShopFormat.length(model.pitchInches, unit: model.unit, locale: .current)) \(model.unit.revolutionUnit)")
                        }
                        .accessibilityIdentifier("material-pitch")
                    } else {
                        CalcField(
                            title: chipTitle,
                            unit: tool.kind == .drill ? model.unit.revolutionUnit : model.unit.chipUnit,
                            value: $model.chip,
                            digits: ShopFormat.lengthDigits(model.unit),
                            fixed: true,
                            pending: model.pending.contains(.chip),
                            onEdit: { model.edited(.chip) },
                            onCalculate: { model.calculate(from: .chip) }
                        )
                    }
                    CalcField(
                        title: "RPM",
                        unit: "rev/min",
                        value: $model.rpm,
                        digits: 0,
                        pending: model.pending.contains(.rpm),
                        onEdit: { model.edited(.rpm) },
                        onCalculate: { model.calculate(from: .rpm) }
                    )
                    CalcField(
                        title: model.unit == .inch ? "IPM" : "MMPM",
                        unit: model.unit.feedUnit,
                        value: $model.feed,
                        digits: 2,
                        fixed: true,
                        pending: model.pending.contains(.feed),
                        onEdit: { model.edited(.feed) },
                        onCalculate: { model.calculate(from: .feed) }
                    )
                    if let source {
                        Button {
                            model.applyDefaults(source.values)
                        } label: {
                            Label("Reset to default speeds", systemImage: "arrow.counterclockwise")
                        }
                        .disabled(model.defaults(for: source.values) == nil)
                        .accessibilityIdentifier("material-reset-defaults")
                    }
                } header: {
                    SectionTitle("Speeds and feeds")
                } footer: {
                    Text(speedFooter)
                }
                if tool.kind == .tap {
                    Section {
                        Toggle("Use a different thread %", isOn: $model.useOwnPercent)
                            .accessibilityIdentifier("material-own-percent")
                        if model.useOwnPercent {
                            NumberField(title: "Thread %", unit: "%", value: $model.threadPercent, digits: 1)
                        } else {
                            LabeledContent("Thread %", value: ShopFormat.percent(model.toolPercent, locale: .current))
                        }
                        TapDrillRows(drills: model.drills, unit: model.unit, idPrefix: "material-drill")
                    } header: {
                        SectionTitle("Tap drills")
                    } footer: {
                        Text(model.useOwnPercent ? ShopCopy.tapDrillFooter : "This material uses the tap's thread %.")
                    }
                } else {
                    Section {
                        LengthField(title: "DOC", unit: model.unit, value: $model.doc)
                        if tool.kind == .endMill {
                            LengthField(title: "WOC", unit: model.unit, value: $model.woc)
                        } else {
                            LengthField(title: "Peck", unit: model.unit, value: $model.peck)
                        }
                    } header: {
                        SectionTitle("Cut")
                    }
                }
                Section {
                    TextField("What worked, what to watch", text: $model.notes, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    SectionTitle("Notes")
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

    /// The Materials list entry this material's defaults come from: the one picked, or one with the same name.
    private var source: CutMaterial? {
        ToolSpeedDefaultsMath.source(id: model.sourceID, name: model.name, in: feeds.book)
    }

    /// The Materials list, grouped like the Library's Materials screen, filtered by the search.
    private var materialGroups: [(String, [CutMaterial])] {
        let needle = LibraryText.normalize(materialQuery.trimmingCharacters(in: .whitespacesAndNewlines))
        let all = feeds.book.materials.filter { material in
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

    private func startLine(_ material: CutMaterial) -> String {
        guard let start = model.defaults(for: material.values), start.surfaceFeetPerMinute > 0 else {
            return "No \(model.toolMaterial.title) speed for this tool"
        }
        return "\(ShopFormat.surface(start.surfaceFeetPerMinute, unit: model.unit, locale: .current)) \(model.unit.surfaceUnit) \(model.toolMaterial.title)"
    }

    private var materialPicker: some View {
        NavigationStack {
            List {
                ForEach(materialGroups, id: \.0) { group, items in
                    Section {
                        ForEach(items) { material in
                            Button {
                                model.pick(material)
                                showMaterials = false
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(material.values.name)
                                        .foregroundStyle(Theme.label)
                                    Text(startLine(material))
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            .accessibilityIdentifier("pick-material-\(material.id)")
                        }
                    } header: {
                        SectionTitle(group)
                    }
                }
                let names = customs.filter { materialQuery.isEmpty || LibraryText.normalize($0.name).contains(LibraryText.normalize(materialQuery)) }
                if !names.isEmpty {
                    Section {
                        ForEach(names) { custom in
                            Button(custom.name) {
                                model.pick(MaterialOption(group: custom.groupName, name: custom.name))
                                showMaterials = false
                            }
                        }
                    } header: {
                        SectionTitle("Your names")
                    } footer: {
                        Text("A name only: type the speeds yourself.")
                    }
                }
                Section {
                    TextField("Material name", text: $customName)
                    Button("Add") { addCustom() }
                        .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    SectionTitle("Add your own")
                }
            }
            .searchable(text: $materialQuery, prompt: "Search materials")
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

    private var chipTitle: String {
        if tool.kind == .drill { return model.unit == .inch ? "IPR" : "MMPR" }
        return "FPT"
    }

    private var speedFooter: String {
        var base = "Type a value, then tap the calculator beside it to work out the others from it. A highlighted calculator means that value has not been calculated yet; Save calculates it."
        if model.showingDefaults {
            base = "Starting values from the Materials list for this tool's size and \(model.toolMaterial.title) tool material. Change any of them to what you run. " + base
        } else if source != nil {
            base += " Reset to default speeds puts back the Materials list values for this tool."
        }
        switch tool.kind {
        case .endMill: return base + " IPM = RPM × flutes × FPT."
        case .drill: return base + " IPM = RPM × IPR."
        case .tap: return base + " For a tap, IPM is the rigid tapping feed, pitch × RPM. It is not a suggested cutting feed."
        }
    }

    private func save() {
        model.calculatePending()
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
