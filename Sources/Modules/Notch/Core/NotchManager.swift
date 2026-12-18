import AppKit
import SwiftUI
import Combine

/// Whether any Nook is open, so the menu bar can offer Close Nook even when
/// the dock's Close button is hidden.
@MainActor
final class NookPresence: ObservableObject {
    static let shared = NookPresence()
    @Published fileprivate(set) var isOpen = false
}

/// Creates and maintains one notch window per screen, rebuilding when displays change.
@MainActor
final class NotchManager {
    private struct Entry {
        let window: NotchWindow
        let viewModel: NotchViewModel
        let screen: NSScreen
    }

    private var entries: [Entry] = []
    private var keyboardMonitor: Any?
    private var outsideClickMonitor: Any?
    private var localClickMonitor: Any?
    private var islandMonitors: [Any] = []
    private var islandSwipe: IslandSwipe?
    private var swipeTarget: Entry?
    private var swipeRequest: Task<Void, Never>?
    /// A click on the launcher handles its own toggle, including while the Nook is open.
    static weak var menuBarButton: NSStatusBarButton?
    /// The running Nook, for the agent pop-out beside it.
    private(set) static weak var active: NotchManager?
    private var cancellables: Set<AnyCancellable> = []
    private var presenceWatchers: Set<AnyCancellable> = []
    private var isDisplayTransitionActive = false

    let settings = NookSettings.shared
    let shelf = ShelfStore.shared
    let nowPlaying = AppServices.shared.nowPlaying
    let powerMonitor = AppServices.shared.powerMonitor
    let timerService = AppServices.shared.timerService
    let bluetoothMonitor = AppServices.shared.bluetooth
    let systemActivityMonitor = AppServices.shared.systemActivity
    let lyrics = AppServices.shared.lyrics

    /// An island has no closed surface. A conventional screen can still show
    /// the agent bubble when the user has enabled the Nook on both displays.
    private var agentEntry: Entry? {
        entries.first { $0.viewModel.geometry.cutout == .notch }
            ?? entries.first { !$0.viewModel.geometry.isIsland }
    }
    var hasClosedActivityDisplay: Bool { agentEntry != nil }
    var activityDisplaysDidChange: (() -> Void)?

    /// Where the agent pop-out goes: beside that closed notch, on its screen, and
    /// whether that Nook is open (the pop-out steps aside then).
    func agentAnchor() -> (notch: NSRect, screen: NSRect, nookOpen: Bool)? {
        guard let entry = agentEntry, let notch = entry.viewModel.closedNotchFrame else { return nil }
        return (notch, entry.screen.frame, entry.viewModel.state == .expanded)
    }

    /// Clicking the agent pop-out: the Terminal page's Agents tab, with that session
    /// outlined. It isn't pinned (3.25): pinned, it stayed open for good when the dock's
    /// pin and close buttons were hidden. It closes like a hovered Nook instead.
    func openAgents(session: String?) {
        guard let entry = agentEntry else { return }
        UserDefaults.standard.set(CodingPanel.Tab.agents.rawValue, forKey: WidgetOptions.Keys.terminalTab)
        AgentActivityMonitor.shared.spotlight = session
        entry.viewModel.expand(to: .terminal)
        entry.window.makeKeyAndOrderFront(nil)
        closeWhenPointerLeaves(entry, after: 2)
    }

