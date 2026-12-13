import SwiftUI

/// The Terminal page: one tab at a time (Shell, Servers, Homebrew, Agents, GitHub), picked in
/// the dock's middle group (`TerminalTabButtons`), each using the page's full width and height.
/// The shell stays mounted while another tab shows, so switching never resets it.
struct TerminalPage: View {
    @ObservedObject var shell: QuickShell
    var onEditingChanged: (Bool) -> Void = { _ in }
    @AppStorage(WidgetOptions.Keys.terminalTab) private var tab: CodingPanel.Tab = .shell
    @AppStorage(WidgetOptions.Keys.terminalHiddenTabs) private var hiddenTabs = ""
    @ObservedObject private var homebrew = HomebrewStore.shared

    var body: some View {
        let current = CodingPanel.Tab.current(tab, hidden: hiddenTabs)
        let hasShell = CodingPanel.Tab.visible(hidden: hiddenTabs).contains(.shell)
        ZStack {
            // Always mounted (unless Shell is hidden), its header included, so the terminal
            // keeps its host, scrollback and size while another tab shows.
            if hasShell {
                VStack(alignment: .leading, spacing: TerminalTabMetrics.gap) {
                    TerminalTabHeader("Shell", details: shellDetails)
                    TerminalWidget(shell: shell, isPage: true, onEditingChanged: onEditingChanged)
                }
                .opacity(current == .shell ? 1 : 0)
                .allowsHitTesting(current == .shell)
                .accessibilityHidden(current != .shell)
            }
            if current == .homebrew {
                HomebrewPanel(store: homebrew, runInShell: hasShell ? { line in runInShell(line) } : nil)
                    .transition(.opacity)
            } else if current != .shell {
                CodingPanel(tab: current, history: shell.history, runInShell: hasShell ? runInShell : nil)
                    .id(current)
                    .transition(.opacity)
            }
        }
        // Every tab fills the page, so each ends at the same inset; taller ones stay inside
        // the page instead of pushing it.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        // The page's frame sits 7 pt inside the panel's visible sides and 12 pt above its
        // bottom; this makes all three 16 pt, the same as above the content.
        .padding(.horizontal, 9)
        .padding(.bottom, 4)
    }

    /// What the shell is running (its window title), else what it is.
    private var shellDetails: [String] {
        let title = shell.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let login = (QuickShell.loginShell as NSString).lastPathComponent
        return [title, "\(login) · keeps running when the Nook closes", login].filter { !$0.isEmpty }
    }

    /// Types a line into the shell (nil just shows it) and switches to the Shell tab.
    private func runInShell(_ line: String?) {
        if let line { shell.run(line) }
        withAnimation(Design.spring()) { tab = .shell }
    }
}

/// Which Terminal tabs show (Settings → Dock → Page views): every tab unless switched off,
/// stored as the hidden ones' names, comma-separated; unset shows all five. At least one
/// always shows. A saved tab from an older version (4.38's Today, Usage) reads as Shell.
extension CodingPanel.Tab: PageViewOption {
    static var hiddenKey: String { WidgetOptions.Keys.terminalHiddenTabs }
}

/// The dock's middle group on the Terminal page: a button per visible tab, like Music's
/// Playing, Stats and Backups. A dot on Agents means one needs you; a number on Homebrew
/// counts outdated packages once the tab has read them.
struct TerminalTabButtons: View {
    @AppStorage(WidgetOptions.Keys.terminalTab) private var tab: CodingPanel.Tab = .shell
    @AppStorage(WidgetOptions.Keys.terminalHiddenTabs) private var hiddenTabs = ""
    @ObservedObject private var theme = ThemeStore.shared
    @ObservedObject private var agents = AgentActivityMonitor.shared
    @ObservedObject private var homebrew = HomebrewStore.shared
    @Environment(\.dockMetrics) private var metrics
    @Namespace private var selection

