#if DEBUG
import AppKit
import CryptoKit
import Carbon.HIToolbox
import SwiftUI
import SwiftTerm

@MainActor enum FeatureQAHarness {
    /// The agent bubble beside a closed notch: needing you (at rest and at full pulse),
    /// working, ticked after a finish, and two waiting (with a count), in
    /// two themes; and where clicking it lands, the Agents tab with that session outlined.
    static func captureAgentPopout(to directory: URL) {
        AgentActivityMonitor.shared.preview()
        let sessions = AgentActivityMonitor.shared.sessions
        let popout = AgentPopout.shared
        func strip(time: Double) -> some View {
            HStack(spacing: AgentPopoutLayout.gap) {
                // A closed notch with a music lane, then the bubble, as on screen.
                UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10).fill(Color.black)
                    .frame(width: 260, height: 32)
                AgentPopoutView(popout: popout, stillTime: time).frame(width: 32, height: 32)
            }
            .padding(.horizontal, 24).padding(.bottom, 14)
            .frame(width: 360, height: 46, alignment: .top)
            .background(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.7)], startPoint: .top, endPoint: .bottom))
        }
        let waiting = sessions.filter { $0.id == "b" }, working = sessions.filter { $0.state == .working }
        // Mid-hop is 0.7 of a breath; mid-glance toward the camera is 2.5 s into a look.
        for family in [ThemeFamily.macspaces, .everforest] {
            ThemeStore.shared.selectFamily(family)
            popout.setPreview(waiting, mood: .needsYou)
            render(VStack(spacing: 0) { strip(time: 0); strip(time: 1.12) },
                   to: directory.appendingPathComponent("agent-popout-\(family.rawValue).png"), size: NSSize(width: 360, height: 92))
            popout.setPreview(working, mood: .working)
            render(VStack(spacing: 0) { strip(time: 0.5); strip(time: 2.5) },
                   to: directory.appendingPathComponent("agent-popout-working-\(family.rawValue).png"), size: NSSize(width: 360, height: 92))
            popout.setPreview([], mood: .cheering)
            render(strip(time: 0.5), to: directory.appendingPathComponent("agent-popout-done-\(family.rawValue).png"), size: NSSize(width: 360, height: 46))
        }
        ThemeStore.shared.selectFamily(.macspaces)
        // Large, to read the bubble: each state at 4x.
        for mood in [AgentFace.Mood.working, .needsYou, .cheering] {
            popout.setPreview(mood == .working ? [] : waiting, mood: mood)
            render(AgentPopoutView(popout: popout, stillPulse: 1).frame(width: 128, height: 128).padding(24).background(Color(white: 0.75)),
                   to: directory.appendingPathComponent("agent-bubble-\(mood).png"), size: NSSize(width: 176, height: 176))
        }
        popout.setPreview(waiting, mood: .needsYou)
        var second = sessions.first { $0.id == "a" }!
        second = AgentActivityMonitor.Session(id: "d", agent: "codex", state: .needsYou, folder: second.folder, updated: Date())
        popout.setPreview(waiting + [second], mood: .needsYou)
        render(strip(time: 0), to: directory.appendingPathComponent("agent-popout-two.png"), size: NSSize(width: 360, height: 46))
        precondition(popout.waiting.count == 2, "Both waiting sessions count")
        AgentActivityMonitor.shared.spotlight = "b"
        render(CodingPanel(tab: .agents).frame(width: 580, height: 270).padding(20).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
               to: directory.appendingPathComponent("agents-spotlight.png"), size: NSSize(width: 620, height: 310))
        render(ActivitiesSettingsPane().frame(width: 760, height: 820).preferredColorScheme(.dark),
               to: directory.appendingPathComponent("settings-activities.png"), size: NSSize(width: 760, height: 820))
        print("Agent pop-out captures written")
    }

    /// The Terminal page's Homebrew tab with synthetic packages (Homebrew is never run or
    /// read): outdated, everything current, a command running, one that needs a password,
    /// and Homebrew missing; the page on Shell and Agents in three themes.
    static func captureHomebrew(to directory: URL) {
        let store = HomebrewStore.shared
        func package(_ kind: HomebrewPackage.Kind, _ name: String, _ title: String? = nil, _ installed: String, _ latest: String? = nil,
                     pinned: Bool = false, autoUpdates: Bool = false) -> HomebrewPackage {
            HomebrewPackage(kind: kind, name: name, title: title ?? name, installed: installed, latest: latest ?? installed,
                            outdated: latest != nil, pinned: pinned, autoUpdates: autoUpdates)
        }
        let packages = [
            package(.formula, "node", nil, "24.9.0", "24.11.1"), package(.formula, "gh", nil, "2.81.0", "2.83.0"),
            package(.cask, "visual-studio-code", "Visual Studio Code", "1.105.0", "1.106.1", autoUpdates: true),
            package(.formula, "ffmpeg", nil, "8.0", "8.0.1", pinned: true), package(.formula, "git", nil, "2.51.2"),
            package(.formula, "python@3.14", nil, "3.14.0"), package(.formula, "ripgrep", nil, "15.1.0"),
            package(.cask, "iterm2", "iTerm2", "3.6.4"), package(.formula, "xcodegen", nil, "2.44.1"),
        ].sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        let updated = Date().addingTimeInterval(-7200)
        let shell = QuickShell(defaults: UserDefaults(suiteName: "FeatureQA.homebrew")!)
        AgentActivityMonitor.shared.preview()
        func page(_ tab: CodingPanel.Tab, _ name: String, shell other: QuickShell? = nil, whileShowing change: (() -> Void)? = nil) {
            UserDefaults.standard.set(tab.rawValue, forKey: WidgetOptions.Keys.terminalTab)
            render(TerminalPageCapture(shell: other ?? shell),
                   to: directory.appendingPathComponent(name + ".png"), size: NSSize(width: 606, height: 310),
                   whileShowing: change)
        }
        for family: ThemeFamily in [.macspaces, .midnight, .everforest] {
            ThemeStore.shared.selectFamily(family)
            store.setPreview(packages: packages, listsUpdated: updated)
            page(.homebrew, "homebrew-outdated-\(family.rawValue)")
            page(.shell, "terminal-page-shell-\(family.rawValue)")
        }
        // Shell when the theme changes while it shows, and a shell first shown after a change.
        for family: ThemeFamily in [.midnight, .everforest] {
            ThemeStore.shared.selectFamily(.macspaces)
            page(.shell, "terminal-shell-switch-\(family.rawValue)") { ThemeStore.shared.selectFamily(family) }
            ThemeStore.shared.selectFamily(family)
            page(.shell, "terminal-shell-fresh-\(family.rawValue)", shell: QuickShell(defaults: UserDefaults(suiteName: "FeatureQA.homebrew")!))
        }
        ThemeStore.shared.selectFamily(.macspaces)
        page(.agents, "terminal-page-agents")
        precondition(store.outdatedCount == 4, "The dock's Homebrew button counts outdated packages, pinned ones included")
        let current = packages.map { package($0.kind, $0.name, $0.title, $0.latest) }
        store.setPreview(packages: current, listsUpdated: updated)
        page(.homebrew, "homebrew-current")
        precondition(store.outdatedCount == 0)
        var running = HomebrewStore.Job(command: .upgradeAll)
        running.log = "==> Upgrading 3 outdated packages:\nnode 24.9.0 -> 24.11.1\ngh 2.81.0 -> 2.83.0\n==> Pouring gh--2.83.0.arm64_tahoe.bottle.tar.gz"
        store.setPreview(packages: packages, job: running, listsUpdated: updated)
        page(.homebrew, "homebrew-running")
        var password = HomebrewStore.Job(command: .upgrade(packages.first { $0.kind == .cask }!))
        password.log = "==> Upgrading visual-studio-code\nsudo: a terminal is required to read the password"
        password.running = false; password.exitCode = 1
        precondition(password.needsPassword)
        store.setPreview(packages: packages, job: password, listsUpdated: updated)
        page(.homebrew, "homebrew-password")
        store.setPreview(packages: [], status: .missing)
        page(.homebrew, "homebrew-missing")
        UserDefaults.standard.set(CodingPanel.Tab.shell.rawValue, forKey: WidgetOptions.Keys.terminalTab)
        print("Homebrew and Terminal page captures written")
    }

    /// Every Terminal tab in the open Nook, its dock group included, so the page's insets are
    /// the real ones: with synthetic data (`terminal-<tab>.png`), then each empty state
    /// (`terminal-<tab>-empty.png`: no sessions, Agents off, no GitHub account, no servers
    /// with and without earlier dev commands, Homebrew missing), then tabs switched off in
    /// Settings (`terminal-hidden-*.png`), a tab saved by 4.38 that's gone, and Settings' Page views card.
    static func captureTerminalTabs(to directory: URL) {
        ThemeStore.shared.selectFamily(.macspaces)
        let settings = NookSettings.shared
        settings.resetToDefaults()
        let model = NotchViewModel(geometry: .synthetic, availableWidth: 1440, settings: settings,
            shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying,
            powerMonitor: AppServices.shared.powerMonitor, timerService: AppServices.shared.timerService,
            bluetoothMonitor: AppServices.shared.bluetooth, systemActivityMonitor: AppServices.shared.systemActivity,
            lyrics: AppServices.shared.lyrics)
        model.state = .expanded
        model.selectedTab = .terminal
        let shell = AppServices.shared.quickShell
        func capture(_ tab: CodingPanel.Tab, _ name: String) {
            UserDefaults.standard.set(tab.rawValue, forKey: WidgetOptions.Keys.terminalTab)
            let size = model.expandedSize
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent(name + ".png"),
                   size: NSSize(width: size.width + 40, height: size.height + 50))
        }
        let history = ["git status", "cd ~/Projects/Lighthouse && npm run dev", "swift build", "python3 -m http.server 8000", "ls"]
        shell.setPreviewHistory(history)
        precondition(DevServers.startCommands(in: history) == ["python3 -m http.server 8000", "cd ~/Projects/Lighthouse && npm run dev"],
                     "Servers offers the dev commands from the shell's history, newest first")
        CodingStats.shared.preview()
        AgentActivityMonitor.shared.preview()
        HomebrewStore.shared.setPreview(packages: [
            HomebrewPackage(kind: .formula, name: "node", title: "node", installed: "24.9.0", latest: "24.11.1", outdated: true, pinned: false, autoUpdates: false),
            HomebrewPackage(kind: .formula, name: "git", title: "git", installed: "2.51.2", latest: "2.51.2", outdated: false, pinned: false, autoUpdates: false),
        ], listsUpdated: Date().addingTimeInterval(-3600))
        DevServers.preview = [
            DevServers.Server(pid: 101, port: 3000, command: "node", folder: "/Users/sample/Projects/Lighthouse"),
            DevServers.Server(pid: 102, port: 5173, command: "vite", folder: "/Users/sample/Projects/Garden"),
            DevServers.Server(pid: 103, port: 8000, command: "python3", folder: "/Users/sample/Projects/Atlas"),
        ]
        for tab in CodingPanel.Tab.allCases { capture(tab, "terminal-\(tab.rawValue)") }
        AgentActivityMonitor.shared.previewEmpty(enabled: true)
        capture(.agents, "terminal-agents-empty")
        AgentActivityMonitor.shared.previewEmpty(enabled: false)
        capture(.agents, "terminal-agents-off")
        CodingStats.shared.previewEmpty()
        capture(.github, "terminal-github-empty")
        DevServers.preview = []
        capture(.servers, "terminal-servers-empty")
        shell.setPreviewHistory([])
        capture(.servers, "terminal-servers-empty-no-history")
        HomebrewStore.shared.setPreview(packages: [], status: .missing)
        capture(.homebrew, "terminal-homebrew-missing")
        // Every page in the dock beside the Terminal group: the buttons narrow, nothing scrolls.
        for page in NotchTab.appPages { settings.setDockApp(page, shown: true) }
        capture(.shell, "terminal-all-pages")
        settings.resetToDefaults()
        // Tabs switched off in Settings: they leave the dock's group, and a hidden saved tab
        // shows the first one left. The last tab can't be switched off; alone, it has no group.
        CodingStats.shared.preview()
        AgentActivityMonitor.shared.preview()
        HomebrewStore.shared.setPreview(packages: [], listsUpdated: Date())
        let key = WidgetOptions.Keys.terminalHiddenTabs
        var hidden = CodingPanel.Tab.setting(.shell, shown: false, in: "")
        hidden = CodingPanel.Tab.setting(.homebrew, shown: false, in: hidden)
        precondition(hidden == "shell,homebrew" && CodingPanel.Tab.visible(hidden: hidden) == [.servers, .agents, .github])
        precondition(CodingPanel.Tab.current(.shell, hidden: hidden) == .servers, "A hidden saved tab shows the first visible one")
        UserDefaults.standard.set(hidden, forKey: key)
        capture(.shell, "terminal-hidden-shell-homebrew")
        capture(.github, "terminal-hidden-github")
        var one = ""
        for tab in CodingPanel.Tab.allCases where tab != .agents { one = CodingPanel.Tab.setting(tab, shown: false, in: one) }
        precondition(CodingPanel.Tab.visible(hidden: one) == [.agents] && CodingPanel.Tab.setting(.agents, shown: false, in: one) == one,
                     "The last visible tab stays")
        UserDefaults.standard.set(one, forKey: key)
        capture(.shell, "terminal-hidden-all-but-agents")
        UserDefaults.standard.removeObject(forKey: key)
        // 4.38 saved Today and Usage, which are gone: the page opens on Shell.
        precondition(CodingPanel.Tab(rawValue: "today") == nil && CodingPanel.Tab(rawValue: "usage") == nil)
        UserDefaults.standard.set("usage", forKey: WidgetOptions.Keys.terminalTab)
        let size = model.expandedSize
        render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("terminal-saved-usage.png"),
               size: NSSize(width: size.width + 40, height: size.height + 50))
        // Settings → Dock → Page views: Homebrew and Backups off, Calendar down to its last
        // view (its switch can't go off).
        UserDefaults.standard.set("homebrew", forKey: key)
        UserDefaults.standard.set("backups", forKey: MusicView.hiddenKey)
        UserDefaults.standard.set("life", forKey: CalendarPageView.hiddenKey)
        render(PageViewsCard().frame(width: 560).padding(20).background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark),
               to: directory.appendingPathComponent("page-views-card.png"), size: NSSize(width: 600, height: 640))
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: MusicView.hiddenKey)
        UserDefaults.standard.removeObject(forKey: CalendarPageView.hiddenKey)
        DevServers.preview = nil
        UserDefaults.standard.set(CodingPanel.Tab.shell.rawValue, forKey: WidgetOptions.Keys.terminalTab)
        model.collapse()
        print("Terminal tab captures written")
    }

    /// A notch (185×32) and the synthetic pill closed at rest, closed with a timer lane,
    /// and open on Home and Music, on a transparent canvas: run on two builds, the files
    /// must match byte for byte when a change keeps today's Macs as they are.
    static func captureNotchShapes(to directory: URL) {
        ThemeStore.shared.selectFamily(.macspaces)
        NookSettings.shared.widgets = [.media, .clock, .timer]
        for (name, geometry) in [("notch", NotchGeometry(width: 185, height: 32, isHardwareNotch: true)),
                                 ("notchless", NotchGeometry.synthetic)] {
            let model = shapeModel(geometry)
            AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("\(name)-closed.png"),
                   size: NSSize(width: 480, height: 80))
            AppServices.shared.timerService.setPreview(remaining: 754, total: 1500)
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("\(name)-lanes.png"),
                   size: NSSize(width: 480, height: 80))
            model.state = .expanded
            for page: NotchTab in [.nook, .music] {
                model.selectedTab = page
                let size = model.expandedSize
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("\(name)-open-\(page.rawValue).png"),
                       size: NSSize(width: size.width + 52, height: size.height + 28))
            }
        }
        print("Notch shape captures written")
    }

    private static func shapeModel(_ geometry: NotchGeometry, availableWidth: CGFloat = 1512) -> NotchViewModel {
        NotchViewModel(geometry: geometry, availableWidth: availableWidth, settings: NookSettings.shared, shelf: ShelfStore.shared,
                       nowPlaying: AppServices.shared.nowPlaying, powerMonitor: AppServices.shared.powerMonitor,
                       timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                       systemActivityMonitor: AppServices.shared.systemActivity, lyrics: AppServices.shared.lyrics)
    }

    /// On island displays macOS owns the top strip, including during live activities.
    /// Simulate two measured cutouts and the M5 Pro's reported 59×40 band in a 45 pt menu bar.
    static func captureIslandShapes(to directory: URL) {
        ThemeStore.shared.selectFamily(.macspaces)
        NookSettings.shared.widgets = [.media, .clock, .timer]
        NookSettings.shared.expandOnHover = true
        NookSettings.shared.showTimerLiveActivity = true
        let fixtures: [(String, NotchGeometry.Reading)] = [
            ("pill", .init(screenWidth: 1512, safeTop: 0, menuBarHeight: 30, hasCameraIsland: true,
                           islandCutout: CGRect(x: 0, y: 5, width: 120, height: 24))),
            ("hole", .init(screenWidth: 1512, safeTop: 0, menuBarHeight: 30, hasCameraIsland: true,
                           islandCutout: CGRect(x: 0, y: 8, width: 12, height: 12))),
            ("m5", .init(screenWidth: 1736, safeTop: 40, auxiliaryLeft: 838.5, auxiliaryRight: 838.5,
                         menuBarHeight: 45, hasCameraIsland: true))
        ]
        for (name, reading) in fixtures {
            let geometry = NotchGeometry.resolve(reading)
            precondition(geometry.isIsland && geometry.isHardwareNotch, "A simulated cutout makes an island")
            let model = shapeModel(geometry, availableWidth: reading.screenWidth)
            let screen = CGRect(x: 0, y: 0, width: reading.screenWidth, height: 1133)
            model.screenFrame = screen
            model.pointerLocation = { CGPoint(x: screen.midX, y: screen.maxY - 1) }
            let cutout = reading.islandCutout ?? CGRect(x: 0, y: geometry.topInset, width: geometry.width, height: geometry.height)
            func stage(_ size: NSSize) -> some View {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                                   startPoint: .top, endPoint: .bottom)
                    Rectangle().fill(Color.white.opacity(0.35)).frame(height: reading.menuBarHeight)
                    // The M5 fixture illustrates the exclusion band, not a measured camera shape.
                    Capsule().fill(Color(white: 0.16))
                        .frame(width: cutout.width, height: cutout.height)
                        .offset(y: cutout.minY)
                    NotchContainerView(viewModel: model).padding(.top, geometry.windowTopOffset)
                }
                .frame(width: size.width, height: size.height)
            }
            let strip = NSSize(width: 520, height: 64)
            AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
            render(stage(strip), to: directory.appendingPathComponent("island-\(name)-closed.png"), size: strip)
            AppServices.shared.timerService.setPreview(remaining: 754, total: 1500)
            model.hoverChanged(true)
            model.fileDragEntered()
            let inert = model.collapsedActivityKinds.isEmpty && model.collapsedActivityLaneWidth == 0
                && model.collapsedSize == .zero && model.collapsedInteractiveSize == .zero
                && model.closedNotchFrame == nil && !model.isPointerOnClosedNotch()
                && !model.isHoveringCollapsed && !model.isDropTargeted && model.state == .collapsed
            print("Island \(name): closed inert=\(inert), touch=\(model.collapsedInteractiveSize), top=\(geometry.windowTopOffset)")
            precondition(inert, "Closed menu panels must leave the system island unobstructed")
            render(stage(strip), to: directory.appendingPathComponent("island-\(name)-lanes.png"), size: strip)
            AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
            model.state = .expanded
            for page: NotchTab in [.nook, .music] {
                model.selectedTab = page
                let open = NSSize(width: model.expandedSize.width + 52,
                                  height: model.expandedSize.height + geometry.windowTopOffset + 38)
                render(stage(open), to: directory.appendingPathComponent("island-\(name)-open-\(page.rawValue).png"), size: open)
                if name == "m5", page == .nook {
                    for family: ThemeFamily in [.midnight, .everforest] {
                        ThemeStore.shared.selectFamily(family)
                        render(stage(open), to: directory.appendingPathComponent("menu-\(family.rawValue).png"), size: open)
                    }
                    ThemeStore.shared.selectFamily(.macspaces)
                }
            }
        }
        print("Island shape captures written")
    }

    /// The closed Nook (nothing over the camera, activities as bubbles) on a notch, a notchless screen (hint on
    /// and off) and a simulated island, under a light menu bar with the hardware drawn on
    /// top. Each at rest, with a song alone, with music and a timer, and with the agent bubble too,
    /// Keep Awake alone (with 42 minutes left, `awake-timed`; with no limit, `awake`) and beside a
    /// timer (`awake-timer`), plus the open Music page. Files: `looks/<cutout>-<look>-<state>.png`.
    static func captureNotchLooks(to directory: URL) {
        let output = directory.appendingPathComponent("looks", isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        ThemeStore.shared.selectFamily(.macspaces)
        NookSettings.shared.widgets = [.media, .clock, .timer]
        NookSettings.shared.showMusicLiveActivity = true
        NookSettings.shared.showTimerLiveActivity = true
        NookSettings.shared.showKeepAwakeLiveActivity = true
        AgentActivityMonitor.shared.preview()
        AgentPopout.shared.setPreview(AgentActivityMonitor.shared.sessions.filter { $0.id == "b" })
        let keepAwake = AppServices.shared.keepAwake
        defer { keepAwake.stop() }
        let cover = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.98, green: 0.55, blue: 0.35, alpha: 1),
                                NSColor(red: 0.42, green: 0.25, blue: 0.62, alpha: 1)])?.draw(in: rect, angle: -60)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 70, y: 66, width: 30, height: 30)).fill()
            return true
        }
        func play(_ playing: Bool) {
            var track = NowPlayingInfo()
            track.title = "Golden Hour"; track.artist = "Sample Artist"; track.sourceName = "Music"
            track.isPlaying = playing; track.duration = 240; track.elapsed = 150; track.artwork = cover
            AppServices.shared.nowPlaying.setPreviewInfo(track)
        }
        let menuBar: CGFloat = 32
        let cutouts: [(String, NotchGeometry.Reading)] = [
            ("notch", .init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5)),
            ("notchless", .init(screenWidth: 1512, safeTop: 0, menuBarHeight: menuBar)),
            ("island", .init(screenWidth: 1512, safeTop: 0, menuBarHeight: menuBar, hasCameraIsland: true,
                             islandCutout: CGRect(x: 0, y: 5, width: 120, height: 24))),
        ]
        let looks: [(String, Bool)] = [("clear", true), ("clear-nohint", false)]
        for (name, reading) in cutouts {
            for (lookName, hint) in looks where hint || name == "notchless" {
                let geometry = NotchGeometry.resolve(reading, notchlessHint: hint)
                let model = shapeModel(geometry)
                func stage(_ size: NSSize, bubble: Bool = false) -> some View {
                    let screen = CGRect(origin: .zero, size: size)
                    model.screenFrame = screen
                    return ZStack(alignment: .top) {
                        LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                                       startPoint: .top, endPoint: .bottom)
                        Rectangle().fill(Color.white.opacity(0.35)).frame(height: menuBar)
                        NotchContainerView(viewModel: model).padding(.top, geometry.windowTopOffset)
                        // The hardware, which is black whatever is drawn over it.
                        switch geometry.cutout {
                        case .notch:
                            UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                                .frame(width: geometry.width, height: geometry.height)
                        case .island:
                            Capsule().fill(Color.black).frame(width: 120, height: 24).offset(y: 5)
                        case .none:
                            EmptyView()
                        }
                        if bubble, let closed = model.closedNotchFrame {
                            let agent = AgentPopoutLayout.frame(besideNotch: closed, on: screen)
                            AgentPopoutView(popout: AgentPopout.shared, stillPulse: 0.6)
                                .frame(width: agent.width, height: agent.height)
                                .position(x: agent.midX, y: screen.maxY - agent.midY)
                        }
                    }
                    .frame(width: size.width, height: size.height)
                }
                let strip = NSSize(width: 560, height: 64)
                let prefix = "\(name)-\(lookName)"
                play(false)
                AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-rest.png"), size: strip)
                guard lookName != "clear-nohint" else { continue }
                play(true)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-music.png"), size: strip)
                AppServices.shared.timerService.setPreview(remaining: 754, total: 1500)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-activities.png"), size: strip)
                render(stage(strip, bubble: true), to: output.appendingPathComponent("\(prefix)-agent.png"), size: strip)
                play(false)
                keepAwake.setPreview(remaining: 42 * 60 + 7, total: 3600)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-awake-timer.png"), size: strip)
                AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-awake-timed.png"), size: strip)
                keepAwake.setPreview(remaining: nil)
                render(stage(strip), to: output.appendingPathComponent("\(prefix)-awake.png"), size: strip)
                keepAwake.stop()
                AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
                model.state = .expanded
                model.selectedTab = .nook
                let open = NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + geometry.windowTopOffset + 38)
                render(stage(open), to: output.appendingPathComponent("\(prefix)-open.png"), size: open)
            }
        }
        print("Notch look captures written")
    }

    /// Spaces on synthetic desktops (`spaces/`): the closed notch showing a
    /// change, named and not, alone, beside a song (with the song before it, to compare where
    /// the cover and sound sit), beside a timer and on a Mac with a song and a timer, where it
    /// gives way; the widget at its sizes, with many desktops, on a full-screen space and
    /// on Home; the naming field; the Activities card.
    static func captureSpaces(to directory: URL) {
        let output = directory.appendingPathComponent("spaces", isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        ThemeStore.shared.selectFamily(.macspaces)
        let settings = NookSettings.shared
        settings.showMusicLiveActivity = true
        settings.showTimerLiveActivity = true
        settings.showSpacesLiveActivity = true
        let monitor = AppServices.shared.spaces
        func desktops(_ count: Int) -> [SpaceDesktop] { (1...count).map { SpaceDesktop(uuid: "desktop-\($0)", number: $0) } }
        func sample(count: Int = 4, current: Int? = 2) -> [SpaceDisplay] {
            let all = desktops(count)
            return [SpaceDisplay(identifier: "Main", desktops: all, current: current.map { all[$0 - 1] })]
        }
        let writing = ["desktop-2": "Writing"]
        let cover = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.98, green: 0.55, blue: 0.35, alpha: 1),
                                NSColor(red: 0.42, green: 0.25, blue: 0.62, alpha: 1)])?.draw(in: rect, angle: -60)
            return true
        }
        func play(_ playing: Bool) {
            var track = NowPlayingInfo()
            track.title = "Golden Hour"; track.artist = "Sample Artist"; track.sourceName = "Music"
            track.isPlaying = playing; track.duration = 240; track.elapsed = 150; track.artwork = cover
            AppServices.shared.nowPlaying.setPreviewInfo(track)
        }
        let reading = NotchGeometry.Reading(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5)
        do {
            let lookName = "clear"
            let geometry = NotchGeometry.resolve(reading, notchlessHint: true)
            let model = shapeModel(geometry)
            let strip = NSSize(width: 640, height: 64)
            model.screenFrame = CGRect(origin: .zero, size: strip)
            let stage = ZStack(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                               startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color.white.opacity(0.35)).frame(height: 32)
                NotchContainerView(viewModel: model)
                UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                    .frame(width: geometry.width, height: geometry.height)
            }
            .frame(width: strip.width, height: strip.height)
            func shot(_ name: String, song: Bool, timer: Bool = false, names: [String: String] = writing, changed: Bool = true) {
                play(song)
                AppServices.shared.timerService.setPreview(remaining: timer ? 754 : 0, total: 1500)
                monitor.setPreview(displays: sample(), names: names, changed: changed)
                render(stage, to: output.appendingPathComponent("closed-\(lookName)-\(name).png"), size: strip)
                print("spaces closed-\(lookName)-\(name): \(model.collapsedActivityKinds)")
            }
            shot("alone", song: false)
            shot("alone-no-name", song: false, names: [:])
            shot("song-before", song: true, changed: false)
            shot("song", song: true)
            shot("song-no-name", song: true, names: [:])
            shot("timer", song: false, timer: true)
            shot("song-timer", song: true, timer: true)
        }
        play(false)
        AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)

        func widget(_ name: String, displays: [SpaceDisplay], names: [String: String] = writing, compact: Bool) {
            monitor.setPreview(displays: displays, names: names, changed: false)
            let size = NSSize(width: NookWidgetKind.spaces.width(for: .small), height: compact ? 80 : 170)
            render(SpacesWidget(monitor: monitor, compact: compact).frame(width: size.width, height: size.height)
                .background(ThemeStore.shared.notch.control, in: RoundedRectangle(cornerRadius: 16)),
                   to: output.appendingPathComponent("widget-\(name).png"), size: size)
        }
        widget("full", displays: sample(), compact: false)
        widget("stacked", displays: sample(), compact: true)
        widget("no-name", displays: sample(), names: [:], compact: false)
        widget("long-name", displays: sample(), names: ["desktop-2": "Twenty letters named"], compact: true)
        widget("one-desktop", displays: sample(count: 1, current: 1), names: [:], compact: false)
        widget("twelve-desktops", displays: sample(count: 12, current: 9), names: [:], compact: false)
        widget("twelve-desktops-stacked", displays: sample(count: 12, current: 9), names: [:], compact: true)
        widget("full-screen", displays: sample(current: nil), compact: false)

        monitor.setPreview(displays: sample(), names: writing, changed: false)
        for (name, widgets) in [("home", [NookWidgetKind.media, .spaces, .timer]), ("home-stacked", [.media, .clock, .spaces])] {
            settings.widgets = widgets
            let model = shapeModel(NotchGeometry.resolve(reading, notchlessHint: true))
            model.state = .expanded
            model.selectedTab = .nook
            let open = NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 38)
            model.screenFrame = CGRect(origin: .zero, size: open)
            render(NotchContainerView(viewModel: model).frame(width: open.width, height: open.height),
                   to: output.appendingPathComponent("\(name).png"), size: open)
        }

        for (name, problem) in [("jump-accessibility", SpaceJumpProblem.accessibility), ("jump-shortcuts", .shortcuts)] {
            render(SpaceJumpHelp(problem: problem).background(ThemeStore.shared.notch.surface),
                   to: output.appendingPathComponent("\(name).png"), size: NSSize(width: 400, height: 76))
        }
        for (name, count, drafts) in [("naming-empty", 3, [String: String]()), ("naming-typed", 3, ["desktop-1": "Music", "desktop-2": "Writing"]),
                                      ("naming-many", 12, ["desktop-2": "Writing"])] {
            let all = desktops(count)
            render(SpaceNamesEditor(desktops: all, current: all[1].uuid, drafts: .constant(drafts))
                .background(ThemeStore.shared.notch.surface), to: output.appendingPathComponent("\(name).png"), size: NSSize(width: 210, height: 300))
        }
        render(NookTimerWidget(service: TimerService(previewRemaining: 0, total: 0), compact: false).frame(width: 190, height: 200)
            .background(ThemeStore.shared.notch.surface), to: output.appendingPathComponent("timer-stopped.png"), size: NSSize(width: 190, height: 200))
        for (name, shape) in [("all-circles", NotchBubbleShape.circle), ("all-squircles", .squircle)] {
            settings.popOutShapes = Dictionary(uniqueKeysWithValues: NotchPopOut.allCases.map { ($0.rawValue, shape.rawValue) })
            let geometry = NotchGeometry.resolve(reading, notchlessHint: true)
            let model = shapeModel(geometry)
            let strip = NSSize(width: 640, height: 64)
            model.screenFrame = CGRect(origin: .zero, size: strip)
            play(true)
            AppServices.shared.timerService.setPreview(remaining: 754, total: 1500)
            render(ZStack(alignment: .top) {
                Color(red: 0.78, green: 0.84, blue: 0.93)
                NotchContainerView(viewModel: model)
                UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                    .frame(width: geometry.width, height: geometry.height)
            }.frame(width: strip.width, height: strip.height), to: output.appendingPathComponent("popouts-\(name).png"), size: strip)
            settings.popOutsFollowingTheme = Set(NotchPopOut.allCases.map(\.rawValue))
            render(ZStack(alignment: .top) {
                Color(red: 0.78, green: 0.84, blue: 0.93)
                NotchContainerView(viewModel: model)
                UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                    .frame(width: geometry.width, height: geometry.height)
            }.frame(width: strip.width, height: strip.height), to: output.appendingPathComponent("popouts-\(name)-follow-theme.png"), size: strip)
            settings.popOutsFollowingTheme = []
        }
        settings.popOutShapes = [:]
        play(false)
        AppServices.shared.timerService.setPreview(remaining: 0, total: 1500)
        UserDefaults.standard.set(true, forKey: WidgetOptions.Keys.closedNotchDrawer)
        render(ClosedNotchCard().padding(20).frame(width: 720, height: 620), to: output.appendingPathComponent("popouts-settings.png"), size: NSSize(width: 720, height: 620))
        render(ActivitiesSettingsPane().frame(width: 720, height: 1000), to: output.appendingPathComponent("activities-settings.png"), size: NSSize(width: 720, height: 1000))
        // macOS without the private list: the setting's row and the tile go away.
        monitor.setPreview(displays: [], names: [:], changed: false, unavailable: true)
        render(ActivitiesSettingsPane().frame(width: 720, height: 1000), to: output.appendingPathComponent("activities-settings-unavailable.png"), size: NSSize(width: 720, height: 1000))
        print("Spaces captures written")
    }

    /// The Timers page and the closed notch with synthetic timers, in two themes (`timers/`): 1 to
    /// 6 bubbles in both shapes, hidden ones, the alert beside running ones and a
    /// song with 2 to 4 timers; the island with 1 to 4, quiet and under macOS's Now Playing pill
    /// (`island-quiet-*`, `island-song-*`); Home's Timer widget with 2 and 4 running. Then the stock-free menus, and Calendar, Life and Weather states for comparing positions.
    private static func captureTimersRedesign(to directory: URL) {
        let output = directory.appendingPathComponent("timers", isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let settings = NookSettings.shared, pool = AppServices.shared.allTimers
        settings.showTimerLiveActivity = true
        settings.showMusicLiveActivity = true
        AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())
        let names = ["Deep work", "Tea", "Laundry", "Standup", "Oven", "Stretch", "Call", "Bus"]
        func set(running count: Int, finished: Int? = nil) {
            for (index, timer) in pool.enumerated() {
                timer.setPreviewFinished(false)
                timer.name = names[index]
                timer.showsInNotch = true
                timer.setPreview(remaining: index < count ? Double(180 + index * 240) : 0, total: 1500)
            }
            if let finished {
                pool[finished].setPreview(remaining: 0, total: 0)
                pool[finished].setPreviewFinished(true)
            }
        }
        let cover = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.98, green: 0.55, blue: 0.35, alpha: 1),
                                NSColor(red: 0.42, green: 0.25, blue: 0.62, alpha: 1)])?.draw(in: rect, angle: -60)
            return true
        }
        let reading = NotchGeometry.Reading(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5)
        for family: ThemeFamily in [.midnight, .everforest] {
            ThemeStore.shared.selectFamily(family)
            func page(_ name: String, height: CGFloat = 300) {
                render(TimersAppView().frame(width: 620, height: height)
                    .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground)
                    .environment(\.colorScheme, ThemeStore.shared.notch.colorScheme),
                       to: output.appendingPathComponent("page-\(name)-\(family.rawValue).png"), size: NSSize(width: 620, height: height))
            }
            set(running: 0); page("empty")
            set(running: 1); page("one")
            set(running: 5); page("five")
            set(running: 3); pool[0].focus = true; pool[1].whenDone = .pauseMusic; pool[2].showsInNotch = false; pool[2].tintIndex = 6
            page("three")
            pool[0].focus = false; pool[1].whenDone = .nothing; pool[2].tintIndex = 2
            set(running: 8); page("eight")
            do {
                let lookName = "clear"
                let geometry = NotchGeometry.resolve(reading, notchlessHint: true)
                let model = shapeModel(geometry)
                let strip = NSSize(width: 760, height: 64)
                model.screenFrame = CGRect(origin: .zero, size: strip)
                let stage = ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                                   startPoint: .top, endPoint: .bottom)
                    NotchContainerView(viewModel: model)
                    UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                        .frame(width: geometry.width, height: geometry.height)
                }
                .frame(width: strip.width, height: strip.height)
                for shape in NotchBubbleShape.allCases {
                    settings.popOutShapes = [NotchPopOut.timer.rawValue: shape.rawValue]
                    let tag = "\(lookName)-\(shape.rawValue)-\(family.rawValue)"
                    for count in [1, 2, 3, 4, 6] {
                        set(running: count)
                        render(stage, to: output.appendingPathComponent("closed-\(count)-\(tag).png"), size: strip)
                    }
                    set(running: 3); pool[1].showsInNotch = false
                    render(stage, to: output.appendingPathComponent("closed-one-hidden-\(tag).png"), size: strip)
                    set(running: 2, finished: 3)
                    render(stage, to: output.appendingPathComponent("closed-alert-\(tag).png"), size: strip)
                    set(running: 0, finished: 1)
                    render(stage, to: output.appendingPathComponent("closed-alert-alone-\(tag).png"), size: strip)
                    var track = NowPlayingInfo()
                    track.title = "Golden Hour"; track.artist = "Sample Artist"; track.sourceName = "Music"
                    track.isPlaying = true; track.duration = 240; track.elapsed = 75; track.artwork = cover
                    AppServices.shared.nowPlaying.setPreviewInfo(track)
                    set(running: 2)
                    render(stage, to: output.appendingPathComponent("closed-beside-song-\(tag).png"), size: strip)
                    // Past two, the rest sit outside the song's sound: every timer shows.
                    for count in [3, 4] {
                        set(running: count)
                        render(stage, to: output.appendingPathComponent("closed-beside-song-\(count)-\(tag).png"), size: strip)
                    }
                    AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())
                }
                settings.popOutShapes = [:]
            }
            // The island (simulated 120×24 pill cutout, 5 pt down), with 1 to 4 timers, nothing
            // playing and a song playing. macOS draws its own Now Playing pill (about 270 pt) over
            // the camera while a song plays. MacSpaces should leave this strip untouched.
            do {
                let menuBar: CGFloat = 30
                let cutout = CGRect(x: 0, y: 5, width: 120, height: 24)
                let geometry = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 0, menuBarHeight: menuBar,
                                                           hasCameraIsland: true, islandCutout: cutout))
                let strip = NSSize(width: 760, height: 64)
                for playing in [false, true] {
                    var track = NowPlayingInfo()
                    track.title = "Golden Hour"; track.artist = "Sample Artist"; track.sourceName = "Music"
                    track.isPlaying = playing; track.duration = 240; track.elapsed = 75; track.artwork = cover
                    AppServices.shared.nowPlaying.setPreviewInfo(track)
                    let model = shapeModel(geometry)
                    model.screenFrame = CGRect(origin: .zero, size: strip)
                    let stage = ZStack(alignment: .top) {
                        LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                                       startPoint: .top, endPoint: .bottom)
                        Rectangle().fill(Color.white.opacity(0.35)).frame(height: menuBar)
                        NotchContainerView(viewModel: model).padding(.top, geometry.windowTopOffset)
                        if playing {
                            Capsule().fill(Color.black).frame(width: 270, height: 30).offset(y: 2)
                        } else {
                            Capsule().fill(Color.black).frame(width: cutout.width, height: cutout.height).offset(y: cutout.minY)
                        }
                    }
                    .frame(width: strip.width, height: strip.height)
                    for count in [1, 2, 3, 4] {
                        set(running: count)
                        render(stage, to: output.appendingPathComponent("island-\(playing ? "song" : "quiet")-\(count)-\(family.rawValue).png"), size: strip)
                    }
                }
                AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())
            }
            // Home's Timer widget with several running: one line each, never swapping.
            for count in [2, 4] {
                set(running: count)
                render(HStack(spacing: 12) {
                    NookTimerWidget(pool: AppServices.shared.timerPool, compact: false).frame(width: 180, height: 150)
                    NookTimerWidget(pool: AppServices.shared.timerPool, compact: true).frame(width: 116, height: 150)
                }
                .padding(12).background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground)
                .environment(\.colorScheme, ThemeStore.shared.notch.colorScheme),
                       to: output.appendingPathComponent("widget-\(count)-\(family.rawValue).png"), size: NSSize(width: 332, height: 174))
            }
            set(running: 0)
            // The menu's rows, with no popover around them (runners can't capture one).
            render(VStack(alignment: .leading, spacing: 2) {
                NookMenuRow("Automatic", selected: true) {}
                NookMenuDivider()
                NookMenuHeading("Your places")
                NookMenuRow("Chicago") {}
                NookMenuRow("Search for a City", systemImage: "magnifyingglass") {}
                NookMenuRow("Clear All", destructive: true) {}
            }
            .padding(6).frame(width: 200)
            .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground)
            .environment(\.colorScheme, ThemeStore.shared.notch.colorScheme),
                   to: output.appendingPathComponent("menu-\(family.rawValue).png"), size: NSSize(width: 200, height: 170))
        }
        // Positions: these pairs are diffed by eye and by pixel.
        ThemeStore.shared.selectFamily(.midnight)
        let service = AppServices.shared.calendar
        for (name, life) in [("calendar", false), ("life", true)] {
            UserDefaults.standard.set(life, forKey: WidgetOptions.Keys.calendarShowsLife)
            WidgetOptions.shared.birthday = Calendar.current.date(byAdding: .year, value: -30, to: Date())
            render(CalendarAppView(service: service).frame(width: 620, height: 300)
                .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: output.appendingPathComponent("align-\(name).png"), size: NSSize(width: 620, height: 300))
        }
        UserDefaults.standard.removeObject(forKey: WidgetOptions.Keys.calendarShowsLife)
        let weather = AppServices.shared.weather
        let hours: [WeatherSnapshot.Hour] = (0..<10).map {
            .init(date: Date().addingTimeInterval(Double($0) * 3600), weatherCode: 1, temperature: 18, isDay: true, precipitationChance: 0)
        }
        for (name, code, place, label) in [("auto", 1, nil, "Madison"), ("city", 95, "America/Chicago", "Chicago")] as [(String, Int, String?, String)] {
            weather.setPreviewSnapshot(.init(temperature: 20, weatherCode: code, high: 22, low: 12, hourly: hours,
                                             feelsLike: 19, humidity: 58, windSpeed: 12, precipitationChance: 70))
            weather.setPreviewPlace(place, name: label)
            render(WeatherAppView(service: weather).frame(width: 620, height: 300)
                .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: output.appendingPathComponent("align-weather-\(name).png"), size: NSSize(width: 620, height: 300))
        }
        weather.setPreviewPlace(nil, name: nil)
        print("Timers captures written")
    }

    /// The website's clip of the agent pop-out, built from the app's own views: the shared demo
    /// profile (`WebsiteDemoProfile`: the Clear look, its song and timer) on the Agents video's
    /// stage and close framing, the real closed notch (`NotchContainerView`) with its bubbles, and
    /// the agent bubble (`AgentPopoutView`, the agent's app icon in a black circle) sliding out
    /// from under the notch's edge where `AgentPopoutLayout` puts it, breathing twice and tucking
    /// back, as 1640×940 PNG frames at 30 fps (encoded off the runner) plus a poster. The agent's
    /// icon comes from `MACSPACES_DEMO_AGENT_ICONS` when set, else the app's own fallback.
    static func captureAgentPopoutClip(to directory: URL) {
        let frames = directory.appendingPathComponent("frames")
        try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        let stage = WebsiteDemoAgents.stage
        WebsiteDemoProfile.apply(theme: .nightBlossom, keepAwake: nil)
        defer { WebsiteDemoProfile.finish() }
        WebsiteDemoProfile.play(WebsiteDemoProfile.environmentTrack ?? WebsiteDemoProfile.homeTrack)
        if let icons = ProcessInfo.processInfo.environment["MACSPACES_DEMO_AGENT_ICONS"],
           let icon = WebsiteDemoAgents.macIcon("\(icons)/claude.png") {
            AgentActivityMonitor.previewAgentIcons["claude"] = icon
        }
        defer { AgentActivityMonitor.previewAgentIcons = [:] }
        let popout = AgentPopout.shared
        popout.setPreview([WebsiteDemoAgents.waiting(Date())])
        let model = WebsiteDemoProfile.model(availableWidth: stage.width)
        let screen = CGRect(origin: .zero, size: stage)
        model.screenFrame = screen
        let notch = model.closedNotchFrame ?? .zero
        let target = AgentPopoutLayout.frame(besideNotch: notch, on: screen)
        let tucked = AgentPopoutLayout.startFrame(besideNotch: notch)
        let slideState = SlideState()
        let view = ZStack(alignment: .topLeading) {
            Image(WebsiteDemoProfile.wallpaper(for: .nightBlossom)).resizable().scaledToFill()
                .overlay(Color.black.opacity(0.12))
                .frame(width: stage.width, height: stage.height).clipped()
            DemoMenuBar(height: model.geometry.height, within: WebsiteDemoAgents.wide.minX...WebsiteDemoAgents.wide.maxX, sparse: true)
                .frame(width: stage.width)
            NotchContainerView(viewModel: model)
                .frame(width: stage.width, height: stage.height, alignment: .top)
            // The hardware, which is black whatever is drawn over it.
            UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                .frame(width: model.geometry.width, height: model.geometry.height)
                .frame(width: stage.width, alignment: .top)
            SlidingAgentBubble(popout: popout, state: slideState, target: target, tucked: tucked, height: stage.height)
        }
        .frame(width: stage.width, height: stage.height, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: stage)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        func write(_ url: URL) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            try? WebsiteDemoNotch.capture(host, crop: WebsiteDemoAgents.tight)?
                .representation(using: .png, properties: [:])?.write(to: url)
        }
        // 0.4 s waiting, 0.38 s out on `AgentPopout.show`'s curve, two breaths (3.2 s), 0.22 s
        // back, a beat: 4.8 s, looping.
        let fps = 30.0, total = 144
        for index in 0..<total {
            let t = Double(index) / fps
            let slide: Double
            switch t {
            case ..<0.4: slide = 0
            case ..<0.78: slide = WebsiteDemoAgents.bezier((t - 0.4) / 0.38, 0.2, 0.9, 0.25, 1.05)
            case ..<4.0: slide = 1
            case ..<4.22: slide = 1 - WebsiteDemoAgents.bezier((t - 4.0) / 0.22, 0.42, 0, 0.58, 1)
            default: slide = 0
            }
            slideState.slide = slide
            slideState.time = t >= 0.4 ? t - 0.4 : 0
            write(frames.appendingPathComponent(String(format: "frame-%03d.png", index)))
        }
        slideState.slide = 1; slideState.time = WebsiteDemoAgents.posterAt - WebsiteDemoAgents.outAt
        write(directory.appendingPathComponent("agent-popout-poster.png"))
        window.contentView = nil
    }

    private final class SlideState: ObservableObject {
        @Published var slide = 0.0
        @Published var time = 0.0
    }

    /// The agent bubble where its panel would be (the panel is hidden from captures).
    private struct SlidingAgentBubble: View {
        @ObservedObject var popout: AgentPopout
        @ObservedObject var state: SlideState
        let target: CGRect, tucked: CGRect, height: CGFloat

        var body: some View {
            let x = tucked.midX + (target.midX - tucked.midX) * state.slide
            AgentPopoutView(popout: popout, stillTime: state.time)
                .frame(width: target.width, height: target.height)
                .opacity(min(1, max(0, state.slide)))
                .position(x: x, y: height - target.midY)
        }
    }

    /// The process's CPU time so far, user and system.
    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }

    /// CPU while the open Nook's Music page plays in Blossom (a song, lyrics, the
    /// scrubber and the flower scene), with the flowers in Core Animation and then in
    /// the old Canvas timeline. Needs a window on screen, so it runs on CI's Macs.
    static func measureMotionCost(to directory: URL) {
        let theme = ThemeStore.shared
        theme.selectFamily(.blossom)
        let player = NowPlayingController()
        var track = NowPlayingInfo()
        track.title = "Harbour Lights - 2011 Remaster"; track.artist = "Sample Artist"; track.album = "Low Tide"
        track.sourceName = "Music"; track.capabilities = [.playPause, .previous, .next, .seek]
        track.duration = 236; track.elapsed = 81; track.isPlaying = true
        player.setPreviewInfo(track)
        let lyrics = LyricsService(nowPlaying: player)
        lyrics.setPreview(current: "Hold the evening light a little longer", source: .lyrics)
        MotifImages.shared.prepare(.petals)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        var report: [String] = []
        for (label, layered) in [("Core Animation", true), ("Canvas timeline", false)] {
            ThemeMotifView.flowersUseCoreAnimation = layered
            let page = ZStack {
                theme.notch.surface
                ThemeMotifView(motif: .petals, accent: theme.notch.accent, ink: theme.nookForeground, animated: true)
                MediaPlayerView(nowPlaying: player, largeArtwork: true, lyricsService: lyrics).padding(.top, 20)
            }
            .frame(width: 620, height: 346)
            .foregroundStyle(theme.nookForeground)
            .environment(\.colorScheme, .dark)
            let window = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 620, height: 346), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.contentView = NSHostingView(rootView: page)
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            let start = cpuSeconds()
            RunLoop.main.run(until: Date().addingTimeInterval(10))
            let line = String(format: "motion-cost Blossom Music page, flowers in %@: %.1f%% CPU over 10 s",
                              label, (cpuSeconds() - start) / 10 * 100)
            print(line)
            report.append(line)
            window.orderOut(nil)
            window.contentView = nil
        }
        ThemeMotifView.flowersUseCoreAnimation = true
        try? report.joined(separator: "\n").write(to: directory.appendingPathComponent("motion-cost.txt"), atomically: true, encoding: .utf8)
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    /// Exercise the actual AppKit action with an isolated bundle on an island display.
    private static func checkMenuLauncher() async {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }),
              NotchGeometry.detect(on: screen).isIsland else {
            print("Menu launcher skipped · pointer is on a conventional screen")
            return
        }
        NookMenuBar.shared.start()
        let manager = NotchManager()
        manager.start()
        defer { manager.stop() }
        guard let button = NotchManager.menuBarButton, let action = button.action,
              let panel = NSApp.windows.compactMap({ $0 as? NotchWindow })
                .first(where: { ($0.owner as? NotchViewModel)?.screenFrame == screen.frame }),
              let model = panel.owner as? NotchViewModel else {
            preconditionFailure("Menu launcher or panel missing")
        }
        func click() async {
            NSApp.sendAction(action, to: button.target, from: button)
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let startsClosed = !panel.isVisible && manager.agentAnchor()?.screen != screen.frame
        await click()
        let opens = panel.isVisible && model.state == .expanded && !model.isPinned
        let offset = screen.frame.maxY - panel.frame.maxY
        await click()
        let closes = !panel.isVisible && model.state == .collapsed
        manager.openForKeyboard(.music)
        let keyboard = panel.isVisible && model.selectedTab == .music && !model.isPinned
        await click()
        print("Menu launcher · idle=\(startsClosed) opened=\(opens) offset=\(offset) closed=\(closes) keyboard=\(keyboard) dismissed=\(!panel.isVisible)")
        precondition(startsClosed && opens && closes && keyboard && !panel.isVisible)
        precondition(abs(offset - model.geometry.windowTopOffset) < 1)
        let original = manager.settings.islandSwipeEnabled
        let originalPointer = model.pointerLocation
        let originalQuery = MissionControl.queryOverride
        defer {
            manager.settings.islandSwipeEnabled = original
            model.pointerLocation = originalPointer
            MissionControl.queryOverride = originalQuery
        }
        func settle() async { try? await Task.sleep(nanoseconds: 220_000_000) }
        var pointer = CGPoint.zero
        model.pointerLocation = { pointer }
        var localEvents = 0
        let observer = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { event in
            localEvents += 1
            return event
        }
        defer { if let observer { NSEvent.removeMonitor(observer) } }
        func move(_ x: CGFloat, _ y: CGFloat, _ time: TimeInterval) {
            pointer = CGPoint(x: screen.frame.midX + x, y: screen.frame.maxY - y)
            let event = NSEvent.mouseEvent(with: .mouseMoved, location: pointer, modifierFlags: [],
                timestamp: time, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
            NSApp.sendEvent(event)
        }
        func flick() {
            let time = ProcessInfo.processInfo.systemUptime
            move(0, 105, time - 0.08)
            move(0, 8, time)
        }
        MissionControl.queryOverride = { _ in false }
        manager.settings.islandSwipeEnabled = false
        await settle()
        flick()
        await settle()
        let disabled = !panel.isVisible
        manager.settings.islandSwipeEnabled = true
        await settle()
        MissionControl.queryOverride = { _ in true }
        flick()
        await settle()
        let blocked = !panel.isVisible
        MissionControl.queryOverride = { _ in false }
        flick()
        move(240, 8, ProcessInfo.processInfo.systemUptime)
        await settle()
        let withdrawn = !panel.isVisible
        flick()
        await settle()
        let opened = panel.isVisible && model.state == .expanded && !model.isPinned
        flick()
        await settle()
        let staysOpen = panel.isVisible && model.state == .expanded
        if panel.isVisible { await click() }
        print("Island swipe · events=\(localEvents) disabled=\(disabled) blocked=\(blocked) withdrawn=\(withdrawn) opened=\(opened) staysOpen=\(staysOpen) dismissed=\(!panel.isVisible)")
    }

    static func captureIfRequested() -> Bool {
        guard let output = ProcessInfo.processInfo.environment["MACSPACES_FEATURE_QA"] else { return false }
        precondition(Bundle.main.bundleIdentifier == "dev.opensource.MacSpaces.FeatureQA")
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        InteractionRegressionChecks.run()
        DeviceRegressionChecks.run()
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "menu-launcher" {
            Task { @MainActor in
                await checkMenuLauncher()
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "perf" {
            // Times a full layout and draw of the heaviest Settings and Music views.
            func time<V: View>(_ label: String, _ size: NSSize, _ view: () -> V) {
                let host = NSHostingView(rootView: view().environment(\.colorScheme, .dark))
                host.frame = NSRect(origin: .zero, size: size)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = host
                let start = CFAbsoluteTimeGetCurrent()
                host.layoutSubtreeIfNeeded(); host.display()
                let first = (CFAbsoluteTimeGetCurrent() - start) * 1000
                let again = CFAbsoluteTimeGetCurrent()
                host.rootView = view().environment(\.colorScheme, .dark)
                host.layoutSubtreeIfNeeded(); host.display()
                print(String(format: "perf %-28@ first %7.1f ms  redraw %6.1f ms", label as NSString, first, (CFAbsoluteTimeGetCurrent() - again) * 1000))
            }
            let theme = ThemeStore.shared
            for style in LyricStyle.allCases {
                time("lyric \(style.rawValue)", NSSize(width: 200, height: 96)) {
                    StyledLyricView(style: style, current: "Hold the evening light a little longer",
                                    accent: theme.notch.accent, ink: theme.nookForeground, animated: false)
                }
            }
            time("music player card (open)", NSSize(width: 700, height: 700)) { MusicPlayerCard() }
            // The Music page with lyrics, in each lyric style, as a theme with a photo.
            theme.selectFamily(.blossom)
            let player = NowPlayingController()
            var track = NowPlayingInfo()
            track.title = "Harbour Lights"; track.artist = "Sample Artist"; track.album = "Low Tide"
            track.sourceName = "Music"; track.capabilities = [.playPause, .previous, .next, .seek]
            track.duration = 236; track.elapsed = 81; track.isPlaying = true
            player.setPreviewInfo(track)
            let lyrics = LyricsService(nowPlaying: player)
            lyrics.setPreview(current: "Hold the evening light a little longer", source: .lyrics)
            time("music page", NSSize(width: 532, height: 272)) {
                MediaPlayerView(nowPlaying: player, largeArtwork: true, lyricsService: lyrics).frame(width: 532, height: 272)
            }
            // Decoding every theme photo at full size, as the cards did.
            let decode = CFAbsoluteTimeGetCurrent()
            var decoded = 0
            for motif in ThemeMotif.allCases {
                guard let asset = motif.floralAsset ?? motif.natureAsset,
                      let image = Bundle.main.image(forResource: asset)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
                let context = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                context?.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
                decoded += 1
            }
            print(String(format: "perf decode %d theme photos       %7.1f ms", decoded, (CFAbsoluteTimeGetCurrent() - decode) * 1000))
            time("theme picker (all open)", NSSize(width: 700, height: 2400)) { NookThemePicker() }
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            time("theme picker, thumbnails warm", NSSize(width: 700, height: 2400)) { NookThemePicker() }
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clock-page" {
            // A pin left over from the Map tile must not show on the Clock page.
            let options = WidgetOptions.shared
            options.clockPlaces = ["America/Chicago", "Asia/Tokyo", "Europe/London"]
            options.clockPin = WidgetOptions.ClockPin(latitude: -15.4, longitude: 28.3, zone: "Africa/Lusaka",
                                                      name: "Western", country: "Zambia")
            render(ClockPage().frame(width: 760, height: 300).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("clock-page.png"), size: NSSize(width: 760, height: 300))
            // Five places, long names included, two of them chosen for Match up.
            options.clockPlaces = ["America/Chicago", "Asia/Tokyo", "Pacific/Pitcairn",
                                   WidgetOptions.namedPlace(zone: "Africa/Lusaka", name: "Western", latitude: -15.4, longitude: 28.3),
                                   "Europe/London"]
            render(ClockPage(previewSelection: ["Asia/Tokyo", "Europe/London"]).frame(width: 760, height: 300)
                    .background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("clock-page-full.png"), size: NSSize(width: 760, height: 300))
            render(ClockPage(previewSelection: ["Europe/London"], previewMatching: true).frame(width: 760, height: 300)
                    .background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("clock-page-match.png"), size: NSSize(width: 760, height: 300))
            render(ClockPage(previewSelection: ["Asia/Tokyo", "Europe/London"], previewMatching: true).frame(width: 760, height: 300)
                    .background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("clock-page-match-far.png"), size: NSSize(width: 760, height: 300))
            // Towns clicked close together in one time zone: all listed, labels kept apart.
            options.clockPlaces = ["America/Chicago",
                                   WidgetOptions.namedPlace(zone: "America/Denver", name: "Dupree", latitude: 45.05, longitude: -101.6),
                                   WidgetOptions.namedPlace(zone: "America/Chicago", name: "Loup City", latitude: 41.28, longitude: -98.97),
                                   WidgetOptions.namedPlace(zone: "America/Chicago", name: "Jasper", latitude: 30.92, longitude: -94.0),
                                   WidgetOptions.namedPlace(zone: "America/Chicago", name: "Wichita", latitude: 37.69, longitude: -97.34),
                                   "Asia/Tokyo"]
            render(ClockPage(previewFocus: "America/Chicago").frame(width: 760, height: 300)
                    .background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("clock-page-cluster.png"), size: NSSize(width: 760, height: 300))
            options.clockPin = nil
            // The Calendar page's Life view: asking for a birthday, then a life in weeks.
            let birthday = options.birthday
            options.birthday = nil
            render(LifeView().frame(width: 580, height: 290).padding(.horizontal, 22).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("life-setup.png"), size: NSSize(width: 624, height: 290))
            options.birthday = Calendar.current.date(byAdding: .day, value: -12_800, to: Date())
            render(LifeView().frame(width: 580, height: 290).padding(.horizontal, 22).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("life.png"), size: NSSize(width: 624, height: 290))
            render(LifeView(previewEditing: true).frame(width: 580, height: 290).padding(.horizontal, 22).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("life-editor.png"), size: NSSize(width: 624, height: 290))
            ThemeStore.shared.selectFamily(.blossom)
            render(CalendarAppView(service: AppServices.shared.calendar).frame(width: 620, height: 300).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, ThemeStore.shared.notch.colorScheme),
                   to: directory.appendingPathComponent("calendar-page.png"), size: NSSize(width: 620, height: 300))
            render(LifeView().frame(width: 580, height: 290).padding(.horizontal, 22).background(ThemeStore.shared.notch.surface)
                    .foregroundStyle(ThemeStore.shared.nookForeground).environment(\.colorScheme, ThemeStore.shared.notch.colorScheme),
                   to: directory.appendingPathComponent("life-blossom.png"), size: NSSize(width: 624, height: 290))
            // The page in the open Nook with Calendar and Life in the dock's middle group.
            let settings = NookSettings.shared
            settings.resetToDefaults()
            settings.setDockApp(.calendar, shown: true)
            let model = NotchViewModel(geometry: .synthetic, availableWidth: 1440, settings: settings,
                shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying,
                powerMonitor: AppServices.shared.powerMonitor, timerService: AppServices.shared.timerService,
                bluetoothMonitor: AppServices.shared.bluetooth, systemActivityMonitor: AppServices.shared.systemActivity,
                lyrics: AppServices.shared.lyrics)
            model.state = .expanded
            model.selectedTab = .calendar
            for (name, life) in [("calendar-page-dock", false), ("life-page-dock", true)] {
                UserDefaults.standard.set(life, forKey: WidgetOptions.Keys.calendarShowsLife)
                let size = model.expandedSize
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent(name + ".png"),
                       size: NSSize(width: size.width + 40, height: size.height + 50))
            }
            UserDefaults.standard.removeObject(forKey: WidgetOptions.Keys.calendarShowsLife)
            model.collapse()
            settings.resetToDefaults()
            ThemeStore.shared.selectFamily(.macspaces)
            options.birthday = birthday
            print("Clock page capture written")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "power-permissions" {
            // The Battery row in every state, and the Cable management card in each of its
            // cases, all synthetic: nothing reads this Mac's battery, charger or SMC.
            ThemeStore.shared.selectFamily(.macspaces)
            let surface = ThemeStore.shared.notch.surface
            let now = Date()
            let good = BatteryHealth(maximumCapacity: 87, conditionNormal: true, fetchedAt: now)
            let adapter = ChargerInfo(name: "140W USB-C Power Adapter", connectionWatts: 140, ratedWatts: 140)
            let cables: [(BatteryState, ChargerInfo?, ChargerInfo?, Bool, Int?, String?, Bool, Bool)] = [
                (.onBattery, nil, adapter, false, nil, nil, false, true),
                (.charging, ChargerInfo(name: ChargerInfo.placeholderName, connectionWatts: nil, ratedWatts: nil), nil, true, nil, nil, false, true),
                (.charging, adapter, nil, false, nil, nil, false, true),
                (.charging, adapter, nil, false, 32, "28 V", false, true),
                (.charging, ChargerInfo(name: "140W USB-C Power Adapter", connectionWatts: 60, ratedWatts: 140), nil, false, 60, "20 V", true, true),
                (.notCharging, adapter, nil, false, nil, nil, false, false),
                (.draining, ChargerInfo(name: "30W USB-C Power Adapter", connectionWatts: 30, ratedWatts: 30), nil, false, 30, "15 V", true, true),
                (.fullyCharged, adapter, nil, false, 12, "20 V", false, true),
            ]
            let cards: [PowerSourceMonitor] = cables.map { cable in
                let monitor = PowerSourceMonitor()
                monitor.setPreview(state: cable.0, level: cable.0 == .fullyCharged ? 100 : 64, minutesToEmpty: 320, onBatterySince: now.addingTimeInterval(-4200),
                                   health: good, cycles: 343, charger: cable.1, lastCharger: cable.2, readingCharger: cable.3)
                monitor.input.setPreview(watts: cable.4, step: cable.5, atLimit: cable.6, isLive: cable.7)
                return monitor
            }
            render(HStack(alignment: .top, spacing: 12) {
                ForEach(cards.indices, id: \.self) { index in
                    VStack(spacing: 10) {
                        CableManagementCard(power: cards[index], input: cards[index].input, bluetooth: BluetoothMonitor())
                        SystemBatteryRing(power: cards[index]).padding(.horizontal, 11).padding(.top, 60)
                    }
                        .frame(width: 250, height: 300, alignment: .top)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
                }
            }
            .padding(12).background(surface).foregroundStyle(ThemeStore.shared.nookForeground).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("cable-card.png"), size: NSSize(width: 8 * 250 + 7 * 12 + 24, height: 324))
            render(ScrollView { VStack(spacing: 16) { WidgetAccessSettings() }.padding(20) }
                    .frame(width: 720).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .dark),
                   to: directory.appendingPathComponent("permissions.png"), size: NSSize(width: 720, height: 900))
            // The sidebar's Notch group, open on Dock, and at the tiled (icons-only) width.
            SettingsNavigationModel.shared.selection = .dock
            render(SettingsView(), to: directory.appendingPathComponent("settings-apps.png"), size: NSSize(width: 980, height: 760))
            render(SettingsView().frame(width: 520, height: 480), to: directory.appendingPathComponent("settings-apps-tiled.png"),
                   size: NSSize(width: 520, height: 480))
            print("Battery row, cable management and permissions captures written")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        // `wisp-looks` is the same captures without the CPU measurements.
        if let wispScope = ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"], ["wisp", "wisp-looks"].contains(wispScope) {
            // Wisp's page empty, talking and with no model in Frost, Noir, Blossom, Everforest and
            // Midnight; in the last two its dock toggle on and off, another page's dock (no Wisp
            // button beside Settings); and every mood.
            let settings = NookSettings.shared
            settings.resetToDefaults()
            settings.setDockApp(.wisp, shown: true)   // Wisp ships out of the dock.
            let wisp = WispModel.shared
            let conversation = [
                WispMessage(role: .user, text: "Remind me to call the bank tomorrow at 10"),
                WispMessage(role: .wisp, text: "Added “call the bank” for tomorrow at 10:00."),
                WispMessage(role: .user, text: "What's my day?"),
                WispMessage(role: .wisp, text: "Coming up: Design review at 3:00 PM. Due: Send the invoice, Book the dentist."),
            ]
            // One exchange (it should sit beside the face, not leave a void) and one long enough to scroll.
            let short = Array(conversation.prefix(2))
            let long = conversation + [
                WispMessage(role: .user, text: "Tea timer 4 minutes"),
                WispMessage(role: .wisp, text: "Tea timer set for 4 minutes."),
                WispMessage(role: .user, text: "Note: ask about the venue"),
                WispMessage(role: .wisp, text: "Saved “ask about the venue” to Notes."),
                WispMessage(role: .user, text: "Thanks!"),
                WispMessage(role: .wisp, text: "Any time."),
            ]
            AppServices.shared.calendar.setReminderFixtureRows([
                TodoItem(id: "1", title: "Send the invoice", dueDate: Date()),
                TodoItem(id: "2", title: "Book the dentist", dueDate: nil),
                TodoItem(id: "3", title: "Call the bank", dueDate: Date().addingTimeInterval(86_400)),
            ])
            // Light (Frost), dark (Noir) and three Nature/terminal themes.
            for family in [ThemeFamily.frost, .macspaces, .blossom, .everforest, .midnight] {
                ThemeStore.shared.selectFamily(family)
                let model = NotchViewModel(geometry: .synthetic, availableWidth: 1440, settings: settings,
                    shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying,
                    powerMonitor: AppServices.shared.powerMonitor, timerService: AppServices.shared.timerService,
                    bluetoothMonitor: AppServices.shared.bluetooth, systemActivityMonitor: AppServices.shared.systemActivity,
                    lyrics: AppServices.shared.lyrics)
                model.state = .expanded
                let size = NSSize(width: model.expandedSize.width + 40, height: model.expandedSize.height + 50)
                let name = family == .macspaces ? "noir" : family.rawValue
                func dock(_ file: String) {
                    render(NotchHeaderView(viewModel: model)
                        .frame(width: 572, height: 54)
                        .foregroundStyle(ThemeStore.shared.nookForeground)
                        .background(ThemeStore.shared.notch.tile),
                        to: directory.appendingPathComponent(file), size: NSSize(width: 572, height: 54))
                }
                model.selectedTab = .wisp
                // The tag as it reads with Apple's model, then with none (the runner has none).
                wisp.previewEngine = .appleIntelligence
                wisp.setPreview([], mood: .idle)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-empty.png"), size: size)
                wisp.setPreview(conversation, mood: .happy)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-talking.png"), size: size)
                if family == .macspaces || family == .frost {
                    // The big moods, whose eyes reach past their column over the conversation.
                    for (mood, label) in [(WispMood.surprised, "surprised"), (.celebrating, "celebrating"), (.love, "love")] {
                        wisp.setPreview(conversation, mood: mood)
                        render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-talking-\(label).png"), size: size)
                    }
                    wisp.setPreview([], mood: .surprised)
                    render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-empty-surprised.png"), size: size)
                }
                wisp.setPreview(short, mood: .happy)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-talking-short.png"), size: size)
                wisp.setPreview(long, mood: .idle)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-talking-long.png"), size: size)
                wisp.previewEngine = .offline("Turn on Apple Intelligence in System Settings to chat in plain language. Requests like “remind me to call the dentist tomorrow” work now.")
                wisp.setPreview([], mood: .idle)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-offline.png"), size: size)
                wisp.setPreview(conversation, mood: .happy)
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-offline-talking.png"), size: size)
                wisp.previewEngine = .appleIntelligence
                guard [.everforest, .midnight].contains(family) else { model.collapse(); continue }
                dock("wisp-\(name)-dock.png")
                // Any other page: Settings, Pin and Close only, and no Wisp controls.
                model.selectedTab = .reminders
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("wisp-\(name)-reminders.png"), size: size)
                dock("wisp-\(name)-dock-reminders.png")
                model.collapse()
            }
            let moods: [WispMood] = [.idle, .listening, .thinking, .speaking, .happy, .surprised, .sleepy, .confused, .love, .celebrating]
            render(HStack(spacing: 14) {
                ForEach(moods, id: \.self) { mood in
                    VStack(spacing: 4) {
                        WispFace(mood: mood, size: 70)
                        Text(String(describing: mood)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(16).background(ThemeStore.shared.notch.surface), to: directory.appendingPathComponent("wisp-moods.png"),
                   size: NSSize(width: 1080, height: 140))
            // The character: moods, props, still poses, a few moments as frames, and its CPU.
            WispCharacterCaptures.capture(to: directory, measuring: wispScope == "wisp")
            wisp.setPreview([], mood: .idle)
            wisp.previewEngine = nil
            settings.resetToDefaults()
            print("Wisp captures written")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "kemosabe" {
            // The agent's colours alone: KemoSabe beside its art, the palettes and the Agent card.
            WispCharacterCaptures.captureColours(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "kemosabe-motion" {
            // KemoSabe's motion: contact sheets, every mood, promo stills and its CPU.
            Task { @MainActor in
                await KemoSabeMotionCaptures.capture(to: directory)
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "dock-controls" {
            let settings = NookSettings.shared
            settings.resetToDefaults()
            settings.addProfile(named: "Focus", copyingCurrent: true)
            var track = NowPlayingInfo()
            track.title = "A synthetic song title"
            track.artist = "Sample artist"
            track.album = "Sample album"
            track.sourceName = "Music"; track.sourceBundleID = "com.apple.Music"
            track.duration = 240; track.elapsed = 75; track.isPlaying = true
            track.capabilities = [.playPause, .previous, .next, .seek]
            AppServices.shared.nowPlaying.setPreviewInfo(track)
            let model = NotchViewModel(geometry: .synthetic, availableWidth: 1440, settings: settings,
                shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying,
                powerMonitor: AppServices.shared.powerMonitor, timerService: AppServices.shared.timerService,
                bluetoothMonitor: AppServices.shared.bluetooth, systemActivityMonitor: AppServices.shared.systemActivity,
                lyrics: AppServices.shared.lyrics)
            model.state = .expanded; model.selectedTab = .music
            func dock(_ name: String, width: CGFloat = 572) {
                render(NotchHeaderView(viewModel: model)
                    .frame(width: width, height: 54)
                    .foregroundStyle(ThemeStore.shared.nookForeground)
                    .background(ThemeStore.shared.notch.tile),
                    to: directory.appendingPathComponent(name + ".png"), size: NSSize(width: width, height: 54))
            }
            dock("dock-music")
            track.sourceName = "Spotify"; track.sourceBundleID = "com.spotify.client"
            AppServices.shared.nowPlaying.setPreviewInfo(track)
            dock("dock-spotify")
            model.selectedTab = .nook
            dock("dock-home")
            settings.showDockPin = false; settings.showDockClose = false
            dock("dock-settings-only")
            for index in 0..<8 { settings.addProfile(named: "Profile \(index)", copyingCurrent: true) }
            dock("dock-many-profiles")
            // A page's own group beside a long dock: buttons narrow so every page shows whole.
            settings.resetToDefaults()
            track.sourceName = "Music"; track.sourceBundleID = "com.apple.Music"
            AppServices.shared.nowPlaying.setPreviewInfo(track)
            for key in [CodingPanel.Tab.hiddenKey, MusicView.hiddenKey, CalendarPageView.hiddenKey, WidgetOptions.Keys.calendarShowsLife] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            for page in [NotchTab.music, .calendar, .terminal] {
                model.selectedTab = page
                dock("dock-\(page.rawValue)-default", width: 640)
            }
            // Calendar's group with Life chosen, and the views switched off in Settings → Dock →
            // Page views: a hidden one leaves the group, one left shows no group (Music keeps
            // Apple Music's playlist), and a hidden choice falls back to the first visible view.
            model.selectedTab = .calendar
            UserDefaults.standard.set(true, forKey: WidgetOptions.Keys.calendarShowsLife)
            dock("dock-calendar-life", width: 640)
            precondition(CalendarPageView.current(showsLife: true, hidden: "life") == .calendar
                         && CalendarPageView.current(showsLife: false, hidden: "calendar") == .life
                         && CalendarPageView.setting(.calendar, shown: false, in: "life") == "life"
                         && CalendarPageView.dockCount(hidden: "life") == 0 && CalendarPageView.dockCount(hidden: "") == 2,
                         "Calendar falls back to its other view, keeps its last one and drops its group with one left")
            UserDefaults.standard.set("calendar", forKey: CalendarPageView.hiddenKey)
            dock("dock-calendar-one-view", width: 640)
            UserDefaults.standard.removeObject(forKey: CalendarPageView.hiddenKey)
            UserDefaults.standard.removeObject(forKey: WidgetOptions.Keys.calendarShowsLife)
            var music = MusicView.setting(.playing, shown: false, in: "")
            precondition(music == "playing" && MusicView.home(hidden: music) == .stats
                         && MusicView.current(.playing, hidden: music) == .stats && MusicView.visible(hidden: "") == MusicView.allCases,
                         "With Playing hidden, Music opens on the first visible view")
            model.selectedTab = .music
            UserDefaults.standard.set(music, forKey: MusicView.hiddenKey)
            dock("dock-music-hidden-playing", width: 640)
            music = MusicView.setting(.stats, shown: false, in: music)
            precondition(MusicView.visible(hidden: music) == [.backups] && MusicView.setting(.backups, shown: false, in: music) == music
                         && MusicViewButtons.count(hasPlaylist: true, hidden: music) == 1
                         && MusicViewButtons.count(hasPlaylist: false, hidden: music) == 0,
                         "Music keeps its last view, and with one left the group holds only the playlist")
            UserDefaults.standard.set(music, forKey: MusicView.hiddenKey)
            dock("dock-music-one-view", width: 640)
            UserDefaults.standard.removeObject(forKey: MusicView.hiddenKey)
            for page in NotchTab.appPages { settings.setDockApp(page, shown: true) }
            let pages = settings.dockPages.count
            for (page, middle) in [(NotchTab.music, 4), (.calendar, CalendarPageView.allCases.count), (.terminal, CodingPanel.Tab.allCases.count), (.nook, 0)] {
                let metrics = DockMetrics.fitting([pages, middle, 3], in: NotchViewModel.standardPageWidth - 16)
                let total = metrics.width(pages) + metrics.width(middle) + metrics.width(3) + (middle > 0 ? 16 : 8)
                precondition(total <= NotchViewModel.standardPageWidth - 16, "Every page fits beside \(page.rawValue)'s group: \(total)")
                model.selectedTab = page
                dock("dock-\(page.rawValue)-all-pages", width: 640)
            }
            print("Dock captures passed: Apple Music playlist, no Spotify device capsule, Home profiles, Settings-only, many profiles, Calendar's views, hidden page views, every page beside Music's, Calendar's and Terminal's groups")
            NSApp.terminate(nil)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "widget-removal" {
            Task {
                await WidgetRemovalRegressionChecks.run()
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clock-preferences" {
            let theme = ThemeStore.shared
            theme.selectFamily(.blossom)
            SettingsNavigationModel.shared.selection = .dock
            render(SettingsView(), to: directory.appendingPathComponent("apps-without-preferences.png"),
                   size: NSSize(width: 1100, height: 900))
            let states: [(BatteryState, Int)] = [(.fullyCharged, 100), (.charging, 64), (.onBattery, 72), (.low, 9), (.draining, 64), (.unavailable, 0)]
            let monitors = states.map { state, level in
                let monitor = PowerSourceMonitor()
                monitor.setPreview(state: state, level: level, minutesToFull: 40, minutesToEmpty: state == .low ? 24 : 318)
                return monitor
            }
            render(HStack(spacing: 18) {
                ForEach(monitors.indices, id: \.self) { index in
                    SystemBatteryRing(power: monitors[index])
                }
            }.padding(20).background(theme.notch.surface).foregroundStyle(theme.nookForeground),
                to: directory.appendingPathComponent("battery-indicators.png"), size: NSSize(width: 400, height: 110))
            print("Simplified settings captures written: Apps without preferences; battery indicators in six states")
            NSApp.terminate(nil)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "settings-update" {
            Task {
                await SettingsUpdateRegressionChecks.run()
                let theme = ThemeStore.shared
                let settings = NookSettings.shared
                settings.widgets = [.media, .clock, .timer]
                for family: ThemeFamily in [.macspaces, .midnight, .everforest] {
                    theme.selectFamily(family)
                    SettingsNavigationModel.shared.selection = .widgets
                    render(SettingsView(), to: directory.appendingPathComponent("home-" + family.rawValue + ".png"), size: NSSize(width: 1100, height: 1100))
                    SettingsNavigationModel.shared.selection = .appearance
                    render(SettingsView(), to: directory.appendingPathComponent("appearance-" + family.rawValue + ".png"), size: NSSize(width: 1100, height: 850))
                }
                theme.selectFamily(.everforest)
                render(TrayPageView(tray: ShelfStore.shared, isDropTargeted: .constant(false)).padding(20).background(theme.notch.surface).foregroundStyle(theme.nookForeground),
                    to: directory.appendingPathComponent("tray-empty.png"), size: NSSize(width: 620, height: 300))
                SettingsNavigationModel.shared.selection = .dock
                render(SettingsView(), to: directory.appendingPathComponent("apps-settings.png"), size: NSSize(width: 1100, height: 950))
                SettingsNavigationModel.shared.selection = .general
                render(SettingsView(), to: directory.appendingPathComponent("general.png"), size: NSSize(width: 1100, height: 900))
                render(WidgetGallery(settings: settings, select: { _ in }).padding(20).background(theme.notch.surface).foregroundStyle(theme.nookForeground),
                    to: directory.appendingPathComponent("widget-gallery.png"), size: NSSize(width: 920, height: 1100))
                // Album covers' music folder row: a folder chosen (Everforest), then the switch on
                // with none, as kept from before folders were asked for (Midnight). The harness's
                // own defaults domain and a synthetic folder; nothing real is read.
                let musicFolder = FileManager.default.temporaryDirectory.appendingPathComponent("Music Library", isDirectory: true)
                try? FileManager.default.createDirectory(at: musicFolder, withIntermediateDirectories: true)
                let defaults = UserDefaults.standard
                defaults.set(true, forKey: LocalCovers.enabledKey)
                if let bookmark = try? musicFolder.bookmarkData(options: [.withSecurityScope],
                                                                includingResourceValuesForKeys: [.localizedNameKey, .nameKey, .pathKey], relativeTo: nil) {
                    defaults.set(bookmark, forKey: LocalCovers.folderKey)
                }
                theme.selectFamily(.everforest)
                SettingsNavigationModel.shared.selection = .appearance
                render(SettingsView(), to: directory.appendingPathComponent("appearance-music-folder.png"), size: NSSize(width: 1100, height: 1500))
                defaults.removeObject(forKey: LocalCovers.folderKey)
                theme.selectFamily(.midnight)
                render(SettingsView(), to: directory.appendingPathComponent("appearance-music-folder-none.png"), size: NSSize(width: 1100, height: 1500))
                defaults.set(false, forKey: LocalCovers.enabledKey)
                try? FileManager.default.removeItem(at: musicFolder)
                print("Settings captures written: Home, collapsed Appearance, app settings, General, gallery, empty Tray and the music folder row")
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "notes-page" {
            captureNotesPage(to: directory)
            NSApp.terminate(nil)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "standard-pages" {
            ThemeStore.shared.selectFamily(.macspaces)
            let settings = NookSettings.shared
            settings.widgets = [.media, .clock, .timer]
            WidgetOptions.shared.clockStyle = .dot
            let gibibyte = Double(1 << 30)
            AppServices.shared.systemStats.setPreview(memoryUsedBytes: 13.01 * gibibyte, swapUsedBytes: 2.57 * gibibyte,
                                                     diskFreeBytes: 149.185 * gibibyte)
            AppServices.shared.weather.setPreviewSnapshot(.init(temperature: 20, weatherCode: 1, high: 22, low: 12))
            let power = AppServices.shared.powerMonitor
            power.setPreview(state: .charging, level: 64, minutesToFull: 40,
                health: BatteryHealth(maximumCapacity: 87, conditionNormal: true, fetchedAt: Date()), cycles: 343,
                charger: ChargerInfo(name: "140W USB-C Power Adapter", connectionWatts: 140, ratedWatts: 140))
            var track = NowPlayingInfo()
            track.title = "Your music"; track.artist = "Sample Artist"; track.album = "Sample Album"
            track.sourceName = "Music"; track.sourceBundleID = "com.apple.Music"
            track.duration = 240; track.elapsed = 72; track.capabilities = [.playPause, .previous, .next, .seek]
            AppServices.shared.nowPlaying.setPreviewInfo(track)
            AppServices.shared.lyrics.setPreview(current: "Hold the evening light a little longer", source: .lyrics)
            let qaGeometry = ProcessInfo.processInfo.environment["MACSPACES_QA_HARDWARE_NOTCH"] == "1"
                ? NotchGeometry(width: 185, height: 37, isHardwareNotch: true) : .synthetic
            let model = NotchViewModel(geometry: qaGeometry, availableWidth: 1440, settings: settings,
                shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying, powerMonitor: power,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: AppServices.shared.lyrics)
            model.state = .expanded
            for page: NotchTab in [.nook, .music, .weather, .tray, .system, .clock] {
                model.selectedTab = page
                let size = model.expandedSize
                render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("page-" + page.rawValue + ".png"),
                    size: NSSize(width: size.width + 52, height: size.height + 28))
            }
            print("Standard page captures written: Home regular clock despite Dot page style, Music, Weather, Tray and compact System")
            NSApp.terminate(nil)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "performance" {
            Task {
                await PerformanceRegressionChecks.run()
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "review-regressions" {
            Task {
                do { try await ReviewRegressionChecks.run(); NSApp.terminate(nil) }
                catch { fatalError("Review check failed: " + error.localizedDescription) }
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "review-tools" {
            AppServices.shared.shortcuts.setPreview(["Focus On", "Send to review"])
            ThemeStore.shared.selectFamily(.everforest)
            let files = directory.appendingPathComponent("Fixture files")
            try! FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            let urls = ["Design.md", "Budget.csv"].map { files.appendingPathComponent($0) } + [URL(fileURLWithPath: "/Volumes/QA Drive/Unavailable.pdf")]
            for url in urls.prefix(2) { try! Data("Synthetic content".utf8).write(to: url) }
            let store = ShelfStore(basketID: UUID()); store.setPreviewItems(urls, selectedIndex: 0); store.selectAll(); store.pruneMissingItems()
            render(ShelfView(store: store, isDropTargeted: .constant(false)).background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).preferredColorScheme(.dark), to: directory.appendingPathComponent("tray.png"), size: NSSize(width: 740, height: 300))
            // File Tools is Folio's Tools place, at the Nook's size.
            let tools = FileToolsModel.shared
            tools.urls = [files.appendingPathComponent("Photo.png")]
            tools.selected = FileConverter.Action(id: "preset.resize", title: "Resize or crop", symbol: "crop")
            tools.options.cropRatio = 1
            render(TrayPageView(tray: ShelfStore(basketID: UUID()), isDropTargeted: .constant(false), place: .tools)
                    .padding(20).frame(width: 740, height: 300)
                    .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("file-tools.png"), size: NSSize(width: 740, height: 300))
            ActionSearchWindow.shared.setPreview()
            render(ActionSearchView(model: ActionSearchWindow.shared), to: directory.appendingPathComponent("action-search.png"), size: NSSize(width: 580, height: 430))
                                    for (index, timer) in AppServices.shared.allTimers.prefix(3).enumerated() { timer.setPreview(remaining: Double(600 + index * 200), total: 1500) }
            render(TimersAppView().background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).preferredColorScheme(.dark), to: directory.appendingPathComponent("timers-page.png"), size: NSSize(width: 620, height: 236))
            captureMusicLayout(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "converter",
           let input = ProcessInfo.processInfo.environment["MACSPACES_CONVERTER_INPUT"] {
            // Every action on every sample (copies land beside the samples), then the wheel itself.
            let files = ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: input), includingPropertiesForKeys: nil)) ?? [])
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            Task { @MainActor in
                var failures = 0
                for file in files {
                    for tools in [false, true] {
                        for action in FileConverter.actions(for: [file], tools: tools) {
                            do {
                                let outputs = try await FileConverter.run(action, on: [file]) { _ in }
                                let sizes = outputs.map { url -> String in
                                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                                    return "\(url.lastPathComponent) (\(size) B)"
                                }
                                print("OK   \(file.lastPathComponent) → \(action.title): \(sizes.joined(separator: ", "))")
                            } catch {
                                failures += 1
                                print("FAIL \(file.lastPathComponent) → \(action.title): \(error.localizedDescription)")
                            }
                        }
                    }
                }
                let sample = files.first { $0.pathExtension == "png" }.map { [$0] } ?? []
                for (name, tools, hovered) in [("formats", false, 1), ("tools", true, 0)] {
                    ConverterWheel.shared.preview(sample, tools: tools, hovered: hovered)
                    render(ConverterWheelView(wheel: ConverterWheel.shared).environment(\.colorScheme, .dark).padding(20)
                            .background(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)),
                           to: directory.appendingPathComponent("converter-wheel-\(name).png"), size: NSSize(width: 360, height: 360))
                }
                print("Converter checks: \(failures) failures")
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "basket" {
            if ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom" { ThemeStore.shared.selectFamily(.blossom) }
            Task {
                // A file basket and the Tray page with synthetic files: screenshots,
                // a photo, a PDF, text files and one on a disconnected drive.
                let files = directory.appendingPathComponent("Basket files", isDirectory: true)
                try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
                let names = ["Trip itinerary.md", "Budget.csv", "Poster draft.txt"]
                for name in names { try? "Sample\n".write(to: files.appendingPathComponent(name), atomically: true, encoding: .utf8) }
                let today = DateFormatter(); today.dateFormat = "yyyy-MM-dd"
                let shots = ["Screenshot \(today.string(from: Date())) at 14.03.22.png", "Screenshot \(today.string(from: Date())) at 14.05.10.png", "Garden.png"]
                for (index, name) in shots.enumerated() { Self.writeQAPicture(files.appendingPathComponent(name), wide: index < 2, hue: CGFloat(index) * 0.3) }
                let pdf = files.appendingPathComponent("Boarding pass.pdf")
                Self.writeQAPDF(pdf)
                let offline = URL(fileURLWithPath: "/Volumes/QA Drive/Archive.zip")
                for (label, filled) in [("empty", false), ("files", true)] {
                    let store = ShelfStore(basketID: UUID())
                    if filled {
                        store.setPreviewItems([files.appendingPathComponent(shots[0]), files.appendingPathComponent(shots[2]), pdf] + names.prefix(1).map { files.appendingPathComponent($0) }, selectedIndex: 0)
                        await store.waitForFileMetadata()
                    }
                    render(BasketPanelView(manager: BasketWindowController.shared, store: store, basket: FileBasket(name: "Weekend trip"))
                            .frame(width: 380, height: 250)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .padding(30)
                            .background { WebsiteBlossomWallpaper() },
                           to: directory.appendingPathComponent("basket-\(label).png"), size: NSSize(width: 440, height: 310))
                    render(BasketBubble(manager: BasketWindowController.shared, store: store, basket: FileBasket(name: "Weekend trip"), open: {})
                            .frame(width: 64, height: 64).padding(28)
                            .background { WebsiteBlossomWallpaper() },
                           to: directory.appendingPathComponent("basket-bubble-\(label).png"), size: NSSize(width: 120, height: 120))
                }
                // The Tray page at the Nook's page size: browsing, a multi-selection
                // with an offline file, the Undo bar after Clear All, and empty.
                let tray = ShelfStore(basketID: UUID())
                tray.setPreviewItems(shots.map { files.appendingPathComponent($0) } + [pdf, offline] + names.map { files.appendingPathComponent($0) })
                await tray.waitForFileMetadata()
                let page = { TrayPageView(tray: tray, isDropTargeted: .constant(false)).frame(width: 600, height: 250).padding(10)
                    .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground).preferredColorScheme(.dark) }
                render(page(), to: directory.appendingPathComponent("tray-page.png"), size: NSSize(width: 620, height: 270))
                tray.select(tray.items[0]); tray.select(tray.items[3], extending: true); tray.select(tray.items[4], extending: true)
                render(page(), to: directory.appendingPathComponent("tray-page-selected.png"), size: NSSize(width: 620, height: 270))
                tray.select(nil); tray.setPreviewStatus(undo: nil, notice: "\u{201C}Screenshot at 14.01.07\u{201D} was deleted, so it left the Tray")
                render(page(), to: directory.appendingPathComponent("tray-page-notice.png"), size: NSSize(width: 620, height: 270))
                tray.setPreviewStatus(undo: nil, notice: nil)
                tray.removeAll()
                render(page(), to: directory.appendingPathComponent("tray-page-undo.png"), size: NSSize(width: 620, height: 270))
                tray.undoRemoval()
                tray.select(tray.items[4])
                render(page(), to: directory.appendingPathComponent("tray-page-offline.png"), size: NSSize(width: 620, height: 270))
                for family: ThemeFamily in [.midnight, .everforest] {
                    ThemeStore.shared.selectFamily(family)
                    tray.select(tray.items[0])
                    render(page(), to: directory.appendingPathComponent("tray-page-\(family.rawValue).png"), size: NSSize(width: 620, height: 270))
                }
                print("Basket and Tray captures written")
                NSApp.terminate(nil)
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "secure-storage" {
            // The real device key (Secure Enclave when present), in the isolated fixtures folder.
            let sample = Data("A pinned snippet".utf8)
            let sealed = try! SecureStorage.seal(sample)
            let opened = try! SecureStorage.open(sealed)
            precondition(opened == sample && sealed.range(of: sample) == nil)
            let again = try! SecureStorage.open(sealed)   // cached key, same result
            precondition(again == sample)
            print("Secure storage checks passed: Secure Enclave \(SecureEnclave.isAvailable ? "used" : "unavailable, keychain key used"), round trip, nothing readable")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "system-page" {
            // The System page with synthetic stats: graphs, details and the Overtime card.
            let stats = SystemStatsService(); stats.setPreview()
            ThemeStore.shared.selectFamily(.macspaces)
            let power = PowerSourceMonitor()
            power.setPreview(state: .charging, level: 64, minutesToFull: 40,
                             health: BatteryHealth(maximumCapacity: 87, conditionNormal: true, fetchedAt: Date()), cycles: 343,
                             temperatureC: 31, charger: ChargerInfo(name: "140W USB-C Power Adapter", connectionWatts: 140, ratedWatts: 140))
            power.input.setPreview(watts: 32, step: "28 V")
            render(SystemAppView(stats: stats, power: power, bluetooth: BluetoothMonitor(), keepAwake: KeepAwakeService())
                    // Match the real content region inside the standard 620-point shell.
                    .frame(width: 580, height: 314).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("system-page.png"), size: NSSize(width: 580, height: 314))
            let unplugged = PowerSourceMonitor()
            unplugged.setPreview(state: .onBattery, level: 72, minutesToEmpty: 318, onBatterySince: Date().addingTimeInterval(-4200),
                                 health: BatteryHealth(maximumCapacity: 87, conditionNormal: true, fetchedAt: Date()), cycles: 343)
            render(SystemAppView(stats: stats, power: unplugged, bluetooth: BluetoothMonitor(), keepAwake: KeepAwakeService())
                    .frame(width: 580, height: 314).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("system-page-battery.png"), size: NSSize(width: 580, height: 314))
            // The Large Battery widget.
            render(NookBatteryWidget(monitor: power, bluetooth: BluetoothMonitor(), compact: false, large: true)
                    .frame(width: 300, height: Design.nookHeight - 70).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("battery-widget-large.png"), size: NSSize(width: 300, height: Design.nookHeight - 70))
            // Small and Medium, side by side.
            render(HStack(spacing: 12) {
                NookBatteryWidget(monitor: power, bluetooth: BluetoothMonitor(), compact: true).frame(width: 116, height: 70)
                NookBatteryWidget(monitor: power, bluetooth: BluetoothMonitor(), compact: false).frame(width: 160, height: 170)
            }
            .padding(12).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("battery-widget-small-medium.png"), size: NSSize(width: 324, height: 194))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clock" {
            WidgetOptions.shared.clockPlaces = WidgetOptions.defaultWorldCities
            for (name, width, style) in [("dot-medium", 320.0, WidgetOptions.ClockStyle.dot), ("dot-large", 460.0, .dot), ("regular-large", 300.0, .regular)] {
                WidgetOptions.shared.clockStyle = style
                render(NookClockWidget(compact: false).frame(width: width, height: 170)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(14).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("clock-\(name).png"), size: NSSize(width: width + 28, height: 198))
            }
            // The Map, with a pin dropped on Tokyo.
            WidgetOptions.shared.clockPin = .init(latitude: 35.7, longitude: 139.7, zone: "Asia/Tokyo", name: "Tokyo")
            for (name, width) in [("map-medium", 320.0), ("map-large", 460.0)] {
                WidgetOptions.shared.clockStyle = .map
                render(NookClockWidget(compact: false).frame(width: width, height: 170)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(14).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("clock-\(name).png"), size: NSSize(width: width + 28, height: 198))
            }
            // The Clock page: the Map, time scrubber and places at page size.
            WidgetOptions.shared.clockPlaces = ["America/New_York", "Europe/London", "Asia/Tokyo"]
            render(ClockPage().frame(width: 620, height: 300)
                    .background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("clock-page.png"), size: NSSize(width: 620, height: 300))
            WidgetOptions.shared.clockStyle = .dot
            render(NookClockWidget(compact: true).frame(width: 116, height: 70).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("clock-dot-small.png"), size: NSSize(width: 116, height: 70))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "dock-settings" {
            let suite = "dev.opensource.MacSpaces.QA.dock." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let settings = NookSettings(defaults: defaults)
            render(ScrollView { DockAppsCard(settings: settings).padding(20) }.frame(width: 640, height: 760)
                    .background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("dock-settings.png"), size: NSSize(width: 640, height: 760))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "timers" {
            captureTimersRedesign(to: directory)
            let surface = ThemeStore.shared.notch.surface
            render(TimersAppView().frame(width: 620, height: 196)
                    .background(surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("timers-idle.png"), size: NSSize(width: 620, height: 196))
            render(HStack(spacing: 12) {
                ForEach(Array([577.0, 878, 1479].enumerated()), id: \.offset) { slot, left in
                    NookTimerWidget(service: TimerService(previewRemaining: left, total: 1500, slot: slot), compact: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12).frame(width: 620, height: 196).background(surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("timers-running.png"), size: NSSize(width: 620, height: 196))
            // The closed notch's times, each in its timer's colour.
            let running = [583.0, 1483, 1485].enumerated().map { TimerService(previewRemaining: $1, total: 1500, slot: $0) }
            render(HStack(spacing: 6) {
                Image(systemName: "timer").font(.system(size: 11, weight: .semibold)).foregroundStyle(running[0].tint)
                ForEach(running, id: \.slot) { Text($0.remainingText).foregroundStyle($0.tint) }
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
            .frame(width: 200, height: 32).background(Color.black),
                   to: directory.appendingPathComponent("timers-notch.png"), size: NSSize(width: 200, height: 32))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "activities" {
            render(ActivitiesSettingsPane().frame(width: 720, height: 900), to: directory.appendingPathComponent("activities-settings.png"), size: NSSize(width: 720, height: 900))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "coding" {
            CodingStats.shared.preview()
            AgentActivityMonitor.shared.preview()
            for tab in CodingPanel.Tab.allCases where tab != .shell && tab != .homebrew {
                render(CodingPanel(tab: tab).frame(width: 760, height: 330).padding(20).background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("coding-\(tab.rawValue).png"), size: NSSize(width: 800, height: 370))
            }
            captureTerminalTabs(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "site-converter" {
            if ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom" { ThemeStore.shared.selectFamily(.blossom) }
            // Frames for the website's File Converter clip: formats, then tools landing on Under 1 MB.
            let samples = directory.appendingPathComponent("site-samples", isDirectory: true)
            try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
            let photo = samples.appendingPathComponent("Golden hour.png")
            let size = NSSize(width: 800, height: 520)
            let picture = NSImage(size: size)
            picture.lockFocus()
            NSGradient(colors: [NSColor(red: 0.98, green: 0.62, blue: 0.35, alpha: 1), NSColor(red: 0.55, green: 0.32, blue: 0.62, alpha: 1)])?
                .draw(in: NSRect(origin: .zero, size: size), angle: -70)
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 520, y: 300, width: 120, height: 120)).fill()
            NSColor(red: 0.2, green: 0.12, blue: 0.25, alpha: 0.9).setFill()
            let hills = NSBezierPath(); hills.move(to: .zero)
            hills.curve(to: NSPoint(x: 800, y: 120), controlPoint1: NSPoint(x: 260, y: 260), controlPoint2: NSPoint(x: 520, y: 40))
            hills.line(to: NSPoint(x: 800, y: 0)); hills.close(); hills.fill()
            picture.unlockFocus()
            if let tiff = picture.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) { try? rep.representation(using: .png, properties: [:])?.write(to: photo) }
            let wheel = ConverterWheel.shared
            var frame = 0
            func shot(tools: Bool, hovered: Int?) {
                wheel.preview([photo], tools: tools, hovered: hovered)
                // MACSPACES_CONVERTER_BG=white or black renders on a flat colour (a pair gives transparency).
                let flat = ProcessInfo.processInfo.environment["MACSPACES_CONVERTER_BG"]
                render(ZStack {
                    if ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom" {
                        WebsiteBlossomWallpaper()
                    } else if let flat {
                        (flat == "white" ? Color.white : Color.black)
                    } else {
                        LinearGradient(colors: [Color(red: 0.13, green: 0.16, blue: 0.24), Color(red: 0.36, green: 0.27, blue: 0.42)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    ConverterWheelView(wheel: wheel).environment(\.colorScheme, .dark).scaleEffect(1.75)
                    // The site's poster: the pointer on the lit wedge, as in the reel.
                    if ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom", let hovered {
                        let step = 360 / Double(max(wheel.actions.count, 1))
                        let angle = (Double(hovered) * step - 90 + step * 0.18) * .pi / 180
                        let radius = ((ConverterWheel.innerRadius + ConverterWheel.outerRadius) / 2 + 24) * 1.75
                        Image(systemName: "cursorarrow").font(.system(size: 24)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 2)
                            .position(x: 600 + cos(angle) * radius + 7, y: 351 + sin(angle) * radius + 11)
                    }
                }
                .frame(width: 1200, height: 702),
                       to: directory.appendingPathComponent(String(format: "site-converter-%03d.png", frame)), size: NSSize(width: 1200, height: 702))
                frame += 1
            }
            shot(tools: false, hovered: nil)
            for index in 0..<min(5, max(1, FileConverter.actions(for: [photo], tools: false).count)) { shot(tools: false, hovered: index) }
            let tools = FileConverter.actions(for: [photo], tools: true)
            shot(tools: true, hovered: nil)
            if let target = tools.firstIndex(where: { $0.id == "tool.under1mb" }) { shot(tools: true, hovered: target) }
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "wheel" {
            // The converter wheel with one, two and many choices.
            let samples = directory.appendingPathComponent("wheel-samples", isDirectory: true)
            try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
            for name in ["archive.zip", "notes.txt", "photo.png"] { try? Data("x".utf8).write(to: samples.appendingPathComponent(name)) }
            for (name, tools) in [("archive.zip", false), ("archive.zip", true), ("notes.txt", true), ("photo.png", false)] {
                let wheel = ConverterWheel.shared
                wheel.preview([samples.appendingPathComponent(name)], tools: tools, hovered: 0)
                render(ConverterWheelView(wheel: wheel).frame(width: 320, height: 320)
                        .background(LinearGradient(colors: [.orange, .purple], startPoint: .top, endPoint: .bottom)),
                       to: directory.appendingPathComponent("wheel-\(name)-\(tools ? "tools" : "formats")-\(wheel.actions.count).png"),
                       size: NSSize(width: 320, height: 320))
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clipboard-popup-live" {
            // The real panel: it must take the keyboard without activating MacSpaces,
            // type into search, move with the arrows and close with Escape.
            AppServices.shared.clipboard.setPreviewEntries(["alpha", "north gate", "beta", "gamma"])
            let popup = ClipboardPopup.shared
            popup.show()
            func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) {
                guard let window = NSApp.keyWindow, let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters,
                    charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) else { return }
                NSApp.sendEvent(event)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let window = NSApp.keyWindow
                precondition(popup.isShown && window != nil, "The popup takes the keyboard")
                precondition(window?.firstResponder is NSTextView, "Search has focus")
                for character in "nor" { key(0, String(character)) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    precondition(popup.model.query == "nor", "Typing searches (got \(popup.model.query))")
                    precondition(popup.model.items.map(\.text) == ["north gate"])
                    key(UInt16(kVK_ANSI_U), "u", .control)
                    precondition(popup.model.query.isEmpty && popup.model.items.count == 4)
                    key(UInt16(kVK_DownArrow), "\u{F701}"); key(UInt16(kVK_DownArrow), "\u{F701}")
                    precondition(popup.model.cursor == 2, "Arrows move the selection")
                    key(UInt16(kVK_UpArrow), "\u{F700}", .shift)
                    precondition(popup.model.selection.count == 2, "Shift-arrows choose several")
                    key(UInt16(kVK_Escape), "\u{1B}")
                    precondition(!popup.isShown, "Escape closes it")
                    print("Clipboard popup checks passed: keyboard focus, search, clear search, arrows, multi-select and Escape")
                    NSApp.terminate(nil)
                }
            }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "site-themes" {
            // Every theme drawer open, as in Settings → Appearance, for the website's Themes tab.
            ThemeStore.shared.selectFamily(ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom" ? .blossom : .everforest)
            let picker = NookThemePicker().padding(24).frame(width: 760)
                .background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark)
            let height = NSHostingView(rootView: picker).fittingSize.height
            render(picker.frame(height: height), to: directory.appendingPathComponent("themes-all.png"), size: NSSize(width: 760, height: height))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "site-green" {
            // Website stills in Everforest: the clipboard popup and the coding tabs,
            // all with synthetic data (no real clips or logs).
            ThemeStore.shared.selectFamily(ProcessInfo.processInfo.environment["MACSPACES_DEMO_THEME"] == "blossom" ? .blossom : .everforest)
            let surface = ThemeStore.shared.notch.surface
            let monitor = ClipboardMonitor()
            // Every clip fits its row whole (no "…").
            monitor.setPreviewEntries(["Spring workspace\nShare the launch kit", "https://example.com/launch-notes",
                                       "#F59AB5", "brew upgrade", "Meet at the north entrance", "Invoice 1042", "#24161C",
                                       "let total = items.reduce(0, +)", "Weekend plan", "Flight AB 123, seat 14C", "Table for four at 7"])
            if let first = monitor.entries.first { _ = monitor.toggleFavorite(first) }
            let model = ClipboardPopup.shared.model
            model.open(monitor: monitor)
            model.setCursor(0)
            render(ClipboardPopupView(model: model).frame(width: 660, height: 440).background(surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("clipboard-popup-green.png"), size: NSSize(width: 660, height: 440))
            // The Tray page with a few synthetic project files.
            let trayFolder = directory.appendingPathComponent("Tray files", isDirectory: true)
            try? FileManager.default.createDirectory(at: trayFolder, withIntermediateDirectories: true)
            var trayFiles: [URL] = []
            let plan = "# Launch plan\n\n" + (1...14).map { "- Step \($0): notarize, tag, update the tap and check the site" }.joined(separator: "\n")
            let budget = "Item,Cost,Owner\n" + ["Venue", "Prints", "Catering", "Lighting", "Sound", "Signage", "Travel", "Posters", "Coffee", "Flowers", "Tickets", "Badges"]
                .enumerated().map { "\($1),\(120 * ($0 + 1)),Ops" }.joined(separator: "\n")
            let notes = (1...16).map { "Question \($0): what would make the first week easier for someone new to the team?" }.joined(separator: "\n\n")
            for (name, text) in [("Launch plan.md", plan), ("Budget.csv", budget), ("Interview notes.txt", notes)] {
                let url = trayFolder.appendingPathComponent(name)
                try? text.write(to: url, atomically: true, encoding: .utf8)
                trayFiles.append(url)
            }
            let photo = trayFolder.appendingPathComponent("Cover draft.png")
            let picture = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { rect in
                NSGradient(colors: [NSColor(srgbRed: 0.65, green: 0.75, blue: 0.5, alpha: 1), NSColor(srgbRed: 0.2, green: 0.33, blue: 0.24, alpha: 1)])?.draw(in: rect, angle: -60)
                NSColor(white: 1, alpha: 0.85).setFill()
                NSBezierPath(ovalIn: NSRect(x: 200, y: 200, width: 200, height: 200)).fill()
                return true
            }
            if let tiff = picture.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: photo); trayFiles.insert(photo, at: 0)
            }
            let tray = ShelfStore(basketID: UUID())
            tray.setPreviewItems(trayFiles, selectedIndex: 0)
            // Thumbnails load asynchronously: render once to start them, then capture.
            for _ in 0..<2 {
                render(TrayPageView(tray: tray, isDropTargeted: .constant(false)).frame(width: 700, height: 210).padding(10).background(surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("tray-green.png"), size: NSSize(width: 720, height: 230))
                RunLoop.main.run(until: Date().addingTimeInterval(2))
            }
            CodingStats.shared.preview()
            AgentActivityMonitor.shared.preview()
            for tab in [CodingPanel.Tab.agents, .github] {
                render(CodingPanel(tab: tab).frame(width: 760, height: 330).padding(20).background(surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("coding-green-\(tab.rawValue).png"), size: NSSize(width: 800, height: 370))
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clipboard-popup" {
            // The history popup and Settings → Clipboard, with synthetic clips only.
            let monitor = ClipboardMonitor()
            monitor.setPreviewEntries(["Quarterly summary, second draft\nwith notes from Thursday", "https://example.com/launch-notes",
                                       "#3E6A34", "brew upgrade", "Meet at the north entrance", "Invoice 1042", "#F4C095",
                                       "let total = items.reduce(0, +)", "Weekend plan", "Flight AB 123, seat 14C", "Ten"])
            if let first = monitor.entries.first { _ = monitor.toggleFavorite(first) }
            let model = ClipboardPopup.shared.model
            model.open(monitor: monitor)
            model.setCursor(1)
            render(ClipboardPopupView(model: model).frame(width: 660, height: 440).padding(30)
                    .background(LinearGradient(colors: [.orange, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)),
                   to: directory.appendingPathComponent("clipboard-popup.png"), size: NSSize(width: 720, height: 500))
            model.query = "nort"
            render(ClipboardPopupView(model: model).frame(width: 660, height: 440).padding(30)
                    .background(LinearGradient(colors: [.orange, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)),
                   to: directory.appendingPathComponent("clipboard-popup-search.png"), size: NSSize(width: 720, height: 500))
            render(FolioSettingsPane().frame(width: 760, height: 1500),
                   to: directory.appendingPathComponent("clipboard-settings.png"), size: NSSize(width: 760, height: 1500))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "clipboard-queue" {
            // The paste queue on the Clipboard page and widget, with synthetic clips only.
            let monitor = ClipboardMonitor()
            monitor.setPreviewEntries(["Quarterly summary, second draft", "https://example.com/launch-notes", "brew upgrade",
                                       "Meet at the north entrance", "Invoice 1042"])
            for (label, access) in [("ready", false), ("access", true)] {
                monitor.setPreviewQueue(["Quarterly summary, second draft", "https://example.com/launch-notes", "Meet at the north entrance"],
                                        needsAccess: access)
                // The queue's card, then Folio's Clipboard place, where the history lives.
                render(PasteQueueCard(monitor: monitor).padding(20).frame(width: 740, height: 200)
                        .background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("clipboard-queue-\(label).png"), size: NSSize(width: 740, height: 200))
                render(TrayPageView(tray: ShelfStore(basketID: UUID()), isDropTargeted: .constant(false), clipboard: monitor, place: .clipboard)
                        .padding(20).frame(width: 740, height: 300)
                        .background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("clipboard-folio-\(label).png"), size: NSSize(width: 740, height: 300))
                render(ClipboardWidget(monitor: monitor).frame(width: 260, height: 150)
                        .background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                       to: directory.appendingPathComponent("clipboard-widget-\(label).png"), size: NSSize(width: 260, height: 150))
            }
            // The Nook's Tray page switching between the Tray and two baskets.
            let files = directory.appendingPathComponent("Basket files", isDirectory: true)
            try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            let names = ["Trip itinerary.md", "Budget.csv", "Poster draft.txt"]
            for name in names { try? "Sample\n".write(to: files.appendingPathComponent(name), atomically: true, encoding: .utf8) }
            BasketWindowController.shared.setPreviewBaskets([("Weekend trip", names.map { files.appendingPathComponent($0) }),
                                                            ("Receipts", [])])
            let tray = ShelfStore(basketID: UUID())
            tray.setPreviewItems([files.appendingPathComponent(names[0])], selectedIndex: nil)
            render(TrayPageView(tray: tray, isDropTargeted: .constant(false)).padding(20).frame(width: 740, height: 260)
                    .background(ThemeStore.shared.notch.surface).preferredColorScheme(.dark),
                   to: directory.appendingPathComponent("tray-page-baskets.png"), size: NSSize(width: 740, height: 260))
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "site-agent-popout" {
            captureAgentPopoutClip(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "homebrew" {
            captureHomebrew(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "agent-popout" {
            captureAgentPopout(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "notch-shapes" {
            captureNotchShapes(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "notch-looks" {
            captureNotchLooks(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "spaces" {
            captureSpaces(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "island-shapes" {
            captureIslandShapes(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "motion-cost" {
            measureMotionCost(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "settings-pages" {
            SettingsControlsCaptures.capturePages(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "settings-controls" {
            SettingsControlsCaptures.capture(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "themes-redesign" {
            ThemesRedesignCaptures.capture(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "theme-lag" {
            ThemeLagChecks.measure(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "bubble-exit" {
            BubbleExitCaptures.capture(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "open-morph-song" {
            OpenMorphCaptures.captureSong(into: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "open-morph" {
            OpenMorphCaptures.capture(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "pulse-compare" {
            PerformanceBudget.comparePulse(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "budget" {
            PerformanceBudget.measure(to: directory)
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "lyric-styles" {
            captureLyricStyles(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "music-additions" {
            captureMusicAdditions(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        if ProcessInfo.processInfo.environment["MACSPACES_QA_SCOPE"] == "music-layout" {
            captureMusicLayout(to: directory)
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return true
        }
        let clipboard = ClipboardMonitor()
        clipboard.setPreviewEntries(["Design review at 10:30", "A small space for a clear head."])
        _ = clipboard.toggleFavorite(clipboard.entries[0])
        let stats = SystemStatsService(); stats.setPreview()
        let awake = KeepAwakeService()
        for family in [ThemeFamily.macspaces, .everforest, .glass] {
            ThemeStore.shared.selectFamily(family)
            let view = HStack(spacing: 14) {
                tile("Clipboard") { ClipboardWidget(monitor: clipboard) }
                tile("System Stats") { SystemStatsWidget(service: stats) }
                tile("Keep Awake") { KeepAwakeWidget(service: awake) }
            }
            .padding(18)
            .background(ThemeStore.shared.notch.surfaceGradient)
            .environment(\.colorScheme, .dark)
            render(view, to: directory.appendingPathComponent("features-\(family.rawValue).png"))
        }
        let player = NowPlayingController()
        var track = NowPlayingInfo()
        track.title = "A long track title that should wrap without hiding the playback controls"
        track.artist = "MacSpaces UI check"
        track.sourceName = "Music"
        track.capabilities = [.playPause, .previous, .next, .seek]
        track.duration = 240
        track.elapsed = 75
        track.isPlaying = true
        player.setPreviewInfo(track)
        renderMusic(player, name: "music-long-title", directory: directory)
        // The Home tile must pick its layout by width, never by title length.
        for (name, title) in [("tile-short", "Naked on the Floor"), ("tile-long", "Maps - Live at the Royal Albert Hall")] {
            track.title = title; player.setPreviewInfo(track)
            render(MediaPlayerView(nowPlaying: player).padding(.horizontal, 5).frame(width: 300, height: 190)
                .background(ThemeStore.shared.notch.surface).foregroundStyle(ThemeStore.shared.nookForeground)
                .environment(\.colorScheme, .dark), to: directory.appendingPathComponent("music-\(name).png"), size: NSSize(width: 300, height: 190))
        }
        track.title = "A long track title that should wrap without hiding the playback controls"
        track.duration = 0
        track.capabilities.remove(.seek)
        track.title = "Live stream"
        track.artist = "Radio"
        player.setPreviewInfo(track)
        renderMusic(player, name: "music-live", directory: directory)
        player.setPreviewInfo(NowPlayingInfo())
        renderMusic(player, name: "music-empty", directory: directory)
        let lyrics = LyricsService(nowPlaying: player)
        lyrics.setPreview(current: "A synthetic lyric line", source: .lyrics)
        let fixtureFile = directory.appendingPathComponent("Fixture note.txt")
        try! Data("A synthetic file for the basket check.".utf8).write(to: fixtureFile)
        let basket = ShelfStore(basketID: UUID())
        basket.add(url: fixtureFile)
        render(ShelfView(store: basket, isDropTargeted: .constant(false)).padding(12)
            .frame(width: 500, height: 240).background(ThemeStore.shared.notch.surface),
               to: directory.appendingPathComponent("file-basket.png"), size: NSSize(width: 500, height: 240))
        ThemeStore.shared.selectFamily(.macspaces)
        let dockSuite = "MacSpaces.DockQA." + UUID().uuidString
        let dockDefaults = UserDefaults(suiteName: dockSuite)!
        defer { dockDefaults.removePersistentDomain(forName: dockSuite) }
        let dockSettings = NookSettings(defaults: dockDefaults)
        dockSettings.widgets = [.media, .timer, .clock]
        track.title = "Evening light"
        track.artist = "Sample Artist"
        track.album = "Sample Album"
        track.sourceBundleID = "com.apple.Music"
        // A synthetic cover so the artwork ambience is visible in captures.
        track.artwork = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { rect in
            NSGradient(colors: [.systemTeal, .systemBlue, .systemPurple, .systemPink])?.draw(in: rect, angle: 35)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 190, y: 190, width: 220, height: 220)).fill()
            return true
        }
        track.duration = 240
        track.capabilities = [.playPause, .previous, .next, .seek]
        player.setPreviewInfo(track)
        for (name, width, hardware) in [("wide", CGFloat(1440), true), ("narrow", CGFloat(500), true), ("external", CGFloat(900), false)] {
            let geometry = hardware ? NotchGeometry(width: 185, height: 32, isHardwareNotch: true) : .synthetic
            let model = NotchViewModel(geometry: geometry, availableWidth: width, settings: dockSettings,
                shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
            model.state = .expanded
            precondition(model.expandedHeaderTopInset >= (hardware ? geometry.height : 0))
            precondition(model.expandedPanelSize.height + NotchViewModel.dockGap + NotchViewModel.dockHeight == model.expandedSize.height)
            // Stats grows the panel, and the dock stays inside what takes clicks.
            let plainHeight = model.expandedSize.height, shownTab = model.selectedTab
            model.selectedTab = .music
            let musicHeight = model.expandedSize.height
            MusicStatsCaption.shared.line = .init(rank: 1, title: "Sample", detail: nil)
            precondition(model.expandedSize.height == musicHeight + MusicStatsCaptionBar.panelGrowth, "Stats didn't grow the panel")
            MusicStatsCaption.shared.line = nil
            model.selectedTab = shownTab
            precondition(model.expandedSize.height == plainHeight)
            precondition(model.expandedInteractiveSize == model.expandedSize)
            let canvas = NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28)
            render(NotchContainerView(viewModel: model).overlay(alignment: .top) {
                if hardware { UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                    .fill(.black).frame(width: geometry.width, height: geometry.height) }
            }, to: directory.appendingPathComponent("dock-" + name + ".png"), size: canvas)
        }
        // Every Home widget, in realistic profile combinations, for design review.
        AppServices.shared.systemStats.setPreview()
        AppServices.shared.calendar.setAppPreview()
        AppServices.shared.clipboard.setPreviewEntries(["Design review at 10:30", "https://github.com/zlichtman/MacSpaces", "Remember the lake photos"])
        let day: (Int, Int, Double, Double) -> WeatherSnapshot.Day = { offset, code, high, low in
            .init(date: Calendar.current.date(byAdding: .day, value: offset, to: Date())!, weatherCode: code, high: high, low: low)
        }
        let hours: [WeatherSnapshot.Hour] = (0..<12).map { offset in
            .init(date: Calendar.current.date(byAdding: .hour, value: offset, to: Date())!, weatherCode: [1, 1, 2, 3, 3, 61, 61, 3, 2, 1, 0, 0][offset],
                  temperature: [20, 21, 21, 20, 19, 17, 16, 16, 15, 15, 14, 13][offset], isDay: offset < 5, precipitationChance: [0, 0, 5, 20, 40, 70, 60, 30, 10, 0, 0, 0][offset])
        }
        AppServices.shared.weather.setPreviewSnapshot(.init(temperature: 20, weatherCode: 1, high: 22, low: 12,
            upcoming: [day(1, 0, 24, 13), day(2, 61, 18, 11), day(3, 3, 19, 10), day(4, 1, 21, 12)],
            hourly: hours, feelsLike: 19, humidity: 58, windSpeed: 12, precipitationChance: 70,
            sunrise: Date().addingTimeInterval(-36000), sunset: Date().addingTimeInterval(9000)))
        let homeProfiles: [(String, [NookWidgetKind])] = [
            ("everyday", [.media, .timer, .clock, .weather, .battery]),
            ("planning", [.calendar, .todos, .notes, .clipboard]),
            ("tools", [.shortcuts, .quickActions, .keepAwake, .systemStats]),
            ("sound", [.mirror, .clock])
        ]
        // Explicit sizes: stacked smalls of every kind next to large tiles.
        let sizedProfiles: [(String, [(NookWidgetKind, NookWidgetSize)])] = [
            ("sizes-a", [(.media, .small), (.calendar, .small), (.weather, .large), (.clock, .small), (.timer, .small)]),
            ("sizes-b", [(.calendar, .large), (.clipboard, .small), (.notes, .small), (.systemStats, .small), (.keepAwake, .small)]),
            ("sizes-c", [(.todos, .medium), (.quickActions, .large), (.battery, .small), (.systemStats, .medium)]),
            ("sizes-running", [(.timer, .small), (.clock, .small), (.battery, .small), (.media, .medium)])
        ]
        // The fixture bundle has its own defaults, so this countdown is isolated.
        AppServices.shared.timerService.start(seconds: 24 * 60 + 58)
        defer { AppServices.shared.timerService.cancel() }
        for (name, widgets) in homeProfiles + sizedProfiles.map({ ($0.0, $0.1.map(\.0)) }) {
            dockSettings.widgets = widgets
            let model = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
                settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
            model.state = .expanded
            // One profile shows a selected widget (click to select, Delete to remove).
            if name == "everyday" { model.selectedWidget = .weather }
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("home-" + name + ".png"),
                   size: NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28))
        }
        // The Terminal widget after a quick command (QA bundle only; harmless output).
        dockSettings.widgets = [.terminal, .clock, .timer]
        AppServices.shared.quickShell.start()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        AppServices.shared.quickShell.run("printf '\\033[32m==>\\033[0m Installing tree\\n\\033[32m✓\\033[0m tree 2.2.1 installed\\n'")
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        let shellModel = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
            settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
            timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
            systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
        shellModel.state = .expanded
        render(NotchContainerView(viewModel: shellModel), to: directory.appendingPathComponent("home-terminal.png"),
               size: NSSize(width: shellModel.expandedSize.width + 52, height: shellModel.expandedSize.height + 28))
        dockSettings.widgets = [.terminal, .weather, .systemStats, .clock, .timer]
        render(NotchContainerView(viewModel: shellModel), to: directory.appendingPathComponent("home-terminal-medium.png"),
               size: NSSize(width: shellModel.expandedSize.width + 52, height: shellModel.expandedSize.height + 28))
        // The Terminal page shares the widget's shell.
        let savedDock = dockSettings.dockApps
        dockSettings.dockApps = [.music, .calendar, .terminal, .weather, .tray]
        let pageModel = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
            settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
            timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
            systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
        pageModel.state = .expanded
        pageModel.selectedTab = .terminal
        render(NotchContainerView(viewModel: pageModel), to: directory.appendingPathComponent("page-terminal.png"),
               size: NSSize(width: pageModel.expandedSize.width + 52, height: pageModel.expandedSize.height + 28))
        // The Shortcuts page (your own shortcut names; QA output only).
        let shortcutsModel = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
            settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
            timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
            systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
        shortcutsModel.state = .expanded
        shortcutsModel.selectedTab = .shortcuts
        AppServices.shared.shortcuts.startIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        render(NotchContainerView(viewModel: shortcutsModel), to: directory.appendingPathComponent("page-shortcuts.png"),
               size: NSSize(width: shortcutsModel.expandedSize.width + 52, height: shortcutsModel.expandedSize.height + 28))
        dockSettings.dockApps = savedDock
        AppServices.shared.quickShell.stop()
        // Two Home versions: the dock gains a third capsule, one button per Home.
        let firstHome = dockSettings.activeProfile
        dockSettings.addProfile(named: "Profile", copyingCurrent: true)
        let secondHome = dockSettings.activeProfile
        let versionsModel = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
            settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
            timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
            systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
        versionsModel.state = .expanded
        render(NotchContainerView(viewModel: versionsModel), to: directory.appendingPathComponent("home-versions.png"),
               size: NSSize(width: versionsModel.expandedSize.width + 52, height: versionsModel.expandedSize.height + 28))
        dockSettings.removeProfile(secondHome)
        dockSettings.activeProfileID = firstHome.id
        // A file hovering over the closed notch, before the Tray opens.
        let dropModel = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
            settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
            timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
            systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
        dropModel.isDropTargeted = true
        render(NotchContainerView(viewModel: dropModel).background(Color(white: 0.55)),
               to: directory.appendingPathComponent("notch-file-drop.png"), size: NSSize(width: 420, height: 110))
        dockSettings.widgets = [.media, .timer, .clock]
        AppServices.shared.calendar.setAppPreview()
        dockSettings.dockApps = NotchTab.appPages
        for tab in [NotchTab.music, .calendar, .notes, .weather, .reminders, .timers, .clipboard, .system] {
            let model = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
                settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
            model.selectedTab = tab; model.state = .expanded
            render(NotchContainerView(viewModel: model).overlay(alignment: .top) {
                    UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                        .fill(.black).frame(width: 185, height: 32)
                },
                to: directory.appendingPathComponent("app-" + tab.rawValue + ".png"),
                size: NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28))
        }
        // Karma (2.38) on the Music and Calendar pages.
        ThemeStore.shared.selectFamily(.karma)
        for tab in [NotchTab.music, .calendar] {
            let model = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
                settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
            model.selectedTab = tab; model.state = .expanded
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("karma-\(tab.rawValue).png"),
                   size: NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28))
        }
        SettingsNavigationModel.shared.selection = .appearance
        render(SettingsView(), to: directory.appendingPathComponent("settings-appearance-karma.png"), size: NSSize(width: 980, height: 1180))
        // Every drawer open, to review all palettes.
        ThemeStore.shared.selectFamily(.blossom)
        render(SettingsView(), to: directory.appendingPathComponent("settings-themes.png"), size: NSSize(width: 980, height: 2150))
        // Patterned themes on a real page.
        for (family, tab) in [(ThemeFamily.blossom, NotchTab.music), (.monsoon, .calendar), (.alpine, .weather),
                              (.rainbow, .timers), (.synthwave, .music), (.codeRain, .system), (.lava, .reminders), (.firefly, .calendar)] {
            ThemeStore.shared.selectFamily(family)
            let model = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
                settings: dockSettings, shelf: basket, nowPlaying: player, powerMonitor: AppServices.shared.powerMonitor,
                timerService: AppServices.shared.timerService, bluetoothMonitor: AppServices.shared.bluetooth,
                systemActivityMonitor: AppServices.shared.systemActivity, lyrics: lyrics)
            model.selectedTab = tab; model.state = .expanded
            render(NotchContainerView(viewModel: model), to: directory.appendingPathComponent("motif-\(family.rawValue).png"),
                   size: NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28))
        }
        ThemeStore.shared.selectFamily(.macspaces)
        // The fixture bundle has its own defaults domain, so this never touches a real profile.
        NookSettings.shared.widgets = [.media, .calendar, .weather, .clock, .timer, .notes]
        // Appearance with Custom selected, so the new row and the pickers show.
        ThemeStore.shared.customThemeBackground = "2B1E3A"; ThemeStore.shared.customThemeAccent = "FF8A5B"
        ThemeStore.shared.selectFamily(.custom)
        SettingsNavigationModel.shared.selection = .appearance
        render(SettingsView(), to: directory.appendingPathComponent("settings-appearance.png"), size: NSSize(width: 980, height: 1180))
        ThemeStore.shared.selectFamily(.macspaces)
        // Every page at the window's minimum size: nothing may push the sidebar off.
        for (label, size) in [("min", NSSize(width: 720, height: 520)), ("tiled", NSSize(width: 520, height: 480))] {
            for destination in SettingsDestination.allCases {
                SettingsNavigationModel.shared.selection = destination
                render(SettingsView().frame(width: size.width, height: size.height),
                       to: directory.appendingPathComponent("settings-\(label)-" + destination.rawValue + ".png"), size: size)
            }
        }
        for destination in [SettingsDestination.permissions, .widgets, .general] {
            SettingsNavigationModel.shared.selection = destination
            render(SettingsView(), to: directory.appendingPathComponent("settings-" + destination.rawValue + ".png"), size: NSSize(width: 980, height: 900))
        }
        print("Native feature captures and existing layout/device regressions passed.")
        DispatchQueue.main.async { NSApp.terminate(nil) }
        return true
    }
    /// The Notes page on synthetic notes in a throwaway file: with notes (the first has another version),
    /// with a search typed, Recently Deleted and empty. Files: `notes-page/*.png`.
    private static func captureNotesPage(to directory: URL) {
        let output = directory.appendingPathComponent("notes-page", isDirectory: true)
        let fixtures = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: fixtures)
            NotesAppView.qaStart = ("", false)
        }
        ThemeStore.shared.selectFamily(.macspaces)
        NookSettings.shared.dockApps = [.music, .calendar, .notes, .weather, .tray]
        func shot(_ name: String, query: String = "", showsDeleted: Bool = false) {
            NotesAppView.qaStart = (query, showsDeleted)
            let model = NotchViewModel(geometry: NotchGeometry(width: 185, height: 32, isHardwareNotch: true), availableWidth: 1440,
                settings: NookSettings.shared, shelf: ShelfStore.shared, nowPlaying: AppServices.shared.nowPlaying,
                powerMonitor: AppServices.shared.powerMonitor, timerService: AppServices.shared.timerService,
                bluetoothMonitor: AppServices.shared.bluetooth, systemActivityMonitor: AppServices.shared.systemActivity,
                lyrics: AppServices.shared.lyrics)
            model.selectedTab = .notes; model.state = .expanded
            render(NotchContainerView(viewModel: model), to: output.appendingPathComponent(name + ".png"),
                   size: NSSize(width: model.expandedSize.width + 52, height: model.expandedSize.height + 28))
        }
        let service = NotesService(url: fixtures.appendingPathComponent("notes.json"), legacyText: "")
        AppServices.shared.notes = service
        for text in ["Trip to Lisbon\nBook the tram tour and a table near the river.", "Groceries\nOat milk, lemons, rye bread",
                     "Book list\nThe long novel first, then the short stories.", "Interview questions\nWhat would make the first week easier?"] {
            if let id = service.create() { service.save(id, text: text) }
        }
        if let first = service.active.first, var stale = service.draft(of: first.id) {
            service.save(first.id, text: first.current.text + "\nPack the good shoes.")
            stale.text += "\nBring a raincoat."
            _ = service.commit(&stale)
        }
        for text in ["Old packing list\nTent, stove, maps", "Draft reply\nThanks, I'll look on Thursday."] {
            if let id = service.create() { _ = service.trash(id, text: text, base: nil) }
        }
        shot("notes")
        shot("search", query: "book")
        shot("recently-deleted", showsDeleted: true)
        print("notes-page: \(service.active.count) notes, \(service.deleted.count) deleted, \(StoredNote.ids(matching: "book", in: service.active).count) match \"book\", \(service.active.first?.conflicts.count ?? 0) other version on the first")
        AppServices.shared.notes = NotesService(url: fixtures.appendingPathComponent("empty.json"), legacyText: "")
        shot("empty")
    }

    /// The Music page in both looks and both lyric styles, in two themes, plus the Settings card.
    private static func captureLyricStyles(to directory: URL) {
        let player = NowPlayingController()
        let lyrics = LyricsService(nowPlaying: player)
        var track = NowPlayingInfo()
        track.title = "Harbour Lights"; track.artist = "Sample Artist"; track.album = "Low Tide"
        track.sourceName = "Music"; track.capabilities = [.playPause, .previous, .next, .seek]
        track.duration = 236; track.elapsed = 81; track.isPlaying = true
        // Original, synthetic cover art.
        track.artwork = NSImage(size: NSSize(width: 360, height: 360), flipped: false) { rect in
            NSGradient(colors: [.init(srgbRed: 0.1, green: 0.16, blue: 0.3, alpha: 1),
                                .init(srgbRed: 0.85, green: 0.45, blue: 0.4, alpha: 1)])?.draw(in: rect, angle: 70)
            NSColor(srgbRed: 1, green: 0.86, blue: 0.62, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: NSRect(x: 200, y: 190, width: 90, height: 90)).fill()
            return true
        }
        player.setPreviewInfo(track)
        let store = ThemeStore.shared, options = WidgetOptions.shared
        let saved = (store.family, options.musicLook)
        // Lyric motion holds still for these captures.
        store.setPreviewSystemReduceMotion(true)
        for family in [ThemeFamily.macspaces, .karma] {
            store.selectFamily(family)
            for look in MusicLook.allCases {
                options.musicLook = look
                do {
                    lyrics.setPreview(current: "We left the windows open", source: .lyrics)
                    render(MediaPlayerView(nowPlaying: player, largeArtwork: true, lyricsService: lyrics)
                        .frame(width: 572, height: 272)
                        .background(store.notch.surface)
                        .foregroundStyle(store.nookForeground)
                        .environment(\.colorScheme, .dark),
                        to: directory.appendingPathComponent("lyrics-\(family.rawValue)-\(look.rawValue).png"),
                        size: NSSize(width: 572, height: 272)) {
                            // The second line arrives while the page is showing, as in playback.
                            lyrics.setPreview(current: "Hold the evening light a little longer", source: .lyrics)
                        }
                }
            }
        }
        options.musicLook = saved.1
        render(MusicPlayerCard().padding(20).frame(width: 700).background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, .dark),
               to: directory.appendingPathComponent("music-player-settings.png"), size: NSSize(width: 700, height: 680))
        // Poster edge cases: a long headline with a long tail, a long lead-in, one word.
        store.selectFamily(.macspaces)
        for (index, line) in ["I don't get starstruck easily anymore these days",
                              "And when we were young we would run through the evening",
                              "Starstruck", "All we can do is"].enumerated() {
            lyrics.setPreview(current: line, source: .lyrics)
            render(MediaPlayerView(nowPlaying: player, largeArtwork: true, lyricsService: lyrics)
                .frame(width: 572, height: 272)
                .background(store.notch.surface)
                .foregroundStyle(store.nookForeground)
                .environment(\.colorScheme, .dark),
                to: directory.appendingPathComponent("lyrics-poster-edge-\(index).png"), size: NSSize(width: 572, height: 272))
        }
        // Each Poster composition on the same lines.
        for (index, composition) in PosterLyric.Composition.allCases.enumerated() {
            let lines = ["I don't get starstruck easily anymore these days", "Need I go any further on",
                         "And when we were young we would run through the evening", "All we can do is"]
            render(VStack(spacing: 10) {
                    ForEach(lines, id: \.self) { line in
                        PosterLyric(line: line, accent: store.notch.accent, ink: store.nookForeground,
                                    size: CGSize(width: 340, height: 130), composition: composition)
                            .frame(width: 340, height: 130)
                    }
                }
                .padding(16).background(store.notch.surface).environment(\.colorScheme, .dark),
                to: directory.appendingPathComponent("poster-composition-\(index).png"), size: NSSize(width: 372, height: CGFloat(lines.count) * 140 + 22))
        }
        // Every scene theme's effect at Nook size, grouped as in Settings.
        for collection in ThemeCollection.allCases where collection != .terminal {
            for family in collection.families {
                store.selectFamily(family)
                guard let motif = family.motif else { continue }
                render(ThemeMotifView(motif: motif, accent: store.notch.accent, ink: store.nookForeground, softensCenter: true)
                        .frame(width: 640, height: 280)
                        .background(store.notch.surface),
                       to: directory.appendingPathComponent("scene-\(collection.rawValue)-\(family.rawValue).png"), size: NSSize(width: 640, height: 280))
            }
        }
        store.selectFamily(saved.0)
        store.setPreviewSystemReduceMotion(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        print("Lyric captures passed: Poster (Standard) and Terminal lyrics in two themes, and the Settings card.")
    }

    /// Play On, the done tick, When done and the swipe's setting, on sample data: AudioOutputs'
    /// preview list, never the real devices. Files: `music-additions/*.png`.
    private static func captureMusicAdditions(to directory: URL) {
        let output = directory.appendingPathComponent("music-additions", isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let theme = ThemeStore.shared
        theme.selectFamily(.macspaces)
        let cover = NSImage(size: NSSize(width: 360, height: 360), flipped: false) { rect in
            NSGradient(colors: [.init(srgbRed: 0.12, green: 0.2, blue: 0.27, alpha: 1),
                                .init(srgbRed: 0.63, green: 0.49, blue: 0.39, alpha: 1)])?.draw(in: rect, angle: 55)
            return true
        }
        var track = NowPlayingInfo()
        track.title = "Evening light"; track.artist = "Sample Artist"; track.album = "After the rain"
        track.sourceName = "Music"; track.capabilities = [.playPause, .previous, .next, .seek]
        track.duration = 240; track.elapsed = 75; track.isPlaying = true; track.artwork = cover

        // One colour of a theme, opened from its dot, and the shared look on a Terminal theme.
        GhosttyLibrary.shared.load()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        render(ThemeColourEditor(item: .own(.macspaces), slot: .accent).frame(width: 156, height: 270),
               to: output.appendingPathComponent("theme-colour-editor.png"), size: NSSize(width: 156, height: 270))
        render(ThemeLookPanel(custom: false).padding(12).frame(width: 640, height: 110).background(ThemeStore.shared.settings.tile),
               to: output.appendingPathComponent("theme-look-panel.png"), size: NSSize(width: 640, height: 110))
        ThemeStore.shared.changeLook(custom: false) { $0.seeThrough = 0.4; $0.fade = true }
        render(ThemeLookPanel(custom: false).padding(12).frame(width: 640, height: 110).background(ThemeStore.shared.settings.tile),
               to: output.appendingPathComponent("theme-look-panel-on.png"), size: NSSize(width: 640, height: 110))
        ThemeStore.shared.changeLook(custom: false) { $0.seeThrough = 0; $0.fade = false }
        // The Vinyl look's colour links in Settings.
        WidgetOptions.shared.musicLook = .terminal
        WidgetOptions.shared.vinylLinks = [VinylPart.play.rawValue: VinylInk.green.rawValue]
        render(MusicPlayerCard().padding(12).frame(width: 700, height: 820).background(ThemeStore.shared.settings.surface),
               to: output.appendingPathComponent("vinyl-colours.png"), size: NSSize(width: 700, height: 820))
        WidgetOptions.shared.vinylLinks = [:]
        WidgetOptions.shared.musicLook = .standard
        // The Stats name bar with a long name, and with no second part.
        for (name, line) in [("stats-caption-long", MusicStatsCaption.Line(rank: 35, title: "A Very Long Sample Song Title (Extended Club Version)", detail: "Sample Artist, Another Artist")),
                             ("stats-caption-artist", MusicStatsCaption.Line(rank: 12, title: "Sample Artist", detail: nil))] {
            MusicStatsCaption.shared.line = line
            render(MusicStatsCaptionBar().frame(width: 600, height: 40).background(ThemeStore.shared.notch.surface),
                   to: output.appendingPathComponent("\(name).png"), size: NSSize(width: 600, height: 40))
        }
        MusicStatsCaption.shared.line = nil
        // The Music page in each look, with outputs and with only one (no button).
        let samples: [(String, AudioOutputSymbol.Transport)] = [("MacBook Pro Speakers", .builtIn), ("AirPods Pro", .bluetooth),
                                                                ("Studio Display", .display), ("Living Room", .airPlay)]
        let outputs = samples.enumerated().map { index, sample in
            AudioOutput(id: UInt32(index + 1), name: sample.0,
                        symbol: AudioOutputSymbol.symbol(name: sample.0, transport: sample.1))
        }
        let audio = AudioOutputs.shared
        let player = NowPlayingController()
        player.setPreviewInfo(track)
        let lyrics = LyricsService(nowPlaying: player)
        lyrics.setPreview(current: "A little light across the water", source: .lyrics)
        let options = WidgetOptions.shared
        let savedLook = options.musicLook
        for (name, look) in [("standard", MusicLook.standard), ("terminal", MusicLook.terminal)] {
            options.musicLook = look
            audio.setPreview(outputs, current: 2)
            renderMusicLayout(player, lyrics: lyrics, name: "music-additions/music-\(name)", directory: directory)
            audio.setPreview(Array(outputs.prefix(1)), current: 1)
            renderMusicLayout(player, lyrics: lyrics, name: "music-additions/music-\(name)-one-output", directory: directory)
        }
        options.musicLook = savedLook

        // Stats' full wall, at the Music page's size.
        audio.setPreview(outputs, current: 2)
        let pageSize = NSSize(width: 580, height: 300)
        let sampleSongs = (1...50).map { SpotifyLibrary.Song(title: "Song \($0)", artists: "Artist \($0)", album: "Album", image: nil, link: nil) }
        var sampleTop = SpotifyLibrary.Top(fetched: Date())
        for range in SpotifyLibrary.Range.allCases { sampleTop.songs[range.rawValue] = sampleSongs }
        SpotifyLibrary.shared.setPreview(account: "sample", top: sampleTop, backups: [])
        let statsSize = NSSize(width: pageSize.width, height: pageSize.height + MusicStatsCaptionBar.panelGrowth)
        render(MusicStatsView().frame(width: statsSize.width, height: statsSize.height)
            .background(theme.notch.surface).foregroundStyle(theme.nookForeground).environment(\.colorScheme, .dark),
            to: output.appendingPathComponent("stats-wall.png"), size: statsSize)
        render(MusicBackupsView().frame(width: pageSize.width, height: pageSize.height)
            .background(theme.notch.surface).foregroundStyle(theme.nookForeground).environment(\.colorScheme, .dark),
            to: output.appendingPathComponent("backups.png"), size: pageSize)

        render(NookEmptyHome(settings: NookSettings.shared).frame(width: 580, height: 126).padding(20)
            .background(theme.notch.surface).foregroundStyle(theme.nookForeground).environment(\.colorScheme, .dark),
            to: output.appendingPathComponent("home-empty.png"), size: NSSize(width: 620, height: 166))

        // The done tick, in both closed looks.
        NookSettings.shared.showTimerLiveActivity = true
        NookSettings.shared.showMusicLiveActivity = true
        let first = AppServices.shared.timerService, second = AppServices.shared.extraTimers[0]
        first.name = "Tea"
        AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())
        let notch = NotchGeometry.Reading(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5)
        let strip = NSSize(width: 560, height: 64)
        do {
            let name = "clear"
            let geometry = NotchGeometry.resolve(notch, notchlessHint: true)
            let model = shapeModel(geometry)
            model.screenFrame = CGRect(origin: .zero, size: strip)
            let stage = ZStack(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.78, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.86, blue: 0.80)],
                               startPoint: .top, endPoint: .bottom)
                NotchContainerView(viewModel: model)
                UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8).fill(Color.black)
                    .frame(width: geometry.width, height: geometry.height)
            }
            .frame(width: strip.width, height: strip.height)
            first.setPreview(remaining: 0, total: 0)
            first.setPreviewFinished(true)
            AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())
            render(stage, to: output.appendingPathComponent("done-\(name).png"), size: strip)
            second.setPreview(remaining: 754, total: 1500)
            render(stage, to: output.appendingPathComponent("done-\(name)-beside-running.png"), size: strip)
            second.setPreview(remaining: 0, total: 0)
            AppServices.shared.nowPlaying.setPreviewInfo(track)
            render(stage, to: output.appendingPathComponent("done-\(name)-beside-song.png"), size: strip)
            first.setPreviewFinished(false)
        }
        AppServices.shared.nowPlaying.setPreviewInfo(NowPlayingInfo())

        // Timer cards with their When done menus: one running set to pause music, one stopped.
                        first.setPreview(remaining: 754, total: 1500)
        first.whenDone = .pauseMusic
        render(TimersAppView()
            .frame(width: 580, height: 272)
            .background(theme.notch.surface)
            .foregroundStyle(theme.nookForeground)
            .environment(\.colorScheme, .dark),
            to: output.appendingPathComponent("timer-cards.png"), size: NSSize(width: 580, height: 272))
        first.whenDone = .nothing
        first.setPreview(remaining: 0, total: 0)

        render(OpenCloseCard().padding(20).frame(width: 700).background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, .dark),
               to: output.appendingPathComponent("open-close-card.png"), size: NSSize(width: 700, height: 300))
        print("Music additions captures written")
    }

    private static func captureMusicLayout(to directory: URL) {
        let player = NowPlayingController()
        let lyrics = LyricsService(nowPlaying: player)
        var track = NowPlayingInfo()
        track.title = "Evening light"
        track.artist = "Sample Artist"
        track.album = "After the rain"
        track.sourceName = "Music"
        track.capabilities = [.playPause, .previous, .next, .seek]
        track.duration = 240
        track.elapsed = 75
        track.isPlaying = true
        // Original, synthetic cover art for native layout captures.
        track.artwork = NSImage(size: NSSize(width: 360, height: 360), flipped: false) { rect in
            NSGradient(colors: [.init(srgbRed: 0.12, green: 0.2, blue: 0.27, alpha: 1),
                                .init(srgbRed: 0.63, green: 0.49, blue: 0.39, alpha: 1)])?.draw(in: rect, angle: 55)
            NSColor(srgbRed: 0.94, green: 0.82, blue: 0.65, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 120, y: 120, width: 120, height: 120)).fill()
            return true
        }
        for family in [ThemeFamily.macspaces, .gruvbox, .everforest] {
            ThemeStore.shared.selectFamily(family)
            player.setPreviewInfo(track)
            lyrics.setPreview(current: "A little light across the water", source: .lyrics)
            renderMusicLayout(player, lyrics: lyrics, name: "music-layout-" + family.rawValue, directory: directory)
        }
        ThemeStore.shared.selectFamily(.macspaces)
        track.title = "A long track title that should wrap without moving the playback controls"
        player.setPreviewInfo(track)
        lyrics.setPreview(current: "A longer lyric that needs more than one line to remain comfortably readable", source: .lyrics)
        renderMusicLayout(player, lyrics: lyrics, name: "music-layout-long", directory: directory)
        // Release details sit small beside the name; a song without lyrics centres its title.
        track.title = "There Is a Light That Never Goes Out - 2017 Master"
        track.album = "Hidden in Pieces: Live at the Royal Albert Hall"
        player.setPreviewInfo(track)
        lyrics.setPreview(current: "Take me out tonight", source: .lyrics)
        renderMusicLayout(player, lyrics: lyrics, name: "music-layout-details", directory: directory)
        track.title = "Wonderwall - Remastered"
        player.setPreviewInfo(track)
        lyrics.setPreview(current: "", source: .lyrics)
        renderMusicLayout(player, lyrics: lyrics, name: "music-layout-no-lyrics", directory: directory)
        track.title = "Live stream"; track.duration = 0; track.capabilities.remove(.seek)
        player.setPreviewInfo(track)
        lyrics.setPreview(current: "", source: .lyrics)
        renderMusicLayout(player, lyrics: lyrics, name: "music-layout-live", directory: directory)
        player.setPreviewInfo(NowPlayingInfo())
        renderMusicLayout(player, lyrics: lyrics, name: "music-layout-empty", directory: directory)
        print("Standalone Music layout captures passed: three themes, long metadata/lyrics, live stream and empty playback.")
    }

    private static func renderMusicLayout(_ player: NowPlayingController, lyrics: LyricsService,
                                          name: String, directory: URL) {
        render(MediaPlayerView(nowPlaying: player, largeArtwork: true, lyricsService: lyrics)
            .frame(width: 532, height: 272)
            .background(ThemeStore.shared.notch.surface)
            .foregroundStyle(ThemeStore.shared.nookForeground)
            .environment(\.colorScheme, .dark),
            to: directory.appendingPathComponent(name + ".png"), size: NSSize(width: 532, height: 272))
    }

    private static func renderMusic(_ player: NowPlayingController, name: String, directory: URL) {
        let view = MediaPlayerView(nowPlaying: player, largeArtwork: true)
            .frame(width: 532, height: 272)
            .background(ThemeStore.shared.notch.surface)
            .foregroundStyle(ThemeStore.shared.nookForeground)
            .environment(\.colorScheme, .dark)
        render(view, to: directory.appendingPathComponent(name + ".png"), size: NSSize(width: 532, height: 272))
    }
    private static func tile<V: View>(_ title: String, @ViewBuilder content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold))
            content().frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(12).frame(width: 240, height: 240)
            .background(ThemeStore.shared.notch.control, in: RoundedRectangle(cornerRadius: 16))
    }
    /// A synthetic picture: wide like a screenshot (a window on a desktop) or square like a photo.
    private static func writeQAPicture(_ url: URL, wide: Bool, hue: CGFloat) {
        let size = wide ? NSSize(width: 1440, height: 900) : NSSize(width: 900, height: 900)
        let picture = NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(hue: (0.55 + hue).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: 0.85, alpha: 1),
                                NSColor(hue: (0.75 + hue).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.45, alpha: 1)])?.draw(in: rect, angle: -50)
            if wide {
                NSColor(white: 0.97, alpha: 1).setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: 220, dy: 150), xRadius: 24, yRadius: 24).fill()
                NSColor(white: 0.85, alpha: 1).setFill()
                for row in 0..<6 { NSBezierPath(roundedRect: NSRect(x: 290, y: 600 - row * 70, width: 600 - row * 50, height: 26), xRadius: 8, yRadius: 8).fill() }
            } else {
                NSColor(white: 1, alpha: 0.85).setFill()
                NSBezierPath(ovalIn: NSRect(x: 300, y: 300, width: 300, height: 300)).fill()
            }
            return true
        }
        if let tiff = picture.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }

    private static func writeQAPDF(_ url: URL) {
        var box = CGRect(x: 0, y: 0, width: 420, height: 595)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
        context.beginPDFPage(nil)
        context.setFillColor(NSColor(srgbRed: 0.18, green: 0.32, blue: 0.6, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 470, width: 420, height: 125))
        context.setFillColor(NSColor(white: 0.8, alpha: 1).cgColor)
        for row in 0..<8 { context.fill(CGRect(x: 40, y: 400 - row * 40, width: 340 - row * 20, height: 14)) }
        context.endPDFPage(); context.closePDF()
    }

    /// `cacheDisplay` draws every view into one bitmap, so SwiftTerm's `context.clear` of
    /// its dirty rect (it relies on its own layer's transparency) punched a transparent
    /// hole through whatever was drawn beneath, which viewers show as white. The window
    /// server composites each layer instead, so draw the terminals on their own and lay
    /// them over the rest, at the opacity they're shown with.
    private static func cacheDisplay(_ host: NSView, to bitmap: NSBitmapImageRep) {
        func terminals(in view: NSView) -> [TerminalView] {
            view.subviews.flatMap { ($0 as? TerminalView).map { [$0] } ?? terminals(in: $0) }
        }
        let shown = terminals(in: host).filter { !$0.isHidden }
        shown.forEach { $0.isHidden = true }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        shown.forEach { $0.isHidden = false }
        guard !shown.isEmpty, let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        for terminal in shown where !terminal.isHiddenOrHasHiddenAncestor {
            var opacity: CGFloat = 1
            var view: NSView? = terminal
            while let current = view, current !== host.superview {
                opacity *= current.alphaValue * CGFloat(current.layer?.opacity ?? 1)
                view = current.superview
            }
            guard opacity > 0.01, let rep = terminal.bitmapImageRepForCachingDisplay(in: terminal.bounds) else { continue }
            terminal.cacheDisplay(in: terminal.bounds, to: rep)
            // Window coordinates: the host is the window's content view at its origin.
            rep.draw(in: terminal.convert(terminal.bounds, to: nil), from: .zero, operation: .sourceOver,
                     fraction: opacity, respectFlipped: true, hints: nil)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The Terminal page on the theme's surface, following theme changes while it shows.
    private struct TerminalPageCapture: View {
        let shell: QuickShell
        @ObservedObject private var theme = ThemeStore.shared
        var body: some View {
            // The page's width in the open Nook (620 pt, less 7 pt each side).
            TerminalPage(shell: shell).frame(width: 606, height: 300).padding(.top, 10)
                .background(theme.notch.surface).foregroundStyle(theme.nookForeground)
                .environment(\.colorScheme, .dark)
        }
    }

    private static func render<V: View>(_ view: V, to url: URL, size: NSSize = NSSize(width: 1134, height: 276),
                                        whileShowing change: (() -> Void)? = nil) {
        let host = NSHostingView(rootView: view)
        // Match NotchWindow's fixed-size host. On macOS 27.2 a root hosting view can
        // resize the capture window in a loop as the Nook switches pages.
        host.sizingOptions = []
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let container = NSView(frame: host.frame)
        container.addSubview(host)
        window.contentView = container
        window.appearance = NSAppearance(named: .darkAqua)
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        if let change {
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            change()
        }
        // Let entrance animations (the Nook's tile drop) settle before capture.
        RunLoop.main.run(until: Date().addingTimeInterval(0.9))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let bitmap = qaBitmap(for: host)
        cacheDisplay(host, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }

    /// The view's bitmap at the screen's scale, or at `MACSPACES_RENDER_SCALE` (2 for the site's
    /// stills, also on a runner without a Retina screen).
    static func qaBitmap(for host: NSView) -> NSBitmapImageRep {
        guard let scale = Double(ProcessInfo.processInfo.environment["MACSPACES_RENDER_SCALE"] ?? ""), scale > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((host.bounds.width * scale).rounded()),
                                            pixelsHigh: Int((host.bounds.height * scale).rounded()), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return host.bitmapImageRepForCachingDisplay(in: host.bounds)! }
        bitmap.size = host.bounds.size
        return bitmap
    }
}
#endif
