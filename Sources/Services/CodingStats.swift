import Combine
import Foundation

/// The Terminal page's GitHub tab: your public GitHub contribution calendar, read
/// without a token, only while the tab shows.
@MainActor
final class CodingStats: ObservableObject {
    static let shared = CodingStats()

    @Published private(set) var contributions: ContributionCalendar? {
        // Worked out once per fetch, not on every redraw of the GitHub tab.
        didSet { if contributions != oldValue { contributionStats = contributions?.stats() } }
    }
    @Published private(set) var contributionStats: ContributionCalendar.Stats?
    /// Why there's no calendar: an unknown account, or GitHub out of reach.
    @Published private(set) var contributionsProblem: String?
    @Published var githubUser: String {
        didSet {
            guard githubUser != oldValue else { return }
            UserDefaults.standard.set(githubUser, forKey: "coding.githubUser")
            // The old account's calendar goes at once; the new one loads once typing pauses,
            // not for every partial name.
            contributions = nil
            contributionsProblem = nil
            contributionsFetched = .distantPast
            pendingFetch?.cancel()
            pendingFetch = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 800_000_000)
                guard !Task.isCancelled else { return }
                self?.refreshContributions()
            }
        }
    }
    private var pendingFetch: Task<Void, Never>?

    /// github.com is contacted only while the GitHub tab shows: at once, then a check each
    /// minute (`refreshContributions` fetches at most hourly, or five minutes after a failure).
    var gitHubShowing = false {
        didSet {
            guard gitHubShowing != oldValue else { return }
            timer?.invalidate(); timer = nil
            guard gitHubShowing else { return }
            refreshContributions()
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.refreshContributions() }
            }
            // Common modes keep it firing while a menu is open or a drag is tracking.
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }
    private var timer: Timer?
    private var contributionsFetched = Date.distantPast

    init() {
        githubUser = UserDefaults.standard.string(forKey: "coding.githubUser") ?? Self.ghUser() ?? ""
    }

#if DEBUG
    /// QA captures: a synthetic year, never the user's GitHub.
    func preview() {
        previewing = true
        let today = Calendar.current.startOfDay(for: Date())
        var days: [(String, Int)] = []
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
        for offset in (0..<364).reversed() {
            let day = Calendar.current.date(byAdding: .day, value: -offset, to: today)!
            days.append((formatter.string(from: day), offset > 230 ? 0 : (offset * 7 + offset / 3) % 5))
        }
        var counts: [String: Int] = [:]
        for (index, day) in days.enumerated() where day.1 > 0 { counts[day.0] = day.1 * 4 + index % 7 }
        contributions = ContributionCalendar(total: 1_860, days: days, counts: counts)
        githubUser = "octocat"
    }
    /// QA captures of the empty tab: no account.
    func previewEmpty() {
        previewing = true
        githubUser = ""
        contributions = nil
        contributionsProblem = nil
        pendingFetch?.cancel()
    }
    private var previewing = false
#else
    private let previewing = false
