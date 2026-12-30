#if DEBUG
import AppKit
import SwiftUI

/// The `theme-lag` scope (report only): what Settings → Appearance costs, in a fresh process.
/// Scrolling at 60 frames a second (`ScrollDriver`): through the Terminal list and back, and the
/// page down and back, each with the main-thread time per frame (median, 95th percentile,
/// longest), frames over 16.7 ms, frames dropped (timer ticks that came late) and the distance
/// covered. Then the page's first layout twice (first layout, when every scene photo is ready,
/// CPU), and the page's first layout five times, as a median.
/// Writes `theme-lag.txt` and two stills.
@MainActor enum ThemeLagChecks {
    private static var report: [String] = []
    private static let name = "theme-lag"
    /// Settings' own window size.
    private static let settingsSize = NSSize(width: 980, height: 680)

    private static func note(_ line: String) {
        print(name + " " + line)
        report.append(line)
    }

    /// Every scene photo the theme list shows.
    private static var assets: [String] { ThemeCollection.live.cardPhotos }

    private static func photosReady() -> Int {
        assets.filter { MotifThumbnails.shared.images[$0] != nil }.count
    }

    static func measure(to directory: URL) {
        note("photo cards: \(assets.count)")
        ThemeStore.shared.selectFamily(.everforest)
        SettingsNavigationModel.shared.selection = .appearance
        // As SettingsWindowController.show does before the page appears.
        GhosttyLibrary.shared.load()

        scrolling()
        firstLayouts(directory)
        terminalMedian()

        try? report.joined(separator: "\n").write(to: directory.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    // MARK: Windows

    private static func window(_ size: NSSize) -> (NSWindow, NSHostingView<SettingsView>) {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: 20, y: 20), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: SettingsView())
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        return (window, host)
    }

    private static func close(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentView = nil
    }

    private static func draw(_ host: NSView) {
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        CATransaction.flush()
    }

