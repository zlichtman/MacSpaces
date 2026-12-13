import SwiftUI

/// A page's views, picked in the dock's middle group while the page is open (Music's Playing,
/// Stats and Backups; Calendar and Life; Terminal's tabs). Settings → Dock → Page views has a
/// switch for each; the ones switched off are stored comma-separated under `hiddenKey`.
/// Every view shows by default, the last visible one can't be switched off, and a page with
/// one view left shows no group.
protocol PageViewOption: CaseIterable, Identifiable, Hashable, RawRepresentable where RawValue == String {
    associatedtype Glyph: View
    /// The key that stores the views switched off, comma-separated.
    static var hiddenKey: String { get }
    var title: String { get }
    func glyph(size: CGFloat) -> Glyph
}

extension PageViewOption {
    /// The raw values in `raw`, comma-separated.
    static func hidden(_ raw: String) -> Set<String> {
        Set(raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    }

    /// The views showing, in the dock's order; all of them if every one is hidden.
    static func visible(hidden raw: String) -> [Self] {
        let hidden = hidden(raw)
        let all = Array(allCases)
        let shown = all.filter { !hidden.contains($0.rawValue) }
        return shown.isEmpty ? all : shown
    }

    /// The view the page shows: the saved one while it's visible, else the first visible.
    static func current(_ saved: Self, hidden raw: String) -> Self {
        let shown = visible(hidden: raw)
        return shown.contains(saved) ? saved : shown.first ?? saved
    }

    /// `raw` with `item` shown or hidden; hiding the last visible view changes nothing.
    static func setting(_ item: Self, shown: Bool, in raw: String) -> String {
        let all = Array(allCases).map(\.rawValue)
        var hidden = hidden(raw).intersection(all)
        if shown { hidden.remove(item.rawValue) } else { hidden.insert(item.rawValue) }
        guard hidden.count < all.count else { return raw }
        return all.filter(hidden.contains).joined(separator: ",")
    }

    /// The buttons the dock's group shows for this page: none with one view left.
    static func dockCount(hidden raw: String) -> Int {
        let count = visible(hidden: raw).count
        return count > 1 ? count : 0
    }
}

/// One view's button in a page's dock group: its glyph in a circle, the selected one in the
/// accent with a highlight that slides between buttons (`id` in `namespace`).
struct DockViewIcon<Glyph: View>: View {
    let selected: Bool
    let id: String
    let namespace: Namespace.ID
    let glyph: Glyph
    @ObservedObject private var theme = ThemeStore.shared
    @Environment(\.dockMetrics) private var metrics

    init(selected: Bool, id: String, in namespace: Namespace.ID, @ViewBuilder glyph: () -> Glyph) {
        self.selected = selected
        self.id = id
        self.namespace = namespace
        self.glyph = glyph()
    }

    var body: some View {
        glyph
            .frame(width: metrics.button, height: 30).contentShape(Circle())
            .foregroundStyle(selected ? theme.notch.accent : theme.nookForeground.opacity(0.65))
            .background {
                if selected {
                    Circle().fill(theme.notch.accent.opacity(0.14)).matchedGeometryEffect(id: id, in: namespace)
                }
            }
    }
}
