import SwiftUI
import CoreAudio

#if DEBUG
/// Check renders for the Status icon and the Notes page's To-Dos (`MACSPACES_DEMO_KIND=tools`).
extension WebsiteDemoClips {
    /// The Status icon as the menu bar draws it, on a light and a dark bar at four times its
    /// size, each with its number: every reading at rest, the battery charging, low and
    /// critical, and a busy CPU: `check-status-icon.png`. The real icon shows only in MacSpaces itself.
    static func statusIconChecks(shoot: (AnyView, NSSize, String) -> Void) {
        var mac = StatusSnapshot(batteryLevel: 82, minutesToEmpty: 190, cpu: 0.24, memory: 0.56, memoryUsedBytes: 9.1e9, disk: 0.63,
                                 diskFreeBytes: 182e9, networkIn: 1.8e6, networkOut: 0.21e6, wifi: .connected(bars: 3), volume: 0.45)
        var gauges = StatusReading.allCases.map { StatusGauge.gauge($0, mac) }
        // All in One again: weak Wi-Fi and loud; Wi-Fi off, muted and a low battery.
        var other = mac
        other.wifi = .connected(bars: 1); other.volume = 0.9
        gauges.insert(StatusGauge.gauge(.combined, other), at: 1)
        other.wifi = .off; other.muted = true; other.batteryLevel = 15
        gauges.insert(StatusGauge.gauge(.combined, other), at: 2)
        mac.charging = true; mac.onPower = true; mac.batteryLevel = 46
        gauges.append(StatusGauge.gauge(.battery, mac))
        mac.charging = false; mac.onPower = false; mac.batteryLevel = 18
        gauges.append(StatusGauge.gauge(.battery, mac))
        mac.batteryLevel = 7
        gauges.append(StatusGauge.gauge(.battery, mac))
        mac.cpu = 0.97
        gauges.append(StatusGauge.gauge(.cpu, mac))
        func bar(_ dark: Bool) -> some View {
            HStack(spacing: 26) {
                ForEach(Array(gauges.enumerated()), id: \.offset) { _, gauge in
                    HStack(spacing: 8) {
                        let image = StatusIconImage.image(for: gauge, size: 72)
                        if image.isTemplate {
                            Image(nsImage: image).renderingMode(.template).foregroundColor(dark ? .white : .black)
                        } else {
                            Image(nsImage: image)
                        }
                        Text(gauge.value).font(.system(size: 44, weight: .medium)).monospacedDigit()
                            .foregroundColor(dark ? .white : .black)
                    }
                }
            }
            .padding(.horizontal, 30).frame(height: 110).frame(maxWidth: .infinity, alignment: .leading)
            .background(dark ? Color(white: 0.13) : Color(white: 0.93))
        }
        let size = NSSize(width: 3000, height: 220)
        shoot(AnyView(VStack(spacing: 0) { bar(false); bar(true) }.frame(width: size.width, height: size.height)), size, "check-status-icon")

        // The menu, filled without a menu-bar icon: its lines, ticks and what its clicks do.
        let menu = NSMenu(), entries = StatusIconMenu()
        var chosen = StatusReading.combined, number = false, off = false
        var output = AudioDeviceID(1)
        let outputs = [AudioOutput(id: 1, name: "MacBook Speakers", symbol: "laptopcomputer"), AudioOutput(id: 2, name: "Desk Monitors", symbol: "hifispeaker.fill")]
        let earbuds = BluetoothDeviceSnapshot(id: "a", name: "Keyboard", batteryPercent: 64)
        let mouse = BluetoothDeviceSnapshot(id: "b", name: "Mouse", batteryPercent: nil)
        mac = StatusSnapshot(batteryLevel: 82, minutesToEmpty: 190, cpu: 0.24, memory: 0.56, memoryUsedBytes: 9.1e9, disk: 0.63,
                             diskFreeBytes: 182e9, networkIn: 1.8e6, networkOut: 0.21e6, wifi: .connected(bars: 3), volume: 0.45)
        func fill(_ snapshot: StatusSnapshot) {
            entries.fill(menu, snapshot: snapshot, reading: chosen, showsValue: number, devices: [earbuds, mouse],
                         outputs: snapshot.volume == nil ? [] : outputs, currentOutput: output, selectOutput: { output = $0 },
                         choose: { chosen = $0 }, toggleValue: { number.toggle() }, turnOff: { off = true })
        }
        func lines() -> [String] {
            menu.items.map { $0.isSeparatorItem ? "---" : ($0.state == .on ? "✓ " : "  ") + ($0.attributedTitle?.string ?? $0.title) + ($0.isEnabled ? "" : "  (not clickable)") }
        }
        fill(mac)
        var report = ["A MacBook, All in One chosen:"] + lines()

        // The site's Status still (`page-status.png`, the stage's size): the icon in a menu bar
        // with its menu open, and large in four states beside it. The menu's lines are the real
        // menu's, read off it here; its frame is drawn, since an open menu can't be captured.
        var charging = mac, busy = mac, low = mac
        charging.charging = true; charging.onPower = true; charging.batteryLevel = 46
        busy.cpu = 0.97
        low.batteryLevel = 7
        let hero = [(StatusGauge.gauge(.combined, mac), "All in One"), (StatusGauge.gauge(.battery, charging), "Charging"),
                    (StatusGauge.gauge(.cpu, busy), "CPU"), (StatusGauge.gauge(.battery, low), "Low Battery")]
        // The bar shows the number, so the menu's Show the Number is ticked for the picture.
        number = true; fill(mac)
        shoot(AnyView(StatusStill(hero: hero, shown: StatusGauge.gauge(.combined, mac), rows: StatusStill.rows(of: menu))),
              NSSize(width: WebsiteDemoClips.stage.width, height: WebsiteDemoClips.stage.height), "page-status")
        number = false; fill(mac)
        entries.click("Disk", in: menu); entries.click("Show the Number", in: menu); entries.click("Desk Monitors", in: menu)
        fill(mac)
        report += ["", "After clicking Disk, Show the Number and Desk Monitors (chosen: \(chosen.rawValue), number: \(number), output: \(output)):"] + lines()
        chosen = .battery
        fill(StatusSnapshot(cpu: 0.5, memory: 0.4, disk: 0.3))
        report += ["", "A Mac without a battery, Battery still saved:"] + lines()
        entries.click("Turn Off Status Icon", in: menu)
        report += ["", "Turn Off Status Icon clicked: \(off)"]
        if let folder = ProcessInfo.processInfo.environment["MACSPACES_DEMO_OUTPUT"] {
            try? report.joined(separator: "\n").write(toFile: folder + "/check-status-menu.txt", atomically: true, encoding: .utf8)
        }
    }

