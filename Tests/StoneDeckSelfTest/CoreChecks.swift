import Foundation
import CoreGraphics
import ImageIO
import CoreText
import Vision
@testable import StoneDeckCore

enum CoreChecks {

    // MARK: - Card DB

    static func cardDatabaseLoads() {
        let db = CardDB.shared
        let bundled = CardDB.loadBundled()
        let pool = bundled.battlegroundsPool()
        var filter = BattlegroundsFilter()
        let solo = filter.apply(to: pool, pinned: [])
        expect(!solo.isEmpty && solo.allSatisfy { $0.isBattlegroundsPoolMinion == true && $0.isBattlegroundsDuosExclusive != true })
        filter.duos = true
        expect(filter.apply(to: pool, pinned: []).count > solo.count)
        filter.tiers = [1, 2]
        expect(Set(filter.apply(to: pool, pinned: []).compactMap(\.techLevel)) == [1, 2])
        filter.mechanic = "BATTLECRY"
        let hits = filter.apply(to: pool, pinned: [])
        expect(!hits.isEmpty && hits.allSatisfy { $0.mechanics?.contains("BATTLECRY") == true })
        if let card = hits.first {
            filter.query = "  " + card.name + "  "
            filter.pinnedOnly = true
            expect(filter.apply(to: pool, pinned: []).isEmpty)
            expect(filter.apply(to: pool, pinned: [card.id]).map(\.id) == [card.id])
            expect(card.battlegroundsPremiumDbfId.flatMap { bundled.card(dbfId: $0) } != nil)
        }
        filter = BattlegroundsFilter()
        filter.tribe = "BEAST"
        expect(!filter.apply(to: pool, pinned: []).isEmpty && filter.apply(to: pool, pinned: []).count < solo.count)
        filter.spells = true
        let spells = filter.apply(to: pool, pinned: [])
        expect(!spells.isEmpty && spells.allSatisfy { $0.isBattlegroundsPoolSpell == true })
        expect(PlayMode.resolve(gameType: "GT_BATTLEGROUNDS_DUO", formatType: "FT_WILD") == .battlegrounds)
        expect(pool.contains { $0.isBattlegroundsPoolSpell == true })
        expect(pool.contains { $0.isBattlegroundsPoolMinion == true && $0.isBattlegroundsDuosExclusive == true })
        expect(Set(pool.map { $0.id }).count == pool.count)
        expect(pool.allSatisfy { $0.isBattlegroundsPoolMinion == true || $0.isBattlegroundsPoolSpell == true })
        expect(db.count > 30_000)
        expect(db.card(id: "CORE_CS2_029")?.name == "火球术")
        expect(db.card(id: "CORE_EX1_008")?.cost == 1)
        expect(db.heroClass(forCardID: "HERO_04") == .paladin)
        expect(db.heroClass(forCardID: "HERO_08") == .mage)
        expect(db.heroClass(forCardID: "HERO_04bp") == .paladin)
        expect(db.card(id: "CORE_EX1_287")?.isSecret == true)
        expect(db.card(dbfId: 69501) != nil)
        expect(db.displayName(for: "CORE_EX1_383").contains("提里奥"))
        let tirion = db.find(byName: " 提里奥·弗丁 ")
        expect(tirion != nil)
        expect(tirion?.id.hasSuffix("EX1_383") == true)
        expect(db.displayName(for: "NOT_A_REAL_CARD") == "NOT_A_REAL_CARD")
        expect(db.displayName(for: nil) == "未知卡牌")
        // 衍生传说牌（elite=true 但 rarity 为空）：塞纳留斯之斧按传说显示（黄星 / 传说费用块）
        expect(db.card(id: "TIME_020t1")?.rarity == nil && db.card(id: "TIME_020t1")?.elite == true)
        expect(db.effectiveRarity(for: "TIME_020t1") == "LEGENDARY")
        expect(db.effectiveRarity(for: "CORE_EX1_012") == "LEGENDARY")
        expect(db.effectiveRarity(for: "CORE_YOP_001") == "COMMON")
        expect(db.effectiveRarity(for: nil) == nil)
    }

    // MARK: - Deckstring / text import

    static func deckstringImportRealDeck() throws {
        // 来自社区的真实卡组代码（狂野暗牧）
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        let outcome = try DecklistImporter.importDeck(from: code)
        let names = outcome.deck.cards.map { CardDB.shared.displayName(for: $0.cardID) }
        print("DECKSTRING IMPORT:", outcome.deck.name, outcome.deck.heroClass?.displayName ?? "-", outcome.deck.totalCards, names)
        expect(outcome.deck.totalCards == 30)
        expect(outcome.unknown.isEmpty)
        expect(outcome.deck.format == "狂野")
        expect(outcome.deck.heroClass != nil)
        expect(!names.isEmpty)
    }

    static func deckstringUnderlyingStructure() throws {
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        let decoded = try DecklistImporter.decodeDeckstring(code)
        expect(decoded.version == 1)
        expect(decoded.format == 1)
        expect(decoded.heroes.count == 1)
        expect(decoded.cards.reduce(0) { $0 + $1.count } == 30)
        expect(decoded.cards.allSatisfy { $0.count == 1 || $0.count == 2 })
    }

    /// 卡组代码导出：原始代码保留，缺失代码时能按卡牌/职业/模式生成并可被重新解码。
    static func deckExportRoundTrip() throws {
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        let imported = try DecklistImporter.importDeck(from: code)
        expect(imported.deck.code == code)
        expect(DecklistExporter.deckstring(for: imported.deck) == code)

        // 文本导入：解析模式、生成代码
        let text = """
        ### 测试骑
        # 职业：圣骑士
        # 模式：狂野模式
        #
        # 2x (1) 银色侍从
        # 1x (8) 提里奥·弗丁
        """
        let textOutcome = try DecklistImporter.importDeck(from: text)
        expect(textOutcome.deck.format == "狂野")
        expect(textOutcome.deck.code != nil)
        expect(textOutcome.unknown.isEmpty)
        let textDecoded = try DecklistImporter.decodeDeckstring(textOutcome.deck.code!)
        expect(textDecoded.format == 1)
        expect(textDecoded.cards.reduce(0) { $0 + $1.count } == 3)

        // 去掉原始代码后，按当前卡牌重新生成；解码结果应与原卡组一致
        var generated = imported.deck
        generated.code = nil
        guard let generatedCode = DecklistExporter.generatedDeckstring(for: generated) else {
            fail("应能为 30 张卡组生成代码")
            return
        }
        let original = try DecklistImporter.decodeDeckstring(code)
        let roundTrip = try DecklistImporter.decodeDeckstring(generatedCode)
        let originalCards = Dictionary(uniqueKeysWithValues: original.cards.map { ($0.dbfId, $0.count) })
        let roundTripCards = Dictionary(uniqueKeysWithValues: roundTrip.cards.map { ($0.dbfId, $0.count) })
        expect(roundTripCards == originalCards)
        expect(roundTrip.format == original.format)

        // 有未知卡牌时不应生成残缺代码
        let broken = Deck(name: "坏卡组", heroClass: .paladin, cards: [DeckCardEntry(cardID: "NOT_A_REAL_CARD_XYZ", count: 1)])
        expect(DecklistExporter.generatedDeckstring(for: broken) == nil)
    }

    static func textDeckImportWithHearthstoneExportFormat() throws {
        let text = """
        ### 报告骑
        # 职业：圣骑士
        # 模式：狂野模式
        #
        # 2x (1) 银色侍从
        # 2x (1) 叫嚣的中士
        # 2x (2) 护盾机器人
        # 1x (8) 提里奥·弗丁
        """
        let outcome = try DecklistImporter.importDeck(from: text)
        expect(outcome.deck.name == "报告骑")
        expect(outcome.deck.heroClass == .paladin)
        expect(outcome.deck.totalCards == 7)
        expect(outcome.unknown.isEmpty)
        let counts = outcome.deck.cardCounts
        expect(counts["CORE_EX1_008"] == 2)
        expect(counts["GVG_058"] == 2)
        let tirionID = CardDB.shared.find(byName: "提里奥·弗丁")?.id ?? ""
        expect(counts[tirionID] == 1)
    }

    static func textDeckImportSimpleLines() throws {
        let text = """
        2x 火球术
        寒冰箭
        1×（4）冰风雪人
        """
        let outcome = try DecklistImporter.importDeck(from: text, fallbackName: "法爷")
        expect(outcome.deck.name == "法爷")
        expect(outcome.deck.totalCards == 4)
        let counts = outcome.deck.cardCounts
        expect(counts["CORE_CS2_029"] == 2)
        expect(counts["CORE_CS2_024"] == 1)
        let yetiID = CardDB.shared.find(byName: "冰风雪人")?.id ?? ""
        expect(counts[yetiID] == 1)
        expect(outcome.deck.heroClass == .mage)
    }

    static func textDeckImportReportsUnknownCards() throws {
        let outcome = try DecklistImporter.importDeck(from: "2x 不存在的卡牌\n2x 火球术")
        print("UNKNOWN TEST:", outcome.unknown, outcome.deck.cards.map { ($0.cardID, $0.count) })
        expect(outcome.unknown == ["不存在的卡牌"])
        expect(outcome.deck.totalCards == 2)
        expect(outcome.requestedCount == 4)
    }

    static func deckImportErrors() {
        expectThrows(DeckImportError.self) {
            try DecklistImporter.importDeck(from: "   ")
        }
        expectThrows((any Error).self) {
            try DecklistImporter.importDeck(from: "完全不存在的卡组文本")
        }
        expectThrows((any Error).self) {
            try DecklistImporter.importDeck(from: "AA" + String(repeating: "!!!!", count: 10))
        }
    }

    // MARK: - Log config

    // MARK: - Log locator

