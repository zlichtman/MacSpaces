import Foundation

/// GitHub's contribution calendar from synthetic HTML, and dev-server commands (no real logs or network).
@main enum CodingChecks {
    @MainActor static func main() {
        // A year of calendar cells with tooltips: levels, counts, the total, streaks and months.
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; formatter.locale = Locale(identifier: "en_US_POSIX")
        let today = Calendar.current.startOfDay(for: Date())
        var html = "<h2>1,234 contributions\n in the last year</h2>"
        for offset in (0..<200).reversed() {
            let date = formatter.string(from: Calendar.current.date(byAdding: .day, value: -offset, to: today)!)
            let count = offset < 3 ? 2 : 0
            html += "<td data-date=\"\(date)\" id=\"c\(offset)\" data-level=\"\(count > 0 ? 1 : 0)\"></td>"
            html += "<tool-tip for=\"c\(offset)\">\(count) contributions on \(date)</tool-tip>"
        }
        guard let calendar = CodingStats.parseContributions(html) else { preconditionFailure("A synthetic calendar parses") }
        precondition(calendar.total == 1_234 && calendar.days.count == 200, "Total and days: \(calendar.total), \(calendar.days.count)")
        precondition(calendar.counts[formatter.string(from: today)] == 2, "Counts come from the tooltips")
        let stats = calendar.stats(today: today)
        precondition(stats.currentStreak == 3 && stats.longestStreak == 3 && stats.activeDays == 3, "Streaks: \(stats)")
        precondition(stats.months.count == 12 && stats.monthTotals.reduce(0, +) == 6, "Twelve months holding every contribution")
        precondition(CodingStats.parseContributions("<p>No calendar</p>") == nil, "A page without a calendar gives none")

        // Servers' empty state offers dev-server commands from the shell's history.
        for line in ["npm run dev", "pnpm dev", "yarn start", "bun run dev", "npm run dev:web", "cd site && npm run dev",
                     "PORT=4000 npm start", "npx vite", "next dev", "python3 -m http.server 8000", "python manage.py runserver",
                     "flask run", "uvicorn app:main --reload", "bin/rails server", "rails s", "hugo server", "bundle exec jekyll serve",
                     "php -S localhost:8000", "php artisan serve", "deno task dev", "make dev"] {
            precondition(DevServers.isStartCommand(line), "A dev server command: \(line)")
        }
        for line in ["git status", "npm install", "npm test", "yarn build", "ls -la", "python3 script.py", "rails console",
                     "brew upgrade", "make", "cd dev", "echo npm run dev && ls", ""] {
            precondition(!DevServers.isStartCommand(line), "Not a dev server command: \(line)")
        }
        let history = ["npm run dev", "git status", "hugo server", "npm run dev", "flask run", "vite", "ls"]
        precondition(DevServers.startCommands(in: history) == ["vite", "flask run", "npm run dev"], "Newest first, each once, three at most")
        precondition(DevServers.startCommands(in: ["ls", "git status"]).isEmpty)
        print("Coding checks passed: the GitHub contribution calendar (total, tooltip counts, streaks, months) and dev-server commands from history. Synthetic data only.")
    }
}
