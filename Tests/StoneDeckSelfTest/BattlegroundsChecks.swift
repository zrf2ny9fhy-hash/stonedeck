import Foundation
import CoreGraphics
@testable import StoneDeckCore

enum BattlegroundsChecks {
    private static func line(_ time: String, _ body: String) -> String {
        "D \(time) GameState.DebugPrintPower() - \(body)"
    }

    private static func fullEntity(_ id: Int, _ card: String, _ tags: [(String, String)]) -> [String] {
        var out = [line("10:00:00.0000000", "FULL_ENTITY - Creating ID=\(id) CardID=\(card)")]
        out += tags.map { line("10:00:00.0000000", "    tag=\($0.0) value=\($0.1)") }
        return out
    }

    private static func heroBracket(_ id: Int, zone: String = "SETASIDE", card: String = "") -> String {
        "[entityName=h\(id) id=\(id) zone=\(zone) zonePos=0 cardId=\(card) player=16]"
    }

    /// 合成一局：8 名大厅玩家、两次交手、排名/血量/升星变化、从未交手的玩家。
    static func sessionTracker() {
        var lines: [String] = []
        lines.append(line("10:00:00.0000000", "CREATE_GAME"))
        lines.append(line("10:00:00.0000000", "    GameEntity EntityID=1"))
        lines.append(line("10:00:00.0000000", "    Player EntityID=2 PlayerID=8 GameAccountId=[hi=123 lo=456]"))
        lines.append(line("10:00:00.0000000", "    Player EntityID=3 PlayerID=16 GameAccountId=[hi=0 lo=0]"))
        for seat in 1...8 {
            lines += fullEntity(100 + seat, "HERO_\(seat)", [
                ("CONTROLLER", seat == 8 ? "8" : "16"), ("CARDTYPE", "HERO"),
                ("PLAYER_ID", "\(seat)"), ("PLAYER_LEADERBOARD_PLACE", "\(seat)"),
                ("HEALTH", "30"), ("ARMOR", "0"), ("PLAYER_TECH_LEVEL", "1"),
                ("ZONE", seat == 8 ? "PLAY" : "SETASIDE")
            ])
        }
        lines.append(line("10:00:00.0000000", "TAG_CHANGE Entity=GameEntity tag=TURN value=1"))
        lines.append(line("10:00:00.0000000",
            "TAG_CHANGE Entity=[entityName=h108 id=108 zone=PLAY zonePos=0 cardId=HERO_8 player=8] tag=NEXT_OPPONENT_PLAYER_ID value=4"))
        // 第一家本地阵容：一名随从（zonePos > 0）
        lines += fullEntity(200, "BG37_238", [
            ("CONTROLLER", "8"), ("CARDTYPE", "MINION"), ("ZONE", "PLAY"), ("ZONE_POSITION", "1"),
            ("ATK", "2"), ("HEALTH", "2"), ("TECH_LEVEL", "1"), ("TAUNT", "1")
        ])
        // 第 1 轮战斗，对手是 seat 4，对手在开战时新建 2 个随从实体。
        lines.append(line("10:00:01.0000000", "TAG_CHANGE Entity=GameEntity tag=BACON_IN_COMBAT_PHASE value=1"))
        lines.append(line("10:00:01.0000000", "TAG_CHANGE Entity=GameEntity tag=TURN value=2"))
        lines += fullEntity(300, "BG26_800", [
            ("CONTROLLER", "16"), ("CARDTYPE", "MINION"), ("ZONE", "PLAY"), ("ZONE_POSITION", "1"),
            ("ATK", "4"), ("HEALTH", "1"), ("TECH_LEVEL", "2"), ("PREMIUM", "1")
        ])
        lines += fullEntity(301, "BG26_146", [
            ("CONTROLLER", "16"), ("CARDTYPE", "MINION"), ("ZONE", "PLAY"), ("ZONE_POSITION", "2"),
            ("ATK", "2"), ("HEALTH", "2"), ("TECH_LEVEL", "1"), ("DIVINE_SHIELD", "1")
        ])
        lines.append(line("10:00:01.0000000",
            "BLOCK_START BlockType=ATTACK Entity=[entityName=x id=300 zone=PLAY zonePos=1 cardId=BG26_800 player=16] EffectCardId=x"))
        lines.append(line("10:00:01.0000000", "TAG_CHANGE Entity=GameEntity tag=BACON_IN_COMBAT_PHASE value=0"))
        lines.append(line("10:00:02.0000000", "TAG_CHANGE Entity=GameEntity tag=TURN value=3"))
        // 战斗后受伤、下次对手、升星
        lines.append(line("10:00:02.0000000",
            "TAG_CHANGE Entity=[entityName=h104 id=104 zone=SETASIDE zonePos=0 cardId=HERO_4 player=16] tag=DAMAGE value=7"))
        lines.append(line("10:00:02.0000000", "TAG_CHANGE Entity=108 tag=NEXT_OPPONENT_PLAYER_ID value=2"))
        lines.append(line("10:00:02.0000000",
            "TAG_CHANGE Entity=[entityName=h108 id=108 zone=PLAY zonePos=0 cardId=HERO_8 player=8] tag=PLAYER_TECH_LEVEL value=2"))
        lines.append(line("10:00:02.0000000",
            "TAG_CHANGE Entity=[entityName=h104 id=104 zone=SETASIDE zonePos=0 cardId=HERO_4 player=16] tag=PLAYER_LEADERBOARD_PLACE value=2"))
        lines.append(line("10:00:02.0000000",
            "TAG_CHANGE Entity=[entityName=h102 id=102 zone=SETASIDE zonePos=0 cardId=HERO_2 player=16] tag=PLAYER_LEADERBOARD_PLACE value=4"))
        // 第 2 轮战斗：对手 seat 2。这次对手没有随从（空场 ≠ 未交手）。
        lines.append(line("10:00:03.0000000", "TAG_CHANGE Entity=GameEntity tag=BACON_IN_COMBAT_PHASE value=1"))
        lines.append(line("10:00:03.0000000", "TAG_CHANGE Entity=GameEntity tag=TURN value=4"))
        lines.append(line("10:00:03.0000000",
            "BLOCK_START BlockType=ATTACK Entity=[entityName=h108 id=108 zone=PLAY zonePos=0 cardId=HERO_8 player=8] EffectCardId=x"))

        let tracker = BattlegroundsLogTracker()
        var state: BGSessionState?
        for l in lines { state = tracker.feed([l]) }
        guard let state else { fail("战棋追踪器没有输出状态"); return }
        expect(state.localPlayerID == 8)
        expect(state.round == 2)
        expect(state.inCombat)
        expect(state.combatCount == 2)
        expect(state.players.count == 8)
        expect(state.players.map(\.place) == Array(1...8))
        expect(state.players.first { $0.playerID == 8 }?.isLocal == true)
        // seat 4: 第 1 轮被看到 2 名随从
        let seat4 = state.player(seat: 4)
        expect(seat4?.lastBoard?.round == 1)
        expect(seat4?.lastBoard?.units.count == 2)
        expect(seat4?.lastBoard?.units.first?.cardID == "BG26_800")
        expect(seat4?.lastBoard?.units.first?.golden == true)
        expect(seat4?.lastBoard?.units.first?.tier == 2)
        expect(seat4?.lastBoard?.units.last?.divineShield == true)
        expect(seat4?.health == 23) // 30 - DAMAGE 7
        expect(seat4?.place == 2)   // 排名变化后跟着更新
        // seat 2: 第 2 轮交手，空场也需有快照（区别于从未交手）
        let seat2 = state.player(seat: 2)
        expect(seat2?.lastBoard?.round == 2)
        expect(seat2?.lastBoard?.units.isEmpty == true)
        // seat 1: 从未交手
        expect(state.player(seat: 1)?.lastBoard == nil)
        expect(state.player(seat: 1)?.place == 1)
        // 本地阵容与升星
        expect(state.localBoard?.round == 2)
        expect(state.localBoard?.units.first?.cardID == "BG37_238")
        expect(state.player(seat: 8)?.latestUpgradeRound == 2)
        // 每轮交手时间轴
        expect(state.rounds.count == 2)
        expect(state.rounds[0].round == 1 && state.rounds[0].opponentSeat == 4)
        expect(state.rounds[0].opponentHeroCardID == "HERO_4")
        expect(state.rounds[0].localUnits.map(\.cardID) == ["BG37_238"])
        expect(state.rounds[0].opponentUnits.map(\.cardID) == ["BG26_800", "BG26_146"])
        expect(state.rounds[1].round == 2 && state.rounds[1].opponentSeat == 2)
        expect(state.rounds[1].opponentUnits.isEmpty)
        // 再次喂入同一批（模拟日志重读）不会叠加计数
        _ = tracker.feed(lines)
        expect(tracker.state?.combatCount == 2)
        expect(tracker.state?.rounds.count == 2)
        expect(tracker.state?.localBoard?.units.count == 1)
        // 新局清理
        _ = tracker.feed([line("10:10:00.0000000", "CREATE_GAME")])
        expect(tracker.state?.players.isEmpty == true)
        expect(tracker.state?.combatCount == 0)
    }

