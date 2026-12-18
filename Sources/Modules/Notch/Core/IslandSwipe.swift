import AppKit

/// Recognize intent in screen coordinates. The target never becomes a window or a hit region.
struct IslandSwipe {
    private let screen: CGRect
    private let bottom: CGFloat
    private let halfWidth: CGFloat
    private var approach: (point: CGPoint, time: TimeInterval)?
    private var scrollStart: TimeInterval?
    private var rise: CGFloat = 0
    private var sideways: CGFloat = 0

    init?(geometry: NotchGeometry, screen: CGRect) {
        guard geometry.isIsland, !screen.isEmpty else { return nil }
        self.screen = screen
        bottom = screen.maxY - (geometry.windowTopOffset - NotchGeometry.cameraGap)
        // Leave some room for aiming at the narrow camera band, even when the
        // system's live activity is wider. Stay well away from menu bar icons.
        halfWidth = min(84, max(52, geometry.width / 2 + 12))
    }

    func contains(_ point: CGPoint) -> Bool {
        abs(point.x - screen.midX) <= halfWidth && point.y >= bottom && point.y <= screen.maxY
    }

    mutating func reset() {
        approach = nil
        scrollStart = nil
    }

    /// A quick, predominantly upward crossing. Entering sideways along the menu bar,
    /// hovering, or resting at the top after dismissal cannot retrigger it.
    mutating func move(to point: CGPoint, at time: TimeInterval) -> Bool {
        guard point.y >= screen.minY, point.y <= screen.maxY,
              abs(point.x - screen.midX) <= halfWidth + 120 else { reset(); return false }
        if point.y < bottom {
            scrollStart = nil
            if point.y <= bottom - 24 { approach = (point, time) }
            return false
        }
        defer { approach = nil }
        guard contains(point) else { reset(); return false }
        guard let start = approach else { return false }
        let elapsed = time - start.time
        let dy = point.y - start.point.y
        return elapsed >= 0 && elapsed <= 0.18 && dy >= 200 * elapsed
            && dy > abs(point.x - start.point.x)
    }

    /// A physical two-finger swipe up, independent of the user's natural scrolling setting.
    /// Require the start of a real gesture in the band, never a wheel tick or inertial tail.
    mutating func scroll(at point: CGPoint, time: TimeInterval, phase: NSEvent.Phase,
                         precise: Bool, momentum: Bool, inverted: Bool, dx: CGFloat, dy: CGFloat) -> Bool {
        approach = nil
        guard contains(point), precise, !momentum, phase == .began || phase == .changed else {
            reset()
            return false
        }
        if phase == .began {
            scrollStart = time
            rise = 0
            sideways = 0
        }
        guard let start = scrollStart, time >= start, time - start <= 0.35 else { reset(); return false }
        rise += inverted ? -dy : dy
        sideways += abs(dx)
        if rise < -4 || sideways > max(8, abs(rise)) { reset(); return false }
        guard rise >= 20, rise > 1.5 * sideways else { return false }
        reset()
        return true
    }
}
