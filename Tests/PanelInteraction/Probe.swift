import AppKit
import QuartzCore
@testable import stonedeck

/// 独立测试进程，只向自身窗口分发事件。耗时是事件处理时间，不包含合成与屏幕刷新。
@main @MainActor
struct PanelInteractionProbe {
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        checkBattlegrounds()
        checkBattlegroundsSession()
        checkRealBattlegroundsLog()
        let model = AppModel(preview: true)
        for collapsed in [false, true] {
            model.globalEffectsPanelMinimized = collapsed
            model.combatStatsPanelMinimized = collapsed
            func controllers() -> [AnyObject] {
                var list: [AnyObject] = [GlobalEffectsPanelController(model: model),
                                         CombatStatsPanelController(model: model)]
                if !collapsed {
                    list.append(OverlayWindowController(model: model))
                    list.append(BattlegroundsPoolController(model: model))
                }
                return list
            }
            let first = controllers()
            let panels = windows(first)
            precondition(panels.count == (collapsed ? 2 : 5))
            for panel in panels { exercise(panel, collapsed: collapsed) }
            let second = controllers()
            let restored = windows(second)
            precondition(restored.count == panels.count)
            for (current, old) in zip(restored, panels) {
                precondition(current.title == old.title && current.frame.origin == old.frame.origin)
            }
            withExtendedLifetime((first, second)) {}
        }
        print("PASS movement, event coalescing, release and restoration")
    }

    static func checkBattlegrounds() {
        let model = AppModel(preview: true)
        model.overlayEnabled = true
        model.autoShowPool = true
        func feed(_ seconds: Int, _ lines: String...) {
            model.process(lines: lines.map { "D 10:00:\(seconds).0000000 GameState.DebugPrintPower() - " + $0 })
        }
        feed(10, "CREATE_GAME", "GameEntity EntityID=1", "GameType=GT_BATTLEGROUNDS")
        precondition(model.battlegroundsActive && model.poolPanelOpen && !model.overlayShouldShow && model.snapshot == nil)
        model.poolPanelOpen = false
        feed(11, "TAG_CHANGE Entity=GameEntity tag=TURN value=1")
        precondition(model.battlegroundsActive && !model.poolPanelOpen)
        feed(12, "CREATE_GAME", "GameEntity EntityID=1", "GameType=GT_BATTLEGROUNDS_DUO")
        precondition(model.poolPanelOpen)
        feed(13, "TAG_CHANGE Entity=GameEntity tag=STATE value=COMPLETE")
        precondition(!model.battlegroundsActive && !model.poolPanelOpen && !model.overlayShouldShow)
        model.autoShowPool = false
        feed(14, "CREATE_GAME", "GameType=GT_BATTLEGROUNDS")
        precondition(model.battlegroundsActive && !model.poolPanelOpen)
        feed(15, "CREATE_GAME", "GameType=GT_RANKED")
        precondition(!model.battlegroundsActive && !model.poolPanelOpen)
        print("PASS battlegrounds start, dismiss, next game, completion, preferences and mode switch")
    }

    /// 048 接线：AppModel 的 process(lines:) 把战棋日志传给会话追踪器，
    /// 并在战斗中清掉悬停名次（排行榜在战斗时隐藏）。
    static func checkBattlegroundsSession() {
        let model = AppModel(preview: true)
        func feed(_ seconds: Int, _ lines: String...) {
            model.process(lines: lines.map { "D 10:00:\(seconds).0000000 GameState.DebugPrintPower() - " + $0 })
        }
        feed(20, "CREATE_GAME", "GameType=GT_BATTLEGROUNDS", "GameEntity EntityID=1",
             "Player EntityID=2 PlayerID=8 GameAccountId=[hi=1 lo=2]",
             "Player EntityID=3 PlayerID=16 GameAccountId=[hi=0 lo=0]")
        for seat in 1...8 {
            feed(20, "FULL_ENTITY - Creating ID=\(100 + seat) CardID=HERO_\(seat)",
                 "tag=CONTROLLER value=\(seat == 8 ? 8 : 16)",
                 "tag=CARDTYPE value=HERO", "tag=PLAYER_ID value=\(seat)",
                 "tag=PLAYER_LEADERBOARD_PLACE value=\(seat)", "tag=HEALTH value=30")
        }
        feed(20, "TAG_CHANGE Entity=GameEntity tag=TURN value=1")
        feed(20, "TAG_CHANGE Entity=[entityName=h8 id=108 zone=PLAY zonePos=0 cardId=HERO_8 player=8] tag=NEXT_OPPONENT_PLAYER_ID value=4")
        precondition(model.battlegroundsSession?.lobbyReady == true)
        precondition(model.battlegroundsSession?.player(atPlace: 4)?.lastBoard == nil)
        feed(21, "FULL_ENTITY - Creating ID=200 CardID=BG37_238", "tag=CONTROLLER value=8",
             "tag=CARDTYPE value=MINION", "tag=ZONE value=PLAY", "tag=ZONE_POSITION value=1",
             "tag=ATK value=2", "tag=HEALTH value=2")
        feed(22, "TAG_CHANGE Entity=GameEntity tag=BACON_IN_COMBAT_PHASE value=1")
        feed(22, "TAG_CHANGE Entity=GameEntity tag=TURN value=2")
        feed(22, "FULL_ENTITY - Creating ID=300 CardID=BG26_800", "tag=CONTROLLER value=16",
             "tag=CARDTYPE value=MINION", "tag=ZONE value=PLAY", "tag=ZONE_POSITION value=1",
             "tag=ATK value=4", "tag=HEALTH value=2")
        feed(22, "BLOCK_START BlockType=ATTACK Entity=[entityName=x id=300 zone=PLAY zonePos=1 cardId=BG26_800 player=16] EffectCardId=x")
        precondition(model.battlegroundsSession?.inCombat == true)
        let board = model.battlegroundsSession?.player(atPlace: 4)?.lastBoard
        precondition(board?.round == 1 && board?.units.count == 1 && board?.units.first?.cardID == "BG26_800")
        precondition(model.battlegroundsSession?.localBoard?.units.first?.cardID == "BG37_238")
        // 手动拔线：开关默认关闭；开启后只在战斗阶段可拔、每轮一次
        precondition(model.manualDisconnectBlockReason != nil)
        model.manualDisconnectEnabled = true
        precondition(model.manualDisconnectBlockReason == nil)
        model.requestManualDisconnect()
        precondition(model.manualDisconnectArmedRound == 1)
        precondition(model.manualDisconnectBlockReason == "本轮已尝试过")
        model.requestManualDisconnect()
        precondition(model.manualDisconnectArmedRound == 1)
        model.manualDisconnectEnabled = false
        precondition(model.manualDisconnectArmedRound == nil)
        // 战斗中悬停名次被清空
        model.battlegroundsHoverPlace = 4
        feed(23, "TAG_CHANGE Entity=GameEntity tag=TURN value=2")
        precondition(model.battlegroundsHoverPlace == nil)
        feed(23, "TAG_CHANGE Entity=GameEntity tag=BACON_IN_COMBAT_PHASE value=0")
        precondition(model.battlegroundsSession?.inCombat == false)
        // 下一局清空
        feed(24, "CREATE_GAME", "GameType=GT_RANKED")
        precondition(model.battlegroundsSession == nil && !model.battlegroundsActive)
        print("PASS battlegrounds session wiring and hover reset")
    }

    /// 仅本机验证：用真实战棋日志跑 AppModel 的完整分流（日志不入库）。
    static func checkRealBattlegroundsLog() {
        guard let path = ProcessInfo.processInfo.environment["STONEDECK_BG_REAL_LOG"], !path.isEmpty,
              let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
            .filter { $0.contains("GameState.") && ($0.contains("DebugPrintPower()") || $0.contains("DebugPrintGame()")) }
        let model = AppModel(preview: true)
        var index = 0
        while index < lines.count {
            let end = min(lines.count, index + 500)
            model.process(lines: Array(lines[index..<end]))
            index = end
        }
        guard let session = model.battlegroundsSession else {
            preconditionFailure("真实战棋日志没有产出会话")
        }
        precondition(session.combatCount >= 1)
        precondition(session.players.count == 8 && session.lobbyReady)
        precondition(session.rounds.count == session.combatCount)
        precondition(session.players.contains { $0.lastBoard != nil })
        precondition(session.players.contains { $0.isLocal })
        precondition(session.rounds.allSatisfy { $0.opponentHeroCardID.isEmpty == false })
        print("PASS real battlegrounds log through AppModel: combats \(session.combatCount), rounds \(session.rounds.count), round \(session.round), boards \(session.players.filter { $0.lastBoard != nil }.count)")
    }

    static func windows(_ controllers: [AnyObject]) -> [TrackerPanel] {
        controllers.flatMap { controller in
            Mirror(reflecting: controller).children.compactMap { $0.value as? TrackerPanel }
        }
    }

    static func exercise(_ panel: TrackerPanel, collapsed: Bool) {
        panel.center()
        panel.alphaValue = 0.01
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        panel.contentView!.layoutSubtreeIfNeeded()
        let start = panel.frame
        func send(_ type: NSEvent.EventType, _ dx: CGFloat) {
            let point = CGPoint(x: start.minX + 46 + dx, y: start.maxY - 16)
            let event = NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: point),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
        }
        send(.leftMouseDown, 0)
        for dx: CGFloat in [-32, -82, 20, 63] {
            send(.leftMouseDragged, dx)
            let goal = start.offsetBy(dx: dx, dy: 0)
            let deadline = Date().addingTimeInterval(0.5)
            while panel.frame != goal && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(panel.frame == goal)
        }
        var samples: [Double] = []
        for i in 0..<600 {
            let t = CACurrentMediaTime()
            send(.leftMouseDragged, CGFloat(i % 100 - 50))
            samples.append((CACurrentMediaTime() - t) * 1000)
        }
        precondition(panel.frame == start.offsetBy(dx: 63, dy: 0))
        send(.leftMouseUp, 35)
        precondition(!panel.resizing && !PanelResizeHandleView.interactionActive)
        precondition(panel.frame == start.offsetBy(dx: 35, dy: 0))
        samples.sort()
        print(panel.title, collapsed ? "收起" : "展开", "p95/max ms", samples[569], samples[599])
    }
}
