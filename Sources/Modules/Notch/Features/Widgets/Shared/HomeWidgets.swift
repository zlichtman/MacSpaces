import SwiftUI
import AppKit

extension ThemeStore {
    /// Black or white, whichever reads better on the Nook's accent (a prominent chip's text):
    /// black on the light accents most themes have, white on a dark one such as Paper's ink.
    var nookOnAccent: Color {
        let rgb = NSColor(notch.accent).usingColorSpace(.sRGB) ?? .white
        let accent = String(format: "%02X%02X%02X", Int((rgb.redComponent * 255).rounded()),
                            Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
        return CustomThemeColors.contrast(accent, "000000") >= CustomThemeColors.contrast(accent, "FFFFFF")
            ? Color.black.opacity(0.82) : .white
    }
}

/// Soft pill used for presets and secondary widget actions. `prominent`
/// marks the primary action with the theme accent.
struct WidgetChipStyle: ButtonStyle {
    var prominent = false
    var height: CGFloat = 24
    @ObservedObject private var theme = ThemeStore.shared

    init(prominent: Bool = false, height: CGFloat = 24) {
        self.prominent = prominent
        self.height = height
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(prominent ? theme.nookOnAccent : Color.primary)
            .padding(.horizontal, height < 23 ? 5 : 8)
            .frame(minHeight: height)
            .background(
                prominent ? AnyShapeStyle(theme.notch.accent) : AnyShapeStyle(Color.primary.opacity(0.09)),
                in: RoundedRectangle(cornerRadius: height * 0.36, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: height * 0.36, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// A choice shown as one of the Nook's chips: the current value and a small chevron.
struct NookMenuChip<Value: Hashable & Identifiable>: View {
    let options: [Value]
    @Binding var selection: Value
    var height: CGFloat = 22
    let title: (Value) -> String

    var body: some View {
        NookMenu {
            ForEach(options) { option in
                NookMenuRow(title(option), selected: option == selection) { selection = option }
            }
        } label: {
            HStack(spacing: 3) {
                Text(title(selection)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
        }
        .buttonStyle(WidgetChipStyle(height: height))
        .fixedSize()
    }
}

/// A thin progress ring shared by the timer widget and page.
struct WidgetRing: View {
    let progress: Double
    let tint: Color
    var lineWidth: CGFloat = 5

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.10), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)
        }
    }
}

// MARK: - Timer

extension TimerService {
    /// The colours a timer can be; the first three are the first three timers' own.
    static let palette: [Color] = [.orange, .cyan, .pink, .green, .purple, .yellow, .red, .blue]

    /// Each timer keeps its own colour, on its card and in the closed notch.
    var tint: Color {
        let fixed = Self.palette[min(max(tintIndex, 0), Self.palette.count - 1)]
        guard let tintChoice else { return fixed }
        let theme = ThemeStore.shared
        switch tintChoice {
        case "theme": return theme.notch.accent
        case "clear": return theme.nookForeground
        default:
            if let ink = VinylInk(rawValue: tintChoice) { return ThemeInks.current(theme).colour(ink) }
            return Color(themeHex: tintChoice) ?? fixed
        }
    }
}

extension TimerService {
    /// Its colour beside the closed notch: its own, or the theme's with Follow theme on.
    @MainActor var bubbleTint: Color {
        NookSettings.shared.followsTheme(.timer) ? ThemeInks.bubbleAccent(ThemeStore.shared) : tint
    }
}

struct NookTimerWidget: View {
    /// The whole pool, so a break or a second timer started in another slot shows here too.
    @ObservedObject var pool: TimerPool
    let compact: Bool
    @ObservedObject private var options = WidgetOptions.shared
    @State private var customMinutes = 10

    @MainActor init(pool: TimerPool, compact: Bool) {
        self.pool = pool
        self.compact = compact
    }

    /// One timer on its own, for previews and the gallery.
    @MainActor init(service: TimerService, compact: Bool) {
        self.init(pool: TimerPool([service]), compact: compact)
    }

    /// The timer shown and controlled: the first running one (in slot order, so it never swaps
    /// with another as they count down), else one still showing it's done, else the first slot,
    /// so starting here begins the main timer as before.
    @MainActor private var service: TimerService {
        pool.running.first
            ?? pool.all.first { $0.finishedAt != nil }
            ?? pool.all[0]
    }

    /// With several running, every one shows at once, as beside the closed notch.
    static let rowLimit = 4

    private var tint: Color { service.tint }

    var body: some View {
        Group {
            if pool.running.count > 1 { severalBody } else if compact { compactBody } else { regularBody }
        }
            .overlay(alignment: .bottom) {
                if !service.isRunning, let date = service.missedDeadline {
                    Text("Finished " + date.formatted(date: .omitted, time: .shortened)).font(.system(size: 9)).foregroundStyle(.secondary).padding(3)
                }
            }
    }

    /// Several timers: one line each, in slot order, with its ring, time and pause (and cancel
    /// when there's room), up to `rowLimit`, then how many more.
    private var severalBody: some View {
        let running = pool.running
        return VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            ForEach(running.prefix(Self.rowLimit), id: \.slot) { timer in
                HStack(spacing: 6) {
                    WidgetRing(progress: timer.progress, tint: timer.tint, lineWidth: 2.5).frame(width: 14, height: 14)
                    Text(timer.remainingText)
                        .font(.system(size: compact ? 13 : 15, weight: .bold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .opacity(timer.isPaused ? 0.55 : 1)
                    Spacer(minLength: 2)
                    iconButton(timer.isPaused ? "play.fill" : "pause.fill", timer.isPaused ? "Resume \(timer.name)" : "Pause \(timer.name)") { timer.togglePause() }
                    if !compact { iconButton("xmark", "Cancel \(timer.name)") { timer.cancel() } }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(timer.name), \(timer.remainingText) left")
            }
            if running.count > Self.rowLimit {
                Text("+\(running.count - Self.rowLimit) more").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Stacked tiles are ~96 pt wide: the time gets its own row and the
    /// controls sit beneath it, so neither is ever cut off.
    private var compactBody: some View {
        HStack(spacing: 6) {
            if service.isRunning {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        WidgetRing(progress: service.progress, tint: tint, lineWidth: 3).frame(width: 16, height: 16)
                        Text(service.remainingText)
                            .font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .opacity(service.isPaused ? 0.55 : 1)
                    }
                    HStack(spacing: 5) {
                        iconButton(service.isPaused ? "play.fill" : "pause.fill", service.isPaused ? "Resume" : "Pause") { service.togglePause() }
                        Button("+1") { service.extend(by: 60) }
                            .buttonStyle(WidgetChipStyle(height: 22)).help("Add a minute")
                        iconButton("xmark", "Cancel timer") { service.cancel() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Without a tile around it, a label says what the chips start.
                VStack(spacing: 7) {
                    Text("TIMER")
                        .font(.system(size: 9, weight: .semibold)).tracking(0.8)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(options.timerPresets, id: \.self) { minutes in
                            Button { service.start(minutes: minutes) } label: {
                                Text("\(minutes)").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(WidgetChipStyle(height: 22))
                            .help("Start a \(minutes)-minute timer")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }

    private var regularBody: some View {
        VStack(spacing: 8) {
            if service.isRunning {
                ZStack {
                    WidgetRing(progress: service.progress, tint: tint, lineWidth: 5)
                    VStack(spacing: 1) {
                        Text(service.remainingText)
                            .font(.system(size: 19, weight: .semibold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(service.isPaused ? "Paused" : "Remaining")
                            .font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                    }
                    .padding(8)
                }
                .frame(maxWidth: 104, maxHeight: 104)
                HStack(spacing: 6) {
                    Button { service.togglePause() } label: {
                        Image(systemName: service.isPaused ? "play.fill" : "pause.fill")
                    }
                    .buttonStyle(WidgetChipStyle(prominent: true, height: 26))
                    .help(service.isPaused ? "Resume" : "Pause")
                    Button("+1m") { service.extend(by: 60) }
                        .buttonStyle(WidgetChipStyle(height: 26)).help("Add a minute")
                    Button { service.cancel() } label: { Image(systemName: "xmark") }
                        .buttonStyle(WidgetChipStyle(height: 26)).help("Cancel timer")
                }
            } else {
                Text(durationText(customMinutes))
                    .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                    .contentTransition(.numericText())
                HStack(spacing: 6) {
                    Button { adjust(-1) } label: { Image(systemName: "minus") }
                        .buttonStyle(WidgetChipStyle(height: 24)).help("Shorter")
                    // An icon: the word didn't fit a narrow card and cut off to "…".
                    Button { service.start(minutes: customMinutes) } label: { Image(systemName: "play.fill") }
                        .buttonStyle(WidgetChipStyle(prominent: true, height: 24))
                        .help("Start")
                        .accessibilityLabel("Start timer")
                    Button { adjust(1) } label: { Image(systemName: "plus") }
                        .buttonStyle(WidgetChipStyle(height: 24)).help("Longer")
                }
                HStack(spacing: 5) {
                    ForEach(options.timerPresets, id: \.self) { minutes in
                        Button("\(minutes)m") { service.start(minutes: minutes) }
                            .buttonStyle(WidgetChipStyle(height: 22))
                            .help("Start a \(minutes)-minute timer")
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// One-minute steps up to ten minutes, then five-minute steps.
    private func adjust(_ direction: Int) {
        let step = (direction > 0 ? customMinutes >= 10 : customMinutes > 10) ? 5 : 1
        withAnimation(.snappy(duration: 0.18)) {
            customMinutes = min(max(customMinutes + direction * step, 1), 180)
        }
    }

    private func durationText(_ minutes: Int) -> String {
        minutes >= 60 ? String(format: "%d:%02d:00", minutes / 60, minutes % 60) : "\(minutes):00"
    }

    private func iconButton(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).frame(width: 22, height: 22)
                .background(Color.primary.opacity(0.09), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(PremiumPressButtonStyle()).help(help).accessibilityLabel(help)
    }
}

// MARK: - Clock

/// The Clock: your time, and your places listed beneath it. The Clock page has the globe.
struct NookClockWidget: View {
    let compact: Bool
    @ObservedObject private var options = WidgetOptions.shared

    var body: some View { regular }

    private var regular: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if compact {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(timeText(Design.clockDate(context.date), zone: nil))
                        .font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 2)
                    Text(Design.clockDate(context.date), format: .dateTime.weekday(.abbreviated))
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11)
                .frame(maxHeight: .infinity)
            } else {
                GeometryReader { proxy in
                    let places = options.clockPlaces.filter { $0 != WidgetOptions.local }
                    // As many places as fit under the time.
                    let room = max(0, Int((proxy.size.height - 74) / 20))
                    VStack(spacing: 6) {
                        Text(timeText(Design.clockDate(context.date), zone: nil))
                            .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(Design.clockDate(context.date), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if !places.isEmpty && room > 0 {
                            Divider().padding(.horizontal, 14).padding(.vertical, 1)
                            VStack(spacing: 4) {
                                ForEach(places.prefix(room), id: \.self) { place in
                                    if let zone = WidgetOptions.zone(place) {
                                        HStack(spacing: 6) {
                                            Text(WidgetOptions.placeName(place)).font(.system(size: 10, weight: .medium)).lineLimit(1)
                                            Spacer(minLength: 4)
                                            Text(offsetText(Design.clockDate(context.date), zone: zone)).font(.system(size: 9)).foregroundStyle(.secondary)
                                            Text(timeText(Design.clockDate(context.date), zone: zone))
                                                .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.bottom, 6)
            }
        }
    }

    private func timeText(_ date: Date, zone: TimeZone?) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = zone ?? .current
        let seconds = options.clockShowsSeconds && zone == nil ? ":ss" : ""
        formatter.dateFormat = options.clockUses24Hour ? "HH:mm" + seconds : "h:mm" + seconds + " a"
        return formatter.string(from: date)
    }

    private func offsetText(_ date: Date, zone: TimeZone) -> String {
        let hours = Double(zone.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)) / 3600
        if hours == 0 { return "Same time" }
        let value = hours == hours.rounded() ? String(Int(hours)) : String(format: "%.1f", hours)
        return (hours > 0 ? "+" : "") + value + "h"
    }

}

// MARK: - Media (small)

/// Artwork, title and play/pause for a stacked media tile.
struct CompactMediaView: View {
    @ObservedObject var nowPlaying: NowPlayingController
    @ObservedObject private var theme = ThemeStore.shared

    var body: some View {
        HStack(spacing: 8) {
            Button { nowPlaying.openSource() } label: {
                RecordArtwork(artwork: nowPlaying.info.artwork, accent: theme.notch.accent,
                              control: theme.notch.control, size: 38)
            }
            .buttonStyle(PremiumPressButtonStyle())
            .disabled(!nowPlaying.canOpenSource)
            VStack(alignment: .leading, spacing: 1) {
                Text(nowPlaying.info.hasTrack ? nowPlaying.info.title : "Nothing playing")
                    .font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(nowPlaying.info.hasTrack ? nowPlaying.info.artist : "Music or Spotify")
                    .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { nowPlaying.togglePlayPause() } label: {
                Image(systemName: nowPlaying.displayIsPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.82))
                    .frame(width: 26, height: 26)
                    .background(theme.notch.accent, in: Circle())
            }
            .buttonStyle(PremiumPressButtonStyle())
            .disabled(!nowPlaying.supports(.playPause))
            .accessibilityLabel(nowPlaying.displayIsPlaying ? "Pause" : "Play")
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}