    static func hoverGeometry() {
        let frame = CGRect(x: 100, y: 50, width: 1920, height: 1080)
        let w = frame.width
        _ = w
        // 8 行都能命中且互不重叠
        for place in 1...8 {
            let y = BattlegroundsLeaderboardHitTest.rowCenterY(place: place, frame: frame)
            let point = CGPoint(x: frame.minX + 10, y: y)
            expect(BattlegroundsLeaderboardHitTest.place(point: point, frame: frame) == place)
        }
        // 鼠标在棋盘中央/右侧不触发
        expect(BattlegroundsLeaderboardHitTest.place(point: CGPoint(x: frame.midX, y: frame.midY), frame: frame) == nil)
        expect(BattlegroundsLeaderboardHitTest.place(point: CGPoint(x: frame.minX + 10, y: frame.minY + 5), frame: frame) == nil)
        expect(BattlegroundsLeaderboardHitTest.place(point: CGPoint(x: frame.minX + 10, y: frame.maxY - 5), frame: frame) == nil)
        // 窗口缩放时按高度等比缩放（不按宽度）
        let small = CGRect(x: 0, y: 0, width: 1280, height: 720)
        let y = BattlegroundsLeaderboardHitTest.rowCenterY(place: 3, frame: small)
        expect(BattlegroundsLeaderboardHitTest.place(point: CGPoint(x: 5, y: y), frame: small) == 3)
    }

