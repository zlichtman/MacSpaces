import Foundation

/// One per Home widget (`NookWidgetKind`, by the same raw value).
enum FeatureID: String, CaseIterable, Hashable, Sendable {
    case media, shortcuts, calendar, todos, timer, notes, mirror, battery, clock, weather
    case clipboard, quickActions, systemStats, keepAwake, terminal, devServers, calculator, spaces
}

/// Pure metadata. Reading the catalog never constructs a service or asks for access.
struct FeatureDescriptor: Identifiable, Sendable {
    let id: FeatureID
    let title: String
    let symbol: String
    let summary: String
    let preferredWidth: Double
    let compact: Bool
}

enum FeatureCatalog {
    static let all: [FeatureDescriptor] = [
        feature(.media, "Music", "music.note", "Artwork and playback from your active player.", width: 260),
        feature(.shortcuts, "Shortcuts", "bolt.fill", "Run your Apple Shortcuts.", width: 150),
        feature(.calendar, "Calendar", "calendar", "Your upcoming events."),
        feature(.todos, "Reminders", "checklist", "Your lists and tasks."),
        feature(.timer, "Timers", "timer", "Countdowns that continue when the Nook closes.", width: 116, compact: true),
        feature(.notes, "Notes", "note.text", "Local notes, with optional personal sync."),
        feature(.mirror, "Mirror", "camera", "A camera preview only while you use it."),
        feature(.battery, "Battery", "battery.100percent", "Mac and accessory battery readings.", width: 116, compact: true),
        feature(.clock, "Clock", "clock", "Time and date at a glance.", width: 116, compact: true),
        feature(.weather, "Weather", "cloud.sun", "Current conditions and forecast.", width: 116, compact: true),
        feature(.clipboard, "Clipboard", "doc.on.clipboard", "Your recent copies; collection is opt-in."),
        feature(.quickActions, "Quick actions", "bolt", "Useful Mac actions in one place.", width: 150),
        feature(.systemStats, "System stats", "chart.xyaxis.line", "Resource usage and history.", width: 200),
        feature(.keepAwake, "Keep awake", "cup.and.saucer", "Keep your Mac or display awake for a session.", width: 200),
        feature(.devServers, "Dev servers", "server.rack", "Your local servers by port, to open or stop.", width: 260),
        feature(.calculator, "Calculator", "equal.square", "Sums, units and currencies as you type.", width: 200),
        feature(.spaces, "Spaces", "square.stack.3d.down.right", "Which desktop you're on, and its name.", width: 116, compact: true),
        feature(.terminal, "Terminal", "apple.terminal", "Quick commands in a shell that keeps running when the Nook closes.", width: 300)
    ]
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func descriptor(_ id: FeatureID) -> FeatureDescriptor { byID[id]! }

    private static func feature(_ id: FeatureID, _ title: String, _ symbol: String, _ summary: String,
                                width: Double = 180, compact: Bool = false) -> FeatureDescriptor {
        FeatureDescriptor(id: id, title: title, symbol: symbol, summary: summary, preferredWidth: width, compact: compact)
    }
}
