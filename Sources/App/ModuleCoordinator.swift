import Foundation
import Combine

/// Owns the Nook and reconciles only the services its active profile needs.
@MainActor
final class ModuleCoordinator {
    private let settings = AppSettings.shared
    private let nookSettings = NookSettings.shared
    private var notchManager: NotchManager?
    private var cancellables: Set<AnyCancellable> = []

    func start() {
        AgentPowerAlert.shared.observe(AppServices.shared.powerMonitor)
        LidClosedAwake.shared.observe(AppServices.shared.powerMonitor)
        apply()
        settings.$notchEnabled.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apply() }.store(in: &cancellables)
        // The low-battery cutoff needs the power monitor; `isEnabled` is read back after launch.
        LidClosedAwake.shared.$isEnabled.removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyServiceDemand() }.store(in: &cancellables)
        nookSettings.objectWillChange.debounce(for: .milliseconds(60), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard self?.nookSettings.isInteractiveReorderActive == false else { return }
                DispatchQueue.main.async { self?.applyServiceDemand() }
            }.store(in: &cancellables)
    }
    private func apply() {
        // Resolve which displays actually have a closed surface before starting
        // monitors whose only consumer would be an activity beside that surface.
        if settings.notchEnabled {
            if notchManager == nil {
                let manager = NotchManager()
                notchManager = manager
                manager.start()
                manager.activityDisplaysDidChange = { [weak self] in self?.applyServiceDemand() }
            }
        } else { notchManager?.stop(); notchManager = nil }
        applyServiceDemand()
    }
    private func applyServiceDemand() {
        AppServices.shared.reconcileDemand(app: settings, nook: nookSettings)
    }
}