    /// 用本机真实战棋日志验证（仅当设置 STONEDECK_BG_REAL_LOG 时执行，不入库）。
    static func realLogCheck() {
        guard let path = ProcessInfo.processInfo.environment["STONEDECK_BG_REAL_LOG"], !path.isEmpty else { return }
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("读不到战棋日志"); return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let tracker = BattlegroundsLogTracker()
        var state: BGSessionState?
        for line in lines where line.contains("GameState.DebugPrintPower()") {
            state = tracker.feed([line])
        }
        guard let state else { fail("真实战棋日志没产出状态"); return }
        expect(state.combatCount >= 1)
        expect(state.rounds.count == state.combatCount)
        expect(state.players.count == 8)
        expect(state.players.allSatisfy { (1...8).contains($0.place) })
        expect(state.players.filter { $0.lastBoard != nil }.count >= 1)
        if let s = ProcessInfo.processInfo.environment["STONEDECK_BG_DUMP"] {
            var out = "round \(state.round) combat \(state.combatCount) local \(state.localPlayerID ?? -1) next \(state.nextOpponentID ?? -1) last \(state.lastOpponentID ?? -1)\n"
            for p in state.players.sorted(by: { $0.place < $1.place }) {
                out += "#\(p.place) seat\(p.playerID) \(p.heroCardID) hp\(p.health) armor\(p.armor) tier\(p.tavernTier) boardR\(p.lastBoard?.round ?? -1) units\(p.lastBoard?.units.count ?? -1)\n"
            }
            try? out.write(toFile: s, atomically: true, encoding: .utf8)
        }
    }
}
