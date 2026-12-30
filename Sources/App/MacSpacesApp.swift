import SwiftUI
import Combine

@main
struct MacSpacesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var launcher = NookMenuBar.shared

    var body: some Scene {
        MenuBarExtra(isInserted: .constant(!launcher.hasIsland)) {
            MenuBarMenu()
        } label: {
            MenuBarIcon()
        }
    }
}

/// The menu-bar icon, with a dot at its corner while an update waits (owner, 4.03).
private struct MenuBarIcon: View {
    @ObservedObject private var updater = UpdateService.shared

    var body: some View {
        if updater.hasPendingUpdate {
            Image(nsImage: Self.badged).accessibilityLabel("MacSpaces, update available")
        } else {
            Image(systemName: "macbook.gen2").accessibilityLabel("MacSpaces")
        }
    }

    /// The same symbol with a filled dot top right, drawn as a template so it follows the menu bar.
    static let badged: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let symbol = NSImage(systemSymbolName: "macbook.gen2", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) ?? NSImage()
        let size = NSSize(width: symbol.size.width + 4, height: max(symbol.size.height, 16))
        let image = NSImage(size: size, flipped: false) { _ in
            symbol.draw(at: NSPoint(x: 0, y: (size.height - symbol.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: size.width - 7, y: size.height - 7, width: 7, height: 7)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// On conventional Macs SwiftUI owns the original menu. An island Mac uses one
/// status button for both the Nook and the same menu, including the update badge.
@MainActor
final class NookMenuBar: NSObject, ObservableObject {
    static let shared = NookMenuBar()
    static let isPreview = Bundle.main.bundleIdentifier == "dev.opensource.MacSpaces.MenuPreview"
    // Choose the scene before SwiftUI inserts a menu. The AppKit button itself
    // waits until launch has finished, after the duplicate-instance and QA guards.
    @Published private(set) var hasIsland: Bool = {
        guard #available(macOS 14.4, *) else { return false }
        return NSScreen.screens.contains { NotchGeometry.detect(on: $0).isIsland }
    }()
    @Published private(set) var hasOtherScreen = false
    private var item: NSStatusItem?
    private var observers = Set<AnyCancellable>()

    func start() {
        guard #available(macOS 14.4, *) else { return }
        refreshDisplays()
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshDisplays() }
            .store(in: &observers)
        UpdateService.shared.$pendingVersion.removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcon() }
            .store(in: &observers)
    }

    @available(macOS 14.4, *)
    private func refreshDisplays() {
        let screens = NSScreen.screens.map { NotchGeometry.detect(on: $0) }
        guard !screens.isEmpty else { return }
        let island = screens.contains { $0.isIsland }
        let other = screens.contains { !$0.isIsland }
        if other != hasOtherScreen { hasOtherScreen = other }
        if island, item == nil {
            let entry = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            guard let button = entry.button else {
                NSStatusBar.system.removeStatusItem(entry)
                hasIsland = false
                return
            }
            item = entry
            NotchManager.menuBarButton = button
            button.target = self
            button.action = #selector(activate(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            if Self.isPreview {
                button.title = " Preview"
                button.imagePosition = .imageLeading
            }
            updateIcon()
        } else if !island, let item {
            NotchManager.menuBarButton = nil
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
        if island != hasIsland { hasIsland = island }
    }

    private func updateIcon() {
        guard let button = item?.button else { return }
        let pending = UpdateService.shared.hasPendingUpdate
        let name = Self.isPreview ? "MacSpaces Preview" : "MacSpaces"
        button.image = pending ? MenuBarIcon.badged : NSImage(systemSymbolName: "macbook.gen2", accessibilityDescription: name)
        button.setAccessibilityLabel(pending ? name + ", update available" : name)
        button.toolTip = name + " · Click for Nook, right-click for the menu"
    }

    @available(macOS 14.4, *)
    @objc private func activate(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if !secondary, NotchManager.active?.toggleFromMenu(on: button.window?.screen) == true { return }
        // Right-click, Control-click, a disabled Nook, or an external screen.
        let menu = NSHostingMenu(rootView: MenuBarMenu())
        button.highlight(true)
        defer { button.highlight(false) }
        let y = button.isFlipped ? button.bounds.maxY + 4 : button.bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: y), in: button)
    }
}

