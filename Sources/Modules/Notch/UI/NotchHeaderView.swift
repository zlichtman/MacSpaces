import SwiftUI
import Combine

/// The dock's button size: full size when everything fits under the panel, narrower steps when a
/// long dock and a page's own group (Music's and Calendar's views, Terminal's tabs, Home profiles) would
/// overflow it. Buttons keep their 30 pt height, so the capsules never change height.
struct DockMetrics: Equatable {
    var button: CGFloat = 30
    var spacing: CGFloat = 3

    static let standard = DockMetrics()
    /// Widest first; the last one fits all 14 pages beside Terminal's five tabs and three controls.
    static let steps = [DockMetrics(), DockMetrics(button: 28, spacing: 2), DockMetrics(button: 26, spacing: 2),
                        DockMetrics(button: 24, spacing: 2), DockMetrics(button: 24, spacing: 1)]

    /// A capsule of `count` buttons, with its 4 pt padding each side; 0 for none.
    func width(_ count: Int) -> CGFloat {
        count > 0 ? CGFloat(count) * button + CGFloat(count - 1) * spacing + 8 : 0
    }

    /// The widest step whose capsules (8 pt apart) fit `available`, else the narrowest.
    static func fitting(_ groups: [Int], in available: CGFloat) -> DockMetrics {
        let shown = groups.filter { $0 > 0 }
        return steps.first { step in
            shown.reduce(0) { $0 + step.width($1) } + CGFloat(max(0, shown.count - 1)) * 8 <= available
        } ?? steps[steps.count - 1]
    }
}

private struct DockMetricsKey: EnvironmentKey {
    static let defaultValue = DockMetrics.standard
}

extension EnvironmentValues {
    /// The dock's button size, set by `NotchHeaderView` for every group in it.
    var dockMetrics: DockMetrics {
        get { self[DockMetricsKey.self] }
        set { self[DockMetricsKey.self] = newValue }
    }
}

