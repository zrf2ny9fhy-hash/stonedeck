import AppKit
import SwiftUI
import StoneDeckCore

/// 离屏渲染工具：
///   stonedeck --snapshot <目录>     渲染悬浮窗各状态（左右面板 + 合成图上屏效果）与控制台预览 PNG
///   stonedeck --render-icon <文件>  渲染 1024×1024 应用图标 PNG
@MainActor
enum SnapshotRenderer {

    static func run(outputDir: String) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        let dir = URL(fileURLWithPath: outputDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let script = DemoScript.standard()
        let parser = PowerLogParser()
        var snaps: [Int: GameSnapshot] = [:]
        for (index, step) in script.steps.enumerated() {
            parser.feed(step.lines)
            if let snap = parser.snapshot() { snaps[index] = snap }
        }

        // 换牌阶段中间态：发牌与换牌已读取，但还没进入第 1 回合
        var mulliganSnap: GameSnapshot?
        do {
            let mulliganParser = PowerLogParser()
            mulliganParser.feed(script.steps[0].lines)
            let partial = script.steps[1].lines.filter { !$0.contains("tag=STEP value=MAIN_READY") && !$0.contains("tag=CURRENT_PLAYER") }
            mulliganParser.feed(partial)
            mulliganSnap = mulliganParser.snapshot()
        }

        // 预热卡图（下载 / 读取本地缓存），保证离屏渲染时行内配图已就绪；离线时等待超时后按无图渲染
        var artIDs = script.deck.cards.map(\.cardID)
        for snap in snaps.values { artIDs.append(contentsOf: CardArtStore.cardIDs(in: snap)) }
        if let m = mulliganSnap { artIDs.append(contentsOf: CardArtStore.cardIDs(in: m)) }
        CardArtStore.shared.prefetchAndWait(artIDs)

        let overlayModel = AppModel(preview: true)
        let width = TrackerTheme.width
        let previewTitle = "报告骑"

        // 预览用历史战绩：胜负分布与演示样例一致（套牌 14-6 / 各职业对阵），让统计表截图与真实对局同构
        let previewHistory: [MatchRecord] = {
            let demo = DeckWinStats.demo(deckName: previewTitle)
            var out: [MatchRecord] = []
            var t: TimeInterval = 0
            let base = Date().addingTimeInterval(-86_400)
            for m in demo.matchups {
                for r in m.recent {
                    t += 600
                    out.append(MatchRecord(
                        date: base.addingTimeInterval(t),
                        deckName: previewTitle,
                        heroClassRaw: "PALADIN",
                        opponentClassRaw: m.heroClass.rawValue,
                        resultRaw: r.rawValue,
                        turns: 12
                    ))
                }
            }
            return out
        }()

        func show(_ snap: GameSnapshot?, title: String) {
            overlayModel.setPreviewState(
                snapshot: snap,
                deckTitle: title,
                decks: [script.deck],
                history: previewHistory,
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false
            )
            overlayModel.autoDetectedDeckID = snap == nil ? nil : script.deck.id
            overlayModel.autoDetectedMatchedCount = 30
            overlayModel.autoDetectedEvidenceCount = 30
            overlayModel.setPreviewGameRankPosition(RankPosition(league: .diamond, tier: 3))
        }

        func renderPanels(_ prefix: String) {
            let oppView = TrackerPanelView(model: overlayModel, side: .opponent)
            let locView = TrackerPanelView(model: overlayModel, side: .local)
            let hOpp = fittingHeight(oppView, width: width)
            let hLoc = fittingHeight(locView, width: width)
            render(oppView, size: CGSize(width: width, height: hOpp), name: "\(prefix)_opponent", dir: dir)
            render(locView, size: CGSize(width: width, height: hLoc), name: "\(prefix)_local", dir: dir)
            // 左右同屏效果（模拟 16:9 桌面上的两栏布局）
            let compHeight = min(max(max(hOpp, hLoc) + 52, 520), 1000)
            let stage = DuoStageView(left: AnyView(oppView), right: AnyView(locView))
            render(stage, size: CGSize(width: 1200, height: compHeight), name: "\(prefix)_duo", dir: dir)
        }

        // 换牌阶段
        show(mulliganSnap, title: previewTitle)
        renderPanels("overlay_mulligan")

        // 第 7 回合结束：法术反制触发
        if let snap = snaps[8] {
            show(snap, title: previewTitle)
            renderPanels("overlay_turn7")
        }

        // 第 13 回合：王者祝福后的军需官、列王守卫、新兵
        if let snap = snaps[14] {
            show(snap, title: previewTitle)
            renderPanels("overlay_turn13")
            // T06/T07 覆盖层预览：对手手牌入手回合 + 双方随从入场顺序（叠加到炉石窗口画面的透明层）。
            render(BoardHandOverlayView(model: overlayModel), size: CGSize(width: 1600, height: 900), name: "overlay_board_hand", dir: dir)
            overlayModel.compactPanels = ["opponent", "local"]
            renderPanels("compact")
            let preview = TrackerPanelView(model: overlayModel, side: .local, focus: .deck, draws: 3)
            render(preview, size: CGSize(width: width, height: fittingHeight(preview, width: width)), name: "compact_odds", dir: dir)
            let search = TrackerPanelView(model: overlayModel, side: .local, focus: .deck, draws: 3, searching: true, query: "银")
            render(search, size: CGSize(width: width, height: fittingHeight(search, width: width)), name: "compact_search", dir: dir)
            overlayModel.compactPanels = []
            // 最小化后的 Firestone 同款 80×80 火焰小图标
            overlayModel.minimizedPanels = ["local"]
            render(TrackerPanelView(model: overlayModel, side: .local), size: CGSize(width: 80, height: 80), name: "overlay_widget_local", dir: dir)
            overlayModel.minimizedPanels = ["opponent"]
            render(TrackerPanelView(model: overlayModel, side: .opponent), size: CGSize(width: 80, height: 80), name: "overlay_widget_opponent", dir: dir)
            overlayModel.minimizedPanels = []
            render(CombatClockDetails(snapshot: snap, date: snap.lastEventAt ?? Date()), size: CGSize(width: 202, height: 72), name: "combat_clock", dir: dir)
            for (name, side, focus) in [("deck", TrackerSide.local, TrackerFocus.deck),
                                        ("hand", .local, .hand), ("board", .local, .board),
                                        ("log", .opponent, .log)] {
                let view = TrackerPanelView(model: overlayModel, side: side, focus: focus)
                render(view, size: CGSize(width: width, height: fittingHeight(view, width: width)),
                       name: "combat_" + name, dir: dir)
            }
            let filteredDeck = TrackerPanelView(model: overlayModel, side: .local, focus: .deck, initialMana: 2)
            render(filteredDeck, size: CGSize(width: width, height: fittingHeight(filteredDeck, width: width)),
                   name: "combat_filtered", dir: dir)
            let summary = TrackerPanelView(model: overlayModel, side: .local, focus: .hand, expandedStats: true)
            render(summary, size: CGSize(width: width, height: fittingHeight(summary, width: width)),
                   name: "combat_stats", dir: dir)
            overlayModel.overlayPanelSizes["local"] = CGSize(width: 200, height: 300)
            render(TrackerPanelView(model: overlayModel, side: .local), size: CGSize(width: 200, height: 300),
                   name: "combat_narrow", dir: dir)
            overlayModel.overlayPanelSizes["local"] = nil
            overlayModel.overlayPanelSizes["opponent"] = CGSize(width: 200, height: 300)
            render(TrackerPanelView(model: overlayModel, side: .opponent), size: CGSize(width: 200, height: 300),
                   name: "combat_narrow_opponent", dir: dir)
            overlayModel.overlayPanelSizes["opponent"] = nil
        }

        // 终局结算
        if let snap = snaps[22] {
            show(snap, title: previewTitle)
            renderPanels("overlay_recap")
        }

        // 演示模式（标题栏带「演示」标记、标题为演示卡组）
        if let snap = snaps[14] {
            overlayModel.setPreviewState(
                snapshot: snap,
                deckTitle: previewTitle,
                decks: [],
                history: [],
                logStatus: .demo,
                logConfigEnabled: true,
                isDemo: true
            )
            let oppView = TrackerPanelView(model: overlayModel, side: .opponent)
            let locView = TrackerPanelView(model: overlayModel, side: .local)
            let hOpp = fittingHeight(oppView, width: width)
            let hLoc = fittingHeight(locView, width: width)
            let compHeight = min(max(max(hOpp, hLoc) + 52, 520), 1000)
            let stage = DuoStageView(left: AnyView(oppView), right: AnyView(locView))
            render(stage, size: CGSize(width: 1200, height: compHeight), name: "overlay_demo_duo", dir: dir)
        }

        // 悬停高亮 + 抽牌渐显预览：高亮当前手牌，其他牌压暗，刚抽到的牌渐显。
        if let snap = snaps[14], let hand = snap.hand.first {
            show(snap, title: previewTitle)
            overlayModel.hoveredGameCardID = hand.cardID
            overlayModel.hoveredGameCardName = hand.name
            overlayModel.recentlyDrawnHandIDs = [hand.id]
            let localView = TrackerPanelView(model: overlayModel, side: .local)
            let height = fittingHeight(localView, width: width)
            render(localView, size: CGSize(width: width, height: height), name: "overlay_hover_draw", dir: dir)
        }

        // 语义单向联动预览：喉魔异教徒（所有法术法力值消耗+1）→ 牌库中的法术牌高亮，随从/武器压暗。
        if let snap = snaps[14] {
            show(snap, title: previewTitle)
            overlayModel.hoveredGameCardID = "BE_729"
            overlayModel.hoveredGameCardName = "喉魔异教徒"
            let localView = TrackerPanelView(model: overlayModel, side: .local)
            let height = fittingHeight(localView, width: width)
            render(localView, size: CGSize(width: width, height: height), name: "overlay_semantic_oneway", dir: dir)
        }

        // A13 对手牌表预览：左侧对手面板按手动导入的牌表显示剩余（扣除已打出/揭示的牌），标题栏带「已导入牌表」徽章
        if let snap = snaps[14] {
            let plan = OpponentDeckPlan(name: "手动导入 · 对手法师牌表", heroClassRaw: "MAGE", cards: DemoScript.opponentDeckCardCounts)
            overlayModel.setPreviewState(
                snapshot: snap,
                deckTitle: previewTitle,
                decks: [script.deck],
                history: previewHistory,
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false,
                opponentPlan: plan
            )
            overlayModel.autoDetectedDeckID = script.deck.id
            overlayModel.autoDetectedMatchedCount = 30
            overlayModel.autoDetectedEvidenceCount = 30
            let oppView = TrackerPanelView(model: overlayModel, side: .opponent)
            let hOpp = fittingHeight(oppView, width: width)
            render(oppView, size: CGSize(width: width, height: hOpp), name: "overlay_opponent_plan", dir: dir)

            // 用户手动拖动尺寸后的布局（内容填满窗口、滚动视口随实测高度收放）
            overlayModel.overlayPanelSizes["opponent"] = CGSize(width: 280, height: 420)
            let resized = TrackerPanelView(model: overlayModel, side: .opponent)
            render(resized, size: CGSize(width: 280, height: 420), name: "overlay_opponent_plan_resized", dir: dir)
            overlayModel.overlayPanelSizes.removeAll()
        }

        // 卡牌详情（悬停浮窗）预览：完整卡牌大图 + 衍生牌 / 生成来源，按模式筛选
        CardArtStore.shared.prefetchRendersAndWait(["CORE_GVG_061", "CS2_101t", "TIME_020", "EDR_270"])
        for (cardID, mode, name) in [
            ("CORE_GVG_061", PlayMode.standard, "tooltip_derived_standard"),
            ("TIME_020", PlayMode.wild, "tooltip_derived_wild"),
            ("CS2_101t", PlayMode.wild, "tooltip_sources_wild"),
            ("EDR_270", PlayMode.standard, "tooltip_related_nature"),
        ] {
            guard let content = CardTooltipContent.build(cardID: cardID, mode: mode) else {
                print("tooltip 预览缺少卡牌：\(cardID)")
                continue
            }
            let related = [content.derived, content.relatedPool, content.generators].flatMap { $0.prefix(4).map(\.id) }
            CardArtStore.shared.prefetchRendersAndWait(related, timeout: 4)
            let view = CardTooltipBody(content: content)
            let height = fittingHeight(view, width: CardTooltipController.panelWidth)
            print("TOOLTIP PREVIEW \(name): \(Int(height))pt derived=\(content.derived.map(\.name)) related=\(content.relatedPool.count) hiddenRelated=\(content.hiddenRelatedPool) gens=\(content.generators.count)")
            render(view, size: CGSize(width: CardTooltipController.panelWidth, height: max(120, height)), name: name, dir: dir)
        }

        // 法力水晶样式预览（炉石 / Firestone 同款：可用 / 已用 / 过载）
        render(ManaCrystalShowcase(), size: CGSize(width: 300, height: 176), name: "mana_crystals", dir: dir)

        // 控制台预览
        let dashModel = AppModel(preview: true)
        var decks: [Deck] = [script.deck]
        if let extra = try? DecklistImporter.importDeck(from: "AAEBAZ/HAgKRvAK79wMOoQSRD+mwA7q2A9fOA633A42BBN2kBZWqBcSoBvyoBte6BtXBBtzzBgAA") {
            decks.append(extra.deck)
        }
        let now = Date()
        let reportKey = dashModel.deckKey(for: script.deck)
        func arenaRecord(_ offset: TimeInterval, _ opp: String, _ result: String, _ turns: Int, _ name: String, _ account: String) -> MatchRecord {
            let ended = now.addingTimeInterval(offset)
            return MatchRecord(
                date: ended, deckName: "牧师卡组", heroClassRaw: "PRIEST", opponentClassRaw: opp,
                resultRaw: result, turns: turns, modeRaw: PlayMode.arena.rawValue,
                deckKey: "blizzard:arena-preview", opponentName: name, opponentAccountID: account,
                gameID: "arena-example-" + account, startedAt: ended.addingTimeInterval(-900), endedAt: ended
            )
        }
        let history: [MatchRecord] = [
            MatchRecord(date: now.addingTimeInterval(-3600 * 2), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "MAGE", resultRaw: "win", turns: 21, modeRaw: PlayMode.standard.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.diamond5ToLegend.rawValue, rankPositionRaw: RankPosition(league: .diamond, tier: 2).encoded),
            MatchRecord(date: now.addingTimeInterval(-3600 * 5), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "WARLOCK", resultRaw: "loss", turns: 9, modeRaw: PlayMode.wild.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.belowDiamond5.rawValue, rankPositionRaw: RankPosition(league: .platinum, tier: 9).encoded),
            // 竞技场一轮（3 胜 2 负，当前进行中；用于竞技场战绩卡片与单轮详情预览）
            arenaRecord(-3600 * 26, "WARRIOR", "win", 14, "对手甲", "5123"),
            arenaRecord(-3600 * 27, "MAGE", "win", 17, "对手乙", "6231"),
            arenaRecord(-3600 * 28, "ROGUE", "loss", 12, "对手丙", "7345"),
            arenaRecord(-3600 * 29, "SHAMAN", "loss", 19, "对手丁", "8456"),
            arenaRecord(-3600 * 30, "HUNTER", "win", 21, "对手戊", "9567"),
            MatchRecord(date: now.addingTimeInterval(-3600 * 30), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "DRUID", resultRaw: "win", turns: 11, modeRaw: PlayMode.standard.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.legend5000To500.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 34), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "ROGUE", resultRaw: "loss", turns: 13, modeRaw: PlayMode.standard.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.legend5000To500.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 38), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "SHAMAN", resultRaw: "win", turns: 15, modeRaw: PlayMode.standard.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.legendTop500.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 42), deckName: script.deckName, heroClassRaw: "PALADIN", opponentClassRaw: "PRIEST", resultRaw: "win", turns: 17, modeRaw: PlayMode.standard.rawValue, deckKey: reportKey, rankBracketRaw: RankBracket.legend10000To5000.rawValue),
            // 另一副圣骑士卡组（用于段位卡片「职业内卡组胜率」预览）
            MatchRecord(date: now.addingTimeInterval(-3600 * 47), deckName: "报告骑 v2", heroClassRaw: "PALADIN", opponentClassRaw: "MAGE", resultRaw: "win", turns: 12, modeRaw: PlayMode.standard.rawValue, deckKey: "deck:report-v2", rankBracketRaw: RankBracket.diamond5ToLegend.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 49), deckName: "报告骑 v2", heroClassRaw: "PALADIN", opponentClassRaw: "DEMONHUNTER", resultRaw: "loss", turns: 8, modeRaw: PlayMode.standard.rawValue, deckKey: "deck:report-v2", rankBracketRaw: RankBracket.diamond5ToLegend.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 52), deckName: "报告骑 v2", heroClassRaw: "PALADIN", opponentClassRaw: "WARLOCK", resultRaw: "win", turns: 16, modeRaw: PlayMode.standard.rawValue, deckKey: "deck:report-v2", rankBracketRaw: RankBracket.legendTop500.rawValue),
            // 标准牧师卡组（用于职业筛选预览）
            MatchRecord(date: now.addingTimeInterval(-3600 * 55), deckName: "牧师卡组", heroClassRaw: "PRIEST", opponentClassRaw: "WARRIOR", resultRaw: "win", turns: 14, modeRaw: PlayMode.standard.rawValue, deckKey: "deck:priest-std", rankBracketRaw: RankBracket.diamond5ToLegend.rawValue),
            MatchRecord(date: now.addingTimeInterval(-3600 * 58), deckName: "牧师卡组", heroClassRaw: "PRIEST", opponentClassRaw: "MAGE", resultRaw: "loss", turns: 10, modeRaw: PlayMode.standard.rawValue, deckKey: "deck:priest-std", rankBracketRaw: RankBracket.belowDiamond5.rawValue),
        ]
        let dashPlan = OpponentDeckPlan(name: "对手法师牌表", heroClassRaw: "MAGE", cards: DemoScript.opponentDeckCardCounts)
        dashModel.setPreviewState(
            snapshot: snaps[14],
            deckTitle: script.deckName,
            decks: decks,
            history: history,
            logStatus: .tracking,
            logConfigEnabled: true,
            isDemo: false,
            opponentPlan: dashPlan
        )
        dashModel.setPreviewCollectionDecks(
            decks.enumerated().map { index, deck in
                CollectionDeck(
                    id: "preview-collection-\(index)",
                    name: deck.name,
                    code: deck.code ?? "",
                    cards: deck.cards,
                    heroClassRaw: deck.heroClass?.rawValue,
                    format: deck.format,
                    updatedAt: Date().addingTimeInterval(-Double(index) * 8_6400)
                )
            }
        )
        dashModel.activeDeckID = script.deck.id
        // A13：控制台「对手牌表」卡片预览（含一份生效中的牌表 + 另一份已保存的牌表）
        let savedPlan = OpponentDeckPlan(name: "上局对手战士牌表", heroClassRaw: "WARRIOR", cards: DemoScript.opponentDeckCardCounts)
        dashModel.setPreviewOpponentPlans([dashPlan, savedPlan], activeID: dashPlan.id)
        let arenaPreviewCards = decks.count > 1 ? decks[1].cards : script.deck.cards
        dashModel.setPreviewArenaDecks([
            "arena-preview": ArenaDeckRecord(
                deckID: "arena-preview", name: "牧师卡组", heroClassRaw: "PRIEST", code: nil, cards: arenaPreviewCards
            ),
        ])
        // Deckbuilder first screen uses the default Standard Mage pool; preload its tile art
        // so the off-screen screenshot can verify the thumbnails rather than just missing images.
        let builderArtIDs = CardDB.shared.collectibleCards(heroClass: .mage, standardOnly: true).prefix(28).map(\.id)
        let collectionArtIDs = CardDB.shared.collectibleCards(heroClass: .neutral, standardOnly: true).prefix(16).map(\.id)
        CardArtStore.shared.prefetchAndWait(Array(builderArtIDs + collectionArtIDs), timeout: 8)
        render(DashboardView(model: dashModel), size: CGSize(width: 960, height: 700), name: "dashboard_main", dir: dir)
        // Firestone-style navigation: every top-level page and tab gets a reproducible preview
        // so the interaction shell can be reviewed without operating the live window.
        for tab in ConstructedTab.allCases {
            render(
                DashboardView(model: dashModel, initialConstructedTab: tab),
                size: CGSize(width: 960, height: 700),
                name: "dashboard_constructed_\(tab.rawValue)", dir: dir
            )
        }
        if let snap = snaps[14], let example = ReplayRecorder().document(
            gameID: "arena-example-5123", snapshot: snap, deckName: "回放入口演示"
        ) { dashModel.replays = [example] }
        if let run = ArenaRunBuilder.build(from: dashModel.history).first {
            render(ArenaRunsCard(model: dashModel, openDeckDetail: { _ in }, expandedRun: run.id)
                .padding().background(Color(hex: 0x1A0F1E)),
                size: CGSize(width: 700, height: 420), name: "dashboard_arena_expanded", dir: dir)
        }
        for tab in ArenaTab.allCases {
            render(
                DashboardView(model: dashModel, initialSection: .arena, initialArenaTab: tab),
                size: CGSize(width: 960, height: 700),
                name: "dashboard_arena_\(tab.rawValue)", dir: dir
            )
        }
        for tab in BattlegroundsTab.allCases {
            render(
                DashboardView(
                    model: dashModel, initialSection: .battlegrounds,
                    initialBattlegroundsTab: tab
                ),
                size: CGSize(width: 960, height: 700),
                name: "dashboard_battlegrounds_\(tab.rawValue)", dir: dir
            )
        }
        dashModel.replays = history.prefix(8).enumerated().map { index, match in
            ReplayDocument(id: "preview-\(index)", startedAt: match.startedAt, endedAt: match.endedAt ?? match.date,
                           deckName: match.deckName, localHeroClassRaw: match.heroClassRaw,
                           opponentHeroClassRaw: match.opponentClassRaw, resultRaw: match.resultRaw,
                           modeRaw: match.modeRaw, savedAt: match.date, frames: dashModel.replays.first?.frames ?? [])
        }
        for section in [DashboardSection.battlegrounds, .collection, .history, .replays, .achievements, .profile, .tools] {
            render(
                DashboardView(model: dashModel, initialSection: section),
                size: CGSize(width: 960, height: 700),
                name: "dashboard_\(section.rawValue)", dir: dir
            )
        }
        let planCard = OpponentPlanCard(model: dashModel)
        render(planCard, size: CGSize(width: 600, height: max(220, fittingHeight(planCard, width: 600))), name: "opponent_plan_card", dir: dir)
        // D2：段位分段卡片预览（当前段位 + 各段位胜率）
        dashModel.selectRankPosition(RankPosition(league: .diamond, tier: 2), source: .screen)
        let rankCard = RankBracketCard(model: dashModel, openDeckDetail: { _ in }, previewClass: .paladin)
        render(rankCard, size: CGSize(width: 340, height: max(260, fittingHeight(rankCard, width: 340))), name: "rank_brackets", dir: dir)
        // 竞技场战绩卡片 + 单轮详情（套牌牌表 + 本轮对阵全职业胜率 + 详细对局记录）
        let arenaRuns = ArenaRunBuilder.build(from: dashModel.history)
        if let arenaRun = arenaRuns.first {
            let arenaCard = ArenaRunsCard(model: dashModel, openDeckDetail: { _ in })
            render(arenaCard, size: CGSize(width: 340, height: max(240, fittingHeight(arenaCard, width: 340))), name: "arena_runs", dir: dir)
            render(
                DeckDetailView(model: dashModel, target: .arenaRun(arenaRun)),
                size: CGSize(width: 960, height: 700),
                name: "deck_detail_arena",
                dir: dir
            )
            if let firstCard = arenaPreviewCards.first?.cardID {
                render(
                    DeckDetailView(model: dashModel, target: .arenaRun(arenaRun), initialSelectedCardID: firstCard),
                    size: CGSize(width: 960, height: 700),
                    name: "deck_detail_arena_card",
                    dir: dir
                )
            }
        }
        // 历史记录卡组详情（本机没有卡表）：总胜率 + 对阵全职业
        render(
            DeckDetailView(model: dashModel, target: .history(name: "报告骑 v2", key: "deck:report-v2", heroClass: .paladin)),
            size: CGSize(width: 960, height: 700),
            name: "deck_detail_history",
            dir: dir
        )
        let historyView = HistoryCard(model: dashModel)
        render(historyView, size: CGSize(width: 340, height: max(240, fittingHeight(historyView, width: 340))), name: "history_modes", dir: dir)

        // 卡组详情页预览：左侧两列卡组、右侧卡牌详情 / 对阵职业
        if let deck = decks.first {
            CardArtStore.shared.prefetchRendersAndWait(["CORE_GVG_061"])
            render(
                DeckDetailView(model: dashModel, target: .imported(deck), initialSelectedCardID: "CORE_GVG_061"),
                size: CGSize(width: 960, height: 700),
                name: "deck_detail_main",
                dir: dir
            )
            render(
                DeckDetailView(model: dashModel, target: .imported(deck)),
                size: CGSize(width: 960, height: 700),
                name: "deck_detail_matchups",
                dir: dir
            )
            // D3：版本组合并状态预览
            let key = dashModel.deckKey(for: deck)
            dashModel.setPreviewDeckVariantGroups([
                DeckVariantGroup(name: "报告骑（合并版本）", members: [
                    DeckVariantMember(key: key, name: deck.name),
                    DeckVariantMember(key: "blizzard:demo-v2", name: "报告骑 v2"),
                ])
            ])
            render(
                DeckDetailView(model: dashModel, target: .imported(deck)),
                size: CGSize(width: 960, height: 700),
                name: "deck_detail_variant",
                dir: dir
            )
            dashModel.setPreviewDeckVariantGroups([])
        }

        // 全局效果小面板预览：对战开始时效果、全局光环/本局持续、牌库变化与复制
        if let snap = makeEffectsPreviewSnapshot() {
            CardArtStore.shared.prefetchAndWait(["TIME_875t", "TIME_064", "TLC_EVENT_402", "EDR_522", "BE_EVENT_108"])
            let effectsModel = AppModel(preview: true)
            effectsModel.setPreviewState(
                snapshot: snap,
                deckTitle: "自定义 潜行者",
                decks: [],
                history: [],
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false
            )
            render(
                GlobalEffectsPanelView(model: effectsModel)
                    .frame(width: GlobalEffectsPanelMetrics.width, height: GlobalEffectsPanelMetrics.height),
                size: CGSize(width: GlobalEffectsPanelMetrics.width, height: GlobalEffectsPanelMetrics.height),
                name: "global_effects",
                dir: dir
            )
        }

        // 战斗统计小面板预览：独立计时 + 双方计数器并列 + 对手奥秘候选
        if let statsSnap = makeCombatStatsPreviewSnapshot() {
            let statsModel = AppModel(preview: true)
            statsModel.setPreviewState(
                snapshot: statsSnap,
                deckTitle: "自定义 法师",
                decks: [],
                history: [],
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false
            )
            render(
                CombatStatsPanelView(model: statsModel)
                    .frame(width: CombatStatsPanelMetrics.width, height: CombatStatsPanelMetrics.height),
                size: CGSize(width: CombatStatsPanelMetrics.width, height: CombatStatsPanelMetrics.height),
                name: "combat_stats",
                dir: dir
            )
        }

        // 控制台：首次使用（日志未开启）
        let setupModel = AppModel(preview: true)
        setupModel.setPreviewState(
            snapshot: nil,
            deckTitle: "等待对局",
            decks: [],
            history: [],
            logStatus: .waitingForLog,
            logConfigEnabled: false,
            isDemo: false
        )
        render(DashboardView(model: setupModel), size: CGSize(width: 960, height: 700), name: "dashboard_firstrun", dir: dir)

        // 牌库底分区预览：艾萨拉的卷轴把“沉没的卷轴”置于牌库底。
        if let bottomSnap = makeDeckBottomPreviewSnapshot() {
            let bottomModel = AppModel(preview: true)
            bottomModel.setPreviewState(
                snapshot: bottomSnap,
                deckTitle: "自定义 潜行者",
                decks: [],
                history: [],
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false
            )
            let view = TrackerPanelView(model: bottomModel, side: .local)
            let height = fittingHeight(view, width: TrackerTheme.width)
            render(view, size: CGSize(width: TrackerTheme.width, height: height), name: "overlay_deck_bottom", dir: dir)
        }

        // 洗入牌库预览：第三道阿古斯传送门被洗入我方牌库，应计入「牌库中」数量与列表。
        if let insertedSnap = makeInsertedPortalPreviewSnapshot() {
            let insertedModel = AppModel(preview: true)
            insertedModel.setPreviewState(
                snapshot: insertedSnap,
                deckTitle: "自定义 恶魔猎手",
                decks: [],
                history: [],
                logStatus: .tracking,
                logConfigEnabled: true,
                isDemo: false
            )
            let view = TrackerPanelView(model: insertedModel, side: .local)
            let height = fittingHeight(view, width: TrackerTheme.width)
            render(view, size: CGSize(width: TrackerTheme.width, height: height), name: "overlay_deck_inserted", dir: dir)
        }

        // 048 · 排行榜悬停的对手阵容条（合成数据，仅用于界面/验收预览）
        let bgHoverModel = AppModel(preview: true)
        let bgHoverState = makeBattlegroundsHoverPreviewState()
        bgHoverModel.setBattlegroundsPreview(bgHoverState, hoverPlace: 3)
        var bgHoverArt = bgHoverState.players.map(\.heroCardID)
        bgHoverArt += bgHoverState.players.flatMap { ($0.lastBoard?.units ?? []).map(\.cardID) }
        CardArtStore.shared.prefetchAndWait(bgHoverArt)
        render(BattlegroundsOpponentTooltipView(model: bgHoverModel),
               size: CGSize(width: 664, height: 112), name: "bg_hover_tooltip", dir: dir)

        let bgLiveModel = AppModel(preview: true)
        bgLiveModel.setBattlegroundsPreview(bgHoverState, hoverPlace: nil)
        let bgLiveCard = BGLiveMatchCard(model: bgLiveModel)
        let bgLiveHeight = max(240, fittingHeight(bgLiveCard, width: 820))
        render(bgLiveCard, size: CGSize(width: 820, height: bgLiveHeight), name: "bg_live_match", dir: dir)

        // 战棋卡池的完整卡牌详情（复用构筑模式的 CardTooltipBody）
        CardArtStore.shared.prefetchRendersAndWait(["BG37_238", "BG36_110"])
        render(BattlegroundsCardDetailView(cardID: "BG37_238", onBack: {}),
               size: CGSize(width: 310, height: 575), name: "bg_card_detail", dir: dir)
        render(BattlegroundsCardDetailView(cardID: "BG36_110", onBack: {}, initialGolden: true),
               size: CGSize(width: 310, height: 575), name: "bg_card_detail_golden", dir: dir)

        print("渲染完成：\(dir.path)")
    }

    /// 预览用的战棋大厅：悬停第 3 名（3 轮前交手见过 6 名随从），第 5 名尚未交手。
    private static func makeBattlegroundsHoverPreviewState() -> BGSessionState {
        let units = [
            BGUnit(entityID: 9001, cardID: "BG37_238", attack: 12, health: 14, tier: 3, taunt: true),
            BGUnit(entityID: 9002, cardID: "BGS_119", attack: 21, health: 9, tier: 4, divineShield: true, windfury: true),
            BGUnit(entityID: 9003, cardID: "BG25_001", attack: 8, health: 6, tier: 2, taunt: true, reborn: true),
            BGUnit(entityID: 9004, cardID: "BG37_238", attack: 9, health: 7, tier: 2, golden: true, taunt: true),
            BGUnit(entityID: 9005, cardID: "BGS_119", attack: 6, health: 11, tier: 3, divineShield: true, windfury: true),
            BGUnit(entityID: 9006, cardID: "BG25_001", attack: 5, health: 5, tier: 2, taunt: true, reborn: true)
        ]
        let heroes = ["BG34_HERO_002", "BG31_HERO_006", "BG24_HERO_100", "BG22_HERO_201",
                      "TB_BaconShop_HERO_16", "BG26_HERO_102", "BG28_HERO_400_SKIN_B", "TB_BaconShop_HERO_72"]
        var players: [BGLobbyPlayer] = []
        for i in 0..<8 {
            let place = i + 1
            var player = BGLobbyPlayer(playerID: place, heroCardID: heroes[i], place: place,
                                       health: place == 1 ? 34 : (place == 3 ? 22 : 11 + place),
                                       armor: place == 3 ? 5 : 0,
                                       tavernTier: place == 3 ? 4 : 3,
                                       isLocal: place == 8,
                                       lastBoard: nil,
                                       latestUpgradeRound: place == 3 ? 6 : nil)
            if place == 3 {
                player.lastBoard = BGBoardSnapshot(playerID: 3, round: 7, units: units)
                player.latestUpgradeRound = 6
            }
            if place == 5 {
                player.lastBoard = BGBoardSnapshot(playerID: 5, round: 4, units: [])
            }
            if place == 8 {
                player.lastBoard = BGBoardSnapshot(playerID: 8, round: 9, units: units.prefix(2).map { $0 })
            }
            players.append(player)
        }
        let rounds = [
            BGRoundRecord(round: 6, opponentSeat: 5, opponentHeroCardID: heroes[4],
                          localUnits: Array(units.prefix(2)), opponentUnits: Array(units.suffix(3))),
            BGRoundRecord(round: 8, opponentSeat: 1, opponentHeroCardID: heroes[0],
                          localUnits: Array(units.prefix(4)), opponentUnits: Array(units.dropFirst().prefix(4))),
            BGRoundRecord(round: 9, opponentSeat: 3, opponentHeroCardID: heroes[2],
                          localUnits: Array(units.prefix(3)), opponentUnits: Array(units.prefix(4)))
        ]
        return BGSessionState(token: "preview-bg-hover", round: 10, inCombat: false, ended: false,
                              localPlayerID: 8, nextOpponentID: 3, lastOpponentID: 3,
                              players: players, localBoard: nil, combatCount: 9, rounds: rounds)
    }

    // MARK: - Layout / render helpers

    /// 构造一个带对战开始时效果、全局光环、本局持续效果和复制的示例快照，用于渲染全局效果面板。
    private static func makeEffectsPreviewSnapshot() -> GameSnapshot? {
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
            line("FULL_ENTITY - Creating ID=65 CardID="),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=2"),
            line("FULL_ENTITY - Creating ID=152 CardID=TLC_EVENT_402"),
            line("    tag=ZONE value=HAND"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=WEAPON"),
            line("FULL_ENTITY - Creating ID=23 CardID=EDR_522"),
            line("    tag=ZONE value=GRAVEYARD"),
            line("    tag=CONTROLLER value=1"),
            line("TAG_CHANGE Entity=151 tag=COPIED_FROM_ENTITY_ID value=71"),
            line("TAG_CHANGE Entity=151 tag=CREATOR value=23"),
            line("TAG_CHANGE Entity=151 tag=CREATOR_DBID value=114508"),
            line("TAG_CHANGE Entity=152 tag=COPIED_FROM_ENTITY_ID value=65"),
            line("TAG_CHANGE Entity=152 tag=CREATOR value=23"),
            line("TAG_CHANGE Entity=152 tag=CREATOR_DBID value=114508"),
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
            line("TAG_CHANGE Entity=2 tag=FATIGUE value=3"),
            line("TAG_CHANGE Entity=3 tag=FATIGUE value=1"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
        ])
        return parser.snapshot()
    }

    /// 洗入牌库预览：初始 4 张牌 + 触发效果创建并洗入我方牌库的第三道阿古斯传送门（TIME_020t4）。
    /// 「牌库中」应显示 5 张（传送门带「生成」角标），牌库计数为 5。
    private static func makeInsertedPortalPreviewSnapshot() -> GameSnapshot? {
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
            line("FULL_ENTITY - Creating ID=4 CardID=HERO_08"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
            line("FULL_ENTITY - Creating ID=5 CardID=HERO_08"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
            line("FULL_ENTITY - Creating ID=100 CardID=CATA_526"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=COST value=2"),
            line("FULL_ENTITY - Creating ID=101 CardID=END_004"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=COST value=2"),
            line("FULL_ENTITY - Creating ID=102 CardID=TLC_255"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=COST value=7"),
            line("FULL_ENTITY - Creating ID=103 CardID=TLC_902"),
            line("    tag=ZONE value=DECK"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=MINION"),
            line("    tag=COST value=2"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
            line("TAG_CHANGE Entity=GameEntity tag=TURN value=8"),
            // 非初始牌：效果触发时把第三道阿古斯传送门洗入我方牌库。
            line("BLOCK_START BlockType=TRIGGER Entity=[entityName=奔逃的愤怒卫士 id=155 zone=PLAY zonePos=1 cardId=TIME_020t4t player=2] EffectCardId=List TriggerKeyword=TAG_NOT_SET"),
            line("FULL_ENTITY - Creating ID=110 CardID=TIME_020t4"),
            line("    tag=ZONE value=SETASIDE"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=SPELL"),
            line("    tag=COST value=0"),
            line("TAG_CHANGE Entity=110 tag=ZONE value=DECK"),
            line("BLOCK_END"),
        ])
        return parser.snapshot()
    }

    /// 战斗统计预览：双方疲劳 + 尸体/法强计数器 + 对手一个未揭晓的奥秘（猎人，候选人列表）。
    private static func makeCombatStatsPreviewSnapshot() -> GameSnapshot? {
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
            line("GameType=GT_RANKED"),
            line("FormatType=FT_STANDARD"),
            line("FULL_ENTITY - Creating ID=4 CardID=HERO_08"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
            line("    tag=SPELLPOWER value=2"),
            line("FULL_ENTITY - Creating ID=5 CardID=HERO_05"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
            // 双方疲劳 + 尸体
            line("TAG_CHANGE Entity=2 tag=FATIGUE value=2"),
            line("TAG_CHANGE Entity=3 tag=FATIGUE value=1"),
            line("TAG_CHANGE Entity=2 tag=CORPSES value=4"),
            // 对手一个尚未揭晓的奥秘（CardID 为空 + ZONE=SECRET）
            line("FULL_ENTITY - Creating ID=200 CardID="),
            line("    tag=ZONE value=SECRET"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=SPELL"),
            line("    tag=COST value=2"),
            line("TAG_CHANGE Entity=GameEntity tag=STEP value=MAIN_READY"),
            line("TAG_CHANGE Entity=GameEntity tag=TURN value=8"),
        ])
        return parser.snapshot()
    }

    /// 最小牌库底快照：TSC_772（艾萨拉的卷轴）在触发块里创建 TSC_772t（沉没的卷轴）并放入我方牌库。
    private static func makeDeckBottomPreviewSnapshot() -> GameSnapshot? {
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
            line("FULL_ENTITY - Creating ID=4 CardID=HERO_08"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=1"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
            line("FULL_ENTITY - Creating ID=5 CardID=HERO_08"),
            line("    tag=ZONE value=PLAY"),
            line("    tag=CONTROLLER value=2"),
            line("    tag=CARDTYPE value=HERO"),
            line("    tag=HEALTH value=30"),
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
        return parser.snapshot()
    }

    static func fittingHeight<V: View>(_ view: V, width: CGFloat) -> CGFloat {
        let host = NSHostingView(rootView: view.frame(width: width))
        host.frame = NSRect(x: 0, y: 0, width: width, height: 120)
        host.layoutSubtreeIfNeeded()
        let height = host.fittingSize.height
        return height > 40 ? height.rounded(.up) : 260
    }

    static func render<V: View>(_ view: V, size: CGSize, name: String, dir: URL) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        // 让 SwiftUI 完成布局（ScrollView 内容需要布局周期）
        let deadline = Date().addingTimeInterval(0.45)
        while Date() < deadline {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        let scale: CGFloat = 2
        let pixelWidth = Int(size.width * scale)
        let pixelHeight = Int(size.height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            print("渲染失败：\(name)")
            window.orderOut(nil)
            return
        }
        rep.size = NSSize(width: size.width, height: size.height)
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            print("渲染失败：\(name)")
            return
        }
        do {
            try png.write(to: dir.appendingPathComponent(name + ".png"))
        } catch {
            print("写入失败：\(name) \(error)")
        }
    }

    // MARK: - App icon

    static func renderAppIcon(to path: String) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let renderer = ImageRenderer(content: AppIconView())
        renderer.scale = 1
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            print("图标渲染失败")
            return
        }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            print("图标已写入 \(path)")
        } catch {
            print("图标写入失败：\(error)")
        }
    }
}

/// 法力水晶样式展示（文档 / 视觉检查用）
struct ManaCrystalShowcase: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(Array(repeating: .ready, count: 10))
            row([.ready, .ready, .ready, .ready, .ready, .spent, .spent, .spent])
            row([.ready, .ready, .ready, .overloaded, .overloaded, .spent, .spent])
            row(Array(repeating: .spent, count: 1))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [TrackerTheme.panelTop, TrackerTheme.panelBottom], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }

    private func row(_ states: [ManaCrystal.State]) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(states.enumerated()), id: \.offset) { _, state in
                ManaCrystal(state: state).frame(width: 19, height: 20)
            }
        }
    }
}

