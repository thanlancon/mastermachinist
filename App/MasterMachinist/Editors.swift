import SwiftUI
import SwiftData
import MachinistCore

final class ToolEditorModel: ObservableObject {
    let original: ToolSnapshot
    @Published var name: String
    @Published var toolNumber: String
    @Published var maker: String
    @Published var notes: String
    /// The NX tool type. Its fields decide which size boxes show.
    @Published var type: ToolType
    var kind: ToolKind { type.kind }
    /// Sizes beyond diameter, flutes, and angle, in the editor's units (lengths) or as text.
    @Published var numbers: [ToolFieldKey: Double]
    @Published var texts: [ToolFieldKey: String]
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

    init(tool: SDTool?, defaultUnit: UnitSystem, initialType: ToolType = .endMill) {
        var fresh = ToolSnapshot(id: UUID(), type: initialType, name: "")
        fresh.fluteCount = initialType.startingFlutes
        fresh.pointAngleDegrees = initialType.startingAngle
        let snapshot = tool?.snapshot() ?? fresh
        original = snapshot
        preferredUnit = defaultUnit
        // Screens follow the one in | mm choice for the whole app, so the editor opens in it too.
        let unit = defaultUnit
        self.unit = unit
        name = snapshot.name
        toolNumber = snapshot.toolNumber
        maker = snapshot.maker
        notes = snapshot.notes
        type = snapshot.type
        var numbers: [ToolFieldKey: Double] = [:]
        for (key, value) in snapshot.specs.numbers {
            if let field = ToolFieldKey(rawValue: key) { numbers[field] = Self.length(value, unit: unit) }
        }
        self.numbers = numbers
        var texts: [ToolFieldKey: String] = [:]
        for (key, value) in snapshot.specs.texts {
            if let field = ToolFieldKey(rawValue: key) { texts[field] = value }
        }
        self.texts = texts
        isFavorite = snapshot.isFavorite
        diameter = Self.length(snapshot.diameterInches, unit: unit)
        toolMaterial = snapshot.toolMaterial
        flutes = max(snapshot.fluteCount, snapshot.kind == .endMill ? 1 : 0)
        if MaterialCatalog.coatings.contains(snapshot.coating) || snapshot.coating.isEmpty {
            coating = snapshot.coating.isEmpty ? "Uncoated" : snapshot.coating
            customCoating = ""
        } else {
            coating = "Custom"
            customCoating = snapshot.coating
        }
        let angle = snapshot.pointAngleDegrees == 0 ? snapshot.type.startingAngle : snapshot.pointAngleDegrees
        pointAngle = angle
        customAngle = !Self.angleChoices(for: snapshot.type).contains(angle)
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
        numbers = numbers.mapValues(convert)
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

    /// The usual angles offered for a type: drill points, spot drills, countersinks, chamfer mills, lead angles.
    static func angleChoices(for type: ToolType) -> [Double] {
        switch type {
        case .drill, .stepDrill: return [90, 118, 135, 140]
        case .latheDrill: return [118, 135, 140]
        case .spotDrill: return [90, 120, 142]
        case .centerDrill: return [60, 82, 90]
        case .countersink: return [82, 90, 100, 120]
        case .chamferMill: return [60, 90, 120]
        case .faceMill: return [45, 90]
        default: return [type.startingAngle]
        }
    }

    /// Switches the tool to another type. Flutes and angle move to the new type's starting values
    /// when they were still at the old type's; every typed size stays and shows again if the type has it.
    func changeType(to newType: ToolType) {
        guard newType != type else { return }
        let old = type
        if flutes == old.startingFlutes || flutes == 0 { flutes = newType.startingFlutes }
        if pointAngle == old.startingAngle || !Self.angleChoices(for: newType).contains(pointAngle) && !customAngle {
            pointAngle = newType.startingAngle
        }
        customAngle = !Self.angleChoices(for: newType).contains(pointAngle)
        type = newType
    }

    func number(_ key: ToolFieldKey) -> Binding<Double> {
        switch key {
        case .diameter:
            return Binding(get: { self.diameter }, set: { self.diameter = $0 })
        case .flutes:
            return Binding(get: { Double(self.flutes) }, set: { self.flutes = max(0, Int($0.rounded())) })
        case .angle:
            return Binding(get: { self.pointAngle }, set: { self.pointAngle = $0 })
        default:
            return Binding(get: { self.numbers[key] ?? 0 }, set: { self.numbers[key] = $0 })
        }
    }

    func text(_ key: ToolFieldKey) -> Binding<String> {
        Binding(get: { self.texts[key] ?? "" }, set: { self.texts[key] = $0 })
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
        copy.type = type
        copy.isFavorite = isFavorite
        var specs = ToolSpecs()
        for (key, value) in numbers { specs.set(key, number: Self.inches(value, unit: unit)) }
        for (key, value) in texts { specs.set(key, text: value) }
        copy.specs = specs.kept(for: type)
        copy.unitOverride = unit == preferredUnit ? nil : unit
        copy.diameterInches = Self.inches(diameter, unit: unit)
        let keys = Set(type.fields.map(\.key))
        copy.fluteCount = keys.contains(.flutes) ? flutes : 0
        copy.toolMaterial = toolMaterial
        copy.coating = coating == "Custom" ? customCoating : (coating == "Uncoated" ? "Uncoated" : coating)
        copy.pointAngleDegrees = keys.contains(.angle) ? pointAngle : 118
        if !keys.contains(.diameter), type != .threadMill { copy.diameterInches = 0 }
        let isTap = kind == .tap
        copy.tapType = type == .threadMill ? .threadMill : .straight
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
    @StateObject private var model: ToolEditorModel
    @State private var changingType = false
    var existingID: UUID?
    var onSaved: (UUID) -> Void

    init(existing: SDTool?, defaultUnit: UnitSystem, initialType: ToolType = .endMill, onSaved: @escaping (UUID) -> Void) {
        _model = StateObject(wrappedValue: ToolEditorModel(tool: existing, defaultUnit: defaultUnit, initialType: initialType))
        existingID = existing?.id
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        changingType = true
                    } label: {
                        HStack(spacing: 10) {
                            ToolIcon(type: model.type, size: 30)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Tool type").font(.caption2).foregroundStyle(Theme.secondary)
                                Text("\(model.type.title) · \(model.type.machine.title) ▾")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.blue)
                            }
                            Spacer()
                        }
                    }
                    .accessibilityIdentifier("tool-type")
                    .accessibilityValue(model.type.title)
                    HStack(spacing: 8) {
                        TextField("Name", text: $model.name)
                            .accessibilityIdentifier("tool-name")
                        Divider()
                        Text("T").foregroundStyle(Theme.secondary)
                        TextField("No.", text: $model.toolNumber)
                            .keyboardType(.numbersAndPunctuation)
                            .frame(width: 54)
                            .accessibilityIdentifier("tool-number")
                    }
                    ManufacturerPickerRow(maker: $model.maker)
                    Picker("Tool material", selection: $model.toolMaterial) {
                        Text("HSS").tag(CutToolMaterial.hss)
                        Text("Carbide").tag(CutToolMaterial.carbide)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("tool-material")
                    Picker("Coating", selection: $model.coating) {
                        ForEach(MaterialCatalog.coatings, id: \.self) { Text($0).tag($0) }
                        Text("Custom").tag("Custom")
                    }
                    if model.coating == "Custom" {
                        TextField("Coating name", text: $model.customCoating)
                    }
                } header: {
                    SectionTitle("Tool")
                }
                if !model.type.fields.isEmpty {
                    sizesSection
                }
                if model.kind == .tap {
                    tapSection
                }
                Section {
                    TextField("What worked, what to watch", text: $model.notes, axis: .vertical)
                        .lineLimit(2...6)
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
            .listSectionSpacing(12)
            .navigationTitle(existingID == nil ? "New \(model.type.title.lowercased())" : "Edit tool")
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
            .sheet(isPresented: $changingType) {
                ToolTypePickerView(title: "Tool type", start: model.type.machine, selected: model.type) { type in
                    model.changeType(to: type)
                    changingType = false
                }
            }
        }
    }

    private var issues: [String] { LibraryText.toolIssues(model.snapshot()) }

    /// The sketch, then the type's size boxes in two columns. Text boxes (holder) take the full width.
    private var sizesSection: some View {
        let fields = model.type.fields
        let numberFields = fields.filter { !$0.key.isText }
        let choiceFields = fields.filter { if case .choice = $0.format { return true } else { return false } }
        let textFields = fields.filter { $0.format == .text }
        return Section {
            HStack(alignment: .center, spacing: 8) {
                ToolSketch(type: model.type)
                    .frame(width: 70, height: 96)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(choiceFields) { field in
                        ChoiceBox(title: field.title, options: options(field), value: model.text(field.key))
                    }
                    ForEach(numberFields) { field in
                        SizeBox(title: field.title, unit: unitText(field), value: model.number(field.key),
                                digits: digits(field), fixed: field.format == .length)
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            ForEach(textFields) { field in
                HStack {
                    Text(field.title).foregroundStyle(Theme.secondary)
                    TextField(field.key == .pitchRange ? "such as 8-48 TPI" : "Holder name", text: model.text(field.key))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("field-\(field.title)")
                }
            }
            if fields.contains(where: { $0.key == .angle }) {
                Picker("Angle", selection: Binding(get: { model.customAngle ? -1 : model.pointAngle }, set: { value in
                    if value < 0 {
                        model.customAngle = true
                    } else {
                        model.customAngle = false
                        model.pointAngle = value
                    }
                })) {
                    ForEach(ToolEditorModel.angleChoices(for: model.type), id: \.self) { angle in
                        Text("\(ShopFormat.trimmed(angle, maxDigits: 1, minDigits: 0, locale: .current))°").tag(angle)
                    }
                    Text("Other").tag(-1.0)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("tool-angle")
            }
            if model.type.kind == .endMill || model.type == .reamer {
                ChooseSizeButton(
                    title: "Choose a common size",
                    listTitle: model.unit == .metric ? "Metric end mills" : "Inch end mills",
                    sizes: model.unit == .metric ? EndMillSizes.metric : EndMillSizes.inch
                ) { model.pickDiameter($0, suffix: model.type.title.lowercased()) }
                .accessibilityIdentifier("choose-endmill-size")
            } else if model.type.kind == .drill, fields.contains(where: { $0.key == .diameter }) {
                ChooseDrillButton(metric: model.unit == .metric) { model.pickDiameter($0, suffix: model.type.title.lowercased()) }
                    .accessibilityIdentifier("choose-drill-size")
            }
        } header: {
            SectionTitle("Sizes")
        } footer: {
            Text(model.kind == .turning ? "Lathe RPM comes from the part diameter, so lathe tools keep only their own sizes." : "Leave a box blank if you don't know it. Only Diameter and Flutes are needed for speeds and feeds.")
        }
    }

    private func options(_ field: ToolField) -> [String] {
        if case .choice(let list) = field.format { return list }
        return []
    }

    private func unitText(_ field: ToolField) -> String {
        switch field.format {
        case .length: return model.unit.lengthUnit
        case .angle: return "°"
        default: return ""
        }
    }

    private func digits(_ field: ToolField) -> Int {
        switch field.format {
        case .length: return ShopFormat.lengthDigits(model.unit)
        case .angle: return 1
        default: return 0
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
            LengthField(title: "Major Ø", unit: model.unit, value: $model.major)
            if model.unit == .inch {
                NumberField(title: "TPI", unit: "tpi", value: $model.tpi, digits: 2) { model.editedTPI() }
            }
            LengthField(title: "Pitch", unit: model.unit, value: $model.pitch) { model.editedPitch() }
        } header: {
            SectionTitle("Thread")
        } footer: {
            Text("Choose from the tap chart to fill in standard values, then change any of them for this tool. The chart is not changed.")
        }
        Section {
            NumberField(title: "Thread %", unit: "%", value: $model.threadPercent, digits: 1)
            TapDrillRows(drills: model.drills, unit: model.unit, idPrefix: "tap-drill")
        } header: {
            SectionTitle(model.type == .threadMill ? "Drill before thread milling" : "Tap drills")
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
    /// The operation these speeds are for. Nil when the tool has none, or for a material saved before 1.34.
    @Published private(set) var operation: ToolOperation?
    /// True after changing the operation of a material whose numbers were typed: they were kept.
    @Published private(set) var keptNumbers = false
    /// The Machines list id these speeds are for. Empty for any machine.
    @Published var machineID: String { didSet { held = nil } }
    /// The calculated RPM and inputs from before the RPM was held at the machine's max. Cleared by the next change.
    @Published private(set) var held: (rpm: Double, inputs: CuttingInputs)? = nil
    let toolType: ToolType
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
    /// The kind the feed math uses: a thread mill feeds like an end mill.
    let feedKind: ToolKind
    let isThreadMill: Bool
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

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem, copying: Bool = false) {
        majorInches = tool.majorDiameterInches
        pitchInches = tool.pitchInches
        toolPercent = tool.threadPercent
        useOwnPercent = existing?.threadPercent != nil
        threadPercent = existing?.threadPercent ?? tool.threadPercent
        materialID = copying ? UUID() : existing?.id ?? UUID()
        group = existing?.groupName ?? ""
        sourceID = existing?.sourceMaterialID ?? ""
        toolMaterial = tool.toolMaterial
        toolType = tool.toolType
        machineID = existing?.machineID ?? ""
        operation = existing == nil ? tool.toolType.operations.first : tool.toolType.operation(saved: existing?.operationRaw ?? "")
        name = existing?.name ?? ""
        notes = existing?.notes ?? ""
        self.unit = unit
        kind = tool.kind
        feedKind = tool.feedKind
        isThreadMill = tool.toolType == .threadMill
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
    func defaults(for values: CutMaterialValues) -> ToolSpeedDefaults? { defaults(for: values, in: unit) }

    private func defaults(for values: CutMaterialValues, in unit: UnitSystem) -> ToolSpeedDefaults? {
        ToolSpeedDefaultsMath.defaults(kind: feedKind, diameterInches: diameterInches, flutes: flutes,
                                       pitchInches: pitchInches, toolMaterial: toolMaterial, material: values, unit: unit,
                                       threadMill: isThreadMill, type: toolType, operation: operation)
    }

    /// True when nothing is entered yet, or every number is still the starting value for the current operation
    /// (rounded in either unit).
    private func isUntouched(_ values: CutMaterialValues?) -> Bool {
        guard pending.isEmpty else { return false }
        let depth = Self.inches(doc, unit: unit)
        let width = Self.inches(woc, unit: unit)
        if inputs.surfaceFeetPerMinute == 0, inputs.chipInches == 0, depth == 0, width == 0 { return true }
        guard let values else { return false }
        return UnitSystem.allCases.contains { system in
            guard let start = defaults(for: values, in: system) else { return false }
            func same(_ a: Double, _ b: Double?) -> Bool { b.map { abs(a - $0) < 1e-6 } ?? (a == 0) }
            return same(inputs.surfaceFeetPerMinute, start.surfaceFeetPerMinute) && same(inputs.chipInches, start.chipInches)
                && same(depth, start.depthOfCutInches) && same(width, start.widthOfCutInches)
        }
    }

    /// Picks the operation. Untouched starting values change to the new operation's; typed numbers are kept,
    /// and Reset to default speeds loads the new ones.
    func choose(_ next: ToolOperation?, source: CutMaterialValues?) {
        guard next != operation else { return }
        let untouched = isUntouched(source)
        operation = next
        keptNumbers = !untouched && source != nil
        if untouched, let source { applyDefaults(source) }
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
        held = nil
        keptNumbers = false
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
        held = nil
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
        held = nil
        inputs = CuttingMath.apply(edit, kind: feedKind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, current: inputs)
        pending = []
        refresh(keeping: nil)
    }

    /// Holds the RPM at a machine's maximum. Surface speed and feed follow at the same chip load.
    func hold(rpm limit: Double) {
        calculatePending()
        let before = (rpm: rpm, inputs: inputs)
        guard before.rpm > limit else { return }
        rpm = limit
        calculate(from: .rpm)
        showingDefaults = false
        held = before
    }

    /// Puts back the calculated RPM, speed, and feed.
    func undoHold() {
        guard let before = held else { return }
        inputs = before.inputs
        pending = []
        refresh(keeping: nil)
        held = nil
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
        let derived = CuttingMath.derive(kind: feedKind, diameterInches: diameterInches, flutes: flutes, pitchInches: pitchInches, inputs: inputs)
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
            let ipm = feedKind == .tap ? derived.rigidTapInchesPerMinute : derived.inchesPerMinute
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
            sourceID: sourceID,
            operation: operation?.rawValue ?? "",
            machineID: machineID
        )
    }
}

struct MaterialEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @StateObject private var model: MaterialEditorModel
    var tool: SDTool
    var existing: SDMaterial?
    /// Set when this form makes a copy: it starts with this material's values and saves a new one.
    var copying: SDMaterial?
    /// Called after saving, to copy the material being edited.
    var onCopy: ((SDMaterial) -> Void)?
    @Query private var customs: [SDCustomMaterial]
    @ObservedObject private var feeds = FeedsStore.shared
    @State private var showMaterials = false
    @State private var customName = ""
    @State private var materialQuery = ""

    init(tool: SDTool, existing: SDMaterial?, unit: UnitSystem, copying: SDMaterial? = nil, onCopy: ((SDMaterial) -> Void)? = nil) {
        self.tool = tool
        self.existing = existing
        self.copying = copying
        self.onCopy = onCopy
        _model = StateObject(wrappedValue: MaterialEditorModel(tool: tool, existing: existing ?? copying, unit: unit, copying: copying != nil))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Name", text: $model.name)
                            .accessibilityIdentifier("material-name")
                        if !model.group.isEmpty {
                            Text(model.group).font(.footnote).foregroundStyle(Theme.secondary).lineLimit(1)
                        }
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    Button("Choose from the Materials list") { showMaterials = true }
                        .accessibilityIdentifier("material-choose")
                    if !model.toolType.operations.isEmpty {
                        Picker("Operation", selection: Binding(get: { model.operation }, set: { model.choose($0, source: source?.values) })) {
                            if model.operation == nil { Text("None").tag(ToolOperation?.none) }
                            ForEach(model.toolType.operations) { Text($0.title).tag(ToolOperation?.some($0)) }
                        }
                        .accessibilityIdentifier("material-operation")
                    }
                    if !machines.isEmpty {
                        Picker("Machine", selection: Binding(get: { machine?.id ?? "" }, set: { model.machineID = $0 })) {
                            Text("Any machine").tag("")
                            ForEach(machines) { Text(FeedsStore.name($0)).tag($0.id) }
                        }
                        .accessibilityIdentifier("material-machine")
                    }
                    if let machine, tool.kind != .turning, machine.limits.maxRPM > 0, model.rpm > machine.limits.maxRPM {
                        machineLine("RPM \(SpeedFeedText.rpm(model.rpm)), \(FeedsStore.name(machine)) max \(SpeedFeedText.rpm(machine.limits.maxRPM))",
                                    symbol: "exclamationmark.triangle.fill", color: .red, button: "Use max", identifier: "material-use-max-rpm") {
                            model.hold(rpm: machine.limits.maxRPM)
                        }
                    } else if let held = model.held {
                        machineLine("RPM held at \(SpeedFeedText.rpm(model.rpm)), calculated \(SpeedFeedText.rpm(held.rpm))",
                                    symbol: "checkmark.circle.fill", color: .green, button: "Undo", identifier: "material-undo-max-rpm") {
                            model.undoHold()
                        }
                    }
                } header: {
                    SectionTitle("Material")
                } footer: {
                    if isSameAsSource {
                        Text(copyHint).accessibilityIdentifier("material-copy-hint")
                    } else if model.keptNumbers, let operation = model.operation {
                        Text("Your numbers were kept. Tap Reset to default speeds to load the \(operation.title) starting values.")
                            .accessibilityIdentifier("material-kept-numbers")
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
                    if tool.feedKind == .tap {
                        LabeledContent("Pitch") {
                            Text("\(ShopFormat.length(model.pitchInches, unit: model.unit, locale: .current)) \(model.unit.revolutionUnit)")
                        }
                        .accessibilityIdentifier("material-pitch")
                    } else {
                        CalcField(
                            title: chipTitle,
                            unit: tool.kind == .drill || tool.kind == .turning ? model.unit.revolutionUnit : model.unit.chipUnit,
                            value: $model.chip,
                            digits: ShopFormat.lengthDigits(model.unit),
                            fixed: true,
                            pending: model.pending.contains(.chip),
                            onEdit: { model.edited(.chip) },
                            onCalculate: { model.calculate(from: .chip) }
                        )
                    }
                    if tool.kind != .turning {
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
                    }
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
                    // Small and beside the title, so the fields stay above the number pad.
                    HStack {
                        SectionTitle("Speeds and feeds")
                        Spacer()
                        Picker("Units", selection: Binding(get: { model.unit }, set: { model.changeUnit(to: $0) })) {
                            Text("Inch").tag(UnitSystem.inch)
                            Text("Metric").tag(UnitSystem.metric)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("material-units")
                        .frame(width: 130)
                        .textCase(nil)
                    }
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
                        } else if tool.kind == .drill {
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
                if let existing {
                    if let onCopy {
                        Section {
                            Button {
                                save()
                                onCopy(existing)
                            } label: {
                                Label(copyTitle, systemImage: "plus.square.on.square")
                            }
                            .disabled(model.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("material-copy")
                        } footer: {
                            Text("Saves this material, then starts a copy with the same numbers.")
                        }
                    }
                    Section {
                        Button("Delete material", role: .destructive) { deleteMaterial() }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(copying != nil ? "Copy material" : existing == nil ? "Add material" : "Edit material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(model.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSameAsSource)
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

    /// True while a copy still has the name, operation, and machine it was copied from.
    private var isSameAsSource: Bool {
        guard let copying else { return false }
        return model.name == copying.name && model.operation == copying.operation
            && (machine?.id ?? "") == (feeds.machine(for: copying)?.id ?? "")
    }

    private var hasOperations: Bool { !model.toolType.operations.isEmpty }

    private var copyTitle: String { hasOperations ? "Copy to another machine or operation" : "Copy to another machine" }

    private var copyHint: String {
        hasOperations ? "Pick another operation, machine, or material for the copy." : "Pick another machine or material for the copy."
    }

    /// One line under Machine with the real numbers, and a small button on the right.
    private func machineLine(_ text: String, symbol: String, color: Color, button: String, identifier: String,
                             action: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text)
                .foregroundStyle(color == .red ? Color.red : Theme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            Button(button, action: action)
                .fontWeight(.semibold)
                .buttonStyle(.borderless)
                .accessibilityIdentifier(identifier)
        }
        .font(.footnote)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    /// The Library > Machines that run this tool: mills for mill tools, lathes for lathe tools.
    private var machines: [MachineProfile] {
        let lathe = tool.toolType.machine == .lathe
        return feeds.bench.machines
            .filter { (SpeedFeedMachineKind.of($0.type) == .lathe) == lathe }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The picked machine. Nil for any machine, or when it was deleted.
    private var machine: MachineProfile? { machines.first { $0.id == model.machineID } }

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
        if tool.kind == .drill || tool.kind == .turning { return model.unit == .inch ? "IPR" : "MMPR" }
        return "FPT"
    }

    private var speedFooter: String {
        var base = "Type a value, then tap the calculator beside it to work out the others from it. A highlighted calculator means that value has not been calculated yet; Save calculates it."
        if model.showingDefaults {
            base = "Starting values from the Materials list for this tool's size and \(model.toolMaterial.title) tool material. Change any of them to what you run. " + base
        } else if source != nil {
            base += " Reset to default speeds puts back the Materials list values for this tool."
        }
        if tool.toolType == .threadMill { return base + " Thread mill: IPM = RPM × flutes × FPT, the same as NX." }
        switch tool.kind {
        case .endMill: return base + " IPM = RPM × flutes × FPT."
        case .drill: return base + " IPM = RPM × IPR."
        case .tap: return base + " For a tap, IPM is the rigid tapping feed, pitch × RPM. It is not a suggested cutting feed."
        case .turning: return base + " On the lathe, RPM comes from the part diameter: Speed & Feed works it out."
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

/// A small size box for the two-column grid: the title above, the number and its unit below.
/// Typing works like every number field: a value is kept only when it reads as a number.
struct SizeBox: View {
    var title: String
    var unit: String
    @Binding var value: Double
    var digits: Int
    var fixed = false

    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var displayed = ""
    @State private var replacing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                TextField("—", text: $text)
                    .keyboardType(.decimalPad)
                    .font(.body.monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .focused($focused)
                    .accessibilityIdentifier("field-\(title)")
                    .onChange(of: text) { _, newValue in
                        if replacing {
                            replacing = false
                            return
                        }
                        guard focused else { return }
                        guard let parsed = NumberEntry.editedValue(text: newValue, displayed: displayed, locale: .current) else { return }
                        displayed = newValue
                        guard parsed != value else { return }
                        value = parsed
                    }
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.searchFill.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onAppear { show(rendered) }
        .onChange(of: value) { _, newValue in
            if !focused {
                show(rendered)
                return
            }
            let typed = ShopFormat.parseDecimal(text, locale: .current) ?? 0
            if abs(typed - newValue) > 1e-9 { show(rendered) }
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
        if value == 0 { return "" }
        if fixed {
            return ShopFormat.fixed(value, fractionDigits: digits, locale: .current)
        }
        return ShopFormat.trimmed(value, maxDigits: digits, minDigits: 0, locale: .current)
    }
}

/// A size box that picks from a short list, such as the insert shape or hand.
struct ChoiceBox: View {
    var title: String
    var options: [String]
    @Binding var value: String

    var body: some View {
        Menu {
            Button("None") { value = "" }
            ForEach(options, id: \.self) { option in
                Button {
                    value = option
                } label: {
                    if value == option { Label(option, systemImage: "checkmark") } else { Text(option) }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(Theme.secondary)
                Text(value.isEmpty ? "Choose ▾" : "\(value) ▾")
                    .font(.body)
                    .foregroundStyle(value.isEmpty ? Theme.tertiary : Theme.blue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.searchFill.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityIdentifier("field-\(title)")
    }
}
