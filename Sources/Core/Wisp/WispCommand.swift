import Foundation

/// A moment Wisp was told in words: "in 20 minutes", "tomorrow 3pm", "friday", "2026-11-02".
struct WispWhen: Equatable {
    var date: Date
    /// False for a whole day ("tomorrow", "friday").
    var hasTime: Bool

    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> WispWhen? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        return iso(trimmed.uppercased(), calendar: calendar)
            ?? relative(trimmed, now: now, calendar: calendar)
            ?? namedDay(trimmed, now: now, calendar: calendar)
            ?? detected(trimmed, now: now, calendar: calendar)
    }

    private static func iso(_ text: String, calendar: Calendar) -> WispWhen? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        for (format, hasTime) in [("yyyy-MM-dd'T'HH:mm", true), ("yyyy-MM-dd HH:mm", true), ("yyyy-MM-dd", false)] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return WispWhen(date: date, hasTime: hasTime) }
        }
        return nil
    }

    /// "in 20 minutes", "in an hour", "in 2 days", "20 min".
    private static func relative(_ text: String, now: Date, calendar: Calendar) -> WispWhen? {
        let pattern = #"^(?:in\s+)?(an?|\d+(?:\.\d+)?)\s*(seconds?|secs?|minutes?|mins?|m|hours?|hrs?|h|days?|d|weeks?|w)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let amountRange = Range(match.range(at: 1), in: text),
              let unitRange = Range(match.range(at: 2), in: text) else { return nil }
        let amountText = String(text[amountRange])
        guard let amount = amountText.hasPrefix("a") ? 1 : Double(amountText), amount.isFinite else { return nil }
        let unit = text[unitRange].first
        if unit == "d" || unit == "w" {
            let days = amount * (unit == "w" ? 7 : 1)
            guard let count = Int(exactly: days.rounded(.down)), days * 86_400 <= Date.distantFuture.timeIntervalSince(now) else { return nil }
            return calendar.date(byAdding: .day, value: count, to: calendar.startOfDay(for: now)).map { WispWhen(date: $0, hasTime: false) }
        }
        let seconds = amount * (unit == "h" ? 3600 : unit == "m" ? 60 : 1)
        guard seconds <= Date.distantFuture.timeIntervalSince(now) else { return nil }
        return WispWhen(date: now.addingTimeInterval(seconds), hasTime: true)
    }

    private static func namedDay(_ text: String, now: Date, calendar: Calendar) -> WispWhen? {
        let start = calendar.startOfDay(for: now)
        switch text {
        case "today": return WispWhen(date: start, hasTime: false)
        case "tonight": return calendar.date(bySettingHour: 20, minute: 0, second: 0, of: now).map { WispWhen(date: $0, hasTime: true) }
        case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: start).map { WispWhen(date: $0, hasTime: false) }
        default: break
        }
        let name = text.hasPrefix("next ") ? String(text.dropFirst(5)) : text
        // English day names in full ("friday"), whatever the calendar's locale: without one,
        // weekdaySymbols can come back short ("Fri") and the name would fall to the detector.
        var english = calendar
        english.locale = Locale(identifier: "en_US_POSIX")
        let names = english.weekdaySymbols.map { $0.lowercased() } + english.shortWeekdaySymbols.map { $0.lowercased() }
        guard let found = names.firstIndex(of: name) else { return nil }
        let index = found % 7
        var components = DateComponents()
        components.weekday = index + 1
        return calendar.nextDate(after: start, matching: components, matchingPolicy: .nextTime).map { WispWhen(date: $0, hasTime: false) }
    }

    private static func detected(_ text: String, now: Date, calendar: Calendar) -> WispWhen? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              // The whole phrase must be the date, so "mom tomorrow" isn't one.
              match.range.location == 0, match.range.length == (text as NSString).length,
              var date = match.date else { return nil }
        let hasTime = text.range(of: #"\d\s*(am|pm)|\d:\d\d|noon|midnight|morning|evening|afternoon|night"#, options: .regularExpression) != nil
        if !hasTime { date = calendar.startOfDay(for: date) }
        // A bare time already past today means tomorrow.
        if hasTime, date < now, calendar.isDate(date, inSameDayAs: now), !text.contains("today"),
           let next = calendar.date(byAdding: .day, value: 1, to: date) { date = next }
        return WispWhen(date: date, hasTime: hasTime)
    }
}

