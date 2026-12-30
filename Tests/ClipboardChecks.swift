import AppKit
import SQLite3
import CryptoKit

@main enum ClipboardChecks {
    static func main() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let rich = NSPasteboardItem()
        rich.setString("A rich note", forType: .string)
        rich.setData(Data("{\\rtf1 A rich note}".utf8), forType: .rtf)
        board.writeObjects([rich])
        let entry = ClipboardCapture.entry(from: board, sourceName: "Test Editor")!
        precondition(entry.representations[0][NSPasteboard.PasteboardType.rtf.rawValue] != nil)
        var history = ClipboardHistory(historyLimit: 2, favoriteLimit: 1)
        history.record(entry)
        precondition(history.matching("Test Editor").count == 1)
        let decoded = try JSONDecoder().decode(ClipboardEntry.self, from: JSONEncoder().encode(entry))
        precondition(decoded == entry)
        history.record(decoded); precondition(history.entries.count == 1)
        precondition(history.toggleFavorite(entry.id))
        history.record("second"); history.record("third"); history.record("fourth")
        precondition(history.entries.count == 3 && history.entries.contains { $0.id == entry.id })
        board.clearContents()
        let secret = NSPasteboardItem(); secret.setString("secret", forType: .string)
        secret.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")); board.writeObjects([secret])
        precondition(ClipboardCapture.entry(from: board) == nil)
        board.clearContents()
        let image = NSPasteboardItem(); image.setData(Data([1,2,3,4]), forType: .png); board.writeObjects([image])
        precondition(ClipboardCapture.entry(from: board)?.text == "Image")
        let oldCount = history.entries.count
        var oversized = ClipboardEntry(text: "large")
        oversized.representations = [["public.png": Data(count: 9 * 1024 * 1024)]]
        history.record(oversized); precondition(history.entries.count == oldCount)
        history.clear(keepingFavorites: true); precondition(history.entries.count == 1)
        // Credentials are recognised by shape; ordinary text never is.
        for secret in ["ghp_" + String(repeating: "a", count: 36), "AKIAIOSFODNN7EXAMPLE",
                       "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJlLXZhbHVl", "-----BEGIN OPENSSH PRIVATE KEY-----\nabc"] {
            precondition(ClipboardSecrets.looksSecret(secret), secret)
        }
        for secret in ["4242 4242 4242 4242", "4111-1111-1111-1111", "DATABASE_URL=postgres://x\nSTRIPE_SECRET_KEY=sk_test_abc",
                       "export GITHUB_TOKEN=abc123"] {
            precondition(ClipboardSecrets.looksSecret(secret), secret)
        }
        for ordinary in ["4242 4242 4242 4241", "Call 555 0100 2030", "DEBUG=true\nPORT=3000", "x = 1", "1234567890123"] {
            precondition(!ClipboardSecrets.looksSecret(ordinary), ordinary)
        }
        for ordinary in ["https://github.com/zlichtman/MacSpaces", "brew upgrade", "sk-", "Meeting notes for Thursday at noon",
                         "AKIA is a prefix", "/Users/someone/Library/Application Support/MacSpaces"] {
            precondition(!ClipboardSecrets.looksSecret(ordinary), ordinary)
        }
        board.clearContents(); board.setString("xoxb-" + String(repeating: "1", count: 30), forType: .string)
        precondition(ClipboardCapture.entry(from: board) == nil, "A token is not recorded")
        // Every saved item is checked, including text that exists only as rich text.
        let token = "xoxb-" + String(repeating: "1", count: 30)
        func items(_ values: [(String, NSPasteboard.PasteboardType)]...) -> [NSPasteboardItem] {
            values.map { fields in
                let item = NSPasteboardItem()
                for (value, type) in fields { item.setData(Data(value.utf8), forType: type) }
                return item
            }
        }
        board.clearContents(); board.writeObjects(items([("Ordinary note", .string)], [(token, .string)]))
        precondition(ClipboardCapture.entry(from: board) == nil, "A token in a later item is not recorded")
        board.clearContents(); board.writeObjects(items([("{\\rtf1\\ansi " + token + "}", .rtf)]))
        precondition(ClipboardCapture.entry(from: board) == nil, "A token only in RTF is not recorded")
        board.clearContents(); board.writeObjects(items([("<html><body><p>" + token + "</p></body></html>", .html)]))
        precondition(ClipboardCapture.entry(from: board) == nil, "A token only in HTML is not recorded")
        board.clearContents(); board.writeObjects(items([("Ordinary note", .string), ("{\\rtf1\\ansi " + token + "}", .rtf)]))
        precondition(ClipboardCapture.entry(from: board) == nil, "A token in an item's RTF is not recorded")
        board.clearContents(); board.writeObjects(items([("First note", .string)], [("Second note", .string)]))
        precondition(ClipboardCapture.entry(from: board)?.representations.count == 2, "Ordinary multi-item copies are recorded")
        board.clearContents(); board.writeObjects(items([("{\\rtf1\\ansi A rich note}", .rtf)]))
        precondition(ClipboardCapture.entry(from: board) != nil, "Ordinary rich text is recorded")
        board.clearContents(); board.writeObjects(items([("<p>A note &amp; a <b>link</b></p>", .html)]))
        precondition(ClipboardCapture.entry(from: board)?.text == "Rich text", "Ordinary HTML is recorded")
        var patterned = ClipboardFilter(); patterned.ignoredPatterns = ["confidential"]
        board.clearContents(); board.writeObjects(items([("{\\rtf1\\ansi confidential}", .rtf)]))
        precondition(ClipboardCapture.entry(from: board, filter: patterned) == nil, "Excluded patterns cover rich text")
        // A harmless preview must not make an unchecked secondary representation safe to keep.
        let oversizedText = String(repeating: " ", count: 1024 * 1024) + "confidential"
        for type in [NSPasteboard.PasteboardType.html, .rtf] {
            let value = type == .rtf ? "{\\rtf1\\ansi \(oversizedText)}" : "<p>\(oversizedText)</p>"
            board.clearContents(); board.writeObjects(items([("Ordinary note", .string), (value, type)]))
            precondition(ClipboardCapture.entry(from: board, filter: patterned) == nil, "Oversized \(type) wasn't checked")
        }
        for type in [NSPasteboard.PasteboardType.string, .URL, .fileURL, .html, .rtf] {
            let invalid = NSPasteboardItem()
            invalid.setData(Data([0xFE, 0xFF, 0x80]), forType: type)
            board.clearContents(); board.writeObjects(items([("Ordinary note", .string)]) + [invalid])
            precondition(ClipboardCapture.entry(from: board) == nil, "Unreadable \(type) on another item")
        }
        let privateType = NSPasteboard.PasteboardType("com.example.private-copy")
        let ignored = ClipboardFilter(ignoredTypes: [privateType.rawValue])
        board.clearContents(); board.writeObjects(items([("First", .string)], [("Second", .string), ("marker", privateType)]))
        precondition(ClipboardCapture.entry(from: board, filter: ignored) == nil, "An ignored type on a later item excludes the copy")
        for count in [32, 33] {
            board.clearContents()
            let batch = (0..<count).map { index in
                let item = NSPasteboardItem()
                item.setString("Item \(index)", forType: .string)
                return item
            }
            precondition(board.writeObjects(batch))
            let copy = ClipboardCapture.entry(from: board)
            precondition(count == 32 ? copy?.representations.count == count : copy == nil, "Never save a partial copy")
        }
        // Paste queue: in order, newest first, deduplication and the limit.
        var queue = PasteQueue()
        for text in ["one", "two", "two", "three"] { queue.add(ClipboardEntry(text: text)) }
        precondition(queue.count == 3 && queue.next?.text == "one")
        precondition(queue.advance()?.text == "two" && queue.advance()?.text == "three" && queue.advance() == nil && queue.isEmpty)
        queue.order = .newestFirst
        for text in ["a", "b", "c"] { queue.add(ClipboardEntry(text: text)) }
        precondition(queue.next?.text == "c" && queue.advance()?.text == "b")
        queue.clear()
        for index in 0..<60 { queue.add(ClipboardEntry(text: "\(index)")) }
        precondition(queue.count == 50 && queue.items.first?.text == "10")
        // Search modes, sorting, pins and copy counts.
        var library = ClipboardHistory(historyLimit: 10)
        library.record("alpha beta", at: Date(timeIntervalSince1970: 1))
        library.record("gamma", at: Date(timeIntervalSince1970: 2))
        library.record("alpha beta", at: Date(timeIntervalSince1970: 3))
        precondition(library.entries.first?.copyCount == 2 && library.entries.first?.firstDate == Date(timeIntervalSince1970: 1))
        precondition(library.matching("abt", mode: .fuzzy, order: .lastCopied, pinsFirst: nil).map(\.text) == ["alpha beta"])
        precondition(library.matching("abt", mode: .exact, order: .lastCopied, pinsFirst: nil).isEmpty)
        precondition(library.matching("^gam+a$", mode: .regex, order: .lastCopied, pinsFirst: nil).map(\.text) == ["gamma"])
        precondition(library.matching("(", mode: .regex, order: .lastCopied, pinsFirst: nil).isEmpty, "A bad pattern matches nothing")
        precondition(library.matching("gma", mode: .mixed, order: .lastCopied, pinsFirst: nil).map(\.text) == ["gamma"])
        precondition(library.matching("alpha", mode: .mixed, order: .lastCopied, pinsFirst: nil).map(\.text) == ["alpha beta"],
                     "Mixed stops at exact matches instead of adding fuzzy ones")
        precondition(library.matching("", mode: .exact, order: .firstCopied, pinsFirst: nil).map(\.text) == ["alpha beta", "gamma"])
        precondition(library.matching("", mode: .exact, order: .mostCopied, pinsFirst: nil).first?.text == "alpha beta")
        _ = library.toggleFavorite(library.entries.first { $0.text == "gamma" }!.id)
        precondition(library.matching("", mode: .exact, order: .lastCopied, pinsFirst: true).first?.text == "gamma")
        precondition(library.matching("", mode: .exact, order: .lastCopied, pinsFirst: false).last?.text == "gamma")
        library.historyLimit = 1; library.record("delta")
        precondition(library.entries.filter { !$0.isFavorite }.map(\.text) == ["delta"], "A smaller limit trims history, keeping pins")
        // Older saved clips decode with defaults for the newer fields.
        let legacy = #"{"id":"00000000-0000-0000-0000-000000000009","text":"old","date":0,"isFavorite":false}"#
        let old = try JSONDecoder().decode(ClipboardEntry.self, from: Data(legacy.utf8))
        precondition(old.copyCount == 1 && old.firstDate == old.date && old.representations.isEmpty)
        precondition(ClipboardEntry(text: "#3E6A34").hexColor != nil && ClipboardEntry(text: "#fff").hexColor != nil
                     && ClipboardEntry(text: "#nope").hexColor == nil)
        // @ and # filters, snippets, auto-delete, case copies, Maccy import and encryption at rest.
        var tagged = ClipboardHistory(historyLimit: 20)
        var link = ClipboardEntry(text: "https://example.com/a", date: Date(timeIntervalSince1970: 10)); link.sourceName = "Safari"
        tagged.record(link)
        var picture = ClipboardEntry(text: "Image", date: Date(timeIntervalSince1970: 20)); picture.representations = [["public.png": Data([1])]]
        picture.recognizedText = "Boarding pass gate 22"; picture.sourceName = "Preview"
        tagged.record(picture)
        tagged.record(ClipboardEntry(text: "#3E6A34", date: Date(timeIntervalSince1970: 30)))
        let snippet = tagged.addSnippet("Thanks for reaching out!", collection: "Email")!
        precondition(snippet.isFavorite && snippet.isSnippet)
        func texts(_ q: String) -> [String] { tagged.matching(q, mode: .exact, order: .lastCopied, pinsFirst: nil).map(\.text) }
        precondition(texts("@image") == ["Image"] && texts("@link") == ["https://example.com/a"] && texts("@color") == ["#3E6A34"])
        precondition(texts("@safari") == ["https://example.com/a"] && texts("@snippet") == ["Thanks for reaching out!"])
        precondition(texts("#email") == ["Thanks for reaching out!"] && texts("gate 22") == ["Image"], "image text is searchable")
        precondition(texts("@image gate") == ["Image"] && texts("@link gate").isEmpty)
        tagged.removeUnused(olderThan: 1, now: Date(timeIntervalSince1970: 86_400 * 3))
        precondition(texts("") == ["Thanks for reaching out!"], "old clips go, snippets stay")
        // Saved files are AES-GCM sealed; older plaintext still opens; a wrong key fails.
        let key = SymmetricKey(size: .bits256)
        let stored = Data("pins and snippets".utf8)
        let sealed = try SecureStorage.seal(stored, with: key)
        precondition(SecureStorage.isSealed(sealed) && sealed.range(of: stored) == nil, "nothing readable on disk")
        let reopened = try SecureStorage.open(sealed, with: key)
        precondition(reopened == stored)
        let plaintextFile = try SecureStorage.open(stored, with: key)
        precondition(plaintextFile == stored, "legacy plaintext still reads")
        do { _ = try SecureStorage.open(sealed, with: SymmetricKey(size: .bits256)); preconditionFailure("wrong key") } catch {}
        // Maccy import, from a fixture with Maccy's schema.
        let maccy = FileManager.default.temporaryDirectory.appendingPathComponent("maccy-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: maccy) }
        var store: OpaquePointer?
        precondition(sqlite3_open(maccy.path, &store) == SQLITE_OK)
        func run(_ sql: String) { precondition(sqlite3_exec(store, sql, nil, nil, nil) == SQLITE_OK, sql) }
        run("CREATE TABLE ZHISTORYITEM (Z_PK INTEGER PRIMARY KEY, ZAPPLICATION TEXT, ZFIRSTCOPIEDAT REAL, ZLASTCOPIEDAT REAL, ZNUMBEROFCOPIES INTEGER, ZPIN TEXT, ZTITLE TEXT)")
        run("CREATE TABLE ZHISTORYITEMCONTENT (Z_PK INTEGER PRIMARY KEY, ZITEM INTEGER, ZTYPE TEXT, ZVALUE BLOB)")
        run("INSERT INTO ZHISTORYITEM VALUES (1, 'com.apple.Safari', 100, 500, 3, 'b', 'link'), (2, '', 200, 300, 1, NULL, 'token'), (3, '', 50, 60, 1, NULL, 'note')")
        run("INSERT INTO ZHISTORYITEMCONTENT VALUES (1, 1, 'public.utf8-plain-text', CAST('https://example.com' AS BLOB)), (2, 2, 'public.utf8-plain-text', CAST('ghp_0123456789abcdefghijklmnopqrstuvwxyz' AS BLOB)), (3, 3, 'public.utf8-plain-text', CAST('Groceries: eggs' AS BLOB)), (4, 3, 'com.example.private', X'00')")
        sqlite3_close(store)
        let imported = MaccyImport.read(maccy, filter: ClipboardFilter())
        precondition(imported.map(\.text) == ["https://example.com", "Groceries: eggs"], "credentials stay out")
        precondition(imported[0].isFavorite && imported[0].copyCount == 3 && imported[0].sourceBundleID == "com.apple.Safari")
        precondition(imported[0].pinKey == "b", "Maccy's pin letter comes along")
        precondition(imported[0].date == Date(timeIntervalSinceReferenceDate: 500) && imported[1].representations.first?.count == 1)
        // Ignored apps and private markers apply to imports too (audit 2.75 #5).
        let maccyPrivate = FileManager.default.temporaryDirectory.appendingPathComponent("maccy-private-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: maccyPrivate) }
        precondition(sqlite3_open(maccyPrivate.path, &store) == SQLITE_OK)
        run("CREATE TABLE ZHISTORYITEM (Z_PK INTEGER PRIMARY KEY, ZAPPLICATION TEXT, ZFIRSTCOPIEDAT REAL, ZLASTCOPIEDAT REAL, ZNUMBEROFCOPIES INTEGER, ZPIN TEXT, ZTITLE TEXT)")
        run("CREATE TABLE ZHISTORYITEMCONTENT (Z_PK INTEGER PRIMARY KEY, ZITEM INTEGER, ZTYPE TEXT, ZVALUE BLOB)")
        run("INSERT INTO ZHISTORYITEM VALUES (1, 'com.example.vault', 10, 90, 1, NULL, 'a'), (2, 'com.example.notes', 10, 80, 1, NULL, 'b'), (3, 'com.example.notes', 10, 70, 1, NULL, 'c'), (4, 'com.example.notes', 10, 60, 1, NULL, 'd'), (5, 'com.example.notes', 10, 50, 1, NULL, 'e')")
        run("INSERT INTO ZHISTORYITEMCONTENT VALUES (1, 1, 'public.utf8-plain-text', CAST('from the vault app' AS BLOB)), (2, 2, 'public.utf8-plain-text', CAST('concealed copy' AS BLOB)), (3, 2, 'org.nspasteboard.ConcealedType', X'00'), (4, 3, 'org.nspasteboard.TransientType', X'00'), (5, 3, 'public.utf8-plain-text', CAST('transient copy' AS BLOB)), (6, 4, 'public.utf8-plain-text', CAST('typeit snippet' AS BLOB)), (7, 4, 'com.typeit4me.clipping', X'00'), (8, 5, 'public.utf8-plain-text', CAST('ordinary note' AS BLOB))")
        run("INSERT INTO ZHISTORYITEM VALUES (6, 'com.example.notes', 10, 40, 1, NULL, 'f'), (7, 'com.example.notes', 10, 30, 1, NULL, 'g')")
        run("INSERT INTO ZHISTORYITEMCONTENT VALUES (9, 6, 'public.utf8-plain-text', CAST('bad HTML' AS BLOB)), (10, 6, 'public.html', X'FEFF80'), (11, 7, 'public.utf8-plain-text', CAST('oversized RTF' AS BLOB)), (12, 7, 'public.rtf', zeroblob(1048577))")
        // The last clip straddles the import budget. The row holding its private marker
        // must not be lost just because only one row of this clip fits.
        run("INSERT INTO ZHISTORYITEM VALUES (8, '', 10, 20, 1, NULL, 'padding'), (9, '', 10, 10, 1, NULL, 'partial')")
        run("""
            WITH RECURSIVE padding(n) AS (
              SELECT count(*) + 1 FROM ZHISTORYITEMCONTENT
              UNION ALL SELECT n + 1 FROM padding WHERE n < 19999
            ) INSERT INTO ZHISTORYITEMCONTENT SELECT n, 8, 'test.padding', X'00' FROM padding
            """)
        run("INSERT INTO ZHISTORYITEMCONTENT VALUES (20000, 9, 'public.utf8-plain-text', CAST('partial clip' AS BLOB)), (20001, 9, 'org.nspasteboard.ConcealedType', X'00')")
        sqlite3_close(store)
        let filtered = MaccyImport.read(maccyPrivate, filter: ClipboardFilter(apps: ["com.example.vault"]))
        precondition(filtered.map(\.text) == ["ordinary note"], "Private, unreadable and incomplete items stay out of imports (got \(filtered.map(\.text)))")
        precondition(MaccyImport.read(maccyPrivate, filter: ClipboardFilter(apps: ["com.example.vault"], onlyListedApps: true)).map(\.text) == ["from the vault app"])
        // Filters: kinds, ignored types, patterns and apps.
        var filter = ClipboardFilter()
        board.clearContents(); board.setString("order 1234-5678", forType: .string)
        filter.ignoredPatterns = [#"\d{4}-\d{4}"#]
        precondition(ClipboardCapture.entry(from: board, filter: filter) == nil, "A matching pattern is not recorded")
        filter.ignoredPatterns = []
        precondition(ClipboardCapture.entry(from: board, sourceBundleID: "com.example.vault", filter: ClipboardFilter(apps: ["com.example.vault"])) == nil)
        precondition(ClipboardCapture.entry(from: board, sourceBundleID: "com.example.notes", filter: ClipboardFilter(apps: ["com.example.vault"])) != nil)
        precondition(ClipboardCapture.entry(from: board, sourceBundleID: "com.example.notes",
                                            filter: ClipboardFilter(apps: ["com.example.vault"], onlyListedApps: true)) == nil)
        filter.recordsText = false
        precondition(ClipboardCapture.entry(from: board, filter: filter) == nil, "Text is skipped when text isn't recorded")
        board.clearContents()
        let typed = NSPasteboardItem(); typed.setString("snippet", forType: .string); typed.setData(Data(), forType: .init("com.typeit4me.clipping"))
        board.writeObjects([typed])
        precondition(ClipboardCapture.entry(from: board) == nil, "Default ignored types are skipped")
        try auditChecks()
        print("Clipboard checks passed: rich-format round trip, source search, deduplication, bounded favorites, concealed and credential exclusion, image capture, size limits, the paste queue, search modes, sorting, pins, legacy decoding, filters, @/# search, image text, snippets, auto-delete, Maccy import (apps and private types), encryption at rest, stable pin letters, date-merged imports, import outcomes, the pin limit for snippets and collections, retention wording and fail-closed storage keys")
    }

    static func auditChecks() throws {
        func day(_ n: Double) -> Date { Date(timeIntervalSince1970: n * 86_400) }
        // Pin letters stay with their pins: recopying, sorting and unpinning others never move them.
        var pins = ClipboardHistory(historyLimit: 20)
        for (index, text) in ["one", "two", "three"].enumerated() { pins.record(ClipboardEntry(text: text, date: day(Double(index)))) }
        for text in ["one", "two", "three"] { precondition(pins.toggleFavorite(pins.entries.first { $0.text == text }!.id)) }
        func key(_ text: String) -> String? { pins.entries.first { $0.text == text }?.pinKey }
        precondition(key("one") == "a" && key("two") == "b" && key("three") == "c", "pins get letters in the order pinned")
        pins.record(ClipboardEntry(text: "one", date: day(9)))
        precondition(pins.entries.first?.text == "one" && key("one") == "a" && key("three") == "c", "recopying a pin keeps every letter")
        precondition(pins.toggleFavorite(pins.entries.first { $0.text == "two" }!.id))
        precondition(key("two") == nil && key("three") == "c", "unpinning frees a letter without moving the others")
        pins.record(ClipboardEntry(text: "four", date: day(10)))
        precondition(pins.toggleFavorite(pins.entries.first { $0.text == "four" }!.id) && key("four") == "b", "a new pin takes the freed letter")
        let roundTrip = try JSONDecoder().decode([ClipboardEntry].self, from: JSONEncoder().encode(pins.entries))
        var restored = ClipboardHistory(historyLimit: 20); restored.restore(roundTrip)
        precondition(restored.entries.map(\.pinKey) == pins.entries.map(\.pinKey), "letters are saved with pins")
        // Pins saved before letters existed get them once, earliest copied first.
        var legacyPins = ClipboardHistory(historyLimit: 20)
        legacyPins.restore([ClipboardEntry(text: "newer", date: day(5), isFavorite: true), ClipboardEntry(text: "older", date: day(1), isFavorite: true)])
        precondition(legacyPins.entries.map(\.pinKey) == ["b", "a"])
        precondition(!ClipboardHistory.pinLetters.contains("n") && !ClipboardHistory.pinLetters.contains("p") && !ClipboardHistory.pinLetters.contains("u"))
        // Pins keep to their budget, so pinning never empties history or stops it recording; saved pins always come back.
        func large(_ name: String, pinned: Bool = false) -> ClipboardEntry {
            var clip = ClipboardEntry(text: name, isFavorite: pinned)
            clip.representations = [["public.png": Data(count: 7 * 1024 * 1024)]]
            return clip
        }
        var budget = ClipboardHistory(historyLimit: 50)
        for name in ["1", "2", "3", "4"] { budget.record(large(name)) }
        for name in ["1", "2", "3"] { precondition(budget.toggleFavorite(budget.entries.first { $0.text == name }!.id)) }
        let fourth = budget.entries.first { $0.text == "4" }!
        precondition(!budget.toggleFavorite(fourth.id) && !budget.setCollection(fourth.id, to: "Work") && budget.canPin && !budget.canPin(fourth),
                     "a clip past the pin budget is refused, whichever way it's pinned")
        precondition(budget.entries.contains { $0.id == fourth.id } && budget.pinLimitMessage.contains("24 MB"))
        precondition(budget.record(large("new")) != nil && budget.entries.first?.text == "new", "history still records at the pin budget")
        precondition(budget.addSnippet(String(repeating: "x", count: 300 * 1024)) == nil && budget.snippetRefusal(String(repeating: "x", count: 300 * 1024)) != nil,
                     "a huge snippet is refused and says why")
        precondition(budget.addSnippet("  ") == nil && budget.snippetRefusal("  ") == nil, "blank text just isn't saved")
        let savedPins = (0..<6).map { large("pin \($0)", pinned: true) }
        var overBudget = ClipboardHistory(historyLimit: 50); overBudget.restore(savedPins)
        precondition(overBudget.entries.map(\.id) == savedPins.map(\.id), "saved pins past the budget come back, in order")
        var pinsOnly = ClipboardHistory(historyLimit: 50); pinsOnly.restorePins(savedPins)
        precondition(pinsOnly.entries.map(\.id) == savedPins.map(\.id), "the pins file does too")
        // Clips with no text have only a stand-in word, which is never pasted as text.
        var stillImage = ClipboardEntry(text: "Image"); stillImage.representations = [["public.png": Data([1])]]
        var rich = ClipboardEntry(text: "Rich text"); rich.representations = [["public.rtf": Data([1])]]
        var typedWord = ClipboardEntry(text: "Image"); typedWord.representations = [["public.utf8-plain-text": Data("Image".utf8)]]
        precondition(!stillImage.hasText && !rich.hasText && typedWord.hasText && ClipboardEntry(text: "snippet").hasText)
        // The same answers as before from a matcher made once per query.
        precondition(ClipboardSearch.matcher(query: "^gam+a$", mode: .regex)("gamma") && !ClipboardSearch.matcher(query: "(", mode: .regex)("(")
                     && ClipboardSearch.matcher(query: "gma", mode: .mixed)("gamma") && ClipboardSearch.matcher(query: "  ", mode: .exact)("x"))
        // A copy that merges into an earlier clip reports the earlier identity (so its image is read under it).
        var merged = ClipboardHistory(historyLimit: 5)
        let first = merged.record(ClipboardEntry(text: "same", date: day(1)))
        precondition(first != nil && merged.record(ClipboardEntry(text: "same", date: day(2))) == first)
        // The pin limit covers snippets and filing into collections.
        var full = ClipboardHistory(historyLimit: 10, favoriteLimit: 2)
        full.record("loose")
        precondition(full.addSnippet("a") != nil && full.addSnippet("b") != nil && full.addSnippet("c") == nil && !full.canPin)
        let loose = full.entries.first { $0.text == "loose" }!
        precondition(!full.setCollection(loose.id, to: "Work") && full.entries.first { $0.id == loose.id }?.tags == [],
                     "filing would pin past the limit, so it's refused")
        let snippetID = full.entries.first { $0.text == "a" }!.id
        precondition(full.setCollection(snippetID, to: "Work"), "a pin can always be filed")
        precondition(full.setCollection(loose.id, to: nil), "taking a clip out of a collection never needs a pin")
        // Imports merge by date: newer clips here stay, older imports don't push them out,
        // existing dates aren't made older, pins past the limit come in as clips, letters don't collide.
        var mine = ClipboardHistory(historyLimit: 3, favoriteLimit: 2)
        mine.record(ClipboardEntry(text: "mine old", date: day(1)))
        mine.record(ClipboardEntry(text: "mine new", date: day(20)))
        mine.record(ClipboardEntry(text: "shared", date: day(15)))
        precondition(mine.toggleFavorite(mine.entries.first { $0.text == "mine old" }!.id))
        precondition(mine.entries.first { $0.text == "mine old" }?.pinKey == "a")
        var maccyOld = ClipboardEntry(text: "maccy old", date: day(2))
        maccyOld.firstDate = day(2)
        var maccyNewer = ClipboardEntry(text: "maccy newer", date: day(18))
        maccyNewer.firstDate = day(18)
        var maccyShared = ClipboardEntry(text: "shared", date: day(3)); maccyShared.firstDate = day(0); maccyShared.copyCount = 7
        var maccyPinA = ClipboardEntry(text: "maccy pin a", date: day(4), isFavorite: true); maccyPinA.pinKey = "a"
        var maccyPinB = ClipboardEntry(text: "maccy pin b", date: day(5), isFavorite: true); maccyPinB.pinKey = "b"
        let landed = mine.merge([maccyNewer, maccyPinB, maccyPinA, maccyShared, maccyOld])
        let texts = mine.entries.map(\.text)
        precondition(texts.contains("mine new") && texts.contains("maccy newer") && texts.contains("shared"), "newest clips overall are kept: \(texts)")
        precondition(!texts.contains("maccy old"), "an older import doesn't push out newer clips")
        let shared = mine.entries.first { $0.text == "shared" }!
        precondition(shared.date == day(15) && shared.firstDate == day(0) && shared.copyCount == 7, "an existing clip keeps its newer date")
        precondition(mine.entries.filter(\.isFavorite).count == 2, "the pin limit holds")
        precondition(mine.entries.first { $0.text == "mine old" }?.pinKey == "a", "existing letters win")
        let pinnedImport = mine.entries.first { $0.isFavorite && $0.text != "mine old" }!
        precondition(pinnedImport.pinKey == "b", "a free Maccy letter is kept, a taken one isn't reused")
        precondition(mine.entries.map(\.date) == mine.entries.map(\.date).sorted(by: >), "history stays newest first")
        let kept = mine.kept(landed)
        precondition(kept.pins == 1 && kept.clips == mine.entries.filter { !$0.isFavorite && $0.text != "mine new" }.count,
                     "what's reported is what was kept (\(kept))")
        precondition(MaccyImport.newest([ClipboardEntry(text: "1"), ClipboardEntry(text: "p", isFavorite: true), ClipboardEntry(text: "2"),
                                         ClipboardEntry(text: "3")], historyLimit: 2).map(\.text) == ["1", "p", "2"])
        // Outcome wording separates nothing to import from an unreadable store.
        precondition(MaccyImport.Outcome.imported(clips: 180, pins: 12).message == "Imported 180 clips and 12 pins.")
        precondition(MaccyImport.Outcome.imported(clips: 1, pins: 0).message == "Imported 1 clip.")
        precondition(MaccyImport.Outcome.nothingToImport.message != MaccyImport.Outcome.unreadable("x").message)
        precondition(MaccyImport.Outcome.cancelled.message == nil)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("clipboard-checks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let notDatabase = scratch.appendingPathComponent("Storage.sqlite")
        try Data("not a database".utf8).write(to: notDatabase)
        do { _ = try MaccyImport.load(notDatabase, filter: ClipboardFilter()); preconditionFailure("garbage reads as empty") } catch is MaccyImport.Unreadable {}
        do { _ = try MaccyImport.load(scratch.appendingPathComponent("missing.sqlite"), filter: ClipboardFilter()); preconditionFailure("missing file") } catch is MaccyImport.Unreadable {}
        let otherSchema = scratch.appendingPathComponent("Other.sqlite")
        var store: OpaquePointer?
        precondition(sqlite3_open(otherSchema.path, &store) == SQLITE_OK)
        precondition(sqlite3_exec(store, "CREATE TABLE ZSOMETHINGELSE (Z_PK INTEGER PRIMARY KEY)", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(store)
        do { _ = try MaccyImport.load(otherSchema, filter: ClipboardFilter()); preconditionFailure("schema mismatch") } catch is MaccyImport.Unreadable {}
        precondition(MaccyImport.read(otherSchema, filter: ClipboardFilter()).isEmpty)
        // The retention note follows the settings instead of always saying everything clears.
        precondition(ClipboardHistory.retentionNote(savesHistory: false, clearsOnQuit: false, keepsPins: true).contains("pins and snippets are kept"))
        precondition(ClipboardHistory.retentionNote(savesHistory: false, clearsOnQuit: false, keepsPins: false).contains("along with pins"))
        precondition(ClipboardHistory.retentionNote(savesHistory: true, clearsOnQuit: false, keepsPins: false).contains("kept after MacSpaces quits"))
        precondition(ClipboardHistory.retentionNote(savesHistory: true, clearsOnQuit: true, keepsPins: false).contains("pins and snippets are kept"))
        // A storage key that exists but can't be read is never replaced (that would orphan everything saved with it).
        struct TestKey: Codable, Equatable { var value: Data }
        let keyURL = scratch.appendingPathComponent("storage-key.json")
        let made = try SecureStorage.loadOrCreate(TestKey.self, at: keyURL) { TestKey(value: Data([1, 2, 3])) }
        let again = try SecureStorage.loadOrCreate(TestKey.self, at: keyURL) { TestKey(value: Data([9])) }
        precondition(again == made, "an existing key is reused")
        let damaged = Data("{\"value\": truncated".utf8)
        try damaged.write(to: keyURL)
        do {
            _ = try SecureStorage.loadOrCreate(TestKey.self, at: keyURL) { TestKey(value: Data([9])) }
            preconditionFailure("an unreadable key was replaced")
        } catch is SecureStorage.KeyUnreadable {}
        let keyOnDisk = try Data(contentsOf: keyURL)
        precondition(keyOnDisk == damaged, "the unreadable key file is kept byte for byte")
    }
}
