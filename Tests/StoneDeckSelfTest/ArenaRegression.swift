import Foundation
@testable import StoneDeckCore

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

extension CoreChecks {
    static func reconnectAndRewards() {
        let parser = ArenaLogParser()
        let header = "DraftManager.OnChoicesAndContents - Draft Deck ID: 123, Hero Card = HERO_09"
        let active = "SetDraftMode - ACTIVE_DRAFT_DECK"
        let redraft = "SetDraftMode - REDRAFTING"
        let pick = "D 11:12:01.0000000 [Arena] Client chooses: 甲 (A)"
        let second = "D 11:12:03.0000000 [Arena] Client chooses: 甲 (A)"
        parser.feed([header, active, redraft, pick])
        parser.reconnect()
        expect(parser.state.deckID == nil)
        parser.feed([header, active, redraft, pick, second])
        expect(parser.state.redraftPicks == ["A","A"])
        parser.feed([active, redraft, second])
        expect(parser.state.redraftPicks == ["A","A"])
        let deck = CollectionDeck(id: "123", name: "测试", code: "test",
                                  cards: [DeckCardEntry(cardID: "A", count: 30)], heroClassRaw: nil, format: nil)
        expect(parser.confirm(deck))
        parser.feed([redraft, "Client chooses: 乙 (B)"])
        expect(parser.state.previewCards(saved: nil).count == 31)
        parser.reconnect()
        parser.feed([header, active])
        expect(parser.state.previewCards(saved: nil).last == "B")
        parser.feed("SetDraftMode - IN_REWARDS")
        expect(parser.state.phase == .rewards && parser.state.redraftPicks.isEmpty)
        expect(!parser.confirm(deck))
        parser.reconnect()
        parser.feed([header, active])
        expect(parser.state.confirmed == nil)
        parser.feed([redraft, pick])
        parser.reconnect()
        parser.feed([header.replacingOccurrences(of: "123", with: "456"), active])
        expect(parser.state.redraftPicks.isEmpty && parser.state.confirmed == nil)
    }

    static func lobbyPagesAndDuration() {
        expect(LobbyPage.resolve(titles: ["标淮对战", "选择套牌"], arena: false, battlegrounds: false) == .ranked(.standard))
        expect(LobbyPage.resolve(titles: ["标淮对战", "狂野"], arena: false, battlegrounds: false) == .conflict)
        expect(LobbyPage.resolve(titles: ["标准模式"], arena: false, battlegrounds: false) == .ranked(.standard))
        expect(LobbyPage.resolve(titles: ["狂野"], arena: false, battlegrounds: false) == .ranked(.wild))
        expect(LobbyPage.resolve(titles: ["标准","狂野"], arena: false, battlegrounds: false) == .conflict)
        expect(LobbyPage.resolve(titles: ["标准"], arena: true, battlegrounds: false) == .conflict)
        expect(LobbyPage.resolve(titles: [], arena: true, battlegrounds: true) == .conflict)
        expect(LobbyPage.resolve(titles: [], arena: false, battlegrounds: false) == .unknown)
        expect(LobbyPage.resolve(titles: [], arena: true, battlegrounds: false) == .arena)
        expect(LobbyPage.resolve(titles: [], arena: false, battlegrounds: true) == .battlegrounds)
        let now = Date()
        var replay = ReplayDocument(id: "test", startedAt: now, endedAt: now.addingTimeInterval(547),
            deckName: "", localHeroClassRaw: "", opponentHeroClassRaw: "", resultRaw: "win", modeRaw: nil, frames: [])
        expect(replay.durationLabel == "9:07")
        replay.endedAt = now.addingTimeInterval(-1)
        expect(replay.durationLabel == "时长未知")
        replay.endedAt = nil
        expect(replay.durationLabel == "时长未知")
    }
}

