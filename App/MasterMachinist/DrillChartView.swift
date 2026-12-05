import SwiftUI
import MachinistCore

/// Reference chart of stock drill sizes: number, letter, fraction, and metric.
struct DrillChartScreen: View {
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

    @State private var filter: Filter = .allInch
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
                        drillRow(row)
                    }
                } footer: {
                    Text("Searching a decimal shows drills within 0.005 in, or 0.15 mm for metric sizes. Check sizes against the drill maker's data before cutting.")
                }
            }
            .listStyle(.insetGrouped)
        }
        .background(Theme.background)
        .navigationTitle("Drill Size Chart")
        .navigationBarTitleDisplayMode(.inline)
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
