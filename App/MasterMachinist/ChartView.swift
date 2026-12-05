import SwiftUI
import SwiftData
import MachinistCore

private enum ChartFamily: String, CaseIterable, Identifiable {
    case unc, unf, metric
    var id: String { rawValue }
    var title: String {
        switch self {
        case .unc: return "UNC"
        case .unf: return "UNF"
        case .metric: return "Metric"
        }
    }
}

struct ChartScreen: View {
    @Environment(\.modelContext) private var context
    @Query private var edits: [SDChartEdit]
    @State private var family: ChartFamily = .unc
    @State private var metricFine = false
    /// The chart shows cut taps only, at 75% thread.
    private let style: TapStyle = .cut
    @State private var query = ""
    @State private var addedMessage: String?
    @State private var editing: TapChartRow?
    @State private var creating = false

    private var rows: [TapChartRow] {
        TapChart.resolve(LibraryController.chartSnapshot(edits))
    }

    private var visible: [TapChartRow] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return rows.filter { row in
            if row.style != style { return false }
            if needle.isEmpty { return matchesFamily(row) }
            // A search on the UNC or UNF tab looks in both inch series, so 10-32 UNF
            // is found from the UNC tab. Each row's name says which series it is.
            if family == .metric ? !matchesFamily(row) : row.family != .inch { return false }
            let blob = row.designation + " " + row.drill.name
            return LibraryText.normalize(blob).contains(LibraryText.normalize(needle))
        }
        .sorted { lhs, rhs in
            if lhs.majorInches != rhs.majorInches { return lhs.majorInches < rhs.majorInches }
            return lhs.pitchInches > rhs.pitchInches
        }
    }


    private var footnote: String {
        switch (family, style) {
        case (.metric, .cut): return ShopCopy.chartMetricFootnote
        case (.metric, .form): return ShopCopy.chartMetricFormFootnote
        case (_, .cut): return ShopCopy.chartFootnote
        case (_, .form): return ShopCopy.chartFormFootnote
        }
    }

    private var calculationNote: String {
        family == .metric ? ShopCopy.chartMetricNote : ShopCopy.chartNote
    }

    private func matchesFamily(_ row: TapChartRow) -> Bool {
        switch family {
        case .unc:
            return row.series == .unc || (row.series == .custom && row.family == .inch)
        case .unf:
            return row.series == .unf
        case .metric:
            if metricFine {
                return row.series == .metricFine
            }
            return row.series == .metricCoarse || (row.series == .custom && row.family == .metric)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
                Picker("Series", selection: $family) {
                    ForEach(ChartFamily.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                if family == .metric {
                    Picker("Pitch", selection: $metricFine) {
                        Text("Coarse").tag(false)
                        Text("Fine").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                }

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                    TextField("Search thread or drill", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("chart-search")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.searchFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)

                List {
                    Section {
                        Label(ShopCopy.disclaimer, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Theme.label)
                            .accessibilityIdentifier("chart-safety-note")
                        Text(footnote)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                        DisclosureGroup("How the numbers are calculated") {
                            Text(calculationNote)
                                .font(.footnote)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Section {
                        header
                        if visible.isEmpty {
                            Text("No rows")
                                .foregroundStyle(Theme.secondary)
                        }
                        ForEach(visible) { row in
                            Button {
                                editing = row
                            } label: {
                                chartRow(row)
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button {
                                    addToLibrary(row)
                                } label: {
                                    Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                                }
                                .tint(Theme.blue)
                                if !row.isShipped {
                                    Button("Delete", role: .destructive) {
                                        deleteCustom(row)
                                    }
                                }
                            }
                            .contextMenu {
                                Button {
                                    addToLibrary(row)
                                } label: {
                                    Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .background(Theme.background)
            .navigationTitle("Tap Drill Chart")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        creating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add thread")
                }
            }
            .alert(addedMessage ?? "", isPresented: Binding(
                get: { addedMessage != nil },
                set: { if !$0 { addedMessage = nil } }
            )) {
                Button("OK", role: .cancel) { addedMessage = nil }
            }
            .sheet(item: $editing) { row in
                ChartEditor(row: row, isNew: false)
            }
            .sheet(isPresented: $creating) {
                ChartEditor(row: blankCustom(), isNew: true)
            }
    }

    private var header: some View {
        HStack {
            Text("Thread").frame(maxWidth: .infinity, alignment: .leading)
            Text("75% hole").frame(width: 72, alignment: .trailing)
            Text("Drill").frame(width: 72, alignment: .trailing)
            Text("Actual").frame(width: 64, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.secondary)
    }

    private func chartRow(_ row: TapChartRow) -> some View {
        let metric = row.family == .metric
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName(row))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.label)
                if row.drillPinned || !row.note.isEmpty {
                    Text([row.drillPinned ? "Edited" : nil, row.note.isEmpty ? nil : row.note].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ShopFormat.calculatedHole(row.calculatedHoleInches, metric: metric, locale: .current))
                .frame(width: 72, alignment: .trailing)
            Text(row.drill.name)
                .frame(width: 72, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(ShopFormat.percent(row.actualPercent, locale: .current))
                .frame(width: 64, alignment: .trailing)
        }
        .font(.subheadline)
        .foregroundStyle(Theme.label)
    }

    /// The tab already says UNC or UNF, so a row on its own tab shows only the size
    /// ("#10-32"). A search hit from the other inch series keeps its series ("#10-32 UNF").
    private func displayName(_ row: TapChartRow) -> String {
        let suffix: String
        switch (family, row.series) {
        case (.unc, .unc): suffix = " UNC"
        case (.unf, .unf): suffix = " UNF"
        default: return row.designation
        }
        guard row.designation.hasSuffix(suffix) else { return row.designation }
        return String(row.designation.dropLast(suffix.count))
    }

    private func blankCustom() -> TapChartRow {
        let metric = family == .metric
        let series: ThreadSeries = {
            switch family {
            case .unc: return .unc
            case .unf: return .unf
            case .metric: return metricFine ? .metricFine : .metricCoarse
            }
        }()
        return TapChartRow(
            id: "custom-\(UUID().uuidString)",
            series: series,
            style: style,
            designation: "",
            majorInches: 0,
            pitchInches: 0,
            targetPercent: style == .form ? TapChart.formTargetPercent : TapChart.cutTargetPercent,
            calculatedHoleInches: 0,
            drill: StandardDrill(name: "", inches: 0),
            actualPercent: 0,
            isShipped: false,
            isHidden: false,
            note: "",
            drillPinned: false,
            family: metric ? .metric : .inch
        )
    }

    private func addToLibrary(_ row: TapChartRow) {
        switch LibraryController.addTap(from: row, in: context) {
        case .added(let name):
            addedMessage = "Added \(name) to the Library"
        case .alreadyInLibrary(let name):
            addedMessage = "\(name) with this drill is already in the Library"
        }
    }

    private func deleteCustom(_ row: TapChartRow) {
        let edits = (try? context.fetch(FetchDescriptor<SDChartEdit>())) ?? []
        if let edit = edits.first(where: { $0.rowID == row.id && $0.isCustom }) {
            context.delete(edit)
            context.saveOrReport()
        }
    }
}

struct ChartEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    var row: TapChartRow
    var isNew: Bool

    @State private var designation: String
    @State private var series: ThreadSeries
    @State private var style: TapStyle
    @State private var major: Double
    @State private var pitch: Double
    @State private var percent: Double
    @State private var drill: Double
    @State private var pinDrill: Bool
    @State private var note: String
    @State private var unit: UnitSystem
    @State private var libraryMessage: String?

    init(row: TapChartRow, isNew: Bool) {
        self.row = row
        self.isNew = isNew
        _designation = State(initialValue: row.designation)
        _series = State(initialValue: row.series == .custom ? .unc : row.series)
        _style = State(initialValue: row.style)
        let metric = row.family == .metric
        _unit = State(initialValue: metric ? .metric : .inch)
        _major = State(initialValue: metric ? UnitConversion.millimeters(inches: row.majorInches) : row.majorInches)
        _pitch = State(initialValue: metric ? UnitConversion.millimeters(inches: row.pitchInches) : row.pitchInches)
        _percent = State(initialValue: row.targetPercent)
        _drill = State(initialValue: metric ? UnitConversion.millimeters(inches: row.drill.inches) : row.drill.inches)
        _pinDrill = State(initialValue: row.drillPinned)
        _note = State(initialValue: row.note)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thread") {
                    TextField("Designation", text: $designation)
                    Picker("Series", selection: $series) {
                        Text("UNC").tag(ThreadSeries.unc)
                        Text("UNF").tag(ThreadSeries.unf)
                        Text("Metric coarse").tag(ThreadSeries.metricCoarse)
                        Text("Metric fine").tag(ThreadSeries.metricFine)
                    }
                    .disabled(!isNew && row.isShipped)
                    Picker("Units", selection: Binding(
                        get: { unit },
                        set: { newUnit in
                            guard newUnit != unit else { return }
                            major = Self.convert(major, from: unit, to: newUnit)
                            pitch = Self.convert(pitch, from: unit, to: newUnit)
                            drill = Self.convert(drill, from: unit, to: newUnit)
                            unit = newUnit
                        }
                    )) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                    .disabled(!isNew && row.isShipped)
                    NumberField(title: "Major Ø", unit: unit.lengthUnit, value: $major, digits: 4) { refreshFromPercent() }
                        .disabled(row.isShipped && !isNew)
                    NumberField(title: "Pitch", unit: unit.lengthUnit, value: $pitch, digits: 4) { refreshFromPercent() }
                        .disabled(row.isShipped && !isNew)
                }
                Section("Hole") {
                    NumberField(title: "Target", unit: "%", value: $percent, digits: 1) { refreshFromPercent() }
                    NumberField(title: "Drill", unit: unit.lengthUnit, value: $drill, digits: 4) { pinDrill = true }
                    Toggle(row.isShipped && !isNew ? "Keep this drill instead of the chart size" : "Keep this drill instead of the nearest size", isOn: $pinDrill)
                    if let preview {
                        LabeledContent("Calculated hole") {
                            Text(ShopFormat.calculatedHole(preview.calculatedHoleInches, metric: unit == .metric, locale: .current))
                        }
                        LabeledContent("Drill") { Text(preview.drill.name) }
                        LabeledContent("Actual thread") { Text(ShopFormat.percent(preview.actualPercent, locale: .current)) }
                    }
                    TextField("Note", text: $note)
                }
                Text("These are hole sizes, not cutting speeds. \(ShopCopy.disclaimer)")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                if !isNew {
                    Section {
                        Button {
                            if let preview {
                                switch LibraryController.addTap(from: preview, in: context) {
                                case .added(let name):
                                    libraryMessage = "Added \(name) to the Library"
                                case .alreadyInLibrary(let name):
                                    libraryMessage = "\(name) with this drill is already in the Library"
                                }
                            }
                        } label: {
                            Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                        }
                        .disabled(preview == nil)
                        .accessibilityIdentifier("chart-add-to-library")
                        if let libraryMessage {
                            Text(libraryMessage)
                                .font(.footnote)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Section {
                        if row.isShipped {
                            Button("Reset this shipped row", role: .destructive) { resetShipped() }
                        } else {
                            Button("Delete custom size", role: .destructive) { deleteCustom() }
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Add size" : "Edit row")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(preview == nil || major <= 0 || pitch <= 0 || designation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isNew)
                }
            }
        }
    }

    private static func convert(_ value: Double, from: UnitSystem, to: UnitSystem) -> Double {
        let inches = from == .metric ? UnitConversion.inches(millimeters: value) : value
        return to == .metric ? UnitConversion.millimeters(inches: inches) : inches
    }

    private var majorInches: Double {
        unit == .metric ? UnitConversion.inches(millimeters: major) : major
    }

    private var pitchInches: Double {
        unit == .metric ? UnitConversion.inches(millimeters: pitch) : pitch
    }

    private var preview: TapChartRow? {
        TapChart.make(
            id: row.id,
            series: isNew || !row.isShipped ? series : row.series,
            style: isNew || !row.isShipped ? style : row.style,
            designation: designation,
            major: majorInches,
            pitch: pitchInches,
            target: percent,
            family: unit == .metric ? .metric : .inch,
            pinned: pinDrill ? (unit == .metric ? UnitConversion.inches(millimeters: drill) : drill) : nil,
            note: note,
            shipped: row.isShipped && !isNew,
            hidden: row.isHidden,
            published: (row.isShipped && !isNew) ? TapChart.publishedDrill(id: row.id) : nil
        )
    }

    private func refreshFromPercent() {
        guard !pinDrill else { return }
        if row.isShipped && !isNew, let published = TapChart.publishedDrill(id: row.id) {
            drill = unit == .metric ? UnitConversion.millimeters(inches: published.inches) : published.inches
            return
        }
        guard let hole = ShopMath.drillDiameter(major: majorInches, pitch: pitchInches, percent: percent, style: isNew || !row.isShipped ? style : row.style) else { return }
        let nearest = DrillCatalog.nearest(toInches: hole, family: unit == .metric ? .metric : .inch)
        drill = unit == .metric ? UnitConversion.millimeters(inches: nearest.inches) : nearest.inches
    }

    private func save() {
        guard let preview else { return }
        let edit = LibraryController.upsertChartEdit(for: preview, in: context)
        if isNew || !row.isShipped {
            edit.isCustom = true
            edit.seriesRaw = series.rawValue
            edit.styleRaw = style.rawValue
            edit.designation = designation.trimmingCharacters(in: .whitespacesAndNewlines)
            edit.majorInches = majorInches
            edit.pitchInches = pitchInches
            edit.familyRaw = (unit == .metric ? DrillFamily.metric : DrillFamily.inch).rawValue
            edit.targetPercent = percent
            edit.hasTargetOverride = true
            edit.hasDrillOverride = pinDrill
            edit.drillInches = unit == .metric ? UnitConversion.inches(millimeters: drill) : drill
            edit.note = note
        } else {
            edit.isCustom = false
            edit.hasTargetOverride = abs(percent - (row.style == .form ? TapChart.formTargetPercent : TapChart.cutTargetPercent)) > 0.05
            edit.targetPercent = percent
            edit.hasDrillOverride = pinDrill
            edit.drillInches = unit == .metric ? UnitConversion.inches(millimeters: drill) : drill
            edit.note = note
        }
        context.saveOrReport()
        dismiss()
    }

    private func resetShipped() {
        let all = (try? context.fetch(FetchDescriptor<SDChartEdit>())) ?? []
        if let edit = all.first(where: { $0.rowID == row.id && !$0.isCustom }) {
            context.delete(edit)
            context.saveOrReport()
        }
        dismiss()
    }

    private func deleteCustom() {
        let all = (try? context.fetch(FetchDescriptor<SDChartEdit>())) ?? []
        if let edit = all.first(where: { $0.rowID == row.id && $0.isCustom }) {
            context.delete(edit)
            context.saveOrReport()
        }
        dismiss()
    }
}