/// 模拟「16:9 游戏画面上左右两栏悬浮」的合成预览（仅用于截图/文档）。
struct DuoStageView: View {
    let left: AnyView
    let right: AnyView

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3A2E22), Color(hex: 0x1A1613), Color(hex: 0x0D121B)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(hex: 0x6E5636).opacity(0.50), Color.clear], center: UnitPoint(x: 0.5, y: 0.44), startRadius: 10, endRadius: 430)
            RadialGradient(colors: [Color(hex: 0x24415F).opacity(0.45), Color.clear], center: UnitPoint(x: 0.5, y: 0.5), startRadius: 140, endRadius: 660)
            HStack(alignment: .top, spacing: 0) {
                left.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                right.fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .environment(\.colorScheme, .dark)
    }
}

struct AppIconView: View {
    var body: some View {
        ZStack {
            Color.clear
            ZStack {
                RoundedRectangle(cornerRadius: 188, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x2D3446), Color(hex: 0x11141D)], startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: 188, style: .continuous)
                    .fill(RadialGradient(colors: [Palette.accent.opacity(0.55), Color.clear], center: UnitPoint(x: 0.5, y: 0.82), startRadius: 10, endRadius: 430))
                RoundedRectangle(cornerRadius: 188, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 9)
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0xFFC06A), Color(hex: 0xFF8B2E), Color(hex: 0xEA4A24)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 430, height: 430)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 228, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Color.white, Color(hex: 0xFFE9C9)], startPoint: .top, endPoint: .bottom))
                }
                .shadow(color: Color.black.opacity(0.35), radius: 28, x: 0, y: 16)
            }
            .frame(width: 824, height: 824)
            .shadow(color: Color.black.opacity(0.35), radius: 26, x: 0, y: 14)
        }
        .frame(width: 1024, height: 1024)
    }
}
