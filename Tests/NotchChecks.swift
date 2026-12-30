import AppKit
import SwiftUI

@main
enum NotchChecks {
    static func main() {
        notchAndNotchlessUnchanged()
        islandFromCutout()
        islandFromBandAndFallback()
        islandSwipe()
        capsuleOutline()
        outlines()
        clearLook()
        print("Notch checks passed")
    }

    static func islandSwipe() {
        let screen = CGRect(x: -1736, y: 150, width: 1736, height: 1133)
        let classic = NotchGeometry(width: 185, height: 32, cutout: .notch)
        precondition(IslandSwipe(geometry: classic, screen: screen) == nil)
        precondition(IslandSwipe(geometry: .synthetic, screen: screen) == nil)
        let island = NotchGeometry(width: 59, height: 40, cutout: .island, menuBarHeight: 45)
        var swipe = IslandSwipe(geometry: island, screen: screen)!
        func point(_ x: CGFloat, _ depth: CGFloat) -> CGPoint {
            CGPoint(x: screen.midX + x, y: screen.maxY - depth)
        }
        let target = point(0, 10)
        precondition(!swipe.move(to: target, at: 0))
        precondition(!swipe.move(to: point(0, 90), at: 1))
        precondition(swipe.move(to: point(0, 0), at: 1.07))
        precondition(!swipe.move(to: target, at: 1.08))
        precondition(!swipe.move(to: point(0, 86), at: 2))
        precondition(!swipe.move(to: target, at: 2.4), "Slow hover")
        precondition(!swipe.move(to: point(110, 85), at: 3))
        precondition(!swipe.move(to: target, at: 3.05), "Sideways menu movement")
        precondition(!swipe.move(to: point(0, 95), at: 4))
        precondition(!swipe.move(to: point(120, 4), at: 4.04))
        precondition(!swipe.move(to: target, at: 4.06), "Entering along the menu bar")
        precondition(!swipe.move(to: point(0, 110), at: 5))
        swipe.reset()
        precondition(!swipe.move(to: target, at: 5.05), "Interrupted by a click")
        precondition(!swipe.move(to: point(0, 90), at: 6))
        precondition(!swipe.move(to: point(0, -1), at: 6.03), "Display above")
        precondition(!swipe.move(to: point(0, 80), at: 7))
        precondition(swipe.move(to: point(15, 44), at: 7.07))
        func scroll(_ phase: NSEvent.Phase, _ y: CGFloat, _ time: TimeInterval, x: CGFloat = 0,
                    inverted: Bool = true, precise: Bool = true, momentum: Bool = false,
                    location: CGPoint? = nil) -> Bool {
            swipe.scroll(at: location ?? target, time: time, phase: phase, precise: precise,
                         momentum: momentum, inverted: inverted, dx: x, dy: y)
        }
        precondition(!scroll(.began, -8, 1))
        precondition(scroll(.changed, -15, 1.04))
        precondition(!scroll(.changed, -30, 1.05), "One open per gesture")
        precondition(scroll(.began, 26, 2, inverted: false))
        precondition(!scroll(.began, 30, 3))
        precondition(!scroll(.began, -31, 4, x: 42))
        precondition(!scroll(.began, -24, 5, precise: false))
        precondition(!scroll(.began, -24, 6, momentum: true))
        precondition(!scroll(.began, -9, 7, location: point(0, 115)))
        precondition(!scroll(.changed, -30, 7.05), "Scroll started in another app")
        precondition(!scroll(.began, -8, 8))
        precondition(!scroll(.changed, -15, 8.5))
        precondition(!scroll(.began, -6, 9))
        precondition(!scroll(.cancelled, -21, 9.01))
        precondition(!scroll(.changed, -26, 9.03))
    }

