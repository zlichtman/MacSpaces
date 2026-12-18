import AppKit
import Combine
import Foundation
import Sparkle

/// MacSpaces' updates, by Sparkle: it reads the appcast at `SUFeedURL` (`Info.plist`), checks each
/// download against `SUPublicEDKey` and MacSpaces' code signature, and installs. Automatic checks
/// (hourly) and automatic downloads are on (`SUEnableAutomaticChecks`, `SUAutomaticallyUpdate`).
///
/// MacSpaces adds three things: a downloaded update installs and relaunches at once rather than
/// waiting for a quit (a menu-bar app runs for days); while an update waits for the user, the
/// menu-bar icon carries a dot and "Update to MacSpaces X" leads the menu; and the old updater's
/// saved choices carry over once (`migrateOldChoices`).
@MainActor
final class UpdateService: NSObject, ObservableObject {
    static let shared = UpdateService()

    /// The version of an update Sparkle found on a scheduled check and is waiting to show or install.
    @Published private(set) var pendingVersion: String?

    private var controller: SPUStandardUpdaterController?

    /// The old updater's switches. Read once, so a choice made there is Sparkle's from then on.
    private static let oldAutomaticCheckKey = "updates.automaticallyCheck"
    private static let oldAutomaticInstallKey = "updates.automaticallyInstall"
    private static let migratedKey = "updates.sparkleMigrated"

    private override init() { super.init() }

    /// Starts Sparkle's scheduled checks. Isolated QA and demo builds, and builds without a feed and
    /// a key, never update themselves.
    func start() {
        guard controller == nil, Bundle.main.bundleIdentifier == "dev.opensource.MacSpaces", Self.isConfigured else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        Self.migrateOldChoices(into: controller.updater)
        controller.startUpdater()
    }

    static var isConfigured: Bool {
        let info = Bundle.main.infoDictionary
        let feed = info?["SUFeedURL"] as? String ?? "", key = info?["SUPublicEDKey"] as? String ?? ""
        return feed.hasPrefix("https://") && !key.isEmpty
    }

    /// An update never changes a user's settings: someone who turned off automatic checks or
    /// automatic installs in the old updater keeps that in Sparkle. Unset keys were on (the old
    /// defaults), which is what `Info.plist` gives Sparkle, so nothing is written for them.
    private static func migrateOldChoices(into updater: SPUUpdater) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: migratedKey) else { return }
        if defaults.object(forKey: oldAutomaticCheckKey) as? Bool == false { updater.automaticallyChecksForUpdates = false }
        if defaults.object(forKey: oldAutomaticInstallKey) as? Bool == false { updater.automaticallyDownloadsUpdates = false }
        defaults.set(true, forKey: migratedKey)
    }

    var canCheckForUpdates: Bool { controller?.updater.canCheckForUpdates ?? false }

    /// The standard check, with Sparkle's own window. It also brings forward an update that waits.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    var hasPendingUpdate: Bool { pendingVersion != nil }
}

extension UpdateService: SPUUpdaterDelegate {
    /// A downloaded update installs and relaunches at once, without waiting for MacSpaces to quit,
    /// as the old updater's automatic installs did (owner).
    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                             immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        immediateInstallHandler()
        return true
    }
}

extension UpdateService: SPUStandardUserDriverDelegate {
    /// A menu-bar app: a scheduled update is shown gently (the dot and the menu item) as well as by
    /// Sparkle's own notice.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        let version = update.displayVersionString
        let userInitiated = state.userInitiated
        Task { @MainActor in
            UpdateService.shared.pendingVersion = userInitiated ? nil : version
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        Task { @MainActor in UpdateService.shared.pendingVersion = nil }
    }
}