extension CoreChecks {
    static func combatFocus() {
        expect(TrackerFocus.deck.includes("deck-generated") && !TrackerFocus.hand.includes("deck-generated"))
        expect(TrackerFocus.matches(name: "白银之手骑士", cost: 5, query: "白银", mana: 5))
        expect(!TrackerFocus.matches(name: "白银之手骑士", cost: 5, query: "白银", mana: 3))
        expect(!TrackerFocus.matches(name: "白银之手骑士", cost: 5, query: "白金", mana: nil))
        expect(TrackerFocus.matches(name: "Silver Knight", cost: 9, query: "ＳＩＬＶＥＲ", mana: 7))
        expect(TrackerFocus.matches(name: "奉献", cost: 4, query: "", mana: 4))
        let odds = DrawForecast(total: 20, counts: ["A": 2, "B": 18], unknown: 0, hasBottom: false)
        for (draws, value) in [(1, 0.1), (2, 0.19473684210526316), (3, 0.28421052631578947)] {
            expect(abs((odds.chance(cardID: "A", draws: draws) ?? -1) - value) < 1e-10)
        }
        expect(odds.chance(cardID: "B", draws: 3) == 1)
        expect(odds.chance(cardID: "A", draws: 0) == nil)
        expect(odds.chance(cardID: "A", draws: 4) == nil)
        expect(odds.chance(cardID: "C", draws: 1) == nil)
        let bottom = DrawForecast(total: 1, counts: ["A": 1], unknown: 0, hasBottom: true)
        expect(bottom.blocker == .bottom && bottom.chance(cardID: "A", draws: 1) == nil)
        expect(DrawForecast(total: 1, counts: ["A": 1], unknown: 0, hasBottom: false).chance(cardID: "A", draws: 3) == 1)
        expect(DrawForecast(total: 2, counts: ["A": 1], unknown: 1, hasBottom: false).blocker == .incomplete)
        expect(DrawForecast(total: 2, counts: ["A": 1], unknown: 0, hasBottom: false).blocker == .mismatch)
        expect(DrawForecast(total: 0, counts: [:], unknown: 0, hasBottom: false).blocker == .empty)

        var clock = ActionClock()
        clock.change(player: 3, at: 86390)
        clock.change(player: 3, at: 86398)
        clock.change(player: 2, at: 5)
        expect(clock.seconds(for: 3, now: 15) == 15)
        expect(clock.seconds(for: 2, now: 15) == 10)
        clock.change(player: nil, at: 20)
        expect(clock.seconds(for: 2, now: 45) == 15)
        expect(ActionClock.interval(from: 50, to: 20) == nil)
        expect(ActionClock.interval(from: 1, to: 5000) == nil)
        let parser = PowerLogParser()
        var hidden = false, tracked = false
        for (index, step) in DemoScript.standard().steps.enumerated() {
            parser.feed(step.lines)
            guard let snap = parser.snapshot() else { continue }
            if index == 1 {
                expect(snap.opponentSlots.count == 5 && snap.opponentSlots.allSatisfy { $0.label == "起" })
            }
            expect(snap.opponentSlots.count == snap.opponent.handCount)
            expect(snap.opponentSlots.map(\.position) == snap.opponentSlots.map(\.position).sorted())
            expect(snap.opponentSlots.compactMap(\.knownName).sorted() == snap.opponentKnownHand.map(\.name).sorted())
            hidden = hidden || snap.opponentSlots.contains { $0.knownName == nil && $0.entered != nil }
            tracked = tracked || snap.actionClock.active == snap.opponent.id
        }
        expect(hidden && tracked, "演示日志应存在隐藏手牌入手记录和对手行动记录")
        for prefix in ["", "opp-"] {
            for key in ["deck", "deck-bottom", "hand", "board", "other"] {
                let zone = prefix + key
                expect(TrackerFocus.all.includes(zone))
                expect(TrackerFocus.allCases.filter { $0 != .all && $0.includes(zone) }.count == 1)
            }
            expect(TrackerFocus.deck.includes(prefix + "deck-bottom"))
            expect(!TrackerFocus.deck.includes(prefix + "hand"))
        }
        expect(TrackerFocus.log.includes("opp-secret-candidates"))
        expect(TrackerFocus.log.includes("discoveries"))
        expect(TrackerFocus.log.includes("key-cards"))
        expect(TrackerFocus.allCases.allSatisfy { $0.includes("dynamic-link") })
        expect([0,1,2,11,12,13].map(TrackerFocus.roundLabel) == ["起手","第1回合","第1回合","第6回合","第6回合","第7回合"])
        expect([0,1,5,6,7,8,12].map(TrackerFocus.manaBucket) == [0,1,5,6,7,7,7])
    }
}