    /// Attached notches and external screens keep their outlines. The menu panel is detached.
    static func outlines() {
        let notch = NotchGeometry(width: 185, height: 32, isHardwareNotch: true)
        let island = NotchGeometry(width: 122, height: 26, cutout: .island, topInset: 4)
        let open = NotchGeometry.Outline(top: 12, bottom: 22, inset: 12)
        for geometry in [notch, NotchGeometry.synthetic] {
            precondition(geometry.outline(expanded: false, surfaceHeight: 30) == .init(top: 15, bottom: 15),
                         "A capsule, its radius half the surface's height")
            precondition(geometry.outline(expanded: true, surfaceHeight: 300) == open, "Opens into the panel's shape")
        }
        let detached = island.outline(expanded: true, surfaceHeight: 300)
        precondition(detached == .init(top: 22, bottom: 22, inset: 12))
        let rect = CGRect(x: 0, y: 0, width: 620, height: 300)
        let panel = NotchShape(detached, continuous: true).path(in: rect)
        let edge = NotchEdgeShape(detached, continuous: true).path(in: rect)
        precondition(panel.boundingRect == rect.insetBy(dx: 12, dy: 0) && edge.boundingRect == panel.boundingRect)
        precondition(panel.contains(CGPoint(x: 310, y: 1)) && !panel.contains(CGPoint(x: 13, y: 1))
                     && !panel.contains(CGPoint(x: 607, y: 299)), "All corners of the detached panel are rounded")
    }

