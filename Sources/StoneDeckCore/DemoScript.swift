import Foundation

public struct DemoStep: Sendable {
    public let delay: TimeInterval
    public let lines: [String]
}

public struct DemoScript: Sendable {
    public let steps: [DemoStep]
    public let deck: Deck
    public let deckName: String
    public let heroClass: HeroClass
    public let finalTurn: Int
    public let localPlayerName: String
    public let opponentPlayerName: String
    public let builderWarnings: [String]

    /// 生成一段完整的演示对局日志（圣骑士 vs 法师，共 21 回合，本地玩家获胜）。
    /// 这些日志与真实 Power.log 格式一致，因此演示模式同时也在端到端验证解析器。
    public static func standard(cardDB: CardDB = .shared) -> DemoScript {
        let b = DemoLogBuilder(cardDB: cardDB)
        return b.build()
    }

    static let localDeckList: [(String, Int)] = [
        ("CORE_EX1_008", 2),   // 银色侍从
        ("CORE_CS2_188", 2),   // 叫嚣的中士
        ("CORE_NEW1_020", 2),  // 狂野炎术师
        ("GVG_058", 2),        // 护盾机器人
        ("NEW1_019", 2),       // 飞刀杂耍者
        ("CORE_EX1_362", 2),   // 银色保卫者
        ("CORE_EX1_382", 2),   // 奥尔多卫士
        ("CORE_GVG_061", 2),   // 作战动员
        ("CORE_CS2_093", 2),   // 奉献
        ("CORE_CS2_097", 2),   // 真银圣剑
        ("CORE_CS2_092", 2),   // 王者祝福
        ("GVG_060", 2),        // 军需官
        ("CS2_151", 2),        // 白银之手骑士
        ("CORE_CS2_088", 2),   // 列王守卫
        ("CORE_EX1_383", 1),   // 提里奥·弗丁
        ("CORE_OG_229", 1),    // 光耀之主拉格纳罗斯
    ]

    static let opponentDeckList: [(String, Int)] = [
        ("NEW1_012", 2),       // 法力浮龙
        ("CORE_EX1_509", 2),   // 鱼人招潮者
        ("CORE_CS2_188", 2),   // 叫嚣的中士
        ("CS2_171", 2),        // 石牙野猪
        ("CORE_CS2_024", 2),   // 寒冰箭
        ("CORE_NEW1_020", 2),  // 狂野炎术师
        ("EX1_015", 2),        // 工程师学徒
        ("CORE_EX1_287", 2),   // 法术反制
        ("CORE_EX1_289", 2),   // 寒冰护体
        ("CORE_CS2_023", 2),   // 奥术智慧
        ("CORE_CS2_182", 2),   // 冰风雪人
        ("CORE_CS2_033", 2),   // 水元素
        ("CORE_CS2_029", 2),   // 火球术
        ("CORE_CS2_179", 2),   // 森金持盾卫士
        ("CORE_CS2_032", 2),   // 烈焰风暴
    ]

    /// 演示对手牌表的「CardID → 张数」形式（供 A13 对手牌表预览与测试使用）。
    public static var opponentDeckCardCounts: [String: Int] {
        var out: [String: Int] = [:]
        for (cardID, count) in opponentDeckList { out[cardID, default: 0] += count }
        return out
    }
}

/// 构造与 Power.log 格式一致的演示日志。
final class DemoLogBuilder {
    let db: CardDB
    let localName = "余烬旅人"
    let opponentName = "霜语者"

    final class Ent {
        let id: Int
        var actualCard: String?
        var cardType: String?
        var controller: Int
        var zone: String
        var zonePos: Int
        var hidden: Bool
        var tags: [String: String]

        init(id: Int, actualCard: String?, cardType: String?, controller: Int, zone: String, zonePos: Int, hidden: Bool, tags: [String: String] = [:]) {
            self.id = id
            self.actualCard = actualCard
            self.cardType = cardType
            self.controller = controller
            self.zone = zone
            self.zonePos = zonePos
            self.hidden = hidden
            self.tags = tags
        }
    }

    var ents: [Int: Ent] = [:]
    var nextID = 68
    var buffer: [String] = []
    var steps: [DemoStep] = []
    var errors: [String] = []
    var tick: Int = 0

    init(cardDB: CardDB) {
        self.db = cardDB
    }

    // MARK: - Build entry