/// What Wisp understands without a language model: the obvious requests, typed or said.
/// The model, where macOS has one, handles everything else.
enum WispCommand: Equatable {
    case reminder(title: String, due: WispWhen?)
    case completeReminder(String)
    /// Remove a reminder, or else a note, by words from it.
    case remove(String)
    case note(String)
    case focus
    case stopFocus
    case timer(seconds: TimeInterval, name: String?)
    case day

    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> WispCommand? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".!?")))
        let lower = text.lowercased()
        let dayQuestions = ["what's my day", "whats my day", "what is my day", "my day", "today", "what's today",
                            "what's on today", "what do i have today", "what's left today", "what's next"]
        if dayQuestions.contains(lower) { return .day }

        if let rest = strip(lower, text, ["remind me to ", "remind me ", "reminder ", "reminder: ", "add reminder ",
                                         "task ", "task: ", "todo ", "todo: ", "to do ", "add task ", "add "]) {
            let (title, due) = splitTime(rest, now: now, calendar: calendar)
            return title.isEmpty ? nil : .reminder(title: title, due: due)
        }
        if let rest = strip(lower, text, ["note: ", "note ", "take a note ", "write down "]) {
            return rest.isEmpty ? nil : .note(rest)
        }
        if let rest = strip(lower, text, ["remove ", "delete ", "cancel ", "get rid of ", "take off ", "drop "]) {
            let what = rest.replacingOccurrences(of: #"^(the |my )?(reminder|note|task|todo)s? (to |for |about |called )?"#, with: "", options: [.regularExpression, .caseInsensitive])
            return what.isEmpty ? nil : .remove(what)
        }
        if let rest = strip(lower, text, ["done: ", "done ", "complete ", "finish ", "check off ", "tick off "]) {
            return rest.isEmpty ? nil : .completeReminder(rest)
        }
        if ["focus", "start focus", "focus now", "start a focus session", "let's focus"].contains(lower) { return .focus }
        if ["stop focus", "end focus", "pause focus", "stop focusing"].contains(lower) { return .stopFocus }
        // "timer 5 minutes", "5 minute timer", "tea timer 4 min", "set a timer for 10 minutes"
        if lower.contains("timer"), let seconds = duration(in: lower) {
            let before = lower.components(separatedBy: "timer").first ?? ""
            let name = before
                .replacingOccurrences(of: #"^(?:(?:set|start)\s+(?:an?\s+)?|an?\s+)"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            let label = name.isEmpty || name.first?.isNumber == true || duration(in: before) != nil ? nil : name.capitalized
            return .timer(seconds: seconds, name: label)
        }
        return nil
    }

    private static func strip(_ lower: String, _ original: String, _ prefixes: [String]) -> String? {
        for prefix in prefixes where lower.hasPrefix(prefix) {
            return String(original.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// Read one duration, including "1h30m" or "1 hour and 30 minutes".
    /// Two separate requests must never be added into a single timer.
    static func duration(in text: String) -> TimeInterval? {
        let pattern = #"(?<![\d.+\-])(?<!\d,)(\d+(?:\.\d+)?|\ban?\b)\s*-?\s*(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h)(?!\p{L})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var total = 0.0, previousUnit = Double.infinity
        var end: String.Index?
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text),
                  let number = Range(match.range(at: 1), in: text), let unit = Range(match.range(at: 2), in: text),
                  let amount = text[number].hasPrefix("a") ? 1 : Double(text[number]) else { return nil }
            if let end {
                let gap = text[end..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                guard ["", ",", "and", ", and"].contains(gap) else { return nil }
            }
            let scale: Double = text[unit].first == "h" ? 3600 : text[unit].first == "m" ? 60 : 1
            guard scale < previousUnit else { return nil }
            total += amount * scale
            previousUnit = scale
            end = range.upperBound
        }
        return validTimer(total) ? total : nil
    }

    private static func validTimer(_ seconds: TimeInterval) -> Bool {
        seconds > 0 && seconds <= TimeInterval(Int32.max)
    }

    /// Match the countdown's one-second minimum, without rounding away leftover seconds.
    static func timerLength(_ seconds: TimeInterval) -> String? {
        guard validTimer(seconds) else { return nil }
        let milliseconds = Int((max(1, seconds) * 1000).rounded())
        let hours = milliseconds / 3_600_000, minutes = milliseconds / 60_000 % 60
        let rest = Double(milliseconds % 60_000) / 1000
        var parts: [String] = []
        if hours > 0 { parts.append(hours == 1 ? "1 hour" : "\(hours) hours") }
        if minutes > 0 { parts.append(minutes == 1 ? "1 minute" : "\(minutes) minutes") }
        if rest > 0 {
            let count = rest.formatted(.number.precision(.fractionLength(0...3)))
            parts.append(rest == 1 ? "1 second" : "\(count) seconds")
        }
        return parts.joined(separator: " ")
    }

    /// Splits "call mom tomorrow 5pm" into ("call mom", tomorrow 5 pm) by trying ever
    /// shorter tails, dropping a joining "at", "on" or "by".
    static func splitTime(_ text: String, now: Date, calendar: Calendar) -> (String, WispWhen?) {
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return (text, nil) }
        let joiners: Set<String> = ["at", "on", "by", "due", "for"]
        for start in 1..<words.count {
            var tail = Array(words[start...])
            if let first = tail.first?.lowercased(), joiners.contains(first), tail.count > 1 { tail.removeFirst() }
            guard let when = WispWhen.parse(tail.joined(separator: " "), now: now, calendar: calendar) else { continue }
            var title = words[..<start].joined(separator: " ")
            for joiner in joiners where title.lowercased().hasSuffix(" " + joiner) { title = String(title.dropLast(joiner.count + 1)) }
            return (title.trimmingCharacters(in: .whitespaces), when)
        }
        return (text, nil)
    }

    /// Loose title matching for "check off the milk one".
    static func bestMatch(_ query: String, in titles: [String]) -> Int? {
        let words: (String) -> Set<String> = { Set($0.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 1 }) }
        let wanted = words(query)
        guard !wanted.isEmpty else { return nil }
        let scores = titles.map { title -> Double in
            let have = words(title)
            guard !have.isEmpty else { return 0 }
            return Double(wanted.intersection(have).count) / Double(max(wanted.count, have.count))
        }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[best] > 0 else { return nil }
        return best
    }
}
