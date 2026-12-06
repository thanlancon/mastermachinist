import SwiftUI
import MachinistCore

/// Reference chart of stock drill sizes: number, letter, fraction, and metric.
struct DrillChartScreen: View {
    /// When set, the screen is a picker: tapping a drill calls this and closes the sheet.
    var onPick: ((DrillSize) -> Void)? = nil
    var startMetric = false

    @Environment(\.dismiss) private var dismiss

    init(onPick: ((DrillSize) -> Void)? = nil, startMetric: Bool = false) {
        self.onPick = onPick
        self.startMetric = startMetric
        _filter = State(initialValue: startMetric ? .metric : .allInch)
    }

    private enum Filter: String, CaseIterable, Identifiable {
        case allInch, number, letter, fraction, metric
        var id: String { rawValue }
        var title: String {
            switch self {
            case .allInch: return "All inch"
            case .number: return "Number"
            case .letter: return "Letter"
            case .fraction: return "Fraction"
            case .metric: return "Metric"
            }
        }
        var series: Set<DrillSeries> {
            switch self {
            case .allInch: return [.number, .letter, .fraction]
            case .number: return [.number]
            case .letter: return [.letter]
            case .fraction: return [.fraction]
            case .metric: return [.metric]
            }
        }
    }

    @State private var filter: Filter
    @State private var query = ""
    @State private var addedMessage: String?
    @Environment(\.modelContext) private var context

    private var visible: [DrillSize] {
        DrillSizeChart.search(
            DrillSizeChart.rows(filter.series),
            query: query,
            metric: filter == .metric
        )
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Drills", selection: $filter) {
                ForEach(Filter.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .accessibilityIdentifier("drill-filter")

            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Search drill or size, e.g. #7 or 0.201", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("drill-search")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.searchFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16)

            List {
                Section {
                    if visible.isEmpty {
                        Text("No drills match.")
                            .foregroundStyle(Theme.secondary)
                    }
                    ForEach(visible) { row in
                        if let onPick {
                            Button {
                                onPick(row)
                                dismiss()
                            } label: {
                                drillRow(row)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pick-drill-\(row.name)")
                        } else {
                            drillRow(row)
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
                    }
                } header: {
                    header
                } footer: {
                    Text((onPick == nil ? "Standard reference. Swipe a drill to add it to the Library. " : "") + "Searching a decimal shows drills within 0.005 in, or 0.15 mm for metric sizes. Check sizes against the drill maker's data before cutting.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .listStyle(.plain)
        }
        .background(Theme.background)
        .alert(addedMessage ?? "", isPresented: Binding(
            get: { addedMessage != nil },
            set: { if !$0 { addedMessage = nil } }
        )) {
            Button("OK", role: .cancel) { addedMessage = nil }
        }
        .navigationTitle(onPick == nil ? "Drill Size Chart" : "Choose a drill")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if onPick != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func addToLibrary(_ size: DrillSize) {
        switch LibraryController.addDrill(size, in: context) {
        case .added(let name):
            addedMessage = "Added \(name) to the Library"
        case .alreadyInLibrary(let name):
            addedMessage = "A \(name) is already in the Library"
        }
    }

    private var header: some View {
        HStack {
            Text("Drill").frame(maxWidth: .infinity, alignment: .leading)
            Text("Inch").frame(width: 84, alignment: .trailing)
            Text("mm").frame(width: 72, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.secondary)
        .textCase(nil)
        .accessibilityIdentifier("drill-chart-header")
    }

    private func drillRow(_ row: DrillSize) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                if filter == .allInch {
                    Text(row.series.title)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ShopFormat.fixed(row.inches, fractionDigits: 4, locale: .current))
                .frame(width: 84, alignment: .trailing)
                .monospacedDigit()
            Text(ShopFormat.fixed(row.millimeters, fractionDigits: 3, locale: .current))
                .frame(width: 72, alignment: .trailing)
                .monospacedDigit()
        }
        .font(.subheadline)
        .foregroundStyle(Theme.label)
        .accessibilityElement(children: .combine)
    }
}

/// A button that opens the drill list and returns the chosen drill.
struct ChooseDrillButton: View {
    var title = "Choose from drill chart"
    var metric: Bool
    var onPick: (DrillSize) -> Void
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(title, systemImage: "list.bullet.rectangle")
                .font(.subheadline)
        }
        .sheet(isPresented: $showing) {
            NavigationStack {
                DrillChartScreen(onPick: onPick, startMetric: metric)
            }
        }
    }
}

/// A button that opens a short list of sizes (for example common end mills) and returns the one tapped.
struct ChooseSizeButton: View {
    var title: String
    var listTitle: String
    var sizes: [DrillSize]
    var onPick: (DrillSize) -> Void
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(title, systemImage: "list.bullet.rectangle")
                .font(.subheadline)
        }
        .sheet(isPresented: $showing) {
            NavigationStack {
                List {
                    Section {
                        ForEach(sizes) { size in
                            Button {
                                onPick(size)
                                showing = false
                            } label: {
                                HStack {
                                    Text(size.name).font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(ShopFormat.fixed(size.inches, fractionDigits: 4, locale: .current))
                                        .monospacedDigit()
                                        .frame(width: 84, alignment: .trailing)
                                    Text(ShopFormat.fixed(size.millimeters, fractionDigits: 3, locale: .current))
                                        .monospacedDigit()
                                        .frame(width: 72, alignment: .trailing)
                                }
                                .font(.subheadline)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pick-size-\(size.name)")
                        }
                    } header: {
                        HStack {
                            Text("Size").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Inch").frame(width: 84, alignment: .trailing)
                            Text("mm").frame(width: 72, alignment: .trailing)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondary)
                        .textCase(nil)
                    }
                }
                .listStyle(.plain)
                .navigationTitle(listTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showing = false }
                    }
                }
            }
        }
    }
}

/// A button that opens the standard tap chart and returns the row tapped. The row only fills in
/// the editor: the Library tool keeps its own copy of the values.
struct ChooseTapButton: View {
    var metric: Bool
    var onPick: (TapChartRow) -> Void
    @State private var showing = false
    @State private var query = ""

    private var rows: [TapChartRow] {
        let needle = LibraryText.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return TapChart.rows
            .filter { ($0.family == .metric) == metric }
            .filter { needle.isEmpty || LibraryText.normalize($0.designation).contains(needle) }
            .sorted { lhs, rhs in
                if lhs.majorInches != rhs.majorInches { return lhs.majorInches < rhs.majorInches }
                return lhs.pitchInches > rhs.pitchInches
            }
    }

    var body: some View {
        Button {
            showing = true
        } label: {
            Label("Choose from tap chart", systemImage: "list.bullet.rectangle")
                .font(.subheadline)
        }
        .sheet(isPresented: $showing) {
            NavigationStack {
                List {
                    Section {
                        ForEach(rows) { row in
                            Button {
                                onPick(row)
                                showing = false
                            } label: {
                                TapChartRowView(row: row, name: row.designation)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pick-tap-\(row.designation)")
                        }
                    } header: {
                        TapChartHeader()
                    }
                }
                .listStyle(.plain)
                .searchable(text: $query, prompt: "Search thread")
                .navigationTitle(metric ? "Metric taps" : "Inch taps")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showing = false }
                    }
                }
            }
        }
    }
}