    func build() -> DemoScript {
        emitSetup()
        // 把初始化阶段的所有行作为第一步
        commitStep(delay: 0.15)

        mulliganStep()

        // 第 1 回合（本地玩家先手）
        step(1.3) {
            startTurn(1, player: 1)
            draw(1, "CORE_CS2_188")
            _ = play(1, "CORE_EX1_008")
        }
        // 第 2 回合
        step(1.1) {
            startTurn(2, player: 2)
            draw(2, "CS2_171")
            _ = play(2, "NEW1_012")
        }
        // 第 3 回合
        step(1.1) {
            startTurn(3, player: 1)
            draw(1, "CORE_CS2_188")
            _ = play(1, "GVG_058")
            if let a = inPlay(1, "CORE_EX1_008"), let d = inPlay(2, "NEW1_012") { attack(a, into: d) }
        }
        // 第 4 回合
        step(1.1) {
            startTurn(4, player: 2)
            draw(2, "CORE_EX1_287")
            if let boar = play(2, "CS2_171") { attackHero(boar) }
            if let wyrm = inPlay(2, "NEW1_012") { attackHero(wyrm) }
        }
        // 第 5 回合
        step(1.2) {
            startTurn(5, player: 1)
            draw(1, "CORE_EX1_382")
            _ = play(1, "NEW1_019")
            _ = play(1, "CORE_CS2_188")
            if let shield = inPlay(1, "GVG_058"), let boar = inPlay(2, "CS2_171") { attack(shield, into: boar) }
            if let squire = inPlay(1, "CORE_EX1_008"), let wyrm = inPlay(2, "NEW1_012") { attack(squire, into: wyrm) }
        }
        // 第 6 回合
        step(1.1) {
            startTurn(6, player: 2)
            draw(2, "EX1_015")
            _ = playSecret(2, "CORE_EX1_287")
            if let wyrm = inPlay(2, "NEW1_012") { attackHero(wyrm) }
        }
        // 第 7 回合：叫嚣中士 buff 飞刀，奉献被法术反制
        step(1.4) {
            startTurn(7, player: 1)
            draw(1, "CORE_CS2_093")
            guard let knife = inPlay(1, "NEW1_019") else { return }
            if let sergeant = play(1, "CORE_CS2_188") {
                _ = sergeant
                buffAttack(knife, delta: 2)
            }
            _ = play(1, "CORE_CS2_093")
            triggerSecret(owner: 2)
            if let wyrm = inPlay(2, "NEW1_012") { attack(knife, into: wyrm) }
            // 回合结束，叫嚣的 +2 攻击力失效
            if knife.zone == "PLAY" { restoreAttack(knife, to: baseAttack(knife)) }
        }
        // 第 8 回合
        step(1.1) {
            startTurn(8, player: 2)
            draw(2, "CORE_CS2_182")
            _ = play(2, "CORE_CS2_182")
        }
        // 第 9 回合
        step(1.2) {
            startTurn(9, player: 1)
            draw(1, "GVG_060")
            _ = play(1, "GVG_060")
            if let knife = inPlay(1, "NEW1_019"), let yeti = inPlay(2, "CORE_CS2_182") { attack(knife, into: yeti) }
            if let sgt = inPlay(1, "CORE_CS2_188") { attackHero(sgt) }
        }
        // 第 10 回合
        step(1.2) {
            startTurn(10, player: 2)
            draw(2, "CORE_CS2_029")
            _ = play(2, "CORE_CS2_029")
            if let bot = inPlay(1, "GVG_058") { dealMinionDamage(bot, 6) }
            if let yeti = inPlay(2, "CORE_CS2_182"), let sgt = inPlay(1, "CORE_CS2_188") { attack(yeti, into: sgt) }
        }
        // 第 11 回合：王者祝福 + 英雄技能
        step(1.3) {
            startTurn(11, player: 1)
            draw(1, "CORE_CS2_092")
            _ = play(1, "CORE_CS2_092")
            if let qm = inPlay(1, "GVG_060") { buff(qm, atk: 4, health: 4) }
            _ = heroPower(1)
            if let qm = inPlay(1, "GVG_060"), let yeti = inPlay(2, "CORE_CS2_182") { attack(qm, into: yeti) }
            if let sgt = inPlay(1, "CORE_CS2_188") { attackHero(sgt) }
        }
        // 第 12 回合：水元素 + 寒冰箭冻住本地英雄
        step(1.3) {
            startTurn(12, player: 2)
            draw(2, "CORE_CS2_033")
            _ = play(2, "CORE_CS2_033")
            _ = play(2, "CORE_CS2_024")
            dealHeroDamage(player: 1, amount: 3)
            if let hero = heroEnt(1) { emitTagChange(hero, "FROZEN", "1") }
        }
        // 第 13 回合
        step(1.3) {
            startTurn(13, player: 1)
            draw(1, "CORE_CS2_088")
            _ = play(1, "CORE_CS2_088")
            if let qm = inPlay(1, "GVG_060"), let ele = inPlay(2, "CORE_CS2_033") { attack(qm, into: ele) }
            if let sgt = inPlay(1, "CORE_CS2_188") { attackHero(sgt) }
            if let token = inPlay(1, "CS2_101t") { attackHero(token) }
        }
        // 第 14 回合：烈焰风暴清场
        step(1.5) {
            startTurn(14, player: 2)
            draw(2, "CORE_CS2_032")
            _ = play(2, "CORE_CS2_032")
            let targets = ents.values.filter { $0.controller == 1 && $0.zone == "PLAY" && $0.cardType == "MINION" }.sorted { $0.id < $1.id }
            for m in targets { dealMinionDamage(m, 5) }
        }
        // 第 15 回合：提里奥·弗丁
        step(1.4) {
            startTurn(15, player: 1)
            draw(1, "CORE_EX1_383")
            _ = play(1, "CORE_EX1_383")
            if let king = inPlay(1, "CORE_CS2_088") { attackHero(king) }
        }
        // 第 16 回合
        step(1.3) {
            startTurn(16, player: 2)
            draw(2, "CORE_CS2_029")
            _ = play(2, "CORE_CS2_029")
            if let king = inPlay(1, "CORE_CS2_088") { dealMinionDamage(king, 6) }
            _ = play(2, "CORE_CS2_182")
        }
        // 第 17 回合：光耀之主拉格纳罗斯
        step(1.4) {
            startTurn(17, player: 1)
            draw(1, "CORE_OG_229")
            _ = play(1, "CORE_OG_229")
            if let tirion = inPlay(1, "CORE_EX1_383"), let yeti = inPlay(2, "CORE_CS2_182") { attack(tirion, into: yeti) }
        }
        // 第 18 回合
        step(1.4) {
            startTurn(18, player: 2)
            draw(2, "CORE_CS2_023")
            _ = play(2, "CORE_CS2_033")
            _ = play(2, "EX1_015")
        }
        // 第 19 回合：弗丁与大螺丝打脸
        step(1.5) {
            startTurn(19, player: 1)
            draw(1, "GVG_060")
            _ = play(1, "GVG_060")
            _ = heroPower(1)
            if let tirion = inPlay(1, "CORE_EX1_383") { attackHero(tirion) }
            if let rag = inPlay(1, "CORE_OG_229") { attackHero(rag) }
        }
        // 第 20 回合：寒冰箭冻住弗丁，水元素换掉弗丁
        step(1.6) {
            startTurn(20, player: 2)
            draw(2, "CORE_CS2_179")
            _ = play(2, "CORE_CS2_024")
            if let tirion = inPlay(1, "CORE_EX1_383") {
                dealMinionDamage(tirion, 3)
                if tirion.zone == "PLAY" { emitTagChange(tirion, "FROZEN", "1") }
            }
            _ = play(2, "CORE_CS2_023")
            draw(2, "EX1_015")
            draw(2, "CORE_NEW1_020")
            if let ele = inPlay(2, "CORE_CS2_033"), let tirion = inPlay(1, "CORE_EX1_383") { attack(ele, into: tirion) }
            if let eng = inPlay(2, "EX1_015"), let tirion = inPlay(1, "CORE_EX1_383") { attack(eng, into: tirion) }
            if let boar = play(2, "CS2_171"), let tirion = inPlay(1, "CORE_EX1_383") { attack(boar, into: tirion) }
            _ = play(2, "EX1_015")
            _ = play(2, "CORE_NEW1_020")
        }
        // 第 21 回合：大螺丝斩杀
        step(1.8) {
            startTurn(21, player: 1)
            draw(1, "CORE_CS2_088")
            if let rag = inPlay(1, "CORE_OG_229") { attackHero(rag) }
            finishGame(localWins: true)
        }
        commitStep(delay: 0.1)

        // 组装 Deck 对象
        let entries = DemoScript.localDeckList.map { DeckCardEntry(cardID: $0.0, count: $0.1) }
        let deck = Deck(name: "报告骑 · 演示卡组", heroClass: .paladin, cards: entries)
        return DemoScript(
            steps: steps,
            deck: deck,
            deckName: deck.name,
            heroClass: .paladin,
            finalTurn: 21,
            localPlayerName: localName,
            opponentPlayerName: opponentName,
            builderWarnings: errors
        )
    }

