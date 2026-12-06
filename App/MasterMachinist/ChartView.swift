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

/// The standard tap drill chart: cut taps at 75% thread. Read-only reference.
/// Tap a row for its details, or swipe it to copy it into the Library.
struct ChartScreen: View {
    @Environment(\.modelContext) private var context
    @State private var family: ChartFamily = .unc
    @State private var metricFine = false
    @State private var query = ""
    @State private var addedMessage: String?
    @State private var selected: TapChartRow?
    /// The chart description and calculation note; the choice is remembered.
    @AppStorage("tapChartNotesShown") private var notesShown = true

    private var visible: [TapChartRow] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return TapChart.rows.filter { row in
            if needle.isEmpty { return matchesFamily(row) }
            // A search on the UNC or UNF tab looks in both inch series, so 10-32 UNF
            // is found from the UNC tab. Each row's name says which series it is.
            if family == .metric ? !matchesFamily(row) : row.family != .inch { return false }
            let blob = row.designation + " " + row.drills.both.map(\.drill.name).joined(separator: " ")
            return LibraryText.normalize(blob).contains(LibraryText.normalize(needle))
        }
        .sorted { lhs, rhs in
            if lhs.majorInches != rhs.majorInches { return lhs.majorInches < rhs.majorInches }
            return lhs.pitchInches > rhs.pitchInches
        }
    }

    private var footnote: String {
        family == .metric ? ShopCopy.chartMetricFootnote : ShopCopy.chartFootnote
    }

    private var calculationNote: String {
        family == .metric ? ShopCopy.chartMetricNote : ShopCopy.chartNote
    }

    private func matchesFamily(_ row: TapChartRow) -> Bool {
        switch family {
        case .unc: return row.series == .unc
        case .unf: return row.series == .unf
        case .metric: return row.series == (metricFine ? .metricFine : .metricCoarse)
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
                    Button {
                        withAnimation { notesShown.toggle() }
                    } label: {
                        HStack {
                            Text(notesShown ? "Hide notes" : "Show notes")
                                .font(.footnote.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.footnote.weight(.semibold))
                                .rotationEffect(.degrees(notesShown ? 180 : 0))
                        }
                        .foregroundStyle(Theme.blue)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("chart-notes-toggle")
                    if notesShown {
                        Label(ShopCopy.disclaimer, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Theme.label)
                            .accessibilityIdentifier("chart-safety-note")
                        Text(footnote)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("How the numbers are calculated")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.label)
                            Text(calculationNote)
                                .font(.footnote)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                }
                Section {
                    if visible.isEmpty {
                        Text("No rows")
                            .foregroundStyle(Theme.secondary)
                    }
                    ForEach(visible) { row in
                        Button {
                            selected = row
                        } label: {
                            chartRow(row)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button {
                                addToLibrary(row)
                            } label: {
                                Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                            }
                            .tint(Theme.blue)
                        }
                        .contextMenu {
                            Button {
                                addToLibrary(row)
                            } label: {
                                Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                            }
                        }
                    }
                } header: {
                    TapChartHeader()
                }
            }
            .listStyle(.plain)
        }
        .background(Theme.background)
        .navigationTitle("Tap Drill Chart")
        .navigationBarTitleDisplayMode(.inline)
        .alert(addedMessage ?? "", isPresented: Binding(
            get: { addedMessage != nil },
            set: { if !$0 { addedMessage = nil } }
        )) {
            Button("OK", role: .cancel) { addedMessage = nil }
        }
        .sheet(item: $selected) { row in
            TapChartDetailView(row: row)
        }
    }

    private func chartRow(_ row: TapChartRow) -> some View {
        TapChartRowView(row: row, name: displayName(row))
    }

    /// The tab already says UNC or UNF, so a row on its own tab shows only the size
    /// ("#10-32"). A search hit from the other inch series keeps its series ("#10-32 UNF").
    private func displayName(_ row: TapChartRow) -> String {
        switch (family, row.series) {
        case (.unc, .unc), (.unf, .unf): return row.size
        default: return row.designation
        }
    }

    private func addToLibrary(_ row: TapChartRow) {
        switch LibraryController.addTap(from: row, in: context) {
        case .added(let name):
            addedMessage = "Added \(name) to the Library"
        case .alreadyInLibrary(let name):
            addedMessage = "\(name) at 75% thread is already in the Library"
        }
    }
}