extension CoreChecks {
    static func arenaCollectionRouting() throws {
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        func lines(_ header: String, _ id: String) -> [String] {
            [header, "### 同名套牌", "# Deck ID: " + id, "# " + code]
        }
        let edit = lines("Finished Editing Deck:", "42")
        let start = lines("Starting Arena Game With Deck:", "42")
        let ordinary = lines("Finished Editing Deck:", "88")
        let parser = DecksLogParser()
        let cached = parser.feed(ordinary + edit).collectionDecks
        expect(cached.count == 2)
        expect(parser.markArena("42")?.id == "42")
        expect(parser.collectionDecks.map(\.id) == ["88"])
        parser.resetStream()
        let saved = parser.feed(edit)
        expect(saved.finishedEditingDeck?.id == "42" && !saved.collectionChanged)
        expect(saved.arenaSnapshots.first?.totalCards == 30)
        let cold = DecksLogParser()
        cold.restoreCollection(cached, arenaIDs: ["42"])
        expect(cold.collectionDecks.map(\.id) == ["88"])
        expect(cold.feed(edit).collectionDecks.map(\.id) == ["88"])
        for batch in [ordinary + start + edit, ordinary + edit + start] {
            let update = DecksLogParser().feed(batch)
            expect(update.collectionDecks.map(\.id) == ["88"])
            expect(update.arenaSnapshots.map(\.id) == ["42"])
        }
        if let path = ProcessInfo.processInfo.environment["STONEDECK_TRACE_FIXTURE"] {
            let url = URL(fileURLWithPath: path).appendingPathComponent("Decks.log")
            let raw = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
            let total = DecksLogParser().feed(raw)
            let split = DecksLogParser()
            var arena = Set<String>()
            for line in raw {
                let update = split.feed([line])
                arena.formUnion(update.arenaSnapshots.map(\.id))
            }
            expect(total.collectionDecks.map(\.id) == split.collectionDecks.map(\.id))
            expect(Set(total.arenaSnapshots.map(\.id)) == arena)
            expect(arena.isDisjoint(with: total.collectionDecks.map(\.id)))
            print("Routing: constructed=\(total.collectionDecks.count) arena=\(arena.count)")
        }
    }
}

extension CoreChecks {
    static func questDiscrimination() throws {
        let entity = Entity(id: 1)
        entity.tags["QUEST"] = "1"
        expect(entity.secretZoneKind(cardID: "", cardDB: .shared) == .quest)
        entity.tags = ["QUEST_PROGRESS_TOTAL": "6"]
        expect(entity.secretZoneKind(cardID: "TLC_817t", cardDB: .shared) == .quest)
        entity.tags = ["SECRET": "1"]
        expect(entity.secretZoneKind(cardID: "EX1_287", cardDB: .shared) == .secret)
        entity.tags = ["OBJECTIVE": "1"]
        expect(entity.secretZoneKind(cardID: "", cardDB: .shared) == .objective)
        entity.tags["OBJECTIVE_AURA"] = "1"
        expect(entity.secretZoneKind(cardID: "", cardDB: .shared) == .aura)
        entity.tags = [:]
        expect(entity.secretZoneKind(cardID: "TIME_700", cardDB: .shared) == .aura)
        expect(TrackerFocus.log.includes("opp-auras") && TrackerFocus.deck.includes("deck-candidates"))
        expect(TrackerFocus.log.includes("opp-quests"))
        guard let path = ProcessInfo.processInfo.environment["STONEDECK_QUEST_LOG"] else { return }
        let parser = PowerLogParser()
        var checked = false
        for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
            parser.feed(String(line))
            if line.contains("TLC_817t2"), line.contains("QUEST_PROGRESS"), let s = parser.snapshot() {
                let tasks = s.opponentQuests.filter { $0.cardID.hasPrefix("TLC_817") }
                guard tasks.count == 3 else { continue }
                expect(!s.opponentSecrets.contains { $0.cardID.hasPrefix("TLC_817") })
                expect(tasks.filter { $0.total == 6 }.count == 2)
                checked = true
                print("Quest replay: tasks=\(tasks.count) secrets=\(s.opponentSecrets.count)")
                break
            }
        }
        expect(checked)
    }
}

extension CoreChecks {
    static func arenaOpeningBundle() {
        let parser = ArenaLogParser()
        parser.feed(["DraftManager.OnBegin - Got new draft deck with ID: 55",
                     "DraftManager.OnChosen(): hero=HERO_11q_LichKing"])
        func choose(_ card: String) { parser.feed("Client chooses: 测试 (" + card + ")") }
        for card in ["TIME_619", "WW_357", "RLK_223", "TIME_619", "TIME_619", "RLK_223"] {
            choose(card)
            expect(parser.state.cards == [card] && parser.state.browsingBundle)
        }
        for card in ["WW_002", "DEEP_016", "TIME_611", "DEEP_016"] { choose(card) }
        expect(!parser.state.browsingBundle && parser.state.openingBundlePending)
        expect(parser.state.cards == ["RLK_223", "WW_002", "DEEP_016", "TIME_611", "DEEP_016"])
        let preview = Deck(name: "预览", heroClass: .deathKnight,
                           cards: parser.state.cards.map { DeckCardEntry(cardID: $0, count: 1) })
        expect(preview.runeRequirement() == DeckRuneRequirement(blood: 1, frost: 2))
        parser.feed(["DraftManager.OnChoicesAndContents - Draft Deck ID: 55, Hero Card = HERO_11",
                     "DraftManager.OnChoicesAndContents - Draft deck contains card RLK_223",
                     "DraftManager.OnChoicesAndContents - Draft deck contains card RLK_505",
                     "SetDraftMode - DRAFTING"])
        choose("WW_357")
        expect(!parser.state.openingBundlePending)
        expect(parser.state.cards == ["RLK_223", "RLK_505", "WW_357"])
    }
}