    // MARK: - Step plumbing

    func step(_ delay: TimeInterval, _ body: () -> Void) {
        body()
        commitStep(delay: delay)
    }

    func commitStep(delay: TimeInterval) {
        guard !buffer.isEmpty else { return }
        steps.append(DemoStep(delay: delay, lines: buffer))
        buffer = []
    }

    func stamp() -> String {
        let base = 12 * 3600 * 10_000_000
        let micros = base + tick * 173_000
        tick += 1
        let totalSec = micros / 10_000_000
        let frac = micros % 10_000_000
        let h = totalSec / 3600
        let m = (totalSec % 3600) / 60
        let s = totalSec % 60
        return String(format: "D %02d:%02d:%02d.%07d ", h, m, s, frac)
    }

    func emit(_ payload: String) {
        buffer.append(stamp() + "GameState.DebugPrintPower() - " + payload)
    }

    func emitLogger(_ logger: String, _ payload: String) {
        buffer.append(stamp() + "GameState.\(logger)() - " + payload)
    }

    // MARK: - Card metadata

    func baseAttack(_ e: Ent) -> Int {
        guard let cid = e.actualCard, let card = db.card(id: cid) else { return 0 }
        return card.attack ?? 0
    }

    func baseTags(for cardID: String) -> [String: String] {
        guard let c = db.card(id: cardID) else { return [:] }
        var t: [String: String] = [:]
        if let cost = c.cost { t["COST"] = String(cost) }
        if let type = c.type { t["CARDTYPE"] = type }
        let mech = Set(c.mechanics ?? [])
        if c.type == "MINION" || c.type == "LOCATION" {
            t["ATK"] = String(c.attack ?? 0)
            t["HEALTH"] = String(c.health ?? 0)
            t["DAMAGE"] = "0"
            if mech.contains("TAUNT") { t["TAUNT"] = "1" }
            if mech.contains("DIVINE_SHIELD") { t["DIVINE_SHIELD"] = "1" }
            if mech.contains("WINDFURY") { t["WINDFURY"] = "1" }
            if mech.contains("STEALTH") { t["STEALTH"] = "1" }
            if mech.contains("POISONOUS") { t["POISONOUS"] = "1" }
            if mech.contains("LIFESTEAL") { t["LIFESTEAL"] = "1" }
            if mech.contains("DEATHRATTLE") { t["DEATHRATTLE"] = "1" }
            if mech.contains("REBORN") { t["REBORN"] = "1" }
            if mech.contains("CHARGE") { t["CHARGE"] = "1" }
        }
        if c.type == "WEAPON" {
            t["ATK"] = String(c.attack ?? 0)
            if let d = c.durability { t["DURABILITY"] = String(d) }
        }
        return t
    }