    static func logLocatorUsesNewestSession() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("stonedeck-locator-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let oldSession = root.appendingPathComponent("Hearthstone_2026_12_16_13_02_02")
        let newSession = root.appendingPathComponent("Hearthstone_2026_12_16_13_32_16")
        try fm.createDirectory(at: oldSession, withIntermediateDirectories: true)
        try fm.createDirectory(at: newSession, withIntermediateDirectories: true)
        let oldLog = oldSession.appendingPathComponent("Power.log")
        try "old game".write(to: oldLog, atomically: true, encoding: .utf8)

        // 旧会话有 Power.log、新会话（炉石刚重启）还没写出日志：应等待新开局，不能沿用旧会话残留的旧对局
        expect(LogLocator.findNewestPowerLog(in: root) == nil)

        // 新会话写出 Power.log 后应切换到它（即使旧文件的修改时间因为时钟/拷贝更晚，也只认最新会话目录）
        let newLog = newSession.appendingPathComponent("Power.log")
        try "new game".write(to: newLog, atomically: true, encoding: .utf8)
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(3600)], ofItemAtPath: oldLog.path)
        expect(LogLocator.findNewestPowerLog(in: root)?.standardizedFileURL == newLog.standardizedFileURL)

        // 没有会话目录结构（自定义目录直接放 Power.log）时退回递归查找最新文件
        let custom = root.appendingPathComponent("custom")
        try fm.createDirectory(at: custom, withIntermediateDirectories: true)
        let direct = custom.appendingPathComponent("Power.log")
        try "custom".write(to: direct, atomically: true, encoding: .utf8)
        expect(LogLocator.findNewestPowerLog(in: custom)?.standardizedFileURL == direct.standardizedFileURL)
        expect(LogLocator.findNewestPowerLog(in: root.appendingPathComponent("missing")) == nil)
    }

    static func logLocatorFindsDecksLog() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("stonedeck-decks-locator-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let oldSession = root.appendingPathComponent("Hearthstone_2026_12_16_13_02_02")
        let newSession = root.appendingPathComponent("Hearthstone_2026_12_16_13_32_16")
        try fm.createDirectory(at: oldSession, withIntermediateDirectories: true)
        try fm.createDirectory(at: newSession, withIntermediateDirectories: true)
        let oldLog = oldSession.appendingPathComponent("Decks.log")
        try "old decks".write(to: oldLog, atomically: true, encoding: .utf8)
        // 新会话还没写 Decks.log：返回 nil，等待本次启动的游戏写出新日志
        expect(LogLocator.findNewestDecksLog(in: root) == nil)
        let newLog = newSession.appendingPathComponent("Decks.log")
        try "new decks".write(to: newLog, atomically: true, encoding: .utf8)
        expect(LogLocator.findNewestDecksLog(in: root)?.standardizedFileURL == newLog.standardizedFileURL)
        // 自定义目录（无会话子目录）也支持
        let custom = root.appendingPathComponent("custom")
        try fm.createDirectory(at: custom, withIntermediateDirectories: true)
        let direct = custom.appendingPathComponent("Decks.log")
        try "custom".write(to: direct, atomically: true, encoding: .utf8)
        expect(LogLocator.findNewestDecksLog(in: custom)?.standardizedFileURL == direct.standardizedFileURL)
    }

    static func logConfigMergePreservesOtherSections() throws {
        let existing = """
        [LoadingScreen]
        LogLevel=1
        FilePrinting=true

        [Power]
        LogLevel=0
        FilePrinting=false
        CustomKey=abc

        [Zone]
        LogLevel=1
        """
        let merged = LogConfigManager.mergedContent(existing: existing)
        expect(merged.contains("[LoadingScreen]"))
        expect(merged.contains("[Zone]"))
        expect(merged.contains("CustomKey=abc"))
        expect(!merged.contains("LogLevel=0"))
        expect(merged.contains("FilePrinting=true"))
        expect(merged.contains("Verbose=true"))
        expect(merged.contains("[Decks]"))
        expect(merged.contains("[Arena]"))
        let powerSections = LogConfigManager.parseSections(merged).filter { $0.name.lowercased() == "power" }
        expect(powerSections.count == 1)
        let deckSections = LogConfigManager.parseSections(merged).filter { $0.name.lowercased() == "decks" }
        expect(deckSections.count == 1)
        let arenaSections = LogConfigManager.parseSections(merged).filter { $0.name.lowercased() == "arena" }
        expect(arenaSections.count == 1)
        let clientMerged = LogConfigManager.clientMergedContent(existing: "[Log]\nFileSizeLimit.Int=10000\nCustom=1\n[Other]\nFoo=bar\n")
        expect(clientMerged.contains("[Log]"))
        expect(clientMerged.contains("FileSizeLimit.Int=-1"))
        expect(!clientMerged.contains("FileSizeLimit.Int=10000"))
        expect(clientMerged.contains("Custom=1"))
        expect(clientMerged.contains("[Other]"))
        expect(clientMerged.contains("Foo=bar"))

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("stonedeck-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let cfg = tmp.appendingPathComponent("log.config")
        expect(!LogConfigManager.isEnabled(configURL: cfg))
        let changed = try LogConfigManager.enable(configURL: cfg)
        expect(changed)
        expect(LogConfigManager.isEnabled(configURL: cfg))
        let changedAgain = try LogConfigManager.enable(configURL: cfg)
        expect(!changedAgain)
        let text = try String(contentsOf: cfg, encoding: .utf8)
        expect(text.contains("[Power]"))
        expect(text.contains("[Decks]"))
        expect(text.contains("[Arena]"))
        expect(LogConfigManager.isPowerEnabled(configURL: cfg))
        expect(LogConfigManager.isDecksEnabled(configURL: cfg))
        expect(LogConfigManager.isArenaEnabled(configURL: cfg))
        expect(LogConfigManager.isEnabled(configURL: cfg))
    }

    /// Arena.log：从 OnChoices/Client chooses 实时重建选牌，不把重选 5 张追加到 30 张。
    static func arenaLogDraftTracking() {
        let parser = ArenaLogParser()
        parser.feed([
            "D 12:00:00.0000000 Arena.Debug() - [Arena] DraftManager.OnBegin - Got new draft deck with ID: 507495951",
            "D 12:00:00.1000000 Arena.Debug() - [Arena] DraftManager.OnChosen(): hero=HERO_05 premium=STANDARD",
        ])
        expect(parser.state.phase == .drafting)
        expect(parser.state.deckID == "507495951")
        expect(parser.state.heroCardID == "HERO_05")
        expect(CardDB.shared.heroClass(forCardID: "HERO_05") == .hunter)

        parser.feed([
            "D 12:00:01.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft Deck ID: 507495951, Hero Card = HERO_05",
            "D 12:00:01.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card CORE_EX1_008",
            "D 12:00:01.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card CORE_EX1_008",
            "D 12:00:01.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card BE_325",
            "D 12:00:01.1000000 Arena.Debug() - [Arena] SetDraftMode - DRAFTING",
            "D 12:00:10.0000000 Arena.Debug() - [Arena] Client chooses: 火球术 (CORE_CS2_029)",
        ])
        expect(parser.state.cards.count == 4)
        expect(parser.state.cards.filter { $0 == "CORE_EX1_008" }.count == 2)
        expect(parser.state.cards.last == "CORE_CS2_029")

        parser.feed([
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft Deck ID: 507495951, Hero Card = HERO_05",
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card CORE_EX1_008",
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card CORE_EX1_008",
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card BE_325",
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card CORE_CS2_029",
            "D 12:00:20.0000000 Arena.Debug() - [Arena] DraftManager.OnChoicesAndContents - Draft deck contains card BE_749",
            "D 12:00:20.1000000 Arena.Debug() - [Arena] SetDraftMode - DRAFTING",
            "D 12:00:30.0000000 Arena.Debug() - [Arena] Client chooses: 鲜血邪魔 (BE_283)",
            "D 12:00:31.0000000 Arena.Debug() - [Arena] SetDraftMode - ACTIVE_DRAFT_DECK",
        ])
        expect(parser.state.cards.count == 6)
        expect(parser.state.phase == .activeDeck)

        parser.feed(["D 12:00:40.0000000 Arena.Debug() - [Arena] SetDraftMode - REDRAFTING"])
        let before = parser.state.cards
        parser.feed(["D 12:00:41.0000000 Arena.Debug() - [Arena] Client chooses: 新牌 (CORE_CS2_024)"])
        expect(parser.state.phase == .redrafting)
        expect(parser.state.cards == before)
        expect(parser.state.redraftPicks == ["CORE_CS2_024"])

        // 选完新牌但尚未弃牌时，App 可用 redraftPicks + 上一份完整 30 张推导临时 35 张。
        // 弃牌完成后由 Decks.log 的 Finished Editing Deck 调 adoptEditedDeck 写回最终 30 张。
        parser.feed(["D 12:00:50.0000000 Arena.Debug() - [Arena] SetDraftMode - ACTIVE_DRAFT_DECK"])
        expect(parser.state.phase == .activeDeck)
        expect(parser.state.redraftPicks == ["CORE_CS2_024"])
        parser.adoptEditedDeck(cards: ["CORE_EX1_008", "BE_325", "CORE_CS2_024"])
        expect(parser.state.cards.count == 3)
        expect(parser.state.redraftPicks.isEmpty)
        expect(parser.state.phase == .activeDeck)

        parser.feed(["D 12:01:00.0000000 Arena.Debug() - [Arena] DraftManager.OnBegin - Got new draft deck with ID: 777"])
        expect(parser.state.deckID == "777")
        expect(parser.state.cards.isEmpty)
        expect(parser.state.phase == .choosingHero)
    }

    /// Arena.log：选英雄阶段的 `SetDraftMode - DRAFTING` 与 `Client chooses: 英雄 (HERO_xx)` 不应算入选牌。
    /// 真实日志（见 2026-12-19 06:39 的 Arena.log）顺序：
    ///   OnBegin → SetDraftMode - DRAFTING → Client chooses 英雄(HERO_xx) → OnChosen(): hero= → 后续选牌…
    static func arenaLogChoosingHeroNotCounted() {
        let parser = ArenaLogParser()
        parser.feed([
            "D 12:00:00.0000000 Arena.Debug() - [Arena] DraftManager.OnBegin - Got new draft deck with ID: 9613875906",
            "D 12:00:00.1000000 Arena.Debug() - [Arena] SetDraftMode - DRAFTING",
            "D 12:00:01.0000000 Arena.Debug() - [Arena] Client chooses: 安海尔德 (HERO_01e)",
        ])
        // 选英雄的 Client chooses 之前不应进入 drafting，也不应把英雄算入 cards。
        expect(parser.state.heroCardID == nil)
        expect(parser.state.cards.isEmpty)
        expect(parser.state.phase == .choosingHero)

        parser.feed([
            "D 12:00:02.0000000 Arena.Debug() - [Arena] DraftManager.OnChosen(): hero=HERO_01e premium=STANDARD",
        ])
        expect(parser.state.heroCardID == "HERO_01e")
        expect(parser.state.phase == .drafting)
        expect(parser.state.cards.isEmpty)

        // 后续真正的选牌才计入。
        parser.feed(["D 12:00:03.0000000 Arena.Debug() - [Arena] Client chooses: 偃息的焰喉 (WW_375)"])
        expect(parser.state.cards == ["WW_375"])
    }

    /// 竞技场「你的等级 996」与天梯选牌页的亮星计数。
    static func arenaRatingAndRankStarsOCR() {
        typealias Line = ArenaRatingTextParser.Line
        let label = Line(text: "你的等级", box: CGRect(x: 0.4, y: 0.6, width: 0.12, height: 0.03))
        let near = Line(text: "1,250", box: CGRect(x: 0.42, y: 0.54, width: 0.08, height: 0.04))
        let far = Line(text: "888", box: CGRect(x: 0.8, y: 0.54, width: 0.08, height: 0.04))
        expect(ArenaRatingTextParser.extractNearby([label, far]) == nil)
        expect(ArenaRatingTextParser.extractNearby([near, far, label]) == 1250)
        expect(ArenaRatingTextParser.extractNearby([near, label, Line(text: "评分 6000", box: far.box)]) == nil)
        expect(ArenaRatingTextParser.extract(from: ["等级 966/1000"]) == nil)
        expect(ArenaRatingTextParser.extract(from: ["等级 12 34"]) == nil)
        expect(ArenaRatingTextParser.extract(from: ["评分：６，１２３"]) == 6123)
        // 用随包无星徽章合成缩放后的窗口，验证整条检测路径（含双位 10）。
        for tier in 1...10 {
            let position = RankPosition(league: .platinum, tier: tier)
            guard let url = RankEmblemArtwork.starlessURL(for: position),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let badge = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  let ctx = CGContext(data: nil, width: 2400, height: 1500, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                fail("内置徽章加载失败"); return
            }
            ctx.draw(badge, in: CGRect(x: 0, y: 110, width: 160, height: 160))
            let read = ctx.makeImage().flatMap { RankMedalRecognizer.recognize(image: $0) }
            expect(read?.position == position, "徽章 \(tier) 实际 \(String(describing: read))")
        }
        // 游戏内新版钻石徽章是青蓝/天蓝金属（真实截图数字两侧翼片 hue≈206 / sat≈0.50）：
        // 必须判成钻石，不能被归到白银或铂金。这里用随包钻石徽章合成窗口回归 5 级与双位 10 级。
        for tier in [5, 10] {
            let position = RankPosition(league: .diamond, tier: tier)
            guard let url = RankEmblemArtwork.starlessURL(for: position),
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let badge = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  let ctx = CGContext(data: nil, width: 2400, height: 1500, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                fail("内置钻石徽章加载失败"); return
            }
            ctx.draw(badge, in: CGRect(x: 0, y: 110, width: 160, height: 160))
            let read = ctx.makeImage().flatMap { RankMedalRecognizer.recognize(image: $0) }
            expect(read?.position == position, "钻石徽章 \(tier) 实际 \(String(describing: read))")
        }
        if let path = ProcessInfo.processInfo.environment["STONEDECK_BG_STAR_IMAGE"] {
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("空星样本不可读"); return }
            let request = VNRecognizeTextRequest()
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.recognitionLevel = .accurate
            try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            var checked = false
            for observation in request.results ?? [] {
                guard let text = observation.topCandidates(1).first?.string,
                      text.trimmingCharacters(in: .whitespacesAndNewlines) == "4" else { continue }
                let stars = RankStarRecognizer.countFilledStars(image: image, digitBox: observation.boundingBox)
                print("BG STAR sample: stars=\(String(describing: stars)) box=\(observation.boundingBox)")
                expect(stars == 0, "钻石 4 的空星应读成 0 星，实际 \(String(describing: stars))")
                checked = true
                break
            }
            expect(checked, "没有找到段位数字 4")
        }
        if let path = ProcessInfo.processInfo.environment["STONEDECK_LOBBY_IMAGE"] {
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("大厅样本不可读"); return }
            let r = RankMedalRecognizer.recognizeLobby(image: image)
            print("Lobby sample", String(describing: r))
            expect(r?.league == .platinum && r?.number == 3 && r?.stars == 1)
        }
        if let path = ProcessInfo.processInfo.environment["STONEDECK_RANK_IMAGE"] {
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  let result = RankMedalRecognizer.recognize(image: image) else {
                fail("本地徽章样本未识别"); return
            }
            expect(result.position == RankPosition(league: .platinum, tier: 2))
            expect(min(result.digitConfidence, result.leagueConfidence) >= 0.60)
        }
        expect(ArenaRatingTextParser.extract(from: ["你的等级", "996"]) == 996)
        expect(ArenaRatingTextParser.extract(from: ["你的等级 1,250"]) == 1250)
        expect(ArenaRatingTextParser.extract(from: ["你的等級：９９６"]) == 996)
        expect(ArenaRatingTextParser.extract(from: ["奖励", "获胜局数 966/1000"]) == nil)

        let w = 200, h = 200
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        let box = CGRect(x: 0.45, y: 0.65, width: 0.05, height: 0.05)
        expect(RankStarRecognizer.countFilledStars(rgba: pixels, width: w, height: h, digitBox: box) == 0)
        func gold(_ x0: Int, _ y0: Int) {
            for y in y0..<(y0 + 9) {
                for x in x0..<(x0 + 6) {
                    let i = (y * w + x) * 4
                    pixels[i] = 245; pixels[i + 1] = 205; pixels[i + 2] = 65
                }
            }
        }
        gold(80, 20)
        expect(RankStarRecognizer.countFilledStars(rgba: pixels, width: w, height: h, digitBox: box) == 1)
        gold(100, 20)
        expect(RankStarRecognizer.countFilledStars(rgba: pixels, width: w, height: h, digitBox: box) == 2)
        gold(107, 20)
        expect(RankStarRecognizer.countFilledStars(rgba: pixels, width: w, height: h, digitBox: box) == 3)

        // 大厅徽章周边常有金色边框/文字：大块金色装饰与过小噪点不应被算成额外亮星。
        var noisy = [UInt8](repeating: 255, count: w * h * 4)
        func paintGold(_ x0: Int, _ y0: Int, _ bw: Int, _ bh: Int) {
            for y in y0..<(y0 + bh) {
                for x in x0..<(x0 + bw) {
                    let i = (y * w + x) * 4
                    noisy[i] = 245; noisy[i + 1] = 205; noisy[i + 2] = 65
                }
            }
        }
        paintGold(80, 20, 6, 9)
        paintGold(100, 20, 6, 9)
        paintGold(110, 10, 18, 26)
        paintGold(66, 25, 3, 3)
        expect(RankStarRecognizer.countFilledStars(rgba: noisy, width: w, height: h, digitBox: box) == 2)
        // 只有金色装饰、没有星形候选：无法判断星数时返回 nil，不能误写 0 星。
        noisy = [UInt8](repeating: 255, count: w * h * 4)
        paintGold(110, 10, 18, 26)
        expect(RankStarRecognizer.countFilledStars(rgba: noisy, width: w, height: h, digitBox: box) == nil)

        // 大厅左右两个槽在下方，中间星高半个数字。旧同行算法把两星读成一星。
        noisy = [UInt8](repeating: 255, count: w * h * 4)
        paintGold(81, 20, 6, 9)
        paintGold(92, 15, 6, 9)
        expect(RankStarRecognizer.countFilledStars(rgba: noisy, width: w, height: h, digitBox: box) == 2)
        paintGold(103, 20, 6, 9)
        expect(RankStarRecognizer.countFilledStars(rgba: noisy, width: w, height: h, digitBox: box) == 3)
        var gate = RankObservationGate(requiredHits: 2, minimumConfidence: 0.55, timeout: 3)
        let t = Date(timeIntervalSince1970: 1000)
        expect(!gate.observe("platinum4|1", confidence: 0.9, now: t))
        expect(gate.observe("platinum4|1", confidence: 0.9, now: t.addingTimeInterval(1)))
        // 低置信度会清掉待确认候选，重新从 1 帧开始。
        expect(!gate.observe("gold5|2", confidence: 0.9, now: t.addingTimeInterval(2)))
        expect(!gate.observe("gold5|2", confidence: 0.2, now: t.addingTimeInterval(3)))
        expect(!gate.observe("gold5|2", confidence: 0.9, now: t.addingTimeInterval(4)))
        expect(gate.observe("gold5|2", confidence: 0.9, now: t.addingTimeInterval(5)))
        // 超过 timeout 未再次看到相同候选，需要重新确认。
        expect(!gate.observe("diamond1|3", confidence: 0.9, now: t.addingTimeInterval(6)))
        expect(!gate.observe("diamond1|3", confidence: 0.9, now: t.addingTimeInterval(12)))
        expect(gate.observe("diamond1|3", confidence: 0.9, now: t.addingTimeInterval(13)))
    }

    /// 钻四 0 星的真实截图回归（去掉用户截图后的合成版）：
    /// 搜索窗顶部被裁断的金色边框不能当星；三个暗色空星槽位可确认 0 星。
    static func rankStarEmptySlotRegression() {
        let w = 200, h = 200
        let box = CGRect(x: 0.45, y: 0.65, width: 0.05, height: 0.05) // digitH = 10
        func paint(_ pixels: inout [UInt8], _ x0: Int, _ y0: Int, _ bw: Int, _ bh: Int,
                   _ r: UInt8, _ g: UInt8, _ b: UInt8) {
            for y in y0..<(y0 + bh) {
                for x in x0..<(x0 + bw) {
                    let i = (y * w + x) * 4
                    pixels[i] = r; pixels[i + 1] = g; pixels[i + 2] = b
                }
            }
        }
        // 贴着搜索窗上边缘（y0 = 8）的金色碎片：旧逻辑会把它当 1 颗亮星。
        var px = [UInt8](repeating: 255, count: w * h * 4)
        paint(&px, 100, 7, 8, 8, 245, 205, 65)
        expect(RankStarRecognizer.countFilledStars(rgba: px, width: w, height: h, digitBox: box) == nil)

        // 加回 0 星的暗色空星：应确认 0 星，而不是沿用旧的 1 星。
        paint(&px, 78, 22, 6, 9, 70, 50, 40)
        expect(RankStarRecognizer.countFilledStars(rgba: px, width: w, height: h, digitBox: box) == 0)
        // 0 星的另一侧槽位也应能被看到。
        var px2 = [UInt8](repeating: 255, count: w * h * 4)
        paint(&px2, 104, 22, 6, 9, 70, 50, 40)
        expect(RankStarRecognizer.countFilledStars(rgba: px2, width: w, height: h, digitBox: box) == 0)
        // 空星 + 亮星混合时仍按亮星数计数（1 颗）。
        paint(&px, 105, 20, 6, 9, 245, 205, 65)
        expect(RankStarRecognizer.countFilledStars(rgba: px, width: w, height: h, digitBox: box) == 1)
    }

    /// CHANGE_ENTITY 后，TAG_CHANGE 的括号仍可能显示旧 cardId；不能把实体新身份覆盖回旧牌。
    static func changeEntityIdentitySurvivesStaleBracket() {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID="),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("TAG_CHANGE Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=100 zone=DECK zonePos=0 cardId= player=1] tag=ZONE value=HAND"),
            line("SHOW_ENTITY - Updating Entity=[entityName=unknown id=100 zone=HAND zonePos=0 cardId= player=1] CardID=YOG_501"),
            line("CHANGE_ENTITY - Updating Entity=[entityName=历战无面者 id=100 zone=HAND zonePos=0 cardId=YOG_501 player=1] CardID=TTN_482"),
            line("TAG_CHANGE Entity=[entityName=历战无面者 id=100 zone=HAND zonePos=0 cardId=YOG_501 player=1] tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=[entityName=历战无面者 id=100 zone=PLAY zonePos=0 cardId=YOG_501 player=1] tag=ZONE value=GRAVEYARD"),
        ])
        expect(parser.game.entities[100]?.cardID == "TTN_482")
        guard let snap = parser.snapshot() else {
            fail("变形后的对局应生成快照")
            return
        }
        expect(snap.drawnCards.contains { $0.cardID == "TTN_482" })
        expect(snap.drawnCards.first(where: { $0.cardID == "TTN_482" })?.name == "星辰的学生")
        expect(!snap.drawnCards.contains { $0.cardID == "YOG_501" })
    }

    /// 套牌编辑器右侧面板的真实 OCR 样例（2026-12-17）：识别卡名、张数和死亡骑士符文。
    static func deckEditorOCRFollowsCardsAndRunes() {
        let tokens: [DeckEditorOCRToken] = [
            .init(text: "自定义 死亡骑士", x: 0.121, y: 0.018, width: 0.466, height: 0.026),
            .init(text: "地窟地图", x: 0.179, y: 0.161, width: 0.210, height: 0.023),
            .init(text: "2", x: 0.554, y: 0.167, width: 0.026, height: 0.015),
            .init(text: "安魂似典", x: 0.179, y: 0.203, width: 0.209, height: 0.021),
            .init(text: "2", x: 0.554, y: 0.207, width: 0.026, height: 0.015),
            .init(text: "暴行祭礼", x: 0.179, y: 0.243, width: 0.208, height: 0.022),
            .init(text: "完成我的套牌", x: 0.218, y: 0.290, width: 0.261, height: 0.018),
            .init(text: "5/30", x: 0.189, y: 0.937, width: 0.091, height: 0.018),
            .init(text: "卡牌", x: 0.186, y: 0.955, width: 0.088, height: 0.018),
            .init(text: "完成", x: 0.541, y: 0.946, width: 0.098, height: 0.019),
        ]
        guard let parsed = DeckEditorOCRParser.parse(tokens: tokens) else {
            expect(false, "应该识别出套牌编辑器右侧面板")
            return
        }
        expect(parsed.name == "自定义 死亡骑士")
        expect(parsed.heroClass == .deathKnight)
        expect(parsed.total == 5)
        let counts = Dictionary(uniqueKeysWithValues: parsed.cards.map { ($0.cardID, $0.count) })
        expect(counts["TLC_435"] == 2)
        expect(counts["DINO_417"] == 2)
        expect(counts["EDR_811"] == 1)
        expect(parsed.cards.reduce(0) { $0 + $1.count } == 5)

        let req = Deck(name: parsed.name, heroClass: parsed.heroClass, cards: parsed.cards).runeRequirement()
        expect(req.blood == 0 && req.frost == 2 && req.unholy == 1 && req.isValid)
        expect(DeckEditorOCRParser.parse(tokens: Array(tokens.prefix(3))) == nil)

        var compactTitle = tokens
        compactTitle[0] = .init(text: "自定义死亡骑士", x: 0.121, y: 0.018, width: 0.408, height: 0.025)
        expect(DeckEditorOCRParser.parse(tokens: compactTitle)?.name == "自定义 死亡骑士")
    }

    /// 编辑器顶部符文槽：按颜色从左到右识别为真实符文，并确认官方图标资源存在。
    static func runeSlotDetectorReadsOfficialIcons() {
        let width = 300, height = 90
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        func fill(_ x0: Int, _ x1: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
            for y in 25..<65 {
                for x in x0..<x1 {
                    let i = (y * width + x) * 4
                    rgba[i] = r; rgba[i + 1] = g; rgba[i + 2] = b; rgba[i + 3] = 255
                }
            }
        }
        fill(30, 70, 200, 40, 40)      // 鲜血（红）
        fill(110, 150, 40, 120, 230)   // 冰霜（蓝）
        fill(190, 230, 90, 200, 90)    // 邪恶（绿）
        fill(250, 270, 210, 170, 50)   // 金色边框不应被识别为符文
        let slots = RuneSlotDetector.detect(
            rgba: rgba, width: width, height: height, bandTop: 0.2, bandBottom: 0.8
        )
        expect(slots == [.blood, .frost, .unholy])
        expect(RuneSlotDetector.detect(
            rgba: rgba, width: width, height: height, bandTop: 0.0, bandBottom: 0.2
        ) == nil)
        for kind in RuneKind.allCases {
            expect(RuneIconArtwork.url(for: kind) != nil)
        }
    }

    /// 12 个职业的炉石官方徽记资源（含中立）随包存在，且都是 128×128 PNG。
    static func classIconArtworkIsBundled() throws {
        let expected = Set(HeroClass.allCases.map { ClassIconArtwork.resourceName(for: $0) })
        expect(expected.count == 12)
        expect(expected.contains("class_demonhunter") && expected.contains("class_deathknight"))
        for heroClass in HeroClass.allCases {
            guard let url = ClassIconArtwork.url(for: heroClass) else {
                fail("缺少职业图标资源：\(heroClass.rawValue)")
                continue
            }
            let data = try Data(contentsOf: url)
            expect(data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
            expect(data.count > 5_000)
            guard data.count >= 24 else { continue }
            let width = data[16..<20].reduce(0) { ($0 << 8) | Int($1) }
            let height = data[20..<24].reduce(0) { ($0 << 8) | Int($1) }
            expect(width == 128 && height == 128)
        }
    }

    /// 50 个联赛/级数段位徽记、传说徽记和竞技场胜场翅膀资源必须全部随包存在。
    static func rankEmblemArtworkIsBundled() throws {
        var resources = Set<String>()
        for league in RankLeague.ordered where league.hasTiers {
            for tier in 1...10 {
                let position = RankPosition(league: league, tier: tier)
                resources.insert(RankEmblemArtwork.resourceName(for: position))
                guard let url = RankEmblemArtwork.url(for: position) else {
                    fail("缺少段位徽记资源：\(league.rawValue) \(tier)")
                    continue
                }
                let data = try Data(contentsOf: url)
                expect(data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
                guard data.count >= 24 else { continue }
                let width = data[16..<20].reduce(0) { ($0 << 8) | Int($1) }
                let height = data[20..<24].reduce(0) { ($0 << 8) | Int($1) }
                expect(width == 96 && height == 96, "\(league.rawValue)\(tier) 应为 96×96")
            }
        }
        let legend = RankPosition(legendRank: 501)
        resources.insert(RankEmblemArtwork.resourceName(for: legend))
        expect(RankEmblemArtwork.url(for: legend) != nil, "缺少传说段位徽记资源")
        expect(resources.count == 51)
        expect(RankEmblemArtwork.starlessURL(for: RankPosition(league: .platinum, tier: 5)) != nil,
               "缺少无星版客户端段位徽记资源")
        guard let wings = RankEmblemArtwork.arenaWinsWingsURL else {
            fail("缺少竞技场胜场翅膀资源")
            return
        }
        expect(try Data(contentsOf: wings).count > 5000)
    }

    /// 宇宙具象等把随机牌洗入牌库：未知牌仍要按来源/数量记录，对手侧也要有。
    static func deckInsertionTracksUnknownShuffleForBothSides() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=TEST_LOCAL_INITIAL"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=101 CardID=TEST_OPP_INITIAL"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=111 CardID=JAIL_892"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=SPELL"),
            line("FULL_ENTITY - Creating ID=201 CardID=JAIL_892"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("BLOCK_START BlockType=PLAY Entity=[entityName=宇宙具象 id=111 zone=PLAY zonePos=0 cardId=JAIL_892 player=1]"),
            line("    FULL_ENTITY - Updating [entityName=UNKNOWN ENTITY [cardType=INVALID] id=117 zone=DECK zonePos=0 cardId= player=1] CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=ENTITY_ID value=117"),
            line("    TAG_CHANGE Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=117 zone=DECK zonePos=0 cardId= player=1] tag=DISPLAYED_CREATOR value=111"),
            line("    SHUFFLE_DECK PlayerID=1"),
            line("    FULL_ENTITY - Updating [entityName=UNKNOWN ENTITY [cardType=INVALID] id=118 zone=DECK zonePos=0 cardId= player=1] CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=ENTITY_ID value=118"),
            line("    TAG_CHANGE Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=118 zone=DECK zonePos=0 cardId= player=1] tag=DISPLAYED_CREATOR value=111"),
            line("    SHUFFLE_DECK PlayerID=1"),
            line("BLOCK_END"),
            line("BLOCK_START BlockType=PLAY Entity=[entityName=宇宙具象 id=201 zone=PLAY zonePos=0 cardId=JAIL_892 player=2]"),
            line("    FULL_ENTITY - Updating [entityName=UNKNOWN ENTITY [cardType=INVALID] id=217 zone=DECK zonePos=0 cardId= player=2] CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=ENTITY_ID value=217"),
            line("    TAG_CHANGE Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=217 zone=DECK zonePos=0 cardId= player=2] tag=DISPLAYED_CREATOR value=201"),
            line("    SHUFFLE_DECK PlayerID=2"),
            line("    FULL_ENTITY - Updating [entityName=UNKNOWN ENTITY [cardType=INVALID] id=218 zone=DECK zonePos=0 cardId= player=2] CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=ENTITY_ID value=218"),
            line("    TAG_CHANGE Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=218 zone=DECK zonePos=0 cardId= player=2] tag=DISPLAYED_CREATOR value=201"),
            line("    SHUFFLE_DECK PlayerID=2"),
            line("BLOCK_END"),
        ])
        guard let snap = parser.snapshot() else { fail("洗入牌日志应生成快照"); return }
        let local = snap.deckInsertionEvents.first { $0.ownerIsLocal }
        let opponent = snap.deckInsertionEvents.first { !$0.ownerIsLocal }
        expect(snap.deckInsertionEvents.count == 2)
        expect(local?.creatorCardID == "JAIL_892" && local?.creatorName == "宇宙具象")
        expect(local?.count == 2 && local?.inDeckCount == 2 && local?.unknownCount == 2 && local?.unknownInDeckCount == 2)
        expect(opponent?.creatorCardID == "JAIL_892" && opponent?.count == 2 && opponent?.unknownInDeckCount == 2)
        expect(snap.localUnknownInsertedInDeckCount == 2)
        expect(snap.local.deckCount == 3 && snap.opponent.deckCount == 3)
    }

    static func decksLogParserReadsCollectionAndStartedDeck() throws {
        // 真实卡组代码：狂野暗牧 / 标准德鲁伊
        let code = "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA"
        let code2 = "AAECAZICCPIF+Az5DK6rAuC7ApS9AsnHApnTAgtAX/4BxAbkCLS7Asu8As+8At2+AqDNAofOAgA="
        func line(_ payload: String) -> String {
            "D 15:22:36.2015430 [Decks] \(payload)"
        }
        let parser = DecksLogParser()
        let first = parser.feed([
            line("CollectionManager.LogAllDeckStringsInCollection() - Deck Contents Received:"),
            line("CollectionDeck.LogDeckStringInformation() - ### 自定义 潜行者"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 123456789"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code)"),
            line("CollectionDeck.LogDeckStringInformation() - ### 自定义 德鲁伊"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 987654321"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code2)"),
            line("CollectionManager.OnNetCacheReady"),
        ])
        expect(first.collectionDecks.count == 2)
        expect(first.collectionDecks[0].id == "123456789")
        expect(first.collectionDecks[0].name == "自定义 潜行者")
        expect(first.collectionDecks[0].totalCards == 30)
        expect(first.collectionDecks[0].code == code)
        expect(first.collectionDecks[0].heroClass == .priest)
        expect(first.collectionDecks[0].format == "狂野")
        expect(first.collectionDecks[1].id == "987654321")
        expect(first.collectionDecks[1].name == "自定义 德鲁伊")
        expect(first.collectionDecks[1].totalCards == 30)
        expect(first.collectionDecks[1].heroClass == .druid)
        expect(first.collectionChanged)
        expect(first.startedDeck == nil)
        // 同一收藏卡组得到稳定 bridgeID（跨重启）
        let bridge = first.collectionDecks[0].asDeck()
        expect(bridge.externalID == "123456789")
        expect(bridge.id == first.collectionDecks[0].bridgeID)
        expect(bridge.totalCards == 30)

        // 点击开始：Finding Game With Deck: 后面是本次要用的整套卡组
        let started = parser.feed([
            line("GameMgr.FindGame() - Finding Game With Deck:"),
            line("CollectionDeck.LogDeckStringInformation() - ### 自定义 潜行者"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 123456789"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code)"),
        ])
        expect(started.startedDeck?.id == "123456789")
        expect(started.startedKind == .constructed)
        expect(started.startedSequence == 1)
        expect(parser.selectedDeck?.id == "123456789")
        expect(started.collectionDecks.count == 2)

        // 保存卡组：Finished Editing Deck: 只更新同名 ID 的卡组，不增加重复项
        let edited = parser.feed([
            line("Decks.SaveDeck() - Finished Editing Deck:"),
            line("CollectionDeck.LogDeckStringInformation() - ### 自定义 潜行者（改）"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 123456789"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code)"),
        ])
        expect(edited.collectionDecks.count == 2)
        expect(edited.collectionDecks.first(where: { $0.id == "123456789" })?.name == "自定义 潜行者（改）")
        expect(edited.startedDeck == nil)
        expect(edited.finishedEditingDeck?.id == "123456789")
        expect(edited.finishedEditingDeck?.totalCards == 30)

        // 竞技场：Starting Arena Game With Deck: 同样作为本次卡组，但不放进收藏列表
        let arena = parser.feed([
            line("DraftManager.FindGame() - Starting Arena Game With Deck:"),
            line("CollectionDeck.LogDeckStringInformation() - ### 竞技场卡组"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 555"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code2)"),
        ])
        expect(arena.startedKind == .arena)
        expect(arena.startedDeck?.id == "555")
        expect(arena.startedSequence == 2)
        expect(arena.collectionDecks.count == 2)

        // 重新收到完整收藏：替换为新的列表
        let replaced = parser.feed([
            line("CollectionManager.LogAllDeckStringsInCollection() - Deck Contents Received:"),
            line("CollectionDeck.LogDeckStringInformation() - ### 唯一卡组"),
            line("CollectionDeck.LogDeckStringInformation() - # Deck ID: 1"),
            line("CollectionDeck.LogDeckStringInformation() - # \(code)"),
        ])
        expect(replaced.collectionDecks.count == 1)
        expect(replaced.collectionDecks[0].id == "1")
        expect(replaced.collectionDecks[0].name == "唯一卡组")

        // 三行被拆到两个批次里也能正确拼起来
        let split = DecksLogParser()
        _ = split.feed([
            line("Deck Contents Received:"),
            line("### 跨批次"),
        ])
        let merged = split.feed([
            line("# Deck ID: 42"),
            line("# \(code)"),
        ])
        expect(merged.collectionDecks.count == 1)
        expect(merged.collectionDecks[0].id == "42")
        expect(merged.collectionDecks[0].totalCards == 30)

        // 文件切换/截断：清掉选中状态，但保留已读到的收藏列表
        parser.resetStream()
        expect(parser.selectedDeck == nil)
        expect(parser.collectionDecks.count == 1)
    }

    /// 本地身份优先使用 DebugPrintGame 的初始 BattleTag，其次才退回提示/兜底；学到的账号可纠错。
    static func localIdentityPrefersMetaBattleTagAndAccount() throws {
        let state = GameLogState()
        let local = Entity(id: 2)
        local.playerID = 1
        local.accountHi = 1
        local.accountLo = 10
        local.tags["CONTROLLER"] = "1"
        local.tags["PLAYER_ID"] = "1"
        local.tags["CARDTYPE"] = "PLAYER"
        let opponent = Entity(id: 3)
        opponent.playerID = 2
        opponent.accountHi = 1
        opponent.accountLo = 20
        opponent.tags["CONTROLLER"] = "2"
        opponent.tags["PLAYER_ID"] = "2"
        opponent.tags["CARDTYPE"] = "PLAYER"
        state.entities[2] = local
        state.entities[3] = opponent
        state.playerEntityIDs = [2, 3]

        // 只有 DebugPrintGame 中本地显示真实 BattleTag，对手是 UNKNOWN
        state.metaPlayerNames[2] = "TestPlayer#1234"
        expect(state.namedPlayerEntityID == 2)
        expect(state.resolvedLocalPlayerEntityID() == 2)
        expect(!state.localPlayerIsAmbiguous)
        expect(state.localIdentitySource == .namedPlayer)

        // 对手的 BattleTag 在换牌抉择里后出现：不参与「谁有真实名字」的身份判断
        state.playerNames[2] = "TestPlayer#1234"
        state.playerNames[3] = "含光流水#5171"
        expect(state.namedPlayerEntityID == 2)
        expect(state.resolvedLocalPlayerEntityID() == 2)

        // 两个初始名字都已知时不靠名字猜，退回 PlayerID=1（实体 2）
        state.metaPlayerNames[3] = "含光流水#5171"
        expect(state.namedPlayerEntityID == nil)
        expect(state.resolvedLocalPlayerEntityID() == 2)

        // 学到的本地账号可以覆盖一个错误的换牌提示
        state.metaPlayerNames.removeAll()
        state.playerNames.removeAll()
        state.localPlayerHint = 3
        state.preferredLocalAccountHi = 1
        state.preferredLocalAccountLo = 20
        expect(state.preferredLocalPlayerEntity()?.id == 3)
        expect(state.resolvedLocalPlayerEntityID() == 3)
        expect(state.localIdentitySource == .preferredAccount)
        expect(!state.localPlayerIsAmbiguous)

        // 悬浮窗显示的账号 / 名字
        let snap = PlayerSnapshot(
            id: 2, isLocal: true, name: "TestPlayer#1234", accountHi: 1, accountLo: 123456789,
            heroCardID: nil, heroClass: .druid, health: 30, maxHealth: 30, armor: 0, heroAttack: 0,
            mana: 0, maxMana: 0, overloaded: 0, handCount: 0, deckCount: 30, fatigue: 0,
            isCurrent: false, isFirst: false, playState: "PLAYING"
        )
        expect(snap.accountID == "123456789")
        expect(snap.realName == "TestPlayer#1234")
        expect(snap.trackerIdentity == "TestPlayer#1234")
        let unknown = PlayerSnapshot(
            id: 3, isLocal: false, name: "对手", accountHi: 1, accountLo: 1701495498,
            heroCardID: nil, heroClass: .rogue, health: 30, maxHealth: 30, armor: 0, heroAttack: 0,
            mana: 0, maxMana: 0, overloaded: 0, handCount: 0, deckCount: 30, fatigue: 0,
            isCurrent: false, isFirst: false, playState: "PLAYING"
        )
        expect(unknown.accountID == "1701495498")
        expect(unknown.realName == nil)
        expect(unknown.trackerIdentity == "ID 1701495498")
        let anonymous = PlayerSnapshot(
            id: 5, isLocal: true, name: "你", accountHi: 1, accountLo: 987654321,
            heroCardID: nil, heroClass: .druid, health: 30, maxHealth: 30, armor: 0, heroAttack: 0,
            mana: 0, maxMana: 0, overloaded: 0, handCount: 0, deckCount: 30, fatigue: 0,
            isCurrent: false, isFirst: false, playState: "PLAYING"
        )
        expect(anonymous.realName == nil)
        expect(anonymous.trackerIdentity == "ID 987654321")
        expect(PlayerSnapshot.trackerIdentity(name: "UNKNOWN HUMAN PLAYER", accountHi: 1, accountLo: 42) == "ID 42")
        expect(PlayerSnapshot.trackerIdentity(name: nil, accountHi: 0, accountLo: 0) == nil)

        let emptyDeck = PlayerSnapshot(
            id: 4, isLocal: true, name: "TestPlayer#1234", accountHi: 1, accountLo: 123456789,
            heroCardID: nil, heroClass: .druid, health: 30, maxHealth: 30, armor: 0, heroAttack: 0,
            mana: 0, maxMana: 0, overloaded: 0, handCount: 0, deckCount: 0, fatigue: 0,
            isCurrent: false, isFirst: false, playState: "PLAYING"
        )
        expect(emptyDeck.hasFatigueWarning)
        expect(!snap.hasFatigueWarning)
    }

    /// DebugPrintGame 中对手是占位名 UNKNOWN HUMAN PLAYER 时，不能算作「有名字」。
    /// 本地是后手（PlayerID=2）时，否则会退回 PlayerID=1 把双方读反。
    static func localIdentityIgnoresUnknownMetaPlayerName() throws {
        func line(_ payload: String, logger: String = "GameState.DebugPrintPower()") -> String {
            "D 12:00:00.000 \(logger) - \(payload)"
        }
        let parser = PowerLogParser()
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=1697583380]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=123456789]"),
            line("GameType=GT_RANKED", logger: "GameState.DebugPrintGame()"),
            line("PlayerID=1, PlayerName=UNKNOWN HUMAN PLAYER", logger: "GameState.DebugPrintGame()"),
            line("PlayerID=2, PlayerName=TestPlayer丨TestName#1234", logger: "GameState.DebugPrintGame()"),
        ])
        expect(parser.game.metaPlayerNames[2] == nil, "占位名不能写入 metaPlayerNames")
        expect(parser.game.metaPlayerNames[3] == "TestPlayer丨TestName#1234")
        expect(parser.game.namedPlayerEntityID == 3)
        expect(parser.game.localIdentitySource == .namedPlayer)
        expect(parser.game.resolvedLocalPlayerEntityID() == 3)

        // 即使换牌提示错误地指向 PlayerID=1，真实 BattleTag 的优先级仍然更高。
        parser.game.localPlayerHint = 2
        expect(parser.game.resolvedLocalPlayerEntityID() == 3)

        // 本地账号保存后，下一局可以直接锁定我方。
        parser.setPreferredLocalAccount(hi: 1, lo: 123456789)
        expect(parser.game.preferredLocalPlayerEntity()?.id == 3)
    }

    /// 对手名字只以 `Entity=对手名#xxxx` / 选择行 `Player=对手名#xxxx` 出现（真实 GameState 换牌阶段常见）：
    /// 应尽早绑定到对手玩家实体。否则对手的 MULLIGAN_STATE 等标签一直挂在 pending 队列里，
    /// 表现为阶段卡在「换牌阶段」、对手只显示「对手」。
    static func opponentNameBindingFromTagLines() throws {
        func line(_ payload: String, logger: String = "GameState.DebugPrintPower()") -> String {
            "D 12:00:00.000 \(logger) - \(payload)"
        }
        let parser = PowerLogParser()
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("        tag=TURN value=1"),
            line("        tag=STEP value=BEGIN_MULLIGAN"),
            line("        tag=STATE value=RUNNING"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=68810312]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=157012658]"),
            line("    FULL_ENTITY - Creating ID=6 CardID=HERO_06"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("    FULL_ENTITY - Creating ID=7 CardID=HERO_10"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6"),
            line("TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7"),
            line("PlayerID=1, PlayerName=UNKNOWN HUMAN PLAYER", logger: "GameState.DebugPrintGame()"),
            line("PlayerID=2, PlayerName=我方丨玩家#5277", logger: "GameState.DebugPrintGame()"),
            line("TAG_CHANGE Entity=我方丨玩家#5277 tag=MULLIGAN_STATE value=INPUT"),
            // 对手名字在换牌确认（EntitiesCount=0）里首次出现
            line("id=1 Player=对手丨玩家#5535 EntitiesCount=0", logger: "GameState.DebugPrintEntitiesChosen()"),
        ])
        expect(parser.game.resolvedLocalPlayerEntityID() == 3, "本地仍应解析为 PlayerID=2 的玩家实体 3")
        expect(parser.game.playerNames[2] == "对手丨玩家#5535", "对手名字应绑定到 PlayerID=1 的玩家实体 2，实际 \(String(describing: parser.game.playerNames[2]))")
        expect(parser.game.playerNames[3] == "我方丨玩家#5277")
        if let snap = parser.snapshot() {
            expect(snap.opponent.name == "对手丨玩家#5535", "对手快照名字应为对手 BattleTag，实际 \(snap.opponent.name)")
            expect(snap.local.name == "我方丨玩家#5277")
        } else {
            fail("应生成快照")
        }

        // 随后只带名字的玩家标签：必须直接作用到对手实体（而不是继续 pending）
        parser.feed([
            line("TAG_CHANGE Entity=对手丨玩家#5535 tag=MULLIGAN_STATE value=DEALING"),
            line("TAG_CHANGE Entity=对手丨玩家#5535 tag=MULLIGAN_STATE value=WAITING"),
            line("TAG_CHANGE Entity=对手丨玩家#5535 tag=MULLIGAN_STATE value=DONE"),
            line("TAG_CHANGE Entity=我方丨玩家#5277 tag=MULLIGAN_STATE value=DONE"),
            line("TAG_CHANGE Entity=对手丨玩家#5535 tag=CURRENT_PLAYER value=1"),
            line("TAG_CHANGE Entity=1 tag=STEP value=MAIN_READY"),
        ])
        if let snap = parser.snapshot() {
            expect(snap.phase == .playing, "双方换牌完成后阶段应进入对局（不再卡在换牌），实际 \(snap.phase)")
            expect(snap.opponent.isCurrent, "对手的 CURRENT_PLAYER 标签应作用到对手实体")
            expect(snap.local.isCurrent == false)
        } else {
            fail("应生成快照")
        }

        // 名字无法唯一确定时不能乱绑：双方都还没有真实名字时应保持未绑定（走 pending 队列）。
        let anonymous = PowerLogParser()
        anonymous.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=11]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=22]"),
            line("TAG_CHANGE Entity=某对手#9999 tag=MULLIGAN_STATE value=DEALING"),
        ])
        expect(anonymous.game.playerNames.isEmpty, "两名玩家都未识别时不应猜测名字归属")
    }

    /// 对战开始时效果把一张隐藏牌放进对手牌库（莱恩国王），应被记录并能还原卡牌身份。
    static func startOfGameTriggerTracksHiddenDeckCard() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=10]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=20]"),
            line("    FULL_ENTITY - Creating ID=13 CardID="),
            line("    SHOW_ENTITY - Updating Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=13 zone=DECK zonePos=0 cardId= player=1] CardID=TIME_875t"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=ZONE value=DECK"),
            line("        tag=ENTITY_ID value=13"),
            line("    BLOCK_START BlockType=TRIGGER Entity=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=13 zone=DECK zonePos=0 cardId= player=1] EffectCardId=List TriggerKeyword=START_OF_GAME_KEYWORD"),
            line("        FULL_ENTITY - Creating ID=77 CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=ENTITY_ID value=77"),
            line("    BLOCK_END"),
        ])
        expect(parser.game.startOfGameEvents.count == 1)
        guard let ev = parser.game.startOfGameEvents.first else { return }
        expect(ev.triggerEntityID == 13)
        expect(ev.ownerPlayerID == 1)
        expect(ev.targetPlayerID == 2)
        expect(ev.targetDeckEntityIDs == [77])
        expect(ev.cardID == "TIME_875t")
        expect(parser.game.hiddenCardTriggerEntityID[77] == 13)
        guard let hidden = parser.game.entities[77] else { fail("缺少隐藏牌实体"); return }
        expect(parser.game.effectiveCardID(for: hidden) == "TIME_875t")
    }

    /// 复制牌揭示原牌身份：拟态复制对手抽到的隐藏牌后，原牌应显示真实卡牌。
    static func copiedCardRevealsSource() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=10]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=20]"),
            line("    FULL_ENTITY - Creating ID=71 CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=2"),
            line("    FULL_ENTITY - Creating ID=151 CardID=TIME_064"),
            line("        tag=ZONE value=HAND"),
            line("        tag=CONTROLLER value=1"),
            line("    TAG_CHANGE Entity=151 tag=COPIED_FROM_ENTITY_ID value=71"),
        ])
        expect(parser.game.entities[151]?.cardID == "TIME_064")
        expect(parser.game.entities[71]?.cardID == "TIME_064", "复制牌应把被复制的隐藏原牌也标记为已知")
    }

    /// 牌库中的牌被效果撕掉，以及手牌已满时抽牌爆掉，都应记录到快照。
    static func snapshotTracksTornAndBurnedCards() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=TEST_TORN"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=101 CardID=TEST_BURN"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=102 CardID=TEST_SOURCE"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("BLOCK_START BlockType=POWER Entity=[entityName=TEST_SOURCE id=102 zone=PLAY zonePos=0 cardId=TEST_SOURCE player=2]"),
            line("    TAG_CHANGE Entity=100 tag=ZONE value=GRAVEYARD"),
            line("BLOCK_END"),
            line("BLOCK_START BlockType=POWER Entity=[entityName=TEST_SOURCE id=102 zone=PLAY zonePos=0 cardId=TEST_SOURCE player=2]"),
            line("    TAG_CHANGE Entity=101 tag=ZONE value=GRAVEYARD"),
            line("    META_DATA - Meta=BURNED_CARD Data=0 InfoCount=1"),
            line("        Info[0] = [entityName=UNKNOWN ENTITY [cardType=INVALID] id=101 zone=DECK zonePos=0 cardId= player=2]"),
            line("BLOCK_END"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成撕牌/爆牌快照"); return }
        expect(snap.tornCards.count == 1, "应记录 1 张撕牌，实际 \(snap.tornCards.count)")
        expect(snap.tornCards.first?.cardID == "TEST_TORN")
        expect(snap.tornCards.first?.ownerIsLocal == true)
        expect(snap.tornCards.first?.sourceCardID == "TEST_SOURCE")
        expect(snap.burnedCards.count == 1, "应记录 1 张爆牌，实际 \(snap.burnedCards.count)")
        expect(snap.burnedCards.first?.cardID == "TEST_BURN")
        expect(snap.burnedCards.first?.ownerIsLocal == false)
        expect(snap.burnedCards.first?.sourceCardID == "TEST_SOURCE")
        expect(!snap.tornCards.contains { $0.cardID == "TEST_BURN" }, "爆牌不应重复出现在撕牌中")
    }

    /// 回合开始日志时间：每个 MAIN_READY 重置，快照给标题栏计时使用。
    static func snapshotTracksTurnStartTime() throws {
        func line(_ payload: String, _ time: String) -> String {
            "D \(time) GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME", "12:00:00.0000000"),
            line("    GameEntity EntityID=1", "12:00:00.0000000"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]", "12:00:00.0000000"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]", "12:00:00.0000000"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY", "12:00:10.5000000"),
        ])
        guard let first = parser.snapshot() else { fail("应生成回合开始快照"); return }
        expect(abs((first.turnStartedAtSeconds ?? -1) - 43_210.5) < 0.01)

        parser.feed([line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY", "12:01:20.2500000")])
        guard let second = parser.snapshot() else { fail("应生成下一回合快照"); return }
        expect(abs((second.turnStartedAtSeconds ?? -1) - 43_280.25) < 0.01)
    }

    /// F1：会话日期 + 行时间组成绝对时间，并处理跨午夜和开局/结束/回合时间。
    static func absoluteLogTimesAndMidnight() throws {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 23, minute: 0))!
        let nextDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 0, minute: 0))!
        let logURL = URL(fileURLWithPath: "/tmp/Hearthstone_2026_12_17_23_00_00/Power.log")
        expect(LogLocator.sessionStartDate(for: logURL) == start)

        func line(_ payload: String, _ time: String) -> String {
            "D \(time) GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.setSessionStartDate(start)
        parser.feed([
            line("CREATE_GAME", "23:59:59.5000000"),
            line("    GameEntity EntityID=1", "23:59:59.5000000"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]", "23:59:59.5000000"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]", "23:59:59.5000000"),
            line("TAG_CHANGE Entity=2 tag=CURRENT_PLAYER value=1", "23:59:59.7500000"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY", "00:00:10.0000000"),
            line("TAG_CHANGE Entity=3 tag=CURRENT_PLAYER value=1", "00:00:10.0000000"),
            line("TAG_CHANGE Entity=GameEntity tag=STATE value=COMPLETE", "00:00:20.2500000"),
        ])
        guard let snap = parser.snapshot() else { fail("跨午夜日志应生成快照"); return }
        expect(abs((snap.gameStartedAt?.timeIntervalSince(start) ?? -1) - 3_599.5) < 0.01)
        expect(abs((snap.turnStartedAt?.timeIntervalSince(nextDay) ?? -1) - 10) < 0.01)
        expect(abs((snap.gameEndedAt?.timeIntervalSince(nextDay) ?? -1) - 20.25) < 0.01)
        expect(snap.lastEventAt == snap.gameEndedAt)
        let first = snap.combatTimes(at: nextDay.addingTimeInterval(30))
        expect(first.ours == 10.25 && first.theirs == 10.25 && first.total == 20.75)
        expect(snap.actionClock.active == nil)
        parser.feed(line("TAG_CHANGE Entity=2 tag=CURRENT_PLAYER value=1", "00:00:40.0000000"))
        guard let later = parser.snapshot() else { fail("缺少结算后快照"); return }
        expect(later.actionClock.active == nil)
        expect(later.combatTimes(at: nextDay.addingTimeInterval(600)) == first)
    }

    /// F2：旧裸数组兼容读取、可选上下文缺省、v2 信封编码回读。
    static func historyEnvelopeMigration() throws {
        let old = MatchRecord(
            date: Date(timeIntervalSince1970: 1_700_000_000),
            deckName: "旧卡组", heroClassRaw: "PALADIN", opponentClassRaw: "MAGE",
            resultRaw: "win", turns: 10, modeRaw: "standard"
        )
        let legacyData = try JSONEncoder().encode([old])
        let legacy = try MatchHistoryCodec.decode(from: legacyData)
        expect(legacy.wasLegacy)
        expect(legacy.matches.count == 1)
        expect(legacy.matches[0].startedAt == nil)
        expect(legacy.matches[0].endedAt == nil)
        expect(legacy.matches[0].localIsFirst == nil)
        expect(legacy.matches[0].gameBuild == nil)
        expect(legacy.matches[0].gameTypeRaw == nil)
        expect(legacy.matches[0].formatRaw == nil)

        let start = Date(timeIntervalSince1970: 1_700_000_100)
        let end = Date(timeIntervalSince1970: 1_700_000_900)
        let new = MatchRecord(
            date: start.addingTimeInterval(500), deckName: "新卡组",
            heroClassRaw: "MAGE", opponentClassRaw: "WARLOCK", resultRaw: "loss",
            turns: 16, modeRaw: "standard", gameID: "g1",
            startedAt: start, endedAt: end, localIsFirst: false,
            gameBuild: "258741", gameTypeRaw: "GT_RANKED", formatRaw: "FT_STANDARD"
        )
        let data = try MatchHistoryCodec.encode([new])
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        expect((object?["schemaVersion"] as? Int) == 2)
        expect((object?["matches"] as? [Any])?.count == 1)
        let decoded = try MatchHistoryCodec.decode(from: data)
        expect(!decoded.wasLegacy)
        expect(decoded.matches == [new])
    }

    /// F3/A10：换牌保留、GENERAL 来源分类、隐藏选项和已选牌 ID 的延后补齐。
    static func choiceRecordsAndDiscoverClassification() throws {
        func power(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        func entityChoices(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintEntityChoices() - \(payload)"
        }
        func sendChoices(_ payload: String) -> String {
            "D 12:00:00.000 GameState.SendChoices() - \(payload)"
        }
        func chosen(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintEntitiesChosen() - \(payload)"
        }

        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        let lines = [
            power("CREATE_GAME"),
            power("    GameEntity EntityID=1"),
            power("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            power("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            power("FULL_ENTITY - Creating ID=31 CardID=BE_298"),
            power("    tag=ZONE value=PLAY"),
            power("    tag=CONTROLLER value=1"),
            power("    tag=CARDTYPE value=MINION"),
            power("FULL_ENTITY - Creating ID=65 CardID=TTN_081"),
            power("    tag=ZONE value=HAND"),
            power("    tag=CONTROLLER value=1"),
            power("FULL_ENTITY - Creating ID=66 CardID=CORE_CS2_029"),
            power("    tag=ZONE value=HAND"),
            power("    tag=CONTROLLER value=1"),
            power("FULL_ENTITY - Creating ID=67 CardID=CORE_EX1_008"),
            power("    tag=ZONE value=HAND"),
            power("    tag=CONTROLLER value=1"),
            power("FULL_ENTITY - Creating ID=86 CardID="),
            power("    tag=ZONE value=SETASIDE"),
            power("    tag=CONTROLLER value=1"),
            power("FULL_ENTITY - Creating ID=87 CardID="),
            power("    tag=ZONE value=SETASIDE"),
            power("    tag=CONTROLLER value=1"),
            power("FULL_ENTITY - Creating ID=88 CardID="),
            power("    tag=ZONE value=SETASIDE"),
            power("    tag=CONTROLLER value=1"),

            entityChoices("id=1 Player=UNKNOWN HUMAN PLAYER TaskList=5 ChoiceType=MULLIGAN CountMin=0 CountMax=3"),
            entityChoices("Source=GameEntity"),
            entityChoices("Entities[0]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=65 zone=DECK zonePos=0 cardId= player=1]"),
            entityChoices("Entities[1]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=66 zone=DECK zonePos=0 cardId= player=1]"),
            sendChoices("id=1 ChoiceType=MULLIGAN"),
            sendChoices("m_chosenEntities[0]=[entityName=颤地觉醒 id=65 zone=HAND zonePos=1 cardId=TTN_081 player=1]"),
            chosen("id=1 Player=UNKNOWN HUMAN PLAYER EntitiesCount=1"),
            chosen("Entities[0]=[entityName=颤地觉醒 id=65 zone=HAND zonePos=1 cardId=TTN_081 player=1]"),

            entityChoices("id=2 Player=UNKNOWN HUMAN PLAYER TaskList=6 ChoiceType=GENERAL CountMin=1 CountMax=1"),
            entityChoices("Source=[entityName=洞见之子 id=31 zone=PLAY zonePos=1 cardId=BE_298 player=1]"),
            entityChoices("Entities[0]=[entityName=颤地觉醒 id=65 zone=HAND zonePos=1 cardId=TTN_081 player=1]"),
            entityChoices("Entities[1]=[entityName=火球术 id=66 zone=HAND zonePos=2 cardId=CORE_CS2_029 player=1]"),
            entityChoices("Entities[2]=[entityName=银色侍从 id=67 zone=HAND zonePos=3 cardId=CORE_EX1_008 player=1]"),
            chosen("id=2 Player=UNKNOWN HUMAN PLAYER EntitiesCount=1"),
            chosen("Entities[0]=[entityName=火球术 id=66 zone=HAND zonePos=2 cardId=CORE_CS2_029 player=1]"),

            entityChoices("id=3 Player=UNKNOWN HUMAN PLAYER TaskList=7 ChoiceType=GENERAL CountMin=1 CountMax=1"),
            entityChoices("Source=[entityName=火球术 id=66 zone=HAND zonePos=2 cardId=CORE_CS2_029 player=1]"),
            entityChoices("Entities[0]=[entityName=颤地觉醒 id=65 zone=HAND zonePos=1 cardId=TTN_081 player=1]"),
            chosen("id=3 Player=UNKNOWN HUMAN PLAYER EntitiesCount=1"),
            chosen("Entities[0]=[entityName=颤地觉醒 id=65 zone=HAND zonePos=1 cardId=TTN_081 player=1]"),

            entityChoices("id=4 Player=UNKNOWN HUMAN PLAYER TaskList=8 ChoiceType=GENERAL CountMin=1 CountMax=1"),
            entityChoices("Source=[entityName=洞见之子 id=31 zone=PLAY zonePos=1 cardId=BE_298 player=1]"),
            entityChoices("Entities[0]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=86 zone=SETASIDE zonePos=0 cardId= player=1]"),
            entityChoices("Entities[1]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=87 zone=SETASIDE zonePos=0 cardId= player=1]"),
            entityChoices("Entities[2]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=88 zone=SETASIDE zonePos=0 cardId= player=1]"),
            chosen("id=4 Player=UNKNOWN HUMAN PLAYER EntitiesCount=1"),
            chosen("Entities[0]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=88 zone=SETASIDE zonePos=0 cardId= player=1]"),

            entityChoices("id=5 Player=UNKNOWN HUMAN PLAYER TaskList=9 ChoiceType=GENERAL CountMin=1 CountMax=1"),
            entityChoices("Source=[entityName=洞见之子 id=31 zone=PLAY zonePos=1 cardId=BE_298 player=1]"),
            entityChoices("Entities[0]=[entityName=UNKNOWN ENTITY [cardType=INVALID] id=86 zone=SETASIDE zonePos=0 cardId= player=1]"),
        ]
        parser.feed(lines)
        guard let snap = parser.snapshot() else { fail("选择日志应生成快照"); return }
        let mulligan = snap.choiceRecords.first { $0.choiceID == 1 }
        expect(mulligan?.kind == .mulligan)
        expect(mulligan?.options.count == 2)
        expect(mulligan?.chosenEntityIDs == [65])
        expect(mulligan?.chosenCardIDs == ["TTN_081"])
        expect(mulligan?.playerIsLocal == true)

        let discover = snap.choiceRecords.first { $0.choiceID == 2 }
        expect(discover?.kind == .discover)
        expect(discover?.sourceCardID == "BE_298")
        expect(discover?.options.count == 3)
        expect(discover?.chosenCardIDs == ["CORE_CS2_029"])

        let general = snap.choiceRecords.first { $0.choiceID == 3 }
        expect(general?.kind == .general)
        expect(!snap.discoverRecords.contains { $0.choiceID == 3 })

        let hidden = snap.choiceRecords.first { $0.choiceID == 4 }
        expect(hidden?.kind == .discover)
        expect(hidden?.options.allSatisfy { $0.cardID == nil } == true)
        expect(hidden?.chosenCardIDs.isEmpty == true)
        expect(hidden?.chosenEntityIDs == [88])

        let unresolved = snap.choiceRecords.first { $0.choiceID == 5 }
        expect(unresolved?.isResolved == false)
        expect(snap.discoverRecords.map(\.choiceID) == [2, 4])

        let archiveData = try ChoiceArchiveCodec.encode(
            gameID: "g/1|test", records: snap.choiceRecords,
            savedAt: Date(timeIntervalSince1970: 0)
        )
        let archive = try ChoiceArchiveCodec.decode(from: archiveData)
        expect(archive.schemaVersion == 1)
        expect(archive.records.count == snap.choiceRecords.count)
        expect(archive.records.allSatisfy { $0.gameID == "g/1|test" })
        let archiveName = ChoiceArchiveCodec.fileName(for: "g/1|test")
        expect(!archiveName.contains("/") && archiveName.hasSuffix(".json"))
    }

    /// C19.1：竞技场按套牌轮次汇总，满 3 负切分，示例 5-3 与 62.5% 胜率。
    static func arenaRunAggregation() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let results = ["win", "win", "win", "win", "loss", "win", "loss", "loss", "win"]
        let records = results.enumerated().map { index, result in
            MatchRecord(
                date: base.addingTimeInterval(Double(index) * 60),
                deckName: "猎人卡组", heroClassRaw: "HUNTER", opponentClassRaw: "MAGE",
                resultRaw: result, turns: 12, modeRaw: "arena",
                deckKey: "blizzard:arena-test", gameID: "arena-\(index)"
            )
        } + [
            MatchRecord(
                date: base.addingTimeInterval(1_000), deckName: "标准卡组",
                heroClassRaw: "MAGE", opponentClassRaw: "WARRIOR", resultRaw: "win",
                turns: 10, modeRaw: "standard", gameID: "standard-1"
            )
        ]
        let runs = ArenaRunBuilder.build(from: records)
        expect(runs.count == 2)
        let completed = runs.first { $0.gameCount == 8 }
        expect(completed?.wins == 5)
        expect(completed?.losses == 3)
        expect(completed?.recordText == "5-3")
        expect(completed?.winRateText == "62.5%")
        expect(completed?.isClosed == true)
        expect(runs.first?.recordText == "1-0")
        expect(runs.allSatisfy { $0.heroClassRaw == "HUNTER" })

        // 单轮详情：属于这一轮的对局 id、套牌 ID、逐场记录与对阵胜率
        let completedRun = completed!
        expect(completedRun.matchIDs.count == 8, "5-3 的一轮应包含 8 场对局")
        expect(completedRun.deckKey == "blizzard:arena-test")
        expect(ArenaRunBuilder.arenaDeckID(from: completedRun) == "arena-test", "解析 blizzard: 前缀得到竞技场套牌 ID")
        expect(ArenaRunBuilder.arenaDeckID(from: runs.first!) == "arena-test")
        let runRecords = ArenaRunBuilder.records(in: completedRun, from: records)
        expect(runRecords.count == 8 && runRecords.allSatisfy { $0.playMode == .arena }, "只包含这一轮的竞技场记录")
        expect(runRecords.first?.gameID != nil)
        let runStats = DeckWinStats.summarize(records: runRecords, deckName: "猎人卡组")
        expect(runStats.wins == 5 && runStats.losses == 3 && runStats.games == 8, "本轮胜率统计 5 胜 3 负")
        expect(abs((runStats.winRate ?? 0) - 0.625) < 0.0001 && runStats.winRateText == "62.5%")
        expect(runStats.matchups.count == 1 && runStats.matchups.first?.heroClass == .mage, "本轮对阵全职业：法师 5 胜 3 负")
        expect(runStats.matchups.first?.wins == 5 && runStats.matchups.first?.losses == 3)

        // 竞技场套牌快照持久化往返
        let deck = ArenaDeckRecord(
            deckID: "9611377314", name: "猎人卡组", heroClassRaw: "HUNTER", code: "AAEC",
            cards: [DeckCardEntry(cardID: "CORE_EX1_008", count: 2), DeckCardEntry(cardID: "CORE_CS2_029", count: 1)],
            savedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ember-arena-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        ArenaDeckStore.save(["9611377314": deck], to: tmp)
        let loaded = ArenaDeckStore.load(from: tmp)
        expect(loaded["9611377314"] == deck, "竞技场套牌保存 / 读取往返一致（含牌表与卡组代码）")
        expect(loaded["missing"] == nil)
        expect(ArenaDeckStore.load(from: tmp.appendingPathExtension("missing")).isEmpty, "文件不存在时返回空")
    }

    /// 动态「上一张…牌」关联：费用、类型、亡语、另一职业、对手和紧邻上一张。
    static func dynamicCardLinksForPreviousCards() {
        let db = CardDB.shared
        let localID = 2, opponentID = 3
        let localEvents = [
            PlayEvent(entityID: 101, playerEntityID: localID, turn: 1, cost: 3, cardID: "CORE_EX1_007"),
            PlayEvent(entityID: 102, playerEntityID: localID, turn: 2, cost: 4, cardID: "CORE_CS2_029"),
            PlayEvent(entityID: 103, playerEntityID: localID, turn: 3, cost: 1, cardID: "CORE_EX1_008"),
            PlayEvent(entityID: 104, playerEntityID: localID, turn: 4, cost: 6, cardID: "CORE_EX1_534"),
        ]
        let opponentEvents = [
            PlayEvent(entityID: 201, playerEntityID: opponentID, turn: 1, cost: 1, cardID: "CORE_EX1_008"),
            PlayEvent(entityID: 202, playerEntityID: opponentID, turn: 2, cost: 4, cardID: "CORE_CS2_029"),
            PlayEvent(entityID: 203, playerEntityID: opponentID, turn: 3, cost: 6, cardID: "CORE_EX1_534"),
        ]
        let events = localEvents + opponentEvents
        func link(_ source: String, local: Bool = true, events: [PlayEvent] = events) -> String? {
            DynamicCardLink.referencedCardID(
                sourceCardID: source, sourceIsLocal: local, playEvents: events,
                localPlayerID: localID, opponentPlayerID: opponentID, cardDB: db
            )
        }

        expect(link("VAC_961") == "CORE_EX1_008", "宠物鹦鹉 → 上一张自己使用的 1 费牌")
        expect(link("BOT_434") == "CORE_EX1_534", "软泥教授 → 上一张随从牌")
        expect(link("THD_039hp") == "CORE_EX1_534", "再次崛起 → 上一张亡语随从牌")
        expect(link("CATA_616") == "CORE_EX1_534", "戈隆巨人 → 紧邻上一张牌")
        expect(link("EDR_812") == "CORE_EX1_534", "畸怪符文剑 → 紧邻上一张牌")
        expect(link("VAC_333") == "CORE_EX1_534", "蓄谋诈骗犯 → 上一张另一职业牌")
        expect(link("ETC_742") == nil, "摇滚巨石只承认紧邻上一张牌为 1 费")
        expect(link("CORE_CS3_005") == "CORE_EX1_534", "范妮莎 → 对手上一张牌")
        expect(link("TTN_859") == "CORE_EX1_534", "命运切分者 → 对手上一张牌")
        expect(link("DINO_407") == "CORE_EX1_534", "晶化镜甲龙 → 对手上一张随从牌")
        expect(link("RLK_608") == "CORE_CS2_029", "巨盾卫士 → 对手上一张法术牌")

        let withLastOneCost = localEvents + [PlayEvent(
            entityID: 105, playerEntityID: localID, turn: 5, cost: 1, cardID: "TTN_081"
        )]
        expect(link("ETC_742", events: withLastOneCost) == "TTN_081")
        expect(link("VAC_961", events: withLastOneCost) == "TTN_081")

        // 打出费用由日志事件捕获，而不是只看卡牌数据库的原始费用。
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=CORE_EX1_008"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=COST value=1"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY"),
        ])
        guard let snap = parser.snapshot() else { fail("费用捕获日志应生成快照"); return }
        expect(snap.playEvents.count == 1)
        expect(snap.playEvents.first?.cost == 1)
        expect(snap.playEvents.first?.cardID == "CORE_EX1_008")
        expect(DynamicCardLink.referencedCardID(
            sourceCardID: "VAC_961", sourceIsLocal: true,
            playEvents: snap.playEvents, localPlayerID: snap.local.id,
            opponentPlayerID: snap.opponent.id, cardDB: db
        ) == "CORE_EX1_008")
    }

    /// A8：关键牌来自资源，覆盖双方；同一侧同牌合并；全局效果自动补充。
    static func keyCardRecapFromDemoAndMerge() throws {
        let db = CardDB.shared
        let definitions = KeyCardCatalog.all
        expect(!definitions.isEmpty)
        expect(definitions.allSatisfy { db.card(id: $0.cardID) != nil })

        let script = DemoScript.standard()
        let parser = PowerLogParser()
        for step in script.steps { parser.feed(step.lines) }
        guard let snap = parser.snapshot() else { fail("演示局应有关键牌快照"); return }
        let recaps = snap.keyCardRecaps
        expect(recaps.contains { $0.cardID == "CORE_EX1_383" && $0.ownerIsLocal })
        expect(recaps.contains { $0.cardID == "CORE_OG_229" && $0.ownerIsLocal })
        expect(recaps.contains { $0.cardID == "CORE_CS2_032" && !$0.ownerIsLocal })
        expect(recaps.contains { $0.cardID == "CORE_EX1_383" && $0.source == .curated })
        expect(recaps.first?.priority ?? 0 >= recaps.last?.priority ?? 0)

        let parser2 = PowerLogParser()
        parser2.setPreferredLocalAccount(hi: 1, lo: 20)
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        parser2.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=CORE_EX1_383"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=HAND"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY"),
        ])
        guard let merged = parser2.snapshot() else { fail("合并关键牌日志应生成快照"); return }
        let tirion = merged.keyCardRecaps.first { $0.cardID == "CORE_EX1_383" && $0.ownerIsLocal }
        expect(tirion?.count == 2)
    }

    /// A8 资源在线更新：用户覆盖 > 下载更新 > 随包内置；非法下载不覆盖旧文件。
    static func keyCardCatalogOnlineUpdate() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("stonedeck-keycards-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let bundled = tmp.appendingPathComponent("bundled.json")
        let downloaded = tmp.appendingPathComponent("downloaded.json")
        let override = tmp.appendingPathComponent("override.json")
        let bundledData = Data("""
        [{"cardID":"BUNDLED_KEY","reason":"内置关键牌","mode":"any","priority":90}]
        """.utf8)
        let downloadedData = Data("""
        [
          {"cardID":"DOWNLOADED_KEY_A","reason":"下载关键牌 A","mode":"any","priority":95},
          {"cardID":"DOWNLOADED_KEY_B","reason":"下载关键牌 B","mode":"standard","priority":85}
        ]
        """.utf8)
        let overrideData = Data("""
        [{"cardID":"OVERRIDE_KEY","reason":"用户覆盖","mode":"any","priority":100}]
        """.utf8)
        try bundledData.write(to: bundled)

        expect(KeyCardCatalog.loadBest(
            overrideURL: override, downloadedURL: downloaded, bundledURL: bundled
        ).map(\.cardID) == ["BUNDLED_KEY"])
        expect(try KeyCardCatalog.installDownloaded(data: downloadedData, to: downloaded) == 2)
        expect(KeyCardCatalog.loadBest(
            overrideURL: override, downloadedURL: downloaded, bundledURL: bundled
        ).map(\.cardID) == ["DOWNLOADED_KEY_A", "DOWNLOADED_KEY_B"])
        try overrideData.write(to: override)
        expect(KeyCardCatalog.loadBest(
            overrideURL: override, downloadedURL: downloaded, bundledURL: bundled
        ).map(\.cardID) == ["OVERRIDE_KEY"])

        do {
            try KeyCardCatalog.installDownloaded(data: Data("[]".utf8), to: downloaded)
            expect(false, "空的关键牌表应被拒绝")
        } catch {
            expect((error as NSError).domain == "KeyCardCatalog")
        }
        try FileManager.default.removeItem(at: override)
        expect(KeyCardCatalog.loadBest(
            overrideURL: override, downloadedURL: downloaded, bundledURL: bundled
        ).map(\.cardID) == ["DOWNLOADED_KEY_A", "DOWNLOADED_KEY_B"])
        expect(KeyCardCatalog.remoteURL.absoluteString.hasSuffix("Sources/StoneDeckCore/Resources/key_cards_zhCN.json"))
    }

    /// F1：打牌事件、关键牌回顾都带绝对的日志时间（会话日期 + 行时间）。
    static func eventTimestampsAreRecorded() throws {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 10, minute: 0))!
        func line(_ payload: String, _ time: String) -> String {
            "D \(time) GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.setSessionStartDate(start)
        parser.feed([
            line("CREATE_GAME", "10:00:00.0000000"),
            line("    GameEntity EntityID=1", "10:00:00.0000000"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]", "10:00:00.0000000"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]", "10:00:00.0000000"),
            line("FULL_ENTITY - Creating ID=100 CardID=CORE_EX1_383", "10:00:01.0000000"),
            line("    tag=ZONE value=HAND", "10:00:01.0000000"),
            line("    tag=CONTROLLER value=1", "10:00:01.0000000"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY", "10:00:05.5000000"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=HAND", "10:00:10.0000000"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY", "10:01:02.2500000"),
        ])
        expect(parser.game.playEvents.count == 2)
        expect(abs((parser.game.playEvents.first?.at?.timeIntervalSince(start) ?? -1) - 5.5) < 0.01)
        expect(abs((parser.game.playEvents.last?.at?.timeIntervalSince(start) ?? -1) - 62.25) < 0.01)
        expect(abs((parser.game.summonEvents.first?.at?.timeIntervalSince(start) ?? -1) - 5.5) < 0.01)
        guard let snap = parser.snapshot() else { fail("带时间的事件日志应生成快照"); return }
        let recap = snap.keyCardRecaps.first { $0.cardID == "CORE_EX1_383" && $0.ownerIsLocal }
        expect(abs((recap?.at?.timeIntervalSince(start) ?? -1) - 5.5) < 0.01)
    }

    /// C21：逐回合回放录制、JSONL 落盘/读取，以及可见字段完整性。
    static func replayRecordingRoundTrip() throws {
        let script = DemoScript.standard()
        let parser = PowerLogParser()
        var recorder = ReplayRecorder()
        for step in script.steps {
            parser.feed(step.lines)
            if let snap = parser.snapshot() { recorder.observe(snap) }
        }
        guard let final = parser.snapshot(),
              let document = recorder.document(gameID: "replay-test", snapshot: final, deckName: "回放测试") else {
            fail("演示局应能录制回放")
            return
        }
        expect(!document.frames.isEmpty)
        expect(document.frames.last?.turn == final.turn)
        expect(document.frames.last?.localBoard.count == final.localBoard.count)
        expect(document.frames.last?.localHand.count == final.hand.count)
        expect(document.frames.last?.opponentBoard.count == final.opponentBoard.count)

        let before = recorder.frames.count
        recorder.observe(final)
        expect(recorder.frames.count == before, "同一玩家回合同一阶段应替换而不重复追加")

        let data = try ReplayStore.encode(document)
        guard let decoded = ReplayStore.decode(from: data) else {
            fail("回放 JSONL 应能回读")
            return
        }
        expect(decoded.id == document.id)
        expect(decoded.frames == document.frames)
        expect(decoded.frames.last?.local.handCount == final.local.handCount)
        expect(ReplayStore.decode(from: Data("not jsonl".utf8)) == nil)

        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("stonedeck-replays-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try ReplayStore.save(document, in: tmp)
        let loaded = ReplayStore.loadAll(in: tmp)
        expect(loaded.count == 1 && loaded.first?.id == document.id)
        expect(loaded.first?.frames == document.frames)
        expect(ReplayStore.fileURL(for: document.id, in: tmp).pathExtension == "jsonl")
        ReplayStore.deleteAll(in: tmp)
        expect(ReplayStore.loadAll(in: tmp).isEmpty)
    }

    /// D1：打法画像只统计本机历史/换牌归档，并正确区分缺失的先后手与胜负分母。
    static func playstyleProfileLearnsHistoryAndMulligan() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func record(_ i: Int, hero: String, result: String, first: Bool?, turns: Int) -> MatchRecord {
            let start = base.addingTimeInterval(Double(i) * 1_000)
            return MatchRecord(
                date: start.addingTimeInterval(600), deckName: "卡组\(i)",
                heroClassRaw: hero, opponentClassRaw: "MAGE", resultRaw: result,
                turns: turns, modeRaw: "standard", gameID: "p-\(i)",
                startedAt: start, endedAt: start.addingTimeInterval(600), localIsFirst: first
            )
        }
        let history = [
            record(1, hero: "HUNTER", result: "win", first: true, turns: 8),
            record(2, hero: "HUNTER", result: "win", first: true, turns: 10),
            record(3, hero: "HUNTER", result: "loss", first: false, turns: 12),
            record(4, hero: "MAGE", result: "loss", first: true, turns: 14),
            record(5, hero: "MAGE", result: "win", first: false, turns: 16),
        ]
        let options1 = [
            ChoiceOption(entityID: 1, cardID: "CORE_EX1_008", name: "银色侍从"),
            ChoiceOption(entityID: 2, cardID: "CORE_CS2_029", name: "火球术"),
            ChoiceOption(entityID: 3, cardID: "CORE_EX1_534", name: "长鬃草原狮"),
        ]
        let options2 = [
            ChoiceOption(entityID: 4, cardID: "CORE_EX1_008", name: "银色侍从"),
            ChoiceOption(entityID: 5, cardID: "CORE_OG_229", name: "光耀之主拉格纳罗斯"),
        ]
        func mulligan(_ archiveGame: String, _ options: [ChoiceOption], chosen: [Int]) -> ChoiceArchive {
            ChoiceArchive(gameID: archiveGame, records: [
                ChoiceRecord(
                    gameID: archiveGame, choiceID: 1, playerIsLocal: true,
                    rawType: "MULLIGAN", kind: .mulligan, options: options,
                    chosenEntityIDs: chosen, chosenCardIDs: options.filter { chosen.contains($0.entityID) }.compactMap(\.cardID),
                    turn: 1
                )
            ])
        }
        let archives = [
            mulligan("g1", options1, chosen: [1, 2]),
            mulligan("g2", options2, chosen: [5]),
        ]
        let profile = PlaystyleProfileBuilder.build(history: history, choiceArchives: archives)
        expect(profile.totalGames == 5 && profile.decidedGames == 5)
        expect(profile.wins == 3 && profile.losses == 2)
        expect(abs((profile.winRate ?? -1) - 0.6) < 0.001)
        expect(profile.favoriteClass?.heroClass == .hunter)
        expect(profile.bestClass?.heroClass == .hunter)
        expect(profile.firstSide.games == 3 && profile.firstSide.wins == 2)
        expect(profile.secondSide.games == 2 && profile.secondSide.wins == 1)
        expect(profile.averageRounds == 6)
        expect(profile.averageDurationSeconds == 600)
        expect(profile.mulliganGames == 2 && profile.mulliganRecords == 2)
        expect(profile.totalMulliganOptions == 5 && profile.keptOptions == 3)
        expect(abs((profile.mulliganKeepRate ?? -1) - 0.6) < 0.001)
        expect(profile.topKeptCards.first?.id == "CORE_EX1_008")

        let empty = PlaystyleProfileBuilder.build(history: [], choiceArchives: [])
        expect(empty.decidedGames == 0 && empty.winRate == nil && empty.mulliganKeepRate == nil)
    }

    /// 死亡骑士：符文需求按每色最大需求算，不是把每张牌的符文相加。
    static func deathKnightRuneRequirements() {
        let db = CardDB.shared
        expect(db.card(id: "BE_283")?.runeCost?.blood == 3)
        expect(db.card(id: "BE_325")?.runeCost?.blood == 1)
        expect(db.card(id: "BE_325")?.runeCost?.frost == 1)
        expect(db.card(id: "BE_749")?.runeCost?.unholy == 1)

        let mixed = Deck(name: "符文测试", heroClass: .deathKnight, cards: [
            DeckCardEntry(cardID: "BE_325", count: 2),
            DeckCardEntry(cardID: "BE_749", count: 1),
        ]).runeRequirement()
        expect(mixed.blood == 1 && mixed.frost == 1 && mixed.unholy == 1)
        expect(mixed.total == 3 && mixed.isValid)

        let blood = Deck(name: "鲜血", heroClass: .deathKnight, cards: [
            DeckCardEntry(cardID: "BE_283", count: 1),
        ]).runeRequirement()
        expect(blood.blood == 3 && blood.frost == 0 && blood.unholy == 0 && blood.isValid)

        let invalid = Deck(name: "超限", heroClass: .deathKnight, cards: [
            DeckCardEntry(cardID: "BE_283", count: 1),
            DeckCardEntry(cardID: "BE_284", count: 1),
        ]).runeRequirement()
        expect(invalid.blood == 3 && invalid.frost == 1 && invalid.total == 4)
        expect(!invalid.isValid)

        let nonDK = Deck(name: "普通", heroClass: .mage, cards: [
            DeckCardEntry(cardID: "CORE_CS2_029", count: 1),
        ]).runeRequirement()
        expect(nonDK.total == 0 && nonDK.isValid)
    }

    /// 快照层：对战开始时→对手牌库已知牌、复制事件、全局效果、对手已知手牌。
    static func snapshotTracksEffectsAndKnownDeck() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=13 CardID=TIME_875t"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=START_OF_GAME_KEYWORD value=1"),
            line("BLOCK_START BlockType=TRIGGER Entity=[entityName=莱恩国王 id=13 zone=DECK zonePos=0 cardId=TIME_875t player=1] EffectCardId=List TriggerKeyword=START_OF_GAME_KEYWORD"),
            line("    FULL_ENTITY - Creating ID=77 CardID="),
            line("        tag=ZONE value=DECK"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=ENTITY_ID value=77"),
            line("    TAG_CHANGE Entity=13 tag=ZONE value=SETASIDE"),
            line("BLOCK_END"),
            line("FULL_ENTITY - Creating ID=71 CardID="),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("FULL_ENTITY - Creating ID=151 CardID=TIME_064"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=23 CardID=EDR_522"),
            line("    tag=ZONE value=GRAVEYARD"),
            line("    tag=CONTROLLER value=1"),
            line("TAG_CHANGE Entity=151 tag=COPIED_FROM_ENTITY_ID value=71"),
            line("TAG_CHANGE Entity=151 tag=CREATOR value=23"),
            line("TAG_CHANGE Entity=151 tag=CREATOR_DBID value=114508"),
            line("FULL_ENTITY - Creating ID=201 CardID=TIME_064"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=202 CardID=BE_EVENT_108"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=202 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=202 tag=ZONE value=GRAVEYARD"),
            line("FULL_ENTITY - Creating ID=203 CardID=RLK_706"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("TAG_CHANGE Entity=203 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=203 tag=ZONE value=GRAVEYARD"),
            line("FULL_ENTITY - Creating ID=204 CardID=JAIL_EVENT_101"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=204 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=204 tag=ZONE value=GRAVEYARD"),
            line("FULL_ENTITY - Creating ID=205 CardID=JAIL_719"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("FULL_ENTITY - Creating ID=206 CardID=JAIL_719e2"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=ENCHANTMENT"),
            line("    tag=CREATOR value=205"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成快照"); return }
        expect(snap.startOfGameEffects.count == 1)
        let start = snap.startOfGameEffects.first
        expect(start?.name == "莱恩国王")
        expect(start?.ownerIsLocal == true)
        expect(start?.targetIsOpponentDeck == true)
        expect(start?.hiddenEntityIDs == [77])
        expect(snap.opponentKnownDeck.contains { $0.cardID == "TIME_875t" }, "对手牌库应出现莱恩国王")
        expect(snap.opponentKnownHand.contains { $0.cardID == "TIME_064" }, "拟态复制的原牌应让对手手牌变成已知")
        expect(snap.copyEvents.contains { $0.creatorName == "拟态" && $0.cardID == "TIME_064" })
        expect(snap.copyEvents.allSatisfy { !$0.sourceOwnerIsLocal && $0.destinationOwnerIsLocal })
        expect(snap.globalEffects.contains { $0.cardID == "TIME_064" && $0.kind == .aura })
        expect(snap.globalEffects.contains { $0.cardID == "BE_EVENT_108" && $0.kind == .persistent })
        expect(snap.globalEffects.contains { $0.cardID == "RLK_706" && $0.kind == .persistent }, "莫格莱尼的整局持续效果应被记录")
        expect(snap.globalEffects.contains { $0.cardID == "JAIL_EVENT_101" && $0.kind == .persistent }, "灵魂献祭的永久英雄技能替换应记录到全局效果")
        expect(snap.globalEffects.contains { $0.cardID == "JAIL_719" && $0.kind == .persistent }, "伊莉达·寻罪的虚空抽牌应记录到全局效果")
        let voidEffect = snap.globalEffects.first { $0.cardID == "JAIL_719e2" }
        expect(voidEffect?.sourceName == "伊莉达·寻罪", "虚空效果应追溯到 4/7/7 伊莉达·寻罪")
        expect(!snap.globalEffects.contains { $0.cardID == "BE_017" }, "恩佐斯的自身减费不应被误判为全局效果")
        parser.feed([line("TAG_CHANGE Entity=201 tag=SILENCED value=1")])
        expect(parser.snapshot()?.globalEffects.contains { $0.cardID == "TIME_064" } == false, "沉默后光环失效")
        func play(_ id: Int, from: String) {
            parser.feed([line("FULL_ENTITY - Creating ID=\(id) CardID=RLK_706"),
                         line("    tag=ZONE value=\(from)"), line("    tag=CONTROLLER value=1"),
                         line("    tag=CARDTYPE value=MINION"), line("TAG_CHANGE Entity=\(id) tag=ZONE value=PLAY")])
        }
        func count() -> Int { parser.snapshot()?.globalEffects.first { $0.cardID == "RLK_706" }?.count ?? 0 }
        play(251, from: "DECK")
        expect(count() == 1, "直接召唤不触发战吼")
        play(252, from: "HAND")
        expect(count() == 2, "第二次打出应计入且不和场上实体重复")
        parser.feed([line("TAG_CHANGE Entity=252 tag=ZONE value=GRAVEYARD")])
        expect(count() == 2, "离场后仍应保留两次效果")
        parser.feed([line("CHANGE_ENTITY - Updating Entity=[entityName=测试 id=252 zone=GRAVEYARD zonePos=0 cardId=RLK_706 player=1] CardID=TTN_482")])
        expect(parser.game.entities[252]?.cardID == "TTN_482")
        expect(count() == 2, "变形不能改写原先打出的持续效果")

    }

    /// 选牌页 OCR 名称与收藏卡组名的容错匹配（含“德普伊”这类识别误差）。
    static func deckSelectionScreenNameMatching() throws {
        let candidates = ["古神之血", "自定义 恶魔猎手", "自定义 潜行者", "自定义 德鲁伊2"]
        expect(DeckSelectionMatch.bestCandidateIndex(
            ocrLines: ["开始", "自定义 德普伊2", "获胜局数：640/1000"],
            candidates: candidates
        ) == 3)
        expect(DeckSelectionMatch.bestCandidateIndex(
            ocrLines: ["开始", "自定义潜行者"],
            candidates: candidates
        ) == 2)
        expect(DeckSelectionMatch.bestCandidateIndex(
            ocrLines: ["开始", "自定义 恶魔猎手"],
            candidates: candidates
        ) == 1)
        expect(DeckSelectionMatch.bestCandidateIndex(
            ocrLines: ["开始", "奖励", "获胜局数：640/1000"],
            candidates: candidates
        ) == nil)
        expect(DeckSelectionMatch.normalize("自定义 潜行者") == "自定义潜行者")
    }

    /// 发现/获取/抽取池：按类型、法术派系、种族、费用、机制、职业筛选。
    static func discoveryPoolsAndDeckBottomText() throws {
        let json = """
        [
          {"id":"TEST_A","name":"发现自然","type":"SPELL","text":"发现一张自然法术牌，其法力值消耗减少（2）点。","collectible":true,"spellSchool":"NATURE","set":"CORE","cardClass":"SHAMAN","cost":1},
          {"id":"TEST_B","name":"自然法术一","type":"SPELL","collectible":true,"spellSchool":"NATURE","set":"CORE","cardClass":"DRUID","cost":2},
          {"id":"TEST_C","name":"火焰法术一","type":"SPELL","collectible":true,"spellSchool":"FIRE","set":"CORE","cost":1},
          {"id":"TEST_D","name":"自然随从","type":"MINION","collectible":true,"race":"UNDEAD","set":"CORE","cost":2},
          {"id":"TEST_E","name":"不可收藏自然","type":"SPELL","collectible":false,"spellSchool":"NATURE","set":"CORE","cost":1},
          {"id":"TEST_F","name":"旧自然","type":"SPELL","collectible":true,"spellSchool":"NATURE","set":"THE_GRAND_TOURNAMENT","cost":3},
          {"id":"TEST_G","name":"自然法术一","type":"SPELL","collectible":true,"spellSchool":"NATURE","set":"THE_GRAND_TOURNAMENT","cost":2},
          {"id":"TEST_H","name":"发现二费随从","type":"SPELL","text":"发现一张法力值消耗为（2）的随从牌。","collectible":true,"set":"CORE","cardClass":"SHAMAN","cost":1},
          {"id":"TEST_I","name":"二费随从","type":"MINION","collectible":true,"set":"CORE","cost":2,"cardClass":"SHAMAN"},
          {"id":"TEST_J","name":"三费随从","type":"MINION","collectible":true,"set":"CORE","cost":3,"cardClass":"SHAMAN"},
          {"id":"TEST_K","name":"战吼随从","type":"MINION","collectible":true,"set":"CORE","cost":2,"cardClass":"SHAMAN","mechanics":["BATTLECRY"]},
          {"id":"TEST_L","name":"发现战吼","type":"SPELL","text":"发现一张战吼随从牌。","collectible":true,"set":"CORE","cardClass":"SHAMAN","cost":1},
          {"id":"TEST_M","name":"流放随从","type":"MINION","collectible":true,"set":"CORE","cardClass":"DEMONHUNTER","mechanics":["OUTCAST"],"cost":2},
          {"id":"TEST_N","name":"发现流放","type":"SPELL","text":"发现一张流放牌。","collectible":true,"set":"CORE","cardClass":"DEMONHUNTER","cost":1},
          {"id":"TEST_O","name":"发现另一职业机械","type":"SPELL","text":"发现一张另一职业的机械牌。","collectible":true,"set":"CORE","cardClass":"ROGUE","cost":1},
          {"id":"TEST_P","name":"盗贼机械","type":"MINION","collectible":true,"set":"CORE","cardClass":"ROGUE","race":"MECHANICAL","cost":2},
          {"id":"TEST_Q","name":"法师机械","type":"MINION","collectible":true,"set":"CORE","cardClass":"MAGE","race":"MECHANICAL","cost":2},
          {"id":"TEST_R","name":"中立机械","type":"MINION","collectible":true,"set":"CORE","cardClass":"NEUTRAL","race":"MECHANICAL","cost":2}
        ]
        """
        let cards = try JSONDecoder().decode([CardInfo].self, from: Data(json.utf8))
        let db = CardDB(cards: cards)

        let natureQueries = CardEffectSemantics.discoveryQueries(from: "发现一张自然法术牌，其法力值消耗减少（2）点。")
        expect(natureQueries.count == 1)
        expect(natureQueries.first?.types == Set(["SPELL"]))
        expect(natureQueries.first?.schools == Set(["NATURE"]))
        expect(natureQueries.first?.cost == nil, "减费修饰语不应被当成发现池的费用限制")

        let natureWild = db.relatedPool(of: "TEST_A", standardOnly: false)
        expect(Set(natureWild.cards.map(\.id)) == Set(["TEST_B", "TEST_F"]))
        expect(natureWild.hidden == 0)
        let natureStandard = db.relatedPool(of: "TEST_A", standardOnly: true)
        expect(natureStandard.cards.map(\.id) == ["TEST_B"])
        expect(natureStandard.hidden == 1)

        let costPool = db.relatedPool(of: "TEST_H", standardOnly: false)
        expect(costPool.cards.contains { $0.id == "TEST_I" })
        expect(costPool.cards.contains { $0.id == "TEST_K" })
        expect(!costPool.cards.contains { $0.id == "TEST_J" }, "三费随从不应进入二费发现池")

        let battlecryPool = db.relatedPool(of: "TEST_L", standardOnly: false)
        expect(battlecryPool.cards.contains { $0.id == "TEST_K" })
        expect(!battlecryPool.cards.contains { $0.id == "TEST_I" })

        let outcastPool = db.relatedPool(of: "TEST_N", standardOnly: false)
        expect(outcastPool.cards.contains { $0.id == "TEST_M" })

        let otherClassPool = db.relatedPool(of: "TEST_O", standardOnly: false)
        expect(otherClassPool.cards.contains { $0.id == "TEST_Q" })
        expect(!otherClassPool.cards.contains { $0.id == "TEST_P" })
        expect(!otherClassPool.cards.contains { $0.id == "TEST_R" }, "另一职业不应包含中立机械")

        expect(CardEffectSemantics.isBottomDeckPlacement("将一张沉没的卷轴置于你的牌库底。"))
        expect(!CardEffectSemantics.isBottomDeckPlacement("将你牌库中的所有法术牌移至牌库顶。每回合你可以选择从牌库顶或牌库底抽牌。"))
        expect(!CardEffectSemantics.isBottomDeckPlacement("摧毁你牌库底的6张牌。"))
    }

    /// 牌库底跟踪：触发块里创建的“沉没的卷轴”进入我方牌库时，应记录到 localDeckBottom；
    /// 洗牌后位置随机化，牌库底记录应清空。
    static func deckBottomTracking() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=TSC_772"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=SPELL"),
            line("    tag=COST value=2"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=PLAY"),
            line("BLOCK_START BlockType=PLAY Entity=[entityName=艾萨拉的卷轴 id=100 zone=PLAY zonePos=0 cardId=TSC_772 player=1]"),
            line("FULL_ENTITY - Creating ID=101 CardID=TSC_772t"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=COST value=1"),
            line("BLOCK_END"),
            line("TAG_CHANGE Entity=100 tag=ZONE value=GRAVEYARD"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成牌库底快照"); return }
        expect(snap.localDeckBottom.contains { $0.cardID == "TSC_772t" }, "沉没的卷轴应记录为我方牌库底")
        expect(snap.localDeckBottom.first?.count == 1)

        parser.feed([line("SHUFFLE_DECK PlayerID=1")])
        guard let shuffled = parser.snapshot() else { fail("洗牌后仍应生成快照"); return }
        expect(shuffled.localDeckBottom.isEmpty, "洗牌后不应继续显示牌库底")
    }

    /// 语义悬停联动：费用光环是单向（喉魔异教徒→所有法术），共享“淤泥桶”词条是双向组。
    static func semanticHoverRelations() throws {
        let db = CardDB.shared
        guard let mograine = db.card(id: "BE_729"),
              let sludgeAura = db.card(id: "WW_091"),
              let natureDiscover = db.card(id: "EDR_270") else {
            fail("语义测试卡牌缺失")
            return
        }
        let jeer = CardEffectSemantics.costModifierLinks(from: mograine.plainText)
        expect(jeer.count == 1)
        expect(jeer.first?.side == .both)
        expect(jeer.first?.query.types == Set(["SPELL"]))
        expect(jeer.first?.query.schools.isEmpty == true)

        let fel = CardEffectSemantics.costModifierLinks(from: sludgeAura.plainText)
        expect(fel.contains { $0.side == .sourceOwner && $0.query.types == Set(["SPELL"]) && $0.query.schools == Set(["FEL"]) })
        expect(CardEffectSemantics.costModifierLinks(from: natureDiscover.plainText).isEmpty, "只减发现牌自身费用的修饰语不应当成全局光环")

        let group = db.linkGroup(for: "WW_041")
        expect(group.contains("WW_043"))
        expect(group.contains("WW_044"))
        expect(group.contains("WW_044t"))
        expect(group.contains("WW_091"))
        expect(db.linkGroup(for: "WW_044t").contains("WW_041"), "共享词条联动应双向")
    }

    /// 正式回合后的本地抉择可能选中对手的随从，不能再据此把本地玩家认成对手。
    static func postMulliganChoiceDoesNotFlipLocal() throws {
        func line(_ payload: String, logger: String = "GameState.DebugPrintPower()") -> String {
            "D 12:00:00.000 \(logger) - \(payload)"
        }
        func setup(step: String, chosenController: Int) -> PowerLogParser {
            let parser = PowerLogParser()
            parser.feed([
                line("CREATE_GAME"),
                line("    GameEntity EntityID=1"),
                line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=10]"),
                line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=20]"),
                line("FULL_ENTITY - Creating ID=4 CardID="),
                line("    tag=CONTROLLER value=\(chosenController)"),
                line("    tag=ZONE value=PLAY"),
                line("    tag=ENTITY_ID value=4"),
                line("TAG_CHANGE Entity=GameEntity tag=STEP value=\(step)"),
            ])
            return parser
        }
        func choose(_ parser: PowerLogParser, controller: Int) {
            parser.feed([
                "D 12:00:00.000 GameState.SendChoices() - id=1 ChoiceType=MULLIGAN",
                "D 12:00:00.000 GameState.SendChoices() -   m_chosenEntities[0]=[entityName=水黾 id=4 zone=PLAY zonePos=1 cardId=BE_002 player=\(controller)]",
            ])
        }

        let midGame = setup(step: "MAIN_ACTION", chosenController: 2)
        choose(midGame, controller: 2)
        expect(midGame.game.localPlayerHint == nil, "正式回合后选中对手随从不能改写本地身份")

        let mulligan = setup(step: "BEGIN_MULLIGAN", chosenController: 1)
        choose(mulligan, controller: 1)
        expect(mulligan.game.localPlayerHint == 2, "换牌阶段选自己的手牌仍可锁定本地玩家")
    }

    // MARK: - Demo log / parser (end to end)

    static func demoScriptHasNoBuilderWarnings() {
        let script = DemoScript.standard()
        expect(script.builderWarnings.isEmpty)
        expect(script.deck.totalCards == 30)
        expect(script.steps.count > 10)
        let totalLines = script.steps.reduce(0) { $0 + $1.lines.count }
        expect(totalLines > 300)
        if ProcessInfo.processInfo.environment["STONEDECK_DUMP"] != nil {
            try? script.steps.flatMap { $0.lines }.joined(separator: "\n").write(toFile: "/tmp/stonedeck_demo.log", atomically: true, encoding: .utf8)
        }
        print("DEMO WARNINGS:", script.builderWarnings, "steps:", script.steps.count, "lines:", totalLines)
    }

    static func demoGameFullParse() {
        let script = DemoScript.standard()
        let parser = PowerLogParser()
        var snapshots: [GameSnapshot] = []
        for step in script.steps {
            parser.feed(step.lines)
            if let snap = parser.snapshot() { snapshots.append(snap) }
        }
        guard let final = snapshots.last else { fail("没有生成快照"); return }

        print("FINAL SNAPSHOT: phase=\(final.phase) turn=\(final.turn) result=\(final.result) localHP=\(final.local.health) oppHP=\(final.opponent.health) localMana=\(final.local.mana)/\(final.local.maxMana) remaining=\(final.remainingCount) drawn=\(final.drawnCount) hand=\(final.hand.map { $0.name }) handCount=\(final.local.handCount) oppDeck=\(final.opponent.deckCount) oppHand=\(final.opponent.handCount) drawnGroups=\(final.drawnCards.map { "\($0.name)x\($0.count):\($0.status)" }) played=\(final.opponentPlayed.map { "\($0.name)@\($0.turn)" }) secrets=\(final.opponentSecrets.map { "\($0.name):\($0.isActive)@\($0.turn)" }) localBoard=\(final.localBoard.map { "\($0.name) \($0.attack)/\($0.health)" }) oppBoard=\(final.opponentBoard.map { "\($0.name) \($0.attack)/\($0.health)" })")

        expect(final.phase == .ended)
        expect(final.result == .win)
        expect(final.turn == 21)
        expect(final.initialDeckCount == 30)
        expect(final.remainingCount + final.drawnCount == 30)
        expect(final.local.heroClass == .paladin)
        expect(final.opponent.heroClass == .mage)
        expect(final.local.name == "余烬旅人")
        expect(final.opponent.name == "霜语者")
        expect(final.local.health == 24)
        expect(final.opponent.health == 0)
        expect(final.hand.count == 2)
        expect(final.hand.contains { $0.name == "奥尔多卫士" })
        expect(final.hand.contains { $0.name == "列王守卫" })
        expect(final.local.handCount == 2)
        expect(final.remainingCount == 16)
        expect(final.opponentSecrets.count == 1)
        expect(final.opponentSecrets.first?.name == "法术反制")
        expect(final.opponentSecrets.first?.isActive == false)
        expect(final.opponentSecrets.first?.turn == 6)
        expect(!final.opponentPlayed.contains { $0.cardID == "CORE_EX1_287" })
        expect(final.opponent.deckCount == 12)

        let playedNames = Set(final.opponentPlayed.map { $0.cardID })
        expect(playedNames.contains("NEW1_012"))
        expect(playedNames.contains("CORE_CS2_029"))
        expect(playedNames.contains("CORE_CS2_032"))
        expect(playedNames.contains("CORE_CS2_023"))
        expect(!final.opponentPlayed.contains { $0.cardID == "GAME_005" })

        expect(final.localBoard.contains { $0.cardID == "CORE_OG_229" && $0.attack == 8 && $0.health == 8 })
        expect(final.opponentBoard.contains { $0.cardID == "CORE_NEW1_020" })
        expect(final.opponentBoard.count == 2)
        expect(final.localBoard.count == 3)
    }

    static func demoMidGameStates() {
        let script = DemoScript.standard()
        let parser = PowerLogParser()

        // 初始阶段：还没发牌时，初始牌库已经能识别
        parser.feed(script.steps[0].lines)
        guard let setupSnap = parser.snapshot() else { fail("setup 快照为空"); return }
        expect(setupSnap.phase == .mulligan)
        expect(setupSnap.remainingCount == 30)
        expect(setupSnap.opponent.deckCount == 30)
        expect(setupSnap.local.handCount == 0)
        expect(!setupSnap.local.isCurrent)

        // 换牌结束
        parser.feed(script.steps[1].lines)
        guard let mulliganSnap = parser.snapshot() else { fail("mulligan 快照为空"); return }
        expect(mulliganSnap.phase == .playing)
        expect(mulliganSnap.hand.count == 3)
        expect(mulliganSnap.hand.contains { $0.cardID == "NEW1_019" })
        expect(!mulliganSnap.hand.contains { $0.cardID == "CORE_CS2_097" })
        expect(mulliganSnap.remainingCount == 27)
        expect(mulliganSnap.opponent.handCount == 5)
        expect(mulliganSnap.opponentKnownHand.count == 1)
        expect(mulliganSnap.opponentKnownHand.first?.isCoin == true)
        expect(mulliganSnap.local.name == "余烬旅人")
        expect(mulliganSnap.opponent.name == "霜语者")

        // 第 1 回合：打出银色侍从
        parser.feed(script.steps[2].lines)
        guard let t1 = parser.snapshot() else { fail("T1 快照为空"); return }
        expect(t1.turn == 1)
        expect(t1.phase == .playing)
        expect(t1.isLocalTurn)
        expect(t1.localBoard.count == 1)
        expect(t1.localBoard.first?.name == "银色侍从")
        expect(t1.localBoard.first?.keywords.divineShield == true)
        expect(t1.local.maxMana == 1)
        expect(t1.local.mana == 0)
        expect(t1.remainingCount == 26)
        expect(t1.hand.count == 3)
        expect(t1.local.deckCount == t1.remainingCount)

        // 推进到第 8 回合开始（第 7 回合的法术反制已经触发）
        var stepIndex = 3
        while stepIndex < script.steps.count {
            parser.feed(script.steps[stepIndex].lines)
            stepIndex += 1
            if let snap = parser.snapshot(), snap.turn == 8 { break }
        }
        guard let afterT7 = parser.snapshot() else { fail("T7 快照为空"); return }
        print("AFTER T7: turn=\(afterT7.turn) secrets=\(afterT7.opponentSecrets.map { "\($0.name):\($0.isActive)" }) localHP=\(afterT7.local.health) drawn=\(afterT7.drawnCards.map { "\($0.name):\($0.status)" }) played=\(afterT7.opponentPlayed.map { $0.name }) boardL=\(afterT7.localBoard.map { "\($0.name) \($0.attack)/\($0.health)" }) boardO=\(afterT7.opponentBoard.map { "\($0.name) \($0.attack)/\($0.health)" })")
        expect(afterT7.turn == 8)
        expect(afterT7.round == 4, "双方各行动一次才算一回合")
        expect(afterT7.opponentSecrets.count == 1)
        expect(afterT7.opponentSecrets.first?.isActive == false)
        expect(afterT7.local.health == 27)
        expect(afterT7.drawnCards.contains { $0.cardID == "CORE_CS2_093" && $0.status == "已阵亡" })

        // 推进到第 13 回合开始（第 12 回合的寒冰箭已经命中）
        while stepIndex < script.steps.count {
            parser.feed(script.steps[stepIndex].lines)
            stepIndex += 1
            if let snap = parser.snapshot(), snap.turn == 13 { break }
        }
        guard let afterT12 = parser.snapshot() else { fail("T12 快照为空"); return }
        print("AFTER T12: turn=\(afterT12.turn) localHP=\(afterT12.local.health) hand=\(afterT12.hand.map { $0.name }) secrets=\(afterT12.opponentSecrets.map { "\($0.name):\($0.isActive)" })")
        expect(afterT12.turn == 13)
        expect(afterT12.round == 7)
        expect(afterT12.local.health == 24)
        expect(afterT12.hand.count == 1)
        expect(afterT12.hand.contains { $0.cardID == "CORE_EX1_382" })
        expect(afterT12.opponentSecrets.first?.isActive == false)

        // 第 13 回合：王者祝福后的军需官与水元素交换
        guard let t13 = parser.snapshot() else { fail("T13 快照为空"); return }
        print("T13: boardL=\(t13.localBoard.map { "\($0.name) \($0.attack)/\($0.health) max\($0.maxHealth) \($0.keywords.badges)" }) boardO=\(t13.opponentBoard.map { "\($0.name) \($0.attack)/\($0.health)" })")
        expect(t13.turn == 13)
        expect(t13.isLocalTurn)
        expect(!t13.opponentBoard.contains { $0.cardID == "CORE_CS2_033" })
        expect(t13.localBoard.contains { $0.cardID == "GVG_060" && $0.attack == 6 && $0.health == 2 && $0.maxHealth == 9 })
        expect(t13.localBoard.contains { $0.cardID == "CORE_CS2_088" && $0.keywords.taunt })
    }

    // MARK: - Low level parser behaviour

    static func pendingPlayerNameTagsBeforeResolution() {
        let log = """
        D 10:00:00.0000000 GameState.DebugPrintPower() - CREATE_GAME
        D 10:00:00.0000001 GameState.DebugPrintPower() -     GameEntity EntityID=1
        D 10:00:00.0000002 GameState.DebugPrintPower() -         tag=TURN value=1
        D 10:00:00.0000003 GameState.DebugPrintPower() -         tag=STEP value=BEGIN_MULLIGAN
        D 10:00:00.0000004 GameState.DebugPrintPower() -         tag=STATE value=RUNNING
        D 10:00:00.0000005 GameState.DebugPrintPower() -     Player EntityID=2 PlayerID=1 GameAccountId=[hi=7 lo=8]
        D 10:00:00.0000006 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000007 GameState.DebugPrintPower() -         tag=CARDTYPE value=PLAYER
        D 10:00:00.0000008 GameState.DebugPrintPower() -     Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]
        D 10:00:00.0000009 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000010 GameState.DebugPrintPower() -         tag=CARDTYPE value=PLAYER
        D 10:00:00.0000011 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=4 CardID=CORE_EX1_008
        D 10:00:00.0000012 GameState.DebugPrintPower() -         tag=ZONE value=DECK
        D 10:00:00.0000013 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000014 GameState.DebugPrintPower() -         tag=CARDTYPE value=MINION
        D 10:00:00.0000015 GameState.DebugPrintPower() -         tag=HEALTH value=1
        D 10:00:00.0000016 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=5 CardID=
        D 10:00:00.0000017 GameState.DebugPrintPower() -         tag=ZONE value=DECK
        D 10:00:00.0000018 GameState.DebugPrintPower() -         tag=CONTROLLER value=2
        D 10:00:00.0000019 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=6 CardID=HERO_04
        D 10:00:00.0000020 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000021 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000022 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000023 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000024 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=7 CardID=HERO_08
        D 10:00:00.0000025 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000026 GameState.DebugPrintPower() -         tag=CONTROLLER value=2
        D 10:00:00.0000027 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000028 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000029 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6
        D 10:00:00.0000030 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7
        D 10:00:00.0000031 GameState.DebugPrintPower() - TAG_CHANGE Entity=我 tag=RESOURCES value=2
        D 10:00:00.0000032 GameState.DebugPrintPower() - TAG_CHANGE Entity=你 tag=RESOURCES value=1
        D 10:00:00.0000033 GameState.DebugPrintPower() - TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY
        D 10:00:00.0000034 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=CURRENT_PLAYER value=1
        D 10:00:00.0001000 GameState.DebugPrintEntityChoices() - id=7 Player=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] TaskList=9 ChoiceType=MULLIGAN CountMin=0 CountMax=3
        D 10:00:00.0002000 GameState.DebugPrintEntityChoices() - id=8 Player=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] TaskList=9 ChoiceType=MULLIGAN CountMin=0 CountMax=3
        """
        let parser = PowerLogParser()
        parser.feed(log.split(separator: "\n").map(String.init))
        guard let snap = parser.snapshot() else { fail("快照为空"); return }
        expect(snap.local.name == "我")
        expect(snap.opponent.name == "你")
        expect(snap.local.mana == 2)
        expect(snap.opponent.mana == 1)
        expect(snap.local.heroClass == .paladin)
        expect(snap.opponent.heroClass == .mage)
        expect(snap.phase == .playing)
        expect(snap.isLocalTurn)
        expect(snap.initialDeckCount == 1)
        expect(snap.remainingCount == 1)
        expect(snap.opponent.deckCount == 1)
    }

    static func mulliganReturnClearsDrawnMark() {
        let parser = PowerLogParser()
        let base = """
        D 10:00:00.0000000 GameState.DebugPrintPower() - CREATE_GAME
        D 10:00:00.0000001 GameState.DebugPrintPower() -     GameEntity EntityID=1
        D 10:00:00.0000002 GameState.DebugPrintPower() -         tag=TURN value=1
        D 10:00:00.0000003 GameState.DebugPrintPower() -         tag=STEP value=BEGIN_MULLIGAN
        D 10:00:00.0000004 GameState.DebugPrintPower() -         tag=STATE value=RUNNING
        D 10:00:00.0000005 GameState.DebugPrintPower() -     Player EntityID=2 PlayerID=1 GameAccountId=[hi=7 lo=8]
        D 10:00:00.0000006 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000007 GameState.DebugPrintPower() -     Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]
        D 10:00:00.0000008 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000009 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=4 CardID=CORE_EX1_008
        D 10:00:00.0000010 GameState.DebugPrintPower() -         tag=ZONE value=DECK
        D 10:00:00.0000011 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000012 GameState.DebugPrintPower() -         tag=CARDTYPE value=MINION
        D 10:00:00.0000013 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=5 CardID=CORE_EX1_008
        D 10:00:00.0000014 GameState.DebugPrintPower() -         tag=ZONE value=DECK
        D 10:00:00.0000015 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000016 GameState.DebugPrintPower() -         tag=CARDTYPE value=MINION
        D 10:00:00.0000017 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=6 CardID=HERO_04
        D 10:00:00.0000018 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000019 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000020 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000021 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000022 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=7 CardID=HERO_08
        D 10:00:00.0000023 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000024 GameState.DebugPrintPower() -         tag=CONTROLLER value=2
        D 10:00:00.0000025 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000026 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000027 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6
        D 10:00:00.0000028 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7
        D 10:00:00.0000029 GameState.DebugPrintPower() - TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY
        D 10:00:00.0000030 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=CURRENT_PLAYER value=1
        D 10:00:00.0000031 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=银色侍从 id=4 zone=DECK zonePos=0 cardId=CORE_EX1_008 player=1] tag=ZONE value=HAND
        D 10:00:00.0000032 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=银色侍从 id=4 zone=HAND zonePos=1 cardId=CORE_EX1_008 player=1] tag=ZONE_POSITION value=1
        """
        parser.feed(base.split(separator: "\n").map(String.init))
        guard let s1 = parser.snapshot() else { fail("s1"); return }
        expect(s1.remainingCount == 1)
        expect(s1.hand.count == 1)
        expect(s1.local.handCount == 1)

        parser.feed(["D 10:00:00.0000033 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=银色侍从 id=4 zone=HAND zonePos=1 cardId=CORE_EX1_008 player=1] tag=ZONE value=DECK"])
        guard let s2 = parser.snapshot() else { fail("s2"); return }
        expect(s2.remainingCount == 2)
        expect(s2.hand.count == 0)
        expect(s2.drawnCount == 0)
        expect(s2.local.handCount == 0)

        parser.feed(["D 10:00:00.0000034 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=银色侍从 id=4 zone=DECK zonePos=0 cardId=CORE_EX1_008 player=1] tag=ZONE value=HAND"])
        guard let s3 = parser.snapshot() else { fail("s3"); return }
        expect(s3.remainingCount == 1)
        expect(s3.hand.count == 1)
        expect(s3.drawnCount == 1)
        expect(s3.drawnCards.first?.status == "手牌中")
    }

    static func gameEndByConcede() {
        let log = """
        D 10:00:00.0000000 GameState.DebugPrintPower() - CREATE_GAME
        D 10:00:00.0000001 GameState.DebugPrintPower() -     GameEntity EntityID=1
        D 10:00:00.0000002 GameState.DebugPrintPower() -         tag=TURN value=4
        D 10:00:00.0000003 GameState.DebugPrintPower() -         tag=STEP value=MAIN_READY
        D 10:00:00.0000004 GameState.DebugPrintPower() -         tag=STATE value=RUNNING
        D 10:00:00.0000005 GameState.DebugPrintPower() -     Player EntityID=2 PlayerID=1 GameAccountId=[hi=7 lo=8]
        D 10:00:00.0000006 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000007 GameState.DebugPrintPower() -     Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]
        D 10:00:00.0000008 GameState.DebugPrintPower() -         tag=PLAYSTATE value=PLAYING
        D 10:00:00.0000009 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=6 CardID=HERO_04
        D 10:00:00.0000010 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000011 GameState.DebugPrintPower() -         tag=CONTROLLER value=1
        D 10:00:00.0000012 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000013 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000014 GameState.DebugPrintPower() -     FULL_ENTITY - Creating ID=7 CardID=HERO_08
        D 10:00:00.0000015 GameState.DebugPrintPower() -         tag=ZONE value=PLAY
        D 10:00:00.0000016 GameState.DebugPrintPower() -         tag=CONTROLLER value=2
        D 10:00:00.0000017 GameState.DebugPrintPower() -         tag=CARDTYPE value=HERO
        D 10:00:00.0000018 GameState.DebugPrintPower() -         tag=HEALTH value=30
        D 10:00:00.0000019 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6
        D 10:00:00.0000020 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7
        D 10:00:00.0000021 GameState.DebugPrintPower() - TAG_CHANGE Entity=我 tag=CURRENT_PLAYER value=1
        D 10:00:00.0000022 GameState.DebugPrintPower() - TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=PLAYSTATE value=CONCEDED
        D 10:00:00.0000023 GameState.DebugPrintPower() - TAG_CHANGE Entity=GameEntity tag=STATE value=COMPLETE
        """
        let parser = PowerLogParser()
        parser.feed(log.split(separator: "\n").map(String.init))
        guard let snap = parser.snapshot() else { fail("快照为空"); return }
        expect(snap.phase == .ended)
        expect(snap.result == .loss)
        expect(!snap.isLocalTurn)
    }

    // MARK: - Deck auto-detection

    static func deckDetectorProgressiveOnDemoGame() throws {
        let script = DemoScript.standard()
        let decoy = Deck(
            name: "干扰卡组",
            heroClass: .paladin,
            cards: DemoScript.opponentDeckList.map { DeckCardEntry(cardID: $0.0, count: $0.1) }
        )
        let parser = PowerLogParser()
        parser.feed(script.steps[0].lines)
        guard let setup = parser.snapshot() else { fail("setup 快照为空"); return }
        let d0 = DeckDetector.detect(snapshot: setup, decks: [script.deck, decoy])
        expect(d0.deck?.id == script.deck.id)
        expect(d0.matchedCount == 30)
        expect(d0.source == .deckCards)

        parser.feed(script.steps[1].lines)
        guard let mulligan = parser.snapshot() else { fail("mulligan 快照为空"); return }
        let dm = DeckDetector.detect(snapshot: mulligan, decks: [script.deck, decoy])
        expect(dm.deck?.id == script.deck.id)

        for step in script.steps.dropFirst(2) { parser.feed(step.lines) }
        guard let final = parser.snapshot() else { fail("final 快照为空"); return }
        let df = DeckDetector.detect(snapshot: final, decks: [script.deck, decoy])
        expect(df.deck?.id == script.deck.id)
        expect(df.matchedCount == 30, "整局结束后应能匹配完整 30 张牌库，实际 \(df.matchedCount)")

        expect(!DeckDetector.detect(snapshot: final, decks: []).didDetect)
        // 职业不符的卡组要被排除
        let mageDeck = Deck(name: "法师卡组", heroClass: .mage, cards: script.deck.cards)
        let dClass = DeckDetector.detect(snapshot: final, decks: [mageDeck, decoy])
        expect(!dClass.didDetect, "圣骑士对局不应匹配到法师卡组")
    }

    static func deckDetectorBlindModernLog() throws {
        // 模拟真实现代 Power.log：开局牌库里的牌 CardID 为空，起手/抽到才揭示。
        let script = DemoScript.standard()
        let db = CardDB.shared
        var localDeck: [String] = []
        for entry in DemoScript.localDeckList {
            for _ in 0..<entry.1 { localDeck.append(entry.0) }
        }
        expect(localDeck.count == 30)

        func line(_ payload: String) -> String { "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)" }
        func id(of cardID: String) -> Int {
            guard let idx = localDeck.firstIndex(of: cardID) else { return -1 }
            return 4 + idx
        }

        var lines: [String] = []
        lines.append(line("CREATE_GAME"))
        lines.append(line("    GameEntity EntityID=1"))
        for t in ["tag=TURN value=1", "tag=STEP value=BEGIN_MULLIGAN", "tag=STATE value=RUNNING", "tag=CARDTYPE value=GAME", "tag=ZONE value=PLAY", "tag=ENTITY_ID value=1"] {
            lines.append(line("        \(t)"))
        }
        lines.append(line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=144115193835963207 lo=987654321]"))
        for t in ["tag=PLAYER_ID value=1", "tag=HERO_ENTITY value=64", "tag=HERO_POWER value=65", "tag=FIRST_PLAYER value=1", "tag=ZONE value=PLAY", "tag=CONTROLLER value=1", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=2"] {
            lines.append(line("        \(t)"))
        }
        // 真实现代日志里双方都可能带账号信息，开局时无法仅凭账号判断哪边是本地玩家
        lines.append(line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=144115193835963207 lo=444444444]"))
        for t in ["tag=PLAYER_ID value=2", "tag=HERO_ENTITY value=66", "tag=HERO_POWER value=67", "tag=FIRST_PLAYER value=0", "tag=ZONE value=PLAY", "tag=CONTROLLER value=2", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=3"] {
            lines.append(line("        \(t)"))
        }
        for (i, _) in localDeck.enumerated() {
            let eid = 4 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=1"))
            lines.append(line("    tag=CARDTYPE value=INVALID"))
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        for i in 0..<30 {
            let eid = 34 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=2"))
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        func heroBlock(id eid: Int, cardID: String, type: String, controller: Int, health: Int?) {
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID=\(cardID)"))
            lines.append(line("    tag=ZONE value=PLAY"))
            lines.append(line("    tag=CONTROLLER value=\(controller)"))
            lines.append(line("    tag=CARDTYPE value=\(type)"))
            if let h = health { lines.append(line("    tag=HEALTH value=\(h)")) }
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        heroBlock(id: 64, cardID: "HERO_04", type: "HERO", controller: 1, health: 30)
        heroBlock(id: 65, cardID: "HERO_04bp", type: "HERO_POWER", controller: 1, health: nil)
        heroBlock(id: 66, cardID: "HERO_08", type: "HERO", controller: 2, health: 30)
        heroBlock(id: 67, cardID: "HERO_08bp", type: "HERO_POWER", controller: 2, health: nil)

        // 第一条非初始化 TAG_CHANGE：结算初始牌库（此时牌库里的牌仍未揭示）
        lines.append(line("TAG_CHANGE Entity=GameEntity tag=STEP value=BEGIN_MULLIGAN"))

        let parser = PowerLogParser()
        parser.feed(lines)
        // 双方都有账号且尚未揭示任何本地起手牌：此时不能贸然输出快照（否则会把双方读反）
        expect(parser.snapshot() == nil, "本地身份未确定前不应输出可能读反对手的快照")

        let handCardIDs = ["CORE_EX1_008", "GVG_058", "CORE_CS2_097"]
        func revealStartHandCard(_ cardID: String, pos: Int) {
            let eid = id(of: cardID)
            let name = db.displayName(for: cardID)
            let payload = "FULL_ENTITY - Updating [entityName=\(name) id=\(eid) zone=HAND zonePos=\(pos) cardId=\(cardID) player=1] CardID=\(cardID)"
            parser.feed([line(payload), line("    tag=ZONE value=HAND"), line("    tag=ZONE_POSITION value=\(pos)")])
        }

        // 只揭示第一张起手牌：用来测试镜像卡组并列时用「当前选中卡组」打破平局
        revealStartHandCard(handCardIDs[0], pos: 1)
        guard let firstSnap = parser.snapshot() else { fail("起手快照为空"); return }
        expect(firstSnap.local.heroClass == .paladin, "应识别出本地英雄职业")
        expect(firstSnap.initialDeckCount == 30, "应识别出 30 个本地牌库卡位，实际 \(firstSnap.initialDeckCount)")
        expect(firstSnap.unknownDeckCount == 29, "其余 29 张应标记为未揭示，实际 \(firstSnap.unknownDeckCount)")
        expect(firstSnap.drawnCards.reduce(0) { $0 + $1.count } == 1)

        let twinA = script.deck
        let twinB = Deck(name: "镜像卡组", heroClass: .paladin, cards: script.deck.cards)
        let tie = DeckDetector.detect(snapshot: firstSnap, decks: [twinA, twinB])
        expect(tie.didDetect, "只看到一张牌时至少应识别到候选卡组")
        expect(!tie.isConfident, "两个完全相同的卡组并列时不应标记为确定")
        let tiePreferred = DeckDetector.detect(snapshot: firstSnap, decks: [twinA, twinB], preferredID: twinB.id)
        expect(tiePreferred.deck?.id == twinB.id)
        expect(tiePreferred.isConfident, "并列时优先采用当前选中的卡组并视为确定")

        // 揭示其余两张起手牌
        revealStartHandCard(handCardIDs[1], pos: 2)
        revealStartHandCard(handCardIDs[2], pos: 3)
        guard let handSnap = parser.snapshot() else { fail("起手揭示后快照为空"); return }
        expect(handSnap.hand.count == 3, "手牌中应有 3 张已揭示的牌，实际 \(handSnap.hand.count)")
        expect(handSnap.unknownDeckCount == 27)

        let decoy = Deck(
            name: "干扰卡组",
            heroClass: .paladin,
            cards: DemoScript.opponentDeckList.map { DeckCardEntry(cardID: $0.0, count: $0.1) }
        )
        let d3 = DeckDetector.detect(snapshot: handSnap, decks: [script.deck, decoy])
        expect(d3.deck?.id == script.deck.id)
        expect(d3.matchedCount == 3, "三张起手牌应全部匹配，实际 \(d3.matchedCount)")
        expect(d3.source == .deckCards)
        expect(d3.isConfident)

        // 抽到第 4 张牌：SHOW_ENTITY 揭示 ID，再通过带 cardId 的 TAG_CHANGE 进入手牌
        let drawCard = "CORE_CS2_188"
        let drawID = id(of: drawCard)
        let drawName = db.displayName(for: drawCard)
        parser.feed([
            line("SHOW_ENTITY - Updating Entity=[entityName=\(drawName) id=\(drawID) zone=DECK zonePos=0 cardId= player=1] CardID=\(drawCard)"),
            line("TAG_CHANGE Entity=[entityName=\(drawName) id=\(drawID) zone=HAND zonePos=4 cardId=\(drawCard) player=1] tag=ZONE value=HAND"),
        ])
        guard let drawSnap = parser.snapshot() else { fail("抽牌后快照为空"); return }
        expect(drawSnap.hand.count == 4, "抽牌后手牌应为 4 张，实际 \(drawSnap.hand.count)")
        expect(drawSnap.unknownDeckCount == 26)
        let d4 = DeckDetector.detect(snapshot: drawSnap, decks: [script.deck, decoy])
        expect(d4.deck?.id == script.deck.id)
        expect(d4.matchedCount == 4, "四张已揭示的牌应全部匹配，实际 \(d4.matchedCount)")
        expect(d4.evidenceCount == 4)
        // 支持不同系列版本的同一张牌（按中文名归一化）
        let altDeckCards = script.deck.cards.map { entry -> DeckCardEntry in
            if entry.cardID == "CORE_EX1_008" {
                let alt = db.find(byName: "银色侍从")?.id ?? entry.cardID
                return DeckCardEntry(cardID: alt, count: entry.count)
            }
            return entry
        }
        let altDeck = Deck(name: "异版报告骑", heroClass: .paladin, cards: altDeckCards)
        let dAlt = DeckDetector.detect(snapshot: drawSnap, decks: [altDeck, decoy])
        expect(dAlt.deck?.id == altDeck.id, "同一张牌的不同系列 CardID 也应能匹配")
    }

    // MARK: - Hidden deck completion & incremental setup

    static func snapshotMidSetupDoesNotLockDeckSlots() throws {
        func line(_ payload: String) -> String { "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)" }
        var lines: [String] = [
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=2]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]"),
        ]
        // 先只给前 10 个牌库实体，模拟日志分片送达 / 快照落在初始化块中间
        for eid in 4..<14 {
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=1"))
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        let parser = PowerLogParser()
        parser.feed(lines)
        guard let partial = parser.snapshot() else { fail("初始化中途快照为空"); return }
        expect(partial.initialDeckCount == 10, "初始化中途只应有 10 个卡位，实际 \(partial.initialDeckCount)")

        // 继续送达剩余 20 个牌库实体 + 职业英雄，然后才出现真正的事件边界
        var rest: [String] = []
        for eid in 14..<34 {
            rest.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            rest.append(line("    tag=ZONE value=DECK"))
            rest.append(line("    tag=CONTROLLER value=1"))
            rest.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        for (eid, card, type, hp) in [(64, "HERO_04", "HERO", 30), (66, "HERO_04bp", "HERO_POWER", 0), (65, "HERO_08", "HERO", 30), (67, "HERO_08bp", "HERO_POWER", 0)] {
            rest.append(line("FULL_ENTITY - Creating ID=\(eid) CardID=\(card)"))
            rest.append(line("    tag=ZONE value=PLAY"))
            rest.append(line("    tag=CONTROLLER value=\(eid == 65 || eid == 67 ? 2 : 1)"))
            rest.append(line("    tag=CARDTYPE value=\(type)"))
            if hp > 0 { rest.append(line("    tag=HEALTH value=\(hp)")) }
            rest.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        rest.append(line("TAG_CHANGE Entity=1 tag=STEP value=BEGIN_MULLIGAN"))
        parser.feed(rest)
        guard let final = parser.snapshot() else { fail("初始化结束后快照为空"); return }
        expect(final.initialDeckCount == 30, "初始化中途取过快照不应锁死牌库卡位，实际 \(final.initialDeckCount)")
        expect(final.unknownDeckCount == 30)
        expect(final.phase == .mulligan)
    }

    static func deckCompletionFillsHiddenDeckCards() throws {
        // 复刻真实现代日志：开局 30 张牌库里所有 CardID 都是空的（全是隐藏牌）
        let script = DemoScript.standard()
        let db = CardDB.shared
        var localDeck: [String] = []
        for entry in DemoScript.localDeckList { for _ in 0..<entry.1 { localDeck.append(entry.0) } }
        expect(localDeck.count == 30)
        func entityID(of cardID: String) -> Int {
            guard let idx = localDeck.firstIndex(of: cardID) else { return -1 }
            return 4 + idx
        }
        func line(_ payload: String) -> String { "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)" }

        var lines: [String] = [line("CREATE_GAME"), line("    GameEntity EntityID=1")]
        for t in ["tag=TURN value=1", "tag=STEP value=BEGIN_MULLIGAN", "tag=STATE value=RUNNING", "tag=CARDTYPE value=GAME", "tag=ZONE value=PLAY", "tag=ENTITY_ID value=1"] {
            lines.append(line("        \(t)"))
        }
        lines.append(line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=2]"))
        for t in ["tag=PLAYER_ID value=1", "tag=FIRST_PLAYER value=1", "tag=ZONE value=PLAY", "tag=CONTROLLER value=1", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=2"] {
            lines.append(line("        \(t)"))
        }
        lines.append(line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]"))
        for t in ["tag=PLAYER_ID value=2", "tag=FIRST_PLAYER value=0", "tag=ZONE value=PLAY", "tag=CONTROLLER value=2", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=3"] {
            lines.append(line("        \(t)"))
        }
        for (i, _) in localDeck.enumerated() {
            let eid = 4 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=1"))
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        for i in 0..<30 {
            let eid = 34 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=2"))
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        for (eid, card, type, ctrl, hp) in [(64, "HERO_04", "HERO", 1, 30), (65, "HERO_04bp", "HERO_POWER", 1, 0), (66, "HERO_08", "HERO", 2, 30), (67, "HERO_08bp", "HERO_POWER", 2, 0)] {
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID=\(card)"))
            lines.append(line("    tag=ZONE value=PLAY"))
            lines.append(line("    tag=CONTROLLER value=\(ctrl)"))
            lines.append(line("    tag=CARDTYPE value=\(type)"))
            if hp > 0 { lines.append(line("    tag=HEALTH value=\(hp)")) }
            lines.append(line("    tag=ENTITY_ID value=\(eid)"))
        }
        lines.append(line("TAG_CHANGE Entity=GameEntity tag=STEP value=BEGIN_MULLIGAN"))

        let parser = PowerLogParser()
        parser.feed(lines)
        guard let raw = parser.snapshot() else { fail("快照为空"); return }
        expect(raw.initialDeckCount == 30)
        expect(raw.unknownDeckCount == 30, "开局整副牌库都应是隐藏牌，实际 \(raw.unknownDeckCount)")
        expect(raw.remainingCount == 0)
        expect(raw.hand.isEmpty)

        // 起手 3 张牌揭示到手牌
        let handIDs = ["CORE_EX1_008", "GVG_058", "CORE_CS2_097"]
        for (pos, cid) in handIDs.enumerated() {
            let eid = entityID(of: cid)
            let name = db.displayName(for: cid)
            parser.feed([
                line("FULL_ENTITY - Updating [entityName=\(name) id=\(eid) zone=HAND zonePos=\(pos + 1) cardId=\(cid) player=1] CardID=\(cid)"),
                line("    tag=ZONE value=HAND"),
                line("    tag=ZONE_POSITION value=\(pos + 1)"),
            ])
        }
        guard let raw2 = parser.snapshot() else { fail("揭示手牌后快照为空"); return }
        expect(raw2.hand.count == 3)
        expect(raw2.remainingCount == 0)
        expect(raw2.unknownDeckCount == 27, "揭示 3 张手牌后牌库还剩 27 个未知卡位，实际 \(raw2.unknownDeckCount)")

        // 只导入了一套匹配的卡组：补全后牌库列表立刻完整，且扣除了起手 3 张
        let filled = raw2.completingUnknownDeck(with: script.deck)
        expect(filled.unknownDeckCount == 0)
        expect(filled.remainingCount == 27, "起手 3 张后牌库应补全为 27 张，实际 \(filled.remainingCount)")
        expect(filled.remainingDeck.reduce(0) { $0 + $1.count } == 27)
        let tirionName = db.displayName(for: "CORE_EX1_383")
        expect(filled.remainingDeck.first(where: { $0.name == tirionName })?.count == 1, "补全后的牌库应包含提里奥·弗丁")
        let squireName = db.displayName(for: handIDs[0])
        expect(filled.remainingDeck.first(where: { $0.name == squireName })?.count == 1, "起手已拿到 1 张银色侍从，牌库应只剩 1 张，实际 \(filled.remainingDeck.first(where: { $0.name == squireName })?.count ?? -1)")
        expect(!filled.remainingDeck.contains(where: { $0.name == db.displayName(for: handIDs[1]) && $0.count > 1 }), "起手拿到的唯一牌不应再出现在牌库里")

        // 抽到第 4 张牌：牌库补全应继续减少到 26 张
        let drawCard = "CORE_CS2_188"
        let drawID = entityID(of: drawCard)
        let drawName = db.displayName(for: drawCard)
        parser.feed([
            line("SHOW_ENTITY - Updating Entity=[entityName=\(drawName) id=\(drawID) zone=DECK zonePos=0 cardId= player=1] CardID=\(drawCard)"),
            line("TAG_CHANGE Entity=[entityName=\(drawName) id=\(drawID) zone=HAND zonePos=4 cardId=\(drawCard) player=1] tag=ZONE value=HAND"),
        ])
        guard let raw3 = parser.snapshot() else { fail("抽牌后快照为空"); return }
        expect(raw3.hand.count == 4)
        expect(raw3.unknownDeckCount == 26)
        let driftDeck = Deck(name: "偏差", heroClass: .paladin, cards: [
            DeckCardEntry(cardID: handIDs[0], count: 1),
            DeckCardEntry(cardID: handIDs[1], count: 1),
            DeckCardEntry(cardID: handIDs[2], count: 1),
            DeckCardEntry(cardID: "CS2_029", count: 14),
            DeckCardEntry(cardID: "CORE_EX1_383", count: 13)
        ])
        let drift = raw3.completingUnknownDeck(with: driftDeck)
        expect(drift.remainingDeck.map(\.count).sorted() == [12, 13])
        expect(drift.uncertainDeckNames.count == 2 && drift.unknownDeckCount == 1)
        expect(DrawForecast(snapshot: drift).blocker != nil)
        let filled3 = raw3.completingUnknownDeck(with: script.deck)
        expect(filled3.unknownDeckCount == 0)
        expect(filled3.remainingCount == 26, "抽到第 4 张后牌库应为 26 张，实际 \(filled3.remainingCount)")

        // 不匹配的卡组不能硬套：张数、牌名对不上时应保持原样（仍显示未知牌库）
        let wrongDeck = Deck(name: "错配卡组", heroClass: .paladin, cards: [DeckCardEntry(cardID: "CS2_029", count: 30)])
        expect(wrongDeck.totalCards == 30)
        let notFilled = raw3.completingUnknownDeck(with: wrongDeck)
        expect(notFilled.unknownDeckCount == 26, "错配卡组不应补全牌库")
        expect(notFilled.remainingCount == 0)
        // 张数不符（例如 40 张卡组）也不应补全
        let bigDeck = Deck(name: "四十张", heroClass: .paladin, cards: script.deck.cards + [DeckCardEntry(cardID: "CS2_029", count: 10)])
        expect(bigDeck.totalCards == 40)
        expect(raw3.completingUnknownDeck(with: bigDeck).unknownDeckCount == 26)
        expect(drift.uncertainDeckIDs.count == 2)
        // 原始牌在手中变形，另有两张生成的疫病洗入，不能多扣或少扣原牌。
        parser.feed([
            line("CHANGE_ENTITY - Updating Entity=\(drawID) CardID=TIME_871"),
            line("FULL_ENTITY - Creating ID=101 CardID=TTN_450t"),
            line("    tag=CONTROLLER value=1"), line("    tag=ZONE value=DECK"),
            line("FULL_ENTITY - Creating ID=102 CardID=TTN_450t3"),
            line("    tag=CONTROLLER value=1"), line("    tag=ZONE value=DECK"),
            line("FULL_ENTITY - Creating ID=103 CardID=TTN_851"),
            line("    tag=CONTROLLER value=2"), line("    tag=ZONE value=SECRET"),
            line("    tag=OBJECTIVE value=1"), line("    tag=OBJECTIVE_AURA value=1"),
            line("FULL_ENTITY - Creating ID=104 CardID=TLC_817"),
            line("    tag=CONTROLLER value=2"), line("    tag=ZONE value=SECRET"),
            line("    tag=QUEST value=1"), line("    tag=QUEST_PROGRESS_TOTAL value=6"),
            line("FULL_ENTITY - Creating ID=105 CardID=EX1_287"),
            line("    tag=CONTROLLER value=2"), line("    tag=ZONE value=SECRET"),
            line("    tag=SECRET value=1")
        ])
        guard let after = parser.snapshot()?.completingUnknownDeck(with: script.deck) else {
            fail("变形后缺少牌库快照")
            return
        }
        expect(after.hand.contains { $0.cardID == "TIME_871" })
        expect(after.remainingDeck == filled3.remainingDeck && after.unknownDeckCount == 0)
        expect(after.generatedCount == 2 && after.local.deckCount == 28)
        expect(after.opponentAuras.map { $0.cardID } == ["TTN_851"])
        expect(after.opponentQuests.map { $0.cardID } == ["TLC_817"])
        expect(after.opponentSecrets.map { $0.cardID } == ["EX1_287"])
        expect(after.globalEffects.contains { $0.kind == .aura && !$0.ownerIsLocal && $0.cardID == "TTN_851" })
        parser.feed(line("TAG_CHANGE Entity=103 tag=ZONE value=GRAVEYARD"))
        expect(parser.snapshot()?.opponentAuras.first?.active == false)
        expect(parser.snapshot()?.globalEffects.contains { $0.cardID == "TTN_851" } == false)
    }

    // MARK: - Deck win stats

    static func deckWinStatsSummarize() throws {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func e(_ deck: String, _ cls: HeroClass, _ r: MatchResult, _ min: Double) -> DeckWinStats.Entry {
            .init(deckName: deck, opponentClass: cls, result: r, date: base.addingTimeInterval(min * 60))
        }
        let entries: [DeckWinStats.Entry] = [
            e("恶魔猎手卡组", .mage, .win, 1),
            e("恶魔猎手卡组", .rogue, .loss, 2),
            e("恶魔猎手卡组", .mage, .loss, 3),
            e("恶魔猎手卡组", .warrior, .tie, 4),
            e("恶魔猎手卡组", .mage, .win, 5),
            e("恶魔猎手卡组", .rogue, .loss, 6),
            e("恶魔猎手卡组", .priest, .unknown, 7),
            e("另一套牌", .mage, .win, 8),
            e("恶魔猎手 · 自动识别", .rogue, .loss, 9),
        ]
        let stats = DeckWinStats.summarize(entries: entries, deckName: "恶魔猎手卡组", recentLimit: 3)
        expect(stats.wins == 2 && stats.losses == 3 && stats.ties == 1, "只统计指定卡组；unknown 忽略、其他卡组不混入")
        expect(stats.games == 6 && stats.decisiveGames == 5)
        expect(abs((stats.winRate ?? 0) - 0.4) < 0.0001, "胜率只按分胜负的场次：2 / (2+3)")
        expect(stats.winRateText == "40.0%")
        expect(stats.recordText == "2 / 3")
        expect(stats.recent == [.tie, .win, .loss], "最近走势取按时间排序后的最后 3 场（旧 → 新）：第 4 分钟 tie、第 5 分钟 win、第 6 分钟 loss")
        expect(stats.matchups.count == 3)
        // 排序：场次多者在前（法师 3 场 → 潜行者 2 场 → 战士 1 场）
        expect(stats.matchups.map(\.heroClass) == [.mage, .rogue, .warrior])
        let mage = stats.matchups[0]
        expect(mage.wins == 2 && mage.losses == 1 && mage.ties == 0)
        expect(mage.winRateText == "66.7%" && mage.recordText == "2 / 1")
        let rogue = stats.matchups[1]
        expect(rogue.wins == 0 && rogue.losses == 2 && rogue.winRateText == "0.0%")
        let warrior = stats.matchups[2]
        expect(warrior.wins == 0 && warrior.losses == 0 && warrior.ties == 1)
        expect(warrior.winRate == nil && warrior.winRateText == "—" && warrior.recordText == "0 / 0")
        expect(stats.rowCount == 4, "1 行套牌胜率 + 3 个对手职业")

        // 没有任何记录的卡组
        let empty = DeckWinStats.summarize(entries: entries, deckName: "不存在的卡组")
        expect(empty.isEmpty && empty.games == 0 && empty.winRate == nil)
        expect(empty.winRateText == "—" && empty.recordText == "0 / 0" && empty.matchups.isEmpty)
        expect(empty.rowCount == 1)

        // 演示样例：各职业合计应与总战绩一致
        let demo = DeckWinStats.demo(deckName: "报告骑")
        let sumW = demo.matchups.reduce(0) { $0 + $1.wins }
        let sumL = demo.matchups.reduce(0) { $0 + $1.losses }
        expect(demo.wins == sumW && demo.losses == sumL, "演示数据各职业合计与总战绩一致")
        expect(demo.wins == 14 && demo.losses == 6 && demo.winRateText == "70.0%")
        expect(demo.matchups.first?.heroClass == .mage && demo.matchups.first?.winRateText == "80.0%")
        expect(demo.matchups.count == 7 && demo.recent.count <= 12)
        expect(demo.matchups.allSatisfy { $0.games > 0 && $0.recent.count <= 12 })
    }

    /// 局内统计表只显示「套牌胜率 + 本局对手职业」两行
    static func deckWinStatsFocusOnCurrentOpponent() throws {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func entry(_ cls: HeroClass, _ result: MatchResult, _ minute: Double) -> DeckWinStats.Entry {
            DeckWinStats.Entry(deckName: "报告骑", opponentClass: cls, result: result, date: base.addingTimeInterval(minute * 60))
        }
        let entries: [DeckWinStats.Entry] = [
            entry(.mage, .win, 1), entry(.mage, .win, 2), entry(.mage, .loss, 3),
            entry(.rogue, .win, 4), entry(.rogue, .loss, 5),
            entry(.druid, .tie, 6),
            DeckWinStats.Entry(deckName: "别的卡组", opponentClass: .priest, result: .win, date: base.addingTimeInterval(420)),
            DeckWinStats.Entry(deckName: "报告骑", opponentClass: .warlock, result: .unknown, date: base.addingTimeInterval(480)),
        ]
        let all = DeckWinStats.summarize(entries: entries, deckName: "报告骑")
        expect(all.matchups.count == 3 && all.rowCount == 4, "全量汇总含 3 个交手职业")

        // 本局对手是潜行者 → 只保留潜行者对阵行，总胜率仍是整套牌的
        let focused = all.focusing(on: .rogue)
        expect(focused.rowCount == 2, "局内统计表固定两行，实际 \(focused.rowCount)")
        expect(focused.matchups.count == 1 && focused.matchups[0].heroClass == .rogue)
        expect(focused.matchups[0].wins == 1 && focused.matchups[0].losses == 1 && focused.matchups[0].winRateText == "50.0%")
        expect(focused.matchups[0].recordText == "1 / 1")
        expect(focused.matchups[0].recent == [.win, .loss], "对阵行走势只取与该职业的交手")
        expect(focused.wins == 3 && focused.losses == 2 && focused.ties == 1, "总胜率不随筛选变化")
        expect(focused.winRateText == "60.0%" && focused.recordText == "3 / 2", "总胜率：\(focused.winRateText) \(focused.recordText)")
        expect(focused.recent == all.recent && focused.deckName == all.deckName)

        // 本局对手没交手过 → 仍给出 0/0 占位行，表格保持两行
        let fresh = all.focusing(on: .hunter)
        expect(fresh.rowCount == 2 && fresh.matchups.count == 1)
        expect(fresh.matchups[0].heroClass == .hunter && fresh.matchups[0].games == 0)
        expect(fresh.matchups[0].winRateText == "—" && fresh.matchups[0].recordText == "0 / 0")
        expect(fresh.winRateText == all.winRateText, "占位行不影响总胜率")

        // 对手职业未知 → 只显示总胜率一行
        let unknown = all.focusing(on: nil)
        expect(unknown.rowCount == 1 && unknown.matchups.isEmpty)
        expect(all.focusing(on: .neutral).rowCount == 1)

        // 演示数据同样按本局对手收窄
        let demo = DeckWinStats.demo(deckName: "报告骑").focusing(on: .mage)
        expect(demo.rowCount == 2 && demo.matchups[0].heroClass == .mage)
        expect(demo.matchups[0].winRateText == "80.0%" && demo.matchups[0].recordText == "4 / 1")
        expect(demo.winRateText == "70.0%" && demo.recordText == "14 / 6")
    }

    /// 胜率按具体卡组身份过滤：同职业的两副牌、同名但不同 ID 的牌不能混在一起。
    static func deckWinStatsFiltersByDeckKey() throws {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let entries: [DeckWinStats.Entry] = [
            .init(deckName: "同名卡组", opponentClass: .mage, result: .win, date: base, deckKey: "blizzard:1"),
            .init(deckName: "同名卡组", opponentClass: .mage, result: .loss, date: base.addingTimeInterval(60), deckKey: "blizzard:2"),
            // 同一副牌改名后仍应计入同一卡组
            .init(deckName: "改名后的卡组", opponentClass: .druid, result: .loss, date: base.addingTimeInterval(120), deckKey: "blizzard:1"),
        ]
        let deck1 = DeckWinStats.summarize(entries: entries, deckName: "同名卡组", deckKey: "blizzard:1")
        expect(deck1.wins == 1 && deck1.losses == 1, "只统计 blizzard:1（含改名后的记录）")
        expect(deck1.matchups.first(where: { $0.heroClass == .mage })?.wins == 1)
        expect(deck1.matchups.first(where: { $0.heroClass == .mage })?.losses == 0)
        expect(deck1.matchups.first(where: { $0.heroClass == .druid })?.losses == 1)

        let deck2 = DeckWinStats.summarize(entries: entries, deckName: "同名卡组", deckKey: "blizzard:2")
        expect(deck2.wins == 0 && deck2.losses == 1, "同名但不同 ID 的卡组不能混入 blizzard:1 的战绩")
        expect(deck2.matchups.count == 1 && deck2.matchups[0].heroClass == .mage && deck2.matchups[0].losses == 1)

        // 旧记录没有 deckKey 时退回按卡组名匹配
        let legacy: [DeckWinStats.Entry] = [
            .init(deckName: "旧卡组", opponentClass: .rogue, result: .win, date: base),
            .init(deckName: "旧卡组", opponentClass: .rogue, result: .loss, date: base.addingTimeInterval(60), deckKey: "blizzard:9"),
        ]
        let legacyStats = DeckWinStats.summarize(entries: legacy, deckName: "旧卡组", deckKey: "blizzard:9")
        expect(legacyStats.wins == 1 && legacyStats.losses == 1)
    }

    // MARK: - Card relations / updatable card DB

    private static func decodeCards(_ json: String) -> [CardInfo] {
        guard let data = json.data(using: .utf8), let cards = try? JSONDecoder().decode([CardInfo].self, from: data) else { return [] }
        return cards
    }

    static func cardRelationsRules() throws {
        let cards = decodeCards("""
        [
          {"id":"TST_001","name":"动员测试","cost":3,"type":"SPELL","text":"召唤三个{0}的<b>银色新兵</b>。","set":"CORE","collectible":true,"cardClass":"PALADIN"},
          {"id":"TST_001t","name":"银色新兵","cost":1,"type":"MINION","attack":1,"health":1,"text":"<b>冲锋</b>","set":"EXPAND","collectible":false},
          {"id":"TST_001t2","name":"银色新兵","cost":1,"type":"MINION","attack":1,"health":1,"set":"EXPAND","collectible":false},
          {"id":"TST_002","name":"冲锋","cost":2,"type":"SPELL","text":"使一个随从获得冲锋。","set":"EXPAND","collectible":false},
          {"id":"TST_003","name":"尖啸测试","cost":1,"type":"SPELL","text":"使一个随从获得冲锋。","set":"EXPAND","collectible":true},
          {"id":"TST_004","name":"召唤师","cost":4,"type":"MINION","attack":2,"health":3,"text":"<b>战吼：</b>召唤一个树人。","set":"EXPAND","collectible":true},
          {"id":"TST_004t","name":"树人","cost":1,"type":"MINION","attack":2,"health":2,"set":"EXPAND","collectible":false},
          {"id":"TST_005","name":"重印动员","cost":3,"type":"SPELL","text":"无关文本。","set":"VANILLA","collectible":true},
          {"id":"TST_006","name":"衍生动漫","cost":2,"type":"SPELL","text":"召唤一个树人。","set":"EXPAND","collectible":true,"childIds":["TST_007"]},
          {"id":"TST_007","name":"神秘生物","cost":5,"type":"MINION","attack":5,"health":5,"set":"EXPAND","collectible":false},
          {"id":"TST_008","name":"产生非收藏","cost":1,"type":"SPELL","text":"召唤一个银色新兵。","set":"EXPAND","collectible":true},
          {"id":"GILA_X_1","name":"复活","cost":1,"type":"SPELL","set":"GILNEAS","collectible":false},
          {"id":"TST_009","name":"复活测试","cost":1,"type":"SPELL","text":"复活一个随从。","set":"EXPAND","collectible":true},
          {"id":"TST_010","name":"重复动员","cost":3,"type":"SPELL","text":"无关。","set":"CORE","collectible":true},
          {"id":"TST_011","name":"动员测试","cost":3,"type":"SPELL","text":"无关文本。","set":"VANILLA","collectible":true}
        ]
        """)
        expect(cards.count == 15)

        let rel = CardRelations(cards: cards)
        // 名称提及 + 令牌同名归并 + 忽略关键词「冲锋」与单人令牌「复活」
        expect(rel.derivedIDs(of: "TST_001") == ["TST_001t"], "文本点名「银色新兵」：8 个同名令牌只保留代表 TST_001t")
        expect(rel.derivedIDs(of: "TST_003").isEmpty, "「冲锋」是关键词，不能当作衍生牌")
        expect(rel.derivedIDs(of: "TST_009").isEmpty, "单人内容前缀 GILA_ 的「复活」令牌不计入")
        expect(rel.derivedIDs(of: "TST_004") == ["TST_004t"], "2 字白名单令牌「树人」可被提及")
        // childIds 字段并入 + 按费用排序（树人 1 费在前，神秘生物 5 费在后）
        expect(rel.derivedIDs(of: "TST_006") == ["TST_004t", "TST_007"], "childIds 与文本提及合并，按费用排序")
        expect(rel.derivedIDs(of: "TST_008") == ["TST_001t"])
        // 同名重印归并：TST_011 文本没点名任何令牌，但与 TST_001 同名 → 共享衍生牌
        expect(rel.derivedIDs(of: "TST_011") == ["TST_001t"], "同名重印卡共享衍生牌")
        // 生成来源：收藏卡优先、同名去重、令牌变体归并到代表卡
        let gens = rel.generatorIDs(of: "TST_001t")
        // TST_001 与 TST_011 同名（都是「动员测试」），反查来源时同名去重只保留一张
        expect(Set(gens) == Set(["TST_001", "TST_008"]), "反查生成来源（同名重印只保留一张）")
        expect(rel.generatorIDs(of: "TST_001t2") == gens, "同名令牌变体查出同一组来源")
        expect(rel.canonicalID(for: "TST_001t2") == "TST_001t")
        expect(gens.allSatisfy { id in rel.derivedIDs(of: id).contains("TST_001t") })
        expect(gens.count == 2, "同名重印只保留一张来源卡")
        expect(gens.allSatisfy { id in cards.first(where: { $0.id == id })?.collectible == true }, "收藏卡排在前面")
        expect(rel.generatorIDs(of: "TST_001t2") == gens, "同名令牌变体查出同一组来源")
        expect(rel.canonicalID(for: "TST_001t2") == "TST_001t")
        expect(gens.allSatisfy { id in rel.derivedIDs(of: id).contains("TST_001t") })
        // ID 令牌规则：TST_004t → TST_004（即使没有文本提及也会由 ID 规则命中）
        let relNoText = CardRelations(cards: decodeCards("""
        [
          {"id":"ZZZ_1","name":"母卡","cost":2,"type":"SPELL","text":"什么也不做。","set":"EXPAND","collectible":true},
          {"id":"ZZZ_1t","name":"小衍生","cost":1,"type":"MINION","attack":1,"health":1,"set":"EXPAND","collectible":false}
        ]
        """))
        expect(relNoText.derivedIDs(of: "ZZZ_1") == ["ZZZ_1t"], "ID 后缀 t 规则")

        // 人工覆盖：extra 补边、exclude 删边
        let overridden = CardRelations(cards: cards, override: CardRelationOverride(
            extra: ["TST_003": ["TST_004t"]],
            exclude: ["TST_008": ["TST_001t"]]
        ))
        expect(overridden.derivedIDs(of: "TST_003") == ["TST_004t"], "extra 可人工补充衍生牌")
        expect(overridden.derivedIDs(of: "TST_008").isEmpty, "exclude 可剔除自动推断")
        expect(overridden.derivedIDs(of: "TST_001") == ["TST_001t"], "其它关系不受影响")

        // CardDB：关系查询 / 运行时整体替换
        let db = CardDB(cards: cards)
        expect(db.derivedCards(of: "TST_004").map(\.id) == ["TST_004t"])
        expect(db.generatorCards(of: "TST_001t").map(\.id).count == 2)
        expect(db.info().source == .custom && db.info().relationCount == rel.edgeCount)
        expect(db.card(id: "TST_001")?.plainText == "召唤三个的银色新兵。", "plainText 去掉富文本标签与 {0} 占位符")
        expect(db.card(id: "TST_004")?.plainText == "战吼：召唤一个树人。")
        expect(CardText.typeName("MINION") == "随从" && CardText.typeName("SPELL") == "法术" && CardText.typeName("LOCATION") == "地标")
        expect(CardText.setName("CORE") == "核心系列" && CardText.setName("NOT_A_SET") == "NOT_A_SET")

        // 覆盖文件加载：cards + card_relations.json
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("stonedeck-carddb-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let cardsURL = dir.appendingPathComponent("cards_zhCN.json")
        try """
        [
          {"id":"OVR_1","name":"覆盖卡","cost":2,"type":"SPELL","text":"无关。","set":"EXPAND","collectible":true},
          {"id":"OVR_1t","name":"覆盖衍生","cost":1,"type":"MINION","attack":1,"health":1,"set":"EXPAND","collectible":false},
          {"id":"OVR_2","name":"另一张","cost":1,"type":"SPELL","text":"无关。","set":"EXPAND","collectible":true}
        ]
        """.write(to: cardsURL, atomically: true, encoding: .utf8)
        let relURL = dir.appendingPathComponent("card_relations.json")
        try """
        { "extra": { "OVR_2": ["OVR_1t"] } }
        """.write(to: relURL, atomically: true, encoding: .utf8)
        guard let loaded = CardDB.loadOverride(cardsURL: cardsURL, relationsURL: relURL) else {
            expect(false, "应能加载覆盖文件")
            return
        }
        expect(loaded.info().source == .downloaded && loaded.info().cardCount == 3)
        expect(loaded.info().relationOverrideApplied)
        expect(loaded.derivedCards(of: "OVR_1").map(\.id) == ["OVR_1t"], "覆盖库自动重建 ID 令牌关系")
        expect(loaded.derivedCards(of: "OVR_2").map(\.id) == ["OVR_1t"], "card_relations.json 的 extra 生效")
        db.replace(with: loaded)
        expect(db.count == 3 && db.card(id: "OVR_1")?.name == "覆盖卡" && db.card(id: "TST_001") == nil, "replace 后旧数据不再可见")
        expect(db.derivedCards(of: "OVR_2").map(\.id) == ["OVR_1t"])
    }

    /// 用随包的真实卡牌库验证衍生牌推断质量（新卡 / 复刻卡 / 噪声过滤 / 反查来源）
    static func realCardDBRelationsSanity() throws {
        let db = CardDB.shared
        guard db.count > 30_000 else {
            expect(false, "卡牌库未加载")
            return
        }
        let rel = db.relations
        print("CARD RELATIONS: edges=\(rel.edgeCount) parents=\(rel.derivedParentCount) tokensCanonical=\(rel.canonicalTokenID.count)")
        // 作战动员（CORE 复刻）→ 白银之手新兵
        expect(db.derivedCards(of: "CORE_GVG_061").contains { $0.name == "白银之手新兵" }, "作战动员应衍生白银之手新兵")
        expect(db.derivedCards(of: "GVG_061").contains { $0.name == "白银之手新兵" }, "原版作战动员同样衍生白银之手新兵")
        // 布洛克斯加 → 塞纳留斯之斧 + 传送门系列（ID 令牌规则）
        let brox = Set(db.derivedCards(of: "TIME_020").map(\.id))
        expect(brox.contains("TIME_020t1") && brox.contains("TIME_020t2") && brox.contains("TIME_020t5"), "ID 令牌规则应覆盖布洛克斯加的衍生牌")
        // 文本点名类复刻卡
        expect(db.derivedCards(of: "CORE_REV_842").contains { $0.name == "白银之手新兵" }, "晋升 → 白银之手新兵")
        // 反向：白银之手新兵生成来源包含作战动员，且同名令牌归并
        let parents = db.generatorCards(of: "CS2_101t")
        expect(parents.contains { $0.id == "CORE_GVG_061" || $0.id == "GVG_061" }, "白银之手新兵的反查来源应包含作战动员")
        expect(Set(db.generatorCards(of: "VAN_CS2_101t").map(\.id)) == Set(parents.map(\.id)), "令牌变体归并到代表卡")
        // CORE 复刻卡通过同名归并拿到原版的令牌：艾瑞达欺诈者 → 入侵的魔蝠（ID 令牌 TTN_843t1）
        expect(db.derivedCards(of: "CORE_TTN_843").contains { $0.name == "入侵的魔蝠" }, "CORE 复刻卡应共享原版的衍生令牌")
        // 新版本克苏恩：BE 系列提到「克苏恩」的牌应关联「克苏恩，帝国之眼」，不是旧版克苏恩令牌
        let oathRelated = Set(db.derivedCards(of: "BE_EVENT_106").map(\.id))
        expect(oathRelated.contains("BE_013"), "奥术封印应关联克苏恩，帝国之眼")
        expect(!oathRelated.contains("OG_279"), "奥术封印不应再关联早期克苏恩")
        let cthunSeedRelated = Set(db.derivedCards(of: "BE_014").map(\.id))
        expect(cthunSeedRelated.contains("BE_013"), "克苏恩的子嗣应关联克苏恩，帝国之眼")
        expect(!cthunSeedRelated.contains("OG_279"), "克苏恩的子嗣不应关联早期克苏恩")
        // 噪声过滤
        expect(db.derivedCards(of: "CORE_EX1_001").isEmpty, "圣光护卫者不该凭空多出衍生牌")
        for card in ["CORE_SW_066", "TLC_255"] {
            expect(db.derivedCards(of: card).isEmpty, "\(card) 不应有误报衍生牌")
        }
        // 注：「复活」(DRG_099t2) 是克罗斯·龙蹄的真实令牌（ID 规则 KNOWN 衍生），不在禁用名单里
        let forbidden: Set<String> = ["冲锋", "嘲讽", "圣盾", "风怒", "潜行", "冻结", "剧毒", "吸血", "亡语", "复生", "突袭", "传说", "升级", "黑暗"]
        var checked = 0
        for (parent, kids) in rel.derivedByParent {
            let names = kids.compactMap { db.card(id: $0)?.name }
            expect(Set(names).count == names.count, "衍生列表按同名去重")
            expect(names.allSatisfy { !forbidden.contains($0) }, "衍生列表不含关键词/噪声名")
            checked += 1
        }
        expect(checked == rel.derivedByParent.count && checked > 50 && rel.edgeCount > 500, "关系图规模合理")
        // 演示卡组里会出现的牌
        expect(db.derivedCards(of: "CORE_GVG_061").count == 1)
        expect(db.card(id: "CORE_YOP_001")?.mechanics?.contains("DISCOVER") == true)
        // 详情展示用的文本 / 类型
        expect(db.card(id: "TIME_020t2")?.plainText.isEmpty == false)
        expect(CardText.setDisplayName("TIME_TRAVEL") == "时光之旅")
        // Deckbuilder 卡池：职业/环境/搜索过滤，只返回该职业可用的可收藏构筑卡。
        let mageStandard = db.collectibleCards(heroClass: .mage, standardOnly: true)
        expect(!mageStandard.isEmpty && mageStandard.allSatisfy { $0.collectible == true })
        expect(mageStandard.allSatisfy { card in
            let names = card.classNames.map { $0.uppercased() }
            return names.isEmpty || names.contains("MAGE") || names.contains("NEUTRAL")
        })
        expect(Set(mageStandard.map(\.id)).count == mageStandard.count)
        expect(Set(mageStandard.map { CardDB.normalizeName($0.name) }).count == mageStandard.count)
        expect(db.collectibleCards(heroClass: .mage, standardOnly: true).map(\.id) == mageStandard.map(\.id))
        expect(db.collectibleCards(heroClass: .mage, standardOnly: true, query: "火球").contains { $0.name == "火球术" })
        expect(db.collectibleCards(heroClass: .mage, wildOnly: true).count >= mageStandard.count)
        print("CARD RELATIONS SAMPLE: TIME_020 → \(db.derivedCards(of: "TIME_020").map(\.name))")
        print("CARD RELATIONS SAMPLE: CORE_GVG_061 → \(db.derivedCards(of: "CORE_GVG_061").map(\.name)); parents( CS2_101t )=\(parents.count)")
    }

    // MARK: - Play mode / standard filter / learned decks

    static func playModeAndStandardFilter() throws {
        // 日志取值 → 模式
        expect(PlayMode.resolve(gameType: "GT_RANKED", formatType: "FT_STANDARD") == .standard)
        expect(PlayMode.resolve(gameType: "GT_RANKED", formatType: "FT_WILD") == .wild)
        expect(PlayMode.resolve(gameType: "GT_CASUAL", formatType: "FT_STANDARD") == .standard)
        expect(PlayMode.resolve(gameType: "GT_CASUAL", formatType: "FT_WILD") == .wild)
        expect(PlayMode.resolve(gameType: "GT_ARENA", formatType: nil) == .arena)
        expect(PlayMode.resolve(gameType: "GT_UNDERGROUND_ARENA", formatType: "FT_WILD") == .arena)
        expect(PlayMode.resolve(gameType: "GT_TAVERN_BRAWL", formatType: nil) == .tavernBrawl)
        expect(PlayMode.resolve(gameType: "GT_BATTLEGROUNDS", formatType: nil) == .battlegrounds)
        expect(PlayMode.resolve(gameType: "GT_VS_AI", formatType: nil) == .practice)
        expect(PlayMode.resolve(gameType: nil, formatType: "FT_WILD") == .wild)
        expect(PlayMode.resolve(gameType: nil, formatType: nil) == .unknown)
        expect(PlayMode.standard.displayName == "标准模式" && PlayMode.standard.shortName == "标准")
        expect(PlayMode.arena.shortName == "竞技场" && PlayMode.tavernBrawl.shortName == "乱斗")
        expect(PlayMode.standard.filtersDerivedByStandard && !PlayMode.wild.filtersDerivedByStandard && !PlayMode.arena.filtersDerivedByStandard)

        // 真实日志格式：DebugPrintGame 的 GameType / FormatType 行进解析器 → 快照模式
        let script = DemoScript.standard()
        let parser = PowerLogParser()
        parser.feed(script.steps[0].lines)
        parser.feed([
            "D 12:00:00.0000000 GameState.DebugPrintGame() - BuildNumber=258741",
            "D 12:00:00.0000000 GameState.DebugPrintGame() - GameType=GT_RANKED",
            "D 12:00:00.0000000 GameState.DebugPrintGame() - FormatType=FT_WILD",
        ])
        for step in script.steps.dropFirst() { parser.feed(step.lines) }
        guard let snap = parser.snapshot() else { fail("演示对局应能解析"); return }
        expect(snap.mode == .wild, "应识别为狂野模式，实际 \(snap.mode)")
        expect(!snap.gameCreatedToken.isEmpty, "对局应有稳定的 CREATE_GAME 时间戳标识")
        expect(parser.game.buildNumberRaw == "258741")
        // 初始牌库已揭示的牌（用于自动学习）：整局打完应揭示相当一部分，且全部来自卡组、份数不超
        let revealed = snap.localInitialDeckRevealed
        let deckCounts = script.deck.cardCounts
        expect(revealed.values.reduce(0, +) >= 15, "整局应揭示至少一半初始牌库，实际 \(revealed.values.reduce(0, +))")
        expect(revealed.values.reduce(0, +) <= 30)
        expect(revealed.allSatisfy { (deckCounts[$0.key] ?? 0) >= $0.value }, "揭示的初始牌必须属于卡组且不超过份数")
        expect(revealed.values.allSatisfy { $0 >= 1 })

        // 标准模式衍生牌筛选：同名令牌换用标准版；标准父卡的通用令牌保留；狂野父卡隐藏非标准衍生牌
        let cards = decodeCards("""
        [
          {"id":"P_CORE","name":"标准号召","cost":3,"type":"SPELL","text":"召唤一个圣光小精灵，再召唤一个通用新兵。","set":"CORE","collectible":true,"cardClass":"PALADIN"},
          {"id":"P_WILD","name":"狂野号令","cost":3,"type":"SPELL","text":"召唤一个圣光小精灵，再召唤一个狂野小精灵。","set":"EXPAND","collectible":true,"cardClass":"PALADIN"},
          {"id":"AAA_1t","name":"圣光小精灵","cost":1,"type":"MINION","attack":1,"health":1,"set":"EXPAND","collectible":false},
          {"id":"ZZZ_LONG_1t","name":"圣光小精灵","cost":1,"type":"MINION","attack":1,"health":1,"set":"CORE","collectible":false},
          {"id":"ZZZ_ONLY_WILD_t","name":"狂野小精灵","cost":2,"type":"MINION","attack":2,"health":2,"set":"EXPAND","collectible":false},
          {"id":"LEG_1t","name":"通用新兵","cost":1,"type":"MINION","attack":1,"health":1,"set":"LEGACY","collectible":false}
        ]
        """)
        let db = CardDB(cards: cards)
        let wildDerived = db.derivedCards(of: "P_CORE")
        expect(wildDerived.map(\.id) == ["AAA_1t", "LEG_1t"], "狂野模式显示全部衍生牌（默认用代表卡），实际 \(wildDerived.map(\.id))")
        let stdDerived = db.derivedCards(of: "P_CORE", standardOnly: true)
        expect(stdDerived.map(\.id) == ["ZZZ_LONG_1t", "LEG_1t"], "标准模式：同名令牌换用标准版本；标准父卡生成的通用 LEGACY 令牌保留，实际 \(stdDerived.map(\.id))")
        expect(db.hiddenDerivedCount(of: "P_CORE", standardOnly: true) == 0)
        let wildCardDerived = db.derivedCards(of: "P_WILD", standardOnly: true)
        expect(wildCardDerived.map(\.id) == ["ZZZ_LONG_1t"], "狂野父卡在标准模式下隐藏只有狂野版本的衍生牌（同名仍有标准版本的会换用），实际 \(wildCardDerived.map(\.id))")
        expect(db.hiddenDerivedCount(of: "P_WILD", standardOnly: true) == 1, "应统计出 1 张因标准筛选隐藏的衍生牌")
        expect(db.derivedCards(of: "P_WILD").map(\.id) == ["AAA_1t", "ZZZ_ONLY_WILD_t"])
        expect(db.hiddenDerivedCount(of: "P_CORE", standardOnly: false) == 0)
        // 生成来源也按模式筛选
        let allGens = db.generatorCards(of: "AAA_1t")
        expect(Set(allGens.map(\.id)) == Set(["P_CORE", "P_WILD"]))
        let stdGens = db.generatorCards(of: "ZZZ_LONG_1t", standardOnly: true)
        expect(stdGens.map(\.id) == ["P_CORE"], "标准模式下只保留标准合法的来源卡，实际 \(stdGens.map(\.id))")
        expect(db.generatorCards(of: "AAA_1t", standardOnly: true).map(\.id) == ["P_CORE"], "标准模式对令牌变体同样适用")
        expect(db.hiddenGeneratorCount(of: "AAA_1t", standardOnly: true) == 1)

        // 标准系列白名单：默认值 / 覆盖文件
        expect(StandardRotation.defaultSets.contains("CORE") && StandardRotation.defaultSets.contains("EMERALD_DREAM"))
        expect(!StandardRotation.defaultSets.contains("THE_BARRENS"), "贫瘠之地早已退环境")
        expect(StandardRotation.isStandard(set: "core", in: StandardRotation.defaultSets))
        expect(!StandardRotation.isStandard(set: nil, in: StandardRotation.defaultSets))
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("stonedeck-std-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try #"{"sets": ["CORE", "NEW_SET_2027"]}"#.write(to: tmp, atomically: true, encoding: .utf8)
        let custom = StandardRotation.loadSets(from: tmp)
        expect(custom == Set(["CORE", "NEW_SET_2027"]), "standard_sets.json 覆盖生效")
        try #"{"sets": []}"#.write(to: tmp, atomically: true, encoding: .utf8)
        expect(StandardRotation.loadSets(from: tmp) == StandardRotation.defaultSets, "空列表回退默认值")
        try "not json".write(to: tmp, atomically: true, encoding: .utf8)
        expect(StandardRotation.loadSets(from: tmp) == StandardRotation.defaultSets, "损坏文件回退默认值")
    }

    static func learnedDeckAndPartialCompletion() throws {
        // 1) 学习器：合并 / 新建 / 模式分组 / 匹配
        var learned: [LearnedDeck] = []
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let first = LearnedDeckLearner.observe(revealed: ["A": 2, "B": 1], heroClass: .priest, mode: .standard, into: &learned, now: t0)
        expect(learned.count == 1 && first?.totalKnown == 3 && first?.gamesSeen == 1)
        expect(first?.name == "牧师·自动学习" && first?.modeKey == "constructed")
        let merged = LearnedDeckLearner.observe(revealed: ["A": 1, "B": 2, "C": 1], heroClass: .priest, mode: .wild, into: &learned, now: t0.addingTimeInterval(60))
        expect(learned.count == 1, "同职业同为构筑模式（标准/狂野都归入构筑学习）应合并进同一副")
        expect(merged?.cards == ["A": 2, "B": 2, "C": 1], "同名卡份数取较大值，实际 \(merged?.cards ?? [:])")
        expect(merged?.gamesSeen == 2 && merged?.totalKnown == 5)
        // 完全不同的一套牌 + 同职业同模式 → 新建第二副，不硬拼
        let other = LearnedDeckLearner.observe(revealed: ["X": 2, "Y": 2, "Z": 2], heroClass: .priest, mode: .wild, into: &learned, now: t0.addingTimeInterval(120))
        expect(learned.count == 2 && other?.cards == ["X": 2, "Y": 2, "Z": 2])
        expect(other?.name == "牧师·自动学习2")
        // 竞技场单独分组
        let arena = LearnedDeckLearner.observe(revealed: ["X": 1, "Q": 1], heroClass: .priest, mode: .arena, into: &learned, now: t0.addingTimeInterval(180))
        expect(learned.count == 3 && arena?.modeKey == "arena" && arena?.name == "牧师·竞技场")
        // 学满 30 张后遇到不含的新牌不再合并
        var full = LearnedDeck(name: "满", heroClassRaw: "MAGE", modeKey: "constructed", cards: Dictionary(uniqueKeysWithValues: (0..<30).map { ("FULL_\($0)", 1) }))
        full.updatedAt = t0
        var pool: [LearnedDeck] = [full]
        let stranger = LearnedDeckLearner.observe(revealed: ["FULL_0": 1, "FULL_1": 1, "NEWCARD": 2], heroClass: .mage, mode: .standard, into: &pool, now: t0)
        expect(pool.count == 2, "学满的卡组不会被拼进别的牌（新建）")
        expect(stranger?.cards["NEWCARD"] == 2 && stranger?.totalKnown == 4)
        // 空观察 / 超 30 不处理
        var emptyPool: [LearnedDeck] = []
        expect(LearnedDeckLearner.observe(revealed: [:], heroClass: .mage, mode: .standard, into: &emptyPool) == nil && emptyPool.isEmpty)
        expect(LearnedDeckLearner.observe(revealed: ["A": 31], heroClass: .mage, mode: .standard, into: &emptyPool) == nil)
        let learnedDeck = LearnedDeck(id: UUID(), name: "测试学习", heroClassRaw: "PRIEST", modeKey: "constructed", cards: ["A": 2, "B": 1, "C": 1], gamesSeen: 2)
        // 匹配：子集且份数足够才算；缺牌 / 份数不足 / 不同模式都不匹配
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 2], heroClass: .priest, mode: .standard, in: [learnedDeck])?.id == learnedDeck.id)
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 2, "C": 1], heroClass: .priest, mode: .wild, in: [learnedDeck])?.id == learnedDeck.id)
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 3], heroClass: .priest, mode: .standard, in: [learnedDeck]) == nil, "份数超过已学数量的牌说明不是这副")
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 1, "Z": 1], heroClass: .priest, mode: .standard, in: [learnedDeck]) == nil, "出现未学到的牌说明不是这副")
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 1], heroClass: .priest, mode: .arena, in: [learnedDeck]) == nil, "模式分组不同不匹配")
        expect(LearnedDeckLearner.bestMatch(revealedInGame: [:], heroClass: .priest, mode: .standard, in: [learnedDeck]) == nil, "没有证据不凭空猜")
        expect(LearnedDeckLearner.bestMatch(revealedInGame: ["A": 1], heroClass: .mage, mode: .standard, in: [learnedDeck]) == nil, "职业不同不匹配")
        let asDeck = learnedDeck.asDeck()
        expect(asDeck.totalCards == 4 && asDeck.name == "测试学习" && asDeck.heroClass == .priest)

        // 2) 部分卡组补全：未学满的卡组只填已知的那些牌，剩余卡位保持未知
        let script = DemoScript.standard()
        let db = CardDB.shared
        // 用演示卡组前 4 种牌（共 7 张：提里奥 1、护盾机器人 2、银色侍从 2、叫嚣的中士 2）当作「学会的部分卡组」
        var partialCards: [DeckCardEntry] = []
        for card in ["CORE_EX1_383", "GVG_058", "CORE_EX1_008", "CORE_CS2_188"] {
            let count = script.deck.cardCounts[card] ?? 0
            expect(count > 0, "\(card) 应在演示卡组里")
            partialCards.append(DeckCardEntry(cardID: card, count: count))
        }
        let partial = Deck(name: "部分学习", heroClass: .paladin, cards: partialCards)
        expect(partial.totalCards < 30 && partial.totalCards >= 6)

        // 构造与 deckCompletionFillsHiddenDeckCards 相同的最小日志：30 张隐藏牌库 + 揭示 3 张起手 + 抽 1 张
        let parser = PowerLogParser()
        func line(_ payload: String) -> String { "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)" }
        var lines: [String] = [line("CREATE_GAME"), line("    GameEntity EntityID=1")]
        for t in ["tag=TURN value=1", "tag=STEP value=BEGIN_MULLIGAN", "tag=STATE value=RUNNING", "tag=CARDTYPE value=GAME", "tag=ZONE value=PLAY", "tag=ENTITY_ID value=1"] {
            lines.append(line("        \(t)"))
        }
        lines.append(line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=2]"))
        for t in ["tag=PLAYER_ID value=1", "tag=FIRST_PLAYER value=1", "tag=ZONE value=PLAY", "tag=CONTROLLER value=1", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=2"] {
            lines.append(line("        \(t)"))
        }
        lines.append(line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]"))
        for t in ["tag=PLAYER_ID value=2", "tag=FIRST_PLAYER value=0", "tag=ZONE value=PLAY", "tag=CONTROLLER value=2", "tag=CARDTYPE value=PLAYER", "tag=ENTITY_ID value=3"] {
            lines.append(line("        \(t)"))
        }
        // 本地 30 张隐藏牌库（第一张就是 CORE_EX1_008 银色侍从）
        var localDeck: [String] = []
        for entry in DemoScript.localDeckList { for _ in 0..<entry.1 { localDeck.append(entry.0) } }
        for (i, _) in localDeck.enumerated() {
            let eid = 4 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=1"))
        }
        for i in 0..<30 {
            let eid = 34 + i
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID="))
            lines.append(line("    tag=ZONE value=DECK"))
            lines.append(line("    tag=CONTROLLER value=2"))
        }
        for (eid, card, type, ctrl, hp) in [(64, "HERO_04", "HERO", 1, 30), (65, "HERO_04bp", "HERO_POWER", 1, 0), (66, "HERO_08", "HERO", 2, 30), (67, "HERO_08bp", "HERO_POWER", 2, 0)] {
            lines.append(line("FULL_ENTITY - Creating ID=\(eid) CardID=\(card)"))
            lines.append(line("    tag=ZONE value=PLAY"))
            lines.append(line("    tag=CONTROLLER value=\(ctrl)"))
            lines.append(line("    tag=CARDTYPE value=\(type)"))
            if hp > 0 { lines.append(line("    tag=HEALTH value=\(hp)")) }
        }
        lines.append(line("TAG_CHANGE Entity=GameEntity tag=STEP value=BEGIN_MULLIGAN"))
        parser.feed(lines)
        func entityID(of cardID: String) -> Int {
            guard let idx = localDeck.firstIndex(of: cardID) else { return -1 }
            return 4 + idx
        }
        // 起手 3 张：都在部分卡组里（银色侍从、护盾机器人、叫嚣的中士）
        let handIDs = ["CORE_EX1_008", "GVG_058", "CORE_CS2_188"]
        for (pos, cid) in handIDs.enumerated() {
            let eid = entityID(of: cid)
            let name = db.displayName(for: cid)
            parser.feed([
                line("FULL_ENTITY - Updating [entityName=\(name) id=\(eid) zone=HAND zonePos=\(pos + 1) cardId=\(cid) player=1] CardID=\(cid)"),
                line("    tag=ZONE value=HAND"),
                line("    tag=ZONE_POSITION value=\(pos + 1)"),
            ])
        }
        guard let raw = parser.snapshot() else { fail("合成日志快照为空"); return }
        expect(raw.unknownDeckCount == 27, "3 张起手后 27 个未知卡位，实际 \(raw.unknownDeckCount)")
        expect(raw.localInitialDeckRevealed == ["CORE_EX1_008": 1, "GVG_058": 1, "CORE_CS2_188": 1], "揭示的初始牌：\(raw.localInitialDeckRevealed)")
        // 部分补全：部分卡组共 7 张，起手已见其中 3 张（各 1 份）
        // 剩余应补：银色侍从 1 + 叫嚣的中士 1 + 护盾机器人 1 + 提里奥 1 = 4 张 → 未知 27-4=23
        let expectedRemain = partial.totalCards - 3
        let filled = raw.completingUnknownDeck(with: partial)
        expect(filled.remainingCount == expectedRemain, "部分学习卡组只补已知的牌：期望 \(expectedRemain) 张，实际 \(filled.remainingCount)")
        expect(filled.unknownDeckCount == raw.unknownDeckCount - expectedRemain, "剩余卡位继续未知：期望 \(raw.unknownDeckCount - expectedRemain)，实际 \(filled.unknownDeckCount)")
        let titanName = db.displayName(for: "CORE_EX1_383")
        expect(filled.remainingDeck.first(where: { $0.name == titanName })?.count == 1, "补全应包含提里奥·弗丁")
        let squireName = db.displayName(for: "CORE_EX1_008")
        expect(filled.remainingDeck.first(where: { $0.name == squireName })?.count == 1, "起手已拿 1 张银色侍从，牌库只补 1 张")
        expect(filled.remainingDeck.first(where: { $0.name == db.displayName(for: "GVG_058") })?.count == 1, "护盾机器人起手 1 张，牌库补 1 张")
        expect(!filled.remainingDeck.contains(where: { $0.name == db.displayName(for: "CORE_CS2_029") }), "没学到的牌（火球术）不凭空补")
        // 补全幂等：对已补全的快照再次补全不会重复增加
        let twice = filled.completingUnknownDeck(with: partial)
        expect(twice.unknownDeckCount == filled.unknownDeckCount, "补全幂等：不会重复增加")
        // 已导入完整卡组仍然填满全部未知卡位
        let fullFilled = raw.completingUnknownDeck(with: script.deck)
        expect(fullFilled.unknownDeckCount == 0 && fullFilled.remainingCount == 27)
    }
}

