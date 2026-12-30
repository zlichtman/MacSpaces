import SwiftUI

/// The views of every page that has them (Music, Calendar, Terminal): a switch for each, in the
/// dock's order. A view switched off leaves its page and the page's dock group; the last one
/// showing can't be switched off, and a page with one view left shows no group.
struct PageViewsCard: View {
    @AppStorage(MusicView.hiddenKey) private var musicHidden = ""
    @AppStorage(CalendarPageView.hiddenKey) private var calendarHidden = ""
    @AppStorage(CodingPanel.Tab.hiddenKey) private var terminalHidden = ""

    var body: some View {
        SettingsCard("Page views", systemImage: "square.split.2x1") {
            Text("Choose the views each page offers in the dock while it's open. One always stays.")
                .font(.caption).foregroundStyle(.secondary)
            PageViewsSection<MusicView>(page: .music, hidden: $musicHidden)
            PageViewsSection<CalendarPageView>(page: .calendar, hidden: $calendarHidden)
            PageViewsSection<CodingPanel.Tab>(page: .terminal, hidden: $terminalHidden)
        }
    }
}

/// One page's views in `PageViewsCard`: the page's name, then a row per view.
private struct PageViewsSection<Option: PageViewOption>: View {
    let page: NotchTab
    @Binding var hidden: String
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        let visible = Option.visible(hidden: hidden)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: page.systemImage).frame(width: 24)
                Text(page.title)
            }
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.top, 6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(Array(Option.allCases)) { item in
                row(item, shown: visible.contains(item), last: visible.count == 1)
            }
        }
    }

    private func row(_ item: Option, shown: Bool, last: Bool) -> some View {
        HStack(spacing: 10) {
            item.glyph(size: 12)
                .foregroundStyle(shown ? theme.settings.accent : .secondary)
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text(item.title).font(.system(size: 13, weight: .medium))
            Spacer()
            Toggle("", isOn: Binding(get: { shown }, set: { value in
                hidden = Option.setting(item, shown: value, in: hidden)
            }))
            .toggleStyle(.switch).labelsHidden().controlSize(.small)
            .disabled(shown && last)
            .help(shown && last ? "One view always shows" : "")
            .accessibilityLabel("Show \(item.title) on the \(page.title) page")
        }
        .frame(height: 30)
    }
}