    func ref(_ e: Ent) -> String {
        if e.hidden {
            return "[entityName=UNKNOWN ENTITY [cardType=INVALID] id=\(e.id) zone=\(e.zone) zonePos=\(e.zonePos) cardId= player=\(e.controller)]"
        }
        let cid = e.actualCard ?? ""
        let name = db.displayName(for: cid)
        return "[entityName=\(name) id=\(e.id) zone=\(e.zone) zonePos=\(e.zonePos) cardId=\(cid) player=\(e.controller)]"
    }

    // MARK: - Setup

    func emitEntityBlock(_ e: Ent) {
        emit("FULL_ENTITY - Creating ID=\(e.id) CardID=\(e.hidden ? "" : (e.actualCard ?? ""))")
        emit("    tag=ZONE value=\(e.zone)")
        emit("    tag=CONTROLLER value=\(e.controller)")
        if let type = e.cardType { emit("    tag=CARDTYPE value=\(type)") }
        for (tag, value) in e.tags.sorted(by: { $0.key < $1.key }) {
            emit("    tag=\(tag) value=\(value)")
        }
        emit("    tag=ENTITY_ID value=\(e.id)")
    }

    func emitSetup() {
        emit("CREATE_GAME")

        // 游戏实体
        emit("    GameEntity EntityID=1")
        emit("        tag=TURN value=1")
        emit("        tag=STEP value=BEGIN_MULLIGAN")
        emit("        tag=STATE value=RUNNING")
        emit("        tag=CARDTYPE value=GAME")
        emit("        tag=ZONE value=PLAY")
        emit("        tag=ENTITY_ID value=1")

        // 本地玩家
        emit("    Player EntityID=2 PlayerID=1 GameAccountId=[hi=144115193835963207 lo=987654321]")
        emit("        tag=PLAYSTATE value=PLAYING")
        emit("        tag=PLAYER_ID value=1")
        emit("        tag=TEAM_ID value=1")
        emit("        tag=ZONE value=PLAY")
        emit("        tag=CONTROLLER value=1")
        emit("        tag=ENTITY_ID value=2")
        emit("        tag=CARDTYPE value=PLAYER")
        emit("        tag=HERO_ENTITY value=64")
        emit("        tag=HERO_POWER value=65")
        emit("        tag=FIRST_PLAYER value=1")
        emit("        tag=MAXRESOURCES value=10")
        emit("        tag=RESOURCES value=0")
        emit("        tag=RESOURCES_USED value=0")

        // 对手
        emit("    Player EntityID=3 PlayerID=2 GameAccountId=[hi=0 lo=0]")
        emit("        tag=PLAYSTATE value=PLAYING")
        emit("        tag=PLAYER_ID value=2")
        emit("        tag=TEAM_ID value=2")
        emit("        tag=ZONE value=PLAY")
        emit("        tag=CONTROLLER value=2")
        emit("        tag=ENTITY_ID value=3")
        emit("        tag=CARDTYPE value=PLAYER")
        emit("        tag=HERO_ENTITY value=66")
        emit("        tag=HERO_POWER value=67")
        emit("        tag=FIRST_PLAYER value=0")
        emit("        tag=MAXRESOURCES value=10")
        emit("        tag=RESOURCES value=0")
        emit("        tag=RESOURCES_USED value=0")

        // 本地牌库 4...33
        var id = 4
        for (cardID, count) in DemoScript.localDeckList {
            for _ in 0..<count {
                let tags = baseTags(for: cardID)
                let type = db.card(id: cardID)?.type
                let e = Ent(id: id, actualCard: cardID, cardType: type, controller: 1, zone: "DECK", zonePos: 0, hidden: false, tags: tags)
                ents[id] = e
                emitEntityBlock(e)
                id += 1
            }
        }
        // 对手牌库 34...63（隐藏）
        for (cardID, count) in DemoScript.opponentDeckList {
            for _ in 0..<count {
                let e = Ent(id: id, actualCard: cardID, cardType: nil, controller: 2, zone: "DECK", zonePos: 0, hidden: true, tags: [:])
                ents[id] = e
                emitEntityBlock(e)
                id += 1
            }
        }
        // 英雄与英雄技能
        let localHero = Ent(id: 64, actualCard: "HERO_04", cardType: "HERO", controller: 1, zone: "PLAY", zonePos: 0, hidden: false, tags: ["HEALTH": "30", "DAMAGE": "0", "ARMOR": "0"])
        ents[64] = localHero
        emitEntityBlock(localHero)
        let localHP = Ent(id: 65, actualCard: "HERO_04bp", cardType: "HERO_POWER", controller: 1, zone: "PLAY", zonePos: 0, hidden: false, tags: ["COST": "2"])
        ents[65] = localHP
        emitEntityBlock(localHP)
        let oppHero = Ent(id: 66, actualCard: "HERO_08", cardType: "HERO", controller: 2, zone: "PLAY", zonePos: 0, hidden: false, tags: ["HEALTH": "30", "DAMAGE": "0", "ARMOR": "0"])
        ents[66] = oppHero
        emitEntityBlock(oppHero)
        let oppHP = Ent(id: 67, actualCard: "HERO_08bp", cardType: "HERO_POWER", controller: 2, zone: "PLAY", zonePos: 0, hidden: false, tags: ["COST": "2"])
        ents[67] = oppHP
        emitEntityBlock(oppHP)

        // 对局信息（与真实日志 GameState.DebugPrintGame() 一致）：演示对局为 标准模式 排名对战
        emitLogger("DebugPrintGame", "BuildNumber=258741")
        emitLogger("DebugPrintGame", "GameType=GT_RANKED")
        emitLogger("DebugPrintGame", "FormatType=FT_STANDARD")
    }

