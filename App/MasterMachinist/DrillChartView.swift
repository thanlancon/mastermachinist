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
                    header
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
                        }
                    }
                } footer: {
                    Text("Searching a decimal shows drills within 0.005 in, or 0.15 mm for metric sizes. Check sizes against the drill maker's data before cutting.")
                }
            }
            .listStyle(.insetGrouped)
        }
        .background(Theme.background)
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

    private var header: some View {
        HStack {
            Text("Drill").frame(maxWidth: .infinity, alignment: .leading)
            Text("Inch").frame(width: 84, alignment: .trailing)
            Text("mm").frame(width: 72, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.secondary)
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
            Text(ShopFormat.fixed(row.millimeters, fractionDigits: 2, locale: .current))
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
    var title = "Choose from drill list"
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