    private static func settle(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        let own: [NSScrollView] = (view as? NSScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap(scrollViews(in:))
    }

    /// The Terminal list's own scroll view, by its identifier.
    private static func terminalScroll(in host: NSView) -> NSScrollView? {
        scrollViews(in: host).first { $0.identifier == TerminalThemeGrid.scrollIdentifier }
    }

    /// The Settings page's scroll view: the largest that isn't the Terminal list.
    private static func pageScroll(in host: NSView) -> NSScrollView? {
        let terminal = terminalScroll(in: host)
        return scrollViews(in: host).filter { $0 !== terminal && $0.frame.width > 400 }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    // MARK: Scrolling

    private static func scrolling() {
        // The Terminal list, with the page scrolled so all of it is on screen.
        do {
            let (window, host) = window(settingsSize)
            draw(host)
            settle(0.8)
            if let page = pageScroll(in: host), let list = terminalScroll(in: host) {
                let frame = list.convert(list.bounds, to: page.documentView)
                page.contentView.scroll(to: NSPoint(x: 0, y: max(0, frame.minY - 120)))
                page.reflectScrolledClipView(page.contentView)
                draw(host)
                settle(0.3)
                note(String(format: "Terminal list scroll: %.0f pt of rows in a %.0f pt frame", list.documentView?.frame.height ?? 0, list.frame.height))
                note("Terminal list scroll down, 30 pt a frame: " + ScrollDriver(list, host: host, step: 30, frames: 180).run())
                note("Terminal list scroll back up, 60 pt a frame: " + ScrollDriver(list, host: host, step: -60, frames: 90).run())
            } else {
                note("Terminal list scroll: no scroll view found")
            }
            close(window)
        }
        // The page, once every scene has its photo.
        do {
            let (window, host) = window(settingsSize)
            draw(host)
            let start = CFAbsoluteTimeGetCurrent()
            while photosReady() < assets.count, CFAbsoluteTimeGetCurrent() - start < 3 { settle(0.02) }
            settle(0.3)
            if let page = pageScroll(in: host) {
                note(String(format: "Page scroll: page %.0f pt tall", page.documentView?.frame.height ?? 0))
                note("Page scroll down, 20 pt a frame: " + ScrollDriver(page, host: host, step: 20, frames: 90).run())
                note("Page scroll back up, 20 pt a frame: " + ScrollDriver(page, host: host, step: -20, frames: 90).run())
            } else {
                note("Page scroll: no scroll view found")
            }
            close(window)
        }
    }

    // MARK: First layouts

    private static func firstLayouts(_ directory: URL) {
        for visit in ["first layout", "first layout again"] {
            let recorder = MainThreadPasses()
            let cpuStart = FeatureQAHarness.cpuSeconds()
            let start = CFAbsoluteTimeGetCurrent()
            recorder.start()
            let (window, host) = window(NSSize(width: 1100, height: 1400))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let firstLayout = (CFAbsoluteTimeGetCurrent() - start) * 1000
            var readyAt: Double?
            var shot = false
            while CFAbsoluteTimeGetCurrent() - start < 6 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                let elapsed = CFAbsoluteTimeGetCurrent() - start
                if !shot, elapsed > 0.3 {
                    shot = true
                    snapshot(host, to: directory.appendingPathComponent("\(name)-\(visit == "first layout" ? "first" : "again")-300ms.png"))
                }
                if readyAt == nil, photosReady() == assets.count { readyAt = elapsed * 1000 }
                if readyAt != nil, elapsed > 2 { break }
            }
            let passes = recorder.stop()
            let cpu = (FeatureQAHarness.cpuSeconds() - cpuStart) * 1000
            let slow = passes.filter { $0 > 16.7 }
            note(String(format: "%@: first layout %.0f ms; every photo card ready after %@; longest main-thread pass %.0f ms; %d passes over a frame (%.0f ms in all); CPU %.0f ms",
                        visit, firstLayout, readyAt.map { String(format: "%.0f ms", $0) } ?? "more than 6 s",
                        passes.max() ?? 0, slow.count, slow.reduce(0, +), cpu))
            close(window)
        }
    }

    /// The page's first layout five times after a discarded warm-up, as a median.
    private static func terminalMedian() {
        var timings: [Double] = []
        for _ in 0..<6 {
            let start = CFAbsoluteTimeGetCurrent()
            let (window, host) = window(NSSize(width: 1100, height: 1400))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            timings.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
            settle(0.3)
            close(window)
        }
        let kept = Array(timings.dropFirst())
        note(String(format: "Page: median first layout %.0f ms (%@)", kept.sorted()[kept.count / 2],
                    kept.map { String(format: "%.0f", $0) }.joined(separator: ", ")))
    }

    private static func snapshot(_ host: NSView, to url: URL) {
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// Scrolls a scroll view by `step` points a frame, `frames` times, on a 60-a-second timer,
/// moving its clip view as a scroll does, and makes each frame: the scroll, then the
/// window's layout, display and Core Animation commit, all timed as that frame's main-thread
/// work. A tick that comes late counts the frames it missed as dropped. (A synthetic
/// scroll-wheel event sent straight to the view moved nothing, so it isn't used.)
@MainActor final class ScrollDriver: NSObject {
    private let scroll: NSScrollView
    private let host: NSView
    private let step: CGFloat
    private let frames: Int
    private var ticks: [Double] = []
    private var work: [Double] = []
    private static let frame = 1000.0 / 60

    init(_ scroll: NSScrollView, host: NSView, step: CGFloat, frames: Int) {
        self.scroll = scroll
        self.host = host
        self.step = step
        self.frames = frames
    }

    func run() -> String {
        let clip = scroll.contentView
        let startY = clip.bounds.origin.y
        let cpuStart = FeatureQAHarness.cpuSeconds()
        let timer = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        let deadline = CFAbsoluteTimeGetCurrent() + Double(frames) / 60 * 4 + 1
        // One run of the run loop for the whole scroll, so every tick lands inside it.
        while work.count < frames, CFAbsoluteTimeGetCurrent() < deadline {
            _ = CFRunLoopRunInMode(.defaultMode, 0.25, false)
        }
        timer.invalidate()
        let cpu = (FeatureQAHarness.cpuSeconds() - cpuStart) * 1000
        let distance = clip.bounds.origin.y - startY
        guard ticks.count > 1 else { return "no frames ran" }
        var dropped = 0
        for i in 1..<ticks.count {
            dropped += max(0, Int(((ticks[i] - ticks[i - 1]) * 1000 / Self.frame).rounded()) - 1)
        }
        let sorted = work.sorted()
        func percentile(_ p: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * p))] }
        let seconds = ticks.last! - ticks.first!
        return String(format: "%d frames in %.2f s (%.0f a second); main thread per frame median %.1f ms, 95th %.1f ms, longest %.1f ms; %d frames over 16.7 ms; %d frames dropped; moved %.0f pt; CPU %.0f ms",
                      work.count, seconds, Double(work.count - 1) / max(seconds, 0.001), percentile(0.5), percentile(0.95),
                      sorted.last ?? 0, work.filter { $0 > Self.frame }.count, dropped, distance, cpu)
    }

    @objc private func tick() {
        guard work.count < frames else { CFRunLoopStop(CFRunLoopGetMain()); return }
        let start = CFAbsoluteTimeGetCurrent()
        ticks.append(start)
        let clip = scroll.contentView
        var origin = clip.bounds.origin
        origin.y += step
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin)
        scroll.reflectScrolledClipView(clip)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        CATransaction.flush()
        work.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
    }
}
#endif