    // MARK: - Mulligan

    func mulliganStep() {
        step(1.6) {
            // 发初始手牌
            for cid in ["CORE_EX1_008", "GVG_058", "CORE_CS2_097"] { draw(1, cid) }
            for cid in ["NEW1_012", "CORE_CS2_024", "CORE_CS2_182", "CORE_CS2_033"] { draw(2, cid) }
            // 后手幸运币（对手）
            createEntity(actualCard: "GAME_005", cardType: "SPELL", controller: 2, zone: "HAND", pos: nextHandPos(2), hidden: false, tags: ["COST": "0"])

            // 抉择日志：注册双方玩家名（Player=[...]）
            emitLogger("DebugPrintEntityChoices", "id=1 Player=[name=\(opponentName) id=3 zone=PLAY zonePos=0 cardId= player=2] TaskList=5 ChoiceType=MULLIGAN CountMin=0 CountMax=4")
            for (idx, e) in ents.values.filter({ $0.controller == 2 && $0.zone == "HAND" && $0.actualCard != "GAME_005" }).sorted(by: { $0.zonePos < $1.zonePos }).enumerated() {
                emitLogger("DebugPrintEntityChoices", "  Entities[\(idx)]=\(ref(e))")
            }
            emitLogger("SendChoices", "id=1 ChoiceType=MULLIGAN m_chosenEntities[0]=\(ref(handCard(2, "NEW1_012")!))")
            emitLogger("SendChoices", "id=1 ChoiceType=MULLIGAN m_chosenEntities[1]=\(ref(handCard(2, "CORE_CS2_024")!))")

            emitLogger("DebugPrintEntityChoices", "id=2 Player=[name=\(localName) id=2 zone=PLAY zonePos=0 cardId= player=1] TaskList=6 ChoiceType=MULLIGAN CountMin=0 CountMax=3")
            for (idx, e) in ents.values.filter({ $0.controller == 1 && $0.zone == "HAND" }).sorted(by: { $0.zonePos < $1.zonePos }).enumerated() {
                emitLogger("DebugPrintEntityChoices", "  Entities[\(idx)]=\(ref(e))")
            }
            // 本地玩家保留 2 张，换掉真银圣剑
            if let k1 = handCard(1, "CORE_EX1_008") {
                emitLogger("SendChoices", "id=2 ChoiceType=MULLIGAN m_chosenEntities[0]=\(ref(k1))")
            }
            if let k2 = handCard(1, "GVG_058") {
                emitLogger("SendChoices", "id=2 ChoiceType=MULLIGAN m_chosenEntities[1]=\(ref(k2))")
            }

            // 换牌：真银圣剑回牌库，补一张飞刀杂耍者
            if let sword = handCard(1, "CORE_CS2_097") { moveCard(sword, to: "DECK", pos: 0) }
            draw(1, "NEW1_019")

            // 换牌结束，进入第 1 回合（先手为本地玩家）
            emitGameTag("STEP", "MAIN_READY")
            setPlayerTag(1, "CURRENT_PLAYER", "1")
        }
    }

