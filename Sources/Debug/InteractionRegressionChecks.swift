#if DEBUG
import AppKit

@MainActor
enum InteractionRegressionChecks {
    static func run() {
        // Only the shell's own prompt feeds the command history (modes as read from real zsh and bash).
        let lineEditor: tcflag_t = 0, hiddenLine = tcflag_t(ICANON), plainLine = tcflag_t(ECHO) | tcflag_t(ICANON)
        precondition(QuickShell.isCommandInput(foreground: 10, shell: 10, localModes: lineEditor), "A prompt has echo off and is still a command")
        precondition(QuickShell.isCommandInput(foreground: 10, shell: 10, localModes: plainLine), "A shell without a line editor")
        precondition(!QuickShell.isCommandInput(foreground: 10, shell: 10, localModes: hiddenLine), "The shell's read -s is hidden input")
        for modes in [lineEditor, hiddenLine, plainLine] {
            precondition(!QuickShell.isCommandInput(foreground: 11, shell: 10, localModes: modes), "sudo, ssh or any running program")
        }
        precondition(!QuickShell.isCommandInput(foreground: -1, shell: 10, localModes: plainLine), "Unknown counts as not a command")
        // A saved place in this Mac's zone is the current place on the Map; others aren't.
        let here = TimeZone.current.identifier
        precondition(WidgetOptions.isCurrent(WidgetOptions.local) && WidgetOptions.isCurrent(here)
                     && WidgetOptions.isCurrent(WidgetOptions.namedPlace(zone: here, name: "Home", latitude: 0, longitude: 0)),
                     "A saved place in this time zone is the current place")
        let elsewhere = here == "Asia/Tokyo" ? "Europe/London" : "Asia/Tokyo"
        precondition(!WidgetOptions.isCurrent(elsewhere), "Other zones aren't the current place")
        let suite = "dev.opensource.MacSpaces.StartupCheck." + UUID().uuidString
        let isolated = UserDefaults(suiteName: suite)!
        defer { isolated.removePersistentDomain(forName: suite) }
        precondition(WidgetOptions.TemperatureUnit.preferred(in: Locale(identifier: "en_US")) == .fahrenheit)
        precondition(WidgetOptions.TemperatureUnit.preferred(in: Locale(identifier: "en_GB")) == .celsius)
        let systemUnit = WidgetOptions.TemperatureUnit.preferred()
        isolated.set(systemUnit == .celsius ? "fahrenheit" : "celsius", forKey: WidgetOptions.Keys.unit)
        precondition(WidgetOptions(defaults: isolated).temperatureUnit == systemUnit,
                     "Weather follows the system instead of a retired app preference")
        let fresh = NookSettings(defaults: isolated)
        precondition(fresh.showDockPin && fresh.showDockClose, "Existing installs keep both controls by default")
        precondition(fresh.dockPages.last == .nook && fresh.dockPages.filter { $0 == .nook }.count == 1, "Home is always one app page")
        precondition(NotchTab.defaultDock.last == .wisp, "A new dock ends with Extras: Mirror, then Tsukumo")
        // Every dock page is in exactly one group, and a page added goes beside its group.
        precondition(NotchTab.groups.flatMap(\.pages).sorted { $0.rawValue < $1.rawValue } == NotchTab.appPages.sorted { $0.rawValue < $1.rawValue },
                     "Every dock page is in one group")
        precondition(NookSettings.adding(.weather, to: [.music, .calendar, .tray]) == [.music, .calendar, .weather, .tray], "Weather goes after Calendar")
        precondition(NookSettings.adding(.calendar, to: [.music, .weather, .tray]) == [.music, .calendar, .weather, .tray], "Calendar goes before Weather")
        precondition(NookSettings.adding(.timers, to: [.music, .notes, .tray]) == [.music, .notes, .timers, .tray], "Timers goes after Notes")
        precondition(NookSettings.adding(.notes, to: [.music, .timers, .tray]) == [.music, .notes, .timers, .tray], "Notes goes before Timers")
        precondition(NookSettings.adding(.wisp, to: [.music, .tray]) == [.music, .tray, .wisp], "A page without its group goes at the end")
        fresh.showDockPin = false; fresh.showDockClose = false
        let dockReload = NookSettings(defaults: isolated)
        precondition(!dockReload.showDockPin && !dockReload.showDockClose, "Settings-only dock preference persists")
        fresh.widgets = []; fresh.flushPersistence()
        let existing = NookSettings(defaults: isolated)
        precondition(existing.widgets.isEmpty, "Do not overwrite an existing empty layout")
        precondition(existing.dockApps == fresh.dockApps, "The migrated dock persists")
        existing.setDockApp(.clock, shown: false)
        precondition(!NookSettings(defaults: isolated).dockApps.contains(.clock), "A removed offered page stays removed")
        existing.resetToDefaults()
        precondition(existing.widgets == NookSettings.starterWidgets)
        precondition(existing.showDockPin && existing.showDockClose, "Reset restores visible Pin and Close")
        isolated.set(["notes", "music"], forKey: "dockApps")
        isolated.removeObject(forKey: NookSettings.Keys.communicationPagesAdded)
        let customized = NookSettings(defaults: isolated)
        precondition(customized.dockApps == [.notes, .music], "Migration keeps the user's app order")
        // Meetings is gone: a saved dock that had it keeps everything else, in order.
        isolated.set(["music", "meetings", "weather"], forKey: "dockApps")
        precondition(NookSettings(defaults: isolated).dockApps == [.music, .weather], "A saved Meetings page is dropped")
        // Studio and Dictation are gone (Siren has them): a saved dock drops them and keeps the rest in order.
        isolated.set(["music", "dictation", "weather", "prompter", "tray"], forKey: "dockApps")
        precondition(NookSettings(defaults: isolated).dockApps == [.music, .weather, .tray], "Studio and Dictation leave a saved dock")
        isolated.set(["music", "weather", "tray"], forKey: "dockApps")
        precondition(NookSettings(defaults: isolated).dockApps == [.music, .weather, .tray], "A dock with neither keeps everything")
        // The Clipboard page is Folio's Clipboard place. A dock with it gets Folio there (Folio
        // opening on Clipboard) and keeps the history coming; with Folio too, Folio stays put.
        func clipboardMigration(_ dock: [String]) -> NookSettings {
            isolated.set(dock, forKey: "dockApps")
            isolated.removeObject(forKey: "folio.clipboardHistory"); isolated.removeObject(forKey: "folio.opensOnClipboard")
            return NookSettings(defaults: isolated)
        }
        let clipboardOnly = clipboardMigration(["music", "clipboard", "weather"])
        precondition(clipboardOnly.dockApps == [.music, .tray, .weather] && clipboardOnly.folioOpensOnClipboard
                     && clipboardOnly.folioClipboardHistory, "Clipboard becomes Folio on its Clipboard place")
        let migratedOnce = NookSettings(defaults: isolated)
        precondition(migratedOnce.dockApps == [.music, .tray, .weather] && migratedOnce.folioOpensOnClipboard, "The Clipboard migration is kept")
        let clipboardAndFolio = clipboardMigration(["clipboard", "music", "tray"])
        precondition(clipboardAndFolio.dockApps == [.music, .tray] && !clipboardAndFolio.folioOpensOnClipboard
                     && clipboardAndFolio.folioClipboardHistory, "Folio keeps its place and its All Items")
        let noClipboard = clipboardMigration(["music", "tray"])
        precondition(noClipboard.dockApps == [.music, .tray] && !noClipboard.folioOpensOnClipboard
                     && !noClipboard.folioClipboardHistory, "A dock without Clipboard gets nothing")
        precondition(fresh.folioClipboardHistory && !fresh.folioOpensOnClipboard && !NotchTab.defaultDock.contains(.clipboard),
                     "A new install keeps the history, as its starting Clipboard page did")
        // Home with the Clipboard widget keeps it; its page is Folio's Clipboard place.
        let clipHome = Data(#"{"id":"\#(UUID().uuidString)","name":"Clips","widgets":["clipboard","clock"]}"#.utf8)
        precondition(try! JSONDecoder().decode(NookProfile.self, from: clipHome).widgets == [.clipboard, .clock], "Home keeps its Clipboard widget")
        precondition(NookWidgetKind.clipboard.page == .tray && NotchViewModel.resolve(.clipboard) == .tray
                     && NotchViewModel.pendingFolioPlace == .clipboard, "Clipboard opens Folio on its Clipboard place")
        NotchViewModel.pendingFolioPlace = nil
        // File Tools is Folio's Tools place: asking for it picks the tool and moves an open page there.
        let toolsRequest = FileToolsModel.shared.request
        let resize = FileConverter.Action(id: "preset.resize", title: "Resize or crop", symbol: "crop")
        FileToolsModel.shared.show(urls: [URL(fileURLWithPath: "/tmp/photo.png")], action: resize)
        precondition(FileToolsModel.shared.request != toolsRequest && FileToolsModel.shared.selected?.id == resize.id
                     && FolioPlace.tools.key == "tools" && !FolioPlace.tools.showsFiles, "File Tools opens on Folio's Tools place with its tool")
        FileToolsModel.shared.show(urls: [])
        // Messages was removed in 3.21: a saved dock that lists it simply drops it.
        isolated.set(["music", "messages", "tray"], forKey: "dockApps")
        precondition(NookSettings(defaults: isolated).dockApps == [.music, .tray], "A retired page drops out of the saved dock")
        // ASCII album art: full brightness fills every braille dot and the densest characters; dark stays blank.
        precondition(AsciiArt.convert([Float](repeating: 1, count: 8), style: .braille, columns: 1, rows: 1, tick: 0).first?.dots == 0xFF)
        precondition(AsciiArt.convert([Float](repeating: 1, count: 8), style: .classic, columns: 1, rows: 1, tick: 0).first?.character == "@")
        precondition(AsciiArt.convert([Float](repeating: 0, count: 32), style: .braille, columns: 2, rows: 2, tick: 0).allSatisfy(\.isBlank))
        // 8-bit and 16-bit: dark fills no pixel blocks, full brightness is every block's brightest shade.
        precondition(AsciiArt.convert([Float](repeating: 0, count: 32), style: .eightBit, columns: 2, rows: 2, tick: 0).allSatisfy(\.isBlank))
        precondition(AsciiArt.convert([Float](repeating: 0, count: 32), style: .sixteenBit, columns: 2, rows: 2, tick: 0).allSatisfy(\.isBlank))
        precondition(AsciiArt.convert([Float](repeating: 1, count: 8), style: .eightBit, columns: 1, rows: 1, tick: 0).first?.pixels == 3)
        precondition(AsciiArt.convert([Float](repeating: 1, count: 8), style: .sixteenBit, columns: 1, rows: 1, tick: 0).first?.pixels == 0xFFFF)
        precondition(AsciiArt.contrast(0.03) == 0 && AsciiArt.contrast(1) == 1 && AsciiArt.beat(position: 0, tempo: 120) == 1)
        // Spotify backups: quoting, formula-safe fields and file names.
        precondition(SpotifyCSV.line(["A, B", "say \"hi\"", "=1+1", "plain"]) == "\"A, B\",\"say \"\"hi\"\"\",'=1+1,plain",
                     "CSV fields are quoted and never run as formulas")
        precondition(SpotifyCSV.fileName("AC/DC: live.") == "AC-DC- live" && SpotifyCSV.fileName(" .. ") == "Untitled", "Playlist file names are safe")
        let ranked = SpotifyLibrary.artists(fromSongs: [
            ["artists": [["name": "Fog Lake"]]], ["artists": [["name": "Blue"], ["name": "Fog Lake"]]], ["artists": [["name": "Blue"]]],
        ])
        precondition(ranked.map(\.name) == ["Fog Lake", "Blue"] && ranked[0].link?.absoluteString == "https://open.spotify.com/search/Fog%20Lake",
                     "Top artists rank from top songs when Spotify sends none")
        // Clicking a Stats tile plays it: a song, an artist (its own page, from the songs'
        // credits), or, for an artist known only by name, its best song.
        let song = URL(string: "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC")!
        let artist = URL(string: "https://open.spotify.com/intl-de/artist/0OdUWJ0sBjDrqHygGUXeCF")!
        precondition(SpotifyLibrary.playURI(for: song) == "spotify:track:4uLU6hMCjMI75M1A2tKUQC"
                     && SpotifyLibrary.playURI(for: artist) == "spotify:artist:0OdUWJ0sBjDrqHygGUXeCF"
                     && SpotifyLibrary.playURI(for: URL(string: "https://open.spotify.com/search/Fog%20Lake")!) == nil
                     && SpotifyLibrary.playURI(for: URL(string: "https://open.spotify.com/track/a%22b")!) == nil,
                     "Songs and artists play by their URI; searches and odd IDs don't")
        let credited = SpotifyLibrary.artists(fromSongs: [
            ["artists": [["name": "Blue", "external_urls": ["spotify": artist.absoluteString]], ["name": "Fog Lake"]],
             "external_urls": ["spotify": song.absoluteString]],
        ])
        func plays(_ name: String) -> URL? { credited.first { $0.name == name }?.playLink }
        precondition(credited.count == 2 && plays("Blue") == artist && plays("Fog Lake") == song
                     && ranked[0].playLink == ranked[0].link,
                     "A ranked artist plays itself, or its best song when it has no page")
        // A song keeps its cover and sound around the camera; a timer sits outside the cover.
        precondition(ClearBubbles([.music]) == ClearBubbles([.music]) && ClearBubbles([.music]).left == [.activity(.music)]
                     && ClearBubbles([.music]).right == [.sound], "A song alone is cover and sound")
        let withTimer = ClearBubbles([.timer, .music])
        precondition(withTimer.left == [.activity(.timer), .activity(.music)] && withTimer.right == [.sound],
                     "A timer beside a song keeps the song's sound")
        precondition(ClearBubbles([.timer, .keepAwake]).left == [.activity(.timer)]
                     && ClearBubbles([.timer, .keepAwake]).right == [.activity(.keepAwake)], "Without a song, one each side")
        // Timers alone split around the camera, the first left; beside a song two sit outside its
        // cover and the rest outside its sound.
        precondition(ClearBubbles([.timer]).right.isEmpty && ClearBubbles([.timer], timers: 2).right == [.activity(.timer)]
                     && ClearBubbles([.timer, .keepAwake], timers: 3).right == [.activity(.keepAwake)]
                     && ClearBubbles([.timer, .music], timers: 2) == withTimer, "Only timers on their own take both sides")
        precondition(ClearBubbles([.timer, .music], timers: 3, rightTimers: 1).right == [.sound, .activity(.timer)]
                     && ClearBubbles([.timer, .music], timers: 3, rightTimers: 1).left == withTimer.left
                     && ClearBubbles([.keepAwake, .music], rightTimers: 1).right == [.sound], "Timers past two sit outside the song's sound")
        // Shuffle never lands on the theme in use while there's another, and stays put on a list of one.
        var dice = SystemRandomNumberGenerator()
        precondition((0..<40).allSatisfy { _ in ThemeShuffle.pick(["a", "b", "c"], current: "b", using: &dice) != "b" }
                     && ThemeShuffle.pick(["a"], current: "a", using: &dice) == "a" && ThemeShuffle.pick([], current: nil, using: &dice) == nil
                     && !ThemeShuffle.isOn, "Shuffle is off until chosen and picks another theme")
        let around = TimerRow.alternate([1, 2, 3, 4, 5])
        precondition(around.left == [1, 3, 5] && around.right == [2, 4] && TimerRow.alternate([1]).right.isEmpty, "Timers alternate left then right")
        precondition(TimerRow.split(running: 5, done: 0, limit: TimerRow.besideSong) == (2, 3)
                     && TimerRow.split(running: 5, done: 0) == (4, 1), "Four timers then a count")
        // Wisp is offered again but never added on its own: a new dock leaves it out, and adding it stays.
        precondition(NotchTab.appPages.contains(.wisp) && NotchTab.defaultDock.contains(.wisp), "Wisp is in the starter dock")
        isolated.set(["music", "tray"], forKey: "dockApps")
        NookSettings(defaults: isolated).setDockApp(.wisp, shown: true)
        precondition(NookSettings(defaults: isolated).dockApps == [.music, .tray, .wisp], "Wisp added to the dock stays")
        // The agent bubble shows while agents work only when chosen (before 3.30 it never did).
        isolated.removeObject(forKey: "agentActivity.peekWhileWorking")
        precondition(!AgentActivityMonitor(defaults: isolated).peekWhileWorking, "The bubble while working is off unless chosen")
        isolated.set(true, forKey: "agentActivity.peekWhileWorking")
        precondition(AgentActivityMonitor(defaults: isolated).peekWhileWorking, "A chosen bubble while working is kept")
        // Every widget can be added from the Add Widgets sheet, in a named group.
        precondition(Set(NookWidgetKind.libraryGroups.flatMap(\.1)) == Set(NookWidgetKind.allCases)
                     && !NookWidgetKind.libraryGroups.contains { $0.0 == "More" }, "A widget is missing from the Add Widgets groups")
        // Repeated widgets from hand-edited or corrupted profiles must not crash layout.
        precondition([NookWidgetKind.weather, .weather, .clock].fittedNookWidths(availableWidth: 600).count == 2)
        let repeated = #"{"id":"00000000-0000-0000-0000-000000000001","name":"Repeated","widgets":["weather","weather","clock","weather"]}"#
        let decoded = try! JSONDecoder().decode(NookProfile.self, from: Data(repeated.utf8))
        precondition(decoded.widgets == [.weather, .clock])
        for widgets: [NookWidgetKind] in [[.media], [.weather, .clock], [.media, .weather, .clock], [.media, .weather, .clock, .notes]] {
            for width: CGFloat in [420, 585, 740, 1100] {
                let columns = widgets.nookLayoutItems()
                let fitted = widgets.fittedNookWidths(availableWidth: width)
                let actual = columns.reduce(CGFloat.zero) { $0 + (fitted[$1.kinds[0]] ?? 0) } + CGFloat(columns.count - 1) * 10
                let natural = columns.reduce(CGFloat.zero) { $0 + $1.width } + CGFloat(columns.count - 1) * 10
                precondition(abs(actual - max(width, natural)) < 0.01)
                for column in columns where column.isStack { precondition(fitted[column.kinds[0]] == fitted[column.kinds[1]]) }
            }
        }
        // Profiles saved with the retired per-widget styles still open.
        let styled = Data(#"{"id":"\#(UUID().uuidString)","name":"Old","widgets":["clock"],"widgetStyles":{"clock":"orbit"}}"#.utf8)
        precondition(try! JSONDecoder().decode(NookProfile.self, from: styled).widgets == [.clock])
        let camera = NotchGeometry(width: 185, height: 32, isHardwareNotch: true)
        let regular = NotchViewModel.fittedSize(widgets: [.media, .timer, .clock, .mirror],
            tab: .nook, geometry: camera, availableWidth: 1440)
        // So does a profile with the retired Messages widget, without changing Home's size.
        let retired = Data(#"{"id":"\#(UUID().uuidString)","name":"Old","widgets":["media","notifications","timer","clock","mirror"]}"#.utf8)
        let withoutMessages = try! JSONDecoder().decode(NookProfile.self, from: retired).widgets
        precondition(withoutMessages == [.media, .timer, .clock, .mirror], "A retired widget drops out of a saved profile")
        precondition(NotchViewModel.fittedSize(widgets: withoutMessages, tab: .nook, geometry: camera, availableWidth: 1440) == regular)
        for widgets: [NookWidgetKind] in [[.media], [.media, .timer, .weather], [.media, .weather, .clock, .notes]] {
            for available: CGFloat in [500, 1440] {
                let reference = NotchViewModel.fittedSize(widgets: widgets, tab: .weather, geometry: camera, availableWidth: available)
                for page in NotchTab.appPages {
                    let size = NotchViewModel.fittedSize(widgets: widgets, tab: page, geometry: camera, availableWidth: available)
                    precondition(size == reference, "Every app page shares Weather's geometry, independently of Home")
                }
            }
        }
        // Every widget has one fitted size; saved legacy sizes are ignored.
        precondition(NookWidgetKind.media.defaultSize == .large && NookWidgetKind.clock.defaultSize == .small)
        let fixedColumns = [NookWidgetKind.media, .clock, .timer].nookLayoutItems()
        precondition(fixedColumns.count == 2 && fixedColumns[1].isStack, "Clock and timer retain their compact stack")
        let future = #"{"id":"00000000-0000-0000-0000-000000000002","name":"Future","widgets":["media"],"widgetSizes":{"media":"huge"}}"#
        precondition(try! JSONDecoder().decode(NookProfile.self, from: Data(future.utf8)).widgets == [.media],
                     "An unknown size must not discard the profile")
        // Saved profiles that can't be read survive a quit; the person's own change replaces them.
        let unreadableSuite = "dev.opensource.MacSpaces.StartupCheck." + UUID().uuidString
        let unreadableDefaults = UserDefaults(suiteName: unreadableSuite)!
        defer { unreadableDefaults.removePersistentDomain(forName: unreadableSuite) }
        let garbled = Data("not profiles".utf8)
        unreadableDefaults.set(garbled, forKey: "nookProfilesV2")
        let unreadable = NookSettings(defaults: unreadableDefaults)
        unreadable.flushPersistence()
        precondition(unreadableDefaults.data(forKey: "nookProfilesV2") == garbled, "Quitting keeps unreadable profiles")
        unreadable.widgets = [.clock]
        unreadable.flushPersistence()
        precondition(unreadableDefaults.data(forKey: "nookProfilesV2") != garbled, "A real change saves over them")
        // Lyric matching, LRC parsing and timing: Scripts/check-lyrics.sh.
        // Converter wheel: window coordinates have their origin at the bottom left.
        let wheel = ConverterWheel.shared
        wheel.preview([URL(fileURLWithPath: "/tmp/sample.png")], tools: false, hovered: nil)
        let middle = ConverterWheel.diameter / 2, reach = (ConverterWheel.innerRadius + ConverterWheel.outerRadius) / 2
        if wheel.actions.count >= 4 {
            precondition(wheel.segment(at: NSPoint(x: middle, y: middle + reach)) == 0, "Above the centre is the first segment")
            let right = wheel.segment(at: NSPoint(x: middle + reach, y: middle)) ?? -1
            let left = wheel.segment(at: NSPoint(x: middle - reach, y: middle)) ?? -1
            precondition(0 < right && right < left, "Segments run clockwise from the top")
        }
        print("Nook fill layout, widget sizes, widget persistence, sidebar and legacy style migration checks passed")
    }
}
#endif