    /// The Notes page on To-Dos, on synthetic notes in a throwaway file: a day's to-dos across
    /// three notes (times, priorities, estimates), and none, in the default theme, Midnight and
    /// Everforest: `check-todos-<name>.png`.
    static func todoChecks(shoot: (AnyView, NSSize, String) -> Void) {
        let theme = ThemeStore.shared
        let savedFamily = theme.family
        let fixtures = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            theme.selectFamily(savedFamily)
            NotesAppView.qaShowsTasks = false
            NoteTasksPane.preview = nil
            try? FileManager.default.removeItem(at: fixtures)
        }
        let service = NotesService(url: fixtures.appendingPathComponent("notes.json"), legacyText: "")
        for text in ["To-Dos\n- [ ] Call the plumber ~15m !! @14:30\n- [ ] Water the plants\n- [x] Pay rent",
                     "Launch video\nShot list for Friday.\n- [ ] Write the intro ~45m !!!\n- [ ] Record the voiceover ~1h30m\n- [ ] Pick the music ~20m !",
                     "Trip to Lisbon\n- [ ] Book the tram tour @9am\n- [ ] Find a table near the river ~10m",
                     "Book list\nThe long novel first, then the short stories."] {
            if let id = service.create() { service.save(id, text: text) }
        }
        let page = NSSize(width: 620, height: 346)
        func render(_ name: String, _ notes: NotesService) {
            shoot(AnyView(NotesAppView(service: notes).frame(width: page.width, height: page.height)
                    .background(theme.notch.surface).foregroundStyle(theme.nookForeground)
                    .environment(\.colorScheme, theme.notch.colorScheme).tint(theme.notch.accent)),
                  page, "check-todos-" + name)
        }
        NotesAppView.qaShowsTasks = true
        for (name, family) in [("default", ThemeFamily.macspaces), ("midnight", .midnight), ("everforest", .everforest)] {
            theme.selectFamily(family)
            NoteTasksPane.preview = NoteTasksPane.groups(of: service.active)
            render(name, service)
        }
        theme.selectFamily(.macspaces)
        NoteTasksPane.preview = []
        render("none", NotesService(url: fixtures.appendingPathComponent("empty.json"), legacyText: ""))
    }
}