    // MARK: - Turn helpers

    func emitGameTag(_ tag: String, _ value: String) {
        emit("TAG_CHANGE Entity=GameEntity tag=\(tag) value=\(value)")
    }

    func setPlayerTag(_ p: Int, _ tag: String, _ value: String) {
        let name = p == 1 ? localName : opponentName
        emit("TAG_CHANGE Entity=\(name) tag=\(tag) value=\(value)")
    }

    // 玩家法力记录（独立于实体）
    var manaState: [Int: (max: Int, res: Int, used: Int)] = [:]

    func spendMana(_ p: Int, _ amount: Int) {
        var m = manaState[p] ?? (0, 0, 0)
        if m.res - m.used < amount {
            errors.append("mana overflow: player \(p) needs \(amount), available \(m.res - m.used)")
        }
        m.used += amount
        manaState[p] = m
        setPlayerTag(p, "RESOURCES_USED", String(m.used))
    }

    func startTurn(_ turn: Int, player p: Int) {
        emitGameTag("TURN", String(turn))
        let other = p == 1 ? 2 : 1
        setPlayerTag(other, "CURRENT_PLAYER", "0")
        setPlayerTag(p, "CURRENT_PLAYER", "1")

        let newMax = min(10, p == 1 ? (turn + 1) / 2 : turn / 2)
        manaState[p] = (newMax, newMax, 0)
        setPlayerTag(p, "RESOURCES", String(newMax))
        setPlayerTag(p, "RESOURCES_USED", "0")

        // 回合开始：己方随从与英雄解除疲劳/冻结
        for e in ents.values.sorted(by: { $0.id < $1.id }) where e.controller == p && e.zone == "PLAY" {
            if e.tags["EXHAUSTED"] == "1" { emitTagChange(e, "EXHAUSTED", "0") }
            if e.tags["FROZEN"] == "1" { emitTagChange(e, "FROZEN", "0") }
        }
    }

    func nextBoardPos(_ p: Int) -> Int {
        let maxPos = ents.values.filter { $0.controller == p && $0.zone == "PLAY" && ($0.cardType == "MINION" || $0.cardType == "LOCATION") }.map { $0.zonePos }.max() ?? 0
        return maxPos + 1
    }

    func nextHandPos(_ p: Int) -> Int {
        let maxPos = ents.values.filter { $0.controller == p && $0.zone == "HAND" }.map { $0.zonePos }.max() ?? 0
        return maxPos + 1
    }

    // MARK: - Entity helpers

    func createEntity(actualCard: String, cardType: String, controller: Int, zone: String, pos: Int, hidden: Bool, tags: [String: String]) -> Ent {
        let id = nextID
        nextID += 1
        let e = Ent(id: id, actualCard: actualCard, cardType: cardType, controller: controller, zone: zone, zonePos: pos, hidden: hidden, tags: tags)
        ents[id] = e
        emitEntityBlock(e)
        return e
    }

    func moveCard(_ e: Ent, to zone: String, pos: Int) {
        let oldRef = ref(e)
        let oldZone = e.zone
        e.zone = zone
        e.zonePos = pos
        emit("TAG_CHANGE Entity=\(oldRef) tag=ZONE value=\(zone)")
        emit("TAG_CHANGE Entity=\(ref(e)) tag=ZONE_POSITION value=\(pos)")
        if oldZone == "PLAY" && zone == "GRAVEYARD" {
            // 随从离场
        }
    }

