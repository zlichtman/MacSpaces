import Foundation

/// Anonymous install count: every copy sends a random ID and the version to zlichtman.com at launch,
/// about hourly while it runs and at once after an update. It has no switch (owner, 4.31); the old
/// one's saved choice, `updates.countInstall`, is no longer read. The keys keep their `updates.`
/// names from when the count rode on the old updater's checks.
@MainActor
final class InstallCount {
    static let shared = InstallCount()

    private static let installIDKey = "updates.installID"
    private static let lastCountKey = "updates.lastCount"
    private static let lastCountVersionKey = "updates.lastCountVersion"
    private static let endpoint = URL(string: "https://zlichtman.com/api/ping")!

    private var timer: Timer?

    func start() {
        // Isolated QA and demo builds are never counted.
        guard Bundle.main.bundleIdentifier == "dev.opensource.MacSpaces", timer == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            countIfDue()
        }
        // Every 15 minutes, sending once 50 have passed: a running Mac reports every 50 to 65
        // minutes, inside the site's 90-minute "live" window.
        let timer = Timer(timeInterval: 15 * 60, repeats: true) { _ in
            Task { @MainActor in InstallCount.shared.countIfDue() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The ping: a random install ID made once on this Mac and the version, nothing else. Fire and
    /// forget; the answer is ignored and a failure is tried again on the next turn. The site keeps
    /// IDs in a set, so repeats never count twice.
    private func countIfDue() {
        let defaults = UserDefaults.standard
        if let last = defaults.object(forKey: Self.lastCountKey) as? Date, Date().timeIntervalSince(last) < 50 * 60,
           defaults.string(forKey: Self.lastCountVersionKey) == version { return }
        let id = defaults.string(forKey: Self.installIDKey) ?? {
            let made = UUID().uuidString.lowercased()
            defaults.set(made, forKey: Self.installIDKey)
            return made
        }()
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["id": id, "version": version])
        defaults.set(Date(), forKey: Self.lastCountKey)
        defaults.set(version, forKey: Self.lastCountVersionKey)
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}