/// The site's Status still: see `statusIconChecks`.
private struct StatusStill: View {
    struct Row: Identifiable {
        let id: Int
        var separator = false, ticked = false, enabled = true, header = false
        var image: NSImage?
        var name = "", value = ""
    }

    let hero: [(StatusGauge, String)]
    let shown: StatusGauge
    let rows: [Row]
    /// The menu at its real size: its fifteen lines just fit under the bar.
    private let k: CGFloat = 1
    /// The site shows a still's top 440 pt and fades its outer 6% each side, so everything keeps inside.
    private let inset: CGFloat = 56, visible: CGFloat = 440
    private let bar = WebsiteDemoProfile.notchSize.height

    /// A filled menu's lines: a name and its quieter value (`StatusIconMenu.line` joins them with three spaces).
    static func rows(of menu: NSMenu) -> [Row] {
        menu.items.enumerated().map { index, item in
            let parts = (item.attributedTitle?.string ?? item.title).components(separatedBy: "   ")
            return Row(id: index, separator: item.isSeparatorItem, ticked: item.state == .on, enabled: item.isEnabled,
                       header: item.title == "Sound Output", image: item.image, name: parts[0], value: parts.count > 1 ? parts[1] : "")
        }
    }

    var body: some View {
        let size = WebsiteDemoClips.stage, menuWidth: CGFloat = 336
        ZStack(alignment: .top) {
            DemoWallpaper(colors: ["#262A56", "#453C78", "#7A4E8C", "#C06C84"].map { Color(themeHex: $0) ?? .gray })
            HStack(spacing: 12 * k) {
                Spacer()
                HStack(spacing: 5 * k) {
                    icon(shown, 18 * k)
                    Text(shown.value).font(.system(size: 13 * k, weight: .medium)).monospacedDigit()
                }
                .padding(.horizontal, 8 * k).frame(height: bar - 6)
                .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 6 * k, style: .continuous))
                Text("Wed 25 Nov  9:41").font(.system(size: 13 * k, weight: .medium))
            }
            .foregroundColor(.white).padding(.trailing, inset)
            .frame(width: size.width, height: bar).background(Color.black.opacity(0.32))
            UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                .fill(.black).frame(width: WebsiteDemoProfile.notchSize.width, height: bar)
            menu.frame(width: menuWidth)
                .frame(width: size.width - inset * 2, alignment: .trailing).padding(.top, bar + 4)
            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(hero.enumerated()), id: \.offset) { _, entry in
                    VStack(spacing: 12) {
                        icon(entry.0, 54).frame(height: 54)
                        Text(entry.1).font(.system(size: 11.5, weight: .semibold)).foregroundColor(.white.opacity(0.72))
                    }
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 24)
            .background(Color.black.opacity(0.34), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
            .position(x: (inset + size.width - inset - menuWidth) / 2, y: bar + (visible - bar) / 2)
        }
        .frame(width: size.width, height: size.height).clipped()
    }

    /// The icon in the bar's white, or its own colour when it warns.
    @ViewBuilder private func icon(_ gauge: StatusGauge, _ size: CGFloat) -> some View {
        let image = StatusIconImage.image(for: gauge, size: size)
        if image.isTemplate { Image(nsImage: image).renderingMode(.template).foregroundColor(.white) } else { Image(nsImage: image) }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                if row.separator {
                    Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1).padding(.horizontal, 12 * k).padding(.vertical, 3 * k)
                } else {
                    HStack(spacing: 6 * k) {
                        Image(systemName: "checkmark").font(.system(size: 10 * k, weight: .bold)).opacity(row.ticked ? 1 : 0).frame(width: 12 * k)
                        if let image = row.image {
                            Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                                .frame(width: 17 * k, height: 14 * k).opacity(row.enabled ? 1 : 0.55)
                        }
                        Text(row.name).font(.system(size: (row.header ? 11 : 13) * k, weight: row.header ? .semibold : .regular))
                            .foregroundColor(.white.opacity(row.header ? 0.5 : 1))
                        if !row.value.isEmpty {
                            Text(row.value).font(.system(size: 13 * k)).monospacedDigit().foregroundColor(.white.opacity(0.55))
                        }
                        Spacer(minLength: 0)
                    }
                    .lineLimit(1).frame(height: 21 * k).padding(.horizontal, 8 * k)
                }
            }
        }
        .foregroundColor(.white).padding(.vertical, 4 * k)
        .background(Color(red: 0.13, green: 0.13, blue: 0.16).opacity(0.94), in: RoundedRectangle(cornerRadius: 12 * k, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12 * k, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }
}
#endif