    func emitTagChange(_ e: Ent, _ tag: String, _ value: String) {
        emit("TAG_CHANGE Entity=\(ref(e)) tag=\(tag) value=\(value)")
        e.tags[tag] = value
    }

    func handCard(_ p: Int, _ cardID: String) -> Ent? {
        ents.values.filter { $0.controller == p && $0.zone == "HAND" && $0.actualCard == cardID }.min(by: { $0.id < $1.id })
    }

    func inPlay(_ p: Int, _ cardID: String) -> Ent? {
        ents.values.filter { $0.controller == p && $0.zone == "PLAY" && $0.actualCard == cardID }.min(by: { $0.id < $1.id })
    }

    func heroEnt(_ p: Int) -> Ent? {
        ents[p == 1 ? 64 : 66]
    }

    // MARK: - Actions

    func draw(_ p: Int, _ preferredCardID: String? = nil) {
        var e: Ent?
        if let cid = preferredCardID {
            e = ents.values.filter { $0.controller == p && $0.zone == "DECK" && $0.actualCard == cid }.min(by: { $0.id < $1.id })
        }
        if e == nil {
            e = ents.values.filter { $0.controller == p && $0.zone == "DECK" }.min(by: { $0.id < $1.id })
        }
        guard let card = e else {
            errors.append("draw: no card left in deck for player \(p)")
            return
        }
        moveCard(card, to: "HAND", pos: nextHandPos(p))
    }

    @discardableResult
    func play(_ p: Int, _ cardID: String) -> Ent? {
        guard let card = db.card(id: cardID) else {
            errors.append("play: unknown card \(cardID)")
            return nil
        }
        var found = handCard(p, cardID)
        if found == nil {
            // 若脚本需要的牌还在牌库，视为通过效果额外抽取后再打出
            if ents.values.contains(where: { $0.controller == p && $0.zone == "DECK" && $0.actualCard == cardID }) {
                draw(p, cardID)
                found = handCard(p, cardID)
            }
        }
        guard let ent = found else {
            errors.append("play: \(cardID) not in hand/deck for player \(p)")
            return nil
        }
        let cost = card.cost ?? 0
        spendMana(p, cost)

        if ent.hidden {
            emit("SHOW_ENTITY - Updating Entity=\(ref(ent)) CardID=\(cardID)")
            ent.hidden = false
        }

        switch card.type ?? "" {
        case "MINION":
            ent.cardType = "MINION"
            let pos = nextBoardPos(p)
            moveCard(ent, to: "PLAY", pos: pos)
            var tags = baseTags(for: cardID)
            let canAttackImmediately = tags["CHARGE"] == "1"
            tags["EXHAUSTED"] = canAttackImmediately ? "0" : "1"
            emitTagChange(ent, "CARDTYPE", "MINION")
            for (tag, value) in tags.sorted(by: { $0.key < $1.key }) {
                emitTagChange(ent, tag, value)
            }
            // 清除上一世可能留下的关键词（同一实体多次上场的情况）
            for stale in ["TAUNT", "DIVINE_SHIELD", "WINDFURY", "STEALTH", "POISONOUS", "LIFESTEAL", "DEATHRATTLE", "REBORN", "CHARGE"] where tags[stale] == nil {
                if ent.tags[stale] != nil { emitTagChange(ent, stale, "0") }
            }
            emitTagChange(ent, "EXHAUSTED", canAttackImmediately ? "0" : "1")
            return ent
        case "SPELL":
            ent.cardType = "SPELL"
            emitTagChange(ent, "CARDTYPE", "SPELL")
            if let c = baseTags(for: cardID)["COST"] { emitTagChange(ent, "COST", c) }
            moveCard(ent, to: "PLAY", pos: 0)
            moveCard(ent, to: "GRAVEYARD", pos: 0)
            return ent
        case "WEAPON":
            ent.cardType = "WEAPON"
            emitTagChange(ent, "CARDTYPE", "WEAPON")
            let tags = baseTags(for: cardID)
            moveCard(ent, to: "PLAY", pos: 0)
            for (tag, value) in tags.sorted(by: { $0.key < $1.key }) { emitTagChange(ent, tag, value) }
            return ent
        default:
            errors.append("play: unsupported card type for \(cardID)")
            return nil
        }
    }