    /// Nothing drawn over the camera, bubbles in the agent bubble's row.
    static func clearLook() {
        let notch = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5))
        precondition(notch.cutout == .notch && notch.width == 185)
        precondition(notch.closedSurfaceOpacity(showingActivities: false) == NotchGeometry.clearHitOpacity
                     && notch.closedSurfaceOpacity(showingActivities: true) == NotchGeometry.clearHitOpacity,
                     "Over a camera, only enough to catch the pointer")
        precondition(NotchGeometry.clearHitOpacity > 0, "Never alpha 0, which macOS treats as a hole")
        let external = NotchGeometry.resolve(.init(screenWidth: 1920, safeTop: 0))
        precondition(external.closedSurfaceOpacity(showingActivities: false) == NotchGeometry.notchlessHintOpacity,
                     "A faint resting pill on a screen without a camera")
        precondition(external.closedSurfaceOpacity(showingActivities: true) == NotchGeometry.clearHitOpacity, "Bubbles replace it")
        let noHint = NotchGeometry.resolve(.init(screenWidth: 1920, safeTop: 0), notchlessHint: false)
        precondition(noHint.closedSurfaceOpacity(showingActivities: false) == NotchGeometry.clearHitOpacity, "Or nothing, switched off")

        // Two activity bubbles and the agent bubble: one row, one size, one gap.
        let closedHeight = notch.closedHeight(showingActivities: true)
        let side = AgentPopoutLayout.bubbleSide(forHeight: closedHeight)
        precondition(side == closedHeight - AgentPopoutLayout.gap, "Inset from the top by the gap")
        precondition(AgentPopoutLayout.laneWidth(bubbles: 0, side: side) == 0)
        let lane = AgentPopoutLayout.laneWidth(bubbles: 1, side: side)
        precondition(lane == side + AgentPopoutLayout.gap)
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let closed = notch.closedFrame(size: CGSize(width: notch.width + 2 * lane, height: closedHeight), offset: 0, on: screen)
        let camera = CGRect(x: screen.midX - notch.width / 2, y: closed.minY, width: notch.width, height: closedHeight)
        let right = CGRect(x: camera.maxX + AgentPopoutLayout.gap, y: closed.minY, width: side, height: side)
        let left = CGRect(x: camera.minX - AgentPopoutLayout.gap - side, y: closed.minY, width: side, height: side)
        precondition(right.maxX == closed.maxX && left.minX == closed.minX, "Bubbles at the lanes' outer edges")
        let agent = AgentPopoutLayout.frame(besideNotch: closed, on: screen)
        precondition(agent.minX - right.maxX == AgentPopoutLayout.gap && agent.size == right.size && agent.minY == right.minY,
                     "The agent bubble continues the row")
    }

    /// `NotchGeometry.detect` before the island, kept here as the reference.
    static func legacy(_ reading: NotchGeometry.Reading) -> NotchGeometry {
        guard reading.safeTop > 0 else {
            let width: CGFloat
            switch reading.screenWidth {
            case ..<1500: width = 144
            case ..<1900: width = 156
            default: width = 168
            }
            return NotchGeometry(width: width, height: 30, isHardwareNotch: false)
        }
        if let left = reading.auxiliaryLeft, let right = reading.auxiliaryRight {
            return NotchGeometry(width: max(120, reading.screenWidth - left - right), height: reading.safeTop, isHardwareNotch: true)
        }
        return NotchGeometry(width: 185, height: reading.safeTop, isHardwareNotch: true)
    }

    /// Notched and notchless Macs resolve and lay out exactly as before.
    static func notchAndNotchlessUnchanged() {
        let readings: [NotchGeometry.Reading] = [
            .init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 663.5, auxiliaryRight: 663.5),   // 14-inch
            .init(screenWidth: 1728, safeTop: 32, auxiliaryLeft: 754, auxiliaryRight: 754),       // 16-inch
            .init(screenWidth: 1470, safeTop: 32, auxiliaryLeft: 642, auxiliaryRight: 642),       // 13-inch Air
            .init(screenWidth: 1800, safeTop: 38, auxiliaryLeft: 790, auxiliaryRight: 790),       // a scaled mode
            .init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 750, auxiliaryRight: 750),       // narrow gap: 120 floor
            .init(screenWidth: 1512, safeTop: 32),                                                // no auxiliary areas
            .init(screenWidth: 1440, safeTop: 0), .init(screenWidth: 1680, safeTop: 0),
            .init(screenWidth: 2560, safeTop: 0), .init(screenWidth: 1512, safeTop: 0, menuBarHeight: 37),
        ]
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        for reading in readings {
            let geometry = NotchGeometry.resolve(reading)
            precondition(geometry == legacy(reading), "Unchanged for \(reading)")
            precondition(!geometry.isIsland && geometry.topInset == 0 && geometry.windowTopOffset == 0)
            for height in [geometry.height, geometry.height + 4, geometry.height + 22, 60] {
                precondition(geometry.closedTopPadding(surfaceHeight: height) == 0, "A notch hangs from the top edge")
            }
            precondition(geometry.closedHeight(showingActivities: true) == geometry.height
                         && geometry.closedHeight(showingActivities: false) == geometry.height, "Lanes keep the notch's height")
            precondition(geometry.expandedPanelTopPadding == (geometry.isHardwareNotch ? geometry.height + 6 : 0),
                         "The open panel hangs 6 pt below a notch, from the top edge elsewhere")
            precondition(geometry.expandedShoulderClearance
                         == (geometry.isHardwareNotch ? CGSize(width: geometry.width, height: geometry.height) : .zero))
            precondition(geometry.cameraBottom == (geometry.isHardwareNotch ? geometry.height : 0))
            for (size, offset) in [(CGSize(width: geometry.width, height: geometry.height), CGFloat(0)),
                                   (CGSize(width: geometry.width + 96, height: geometry.height), 12)] {
                let old = CGRect(x: screen.midX + offset - size.width / 2, y: screen.maxY - size.height,
                                 width: size.width, height: size.height)
                precondition(geometry.closedFrame(size: size, offset: offset, on: screen) == old, "Closed frame unchanged")
                precondition(geometry.closedHoverFrame(size: size, offset: offset, on: screen) == old.insetBy(dx: -10, dy: -8),
                             "Hover area unchanged")
            }
        }
        precondition(NotchGeometry.synthetic == NotchGeometry(width: 156, height: 30, isHardwareNotch: false))
    }

    /// Even stale lane sizes must never create a target over the system's controls.
    static func menuOnly(_ geometry: NotchGeometry, offset: CGFloat) {
        precondition(geometry.isIsland && geometry.isHardwareNotch)
        precondition(geometry.windowTopOffset == offset, "Menu window at \(offset) pt for \(geometry)")
        precondition(geometry.expandedPanelTopPadding == 0 && geometry.expandedShoulderClearance == .zero,
                     "All camera clearance is outside the panel")
        precondition(geometry.closedSurfaceOpacity(showingActivities: false) == 0
                     && geometry.closedSurfaceOpacity(showingActivities: true) == 0, "No closed surface")
        let screen = CGRect(x: 45, y: 82, width: 1736, height: 1133)
        for size in [CGSize.zero, CGSize(width: 300, height: 40)] {
            precondition(geometry.closedHoverFrame(size: size, offset: 0, on: screen).isNull, "No closed hover area")
        }
    }

    /// The menu window clears the camera even when the menu bar is shorter.
    static func islandFromCutout() {
        let pill = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 0,
                                               islandCutout: CGRect(x: 696, y: 5, width: 120, height: 24)))
        precondition(pill.width == 122 && pill.height == 26 && pill.topInset == 4 && pill.cameraBottom == 30)
        menuOnly(pill, offset: 36)
        let hole = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 0, hasCameraIsland: true,
                                               islandCutout: CGRect(x: 0, y: 8, width: 12, height: 12)))
        precondition(hole.width == 14 && hole.height == 14 && hole.topInset == 7 && hole.cameraBottom == 21)
        menuOnly(hole, offset: 30)
    }

    /// No measured cutout: use the reported exclusion band, else the menu bar.
    static func islandFromBandAndFallback() {
        let band = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 680, auxiliaryRight: 680,
                                               hasCameraIsland: true))
        precondition(band.width == 152 && band.height == 32 && band.topInset == 0)
        menuOnly(band, offset: 38)
        let narrow = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 32, auxiliaryLeft: 750, auxiliaryRight: 750,
                                                 hasCameraIsland: true))
        precondition(narrow.width == 32, "Never narrower than it is tall")
        menuOnly(narrow, offset: 38)
        let fallback = NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 0, menuBarHeight: 30, hasCameraIsland: true))
        precondition(fallback.width == 82 && fallback.height == 24 && fallback.topInset == 3)
        menuOnly(fallback, offset: 36)
        precondition(NotchGeometry.resolve(.init(screenWidth: 1512, safeTop: 0, menuBarHeight: 0, hasCameraIsland: true)).height == 20)

        // MacBook Pro M5 Pro, 1736 × 1133 (2×), macOS 27.2. The menu bar extends 5 pt below the band.
        var reading = NotchGeometry.Reading(screenWidth: 1736, safeTop: 40, auxiliaryLeft: 838.5, auxiliaryRight: 838.5,
                                            menuBarHeight: 45, hasCameraIsland: true)
        let m5 = NotchGeometry.resolve(reading)
        precondition(m5.width == 59 && m5.height == 40 && m5.cameraBottom == 40)
        menuOnly(m5, offset: 51)
        reading.menuBarHeight = 0
        menuOnly(NotchGeometry.resolve(reading), offset: 46)
    }

    /// The outline is a true capsule when closed and stays inside its rect when open.
    static func capsuleOutline() {
        let rect = CGRect(x: 0, y: 0, width: 122, height: 26)
        let capsule = NotchShape(topCornerRadius: 13, bottomCornerRadius: 13).path(in: rect)
        precondition(capsule.boundingRect.insetBy(dx: -0.01, dy: -0.01).contains(rect)
                     && rect.insetBy(dx: -0.01, dy: -0.01).contains(capsule.boundingRect), "Fills its rect")
        // The cutout (a pill 1 pt inside) is covered; the corners outside the round ends aren't.
        let cutout = rect.insetBy(dx: 1, dy: 1)
        for t in stride(from: 0.0, to: 2 * Double.pi, by: .pi / 18) {
            let r = cutout.height / 2 - 0.05
            let left = CGPoint(x: cutout.minX + r + 0.05 + CGFloat(cos(t)) * r, y: cutout.midY + CGFloat(sin(t)) * r)
            let right = CGPoint(x: cutout.maxX - r - 0.05 + CGFloat(cos(t)) * r, y: cutout.midY + CGFloat(sin(t)) * r)
            precondition(capsule.contains(left) && capsule.contains(right), "Covers the cutout's round ends")
        }
        precondition(!capsule.contains(CGPoint(x: 1, y: 1)) && !capsule.contains(CGPoint(x: 121, y: 25)), "Round ends, not square")
        let edge = NotchEdgeShape(topCornerRadius: 13, bottomCornerRadius: 13).path(in: rect)
        precondition(edge.boundingRect == capsule.boundingRect, "The rim follows the capsule all the way round")
        let huge = NotchShape(topCornerRadius: 999, bottomCornerRadius: 999).path(in: rect)
        precondition(rect.insetBy(dx: -0.01, dy: -0.01).contains(huge.boundingRect), "Radii clamp to the rect")
        let panel = CGRect(x: 0, y: 0, width: 620, height: 300)
        let open = NotchShape(topCornerRadius: 22, bottomCornerRadius: 22).path(in: panel)
        precondition(open.contains(CGPoint(x: 310, y: 1)) && open.contains(CGPoint(x: 23, y: 23)) && !open.contains(CGPoint(x: 1, y: 1)),
                     "The open panel keeps round corners")
        // A notch keeps its own outline.
        let notch = NotchShape(topCornerRadius: 6, bottomCornerRadius: 10).path(in: CGRect(x: 0, y: 0, width: 185, height: 32))
        precondition(notch.contains(CGPoint(x: 92, y: 1)) && !notch.contains(CGPoint(x: 1, y: 30)))
    }
}