// MARK: - Real log smoke test support

extension CoreChecks {

    // MARK: - P0 局内追踪细节

    /// 对手卡组原型推测：内置原型表可加载；打分、证据阈值、领先分差与模式限制。
    static func opponentArchetypeGuess() {
        let bundled = OpponentArchetypeStore.shared
        expect(!bundled.isEmpty, "应能加载内置原型表 archetypes_zhCN.json")
        expect(bundled.contains { $0.format == "standard" && $0.heroClass == .mage })
        expect(bundled.allSatisfy { $0.totalCards == 30 || $0.totalCards == 40 })

        func map(_ list: [(String, Int)]) -> [String: Int] {
            var m: [String: Int] = [:]
            for (id, count) in list { m[id, default: 0] += count }
            return m
        }
        let a = OpponentArchetype(id: "test:a", archetypeId: "a", name: "测试法师A", heroClassCode: "MAGE", format: "standard", cards: map(DemoScript.opponentDeckList))
        let b = OpponentArchetype(id: "test:b", archetypeId: "b", name: "测试法师B", heroClassCode: "MAGE", format: "standard", cards: map(DemoScript.localDeckList))
        let played = DemoScript.opponentDeckList.flatMap { Array(repeating: $0.0, count: $0.1) }
        let db = CardDB.shared

        let guess = OpponentDeckDetector.detect(playedCardIDs: played, heroClass: .mage, mode: .standard, archetypes: [a, b], cardDB: db)
        expect(guess?.name == "测试法师A")
        expect((guess?.evidenceCount ?? 0) >= 4)
        expect((guess?.confidence ?? 0) > 0.9)
        expect((guess?.excessCount ?? 1) == 0)
        expect(guess?.matchedCardIDs.count == guess?.matchedCount, "证据列表数量应与吻合数一致")
        expect(guess?.excessCardIDs.isEmpty == true)

        // 证据不足（< 4 张）不猜
        expect(OpponentDeckDetector.detect(playedCardIDs: Array(played.prefix(2)), heroClass: .mage, mode: .standard, archetypes: [a, b], cardDB: db) == nil)
        // 竞技场 / 乱斗等模式不猜
        expect(OpponentDeckDetector.detect(playedCardIDs: played, heroClass: .mage, mode: .arena, archetypes: [a, b], cardDB: db) == nil)
        // 职业不符不猜
        expect(OpponentDeckDetector.detect(playedCardIDs: played, heroClass: .warrior, mode: .standard, archetypes: [a, b], cardDB: db) == nil)
        // 同名原型并列最佳时仍可猜（不按分差淘汰）
        let a2 = OpponentArchetype(id: "test:a2", archetypeId: "a2", name: "测试法师A", heroClassCode: "MAGE", format: "standard", cards: map(DemoScript.opponentDeckList))
        expect(OpponentDeckDetector.detect(playedCardIDs: played, heroClass: .mage, mode: .standard, archetypes: [a, a2], cardDB: db)?.name == "测试法师A")
        // 幸运币 / 衍生物（不可收藏）不计入证据
        let coinsOnly = Array(repeating: "GAME_005", count: 10)
        expect(OpponentDeckDetector.detect(playedCardIDs: coinsOnly, heroClass: .mage, mode: .standard, archetypes: [a, b], cardDB: db) == nil)

        // 下载更新资源优先级低于用户覆盖、高于内置
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("stonedeck-arch-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let downloaded = #"{"version":99,"archetypes":[{"id":"test:downloaded","archetypeId":"downloaded","name":"下载测试原型","heroClass":"MAGE","format":"standard","cards":{"CORE_CS2_029":30}}]}"#
        try? downloaded.data(using: .utf8)!.write(to: tmp)
        let fromDownloaded = OpponentArchetypeStore.loadBest(
            overrideURL: tmp.appendingPathExtension("missing"),
            downloadedURL: tmp,
            bundledURL: nil
        )
        expect(fromDownloaded.first?.name == "下载测试原型")
    }

    /// D2：段位分段胜率（手动段位）：分段口径、平局分母、未记段位不混入、旧记录兼容。
    /// 段位卡片：职业一行 + 该职业段位胜率 + 职业内各卡组胜率。
    static func rankClassBreakdown() throws {
        func rec(_ deck: String, _ key: String?, _ cls: HeroClass, _ result: MatchResult, _ rank: RankBracket?) -> MatchRecord {
            MatchRecord(date: Date(), deckName: deck, heroClassRaw: cls.rawValue, opponentClassRaw: "MAGE", resultRaw: result.rawValue, turns: 8, modeRaw: PlayMode.standard.rawValue, deckKey: key, rankBracketRaw: rank?.rawValue)
        }
        let records = [
            rec("报告骑 A", "p1", .paladin, .win, .diamond5ToLegend),
            rec("报告骑 A", "p1", .paladin, .loss, .diamond5ToLegend),
            rec("报告骑 B", "p2", .paladin, .win, .legendTop500),
            rec("报告骑 B", "p2", .paladin, .win, .diamond5ToLegend),
            rec("报告骑旧", nil, .paladin, .loss, .diamond5ToLegend),
            rec("控制牧", "pr1", .priest, .win, .belowDiamond5),
            rec("控制牧", "pr1", .priest, .win, .belowDiamond5),
            rec("控制牧", "pr1", .priest, .win, .belowDiamond5),
            rec("报告骑 A", "p1", .paladin, .unknown, .diamond5ToLegend), // 结果未知忽略
            rec("无职业", "n1", .neutral, .win, .belowDiamond5),          // 中立职业不参与
        ]

        let classes = RankBracketStatsBuilder.classBreakdown(records: records)
        expect(classes.map(\.heroClass) == [.paladin, .priest], "职业按场次从多到少，且排除中立")
        expect(classes.first?.wins == 3 && classes.first?.losses == 2, "圣骑士应为 3 胜 2 负")
        expect(classes.last?.games == 3 && classes.last?.winRateText == "100.0%")

        // 只看某职业的段位
        let paladin = RankBracketStatsBuilder.buildForClass(records: records, localClass: .paladin)
        expect(paladin.brackets.first { $0.bracket == .diamond5ToLegend }?.wins == 2 && paladin.brackets.first { $0.bracket == .diamond5ToLegend }?.losses == 2)
        expect(paladin.brackets.first { $0.bracket == .legendTop500 }?.wins == 1)
        expect(paladin.brackets.first { $0.bracket == .belowDiamond5 }?.games == 0, "牧师与中立记录不应进入圣骑士段位")
        expect(paladin.unrankedGames == 0)

        // 职业内卡组胜率（旧记录无 key 按名归并；最高段位取最高）
        let decks = RankBracketStatsBuilder.deckBreakdown(records: records, localClass: .paladin)
        expect(decks.count == 3, "圣骑士下应有 2 副有 key 的卡组 + 1 副旧记录")
        let a = decks.first { $0.deckKey == "p1" }
        expect(a?.wins == 1 && a?.losses == 1, "报告骑 A 应为 1 胜 1 负")
        expect(a?.bestRank == .diamond5ToLegend)
        let b = decks.first { $0.deckKey == "p2" }
        expect(b?.wins == 2 && b?.losses == 0)
        expect(b?.bestRank == .legendTop500, "最高段位取传说前 500")
        let legacy = decks.first { $0.deckKey == nil }
        expect(legacy?.deckName == "报告骑旧" && legacy?.losses == 1)
        let allDecks = RankBracketStatsBuilder.deckBreakdown(records: records)
        expect(allDecks.contains { $0.deckKey == "pr1" }, "不传职业时列出全部职业卡组")
        expect(allDecks.count == 4 && !allDecks.contains { $0.deckName == "无职业" }, "中立职业不进入卡组列表")

        // 按段位过滤职业与卡组（记录胜率卡片：选定段位后看职业卡组胜率）
        let d5Classes = RankBracketStatsBuilder.classBreakdown(records: records, rankBracket: .diamond5ToLegend)
        expect(d5Classes.count == 1 && d5Classes.first?.heroClass == .paladin, "钻五到传说段位只有圣骑士有对局")
        expect(d5Classes.first?.wins == 2 && d5Classes.first?.losses == 2, "钻五到传说：圣骑士 2 胜 2 负")
        let d5Decks = RankBracketStatsBuilder.deckBreakdown(records: records, localClass: .paladin, rankBracket: .diamond5ToLegend)
        expect(d5Decks.count == 3, "钻五到传说段位下圣骑士有 3 个卡组条目（含旧记录）")
        let d5A = d5Decks.first { $0.deckKey == "p1" }
        expect(d5A?.wins == 1 && d5A?.losses == 1, "报告骑 A 在钻五到传说：1 胜 1 负")
        let d5B = d5Decks.first { $0.deckKey == "p2" }
        expect(d5B?.wins == 1 && d5B?.losses == 0, "报告骑 B 在钻五到传说只算该段位的 1 胜 0 负")
        let topDecks = RankBracketStatsBuilder.deckBreakdown(records: records, localClass: .paladin, rankBracket: .legendTop500)
        expect(topDecks.count == 1 && topDecks.first?.deckKey == "p2", "传说前 500 只有报告骑 B")
        expect(RankBracketStatsBuilder.deckBreakdown(records: records, localClass: .priest, rankBracket: .diamond5ToLegend).isEmpty, "牧师在钻五到传说没有对局")

        // 职业 + 单卡组组合筛选段位
        let onlyB = RankBracketStatsBuilder.buildForClass(records: records, localClass: .paladin, deckName: "报告骑 B", deckKeys: ["p2"], legacyNames: ["报告骑 B"])
        expect(onlyB.brackets.first { $0.bracket == .diamond5ToLegend }?.wins == 1)
        expect(onlyB.brackets.first { $0.bracket == .diamond5ToLegend }?.losses == 0)
        expect(onlyB.brackets.first { $0.bracket == .legendTop500 }?.wins == 1)
    }

    /// D3：卡组版本合并（不改历史、按 key 集合汇总、旧记录按名兜底、组不冲突、持久化）。
    static func deckVariantGroups() throws {
        let a = DeckVariantMember(key: "deck-a", name: "报告骑v1")
        let b = DeckVariantMember(key: "deck-b", name: "报告骑v2")
        let c = DeckVariantMember(key: "deck-c", name: "另一套牌")

        // 合并 A+B
        let m1 = DeckVariantGroups.merge(members: [a, b], groupName: "报告骑", into: [])
        expect(m1.groups.count == 1 && m1.group?.members.count == 2, "合并后应有 1 个 2 成员版本组")
        expect(m1.groups[0].name == "报告骑")
        let resA = DeckVariantResolver.resolution(forKey: "deck-a", name: "报告骑v1", groups: m1.groups)
        expect(resA.keys == ["deck-a", "deck-b"], "版本组内任意成员应解析到全部成员")
        expect(resA.legacyNames == ["报告骑v1", "报告骑v2"], "旧记录按名称兜底时应包含所有成员名")
        expect(resA.group?.id == m1.group?.id)
        let resC = DeckVariantResolver.resolution(forKey: "deck-c", name: "另一套牌", groups: m1.groups)
        expect(resC.keys == ["deck-c"] && resC.group == nil, "未分组卡组只统计自己")

        // 合并后统计 = 成员合计（含旧记录按名称兜底）
        let entries: [DeckWinStats.Entry] = [
            .init(deckName: "报告骑v1", opponentClass: .mage, result: .win, date: Date(timeIntervalSince1970: 1), deckKey: "deck-a"),
            .init(deckName: "报告骑v2", opponentClass: .mage, result: .loss, date: Date(timeIntervalSince1970: 2), deckKey: "deck-b"),
            .init(deckName: "另一套牌", opponentClass: .mage, result: .win, date: Date(timeIntervalSince1970: 3), deckKey: "deck-c"),
            .init(deckName: "报告骑v1", opponentClass: .rogue, result: .win, date: Date(timeIntervalSince1970: 4), deckKey: nil),
        ]
        let merged = DeckWinStats.summarize(entries: entries, deckName: "报告骑v1", deckKeys: resA.keys, legacyNames: resA.legacyNames)
        expect(merged.wins == 2 && merged.losses == 1, "合并统计应为 2 胜 1 负（A 胜 + B 负 + 旧记录胜）")
        expect(merged.games == 3)
        let solo = DeckWinStats.summarize(entries: entries, deckName: "报告骑v1", deckKey: "deck-a")
        expect(solo.wins == 2 && solo.losses == 0, "未合并时只算 A 自己与旧记录（2 胜 0 负）")
        expect(!merged.matchups.contains { $0.heroClass == .rogue } == false, "合并后应包含旧记录的对阵职业")

        // 段位统计同样支持合并
        func rec(_ key: String?, _ name: String, _ result: MatchResult, _ bracket: RankBracket) -> MatchRecord {
            MatchRecord(date: Date(), deckName: name, heroClassRaw: "PALADIN", opponentClassRaw: "MAGE", resultRaw: result.rawValue, turns: 9, modeRaw: PlayMode.standard.rawValue, deckKey: key, rankBracketRaw: bracket.rawValue)
        }
        let recs = [
            rec("deck-a", "报告骑v1", .win, .diamond5ToLegend),
            rec("deck-b", "报告骑v2", .loss, .diamond5ToLegend),
            rec("deck-c", "另一套牌", .win, .diamond5ToLegend),
            rec(nil, "报告骑v2", .win, .legendTop500),
        ]
        let mergedRank = RankBracketStatsBuilder.build(records: recs, deckName: "报告骑v1", deckKeys: resA.keys, legacyNames: resA.legacyNames)
        expect(mergedRank.brackets.first { $0.bracket == .diamond5ToLegend }?.wins == 1 && mergedRank.brackets.first { $0.bracket == .diamond5ToLegend }?.losses == 1)
        expect(mergedRank.brackets.first { $0.bracket == .legendTop500 }?.wins == 1, "旧记录按版本组内成员名兜底")
        let soloRank = RankBracketStatsBuilder.build(records: recs, deckName: "报告骑v1", deckKey: "deck-a")
        expect(soloRank.brackets.first { $0.bracket == .legendTop500 }?.wins == 0, "未合并时不包含 B 版本名下的旧记录")

        // 同一 key 不能同时属于两个组：把 B+C 合并后旧组（A+B）自动解散
        let m2 = DeckVariantGroups.merge(members: [b, c], groupName: "骑兵", into: m1.groups)
        expect(m2.groups.count == 1, "被移走成员的旧组只剩 1 个版本应自动解散")
        expect(Set(m2.groups[0].keys) == ["deck-b", "deck-c"])
        let allKeys = m2.groups.flatMap(\.keys)
        expect(allKeys.count == Set(allKeys).count, "同一 deckKey 不能同时属于多个组")
        expect(DeckVariantResolver.resolution(forKey: "deck-a", name: "报告骑v1", groups: m2.groups).group == nil)

        // 重命名
        let renamed = DeckVariantGroups.rename(groupID: m2.groups[0].id, to: "报告骑·改", in: m2.groups)
        expect(renamed.first?.name == "报告骑·改")
        expect(DeckVariantGroups.rename(groupID: m2.groups[0].id, to: "   ", in: m2.groups).first?.name == "骑兵", "空名不覆盖原组名")

        // 移除单个版本（3 成员组移走 1 个剩 2 个；再移 1 个自动解散）
        let m3 = DeckVariantGroups.merge(members: [a, b, c], groupName: "三版本", into: [])
        let afterRemove = DeckVariantGroups.remove(key: "deck-c", from: m3.groups)
        expect(afterRemove.count == 1 && Set(afterRemove[0].keys) == ["deck-a", "deck-b"], "3 成员组移走 1 个应剩 2 个")
        let dissolved = DeckVariantGroups.remove(key: "deck-b", from: afterRemove)
        expect(dissolved.isEmpty, "剩 1 个版本时组自动解散")

        // 拆分整个组
        expect(DeckVariantGroups.split(groupID: m2.groups[0].id, from: m2.groups).isEmpty)

        // 单成员合并不成立
        let single = DeckVariantGroups.merge(members: [a], groupName: "x", into: [])
        expect(single.group == nil && single.groups.isEmpty, "少于 2 个版本不能成组")
        // 重复 key 去重
        let dup = DeckVariantGroups.merge(members: [a, a, b], groupName: "", into: [])
        expect(dup.group?.members.count == 2 && dup.group?.name == "报告骑v1", "重复 key 去重，空组名用首个成员名")

        // 持久化读入 sanitize：跨组重复 key 只保留先出现的，单成员组丢弃
        let g1 = DeckVariantGroup(name: "G1", members: [a, b])
        let g2 = DeckVariantGroup(name: "G2", members: [b, c])
        let g3 = DeckVariantGroup(name: "", members: [c])
        let clean = DeckVariantGroupStore.sanitize([g1, g2, g3])
        expect(clean.count == 1 && clean[0].keys == ["deck-a", "deck-b"], "重复 key 归先出现的组，不足 2 成员丢弃")

        // 文件往返
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ember-variant-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try DeckVariantGroupStore.save(m1.groups, to: tmp)
        let loaded = DeckVariantGroupStore.load(from: tmp)
        expect(loaded.count == 1 && loaded[0].name == "报告骑" && Set(loaded[0].keys) == ["deck-a", "deck-b"], "版本组保存/读取往返一致")
        expect(DeckVariantGroupStore.load(from: tmp.appendingPathExtension("missing")).isEmpty, "文件不存在时返回空")
    }

    static func rankBracketStats() throws {
        expect(RankBracket.ordered.count == 6)
        expect(RankBracket.ordered.map(\.title) == [
            "钻五以下", "钻五到传说", "传说 10000 开外", "传说 10000–5000", "传说 5000–500", "传说 500 以内",
        ])
        expect(RankBracket.legendTop500.isLegend)
        expect(!RankBracket.diamond5ToLegend.isLegend)
        // 只有天梯对局记段位；竞技场 / 乱斗 / 休闲 / 好友 / 练习不记
        expect(RankBracket.isRankedLadder(gameTypeRaw: "GT_RANKED", mode: .standard), "GT_RANKED 标准应记段位")
        expect(RankBracket.isRankedLadder(gameTypeRaw: "GT_RANKED", mode: .wild), "GT_RANKED 狂野应记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_CASUAL", mode: .standard), "GT_CASUAL 休闲不记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_ARENA", mode: .arena), "竞技场不记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_UNDERGROUND_ARENA", mode: .arena), "地下竞技场不记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_TAVERN_BRAWL", mode: .tavernBrawl), "乱斗不记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_FRIENDLY", mode: .friendly), "好友对战不记段位")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: "GT_VS_AI", mode: .practice), "练习不记段位")
        expect(RankBracket.isRankedLadder(gameTypeRaw: nil, mode: .standard), "读不到 GameType 时标准按天梯兜底")
        expect(RankBracket.isRankedLadder(gameTypeRaw: "", mode: .wild), "读不到 GameType 时狂野按天梯兜底")
        expect(!RankBracket.isRankedLadder(gameTypeRaw: nil, mode: .arena), "读不到 GameType 且是竞技场不记")
        expect(RankBracket.belowDiamond5.tinyTitle == "钻5↓" && RankBracket.legendTop500.tinyTitle == "500内")

        func rec(_ deck: String, _ key: String?, _ result: MatchResult, _ rank: RankBracket?) -> MatchRecord {
            MatchRecord(
                date: Date(),
                deckName: deck,
                heroClassRaw: "PALADIN",
                opponentClassRaw: "MAGE",
                resultRaw: result.rawValue,
                turns: 10,
                modeRaw: PlayMode.standard.rawValue,
                deckKey: key,
                rankBracketRaw: rank?.rawValue
            )
        }
        let records: [MatchRecord] = [
            rec("报告骑", "deck-a", .win, .belowDiamond5),
            rec("报告骑", "deck-a", .loss, .belowDiamond5),
            rec("报告骑", "deck-a", .win, .diamond5ToLegend),
            rec("报告骑", "deck-a", .tie, .diamond5ToLegend),   // 平局计入场次，不进胜率分母
            rec("报告骑", "deck-a", .win, .legendTop500),
            rec("报告骑", "deck-a", .loss, .legendTop500),
            rec("报告骑", "deck-a", .loss, .legendTop500),
            rec("报告骑", "deck-a", .win, nil),                 // 未记段位
            rec("报告骑", "deck-a", .loss, nil),
            rec("报告骑", "deck-a", .unknown, .legend5000To500), // 结果未知：完全忽略
            rec("另一套牌", "deck-b", .win, .diamond5ToLegend),
            rec("报告骑", nil, .win, .diamond5ToLegend),           // 旧记录没有 deckKey：按名字兜底
        ]

        let summary = RankBracketStatsBuilder.build(records: records)
        guard summary.brackets.count == 6 else { fail("应固定返回 6 个段位"); return }
        let below = summary.brackets.first { $0.bracket == .belowDiamond5 }
        expect(below?.wins == 1 && below?.losses == 1, "钻五以下应为 1 胜 1 负")
        expect(below?.winRate != nil && abs((below?.winRate ?? 0) - 0.5) < 0.0001)
        let d5 = summary.brackets.first { $0.bracket == .diamond5ToLegend }
        expect(d5?.wins == 3 && d5?.losses == 0 && d5?.ties == 1, "钻五到传说应为 3 胜 0 负 1 平（含另一套牌与旧记录）")
        expect(d5?.games == 4 && d5?.decisiveGames == 3)
        expect(abs((d5?.winRate ?? 0) - 1.0) < 0.0001, "胜率只按分出胜负的场次计算")
        expect(d5?.winRateText == "100.0%")
        let top500 = summary.brackets.first { $0.bracket == .legendTop500 }
        expect(top500?.wins == 1 && top500?.losses == 2)
        expect(abs((top500?.winRate ?? 0) - (1.0 / 3.0)) < 0.0001)
        let empty = summary.brackets.first { $0.bracket == .legend5000To500 }
        expect(empty?.games == 0, "结果未知的记录不应计入任何段位")
        expect(empty?.winRate == nil && empty?.winRateText == "—")
        // 未记段位不混入任何分段
        expect(summary.unrankedWins == 1 && summary.unrankedLosses == 1)
        expect(summary.unrankedDecided == 2)
        expect(summary.brackets.reduce(0) { $0 + $1.games } == 9, "6 个段位合计应为 9 场（不含 2 场未记段位与 1 场未知）")

        // 按卡组过滤（deckKey 优先；旧记录无 deckKey 时按名字兜底）
        let deckA = RankBracketStatsBuilder.build(records: records, deckName: "报告骑", deckKey: "deck-a")
        expect(deckA.brackets.first { $0.bracket == .diamond5ToLegend }?.wins == 2, "deckKey 优先；旧记录无 key 时按名字兜底")
        expect(deckA.brackets.first { $0.bracket == .legendTop500 }?.wins == 1)
        expect(deckA.unrankedWins == 1 && deckA.unrankedLosses == 1)
        let byName = RankBracketStatsBuilder.build(records: records, deckName: "报告骑")
        expect(byName.brackets.first { $0.bracket == .diamond5ToLegend }?.wins == 2, "未给 deckKey 时按卡组名过滤")
        expect(byName.brackets.first { $0.bracket == .diamond5ToLegend }?.games == 3, "按名字过滤应排除另一套牌")

        // MatchRecord 兼容：旧 JSON（无 rankBracketRaw）→ nil；新 JSON 往返保留段位
        let oldJSON = #"{"id":"11111111-1111-1111-1111-111111111111","date":0,"deckName":"旧卡组","heroClassRaw":"PALADIN","opponentClassRaw":"MAGE","resultRaw":"win","turns":10}"#
        let decoder = JSONDecoder()
        let old = try decoder.decode(MatchRecord.self, from: Data(oldJSON.utf8))
        expect(old.rankBracket == nil, "旧记录没有段位字段时应为 nil")
        expect(old.rankBracketRaw == nil)
        let encoder = JSONEncoder()
        let encoded = try encoder.encode(rec("新卡组", "k", .win, .legend10000To5000))
        let decoded = try decoder.decode(MatchRecord.self, from: encoded)
        expect(decoded.rankBracket == .legend10000To5000, "段位字段应能往返保存")
        // 未知段位值不崩溃、按未记段位处理
        var bad = rec("新卡组", "k", .win, nil)
        bad.rankBracketRaw = "some_future_bracket"
        expect(bad.rankBracket == nil)
        let badSummary = RankBracketStatsBuilder.build(records: [bad])
        expect(badSummary.unrankedWins == 1 && !badSummary.hasRankedGames)
    }

    /// A13：对手牌表手动导入：牌表解析、剩余扣除、职业门槛、本地持久化。
    static func opponentDeckPlanImport() throws {
        let db = CardDB.shared

        // 牌表解析复用卡组导入：用演示对手牌表的中文名构造文本
        var deckLines: [String] = []
        for (cid, count) in DemoScript.opponentDeckList {
            deckLines.append("\(count)x \(db.displayName(for: cid))")
        }
        let outcome = try DecklistImporter.importDeck(from: deckLines.joined(separator: "\n"), fallbackName: "对手测试牌表")
        let parsed = OpponentDeckPlan.make(from: outcome)
        expect(parsed.name == "对手测试牌表")
        expect(parsed.totalCards == DemoScript.opponentDeckList.reduce(0) { $0 + $1.1 }, "解析后的总张数应与原牌表一致，实际 \(parsed.totalCards)")
        expect(parsed.heroClass == .mage, "纯法师牌文本导入时按职业牌推断为法师，实际 \(String(describing: parsed.heroClass))")
        expect(outcome.unknown.isEmpty)

        func map(_ list: [(String, Int)]) -> [String: Int] {
            var m: [String: Int] = [:]
            for (id, count) in list { m[id, default: 0] += count }
            return m
        }
        let plan = OpponentDeckPlan(name: "测试对手牌表", heroClassRaw: "MAGE", cards: map(DemoScript.opponentDeckList))

        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("        tag=TURN value=3"),
            line("        tag=STEP value=MAIN_READY"),
            line("        tag=STATE value=RUNNING"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("    FULL_ENTITY - Creating ID=6 CardID=HERO_04"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("    FULL_ENTITY - Creating ID=7 CardID=HERO_08"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6"),
            line("TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7"),
            // 对手打出：法力浮龙、寒冰箭
            line("FULL_ENTITY - Creating ID=60 CardID=NEW1_012"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("TAG_CHANGE Entity=60 tag=ZONE value=PLAY"),
            line("FULL_ENTITY - Creating ID=61 CardID=CORE_CS2_024"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=61 tag=ZONE value=PLAY"),
            // 对手已知手牌：奥术智慧（被揭示）
            line("FULL_ENTITY - Creating ID=62 CardID=CORE_CS2_023"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成快照"); return }
        expect(snap.opponent.heroClass == .mage, "对手应为法师，实际 \(snap.opponent.heroClass)")
        expect(snap.opponentPlanProgress == nil, "未导入牌表时不应有牌表进度")
        expect(snap.opponentPlayed.count == 2, "对手应已打出 2 张牌，实际 \(snap.opponentPlayed.count)")

        // 导入牌表：已打出的 2 张 + 已知手牌 1 张应从牌表扣除
        let applied = OpponentDeckPlanResolver.applying(plan: plan, to: snap)
        guard let progress = applied.opponentPlanProgress else { fail("应生成牌表进度"); return }
        expect(applied.opponentDeckPlan?.id == plan.id)
        expect(progress.totalCards == plan.totalCards)
        expect(progress.seenCount == 3, "应扣除 2 张已打出 + 1 张已知手牌，实际 \(progress.seenCount)")
        expect(progress.remainingCount == plan.totalCards - 3)
        let dragon = progress.remainingStacks.first { $0.cardID == "NEW1_012" }
        expect(dragon?.count == 1, "法力浮龙打出 1 张后应剩 1 张，实际 \(String(describing: dragon?.count))")
        let frostbolt = progress.remainingStacks.first { $0.cardID == "CORE_CS2_024" }
        expect(frostbolt?.count == 1, "寒冰箭打出 1 张后应剩 1 张")
        let arcane = progress.remainingStacks.first { $0.cardID == "CORE_CS2_023" }
        expect(arcane?.count == 1, "已知手牌的奥术智慧应从牌表扣除 1 张")
        expect(!progress.remainingStacks.contains { $0.cardID == "HERO_08" }, "牌表剩余不应混入英雄")

        // 已知牌不能被当成「已确认抽到」以外的东西：剩余张数合计 + 已扣除 = 牌表总张数
        expect(progress.remainingCount + progress.seenCount == progress.totalCards)

        // 职业不匹配 → 不套用，也不显示进度
        let wrongClass = OpponentDeckPlan(name: "战士牌表", heroClassRaw: "WARRIOR", cards: map(DemoScript.opponentDeckList))
        let wrongApplied = OpponentDeckPlanResolver.applying(plan: wrongClass, to: snap)
        expect(wrongApplied.opponentPlanProgress == nil, "牌表职业与对手不一致时不应套用")
        expect(wrongApplied.opponentDeckPlan == nil)

        // 未指定职业的牌表适用于任意对手
        let noClass = OpponentDeckPlan(name: "通用牌表", heroClassRaw: nil, cards: map(DemoScript.opponentDeckList))
        expect(OpponentDeckPlanResolver.applying(plan: noClass, to: snap).opponentPlanProgress != nil)

        // 清除（传 nil）后恢复原样
        let cleared = OpponentDeckPlanResolver.applying(plan: nil, to: applied)
        expect(cleared.opponentPlanProgress == nil)
        expect(cleared.opponentDeckPlan == nil)

        // 牌表里没有的牌（衍生/幸运币）不影响扣除
        let tiny = OpponentDeckPlan(name: "小牌表", heroClassRaw: "MAGE", cards: ["CORE_CS2_023": 2])
        let tinyProgress = OpponentDeckPlanResolver.progress(plan: tiny, snapshot: snap)
        expect(tinyProgress.remainingCount == 1, "牌表只有 2 张奥术智慧、已知手牌 1 张 → 应剩 1 张")

        // 本地持久化：信封往返
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var p1 = plan; p1.importedAt = now
        let data = try OpponentDeckPlanStore.encode(activePlanID: p1.id, plans: [p1])
        let decoded = OpponentDeckPlanStore.decode(data)
        expect(decoded?.activePlanID == p1.id)
        expect(decoded?.plans.count == 1)
        expect(decoded?.plans.first?.cards == p1.cards)
        expect(decoded?.plans.first?.name == "测试对手牌表")
        expect(OpponentDeckPlanStore.decode(Data("not json".utf8)) == nil, "损坏数据应返回 nil 而不是崩溃")

        // 同名同牌再次导入 → 更新原条目、保留 id、不重复
        var p1b = p1; p1b.name = "测试对手牌表"; p1b.importedAt = now.addingTimeInterval(10)
        let upserted = OpponentDeckPlanStore.upserting(p1b, into: [p1])
        expect(upserted.count == 1)
        expect(upserted.first?.id == p1.id, "同名同牌应保留原 id")
        expect(upserted.first?.importedAt == p1b.importedAt)

        // 上限裁剪：最多保留 maxSavedPlans 份，最近导入排最前
        var list: [OpponentDeckPlan] = []
        for i in 0..<(OpponentDeckPlanStore.maxSavedPlans + 3) {
            list = OpponentDeckPlanStore.upserting(OpponentDeckPlan(name: "牌表\(i)", cards: ["CORE_CS2_023": 1 + i]), into: list)
        }
        expect(list.count == OpponentDeckPlanStore.maxSavedPlans)
        expect(list.first?.name == "牌表\(OpponentDeckPlanStore.maxSavedPlans + 2)", "最近导入应排在最前")
    }

    /// P0 快照细节：对手手牌元数据、奥秘候选、计数器、峰值、随从入场顺序。
    static func p0LocalTrackingDetails() throws {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("        tag=TURN value=5"),
            line("        tag=STEP value=MAIN_READY"),
            line("        tag=STATE value=RUNNING"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("    FULL_ENTITY - Creating ID=6 CardID=HERO_04"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=1"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("    FULL_ENTITY - Creating ID=7 CardID=HERO_08"),
            line("        tag=ZONE value=PLAY"),
            line("        tag=CONTROLLER value=2"),
            line("        tag=CARDTYPE value=HERO"),
            line("        tag=HEALTH value=30"),
            line("TAG_CHANGE Entity=[name=我 id=2 zone=PLAY zonePos=0 cardId= player=1] tag=HERO_ENTITY value=6"),
            line("TAG_CHANGE Entity=[name=你 id=3 zone=PLAY zonePos=0 cardId= player=2] tag=HERO_ENTITY value=7"),
            // 对手手牌：冰风雪人第 5 回合从牌库抽到，+2/+2 且已锻造
            line("FULL_ENTITY - Creating ID=50 CardID=CORE_CS2_182"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=ATK value=4"),
            line("    tag=HEALTH value=5"),
            line("TAG_CHANGE Entity=50 tag=ZONE value=HAND"),
            line("TAG_CHANGE Entity=50 tag=ATK value=6"),
            line("TAG_CHANGE Entity=50 tag=HEALTH value=7"),
            line("TAG_CHANGE Entity=50 tag=FORGED value=1"),
            // 对手连续打出两个随从（入场顺序 1、2）
            line("FULL_ENTITY - Creating ID=60 CardID=CORE_CS2_182"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=ATK value=4"),
            line("    tag=HEALTH value=5"),
            line("TAG_CHANGE Entity=60 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=60 tag=ZONE_POSITION value=1"),
            line("FULL_ENTITY - Creating ID=61 CardID=CORE_CS2_189"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=ATK value=3"),
            line("    tag=HEALTH value=2"),
            line("TAG_CHANGE Entity=61 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=61 tag=ZONE_POSITION value=2"),
            // 从牌库直接召唤的随从（入场顺序 3，不应算作从手牌打出）
            line("FULL_ENTITY - Creating ID=62 CardID=CORE_CS2_182"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=ATK value=4"),
            line("    tag=HEALTH value=5"),
            line("TAG_CHANGE Entity=62 tag=ZONE value=PLAY"),
            line("TAG_CHANGE Entity=62 tag=ZONE_POSITION value=3"),
            // 对手打出一个火焰法术，并挂着一个进度为 2/6 的任务
            line("FULL_ENTITY - Creating ID=63 CardID=CORE_CS2_029"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=63 tag=ZONE value=PLAY"),
            line("FULL_ENTITY - Creating ID=64 CardID=SW_028"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("    tag=QUEST value=1"),
            line("    tag=QUEST_PROGRESS value=2"),
            line("    tag=QUEST_PROGRESS_TOTAL value=6"),
            // 对手一个未揭晓的奥秘 + 一个本局已经触发过的奥秘（法术反制）
            line("FULL_ENTITY - Creating ID=70 CardID="),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=70 tag=ZONE value=SECRET"),
            line("FULL_ENTITY - Creating ID=71 CardID=CORE_EX1_287"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("TAG_CHANGE Entity=71 tag=ZONE value=SECRET"),
            line("TAG_CHANGE Entity=71 tag=ZONE value=GRAVEYARD"),
            // 计数器与峰值
            line("TAG_CHANGE Entity=3 tag=CORPSES value=7"),
            line("TAG_CHANGE Entity=7 tag=SPELLPOWER value=2"),
            line("TAG_CHANGE Entity=2 tag=FATIGUE value=1"),
            line("TAG_CHANGE Entity=2 tag=RESOURCES value=4"),
            line("TAG_CHANGE Entity=2 tag=RESOURCES_USED value=1"),
            line("TAG_CHANGE Entity=7 tag=HEALTH value=36"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成快照"); return }

        // A2 对手手牌元数据
        guard let handCard = snap.opponentKnownHand.first(where: { $0.id == 50 }) else { fail("对手已知手牌应包含 ID 50"); return }
        expect(handCard.drawnTurn == 5, "抽牌回合应为 5，实际 \(String(describing: handCard.drawnTurn))")
        expect(handCard.buffAttack == 2)
        expect(handCard.buffHealth == 2)
        expect(handCard.isForged, "FORGED=1 应标记为已锻造")

        // A6 随从入场顺序
        let oppBoard = snap.opponentBoard.sorted { ($0.playOrder ?? 99) < ($1.playOrder ?? 99) }
        expect(oppBoard.count == 3)
        expect(oppBoard.first?.playOrder == 1, "第一个打出的随从入场顺序应为 1")
        expect(oppBoard.first?.entryFromHand == true)
        expect(oppBoard.last?.playOrder == 3, "召唤的随从也应获得连续入场顺序 3")
        expect(oppBoard.last?.entryFromHand == false, "召唤物不应标记为从手牌打出")

        // A3 奥秘候选：有未揭晓奥秘时按法师给出候选；已触发过的法术反制被排除
        expect(!snap.secretCandidates.isEmpty, "有未揭晓奥秘时应有候选列表")
        expect(snap.secretCandidates.allSatisfy { !$0.cardID.isEmpty })
        let blocked = snap.secretCandidates.first(where: { $0.cardID == "CORE_EX1_287" })
        expect(blocked != nil, "候选里应包含已触发过的法术反制（标记为排除）")
        expect(blocked?.isExcluded == true)
        expect(blocked?.reason != nil)
        expect(snap.secretCandidates.contains { !$0.isExcluded }, "应还有至少一个可能候选")
        if let possible = snap.secretCandidates.first(where: { !$0.isExcluded }) {
            let manual = SecretHelper.manuallyExcluding(snap.secretCandidates, cardIDs: [possible.cardID])
            expect(manual.first(where: { $0.cardID == possible.cardID })?.isExcluded == true)
            expect(manual.count == snap.secretCandidates.count)
        }
        // 没有未揭晓奥秘的卡组不应产生候选
        expect(SecretHelper.candidates(heroClass: .warrior, standardOnly: true, cardDB: .shared).isEmpty)

        // A4 计数器
        expect(snap.localCounters.contains { $0.id == "fatigue" && $0.text == "下抽疲劳 +2" }, "疲劳 1 应显示下抽疲劳 +2")
        expect(snap.opponentCounters.contains { $0.id == "corpses" && $0.text == "尸体 7" })
        expect(snap.opponentCounters.contains { $0.id == "spellpower" && $0.text == "法强 +2" })
        expect(snap.opponentCounters.contains { $0.id == "graveyard" && $0.text == "墓地 1" })
        expect(snap.opponentCounters.contains { $0.id == "boardAttack" && $0.text == "场攻 11" })
        expect(snap.opponentCounters.contains { $0.id == "school-FIRE" && $0.text == "火焰 1" })
        expect(snap.opponentCounters.contains { $0.id == "quest-64" && $0.text == "任务 2/6" })
        expect(!snap.localCounters.contains { $0.id == "corpses" }, "没有尸体标签时不应显示 0")

        // A5 峰值：本地可用法力峰 4，对手最大生命峰 36
        expect(snap.localPeaks.peakMana == 4, "本地法力峰值应为 4，实际 \(snap.localPeaks.peakMana)")
        expect(snap.opponentPeaks.peakHealth == 36, "对手生命峰值应为 36，实际 \(snap.opponentPeaks.peakHealth)")
        expect(snap.localPeaks.peakHealth == 30)

        // A1 证据不足时不显示对手原型推测
        expect(snap.opponentDeckGuess == nil)
    }

    /// 混乱触须等随机释放的永久全局法术：需要记录效果本身和 CREATOR 来源。
    static func randomCastGlobalEffect() {
        func line(_ payload: String) -> String {
            "D 12:00:00.000 GameState.DebugPrintPower() - \(payload)"
        }
        let parser = PowerLogParser()
        parser.setPreferredLocalAccount(hi: 1, lo: 20)
        parser.feed([
            line("CREATE_GAME"),
            line("    GameEntity EntityID=1"),
            line("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=1 lo=20]"),
            line("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=1 lo=10]"),
            line("FULL_ENTITY - Creating ID=100 CardID=YOG_514"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=ATK value=1"),
            line("    tag=HEALTH value=1"),
            line("FULL_ENTITY - Creating ID=118 CardID="),
            line("    tag=ZONE value=SETASIDE"),
            line("    tag=CONTROLLER value=2"),
            line("SHOW_ENTITY - Updating Entity=118 CardID=VAC_941"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CREATOR value=100"),
            line("TAG_CHANGE Entity=118 tag=ZONE value=GRAVEYARD"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
        ])
        guard let snap = parser.snapshot() else { fail("应生成快照"); return }
        let effect = snap.globalEffects.first { $0.cardID == "VAC_941" }
        expect(effect != nil, "随机释放的弃明投暗应进入全局效果")
        expect(effect?.name == "弃明投暗")
        expect(effect?.kind == .persistent)
        expect(effect?.ownerIsLocal == false)
        expect(effect?.sourceCardID == "YOG_514")
        expect(effect?.sourceName == "混乱触须")
        let autoRecap = snap.keyCardRecaps.first { $0.cardID == "VAC_941" }
        expect(autoRecap?.source == .globalEffect)
        expect(autoRecap?.ownerIsLocal == false)
        expect(autoRecap?.reason.contains("混乱触须") == true)
        expect(CardEffectSemantics.hasWholeGameEffect("将你的英雄技能和非术士卡牌替换成术士的。它们的法力值消耗减少（1）点。"))
    }

    /// 竞技场相关牌 / 奥秘候选应使用当前赛季系列池，而不是全部狂野牌。
    static func arenaRotationCardPool() {
        let db = CardDB.shared
        expect(ArenaRotation.defaultSets.contains("TITANS"))
        expect(ArenaRotation.defaultSets.contains("CORE"))
        expect(!ArenaRotation.defaultSets.contains("CORE_HIDDEN"), "核心系列储备不属于当前 Core Set")

        let arena = db.relatedPool(of: "TTN_302", arenaOnly: true)
        let arenaIDs = Set(arena.cards.map(\.id))
        let expectedIDs: Set<String> = [
            "CORE_EX1_611", "CORE_ULD_152", "TIME_620",
            "CORE_GIL_577", "CORE_EX1_610", "TTN_504",
        ]
        expect(arenaIDs == expectedIDs, "泰坦锻造陷阱的竞技场相关牌应只有当前环境的 6 张猎人奥秘，实际 \(arenaIDs.sorted())")
        expect(arena.hidden > 0, "被过滤掉的狂野奥秘应计入隐藏数量")
        expect(!arenaIDs.contains("CORE_EX1_554"), "核心系列储备的旧毒蛇陷阱不应出现")
        expect(!arenaIDs.contains("EX1_610"), "旧版爆炸陷阱不应出现")

        let arenaSecrets = Set(db.secretCards(for: .hunter, arenaOnly: true).map(\.id))
        expect(arenaSecrets == expectedIDs, "竞技场奥秘助手候选应使用同一环境池")
        let candidates = SecretHelper.candidates(
            heroClass: .hunter, standardOnly: false, arenaOnly: true, cardDB: db
        )
        expect(Set(candidates.map(\.cardID)) == expectedIDs)

        let standard = Set(db.relatedPool(of: "TTN_302", standardOnly: true).cards.map(\.id))
        expect(!standard.contains("TTN_504"), "泰坦锻造陷阱不属于标准环境，标准筛选不应出现")
    }

    /// 标准 / 狂野 / 竞技场各自有独立环境数据，可分别筛选和覆盖。
    static func formatPoolsAreIndependent() throws {
        let db = CardDB.shared
        let info = db.info()
        expect(info.standardSets != info.wildSets)
        expect(info.standardSets != info.arenaSets)
        expect(info.wildSets.contains("THE_BARRENS"), "狂野应包含贫瘠之地")
        expect(!info.standardSets.contains("THE_BARRENS"), "标准不应包含贫瘠之地")
        expect(info.arenaSets.contains("TITANS"), "竞技场应包含泰坦诸神")
        expect(!info.standardSets.contains("TITANS"), "标准当前不应包含泰坦诸神")
        expect(info.standardSets.isSubset(of: info.wildSets))
        expect(info.arenaSets.isSubset(of: info.wildSets))
        expect(Set(info.formatPools.standard.sets) == info.standardSets)
        expect(Set(info.formatPools.wild.sets) == info.wildSets)
        expect(Set(info.formatPools.arena.sets) == info.arenaSets)
        expect(!(info.formatPools.standard.season ?? "").isEmpty)
        expect(!(info.formatPools.arena.season ?? "").isEmpty)

        let wildRelated = db.relatedPool(of: "TTN_302", wildOnly: true)
        expect(wildRelated.cards.contains { $0.id == "TTN_504" })
        expect(wildRelated.cards.allSatisfy { $0.set != "CORE_HIDDEN" })
        let wildSecrets = db.secretCards(for: .hunter, wildOnly: true)
        expect(wildSecrets.count == 44, "狂野猎人奥秘应来自全部狂野系列（当前 44 张候选，含强化版本）")
        expect(wildSecrets.contains { $0.id == "NX2_013" })
        expect(wildSecrets.contains { $0.id == "CORE_EX1_610" })
        expect(wildSecrets.allSatisfy { $0.set != "CORE_HIDDEN" })

        // 单独覆盖某一个环境文件，不影响另外两个环境的默认读取。
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("stonedeck-format-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let custom = tmpDir.appendingPathComponent("wild_sets.json")
        let customData = Data(#"{"format":"wild","season":"测试环境","sets":["CORE","TEST_ONLY"]}"#.utf8)
        let installed = try FormatPoolStore.installDownloaded(data: customData, for: .wild, destination: custom)
        expect(installed.normalizedSets == Set(["CORE", "TEST_ONLY"]))
        let loaded = FormatPoolStore.loadPool(for: .wild, userURL: custom, bundledURL: nil)
        expect(loaded.season == "测试环境")
        expect(loaded.normalizedSets == Set(["CORE", "TEST_ONLY"]))
        expectThrows((any Error).self) {
            _ = try FormatPoolStore.installDownloaded(
                data: Data(#"{"format":"standard","sets":["CORE"]}"#.utf8),
                for: .wild, destination: custom
            )
        }

        // 衍生牌 / 生成来源也必须跟随各自环境，而不是只筛 relatedPool。
        let cardsJSON = """
        [
          {"id":"TST_STD_PARENT","name":"标准召唤者","type":"SPELL","collectible":true,"set":"STD","childIds":["TST_STD_TOKEN"]},
          {"id":"TST_STD_TOKEN","name":"标准衍生","type":"MINION","collectible":false,"set":"STD"},
          {"id":"TST_WILD_PARENT","name":"狂野召唤者","type":"SPELL","collectible":true,"set":"WILD","childIds":["TST_WILD_TOKEN"]},
          {"id":"TST_WILD_TOKEN","name":"狂野衍生","type":"MINION","collectible":false,"set":"WILD"},
          {"id":"TST_ARENA_PARENT","name":"竞技场召唤者","type":"SPELL","collectible":true,"set":"ARENA","childIds":["TST_ARENA_TOKEN"]},
          {"id":"TST_ARENA_TOKEN","name":"竞技场衍生","type":"MINION","collectible":false,"set":"ARENA"},
          {"id":"TST_DISCOVER_MAGE","name":"发现随从法师","type":"SPELL","text":"发现一张随从牌。","collectible":true,"set":"ARENA","cardClass":"MAGE"},
          {"id":"TST_DISCOVER_HUNTER","name":"发现随从猎人","type":"SPELL","text":"发现一张随从牌。","collectible":true,"set":"ARENA","cardClass":"HUNTER"},
          {"id":"TST_BANNED_MINION","name":"禁用随从","type":"MINION","collectible":true,"set":"ARENA","cardClass":"NEUTRAL","cost":2,"attack":1,"health":1},
          {"id":"TST_RESTRICTED_MINION","name":"受限随从","type":"MINION","collectible":true,"set":"ARENA","cardClass":"NEUTRAL","cost":2,"attack":1,"health":1},
          {"id":"TST_ALLOWED_MINION","name":"可用随从","type":"MINION","collectible":true,"set":"ARENA","cardClass":"NEUTRAL","cost":2,"attack":1,"health":1}
        ]
        """
        let customCards = try JSONDecoder().decode([CardInfo].self, from: Data(cardsJSON.utf8))
        let customPools = FormatPools(
            standard: FormatPool(season: "测试标准", sets: ["STD"]),
            wild: FormatPool(season: "测试狂野", sets: ["STD", "WILD", "ARENA"]),
            arena: FormatPool(
                season: "测试竞技场", sets: ["ARENA"],
                balance: ArenaBalance(
                    source: "测试", banned: ["TST_BANNED_MINION"],
                    classRestricted: [ArenaBalance.ClassRestriction(cardID: "TST_RESTRICTED_MINION", allowedClasses: ["HUNTER"])]
                )
            )
        )
        let customDB = CardDB(cards: customCards, formatPools: customPools)
        expect(customDB.derivedCards(of: "TST_STD_PARENT", standardOnly: true).contains { $0.id == "TST_STD_TOKEN" })
        expect(customDB.derivedCards(of: "TST_STD_PARENT", arenaOnly: true).isEmpty)
        expect(customDB.derivedCards(of: "TST_WILD_PARENT", standardOnly: true).isEmpty)
        expect(customDB.derivedCards(of: "TST_WILD_PARENT", wildOnly: true).contains { $0.id == "TST_WILD_TOKEN" })
        expect(customDB.derivedCards(of: "TST_ARENA_PARENT", arenaOnly: true).contains { $0.id == "TST_ARENA_TOKEN" })
        expect(customDB.derivedCards(of: "TST_ARENA_PARENT", standardOnly: true).isEmpty)
        expect(customDB.generatorCards(of: "TST_WILD_TOKEN", standardOnly: true).isEmpty)
        expect(customDB.generatorCards(of: "TST_WILD_TOKEN", wildOnly: true).contains { $0.id == "TST_WILD_PARENT" })
        expect(customDB.generatorCards(of: "TST_ARENA_TOKEN", arenaOnly: true).contains { $0.id == "TST_ARENA_PARENT" })
        expect(customDB.hiddenDerivedCount(of: "TST_WILD_PARENT", standardOnly: true) == 1)
        expect(customDB.hiddenGeneratorCount(of: "TST_WILD_TOKEN", standardOnly: true) == 1)
        expect(Set(customDB.relatedPool(of: "TST_DISCOVER_MAGE", arenaOnly: true).cards.map(\.id)) == ["TST_ALLOWED_MINION"])
        expect(Set(customDB.relatedPool(of: "TST_DISCOVER_HUNTER", arenaOnly: true).cards.map(\.id)) == ["TST_ALLOWED_MINION", "TST_RESTRICTED_MINION"])

        let actualBalance = info.formatPools.arena.balance
        expect(actualBalance?.source == "37.2.2")
        expect(actualBalance?.banned?.count == 36)
        expect(actualBalance?.classRestricted?.count == 16)
        expect(actualBalance?.reducedOccurrence?.count == 2)
        expect(actualBalance?.isAllowed(cardID: "BE_996", sourceClasses: ["HUNTER"]) == false)
        expect(actualBalance?.isAllowed(cardID: "WW_435", sourceClasses: ["HUNTER"]) == true)
        expect(actualBalance?.isAllowed(cardID: "WW_435", sourceClasses: ["MAGE"]) == false)
        expect(actualBalance?.isAllowed(cardID: "WW_435", sourceClasses: ["NEUTRAL"]) == true)
    }

    /// 用真实的 Power.log 做冒烟测试：STONEDECK_REAL_LOG=/path/to/Power.log swift run StoneDeckSelfTest

    // MARK: - 精确段位（屏幕识别 + 手动设置）

    static func rankPositionModel() throws {
        // 具体段位 → 6 段分组的映射
        let platinum9 = RankPosition(league: .platinum, tier: 9)
        expect(platinum9.title == "铂金 9", "铂金 9 的显示名")
        expect(platinum9.tinyTitle == "铂金9", "悬浮窗短标签")
        expect(platinum9.bracket == .belowDiamond5, "铂金属于钻五以下")
        expect(platinum9.titledWithBracket == "铂金 9（钻五以下）")
        expect(platinum9.encoded == "platinum:9")
        expect(RankPosition(encoded: "platinum:9") == platinum9, "持久化字符串往返")
        expect(RankPosition(encoded: "platinum:0") == nil && RankPosition(encoded: "platinum:11") == nil, "非法级数被拒绝")
        expect(RankPosition(encoded: "unknown:3") == nil)
        expect(RankPosition(league: .bronze, tier: 10).bracket == .belowDiamond5)
        expect(RankPosition(league: .silver, tier: 1).bracket == .belowDiamond5)
        expect(RankPosition(league: .gold, tier: 5).bracket == .belowDiamond5)
        expect(RankPosition(league: .diamond, tier: 10).bracket == .belowDiamond5)
        expect(RankPosition(league: .diamond, tier: 6).bracket == .belowDiamond5)
        expect(RankPosition(league: .diamond, tier: 5).bracket == .diamond5ToLegend, "钻 5 起属于钻五到传说")
        expect(RankPosition(league: .diamond, tier: 1).bracket == .diamond5ToLegend)
        expect(RankPosition(league: .diamond, tier: 1).title == "钻石 1")

        // 传说名次分段边界
        expect(RankPosition(legendRank: 1).bracket == .legendTop500)
        expect(RankPosition(legendRank: 500).bracket == .legendTop500, "500 名以内含 500")
        expect(RankPosition(legendRank: 501).bracket == .legend5000To500)
        expect(RankPosition(legendRank: 5000).bracket == .legend5000To500, "5000 归 500–5000")
        expect(RankPosition(legendRank: 5001).bracket == .legend10000To5000)
        expect(RankPosition(legendRank: 10000).bracket == .legend10000To5000, "10000 归 5000–10000")
        expect(RankPosition(legendRank: 10001).bracket == .legendOutside10000, "10000 开外")
        expect(RankPosition(legendRank: 1234).title == "传说 1234")
        expect(RankPosition(legendRank: 1234).tinyTitle == "传1234")
        expect(RankPosition(legendRank: 1234).encoded == "legend:1234")
        expect(RankPosition(encoded: "legend:1234") == RankPosition(legendRank: 1234))
        expect(RankLeague.ordered.filter { $0.hasTiers }.map(\.title) == ["青铜", "白银", "黄金", "铂金", "钻石"])
        expect(RankLeague.legend.hasTiers == false)

        // 旧历史 JSON（没有 rankPositionRaw 字段）仍可解析，且 rankDisplayText 退回 6 段简称
        let legacyJSON = """
        [{"id":"11111111-1111-1111-1111-111111111111","date":"1970-01-01T00:00:00Z","deckName":"报告骑","heroClassRaw":"PALADIN","opponentClassRaw":"MAGE","resultRaw":"win","turns":9,"rankBracketRaw":"below_diamond5"}]
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode([MatchRecord].self, from: Data(legacyJSON.utf8))
        expect(legacy.count == 1 && legacy[0].rankPositionRaw == nil, "旧记录没有精确段位字段")
        expect(legacy[0].rankDisplayText == "钻五以下", "旧记录退回 6 段简称")

        // 新记录：rankPositionRaw 往返，显示优先精确段位
        let rec = MatchRecord(
            date: Date(timeIntervalSince1970: 0), deckName: "报告骑", heroClassRaw: "PALADIN",
            opponentClassRaw: "MAGE", resultRaw: "win", turns: 9,
            rankBracketRaw: RankBracket.belowDiamond5.rawValue, rankPositionRaw: platinum9.encoded
        )
        expect(rec.rankPosition == platinum9 && rec.rankDisplayText == "铂金 9", "新记录显示精确段位")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(rec)
        let back = try decoder.decode(MatchRecord.self, from: data)
        expect(back.rankPosition == platinum9, "精确段位 JSON 往返")

        // 屏幕识别：合成一张炉石窗口尺寸的徽章图，验证数字（含 10）与联赛颜色
        expectSyntheticBadge(digit: "9", league: .platinum, color: (0.53, 0.50, 0.45))
        expectSyntheticBadge(digit: "10", league: .platinum, color: (0.53, 0.50, 0.45))
        expectSyntheticBadge(digit: "1", league: .gold, color: (0.80, 0.64, 0.22))
        expectSyntheticBadge(digit: "4", league: .diamond, color: (0.48, 0.32, 0.72))
        expectSyntheticBadge(digit: "7", league: .bronze, color: (0.55, 0.33, 0.18))
        expectSyntheticBadge(digit: "2", league: .silver, color: (0.60, 0.64, 0.70))

        // 标准/狂野/经典/幻变各自有独立的天梯段位簿；竞技场等非天梯模式返回 nil。
        expect(RankedLadder(mode: .standard) == .standard && RankedLadder(mode: .wild) == .wild)
        expect(RankedLadder(mode: .classic) == .classic && RankedLadder(mode: .twist) == .twist)
        expect(RankedLadder(mode: .arena) == nil && RankedLadder(mode: .tavernBrawl) == nil)
        for ladder in RankedLadder.allCases {
            expect(RankedLadder(mode: ladder.mode) == ladder)
            expect(ladder.mode.rawValue == ladder.rawValue)
        }
        let rankBook = [
            "standard": RankPosition(league: .platinum, tier: 7),
            "wild": RankPosition(league: .gold, tier: 3)
        ]
        let rankBookData = try JSONEncoder().encode(rankBook)
        let decodedRankBook = try JSONDecoder().decode([String: RankPosition].self, from: rankBookData)
        expect(decodedRankBook == rankBook, "标准/狂野段位字典应可持久化往返且互不覆盖")
        expect(decodedRankBook["standard"]?.tier == 7 && decodedRankBook["wild"]?.tier == 3)

        // 真实炉石窗口截图（3024×1776，铂金7）的数字规范化字形：
        // 顶部宽横 + 斜笔、没有 2 的底部横。旧的膨胀 IoU 会让 2 略高于 7；
        // 加入原始形状 IoU 后应识别为 7，且不应无匹配。
        let platinum7Glyph = """
        ............................
        ............................
        ....####....................
        ....####....................
        ....####################....
        ....####################....
        ....####################....
        ...#####################....
        ...#####################....
        ...#####################....
        ...#####################....
        ...####################.....
        ...###...........#####......
        ...##...........######......
        ...............######.......
        ..............#######.......
        ..............#######.......
        ..............#######.......
        .............#######........
        ............########........
        ............########........
        ...........#########........
        ..........#########.........
        ..........#########.........
        ..........#########.........
        .........##########.........
        ........###########.........
        ........###########.........
        ........###########.........
        .......###########..........
        .......##########...........
        .......##########...........
        .......##########...........
        .......##########...........
        ...#..###########...........
        ...##.###########......#....
        ...#..###########.....##....
        ......###########.....##....
        ............................
        ............................
        """
        let platinum7Mask = platinum7Glyph.split(separator: "\n").flatMap { $0.map { $0 == "#" } }
        expect(platinum7Mask.count == 28 * 40)
        if let match = RankMedalRecognizer.bestDigit(for: platinum7Mask) {
            expect(match.digit == 7, "真实铂金7字形应识别为7，实际 \(match.digit)")
            expect(match.score >= 0.60 && match.margin >= 0.03, "真实铂金7字形应有足够置信度")
        } else {
            fail("真实铂金7字形不应无匹配")
        }
        expect(RankMedalRecognizer.recognize(rgba: [UInt8](repeating: 0, count: 100 * 100 * 4), width: 100, height: 100) == nil, "无效/过小图片不崩溃且返回 nil")
    }

    private static func expectSyntheticBadge(digit: String, league: RankLeague, color: (CGFloat, CGFloat, CGFloat)) {
        let W = 1600, H = 940
        var buf = [UInt8](repeating: 0, count: W * H * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { fail("无法创建合成测试图"); return }
        ctx.setFillColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        let digitH: CGFloat = 17
        let cx: CGFloat = CGFloat(W) * 0.027
        let cy: CGFloat = CGFloat(H) * (1 - 0.893)   // CG 坐标（原点左下）
        // 徽章翼片（联赛颜色）
        ctx.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: cx - digitH * 1.45, y: cy - digitH * 0.95, width: digitH * 2.9, height: digitH * 1.9))
        // 灰白色盾面（亮度低于白字阈值，避免与数字连成一片）
        ctx.setFillColor(red: 0.66, green: 0.64, blue: 0.60, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: cx - digitH * 0.85, y: cy - digitH * 0.85, width: digitH * 1.7, height: digitH * 1.7))
        // 白字数字
        let font = CTFontCreateWithName("ArialRoundedMTBold" as CFString, 26, nil)
        let attr = NSAttributedString(string: digit, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let bounds = CTLineGetImageBounds(line, ctx)
        ctx.textPosition = CGPoint(x: cx - bounds.width / 2 - bounds.minX, y: cy - bounds.height / 2 - bounds.minY)
        CTLineDraw(line, ctx)
        // 清掉 alpha 通道为 0 的不透明外区域（预乘 last：RGB 已是不透明色，无需处理）
        if let res = RankMedalRecognizer.recognize(rgba: buf, width: W, height: H) {
            expect(res.league == league, "合成徽章 \(digit) 联赛应为 \(league.title)，实际 \(res.league.title)")
            expect(res.number == (Int(digit) ?? 0), "合成徽章数字应为 \(digit)，实际 \(res.number)")
            expect(res.digitConfidence >= 0.62, "合成徽章 \(digit) 数字置信度 \(res.digitConfidence)")
        } else {
            fail("合成徽章 \(digit)/\(league.title) 未识别")
        }
    }

    static func realLogSmoke() throws {
        guard let path = ProcessInfo.processInfo.environment["STONEDECK_REAL_LOG"], !path.isEmpty else { return }
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let parser = PowerLogParser()
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        // 每读若干行输出一次进度快照，便于观察状态演化
        var checkpoints: [(Int, GameSnapshot)] = []
        for (i, line) in lines.enumerated() {
            parser.feed([line])
            if i % 400 == 0 || i == lines.count - 1 {
                if let snap = parser.snapshot() { checkpoints.append((i, snap)) }
            }
        }
        guard let final = parser.snapshot() else {
            fail("真实日志解析后没有快照")
            return
        }
        for (i, s) in checkpoints {
            print("REAL LOG @\(i): phase=\(s.phase) turn=\(s.turn) result=\(s.result) local=\(s.local.heroClass.displayName)(\(s.local.name)) hp=\(s.local.health)+\(s.local.armor) mana=\(s.local.mana)/\(s.local.maxMana) hand=\(s.local.handCount) deck=\(s.local.deckCount) unknownDeck=\(s.unknownDeckCount) | opp=\(s.opponent.heroClass.displayName)(\(s.opponent.name)) hp=\(s.opponent.health) hand=\(s.opponent.handCount) deck=\(s.opponent.deckCount) | initial=\(s.initialDeckCount) remaining=\(s.remainingCount) drawn=\(s.drawnCount) | boards=\(s.localBoard.count)/\(s.opponentBoard.count) played=\(s.opponentPlayed.count) secrets=\(s.opponentSecrets.count) | burned=\(s.burnedCards.map { "\($0.cardName)/\($0.ownerIsLocal ? "L" : "O")" }) torn=\(s.tornCards.map { "\($0.cardName)/\($0.ownerIsLocal ? "L" : "O")/\($0.sourceName ?? "-")" })")
        }
        print("REAL LOG FINAL: hand=\(final.hand.map { $0.name }) boardL=\(final.localBoard.map { "\($0.name) \($0.attack)/\($0.health)" }) boardO=\(final.opponentBoard.map { "\($0.name) \($0.attack)/\($0.health)" })")
        print("REAL LOG MODE: \(final.mode.displayName) (gameType=\(parser.game.gameTypeRaw ?? "nil") format=\(parser.game.formatTypeRaw ?? "nil") build=\(parser.game.buildNumberRaw ?? "nil"))")
        print("REAL LOG REVEALED INITIAL DECK: \(final.localInitialDeckRevealed.values.reduce(0, +)) 张 / \(final.localInitialDeckRevealed.count) 种 \(final.localInitialDeckRevealed.map { "\(CardDB.shared.displayName(for: $0.key))x\($0.value)" }.sorted())")
        print("REAL LOG GLOBAL: \(final.globalEffects.map { "\($0.name) [\($0.kind.rawValue)] source=\($0.sourceName ?? "-")" })")
        print("REAL LOG DECK INSERTIONS: \(final.deckInsertionEvents.map { "\($0.creatorName ?? "未知来源") [\($0.ownerIsLocal ? "我方" : "对手")] +\($0.count) inDeck=\($0.inDeckCount) unknown=\($0.unknownCount) unknownInDeck=\($0.unknownInDeckCount) known=\($0.knownCardIDs)" })")
        if let target = DynamicCardLink.referencedCardID(
            sourceCardID: "VAC_961", sourceIsLocal: true,
            playEvents: final.playEvents, localPlayerID: final.local.id,
            opponentPlayerID: final.opponent.id, cardDB: CardDB.shared
        ) {
            print("REAL LOG DYNAMIC: 宠物鹦鹉 → \(CardDB.shared.displayName(for: target))")
        }
        print("REAL LOG CHOICES: \(final.choiceRecords.map { "\($0.choiceID):\($0.kind.rawValue) opts=\($0.options.count) chosen=\($0.chosenCardIDs)" }) discoveries=\(final.discoverRecords.count)")
        if ProcessInfo.processInfo.environment["STONEDECK_DEBUG_COMPLETE"] != nil {
            let decksPath = StoneDeckStorage.directory.appendingPathComponent("decks.json").path
            if let data = try? Data(contentsOf: URL(fileURLWithPath: decksPath)),
               let decks = try? JSONDecoder().decode([Deck].self, from: data) {
                for (i, s) in checkpoints where s.unknownDeckCount > 0 && s.phase != .ended {
                    let det = DeckDetector.detect(snapshot: s, decks: decks)
                    let deck = det.deck ?? decks.first
                    let filled = deck.map { s.completingUnknownDeck(with: $0) } ?? s
                    print("COMPLETE @\(i): rawDeck=\(s.remainingCount) unknown=\(s.unknownDeckCount) → after=\(filled.remainingCount) unknown=\(filled.unknownDeckCount) deck=\(deck?.name ?? "nil") top=\(filled.remainingDeck.prefix(6).map { "\($0.name)x\($0.count)" })")
                    break
                }
            }
        }
        // 基本合理性：不应该在解析真实日志后崩溃或出现负数，且能识别出英雄
        expect(final.initialDeckCount > 0, "应识别出初始牌库卡位")
        print("REAL LOG STATE: step=\(parser.game.gameEntity?.tag("STEP") ?? "nil") turn=\(parser.game.currentTurn) hint=\(parser.game.localPlayerHint.map(String.init) ?? "nil") players=\(parser.game.playerEntitiesInOrder().map { "\($0.id):pid\($0.playerID ?? -1):mull=\($0.tag("MULLIGAN_STATE") ?? "-")" }) setupDeckCounts=\(parser.game.setupDeckIDsByPlayer.mapValues { $0.count }) initial=\(parser.game.initialLocalDeckIDs.count)")
        // 如果本机有导入的卡组，验证自动检测能认出来
        let decksPath = StoneDeckStorage.directory.appendingPathComponent("decks.json").path
        if let data = try? Data(contentsOf: URL(fileURLWithPath: decksPath)),
           let decks = try? JSONDecoder().decode([Deck].self, from: data), !decks.isEmpty {
            let det = DeckDetector.detect(snapshot: final, decks: decks)
            print("REAL LOG DETECTION: deck=\(det.deck?.name ?? "nil") matched=\(det.matchedCount) excess=\(det.excessCount) evidence=\(det.evidenceCount) confident=\(det.isConfident) source=\(det.source.rawValue)")
            print("REAL LOG DRAWN: \(final.drawnCards.map { "\($0.name)x\($0.count)[\($0.status)]" }.prefix(12))")
        }
    }
}

extension CoreChecks {
    /// 可选：用真实下载的 HearthstoneJSON cards.json 验证解码兼容（STONEDECK_CARDS_FILE=/path/cards.json）
    static func externalCardsDecode() throws {
        guard let path = ProcessInfo.processInfo.environment["STONEDECK_CARDS_FILE"], !path.isEmpty else { return }
        let start = Date()
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let cards = try JSONDecoder().decode([CardInfo].self, from: data)
        let relations = CardRelations(cards: cards)
        let elapsed = Date().timeIntervalSince(start)
        print("EXTERNAL CARDS: count=\(cards.count) relations=\(relations.edgeCount) build=\(String(format: "%.2fs", elapsed))")
        expect(cards.count > 20_000, "完整 cards.json 应可解码")
        expect(relations.edgeCount > 500)
        // 新卡（2026 扩展）的衍生牌
        let byID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        expect(byID["CORE_GVG_061"] != nil && byID["TIME_020"] != nil)
        expect(relations.derivedIDs(of: "TIME_020").count >= 5)
    }
}