    @discardableResult
    func playSecret(_ p: Int, _ cardID: String) -> Ent? {
        guard let card = db.card(id: cardID) else {
            errors.append("playSecret: unknown card \(cardID)")
            return nil
        }
        guard var ent = handCard(p, cardID) else {
            errors.append("playSecret: \(cardID) not in hand for player \(p)")
            return nil
        }
        spendMana(p, card.cost ?? 0)
        if ent.hidden {
            emit("SHOW_ENTITY - Updating Entity=\(ref(ent)) CardID=\(cardID)")
            ent.hidden = false
        }
        emitTagChange(ent, "CARDTYPE", "SPELL")
        let secretPos = ents.values.filter { $0.controller == p && $0.zone == "SECRET" }.count + 1
        moveCard(ent, to: "SECRET", pos: secretPos)
        return ent
    }

    func triggerSecret(owner p: Int) {
        guard let secret = ents.values.filter({ $0.controller == p && $0.zone == "SECRET" }).min(by: { $0.id < $1.id }) else { return }
        moveCard(secret, to: "GRAVEYARD", pos: 0)
    }

    @discardableResult
    func heroPower(_ p: Int) -> Ent? {
        spendMana(p, 2)
        if p == 1 {
            var tags = baseTags(for: "CS2_101t")
            tags["EXHAUSTED"] = "1"
            let token = createEntity(actualCard: "CS2_101t", cardType: "MINION", controller: 1, zone: "PLAY", pos: nextBoardPos(1), hidden: false, tags: tags)
            return token
        }
        return nil
    }

    func buffAttack(_ e: Ent, delta: Int) {
        guard e.zone == "PLAY" else { return }
        let atk = (Int(e.tags["ATK"] ?? "0") ?? 0) + delta
        emitTagChange(e, "ATK", String(atk))
    }

    func restoreAttack(_ e: Ent, to value: Int) {
        guard e.zone == "PLAY" else { return }
        emitTagChange(e, "ATK", String(value))
    }

    func buff(_ e: Ent, atk: Int, health: Int) {
        guard e.zone == "PLAY" else { return }
        let newAtk = (Int(e.tags["ATK"] ?? "0") ?? 0) + atk
        let newMax = (Int(e.tags["HEALTH"] ?? "0") ?? 0) + health
        emitTagChange(e, "ATK", String(newAtk))
        emitTagChange(e, "HEALTH", String(newMax))
    }

    func attack(_ attacker: Ent, into defender: Ent) {
        guard attacker.zone == "PLAY", defender.zone == "PLAY" else {
            errors.append("attack: entity not in play (\(attacker.id) -> \(defender.id))")
            return
        }
        if attacker.tags["EXHAUSTED"] == "1" {
            errors.append("attack: attacker \(attacker.actualCard ?? "?") (\(attacker.id)) is exhausted")
        }
        let atkA = Int(attacker.tags["ATK"] ?? "0") ?? 0
        let atkD = Int(defender.tags["ATK"] ?? "0") ?? 0
        emitTagChange(attacker, "EXHAUSTED", "1")
        dealMinionDamage(defender, atkA)
        dealMinionDamage(attacker, atkD)
    }

    func dealMinionDamage(_ target: Ent, _ amount: Int) {
        guard target.zone == "PLAY", amount > 0 else { return }
        if target.tags["DIVINE_SHIELD"] == "1" {
            emitTagChange(target, "DIVINE_SHIELD", "0")
            return
        }
        let dmg = (Int(target.tags["DAMAGE"] ?? "0") ?? 0) + amount
        emitTagChange(target, "DAMAGE", String(dmg))
        let maxHP = Int(target.tags["HEALTH"] ?? "0") ?? 0
        if maxHP - dmg <= 0 {
            moveCard(target, to: "GRAVEYARD", pos: 0)
        }
    }

    func attackHero(_ attacker: Ent) {
        guard attacker.zone == "PLAY" else {
            errors.append("attackHero: attacker not in play")
            return
        }
        if attacker.tags["EXHAUSTED"] == "1" {
            errors.append("attackHero: attacker \(attacker.actualCard ?? "?") (\(attacker.id)) is exhausted")
        }
        let atk = Int(attacker.tags["ATK"] ?? "0") ?? 0
        emitTagChange(attacker, "EXHAUSTED", "1")
        dealHeroDamage(player: attacker.controller == 1 ? 2 : 1, amount: atk)
    }

    func dealHeroDamage(player p: Int, amount: Int) {
        guard amount > 0, let hero = heroEnt(p) else { return }
        let dmg = (Int(hero.tags["DAMAGE"] ?? "0") ?? 0) + amount
        emitTagChange(hero, "DAMAGE", String(dmg))
    }

    func finishGame(localWins: Bool) {
        setPlayerTag(localWins ? 2 : 1, "PLAYSTATE", localWins ? "LOST" : "WON")
        setPlayerTag(localWins ? 1 : 2, "PLAYSTATE", localWins ? "WON" : "LOST")
        emitGameTag("STATE", "COMPLETE")
    }
}
