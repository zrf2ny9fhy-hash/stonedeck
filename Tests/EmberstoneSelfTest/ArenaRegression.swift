import Foundation
@testable import EmberstoneCore

extension CoreChecks {
    static func arenaRedraftReplay() throws {
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        let logs = DecksLogParser()
        let deckLines = ["Decks.SaveDeck() - Finished Editing Deck:", "### 测试套牌", "# Deck ID: 555", "# " + code]
            .enumerated().map { index, text in
                "D 15:22:36.2015430 [Decks] " + (index == 0 ? "" : "CollectionDeck.LogDeckStringInformation() - ") + text
            }
        _ = logs.feed(Array(deckLines.prefix(2)))
        guard let edit = logs.feed(Array(deckLines.suffix(2))).finishedEditingDeck else {
            fail("未解出 Decks.log 最终牌表")
            return
        }
        let expected = edit.cards.flatMap { Array(repeating: $0.cardID, count: $0.count) }.sorted()
        expect(expected.count == 30)
        var old = expected
        let added = old.removeFirst()
        old.append("OLD")
        let header = "DraftManager.OnChoicesAndContents - Draft Deck ID: 555, Hero Card = HERO_09"
        let active = "SetDraftMode - ACTIVE_DRAFT_DECK"
        func list(_ cards: [String]) -> [String] {
            [header] + cards.map { "DraftManager.OnChoicesAndContents - Draft deck contains card " + $0 } + [active]
        }
        let stale = ArenaDeckRecord(deckID: "555", name: "旧", heroClassRaw: nil, code: nil,
                                   cards: old.map { DeckCardEntry(cardID: $0, count: 1) })
        for early in [true, false] {
            let parser = ArenaLogParser()
            parser.feed(list(old))
            parser.feed("SetDraftMode - REDRAFTING")
            let picks = [added, "X", "Y", "Z", "W"]
            for pick in picks { parser.feed("Client chooses: 测试 (" + pick + ")") }
            expect(parser.state.previewCards(saved: stale).sorted() == (old + picks).sorted())
            var incomplete = edit
            incomplete.cards.removeLast()
            expect(!parser.confirm(incomplete))
            if !early {
                parser.feed(active)
                parser.feed(list(Array(old.prefix(28))))
                expect(parser.state.redraftPicks == picks, "局部刷新清空了重选")
            }
            expect(parser.confirm(edit))
            parser.feed(list(Array(old.prefix(28))))
            expect(parser.state.previewCards(saved: stale).sorted() == expected, "旧缓存覆盖最终牌表")
            expect(parser.state.redraftPicks.isEmpty)
            parser.feed("DraftManager.OnBegin - Got new draft deck with ID: 556")
            expect(!parser.confirm(edit))
            expect(parser.state.previewCards(saved: stale).isEmpty)
        }
        for delay in [1.0, 10.0] {
            let parser = ArenaLogParser()
            expect(!parser.receiveEdit(edit, at: 10))
            parser.feed(list(old) + ["SetDraftMode - REDRAFTING", "Client chooses: 测试 (" + added + ")", active])
            let snapshot = parser.finishBatch(at: 10 + delay)
            expect((snapshot.confirmed != nil) == (delay < 5))
            if delay < 5 { expect(snapshot.previewCards(saved: stale).sorted() == expected) }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        ArenaDeckStore.save(["555": ArenaDeckRecord(deckID: "555", name: "新", heroClassRaw: nil,
                                                    code: code, cards: edit.cards)], to: url)
        let restarted = ArenaLogParser()
        restarted.feed(list(Array(old.prefix(28))))
        expect(restarted.state.previewCards(saved: ArenaDeckStore.load(from: url)["555"]).sorted() == expected)
    }

    static func arenaMatchIdentity() {
        let first = MatchRecord(deckName: "同套牌", heroClassRaw: "MAGE", opponentClassRaw: "ROGUE",
                                resultRaw: "win", turns: 13, modeRaw: "arena", gameID: "one")
        var next = first
        next.id = UUID()
        next.gameID = "two"
        next.date = first.date.addingTimeInterval(600)
        expect(MatchRecord.uniqueGames([first, next, first]) == [next, first])
        var legacy = first
        legacy.gameID = nil
        next.gameID = nil
        expect(MatchRecord.uniqueGames([legacy, next, legacy]) == [next, legacy])
    }

    static func lobbyRatingIsolation() {
        var gate = LobbyRatingGate()
        expect(gate.observe(arena: true, battlegrounds: false, rating: 996, at: 1) == nil)
        expect(gate.observe(arena: true, battlegrounds: false, rating: 996, at: 2) == .arena)
        expect(gate.observe(arena: true, battlegrounds: true, rating: 996, at: 3) == nil)
        expect(gate.observe(arena: false, battlegrounds: true, rating: 1028, at: 4) == nil)
        expect(gate.observe(arena: false, battlegrounds: true, rating: 1028, at: 5) == .battlegrounds)
        expect(gate.observe(arena: true, battlegrounds: false, rating: 1028, at: 6) == nil)
        expect(gate.observe(arena: true, battlegrounds: false, rating: 996, at: 7) == nil)
        expect(gate.observe(arena: true, battlegrounds: false, rating: 996, at: 20) == nil)
        expect(gate.observe(arena: true, battlegrounds: false, rating: 996, at: 21) == .arena)
    }
}