    /// A Nook opened by a click rather than a hover: once the pointer has had a moment
    /// to reach it, it closes if the pointer is off it. Once hover tracking sees the
    /// pointer inside, leaving closes it as usual; a pin keeps it open.
    private func closeWhenPointerLeaves(_ entry: Entry, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            let model = entry.viewModel
            guard let self, model.state == .expanded, !model.isPinned, !model.isPointerInside else { return }
            if entry.window.frame.contains(NSEvent.mouseLocation) {
                self.closeWhenPointerLeaves(entry, after: 0.3)
            } else {
                model.collapse()
            }
        }
    }

    /// The same status item can appear on several menu bars. The pointer identifies
    /// the clicked display even when AppKit reports the button on a different one.
    /// A conventional or disabled display keeps the normal MacSpaces menu.
    @discardableResult
    func toggleFromMenu(on screen: NSScreen? = nil) -> Bool {
        guard !isDisplayTransitionActive,
              let target = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? screen,
              let entry = entries.first(where: { $0.screen.frame == target.frame }),
              entry.viewModel.geometry.isIsland else { return false }
        if entry.viewModel.state == .expanded {
            entry.viewModel.collapse()
        } else {
            entry.viewModel.expand()
            entry.window.makeKeyAndOrderFront(nil)
        }
        return true
    }

    /// Observe only while the selected built-in panel is closed. Global events
    /// are copies, and local events continue to their original recipient.
    private func updateIslandSwipe() {
        stopIslandSwipe()
        guard settings.islandSwipeEnabled, !isDisplayTransitionActive, !isHiddenForApp,
              let entry = entries.first(where: { $0.viewModel.geometry.isIsland }),
              entry.viewModel.state == .collapsed,
              let swipe = IslandSwipe(geometry: entry.viewModel.geometry, screen: entry.screen.frame) else { return }
        islandSwipe = swipe
        swipeTarget = entry
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .scrollWheel, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.observeIslandEvent(event)
        }) { islandMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.observeIslandEvent(event)
            return event
        }) { islandMonitors.append(local) }
    }

    private func stopIslandSwipe() {
        swipeRequest?.cancel()
        swipeRequest = nil
        islandMonitors.forEach { NSEvent.removeMonitor($0) }
        islandMonitors.removeAll()
        islandSwipe = nil
        swipeTarget = nil
    }

    private func observeIslandEvent(_ event: NSEvent) {
        guard let entry = swipeTarget else { return }
        let model = entry.viewModel
        let point = model.pointerLocation()
        let recognized: Bool
        switch event.type {
        case .mouseMoved:
            recognized = islandSwipe?.move(to: point, at: event.timestamp) == true
        case .scrollWheel:
            recognized = islandSwipe?.scroll(at: point, time: event.timestamp, phase: event.phase,
                precise: event.hasPreciseScrollingDeltas, momentum: !event.momentumPhase.isEmpty,
                inverted: event.isDirectionInvertedFromDevice, dx: event.scrollingDeltaX, dy: event.scrollingDeltaY) == true
        default:
            islandSwipe?.reset()
            swipeRequest?.cancel()
            return
        }
        guard recognized, model.state == .collapsed, NSEvent.pressedMouseButtons == 0 else { return }
        swipeRequest?.cancel()
        swipeRequest = Task { @MainActor [weak self] in
            let blocked = await MissionControl.isActive()
            guard let self, !Task.isCancelled, !blocked, !self.isHiddenForApp, !self.isDisplayTransitionActive,
                  self.settings.islandSwipeEnabled, !self.settings.isInteractiveReorderActive,
                  self.swipeTarget?.window === entry.window, model.state == .collapsed,
                  self.islandSwipe?.contains(model.pointerLocation()) == true,
                  NSEvent.pressedMouseButtons == 0, NSApp.modalWindow == nil else { return }
            model.expand()
            entry.window.makeKeyAndOrderFront(nil)
        }
    }

    /// Traditional Nooks pin on keyboard navigation. An island's menu panel
    /// already stays open until a click outside it, unless explicitly pinned.
    func openForKeyboard(_ tab: NotchTab) {
        guard let entry = entries.first(where: { $0.screen.frame.contains(NSEvent.mouseLocation) }) ?? entries.first else { return }
        if !entry.viewModel.geometry.isIsland { entry.viewModel.isPinned = true }
        entry.viewModel.expand(to: tab)
        entry.window.makeKeyAndOrderFront(nil)
    }

    func beginWidgetLibraryDrag() {
        WidgetDragSession.shared.finish()
        guard !isHiddenForApp,
              let entry = entries.first(where: { $0.viewModel.geometry.isHardwareNotch }) ?? entries.first else { return }
        let model = entry.viewModel
        let wasPinned = model.isPinned
        model.isPinned = true
        model.pageAnchor = .center
        model.expand(to: .nook)
        entry.window.orderFrontRegardless()
        WidgetDragSession.shared.begin { [weak model] in
            guard let model, !wasPinned, model.isPinned else { return }
            model.togglePin()
        }
    }

    private func clickedOutside() {
        for entry in entries where entry.viewModel.isPageEditing {
            entry.window.makeFirstResponder(nil)
            entry.viewModel.releasePageEditing()
        }
        dismissMenuPanels()
    }

    /// Exclude the Nook's own controls, sheets, popovers and status button.
    /// A pin is an explicit request to keep the panel up across app switches.
    private func dismissMenuPanels(except target: NSWindow? = nil) {
        guard NSApp.modalWindow == nil, !settings.isInteractiveReorderActive else { return }
        for entry in entries where entry.viewModel.geometry.isIsland {
            let model = entry.viewModel
            guard model.state == .expanded, !model.isPinned, !model.isDropTargeted,
                  target !== entry.window, entry.window.attachedSheet == nil else { continue }
            model.collapse()
        }
    }

    func closeAll() {
        for entry in entries where entry.viewModel.state == .expanded { entry.viewModel.collapse() }
    }

    private func updatePresence() {
        let open = entries.contains { $0.viewModel.state == .expanded }
        if NookPresence.shared.isOpen != open { NookPresence.shared.isOpen = open }
    }

    func start() {
        Self.active = self
        rebuildWindows()
        if keyboardMonitor == nil {
            keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53, let window = event.window as? NotchWindow,
                      let model = window.owner as? NotchViewModel, model.isPinned || model.geometry.isIsland,
                      model.selectedWidget == nil, !(window.firstResponder is NSTextInputClient) else { return event }
                model.collapse()
                return nil
            }
        }
        // A blinking cursor must never trap the Nook: a click in another app means you've moved on.
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard Self.menuBarButton?.window?.frame.contains(NSEvent.mouseLocation) != true else { return }
                Task { @MainActor [weak self] in self?.clickedOutside() }
            }
        }
        // Global monitors do not see clicks in our own windows, such as Settings.
        if localClickMonitor == nil {
            localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let target = event.window, target !== Self.menuBarButton?.window,
                      target.parent == nil, target.sheetParent == nil,
                      target.canBecomeMain || target is NotchWindow else { return event }
                self?.dismissMenuPanels(except: target)
                return event
            }
        }

        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                self?.suspendWindowsForDisplayTransition()
            }
            .store(in: &cancellables)

        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.rebuildWindows()
            }
            .store(in: &cancellables)

        settings.$displayMode
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildWindows() }
            .store(in: &cancellables)

        settings.$islandSwipeEnabled
            .removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIslandSwipe() }
            .store(in: &cancellables)

        settings.$selectedDisplayIDs
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildWindows() }
            .store(in: &cancellables)

        // The pill is part of each window's geometry (Settings → Appearance → Closed Notch).
        settings.$notchlessHint.removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildWindows() }
            .store(in: &cancellables)

        // Prepare the current scene at launch/theme change, while the Nook is closed.
        ThemeStore.shared.$family
            .sink { family in MotifImages.shared.prepare(family.motif) }
            .store(in: &cancellables)

        // New screenshots join the Tray (when turned on) and show beside the notch.
        ScreenshotWatcher.shared.onCapture = { [weak self] url in self?.shelf.add(url: url) }
        ScreenshotWatcher.shared.start()

        // In front of apps the user chose (games, presentations), the Nook steps away.
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyHiddenApps() }
            .store(in: &cancellables)
        settings.$hiddenInApps
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.applyHiddenApps() } }
            .store(in: &cancellables)

        settings.objectWillChange
            .debounce(for: .milliseconds(40), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard self?.settings.isInteractiveReorderActive == false,
                      self?.isDisplayTransitionActive == false else { return }
                self?.updateWindowFrames()
            }
            .store(in: &cancellables)
    }

    func stop() {
        stopIslandSwipe()
        if let keyboardMonitor { NSEvent.removeMonitor(keyboardMonitor); self.keyboardMonitor = nil }
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor); self.outsideClickMonitor = nil }
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor); self.localClickMonitor = nil }
        settings.cancelInteractiveReorder()
        cancellables.removeAll()
        entries.forEach { $0.viewModel.endAppPresentation(); $0.window.close() }
        entries.removeAll()
        presenceWatchers.removeAll()
        updatePresence()
        isDisplayTransitionActive = false
        ScreenshotWatcher.shared.stop()
        // No windows left, so no anchor: the agent bubble goes with the Nook.
        AgentPopout.shared.refresh()
    }

    /// macOS briefly reports intermediate global coordinates while displays
    /// are being attached, detached, mirrored, or rearranged. Keeping the
    /// status-level panel visible during that interval lets AppKit visibly
    /// migrate it across the desktop. Hide it immediately and rebuild only
    /// after the display topology has settled.
    private func suspendWindowsForDisplayTransition() {
        guard !isDisplayTransitionActive else { return }
        stopIslandSwipe()
        isDisplayTransitionActive = true
        settings.cancelInteractiveReorder()
        entries.forEach { $0.viewModel.endAppPresentation(); $0.window.orderOut(nil) }
    }

    private func rebuildWindows() {
        let hadClosedActivities = hasClosedActivityDisplay
        settings.cancelInteractiveReorder()
        entries.forEach { $0.viewModel.endAppPresentation(); $0.window.close() }
        entries.removeAll()
        presenceWatchers.removeAll()

        let screens = DisplayTargeting.screens(
            mode: settings.displayMode,
            selectedIDs: settings.selectedDisplayIDs,
            preferBuiltIn: true
        )

        // Decided before any window is ordered front: an excluded app may already be
        // frontmost at launch or after a display change.
        isHiddenForApp = HiddenApps.hides(frontmost: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                                          hiddenIn: settings.hiddenInApps)
        AgentPopout.shared.setHiddenForApp(isHiddenForApp)
        for screen in screens {
            let entry = makeWindow(for: screen)
            entries.append(entry)
            // `state` publishes before it changes, so read it on the next turn.
            entry.viewModel.$state
                .removeDuplicates().dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.updatePresence()
                    if entry.viewModel.geometry.isIsland { self?.updateIslandSwipe() }
                    AgentPopout.shared.refresh()
                }
                .store(in: &presenceWatchers)
        }
        updatePresence()
        isDisplayTransitionActive = false
        updateIslandSwipe()
        if hasClosedActivityDisplay != hadClosedActivities { activityDisplaysDidChange?() }
        AgentPopout.shared.refresh()
    }

    private func makeWindow(for screen: NSScreen) -> Entry {
        let geometry = NotchGeometry.detect(on: screen)
        let viewModel = NotchViewModel(geometry: geometry,
                                       availableWidth: screen.frame.width,
                                       settings: settings,
                                       shelf: shelf,
                                       nowPlaying: nowPlaying,
                                       powerMonitor: powerMonitor,
                                       timerService: timerService,
                                       bluetoothMonitor: bluetoothMonitor,
                                       systemActivityMonitor: systemActivityMonitor,
                                       lyrics: lyrics)
        viewModel.screenFrame = screen.frame
        viewModel.displayIdentifier = SpacesMonitor.identifier(of: screen)

        let frame = windowFrame(for: viewModel, on: screen)

        let window = NotchWindow(contentRect: frame)
        window.owner = viewModel
        let root = NotchContainerView(viewModel: viewModel)
        window.installNookContent(NotchHostingView(
            rootView: root,
            interactiveSize: { [weak viewModel] in
                guard let viewModel else { return .zero }
                return viewModel.state == .expanded
                    ? viewModel.expandedInteractiveSize
                    : viewModel.collapsedInteractiveSize
            },
            interactiveOffset: { [weak viewModel] in
                guard let viewModel, viewModel.state != .expanded else { return 0 }
                return viewModel.collapsedContentOffset
            },
            topCameraClearance: { [weak viewModel] in
                guard let viewModel, viewModel.state == .expanded else { return .zero }
                return viewModel.geometry.expandedShoulderClearance
            },
            fileDragActivationSize: { [weak viewModel] in
                guard let viewModel else { return .zero }
                if viewModel.state == .expanded {
                    return viewModel.expandedInteractiveSize
                }
                guard !viewModel.geometry.isIsland, viewModel.settings.openTrayOnFileDrag else { return .zero }
                // A small drag-only margin around the closed notch. Drags that
                // merely pass along the top of the screen stay with the app
                // underneath; ordinary pointer events always pass through.
                let collapsed = viewModel.collapsedInteractiveSize
                return CGSize(
                    width: collapsed.width + 60,
                    height: collapsed.height + 28
                )
            },
            fileDragEntered: { [weak viewModel] in
                viewModel?.fileDragEntered()
            },
            fileDragExited: { [weak viewModel] in
                viewModel?.fileDragExited()
            },
            fileURLsDropped: { [weak viewModel] urls in
                guard let viewModel, !urls.isEmpty else { return false }
                viewModel.acceptFileDrop(urls)
                return true
            },
            widgetDataDropped: { [weak viewModel] data in
                guard let viewModel, let kind = NookWidgetTransfer.decode(data) else { return false }
                viewModel.expand(to: .nook)
                withAnimation(Design.spring()) { viewModel.settings.setEnabled(true, for: kind) }
                viewModel.selectedWidget = kind
                WidgetDragSession.shared.finish()
                return true
            }
        ))
        window.setFrame(frame, display: true)
        // An island has no closed window at all. Only an explicit open orders
        // the panel in, so no transparent mouse or drag target remains behind.
        if !isHiddenForApp, !geometry.isIsland { window.orderFrontRegardless() }
        // A closed Nook must not keep the keyboard (the Terminal and Notes take
        // it). Reordering hands key status back to the active app's window. In front
        // of an excluded app (opened from the keyboard) it steps away again instead.
        viewModel.$state.removeDuplicates().dropFirst()
            .sink { [weak self, weak window] state in
                let hidden = geometry.isIsland || self?.isHiddenForApp == true
                guard state == .collapsed, let window, hidden || window.isKeyWindow else { return }
                window.makeFirstResponder(nil)
                window.orderOut(nil)
                if !hidden { window.orderFrontRegardless() }
            }
            .store(in: &presenceWatchers)
        return Entry(window: window, viewModel: viewModel, screen: screen)
    }

    private var isHiddenForApp = false

    private func applyHiddenApps() {
        let hide = HiddenApps.hides(frontmost: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                                    hiddenIn: settings.hiddenInApps)
        guard hide != isHiddenForApp, !isDisplayTransitionActive else { return }
        isHiddenForApp = hide
        updateIslandSwipe()
        AgentPopout.shared.setHiddenForApp(hide)
        for entry in entries {
            if hide {
                // Not just the state: a pin or a pending hover mustn't survive being hidden.
                entry.viewModel.collapse()
                entry.window.orderOut(nil)
            } else if !entry.viewModel.geometry.isIsland || entry.viewModel.state == .expanded {
                entry.window.orderFrontRegardless()
            }
        }
    }

    /// The closed notch gained or lost an activity: the window and the agent bubble
    /// follow its new edge.
    func closedLanesChanged() {
        guard !isDisplayTransitionActive else { return }
        updateWindowFrames()
        AgentPopout.shared.refresh()
    }

    private func updateWindowFrames() {
        for entry in entries {
            let frame = windowFrame(for: entry.viewModel, on: entry.screen)
            if entry.window.frame != frame {
                entry.window.setFrame(frame, display: true, animate: false)
            }
        }
    }

    /// How far the dock's shadow reaches below it: radius 6, offset 3 down (`NotchHeaderView`).
    private static let dockShadowRoom: CGFloat = 9

    private func windowFrame(for viewModel: NotchViewModel, on screen: NSScreen) -> NSRect {
        // Reserve every app page so navigation never clips a larger page or
        // moves the host window while the user is interacting with the dock.
        let pageSizes = NotchTab.allCases.map {
            NotchViewModel.fittedSize(widgets: settings.widgets, tab: $0,
                geometry: viewModel.geometry, availableWidth: screen.frame.width)
        }
        let surfaceWidth = max(pageSizes.map(\.width).max() ?? 0, viewModel.closedCameraGap + 2 * viewModel.collapsedActivityLaneWidth)
        let surfaceHeight = max(pageSizes.map(\.height).max() ?? 0, viewModel.collapsedSize.height)
        let width = surfaceWidth + 52
        // Room below for the dock as the Stats bar pushes it down, and its shadow.
        let height = surfaceHeight + MusicStatsCaptionBar.panelGrowth + Self.dockShadowRoom
        return NSRect(
            x: screen.frame.midX - width / 2,
            y: screen.frame.maxY - viewModel.geometry.windowTopOffset - height,
            width: width,
            height: height
        )
    }
}