/// App navigation lives below the panel; Home retains the user's widget layout.
struct NotchHeaderView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var settings: NookSettings
    @ObservedObject private var theme = ThemeStore.shared
    @Namespace private var selection
    /// Whether the Music controls include the playlist button; the header doesn't observe
    /// nowPlaying, so this state is what redraws the capsule's width when it changes.
    @State private var hasMusicPlaylist: Bool
    /// The views switched off in Settings → Dock → Page views, so hiding one redraws its group.
    @AppStorage(WidgetOptions.Keys.terminalHiddenTabs) private var terminalHiddenTabs = ""
    @AppStorage(WidgetOptions.Keys.musicHiddenViews) private var musicHiddenViews = ""
    @AppStorage(WidgetOptions.Keys.calendarHiddenViews) private var calendarHiddenViews = ""


    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
        self.settings = viewModel.settings
        _hasMusicPlaylist = State(initialValue: MusicDockControls.hasPlaylist(for: viewModel.nowPlaying.info))
    }

    var body: some View {
        let maximumWidth = min(NotchViewModel.standardPageWidth, viewModel.expandedSize.width) - 16
        let settingsButtons = 1 + (settings.showDockPin ? 1 : 0) + (settings.showDockClose ? 1 : 0)
        let hasProfiles = viewModel.selectedTab == .nook && settings.profiles.count > 1
        // A page's own views, when there's more than one to choose from (Music's group also
        // holds Apple Music's playlist).
        let musicButtons = MusicViewButtons.count(hasPlaylist: hasMusicPlaylist, hidden: musicHiddenViews)
        let hasMusic = viewModel.selectedTab == .music && musicButtons > 0
        let calendarViews = CalendarPageView.dockCount(hidden: calendarHiddenViews)
        let hasCalendar = viewModel.selectedTab == .calendar && calendarViews > 0
        let terminalTabs = CodingPanel.Tab.dockCount(hidden: terminalHiddenTabs)
        let hasTerminal = viewModel.selectedTab == .terminal && terminalTabs > 0
        let middleButtons = hasMusic ? musicButtons : hasCalendar ? calendarViews
            : hasTerminal ? terminalTabs : hasProfiles ? settings.profiles.count : 0
        // Narrower buttons when the pages, the page's own group and the controls won't all fit.
        let metrics = DockMetrics.fitting([settings.dockPages.count, middleButtons, settingsButtons], in: maximumWidth)
        let settingsWidth = metrics.width(settingsButtons)
        let naturalControlsWidth = metrics.width(middleButtons)
        let controlsWidth = min(naturalControlsWidth, max(38, maximumWidth - settingsWidth - 90))
        let gapWidth: CGFloat = naturalControlsWidth > 0 ? 16 : 8
        let appWidth = min(metrics.width(settings.dockPages.count), max(38, maximumWidth - settingsWidth - controlsWidth - gapWidth))
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: metrics.spacing) {
                    ForEach(settings.dockPages) { tabButton($0, metrics) }
                }
                .padding(4)
            }
            .frame(width: appWidth, height: 38)
            .background(NookBackdrop(shape: Capsule()))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
            .accessibilityLabel("App pages")

            if hasMusic {
                MusicViewButtons(nowPlaying: viewModel.nowPlaying)
                    .foregroundStyle(theme.nookForeground.opacity(0.65))
                    .padding(4)
                    .frame(width: controlsWidth, height: 38)
                    .background(NookBackdrop(shape: Capsule()))
                    .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
                    .accessibilityLabel("Music controls")
            } else if hasCalendar {
                CalendarViewButtons()
                    .padding(4)
                    .frame(width: controlsWidth, height: 38)
                    .background(NookBackdrop(shape: Capsule()))
                    .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
                    .accessibilityLabel("Calendar views")
            } else if hasTerminal {
                TerminalTabButtons()
                    .padding(4)
                    .frame(width: controlsWidth, height: 38)
                    .background(NookBackdrop(shape: Capsule()))
                    .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
                    .accessibilityLabel("Terminal tabs")
            } else if hasProfiles {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: metrics.spacing) {
                        ForEach(settings.profiles) { homeButton($0, metrics) }
                    }.padding(4)
                }
                .frame(width: controlsWidth, height: 38)
                .background(NookBackdrop(shape: Capsule()))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
                .accessibilityLabel("Home profiles")
            }
            HStack(spacing: metrics.spacing) {
                Button {
                    viewModel.collapse()
                    SettingsWindowController.shared.show()
                } label: { dockIcon("gearshape", metrics) }
                    .help("Settings").accessibilityLabel("Settings")
                if settings.showDockPin {
                    Button { viewModel.togglePin() } label: { dockIcon(viewModel.isPinned ? "pin.fill" : "pin", metrics) }
                        .foregroundStyle(viewModel.isPinned ? theme.notch.accent : theme.nookForeground)
                        .help(viewModel.isPinned ? "Unpin Nook" : "Keep Nook open").accessibilityLabel(viewModel.isPinned ? "Unpin Nook" : "Keep Nook open")
                }
                if settings.showDockClose {
                    Button { viewModel.collapse() } label: { dockIcon("chevron.up", metrics) }
                        .help("Close Nook").accessibilityLabel("Close Nook")
                }
            }
            .padding(4)
            .background(NookBackdrop(shape: Capsule()))
            .overlay(Capsule().strokeBorder(theme.nookForeground.opacity(0.12), lineWidth: 0.75))
            .accessibilityLabel("Nook settings and controls")
        }
        .buttonStyle(.plain)
        .environment(\.dockMetrics, metrics)
        .onReceive(viewModel.nowPlaying.$info.map { MusicDockControls.hasPlaylist(for: $0) }.removeDuplicates()) {
            hasMusicPlaylist = $0
        }
        // Glass capsules skip the shadow, which would show through them.
        .shadow(color: .black.opacity(theme.family.glassTint == nil ? 0.22 : 0), radius: 6, y: 3)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// A page's dock icon: its symbol, or Tsukumo's own mark.
    @ViewBuilder private func pageIcon(_ tab: NotchTab, _ metrics: DockMetrics) -> some View {
        if tab == .wisp {
            TsukumoGlyph(size: 16).frame(width: metrics.button, height: 30).contentShape(Circle())
        } else {
            dockIcon(tab.systemImage, metrics)
        }
    }

    private func dockIcon(_ name: String, _ metrics: DockMetrics) -> some View {
        Image(systemName: name).font(.system(size: 12, weight: .medium))
            .frame(width: metrics.button, height: 30).contentShape(Circle())
    }
    /// Shows that Home: switches the active profile and opens Home.
    private func homeButton(_ profile: NookProfile, _ metrics: DockMetrics) -> some View {
        let current = viewModel.selectedTab == .nook && settings.activeProfileID == profile.id
        return Button {
            withAnimation(Design.spring()) {
                settings.activeProfileID = profile.id
                viewModel.selectedTab = .nook
            }
        } label: {
            dockIcon(settings.symbol(for: profile), metrics)
                .foregroundStyle(current ? theme.notch.accent : theme.nookForeground.opacity(0.65))
                .background {
                    if current {
                        Circle().fill(theme.notch.accent.opacity(0.14))
                            .matchedGeometryEffect(id: "profile", in: selection)
                    }
                }
        }
        .help(profile.name).accessibilityLabel("Home: \(profile.name)")
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func tabButton(_ tab: NotchTab, _ metrics: DockMetrics) -> some View {
        Button {
            viewModel.pageAnchor = .center
            withAnimation(Design.spring()) { viewModel.selectedTab = tab }
        } label: {
            pageIcon(tab, metrics)
                .foregroundStyle(viewModel.selectedTab == tab ? theme.notch.accent : theme.nookForeground.opacity(0.65))
                .background {
                    if viewModel.selectedTab == tab {
                        Circle().fill(theme.notch.accent.opacity(0.14))
                            .matchedGeometryEffect(id: "app", in: selection)
                    }
                }
        }.help(tab.title).accessibilityLabel(tab.title)
            .accessibilityAddTraits(viewModel.selectedTab == tab ? .isSelected : [])
    }
}