    var body: some View {
        let current = CodingPanel.Tab.current(tab, hidden: hiddenTabs)
        HStack(spacing: metrics.spacing) {
            ForEach(CodingPanel.Tab.visible(hidden: hiddenTabs)) { item in
                Button { withAnimation(Design.spring()) { tab = item } } label: { icon(item, selected: current == item) }
                    .buttonStyle(.plain)
                    .help(item.title).accessibilityLabel("Terminal: \(item.title)")
                    .accessibilityAddTraits(current == item ? .isSelected : [])
            }
        }
    }

    private func icon(_ item: CodingPanel.Tab, selected: Bool) -> some View {
        DockViewIcon(selected: selected, id: "terminal-tab", in: selection) { item.glyph(size: 13) }
            .overlay(alignment: .topTrailing) { badge(item) }
    }

    @ViewBuilder
    private func badge(_ item: CodingPanel.Tab) -> some View {
        switch item {
        case .agents where agents.sessions.contains { $0.state == .needsYou }:
            Circle().fill(Color.orange).frame(width: 6, height: 6).padding(3)
        case .homebrew:
            if let count = homebrew.outdatedCount, count > 0 {
                Text("\(count)")
                    .font(.system(size: 8.5, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Color.black.opacity(0.85))
                    .padding(.horizontal, 3)
                    .frame(minWidth: 13, minHeight: 13)
                    .background(theme.notch.accent, in: Capsule())
                    .offset(x: 2, y: -1)
            }
        default:
            EmptyView()
        }
    }
}

/// GitHub's mark (the Octocat silhouette, a template vector in the asset catalog), drawn
/// in the current foreground style like an SF Symbol of that size.
struct GitHubMark: View {
    var size: CGFloat = 13
    var body: some View {
        Image("GitHubMark").resizable().renderingMode(.template).interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size * 1.08, height: size * 1.08)
            .accessibilityHidden(true)
    }
}

