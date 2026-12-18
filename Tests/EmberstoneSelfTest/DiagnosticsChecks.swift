import Foundation
@testable import EmberstoneCore

extension CoreChecks {
    static func diagnosticReplay() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let store = TraceStore(root: root)
        let p = PowerLogParser(), a = ArenaLogParser(), d = DecksLogParser()
        var batches = DemoScript.standard().steps.map(\.lines)
        var arenaLines = ["DraftManager.OnChoicesAndContents - Draft Deck ID: 12, Hero Card = HERO_05", "SetDraftMode - ACTIVE_DRAFT_DECK"]
        var deckLines = ["Decks.SaveDeck() - Finished Editing Deck:"]
        let source = ProcessInfo.processInfo.environment["STONEDECK_TRACE_FIXTURE"]
        if let source {
            func read(_ name: String) throws -> [String] {
                let url = URL(fileURLWithPath: source).appendingPathComponent(name + ".log")
                return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
            }
            let lines = try read("Power")
            batches = stride(from: 0, to: lines.count, by: 300).map { Array(lines[$0..<min(lines.count,$0+300)]) }
            arenaLines = try read("Arena")
            deckLines = try read("Decks")
        }
        try store.append(TraceEvent(.power, reset: true))
        try store.append(TraceEvent(.power, lines: ["partial"]))
        var arena = TraceEvent(.arena, lines: arenaLines)
        arena.expected = TraceEvent.summary(a.feed(arenaLines))
        try store.append(arena)
        var decks = TraceEvent(.decks, lines: deckLines)
        decks.expected = TraceEvent.summary(d.feed(deckLines))
        try store.append(decks)
        for lines in batches {
            p.feed(lines)
            var event = TraceEvent(.power, lines: lines)
            event.expected = p.snapshot().map(TraceEvent.summary)
            try store.append(event)
        }
        try store.append(TraceEvent(.marker), png: Data([1,2,3]))
        let clean = try store.run()
        print("Trace: compared=\(clean.checked) differences=\(clean.differences) skipped=\(clean.skipped)")
        expect(clean.checked > 2 && clean.differences == 0 && clean.markers == 1 && clean.skipped >= 1)
        var wrong = TraceEvent(.power, lines: [])
        wrong.expected = ["回合": "-1"]
        try store.append(wrong)
        let mismatch = try store.run()
        expect(mismatch.differences == 1 && mismatch.firstDifference != nil)
        let export = root.appendingPathExtension("zip")
        defer { try? fm.removeItem(at: export) }
        try store.export(to: export)
        let header = try Data(contentsOf: export).prefix(2)
        expect(header == Data([80,75]))
        let used = try store.prune(days: 7, limit: 500_000_000)
        expect(used > 0)
        let empty = try store.prune(days: 7, limit: 1)
        expect(empty == 0)
        try store.append(TraceEvent(.marker))
        for file in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-9*86400)], ofItemAtPath: file.path)
        }
        let expired = try store.prune(days: 7, limit: 500_000_000)
        expect(expired == 0)
        try store.append(TraceEvent(.marker))
        try store.clear()
        let report = try store.run()
        expect(report.markers == 0 && report.checked == 0)
    }
}