#endif

    // MARK: GitHub

    struct ContributionCalendar: Equatable {
        let total: Int
        /// (date, level 0–4) for each day, oldest first.
        let days: [(String, Int)]
        /// Contributions per day (yyyy-MM-dd), from the calendar's tooltips.
        var counts: [String: Int] = [:]
        static func == (a: Self, b: Self) -> Bool {
            a.total == b.total && a.days.map(\.0) == b.days.map(\.0) && a.days.map(\.1) == b.days.map(\.1) && a.counts == b.counts
        }

        struct Stats: Equatable {
            var currentStreak = 0, longestStreak = 0, thisWeek = 0, activeDays = 0
            var bestDay: String?
            var bestDayCount = 0
            var busiestWeekday: String?
            /// The last twelve months, oldest first: (short month name, contributions).
            var months: [String] = []
            var monthTotals: [Int] = []
        }

        /// Streaks, this week, the best day and weekday, and monthly totals.
        func stats(today: Date = Date(), calendar: Calendar = .current) -> Stats {
            let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; formatter.locale = Locale(identifier: "en_US_POSIX")
            func count(_ day: (String, Int)) -> Int { counts[day.0] ?? (day.1 > 0 ? day.1 : 0) }
            var stats = Stats()
            var run = 0
            for day in days {
                if count(day) > 0 { run += 1; stats.activeDays += 1; stats.longestStreak = max(stats.longestStreak, run) } else { run = 0 }
            }
            // The current streak counts back from today (or yesterday, if today is still empty).
            let todayKey = formatter.string(from: today)
            var recent = days.filter { $0.0 <= todayKey }
            if let last = recent.last, last.0 == todayKey, count(last) == 0 { recent.removeLast() }
            for day in recent.reversed() { if count(day) > 0 { stats.currentStreak += 1 } else { break } }
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
            var weekdays = [Int](repeating: 0, count: 7)
            var monthTotals: [String: Int] = [:]
            for day in days {
                guard let date = formatter.date(from: day.0), !counts.isEmpty || day.1 > 0 else { continue }
                let value = count(day)
                if date >= weekStart && date <= today { stats.thisWeek += value }
                weekdays[calendar.component(.weekday, from: date) - 1] += value
                monthTotals[String(day.0.prefix(7)), default: 0] += value
                if value > stats.bestDayCount { stats.bestDayCount = value; stats.bestDay = day.0 }
            }
            if let best = weekdays.indices.max(by: { weekdays[$0] < weekdays[$1] }), weekdays[best] > 0 {
                stats.busiestWeekday = calendar.weekdaySymbols[best]
            }
            for offset in (0..<12).reversed() {
                guard let month = calendar.date(byAdding: .month, value: -offset, to: today) else { continue }
                let key = String(formatter.string(from: month).prefix(7))
                stats.months.append(calendar.shortMonthSymbols[calendar.component(.month, from: month) - 1])
                stats.monthTotals.append(monthTotals[key] ?? 0)
            }
            return stats
        }
    }

    /// Reads the public calendar (the same as on your profile; no token) at most hourly.
    func refreshContributions() {
        guard !previewing else { return }
        let user = githubUser.trimmingCharacters(in: .whitespaces)
        guard !user.isEmpty, Date().timeIntervalSince(contributionsFetched) > 3600 else { return }
        contributionsFetched = Date()
        Task.detached(priority: .utility) {
            guard let encoded = user.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "https://github.com/users/\(encoded)/contributions") else { return }
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.setValue("MacSpaces", forHTTPHeaderField: "User-Agent")
            let response = try? await URLSession.shared.data(for: request)
            let status = (response?.1 as? HTTPURLResponse)?.statusCode
            let calendar = response.flatMap { status == 200 ? Self.parseContributions(String(decoding: $0.0, as: UTF8.self)) : nil }
            await MainActor.run {
                // A reply for a name that has since changed is dropped.
                guard self.githubUser.trimmingCharacters(in: .whitespaces) == user else { return }
                self.contributions = calendar
                if calendar != nil {
                    self.contributionsProblem = nil
                } else {
                    self.contributionsProblem = status == 404 ? "No GitHub account named @\(user)"
                        : response == nil ? "Couldn't reach GitHub. Trying again shortly."
                        : "Couldn't read @\(user)'s contributions. Trying again shortly."
                    // Try again in five minutes rather than an hour; a wrong name waits for a new one.
                    if status != 404 { self.contributionsFetched = Date().addingTimeInterval(-3300) }
                }
            }
        }
    }

    nonisolated static func parseContributions(_ html: String) -> ContributionCalendar? {
        var days: [(String, Int)] = []
        let pattern = try? NSRegularExpression(pattern: #"data-date="(\d{4}-\d{2}-\d{2})"[^>]*data-level="(\d)""#)
        for match in pattern?.matches(in: html, range: NSRange(html.startIndex..., in: html)) ?? [] {
            guard let date = Range(match.range(at: 1), in: html), let level = Range(match.range(at: 2), in: html) else { continue }
            days.append((String(html[date]), Int(html[level]) ?? 0))
        }
        guard days.count > 100 else { return nil }
        days.sort { $0.0 < $1.0 }
        // Each day's count is in a tooltip tied to its cell's id.
        var dateForID: [String: String] = [:]
        let cell = try? NSRegularExpression(pattern: #"data-date="(\d{4}-\d{2}-\d{2})"[^>]*?id="([^"]+)""#)
        for match in cell?.matches(in: html, range: NSRange(html.startIndex..., in: html)) ?? [] {
            guard let date = Range(match.range(at: 1), in: html), let id = Range(match.range(at: 2), in: html) else { continue }
            dateForID[String(html[id])] = String(html[date])
        }
        var counts: [String: Int] = [:]
        let tip = try? NSRegularExpression(pattern: #"<tool-tip[^>]*?for="([^"]+)"[^>]*>([\d,]+) contributions?"#)
        for match in tip?.matches(in: html, range: NSRange(html.startIndex..., in: html)) ?? [] {
            guard let id = Range(match.range(at: 1), in: html), let number = Range(match.range(at: 2), in: html),
                  let date = dateForID[String(html[id])] else { continue }
            counts[date] = Int(html[number].replacingOccurrences(of: ",", with: ""))
        }
        let flat = html.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let total = flat.range(of: #"([\d,]+) contributions? in the last year"#, options: .regularExpression)
            .map { String(flat[$0]).components(separatedBy: " ").first?.replacingOccurrences(of: ",", with: "") ?? "0" }
            .flatMap(Int.init) ?? 0
        return ContributionCalendar(total: total, days: days, counts: counts)
    }

    /// The GitHub CLI's signed-in user, if `gh` is set up.
    nonisolated static func ghUser() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/gh/hosts.yml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("user:") {
                let name = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { return name }
            }
        }
        return nil
    }
}