struct CodingPanel: View {
    var tab: Tab = .agents
    /// The shell's past commands, newest last: Servers offers the dev servers among them.
    var history: [String] = []
    /// Types a line into the page's shell (nil just shows it) and switches to Shell.
    var runInShell: ((String?) -> Void)?
    @ObservedObject private var stats = CodingStats.shared
    @ObservedObject private var agents = AgentActivityMonitor.shared
    @ObservedObject private var theme = ThemeStore.shared
    @State private var editingUser = false
    /// In the dock's order. Raw values are what `terminal.tab` and `terminal.hiddenTabs` store.
    enum Tab: String, CaseIterable, Identifiable {
        case shell, servers, homebrew, agents, github
        var id: String { rawValue }
        var title: String {
            switch self {
            case .shell: return "Shell"
            case .servers: return "Servers"
            case .homebrew: return "Homebrew"
            case .agents: return "Agents"
            case .github: return "GitHub"
            }
        }
        /// The tab's icon: an outline SF Symbol, or GitHub's own mark (there's no symbol for it).
        @ViewBuilder func glyph(size: CGFloat) -> some View {
            switch self {
            case .shell: Image(systemName: "apple.terminal").font(.system(size: size, weight: .medium))
            case .servers: Image(systemName: "server.rack").font(.system(size: size, weight: .medium))
            case .homebrew: Image(systemName: "mug").font(.system(size: size, weight: .medium))
            case .agents: Image(systemName: "brain.head.profile").font(.system(size: size, weight: .medium))
            case .github: GitHubMark(size: size)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TerminalTabMetrics.gap) {
            header
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { if tab == .github { stats.gitHubShowing = true } }
        .onDisappear { if tab == .github { stats.gitHubShowing = false } }
    }

    // MARK: Header

    /// The tab's shared header. Servers draws its own (it holds the scan), and the page
    /// draws Shell's and Homebrew's.
    @ViewBuilder
    private var header: some View {
        switch tab {
        case .shell, .homebrew, .servers:
            EmptyView()
        case .agents:
            TerminalTabHeader("Agents", details: agentDetails)
        case .github:
            TerminalTabHeader("GitHub", details: githubDetails) {
                if stats.contributions != nil, !editingUser, !stats.githubUser.isEmpty {
                    Button("@\(stats.githubUser)") { editingUser = true }
                        .buttonStyle(TerminalButtonStyle())
                        .help("Change the GitHub account")
                }
            }
        }
    }

    /// How many sessions need you, are working and finished.
    private var agentDetails: [String] {
        guard agents.isEnabled else { return ["Off"] }
        guard !agents.sessions.isEmpty else { return ["No sessions"] }
        let counts = Dictionary(grouping: agents.sessions, by: \.state).mapValues(\.count)
        let parts = [AgentActivityMonitor.Session.State.needsYou, .working, .done].compactMap { state in
            counts[state].flatMap { $0 > 0 ? "\($0) \(summaryLabel(state))" : nil }
        }
        let total = agents.sessions.count
        return [parts.joined(separator: " · "), "\(total) \(total == 1 ? "session" : "sessions")"]
    }

    private var githubDetails: [String] {
        if let calendar = stats.contributions, !editingUser {
            return ["\(calendar.total.formatted()) contributions in the last year", "\(calendar.total.formatted()) contributions"]
        }
        return [stats.githubUser.isEmpty || editingUser ? "Public contributions" : "@\(stats.githubUser)"]
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
            switch tab {
            case .shell, .homebrew:
                // The page shows these itself.
                EmptyView()
            case .agents:
                agentSection
            case .github:
                if let calendar = stats.contributions, !editingUser {
                    VStack(spacing: TerminalTabMetrics.gap) {
                        githubSection(calendar)
                        githubStats(stats.contributionStats ?? calendar.stats())
                    }
                } else {
                    githubSetup
                }
            case .servers:
                serversSection
            }
    }

    /// "Open Shell" for an empty tab, when the page has a shell.
    private var openShell: (title: String, perform: () -> Void)? {
        guard let runInShell else { return nil }
        return ("Open Shell", { runInShell(nil) })
    }

    // MARK: Sections

    /// Every session, the ones that need you first: a permission request with Allow,
    /// Deny and Answer in App; then what each working agent is doing, what it was asked,
    /// how long and how many steps; then finished ones with their last reply.
    /// Click a session to go to its app.
    @ViewBuilder
    private var agentSection: some View {
        if !agents.isEnabled {
            EmptyTabMessage(peek: true, title: "See your coding agents here",
                            detail: "Each Claude Code or Codex session: what it's doing, its answers, and Allow or Deny when it asks for permission. This is Settings → Activities → Coding agents that need you.",
                            action: ("Turn On", { agents.setEnabled(true) }))
        } else if agents.sessions.isEmpty {
            VStack(spacing: TerminalTabMetrics.gap) {
                CodexHookNotice()
                EmptyTabMessage(peek: true, title: "No agents running",
                                detail: "Start Claude Code or Codex anywhere. Each session shows here while it works, and one that needs you comes first.",
                                action: openShell)
            }
        } else {
            // A "needs you" bubble scrolls to its session and outlines it.
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: TerminalTabMetrics.rowGap) {
                        CodexHookNotice().padding(.bottom, TerminalTabMetrics.gap - TerminalTabMetrics.rowGap)
                        // What needs you first, across agents; then each agent's sessions together
                        // (owner, 4.38): working before done, newest first.
                        ForEach(orderedSessions.filter { $0.state == .needsYou }) { session in
                            waitingCard(session).id(session.id)
                        }
                        ForEach(agentGroups, id: \.agent) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                    .padding(.leading, 4).padding(.top, 2)
                                ForEach(group.sessions) { session in agentRow(session).id(session.id) }
                            }
                        }
                    }
                }
                .onAppear { if let id = agents.spotlight { proxy.scrollTo(id, anchor: .top) } }
                .onChange(of: agents.spotlight) { id in
                    if let id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .top) } }
                }
            }
        }
    }

    /// Sessions not waiting on you, one group per agent (Claude Code, then Codex).
    private var agentGroups: [(agent: String, title: String, sessions: [AgentActivityMonitor.Session])] {
        let rest = orderedSessions.filter { $0.state != .needsYou }
        return [("claude", "Claude Code"), ("codex", "Codex")].compactMap { agent, title in
            let sessions = rest.filter { ($0.agent == "codex" ? "codex" : "claude") == agent }
            return sessions.isEmpty ? nil : (agent, title, sessions)
        }
    }

    /// Waiting first (longest wait on top), then working, then finished (newest first).
    private var orderedSessions: [AgentActivityMonitor.Session] {
        let rank: [AgentActivityMonitor.Session.State: Int] = [.needsYou: 0, .working: 1, .done: 2]
        return agents.sessions.sorted { a, b in
            if a.state != b.state { return rank[a.state, default: 3] < rank[b.state, default: 3] }
            return a.state == .needsYou ? a.updated < b.updated : a.updated > b.updated
        }
    }

    /// A session waiting on you: what it wants to do, and the answer buttons while its
    /// hook is waiting; otherwise why it's waiting and a way to its app.
    private func waitingCard(_ session: AgentActivityMonitor.Session) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            agentHeader(session)
            if let request = session.request {
                Text(request.title).font(.system(size: 12, weight: .semibold))
                if let detail = request.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11, design: .monospaced)).lineLimit(3).truncationMode(.tail)
                        .textSelection(.enabled)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                HStack(spacing: 6) {
                    Button("Allow") { agents.answer(session, .allow) }
                        .buttonStyle(TerminalButtonStyle(prominent: true))
                        .help("Allow this one request")
                    Button("Deny") { agents.answer(session, .deny) }
                        .buttonStyle(TerminalButtonStyle())
                        .help("Deny it; \(session.name) is told and carries on")
                    Button("Answer in \(session.appName ?? session.name)") { agents.answer(session, .app) }
                        .buttonStyle(TerminalButtonStyle())
                    Spacer(minLength: 0)
                    Text(session.updated.addingTimeInterval(AgentActivityMonitor.answerWait), style: .timer)
                        .font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
                        .help("Then \(session.appName ?? session.name)'s own prompt takes over")
                }
            } else {
                Text(session.note.map { $0 == "Needs permission" ? "Waiting for permission in \(session.appName ?? session.name)" : $0 } ?? "Waiting for you")
                    .font(.system(size: 12, weight: .semibold)).lineLimit(2)
                if let prompt = session.prompt { promptLine(prompt) }
                HStack(spacing: 6) {
                    Button("Go to \(session.appName ?? session.name)") { agents.reveal(session) }
                        .buttonStyle(TerminalButtonStyle(prominent: true))
                        .disabled(session.appBundleID.isEmpty)
                    Spacer(minLength: 0)
                    Text(session.updated, style: .relative).font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .padding(TerminalTabMetrics.cardPadding)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: TerminalTabMetrics.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TerminalTabMetrics.cardRadius, style: .continuous)
                .strokeBorder(session.id == agents.spotlight ? theme.notch.accent : Color.orange.opacity(0.35),
                              lineWidth: session.id == agents.spotlight ? 1.5 : 1)
        }
    }

    /// A working or finished session as one clean row: the agent's icon, the session's own name
    /// (its folder when it has none) with the folder under it, and its state with how long. Click
    /// to go to it; pointing shows what it was asked and its last reply.
    private func agentRow(_ session: AgentActivityMonitor.Session) -> some View {
        let name = session.title ?? (session.project.isEmpty ? session.name : session.project)
        let place = session.title == nil ? session.appLabel : [session.project, session.appLabel].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        return Button { agents.reveal(session) } label: {
            HStack(spacing: 10) {
                Image(nsImage: AgentActivityMonitor.agentIcon(for: session)).resizable().frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                    if let place, !place.isEmpty {
                        Text(place).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle().fill(color(session.state)).frame(width: 6, height: 6)
                        Text(label(session.state)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(color(session.state))
                    }
                    Group {
                        if session.state == .done {
                            Text(session.updated, style: .relative)
                        } else if let started = session.started {
                            Text(started, style: .relative)
                        }
                    }
                    .font(.system(size: 9.5)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                }
                .fixedSize()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(theme.nookForeground.opacity(0.05), in: RoundedRectangle(cornerRadius: TerminalTabMetrics.cardRadius, style: .continuous))
            .contentShape(Rectangle())
            .opacity(session.state == .done ? 0.8 : 1)
        }
        .buttonStyle(.plain)
        .help([session.appName.map { "Go to \($0)" }, session.prompt.map { "Asked: \($0)" },
               session.state == .done ? session.reply : nil].compactMap { $0 }.joined(separator: "\n\n"))
    }

    /// The session's own app icon; a plain glyph when it isn't known.
    private func agentIcon(_ session: AgentActivityMonitor.Session) -> some View {
        // The app it runs in, else the agent's own app: never a stand-in symbol.
        Image(nsImage: AgentActivityMonitor.icon(for: session) ?? AgentActivityMonitor.agentIcon(for: session))
            .resizable()
            .frame(width: 20, height: 20)
    }

    private func statePill(_ state: AgentActivityMonitor.Session.State) -> some View {
        Text(label(state))
            .font(.system(size: 10, weight: .semibold)).foregroundStyle(color(state))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color(state).opacity(0.14), in: Capsule())
    }

    /// Icon, project, agent (and its app when that adds something) and state.
    private func agentHeader(_ session: AgentActivityMonitor.Session) -> some View {
        HStack(spacing: 8) {
            agentIcon(session)
            Text(session.title ?? (session.project.isEmpty ? session.name : session.project)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            if session.title != nil, !session.project.isEmpty {
                Text(session.project).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            statePill(session.state)
        }
    }

    private func promptLine(_ prompt: String) -> some View {
        Text("“\(prompt)”").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
    }

    private func githubSection(_ calendar: CodingStats.ContributionCalendar) -> some View {
        // The total and the account are in the tab's header.
        section("Last 53 weeks") {
            ContributionStrip(days: Array(calendar.days.suffix(7 * 53)), accent: theme.notch.accent)
        }
    }

    /// No calendar yet: the account field, and why nothing shows (loading, unknown, offline).
    private var githubSetup: some View {
        let status: String
        if let problem = stats.contributionsProblem {
            status = problem
        } else if !stats.githubUser.isEmpty && !editingUser {
            status = "Loading contributions…"
        } else {
            status = "Your public contribution calendar, streaks and busiest months. No token needed."
        }
        return EmptyTabMessage(icon: AnyView(GitHubMark(size: 20)), title: "Your year on GitHub", detail: status) {
            if stats.githubUser.isEmpty || editingUser || stats.contributionsProblem != nil {
                HStack(spacing: 6) {
                    TextField("GitHub username", text: $stats.githubUser)
                        .textFieldStyle(.plain).font(.system(size: 11))
                        .padding(.horizontal, 10)
                        .frame(width: 200, height: TerminalTabMetrics.controlHeight)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                        .onSubmit { editingUser = false }
                    if editingUser && stats.contributions != nil {
                        Button("Done") { editingUser = false }.buttonStyle(TerminalButtonStyle())
                    }
                }
            }
        }
    }

    /// Running servers with Open and Stop; with none, the dev servers you've started
    /// from this shell before, each a click from running again.
    private var serversSection: some View {
        let recent = DevServers.startCommands(in: history)
        return DevServersWidget(page: true, empty: AnyView(
            EmptyTabMessage(systemImage: "server.rack", title: "No dev servers running", detail: "",
                            action: openShell) {
                if !recent.isEmpty, let runInShell {
                    VStack(spacing: TerminalTabMetrics.rowGap) {
                        ForEach(recent, id: \.self) { line in
                            TerminalRow(line, monospacedTitle: true) {
                                Button("Run") { runInShell(line) }
                                    .buttonStyle(TerminalButtonStyle(prominent: true))
                                    .help("Types \(line) into Shell")
                            }
                        }
                    }
                    .frame(maxWidth: 360)
                }
            }
        ))
    }

    /// The year in numbers: streaks, this week, the best day, and a bar per month.
    private func githubStats(_ numbers: CodingStats.ContributionCalendar.Stats) -> some View {
        HStack(alignment: .top, spacing: TerminalTabMetrics.gap) {
            // The four tiles and the Months card share the row's full height.
            VStack(spacing: TerminalTabMetrics.gap) {
                HStack(spacing: TerminalTabMetrics.gap) {
                    statTile("\(numbers.currentStreak)", "day streak")
                    statTile("\(numbers.longestStreak)", "longest streak")
                }
                HStack(spacing: TerminalTabMetrics.gap) {
                    statTile("\(numbers.thisWeek)", "this week")
                    statTile("\(numbers.bestDayCount)", numbers.bestDay.flatMap(Self.dayLabel).map { "best day · \($0)" } ?? "best day")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            section("Months", fill: true) {
                let peak = max(numbers.monthTotals.max() ?? 1, 1)
                GeometryReader { proxy in
                    let room = max(2, proxy.size.height - 14)
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(Array(zip(numbers.months.indices, numbers.months)), id: \.0) { index, month in
                            VStack(spacing: 3) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(index == numbers.months.count - 1 ? theme.notch.accent : theme.notch.accent.opacity(0.45))
                                    .frame(height: max(2, room * CGFloat(numbers.monthTotals[index]) / CGFloat(peak)))
                                Text(String(month.prefix(1))).font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .help("\(month): \(numbers.monthTotals[index]) contributions")
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                }
                .frame(minHeight: 40, maxHeight: .infinity)
                HStack {
                    Text("\(numbers.activeDays) active days").monospacedDigit()
                    Spacer()
                    if let weekday = numbers.busiestWeekday { Text("Busiest on \(weekday)s") }
                }
                .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(theme.notch.accent)
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(TerminalTabMetrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(TerminalTabMetrics.fill, in: RoundedRectangle(cornerRadius: TerminalTabMetrics.cardRadius, style: .continuous))
    }

    private static func dayLabel(_ key: String) -> String? {
        let parser = DateFormatter(); parser.dateFormat = "yyyy-MM-dd"; parser.locale = Locale(identifier: "en_US_POSIX")
        return parser.date(from: key).map { $0.formatted(.dateTime.month(.abbreviated).day()) }
    }

    // MARK: Pieces

    /// A titled card. `fill` stretches it to the height it's offered, content at the top,
    /// so cards in a row line up and the tab ends at the page's bottom inset.
    private func section<Content: View>(_ title: String, fill: Bool = false, @ViewBuilder _ content: @escaping () -> Content) -> some View {
        TerminalCard(title: title, fill: fill, content: content)
    }

    private func color(_ state: AgentActivityMonitor.Session.State) -> Color {
        switch state { case .needsYou: return .orange; case .done: return .green; case .working: return theme.notch.accent }
    }

    private func label(_ state: AgentActivityMonitor.Session.State) -> String {
        switch state { case .needsYou: return "Needs you"; case .done: return "Done"; case .working: return "Working" }
    }

    private func summaryLabel(_ state: AgentActivityMonitor.Session.State) -> String {
        switch state { case .needsYou: return "need you"; case .done: return "finished"; case .working: return "working" }
    }
}

/// A Terminal tab with nothing to show: a compact, centred message with what to do
/// next, never an empty card. `extra` sits between the words and the button.
struct EmptyTabMessage<Extra: View>: View {
    var systemImage: String?
    /// A drawn icon in the symbol's place (GitHub's mark).
    var icon: AnyView?
    var peek = false
    let title: String
    let detail: String
    var action: (title: String, perform: () -> Void)?
    @ViewBuilder var extra: () -> Extra

    init(systemImage: String? = nil, icon: AnyView? = nil, peek: Bool = false, title: String, detail: String,
         action: (title: String, perform: () -> Void)? = nil, @ViewBuilder extra: @escaping () -> Extra) {
        self.systemImage = systemImage
        self.icon = icon
        self.peek = peek
        self.title = title
        self.detail = detail
        self.action = action
        self.extra = extra
    }

    var body: some View {
        VStack(spacing: 6) {
            if peek {
                Image(systemName: "brain.head.profile").font(.system(size: 20, weight: .medium)).foregroundStyle(.secondary).padding(.bottom, 2)
            } else if let systemImage {
                Image(systemName: systemImage).font(.system(size: 20, weight: .medium)).foregroundStyle(.secondary).padding(.bottom, 2)
            } else if let icon {
                icon.foregroundStyle(.secondary).padding(.bottom, 2)
            }
            Text(title).font(.system(size: 13, weight: .semibold))
            if !detail.isEmpty {
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 380).fixedSize(horizontal: false, vertical: true)
            }
            extra().padding(.top, 4)
            if let action {
                Button(action.title, action: action.perform)
                    .buttonStyle(TerminalButtonStyle(prominent: true))
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyTabMessage where Extra == EmptyView {
    init(systemImage: String? = nil, icon: AnyView? = nil, peek: Bool = false, title: String, detail: String,
         action: (title: String, perform: () -> Void)? = nil) {
        self.init(systemImage: systemImage, icon: icon, peek: peek, title: title, detail: detail, action: action) { EmptyView() }
    }
}

/// The last weeks of GitHub contributions, in the theme's accent.
struct ContributionStrip: View {
    let days: [(String, Int)]
    let accent: Color
    @State private var hovered: Int?

    /// One Canvas for the whole year (371 squares), with a single tooltip for the day under
    /// the pointer: a view and a tooltip per square made the tab slow to open.
    var body: some View {
        let columns = max(1, (days.count + 6) / 7)
        GeometryReader { proxy in
            let cell = min((proxy.size.width - CGFloat(columns - 1) * 2) / CGFloat(columns), (proxy.size.height + 2) / 7 - 2)
            let step = cell + 2
            let left = (proxy.size.width - (CGFloat(columns) * step - 2)) / 2
            Canvas { context, _ in
                for (index, day) in days.enumerated() {
                    let rect = CGRect(x: left + CGFloat(index / 7) * step, y: CGFloat(index % 7) * step, width: cell, height: cell)
                    let fill = day.1 == 0 ? Color.primary.opacity(0.08) : accent.opacity(0.25 + 0.75 * Double(day.1) / 4)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(fill))
                }
            }
            .onContinuousHover { phase in
                guard case let .active(point) = phase, cell > 0 else { hovered = nil; return }
                let column = Int((point.x - left) / step), row = Int(point.y / step)
                let index = column * 7 + row
                hovered = point.x >= left && (0..<7).contains(row) && days.indices.contains(index) ? index : nil
            }
            .help(hovered.flatMap { days.indices.contains($0) ? days[$0].0 : nil } ?? "")
        }
        .aspectRatio(CGFloat(max(1, (days.count + 6) / 7)) / 7, contentMode: .fit)
    }
}

/// Codex runs a hook only after it's reviewed in Codex's /hooks, and again after it
/// changes; until then Codex sessions never reach MacSpaces. Says so, with the fix.
struct CodexHookNotice: View {
    /// Settings → Activities shows it too, with Settings' own button.
    var inSettings = false
    @ObservedObject private var review = CodexHookReview.shared

    var body: some View {
        Group {
            if review.needsReview > 0 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Codex hasn't approved MacSpaces' hooks yet").font(.system(size: 11, weight: .semibold))
                        Text("Codex runs a hook only after you review it, so its sessions can't show here. In Codex, type /hooks and trust the \(review.needsReview) MacSpaces \(review.needsReview == 1 ? "hook" : "hooks"), then restart Codex.")
                            .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if inSettings {
                        Button("Check Again") { review.check(force: true) }.buttonStyle(.settings())
                    } else {
                        Button("Check Again") { review.check(force: true) }.buttonStyle(TerminalButtonStyle())
                    }
                }
                .padding(TerminalTabMetrics.cardPadding)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: TerminalTabMetrics.cardRadius, style: .continuous))
            }
        }
        .onAppear { review.check() }
    }
}