/// Only what can't be reached from the Nook itself (owner, 2.100).
private struct MenuBarMenu: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var keys = NookHotKeys.shared
    @ObservedObject private var presence = NookPresence.shared
    @ObservedObject private var updater = UpdateService.shared
    @ObservedObject private var tape = TapeFeature.shared

    var body: some View {
        // A waiting update is the first item, one click to install (owner, 4.03).
        if let version = updater.pendingVersion {
            Button("Update to MacSpaces \(version)") { updater.checkForUpdates() }
            Divider()
        }
        // A classic Nook opened from the menu stays pinned.
        if presence.isOpen {
            Button("Close Nook") { NotchManager.active?.closeAll() }
        } else {
            Button("Open Nook") { NookCommands.open(.nook) }
        }
        findAction
        Toggle("Enable Nook", isOn: $settings.notchEnabled)
        Menu("File Converter") {
            Toggle("Convert by Shift-Dragging", isOn: $settings.fileConverterEnabled)
            Button("Open File Tools") { FileToolsModel.shared.open() }
        }
        Button("File Baskets") { BasketWindowController.shared.show() }
        // Tape: windows side by side. Turning it on asks for Accessibility, never before.
        Toggle("Tape", isOn: Binding(get: { tape.isOn }, set: { tape.setOn($0) }))
            .disabled(tape.isTurningOff)

        Divider()

        Button("Settings") {
            SettingsWindowController.shared.show()
        }
        .keyboardShortcut(",")
        Button("How to Use MacSpaces") { WelcomeGuide.shared.show() }

        Divider()

        // Sparkle's standard check, in its own window. No ellipsis in this menu (AGENTS.md).
        if !NookMenuBar.isPreview {
            Button("Check for Updates") { updater.checkForUpdates() }

            Divider()
        }

        Button(NookMenuBar.isPreview ? "Quit MacSpaces Preview" : "Quit MacSpaces") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    /// Shows the Find Action hot key beside it, when one is set.
    @ViewBuilder private var findAction: some View {
        switch keys.shortcut {
        case .controlOptionSpace:
            Button("Find Action") { ActionSearchWindow.shared.show() }.keyboardShortcut(.space, modifiers: [.control, .option])
        case .controlOptionCommandSpace:
            Button("Find Action") { ActionSearchWindow.shared.show() }.keyboardShortcut(.space, modifiers: [.control, .option, .command])
        case .off:
            Button("Find Action") { ActionSearchWindow.shared.show() }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let showSettingsNotification = Notification.Name(
        (Bundle.main.bundleIdentifier ?? "dev.opensource.MacSpaces") + ".showSettings"
    )

    private var moduleCoordinator: ModuleCoordinator?
    private var isDuplicateInstance = false
    private var showSettingsObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
#if DEBUG
        if ProcessInfo.processInfo.environment["MACSPACES_VISUAL_QA"] == "1" {
            return
        }
#endif
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else { return }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let otherInstance = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter {
                $0.processIdentifier < currentPID && !$0.isTerminated
            }
            .min { $0.processIdentifier < $1.processIdentifier }

        guard let otherInstance else { return }
        isDuplicateInstance = true
        DistributedNotificationCenter.default().postNotificationName(
            Self.showSettingsNotification,
            object: nil,
            deliverImmediately: true
        )
        otherInstance.activate(options: [.activateAllWindows])
        NSApp.terminate(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !isDuplicateInstance else { return }
        NSApp.setActivationPolicy(.accessory)

#if DEBUG
        if AppearanceQAHarness.captureIfRequested() { return }
        if FeatureQAHarness.captureIfRequested() { return }
        if WebsiteDemoCapture.captureIfRequested() { return }
        if VisualQAHarness.captureIfRequested() {
            return
        }
#endif

        // Before anything below saves a setting, so a copy that has run before is told apart.
        WelcomeGuide.noteInstall()
        NookMenuBar.shared.start()
        // A new install's agent starts in Noir; an existing one keeps its colours.
        AgentColours.startNewInstall()
        moduleCoordinator = ModuleCoordinator()
        moduleCoordinator?.start()
        // The local trial has its own settings. Leave login items, system-wide
        // shortcuts, background jobs and the installed copy's services alone.
        if NookMenuBar.isPreview { return }
        TimerFocus.migrateOldSession()
        WispCharacter.migrateGlass()
        WispKeys.removeCodexKey()
        _ = TimerFocus.shared
        UpdateService.shared.start()
        InstallCount.shared.start()
        BasketWindowController.shared.restoreOpenBaskets()
        ConverterWheel.shared.setEnabled(AppSettings.shared.fileConverterEnabled)
        ClipboardPopup.shared.registerShortcut()
        NookHotKeys.shared.register()
        CompletedDownloads.shared.restore()
        FolioWatchedFolders.shared.start()
        NSApp.servicesProvider = MacSpacesFileServices.shared
        AgentPopout.shared.start()
        SpotifyLibrary.shared.startWeekly()
        // After NookHotKeys, whose shortcuts win over Tape's.
        TapeFeature.shared.startAtLaunch()
        StatusIconFeature.shared.startAtLaunch()
        // A moment after launch, so reading the notes for today's timed to-dos never slows it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { TodoNudges.shared.start(notes: AppServices.shared.notes) }
        WelcomeGuide.shared.showIfNew()

        showSettingsObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.showSettingsNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                SettingsWindowController.shared.show()
            }
        }

        let launchEvent = NSAppleEventManager.shared().currentAppleEvent
        let launchedAtLogin = launchEvent?.attributeDescriptor(
            forKeyword: AEKeyword(keyAELaunchedAsLogInItem)
        ) != nil
        if !launchedAtLogin {
            DispatchQueue.main.async {
                SettingsWindowController.shared.show()
            }
        }
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        if NookMenuBar.isPreview { return true }
        DispatchQueue.main.async {
            SettingsWindowController.shared.show()
        }
        return true
    }

    /// With Tape on, windows go back to where they were before quitting (at most 9 s).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isDuplicateInstance, TapeFeature.shared.needsStopBeforeQuit else { return .terminateNow }
        TapeFeature.shared.stopForQuit { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let showSettingsObserver {
            DistributedNotificationCenter.default().removeObserver(showSettingsObserver)
        }
        // A duplicate instance read nothing of its own, so it has nothing to write.
        guard !isDuplicateInstance else { return }
        NookSettings.shared.flushPersistence()
        ConverterJobs.shared.cancelAll()
        guard !NookMenuBar.isPreview else { return }
        FileConverter.abandonUnfinishedJobs()
        // "Agents keep running" doesn't outlive MacSpaces (through the helper; no prompt).
        LidClosedAwake.shared.turnOffForQuit()
        TimerFocus.releaseFocusForQuit()
    }
}
