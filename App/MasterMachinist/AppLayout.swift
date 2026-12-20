import SwiftUI
import UIKit
import MachinistCore

/// The one in | mm choice for the whole app. Every screen with numbers shows it as its first row.
enum AppUnit {
    static let key = "feedsUnit"

    static var current: UnitSystem {
        UnitSystem(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .inch
    }
}

/// The gray in | mm switch, drawn as the first row of a list, with no white card behind it.
struct UnitSwitchRow: View {
    @Binding var unit: UnitSystem

    var body: some View {
        Section {
            Picker("Units", selection: $unit) {
                Text("in").tag(UnitSystem.inch)
                Text("mm").tag(UnitSystem.metric)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("unit-switch")
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(8)
    }
}

/// A gray segmented switch under the search bar (Tap / Drill, G / M, Inch / Metric), drawn as a list row.
struct TabsRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]
    var identifier: String

    var body: some View {
        Section {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].1).tag(options[index].0)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(identifier)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(8)
    }
}

/// A key and value row: label on the left, gray value on the right.
struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// Two lines: a title and a small gray subtitle, used on lists.
struct TitleSubtitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// The ⋯ button at the top right that holds extras.
struct MoreMenu<Content: View>: View {
    var identifier: String
    @ViewBuilder var content: Content

    var body: some View {
        Menu {
            content
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier(identifier)
    }
}

/// A gray block of code in monospace with a copy button.
struct CopyableCode: View {
    let text: String
    var identifier: String

    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(text)
                .font(.system(.subheadline, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                UIPasteboard.general.string = text
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.footnote)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(copied ? "Copied" : "Copy")
            .accessibilityIdentifier(identifier)
        }
        .padding(10)
        .background(Theme.searchFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// A big title with a star after it, as the first row of a detail page.
struct StarTitleRow: View {
    let title: String
    let starred: Bool
    var identifier: String
    var starIdentifier = "star-button"
    let toggle: () -> Void

    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(identifier)
                Button(action: toggle) {
                    Image(systemName: starred ? "star.fill" : "star")
                        .font(.title2)
                        .foregroundStyle(starred ? Theme.star : Theme.label)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(starred ? "Unfavorite" : "Favorite")
                .accessibilityIdentifier(starIdentifier)
                Spacer(minLength: 0)
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(4)
    }
}

/// A section heading in the pictures' style: small, gray, upper case.
struct SectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.secondary)
            .textCase(.uppercase)
    }
}

/// The back link in the pictures' style: "‹ Library" in blue, saying where you came from.
private struct BackLink: ViewModifier {
    let title: String
    @Environment(\.dismiss) private var dismiss

    private var link: some View {
        Button {
            dismiss()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                Text(title)
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.blue)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier("back-link")
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { link }
                        .sharedBackgroundVisibility(.hidden)
                }
        } else {
            content
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { link }
                }
        }
    }
}

extension View {
    /// Replaces the system back button with "‹ title", the screen this one was opened from.
    func backLink(_ title: String) -> some View {
        modifier(BackLink(title: title))
    }
}

/// Keeps the edge swipe that goes back working when a screen uses its own back link.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
