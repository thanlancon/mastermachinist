import SwiftUI
import SwiftData
import MachinistCore

/// Rounds a thread percent to the one decimal place the screen shows.
private func roundedPercent(_ value: Double) -> Double {
    (value * 10).rounded() / 10
}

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
    /// Tap: the size without the type, such as 1/4-20 or M8 × 1.25.
    @Published var threadSize: String
    /// Tap: UNC, UNF, metric coarse, or metric fine. Nil is any other thread.
    @Published var threadSeries: ThreadSeries?
    @Published var tpi: Double
    @Published var major: Double
    @Published var pitch: Double
    /// Tap: helper only. The tap drill is the stock drill nearest this percent's hole. Not saved.
    @Published var threadPercent: Double
    /// Tap: the tap drill in inches. Read-only on screen, set from Thread % or the drill chart.
    @Published var tapDrillInches: Double
    @Published var tapDrillName: String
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
        threadSize = snapshot.threadSize
        threadSeries = snapshot.threadSeries
        tpi = snapshot.threadsPerInch
        major = Self.length(snapshot.majorDiameterInches, unit: unit)
        pitch = Self.length(snapshot.pitchInches, unit: unit)
        tapDrillInches = snapshot.tapDrillInches ?? 0
        tapDrillName = snapshot.tapDrillName
        threadPercent = snapshot.tapDrillPercent.map(roundedPercent) ?? TapChart.cutTargetPercent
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
        doc = convert(doc)
        woc = convert(woc)
        peck = convert(peck)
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
        refreshDrill()
    }

    func editedPitch() {
        let inches = pitchInches
        if inches > 0 { tpi = 1 / inches }
        refreshDrill()
    }

    /// Sets the tap drill to the stock drill nearest the hole for Thread %.
    func refreshDrill() {
        guard let found = TapChart.tapDrill(majorInches: majorInches, pitchInches: pitchInches, percent: threadPercent, family: family) else {
            return
        }
        tapDrillInches = found.drill.inches
        tapDrillName = found.drill.name
    }

    /// The thread percent the tap drill gives.
    var actualPercent: Double? {
        guard tapDrillInches > 0 else { return nil }
        return ShopMath.percentOfThread(major: majorInches, pitch: pitchInches, drill: tapDrillInches)
    }

    var drillText: String {
        ShopFormat.drill(name: tapDrillName, inches: tapDrillInches > 0 ? tapDrillInches : nil, unit: unit, locale: .current)
    }

    /// Fills the tap from a standard tap chart row: size, type, major, pitch, and drill.
    /// Every value can still be changed. The tool keeps its own copy.
    func pickTap(_ row: TapChartRow) {
        if row.unit != unit { changeUnit(to: row.unit) }
        threadSize = row.size
        threadSeries = row.series
        major = Self.length(row.majorInches, unit: unit)
        pitch = Self.length(row.pitchInches, unit: unit)
        tpi = row.pitchInches > 0 ? 1 / row.pitchInches : 0
        tapDrillInches = row.drill.inches
        tapDrillName = row.drill.name
        threadPercent = roundedPercent(row.actualPercent)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { name = row.designation }
    }

    /// Sets the tap drill from the drill chart. Thread % becomes the percent that drill gives.
    func pickTapDrill(_ size: DrillSize) {
        tapDrillInches = size.inches
        tapDrillName = size.name
        if let percent = actualPercent { threadPercent = roundedPercent(percent) }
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
        copy.coating = coating == "Custom" ? customCoating : (coating == "Uncoated" ? "Uncoated" : coating)
        copy.depthOfCutInches = Self.inches(doc, unit: unit)
        copy.widthOfCutInches = Self.inches(woc, unit: unit)
        copy.pointAngleDegrees = pointAngle
        copy.peckInches = Self.inches(peck, unit: unit)
        let isTap = kind == .tap
        copy.threadSize = isTap ? threadSize.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        copy.threadSeries = isTap ? threadSeries : nil
        copy.pitchInches = pitchInches
        copy.majorDiameterInches = majorInches
        if isTap && tapDrillInches > 0 {
            copy.tapDrillInches = tapDrillInches
            copy.tapDrillName = tapDrillName
        } else {
            copy.tapDrillInches = nil
            copy.tapDrillName = ""
        }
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
                        if newKind == .tap && model.tapDrillInches <= 0 {
                            model.refreshDrill()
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
            LengthField(title: "DOC", unit: model.unit, value: $model.doc)
            LengthField(title: "WOC", unit: model.unit, value: $model.woc)
        }
    }

    private var drillSection: some View {
        Section("Drill") {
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
            LengthField(title: "DOC", unit: model.unit, value: $model.doc)
            LengthField(title: "Peck", unit: model.unit, value: $model.peck)
        }
    }

    @ViewBuilder
    private var tapSection: some View {
        Section {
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
            LengthField(title: "Major Ø", unit: model.unit, value: $model.major) { model.refreshDrill() }
            if model.unit == .inch {
                NumberField(title: "TPI", unit: "tpi", value: $model.tpi, digits: 2) { model.editedTPI() }
            }
            LengthField(title: "Pitch", unit: model.unit, value: $model.pitch) { model.editedPitch() }
        } header: {
            Text("Tap")
        } footer: {
            Text("Choose from the tap chart to fill in standard values, then change any of them for this tool. The chart is not changed.")
        }
        Section {
            NumberField(title: "Thread %", unit: "%", value: $model.threadPercent, digits: 1) { model.refreshDrill() }
            ChooseDrillButton(metric: model.unit == .metric) { model.pickTapDrill($0) }
                .accessibilityIdentifier("choose-tap-drill")
            LabeledContent("Drill size") {
                Text(model.drillText)
            }
            .accessibilityIdentifier("tap-drill-size")
            LabeledContent("Actual thread") {
                Text(ShopFormat.percent(model.actualPercent, locale: .current))
            }
            .accessibilityIdentifier("tap-drill-percent")
        } header: {
            Text("Tap drill")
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
    /// The tap's own drill, used when this material has none.
    let toolDrillInches: Double?
    let toolDrillName: String
    /// Tap only: a tap drill for this material instead of the tap's drill.
    @Published var useOwnDrill: Bool
    /// This material's tap drill in inches. Read-only on screen, set from Thread % or the drill chart.
    @Published var tapDrillInches: Double
    @Published var tapDrillName: String
    /// Helper only: type a thread % to set the nearest stock drill. Not saved.
    @Published var threadPercent: Double

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem) {
        majorInches = tool.majorDiameterInches
        pitchInches = tool.pitchInches
        toolDrillInches = tool.tapDrillInches
        toolDrillName = tool.tapDrillName
        let own = existing?.tapDrillInches
        useOwnDrill = own != nil
        let startInches = own ?? tool.tapDrillInches ?? 0
        tapDrillInches = startInches
        tapDrillName = own != nil ? (existing?.tapDrillName ?? "") : tool.tapDrillName
        let startPercent = startInches > 0
            ? ShopMath.percentOfThread(major: tool.majorDiameterInches, pitch: tool.pitchInches, drill: startInches)
            : nil
        threadPercent = startPercent.map(roundedPercent) ?? TapChart.cutTargetPercent
        materialID = existing?.id ?? UUID()
        group = existing?.groupName ?? ""
        name = existing?.name ?? ""
        notes = existing?.notes ?? ""
        self.unit = unit
        kind = tool.kind
        diameterInches = tool.cuttingDiameterInches
        flutes = tool.fluteCount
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

    /// The drill this material taps with: its own, or the tap's.
    var shownDrillInches: Double? {
        if useOwnDrill { return tapDrillInches > 0 ? tapDrillInches : nil }
        return toolDrillInches
    }

    var drillText: String {
        ShopFormat.drill(name: useOwnDrill ? tapDrillName : toolDrillName, inches: shownDrillInches, unit: unit, locale: .current)
    }

    /// Thread percent for the shown drill, worked out from the tap's major and pitch.
    var drillPercent: Double? {
        guard let drill = shownDrillInches else { return nil }
        return ShopMath.percentOfThread(major: majorInches, pitch: pitchInches, drill: drill)
    }

    /// Sets the drill from the drill chart. Thread % becomes the percent that drill gives.
    func pickDrill(_ size: DrillSize) {
        tapDrillInches = size.inches
        tapDrillName = size.name
        useOwnDrill = true
        if let percent = drillPercent { threadPercent = roundedPercent(percent) }
    }

    /// Sets the drill to the stock drill nearest the hole for Thread %.
    func typedPercent() {
        let family: DrillFamily = unit == .metric ? .metric : .inch
        guard let found = TapChart.tapDrill(majorInches: majorInches, pitchInches: pitchInches, percent: threadPercent, family: family) else {
            return
        }
        tapDrillInches = found.drill.inches
        tapDrillName = found.drill.name
    }

    /// The four linked values, in NX order.
    enum Field: Hashable { case surface, chip, rpm, feed }

    /// Fields typed since their last calculation. Their calculate button is highlighted.
    @Published var pending: Set<Field> = []

    /// A field was typed in. Nothing else changes until its calculate button is tapped.
    func edited(_ field: Field) {
        pending.insert(field)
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
            tapDrillInches: kind == .tap && useOwnDrill && tapDrillInches > 0 ? tapDrillInches : nil,
            tapDrillName: kind == .tap && useOwnDrill && tapDrillInches > 0 ? tapDrillName : ""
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
                } header: {
                    Text("Speeds and feeds")
                } footer: {
                    Text(speedFooter)
                }
                if tool.kind == .tap {
                    Section {
                        Toggle("Use a different tap drill", isOn: $model.useOwnDrill)
                            .accessibilityIdentifier("material-own-drill")
                        if model.useOwnDrill {
                            NumberField(title: "Thread %", unit: "%", value: $model.threadPercent, digits: 1) {
                                model.typedPercent()
                            }
                            ChooseDrillButton(metric: model.unit == .metric) { model.pickDrill($0) }
                                .accessibilityIdentifier("material-choose-drill")
                        }
                        LabeledContent("Drill size") {
                            Text(model.drillText)
                        }
                        .accessibilityIdentifier("material-drill-size")
                        LabeledContent("Actual thread") {
                            Text(ShopFormat.percent(model.drillPercent, locale: .current))
                        }
                        .accessibilityIdentifier("material-drill-percent")
                    } header: {
                        Text("Tap drill")
                    } footer: {
                        Text(model.useOwnDrill ? ShopCopy.tapDrillFooter : "This material uses the tap's drill.")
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

    private var chipTitle: String {
        if tool.kind == .drill { return model.unit == .inch ? "IPR" : "MMPR" }
        return "FPT"
    }

    private var speedFooter: String {
        let base = "Type a value, then tap the calculator beside it to work out the others from it. A highlighted calculator means that value has not been calculated yet; Save calculates it."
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