/// Column titles for tap chart lists. Used as a section header, so it stays in view while the list scrolls.
struct TapChartHeader: View {
    var body: some View {
        HStack {
            Text("Thread").frame(maxWidth: .infinity, alignment: .leading)
            Text("Inch drill").frame(width: TapDrillCell.width, alignment: .center)
            Text("Metric drill").frame(width: TapDrillCell.width, alignment: .center)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.secondary)
        .textCase(nil)
        .accessibilityIdentifier("tap-chart-header")
    }
}

/// One tap chart row: thread, then the nearest inch drill and the nearest metric drill, each with its thread %.
struct TapChartRowView: View {
    var row: TapChartRow
    var name: String

    var body: some View {
        HStack {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.label)
                .frame(maxWidth: .infinity, alignment: .leading)
            TapDrillCell(choice: row.drills.inch, unit: row.unit)
            TapDrillCell(choice: row.drills.metric, unit: row.unit)
        }
        .font(.subheadline)
        .foregroundStyle(Theme.label)
    }
}

/// A drill name, and under it the drill's diameter in front of the thread % it gives ("0.2010 · 75.4%").
/// The diameter is in the row's units: inches on inch rows, millimetres on metric rows.
struct TapDrillCell: View {
    static let width: CGFloat = 104
    var choice: TapDrillChoice
    var unit: UnitSystem

    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            Text(choice.drill.name)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(ShopFormat.length(choice.drill.inches, unit: unit, locale: .current)) · \(ShopFormat.percent(choice.percent, locale: .current))")
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.center)
        .frame(width: Self.width, alignment: .center)
    }
}

/// Thread % and size for the inch drill and the metric drill. The same rows show on the tap chart,
/// in tool details, and in the tap and material editors.
struct TapDrillRows: View {
    var drills: TapDrillPair?
    var unit: UnitSystem
    var idPrefix: String

    var body: some View {
        if let drills {
            ForEach(drills.both, id: \.family) { choice in
                let title = choice.family == .inch ? "Inch drill" : "Metric drill"
                LabeledContent(title) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ShopFormat.drill(name: choice.drill.name, inches: choice.drill.inches, unit: unit, locale: .current))
                        Text("\(ShopFormat.percent(choice.percent, locale: .current)) thread")
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("\(idPrefix)-\(choice.family.rawValue)")
            }
        } else {
            Text("Enter the major diameter and pitch to see tap drills.")
                .foregroundStyle(Theme.secondary)
        }
    }
}

/// Read-only details for one tap chart row, with Add to Library.
struct TapChartDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    var row: TapChartRow
    @State private var libraryMessage: String?

    private var unit: UnitSystem { row.unit }

    private func size(_ inches: Double) -> String {
        ShopFormat.length(inches, unit: unit, locale: .current) + " " + unit.lengthUnit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thread") {
                    LabeledContent("Thread", value: row.designation)
                    LabeledContent("Thread type", value: row.series.title)
                    LabeledContent("Major Ø", value: size(row.majorInches))
                    if unit == .inch {
                        LabeledContent("TPI", value: ShopFormat.trimmed(1 / row.pitchInches, maxDigits: 1, minDigits: 0, locale: .current))
                    }
                    LabeledContent("Pitch", value: size(row.pitchInches))
                }
                Section {
                    LabeledContent("Thread %", value: ShopFormat.percent(TapChart.cutTargetPercent, locale: .current))
                    LabeledContent("75% hole", value: size(row.calculatedHoleInches))
                    TapDrillRows(drills: row.drills, unit: unit, idPrefix: "chart-drill")
                } header: {
                    Text("Tap drills")
                } footer: {
                    Text("Standard reference, cut tap. Under each drill is the thread % it really gives. These are hole sizes, not cutting speeds. \(ShopCopy.disclaimer)")
                }
                Section {
                    Button {
                        switch LibraryController.addTap(from: row, in: context) {
                        case .added(let name):
                            libraryMessage = "Added \(name) to the Library"
                        case .alreadyInLibrary(let name):
                            libraryMessage = "\(name) at 75% thread is already in the Library"
                        }
                    } label: {
                        Label("Add to Library", systemImage: "plus.rectangle.on.folder")
                    }
                    .accessibilityIdentifier("chart-add-to-library")
                    if let libraryMessage {
                        Text(libraryMessage)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                } footer: {
                    Text("The Library gets its own copy. You can change it there without changing this chart.")
                }
            }
            .navigationTitle(row.designation)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
