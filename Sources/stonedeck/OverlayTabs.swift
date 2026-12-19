import SwiftUI
import StoneDeckCore

// MARK: - Row model

struct TrackerRowModel: Identifiable {
    enum Kind {
        case card
        case unknown
        case empty
    }

    let id: String
    var kind: Kind = .card
    var cost: Int = 0
    var cardID: String? = nil
    var name: String = ""
    var count: Int = 1
    var flag: String? = nil
    var flagTint: Color = TrackerTheme.gold
    var trailing: String? = nil
    var trailingTint: Color = TrackerTheme.textFaint
    var tooltip: String? = nil
    var muted: Bool = false
    var showCount: Bool = false
    var artTint: Color = Color(hex: 0x5A667E)
    /// 覆盖左侧方块的内容（场面随从显示攻击力，而不是费用）
    var tileText: String? = nil
    var tileColors: [Color]? = nil
    /// 刚抽到/进入手牌的牌：做短时间渐显。
    var isFresh: Bool = false
    /// 动态「上一张…牌」关联命中时的徽章（例如宠物鹦鹉 → 上一张 1 费牌）。
    var linkBadge: String? = nil
    /// 当前鼠标悬停在游戏里的卡牌：匹配行高亮，其余行压暗。
    var highlighted: Bool = false
    var dimmed: Bool = false
    /// 随从入场顺序（第几个从手牌打出），显示为名字后的极小序号徽章
    var orderBadge: Int? = nil
    /// 入场顺序徽章的 tooltip（区分手牌打出/召唤）。
    var orderBadgeHelp: String? = nil
    /// 奥秘候选行；点击可手动标记/恢复排除。
    var isSecretCandidate: Bool = false
}

struct TrackerSectionData: Identifiable {
    let id: String
    let title: String
    let count: Int
    let rows: [TrackerRowModel]
}

// MARK: - Panel body (sections)

struct TrackerBody: View {
    let snapshot: GameSnapshot
    let side: TrackerSide
    var focus: TrackerFocus = .all
    @State var mana: Int? = nil
    @Binding var collapsed: Set<String>
    @Binding var draws: Int
    let query: String
    var linkSource: TrackerLinkSource? = nil
    var recentHandIDs: Set<Int> = []
    var manuallyExcludedSecretCardIDs: Set<String> = []
    var onRowHover: ((TrackerRowModel, String, Bool) -> Void)? = nil
    var onSecretCandidateTap: ((String) -> Void)? = nil

    var body: some View {
        let sections = TrackerRows.sections(
            snapshot: snapshot,
            side: side,
            linkSource: linkSource,
            recentHandIDs: recentHandIDs,
            manuallyExcludedSecretCardIDs: manuallyExcludedSecretCardIDs
        )
        let forecast = side == .local && focus == .deck && snapshot.phase == .playing
            ? DrawForecast(snapshot: snapshot) : nil
        let layout = CombatProjection(side: side, focus: focus, mulligan: snapshot.phase == .mulligan,
                                      mana: mana, draws: draws, forecast: forecast, query: query.trimmingCharacters(in: .whitespacesAndNewlines))
        let ordered = layout.visibleSections(sections)
        let counts = layout.manaCounts(ordered)
        let matches = layout.annotate(layout.filtered(ordered))
        VStack(spacing: 0) {
            if layout.query.isEmpty, side == .opponent, focus == .all || focus == .hand, !snapshot.opponentSlots.isEmpty {
                OpponentHandStrip(slots: snapshot.opponentSlots, turn: snapshot.turn)
            }
            if focus == .deck && (!counts.isEmpty || mana != nil) {
                ManaFilter(counts: counts, selection: $mana)
                if let mana {
                    Button { self.mana = nil } label: {
                        HStack {
                            Text(mana == 7 ? "7 费及以上" : "\(mana) 费")
                            Text("\(counts[mana] ?? 0) 张")
                            Spacer()
                            Label("清除", systemImage: "xmark.circle")
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(TrackerTheme.gold)
                        .padding(.horizontal, 8).frame(height: 20)
                        .background(TrackerTheme.gold.opacity(0.08))
                    }.buttonStyle(.plain)
                }
            }
            if let forecast, forecast.total > 0 {
                DrawForecastBar(forecast: forecast, draws: $draws)
            }
            if matches.isEmpty {
                Text(!layout.query.isEmpty ? "未找到匹配的已知牌" : (mana == nil ? "暂无记录" : "没有符合费用的已知牌"))
                    .font(.system(size: 11)).foregroundStyle(TrackerTheme.textDim)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            } else {
                TrackerSectionsBody(
                    sections: matches, mode: snapshot.mode, collapsed: $collapsed,
                    onRowHover: onRowHover,
                    onSecretCandidateTap: onSecretCandidateTap
                )
            }
        }
    }


}

/// 通用的可折叠分节列表（对局面板与开局前卡组预览共用）。
struct TrackerSectionsBody: View {
    let sections: [TrackerSectionData]
    var mode: PlayMode = .unknown
    /// 选牌页的整套牌预览不需要「牌库中 (30)」这行分节标题，直接展示卡牌。
    var showsSectionHeaders: Bool = true
    @Binding var collapsed: Set<String>
    var onRowHover: ((TrackerRowModel, String, Bool) -> Void)? = nil
    var onSecretCandidateTap: ((String) -> Void)? = nil

    var body: some View {
        VStack(spacing: 2) {
            ForEach(sections) { section in
                if showsSectionHeaders {
                    TrackerSectionView(
                        section: section,
                        mode: mode,
                        expanded: !collapsed.contains(section.id),
                        toggle: { toggle(section.id) },
                        onRowHover: onRowHover == nil ? nil : { row, inside in
                            onRowHover?(row, section.id, inside)
                        },
                        onSecretCandidateTap: onSecretCandidateTap
                    )
                } else {
                    TrackerRowsListView(
                        rows: section.rows,
                        mode: mode,
                        sectionID: section.id,
                        onRowHover: onRowHover == nil ? nil : { row, inside in
                            onRowHover?(row, section.id, inside)
                        },
                        onSecretCandidateTap: onSecretCandidateTap
                    )
                }
            }
        }
    }

    private func toggle(_ id: String) {
        CardTooltipController.shared.dismissAll()
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }
}

struct TrackerSectionView: View {
    let section: TrackerSectionData
    var mode: PlayMode = .unknown
    let expanded: Bool
    let toggle: () -> Void
    var onRowHover: ((TrackerRowModel, Bool) -> Void)? = nil
    var onSecretCandidateTap: ((String) -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Firestone deck-zone：.zone-name-container 30px 高、背景 #07081f、居中 serif 15 #9fb6d7「名称 (数量)」，
            // 右侧 12×6 折叠箭头（margin-right 8px）；展开=向下，收起=翻转向上。
            Button(action: toggle) {
                ZStack {
                    TrackerTheme.color7
                    Text("\(section.title) (\(section.count))")
                        .font(.system(size: 15, weight: .regular, design: .serif))
                        .foregroundStyle(expanded ? TrackerTheme.color1 : TrackerTheme.color2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 18)
                    HStack(spacing: 4) {
                        if section.id == "opp-secret-candidates" {
                            Text("点击排除")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(TrackerTheme.gold)
                        } else if section.rows.contains(where: { $0.isFresh }) {
                            Text("新抽入")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(TrackerTheme.winGreen)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(TrackerTheme.color1)
                            .rotationEffect(.degrees(expanded ? 0 : -90))
                            .padding(.trailing, 8)
                    }
                    .padding(.leading, 8)
                }
                .frame(height: TrackerTheme.sectionHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(expanded ? .isSelected : [])
            .help("\(section.title) · \(section.count) 张（点击\(expanded ? "收起" : "展开")）")

            if expanded && !section.rows.isEmpty {
                rowsView
            }
        }
    }

    private var rowsView: some View {
        TrackerRowsListView(
            rows: section.rows,
            mode: mode,
            sectionID: section.id,
            onRowHover: onRowHover,
            onSecretCandidateTap: onSecretCandidateTap
        )
    }
}

/// 纯卡牌行列表（不带分节标题），供选牌页整套牌预览使用。
/// Firestone deck-zone `.card-list li:not(:last-child) { margin-bottom: 2px }`：行间 2pt 间隙、无分隔线。
struct TrackerRowsListView: View {
    let rows: [TrackerRowModel]
    var mode: PlayMode = .unknown
    var sectionID: String = ""
    var onRowHover: ((TrackerRowModel, Bool) -> Void)? = nil
    var onSecretCandidateTap: ((String) -> Void)? = nil

    var body: some View {
        VStack(spacing: TrackerTheme.rowGap) {
            ForEach(rows) { row in
                TrackerRowView(
                    row: row,
                    mode: mode,
                    onRowHover: onRowHover == nil ? nil : { inside in onRowHover?(row, inside) },
                    onRowTap: row.isSecretCandidate ? {
                        if let cardID = row.cardID { onSecretCandidateTap?(cardID) }
                    } : nil
                )
            }
        }
    }
}

// MARK: - Row view（Firestone deck-card）

struct TrackerRowView: View {
    let row: TrackerRowModel
    var mode: PlayMode = .unknown
    /// 卡组详情页的卡牌行用点击查看详情，不需要局内那种悬浮浮窗。
    var enableHover: Bool = true
    var onRowHover: ((Bool) -> Void)? = nil
    var onRowTap: (() -> Void)? = nil
    @State private var highlightPulse = false
    @State private var pointerInside = false
    @State private var freshRevealed = false

    /// 悬停时展示完整卡牌 + 衍生牌的卡牌 ID（未知卡牌 / 占位行没有）
    private var hoverCardID: String? {
        guard row.kind == .card, let id = row.cardID, !id.isEmpty else { return nil }
        return id
    }

    private var rarity: String {
        guard let id = row.cardID, !id.isEmpty else { return "" }
        return (CardDB.shared.effectiveRarity(for: id) ?? "").uppercased()
    }

    private var isLegendary: Bool { row.kind == .card && rarity == "LEGENDARY" }

    /// 行右侧的卡图缩略图宽度（Firestone 行内卡图覆盖右侧并渐隐到左侧文字区）。
    static let artWidth: CGFloat = 128

    private var background: some View {
        ZStack {
            TrackerTheme.rowBase
            // Firestone 风格：右侧渐隐的宽幅卡图（离线/未加载时透明，保持纯色底 + 文字）
            if row.kind == .card, let cardID = row.cardID, !cardID.isEmpty {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    CardArtThumb(cardID: cardID)
                        .frame(width: Self.artWidth, height: TrackerTheme.rowHeight)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.0), location: 0.0),
                                    .init(color: .white.opacity(0.45), location: 0.22),
                                    .init(color: .white, location: 0.50),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .opacity(row.muted ? 0.45 : 0.96)
                }
            }
            // 左侧文字区压暗，保证卡名在卡图上可读
            LinearGradient(
                colors: [TrackerTheme.color7.opacity(0.96), TrackerTheme.color7.opacity(0.72), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    private static let textShadow = Color.black.opacity(0.85)

    var body: some View {
        HStack(spacing: 0) {
            TrackerCostTile(cost: row.cost, cardID: row.cardID, unknown: row.kind == .unknown || row.kind == .empty, muted: row.muted, overrideText: row.tileText, palette: row.tileColors)
            if row.kind == .empty {
                Text(row.name)
                    .font(.system(size: 12, weight: .regular, design: .serif))
                    .foregroundStyle(TrackerTheme.color2)
                    .lineLimit(1)
                    .padding(.leading, 8)
                Spacer(minLength: 2)
            } else {
                Text(row.name)
                    .font(.system(size: 14, weight: .regular, design: .serif))
                    .foregroundStyle(row.muted ? TrackerTheme.defaultText.opacity(0.5) : TrackerTheme.defaultText)
                    .lineLimit(1)
                    .padding(.leading, 8)
                    .shadow(color: Self.textShadow, radius: 1.2, x: 0, y: 0.5)
                if let order = row.orderBadge {
                    Text("\(order)")
                        .font(.system(size: 9.5, weight: .bold, design: .serif))
                        .foregroundStyle(TrackerTheme.color1)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(TrackerTheme.badgeBackground))
                        .overlay(Circle().strokeBorder(TrackerTheme.color1, lineWidth: 1))
                        .padding(.leading, 4)
                        .fixedSize()
                        .help(row.orderBadgeHelp ?? "入场顺序：第 \(order) 个")
                }
                if let flag = row.flag {
                    TrackerMiniBadge(text: flag, tint: row.flagTint)
                        .padding(.leading, 4)
                }
                if let linkBadge = row.linkBadge {
                    TrackerMiniBadge(text: linkBadge, tint: TrackerTheme.gold)
                        .padding(.leading, 4)
                }
                Spacer(minLength: 3)
                if let trailing = row.trailing {
                    TrackerMiniBadge(text: trailing, tint: row.trailingTint == TrackerTheme.textFaint ? TrackerTheme.color1 : row.trailingTint)
                        .padding(.trailing, 3)
                }
                if row.count > 1 || row.showCount {
                    TrackerCountBadge(count: row.count)
                        .padding(.trailing, 2)
                } else if isLegendary {
                    TrackerStarBadge()
                        .padding(.trailing, 2)
                }
            }
        }
        .frame(height: TrackerTheme.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onRowTap?() }
        .background(background)
        .clipped()
        .opacity(row.dimmed ? 0.42 : 1)
        .accessibilityLabel(row.tooltip ?? row.name)
        .overlay {
            // Firestone .linked-card-overlay：rgba(255,185,72,.4) 整行覆盖
            if row.highlighted {
                Rectangle()
                    .fill(TrackerTheme.gold.opacity(highlightPulse ? 0.22 : 0.40))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if row.isFresh {
                LinearGradient(
                    colors: [TrackerTheme.gold.opacity(0.38), TrackerTheme.gold.opacity(0.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(freshRevealed ? 0 : 1)
                .allowsHitTesting(false)
            }
        }
        .background {
            if enableHover {
                CardHoverArea(cardID: hoverCardID, mode: mode) { inside in
                    pointerInside = inside
                    onRowHover?(inside)
                }
            }
        }
        .overlay {
            if pointerInside {
                Rectangle().fill(Color.white.opacity(0.07))
                    .overlay(alignment: .leading) { Rectangle().fill(TrackerTheme.gold).frame(width: 2) }
                    .allowsHitTesting(false)
            }
        }
        .help(row.tooltip ?? row.name)
        .onAppear {
            if row.isFresh { startFreshReveal() }
            if row.highlighted { startHighlightPulse() }
        }
        .onChange(of: row.highlighted) { _, on in
            if on {
                startHighlightPulse()
            } else {
                highlightPulse = false
            }
        }
        .onChange(of: row.isFresh) { _, fresh in
            if fresh { startFreshReveal() }
        }
    }

    private func startHighlightPulse() {
        highlightPulse = false
        withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
            highlightPulse = true
        }
    }

    private func startFreshReveal() {
        freshRevealed = false
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.75)) {
                freshRevealed = true
            }
        }
    }
}

/// 费用方块（Firestone deck-card `.mana-cost`）：宽 30、占满 26pt 行高、直角纯色。
/// 配色取 `color-mana-cost` 规则：普通 #bfc1c4（深字 #07081f）、稀有 #357ee3、史诗 #6d3e92、传说 #ae7014；
/// 数字 serif bold 16 #9fb6d7；未知牌 / 无卡牌信息时用 #303352 底。
struct TrackerCostTile: View {
    let cost: Int
    var cardID: String? = nil
    var unknown: Bool = false
    var muted: Bool = false
    /// 自定义方块文字/配色（如场面随从的攻击力方块）
    var overrideText: String? = nil
    var palette: [Color]? = nil

    private var rarity: String {
        guard let cardID, !cardID.isEmpty else { return "" }
        return (CardDB.shared.effectiveRarity(for: cardID) ?? "").uppercased()
    }

    private var tileColor: Color {
        if let palette, let first = palette.first { return first }
        if unknown || cardID == nil { return TrackerTheme.manaTileFallback }
        switch rarity {
        case "COMMON", "FREE": return TrackerTheme.manaTileCommon
        case "RARE": return TrackerTheme.manaTileRare
        case "EPIC": return TrackerTheme.manaTileEpic
        case "LEGENDARY": return TrackerTheme.manaTileLegendary
        default: return TrackerTheme.manaTileFallback
        }
    }

    private var textColor: Color {
        if unknown { return TrackerTheme.color1 }
        if palette != nil { return .white }
        switch rarity {
        case "COMMON", "FREE": return TrackerTheme.color7
        default: return TrackerTheme.color1
        }
    }

    private var label: String {
        if let overrideText { return overrideText }
        return unknown ? "?" : "\(cost)"
    }

    var body: some View {
        ZStack {
            Rectangle().fill(tileColor)
            Text(label)
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 2)
        }
        .frame(width: TrackerTheme.costTileWidth, height: TrackerTheme.rowHeight)
        .opacity(muted ? 0.55 : 1)
    }
}

/// 数量徽章（Firestone `.number-of-copies`）：23×23、底 #131010、外框 + 内框双 1px #9fb6d7、serif bold 15 #9fb6d7。
struct TrackerCountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 15, weight: .bold, design: .serif))
            .foregroundStyle(TrackerTheme.color1)
            .frame(width: TrackerTheme.badgeSize, height: TrackerTheme.badgeSize)
            .background(TrackerTheme.badgeBackground)
            .overlay(Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1))
            .overlay(Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1).padding(2))
            .fixedSize()
    }
}

/// 传说星标（Firestone `.legendary-symbol`）：与数量徽章同尺寸双框，内嵌金色星。
struct TrackerStarBadge: View {
    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(TrackerTheme.gold)
            .frame(width: TrackerTheme.badgeSize, height: TrackerTheme.badgeSize)
            .background(TrackerTheme.badgeBackground)
            .overlay(Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1))
            .overlay(Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1).padding(2))
            .fixedSize()
    }
}

/// 行内小徽章（标记 / 来源 / 回合等）：Firestone `.icon-symbol` 风格——深底 #131010、1px #9fb6d7 边框。
struct TrackerMiniBadge: View {
    let text: String
    var tint: Color = TrackerTheme.color1

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold, design: .serif))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 4)
            .frame(height: 17)
            .background(TrackerTheme.badgeBackground)
            .overlay(Rectangle().strokeBorder(TrackerTheme.color1.opacity(0.85), lineWidth: 1))
    }
}

// MARK: - Section builders

enum TrackerRows {

    static func sections(
        snapshot: GameSnapshot,
        side: TrackerSide,
        linkSource: TrackerLinkSource? = nil,
        recentHandIDs: Set<Int> = [],
        manuallyExcludedSecretCardIDs: Set<String> = []
    ) -> [TrackerSectionData] {
        let base = side == .local
            ? localSections(snapshot, recentHandIDs: recentHandIDs)
            : opponentSections(snapshot, manuallyExcludedSecretCardIDs: manuallyExcludedSecretCardIDs)
        var result = base
        if let linkSource, !linkSource.cardID.isEmpty {
            result = decorate(base, source: linkSource, snapshot: snapshot)
        }
        if side == .local, let keySection = keyCardSection(snapshot) {
            result.insert(keySection, at: 0)
        }
        if side == .local, let discoverySection = discoverySection(snapshot) {
            result.insert(discoverySection, at: min(1, result.count))
        }
        guard let linkSource, !linkSource.cardID.isEmpty else { return result }
        let dynamicCardID = DynamicCardLink.referencedCardID(
            sourceCardID: linkSource.cardID,
            sourceIsLocal: linkSource.side == .local,
            playEvents: snapshot.playEvents,
            localPlayerID: snapshot.local.id,
            opponentPlayerID: snapshot.opponent.id,
            cardDB: CardDB.shared
        )
        guard let dynamicCardID, linkSource.side == side,
              !result.contains(where: { section in
                  section.rows.contains(where: { $0.cardID == dynamicCardID })
              }) else { return result }
        let info = CardDB.shared.card(id: dynamicCardID)
        let row = TrackerRowModel(
            id: "dynamic-link-\(dynamicCardID)",
            cost: info?.cost ?? 0,
            cardID: dynamicCardID,
            name: CardDB.shared.displayName(for: dynamicCardID),
            count: 1,
            tooltip: cardTooltip(
                name: CardDB.shared.displayName(for: dynamicCardID),
                cost: info?.cost,
                rarity: info?.rarity,
                text: info?.text
            ),
            linkBadge: "关联"
        )
        return result + [TrackerSectionData(id: "dynamic-link", title: "关联牌", count: 1, rows: [row])]
    }

    /// A8：结算后在我方面板顶部追加关键牌回顾；没有条目时不增加高度。
    private static func keyCardSection(_ snapshot: GameSnapshot) -> TrackerSectionData? {
        guard snapshot.phase == .ended else { return nil }
        let recaps = snapshot.keyCardRecaps
        guard !recaps.isEmpty else { return nil }
        let db = CardDB.shared
        let rows = recaps.map { recap -> TrackerRowModel in
            let info = db.card(id: recap.cardID)
            let timeText = recap.at.map { " · \(formatClock($0))" } ?? ""
            let flag: String?
            switch recap.source {
            case .curated: flag = nil
            case .globalEffect: flag = "全局"
            case .startOfGame: flag = "开局"
            }
            return TrackerRowModel(
                id: "key-\(recap.id)",
                cost: info?.cost ?? 0,
                cardID: recap.cardID,
                name: recap.name,
                count: max(1, recap.count),
                flag: flag,
                flagTint: TrackerTheme.gold,
                trailing: "\(recap.ownerIsLocal ? "我方" : "对手") · 第 \(recap.turn) 回合\(timeText)",
                tooltip: "\(recap.reason)\n\(recap.ownerIsLocal ? "我方" : "对手") · 第 \(recap.turn) 回合\(timeText)",
                artTint: rarityArtTint(info?.rarity)
            )
        }
        return TrackerSectionData(id: "key-cards", title: "关键牌", count: rows.count, rows: rows)
    }

    /// A10：结算后显示本地玩家的发现记录（隐藏卡牌不猜名称）。
    private static func discoverySection(_ snapshot: GameSnapshot) -> TrackerSectionData? {
        guard snapshot.phase == .ended else { return nil }
        let records = snapshot.discoverRecords
        guard !records.isEmpty else { return nil }
        let db = CardDB.shared
        var rows: [TrackerRowModel] = []
        for record in records {
            var cardIDs: [String?] = record.chosenEntityIDs.enumerated().map { index, entityID in
                if let option = record.options.first(where: { $0.entityID == entityID }) {
                    return option.cardID
                }
                return index < record.chosenCardIDs.count ? record.chosenCardIDs[index] : nil
            }
            if cardIDs.isEmpty { cardIDs = record.chosenCardIDs.map { Optional($0) } }
            if cardIDs.isEmpty { cardIDs = [nil] }
            for (index, chosenCardID) in cardIDs.enumerated() {
                let cardID = chosenCardID.flatMap { $0.isEmpty ? nil : $0 }
                let info = cardID.flatMap { db.card(id: $0) }
            let sourceName = record.sourceCardID.map { db.displayName(for: $0) } ?? "未知来源"
            let choiceTime = (record.resolvedAt ?? record.startedAt).map { " · \(formatClock($0))" } ?? ""
            rows.append(TrackerRowModel(
                    id: "discover-\(record.choiceID)-\(index)",
                    kind: cardID == nil ? .unknown : .card,
                    cost: info?.cost ?? 0,
                    cardID: cardID,
                    name: cardID.map { db.displayName(for: $0) } ?? "未知发现",
                    count: 1,
                    flag: "发现",
                    flagTint: TrackerTheme.rareBlue,
                trailing: "\(TrackerFocus.roundLabel(record.turn))\(choiceTime)",
                tooltip: "发现来源：\(sourceName) · \(TrackerFocus.roundLabel(record.turn))\(choiceTime)",
                    artTint: rarityArtTint(info?.rarity)
                ))
            }
        }
        return TrackerSectionData(id: "discoveries", title: "本局发现", count: rows.count, rows: rows)
    }

    /// 记牌器联动分两类：
    /// 1) 来源牌的文本是“所有/你的<类别>牌的法力值消耗增加/减少”这类费用光环：单向高亮牌库中对应的牌；
    /// 2) 共享 token 词条（如“淤泥桶”）的牌：双向互相高亮，任意区域都有效。
    private static func decorate(
        _ sections: [TrackerSectionData], source: TrackerLinkSource, snapshot: GameSnapshot
    ) -> [TrackerSectionData] {
        let db = CardDB.shared
        let sourceName = source.name.map { DeckSelectionMatch.normalize($0) } ?? ""
        let sourceCard = db.card(id: source.cardID)
        let groupIDs = db.linkGroup(for: source.cardID)
        let groupNames = Set(groupIDs.compactMap { db.card(id: $0)?.name }.map { DeckSelectionMatch.normalize($0) })
        let oneWayLinks = source.isActiveEffectSource
            ? CardEffectSemantics.costModifierLinks(from: sourceCard?.plainText ?? "")
            : []
        let dynamicCardID = DynamicCardLink.referencedCardID(
            sourceCardID: source.cardID,
            sourceIsLocal: source.side == .local,
            playEvents: snapshot.playEvents,
            localPlayerID: snapshot.local.id,
            opponentPlayerID: snapshot.opponent.id,
            cardDB: db
        )

        return sections.map { section in
            let sectionSide: TrackerSide = section.id.hasPrefix("opp-") ? .opponent : .local
            let isDeckSection = ["deck", "deck-generated", "deck-bottom", "opp-deck", "opp-deck-bottom"].contains(section.id)
            let rows = section.rows.map { row -> TrackerRowModel in
                var copy = row
                let rowName = DeckSelectionMatch.normalize(row.name)
                let sameCard = row.cardID == source.cardID
                    || (!sourceName.isEmpty && rowName == sourceName)
                let sharedKeyword = (row.cardID.map { groupIDs.contains($0) } ?? false)
                    || groupNames.contains(rowName)
                let isDynamicLink = sectionSide == source.side
                    && dynamicCardID != nil && row.cardID == dynamicCardID
                var oneWay = false
                if !sameCard, !sharedKeyword, isDeckSection,
                   let rowCard = row.cardID.flatMap({ db.card(id: $0) }) {
                    oneWay = oneWayLinks.contains { link in
                        let sideMatches: Bool
                        switch link.side {
                        case .both: sideMatches = true
                        case .sourceOwner: sideMatches = sectionSide == source.side
                        case .opponent: sideMatches = sectionSide != source.side
                        }
                        return sideMatches
                            && CardEffectSemantics.matches(rowCard, query: link.query, sourceClasses: [])
                    }
                }
                if sameCard || sharedKeyword || oneWay || isDynamicLink {
                    copy.highlighted = true
                } else {
                    copy.dimmed = true
                }
                if isDynamicLink {
                    copy.linkBadge = "关联"
                }
                return copy
            }
            return TrackerSectionData(id: section.id, title: section.title, count: section.count, rows: rows)
        }
    }

    /// 开局前预览：把整套卡组按费用排序放进「牌库中」分节。
    static func previewSections(deck: Deck) -> [TrackerSectionData] {
        [
            TrackerSectionData(id: "preview-deck", title: "牌库中", count: deck.totalCards, rows: deckRows(deck: deck))
        ]
    }

    /// 卡组详情页用：整套卡组按费用排序的行数据（可多列排布）。
    static func deckRows(deck: Deck) -> [TrackerRowModel] {
        let db = CardDB.shared
        return deck.sortedEntries(cardDB: db).enumerated().map { index, entry in
            let info = db.card(id: entry.cardID)
            return TrackerRowModel(
                id: "detail-\(entry.cardID)-\(index)",
                cost: info?.cost ?? 0,
                cardID: entry.cardID,
                name: db.displayName(for: entry.cardID),
                count: entry.count,
                tooltip: cardTooltip(
                    name: db.displayName(for: entry.cardID),
                    cost: info?.cost,
                    rarity: info?.rarity,
                    text: info?.text
                ),
                artTint: rarityArtTint(info?.rarity)
            )
        }
    }

    // MARK: Local (right panel)

    /// 记牌器「牌库中」的未知洗入牌（宇宙具象等效果）。只显示数量与来源，不猜牌名。
    private static func unknownInsertedDeckRow(
        _ snap: GameSnapshot, ownerIsLocal: Bool
    ) -> TrackerRowModel? {
        let events = snap.deckInsertionEvents.filter {
            $0.ownerIsLocal == ownerIsLocal && $0.unknownInDeckCount > 0
        }
        let count = events.reduce(0) { $0 + $1.unknownInDeckCount }
        guard count > 0 else { return nil }
        let sourceNames = Array(Set(events.compactMap(\.creatorName))).sorted()
        let sourceNote = sourceNames.isEmpty ? "" : "来源：\(sourceNames.joined(separator: "、"))。\n"
        return TrackerRowModel(
            id: ownerIsLocal ? "deck-unknown-inserted" : "opp-deck-unknown-inserted",
            kind: .unknown,
            name: "未知洗入牌",
            count: count,
            flag: "洗入",
            flagTint: TrackerTheme.rareBlue,
            tooltip: sourceNote + "日志没有揭示这些牌的名字，抽到后才会显示；不会猜具体卡牌。",
            showCount: true
        )
    }

    private static func localSections(_ snap: GameSnapshot, recentHandIDs: Set<Int> = []) -> [TrackerSectionData] {
        let db = CardDB.shared

        // 牌库中：剩余牌（含按卡组补全的牌）→ 洗入/仍在牌库的生成牌（如传送门）→ 尚未揭示的卡位。
        // 洗入/生成但此刻确实在牌库里的牌必须计入「牌库中」数量与列表，不再单列「生成与洗入」，
        // 否则玩家看到的牌库数量会少算这些牌；仍用「生成」角标区分来源。
        let bottomTotal = snap.localDeckBottom.reduce(0) { $0 + $1.count }
        var bottomLeft = bottomDeckCounts(snap.localDeckBottom)
        var deckRows: [TrackerRowModel] = []
        for (i, stack) in snap.remainingDeck.enumerated() {
            let key = "\(stack.cardID)|\(stack.cost)"
            let taken = min(stack.count, bottomLeft[key] ?? 0)
            if taken > 0 { bottomLeft[key] = (bottomLeft[key] ?? 0) - taken }
            let displayCount = stack.count - taken
            guard displayCount > 0 else { continue }
            let info = db.card(id: stack.cardID)
            deckRows.append(TrackerRowModel(
                id: "deck-\(stack.id)-\(i)",
                cost: stack.cost,
                cardID: stack.cardID,
                name: stack.name,
                count: displayCount,
                tooltip: cardTooltip(name: stack.name, cost: stack.cost, rarity: stack.rarity ?? info?.rarity, text: stack.text ?? info?.text),
                artTint: rarityArtTint(stack.rarity ?? info?.rarity)
            ))
        }
        for (i, stack) in snap.generatedInDeck.enumerated() {
            let key = "\(stack.cardID)|\(stack.cost)"
            let taken = min(stack.count, bottomLeft[key] ?? 0)
            if taken > 0 { bottomLeft[key] = (bottomLeft[key] ?? 0) - taken }
            let displayCount = stack.count - taken
            guard displayCount > 0 else { continue }
            let info = db.card(id: stack.cardID)
            deckRows.append(TrackerRowModel(
                id: "gen-\(stack.id)-\(i)",
                cost: stack.cost,
                cardID: stack.cardID,
                name: stack.name,
                count: displayCount,
                flag: "生成",
                flagTint: Palette.accentSoft,
                tooltip: cardTooltip(name: stack.name, cost: stack.cost, rarity: stack.rarity ?? info?.rarity, text: stack.text ?? info?.text),
                artTint: rarityArtTint(stack.rarity ?? info?.rarity)
            ))
        }
        if snap.localUnknownInsertedInDeckCount > 0 {
            if let insertedRow = unknownInsertedDeckRow(snap, ownerIsLocal: true) {
                deckRows.append(insertedRow)
            }
        }
        if snap.unknownDeckCount > 0 {
            deckRows.append(TrackerRowModel(
                id: "deck-unknown",
                kind: .unknown,
                name: snap.uncertainDeckNames.isEmpty ? "未知卡牌" : "待确认 · 见下方候选",
                count: snap.unknownDeckCount,
                tooltip: !snap.uncertainDeckNames.isEmpty ? "牌表与日志张数不符，可能剩余：" + snap.uncertainDeckNames.joined(separator: "、") : "日志里留在牌库的牌要等抽到才会揭示。\n导入你的卡组后，这里会按卡组自动补全剩余牌。",
                showCount: true
            ))
        }
        if deckRows.isEmpty && bottomTotal == 0 && snap.local.deckCount == 0 {
            deckRows.append(TrackerRowModel(
                id: "deck-empty",
                kind: .empty,
                name: "牌库已空 · 下抽疲劳 +\(snap.local.fatigue + 1)",
                tooltip: "牌库已经抽空，之后每次抽牌都会受到递增的疲劳伤害。"
            ))
        } else if deckRows.isEmpty && bottomTotal > 0 {
            deckRows.append(TrackerRowModel(
                id: "deck-only-bottom",
                kind: .empty,
                name: "其余牌均在牌库底",
                tooltip: "牌库中剩余的可显示牌都已在「牌库底」分区。"
            ))
        }

        // 手牌中
        let handRows: [TrackerRowModel] = snap.hand.map { item in
            let info = db.card(id: item.cardID)
            return TrackerRowModel(
                id: "hand-\(item.id)",
                cost: item.cost,
                cardID: item.cardID,
                name: item.name,
                flag: recentHandIDs.contains(item.id) ? "新" : (item.isCoin ? "后手" : nil),
                flagTint: recentHandIDs.contains(item.id) ? TrackerTheme.winGreen : TrackerTheme.gold,
                trailing: snap.phase == .mulligan ? "起手" : item.drawnTurn.map(TrackerFocus.roundLabel),
                tooltip: cardTooltip(name: item.name, cost: item.cost, rarity: item.rarity ?? info?.rarity, text: item.text ?? info?.text),
                artTint: rarityArtTint(item.rarity ?? info?.rarity),
                isFresh: recentHandIDs.contains(item.id)
            )
        }

        // 其他：已离开手牌 / 牌库的牌（已打出、已阵亡、被移出…）
        let others = snap.drawnCards.filter { $0.status != "手牌中" }
        let otherRows: [TrackerRowModel] = others.map { group in
            let info = db.card(id: group.cardID)
            return TrackerRowModel(
                id: "other-\(group.id)",
                cost: group.cost,
                cardID: group.cardID,
                name: group.name,
                count: group.count,
                trailing: group.status,
                trailingTint: statusTint(group.status),
                tooltip: cardTooltip(name: group.name, cost: group.cost, rarity: group.rarity ?? info?.rarity, text: group.text ?? info?.text),
                artTint: rarityArtTint(group.rarity ?? info?.rarity)
            )
        }
        let otherCount = others.reduce(0) { $0 + $1.count }

        var sections: [TrackerSectionData] = []
        sections.append(TrackerSectionData(
            id: "deck",
            title: "牌库中",
            count: max(0, snap.local.deckCount - bottomTotal),
            rows: deckRows
        ))
        if !snap.uncertainDeckIDs.isEmpty {
            let candidates = snap.uncertainDeckIDs.map { id -> TrackerRowModel in
                let card = db.card(id: id)
                let name = db.displayName(for: id)
                return TrackerRowModel(id: "candidate-" + id, cost: card?.cost ?? 0, cardID: id,
                    name: name, flag: "可能", flagTint: TrackerTheme.gold,
                    tooltip: "仅为可能剩余的牌，不计入牌库张数或抽牌概率。\n" +
                        cardTooltip(name: name, cost: card?.cost, rarity: card?.rarity, text: card?.text))
            }
            sections.append(TrackerSectionData(id: "deck-candidates", title: "候选牌 · 不计入张数",
                                               count: candidates.count, rows: candidates))
        }
        if !snap.localDeckBottom.isEmpty {
            sections.append(TrackerSectionData(
                id: "deck-bottom",
                title: "牌库底",
                count: bottomTotal,
                rows: bottomDeckRows(snap.localDeckBottom, idPrefix: "local-bottom", note: "这张牌已被效果置于你的牌库底。")
            ))
        }
        sections.append(TrackerSectionData(id: "hand", title: "手牌中", count: snap.hand.count, rows: handRows))
        sections.append(TrackerSectionData(id: "board", title: "场面", count: snap.localBoard.count, rows: boardRows(snap.localBoard, idPrefix: "local-board")))
        sections.append(TrackerSectionData(id: "other", title: "使用与移除", count: otherCount, rows: otherRows))
        return sections
    }

    /// 场面随从：左侧方块显示攻击力、右侧显示生命（受伤时为 当前/最大），关键词以徽章显示。
    private static func boardRows(_ minions: [MinionInfo], idPrefix: String) -> [TrackerRowModel] {
        let db = CardDB.shared
        return minions.map { m in
            let info = db.card(id: m.cardID)
            let hp = m.health == m.maxHealth ? "\(m.health)" : "\(m.health)/\(m.maxHealth)"
            let badges = m.keywords.badges
            let text = m.cardText ?? info?.text ?? ""
            var tooltip = "\(m.name)\n攻击 \(m.attack) · 生命 \(hp)"
            if !badges.isEmpty { tooltip += "\n\(badges.joined(separator: " · "))" }
            if m.exhausted { tooltip += " · 本回合已攻击/疲惫" }
            if let order = m.playOrder {
                let sourceText: String
                if m.entryFromHand == true { sourceText = "（从手牌打出）" }
                else if m.entryFromHand == false { sourceText = "（召唤/衍生）" }
                else { sourceText = "" }
                tooltip += "\n入场顺序：第 \(order) 个\(sourceText)"
            }
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { tooltip += "\n\(text)" }
            let attackColors: [Color] = m.exhausted
                ? [Color(hex: 0x6B7790), Color(hex: 0x404A62)]
                : [Color(hex: 0xE8B356), Color(hex: 0x95641F)]
            let orderHelp: String? = m.playOrder.map { order in
                let source = m.entryFromHand == true ? "（从手牌打出）" : (m.entryFromHand == false ? "（召唤/衍生）" : "")
                return "入场顺序：第 \(order) 个\(source)"
            }
            return TrackerRowModel(
                id: "\(idPrefix)-\(m.id)",
                cost: m.attack,
                cardID: m.cardID,
                name: m.name,
                flag: badges.isEmpty ? nil : badges.prefix(2).joined(separator: " "),
                flagTint: TrackerTheme.gold,
                trailing: hp,
                trailingTint: m.health < m.maxHealth ? Color(hex: 0xFF8B7A) : TrackerTheme.textDim,
                tooltip: tooltip,
                muted: m.exhausted && badges.isEmpty,
                artTint: rarityArtTint(info?.rarity),
                tileText: "\(m.attack)",
                tileColors: attackColors,
                orderBadge: m.playOrder,
                orderBadgeHelp: orderHelp
            )
        }
    }

    private static func bottomDeckCounts(_ stacks: [CardStack]) -> [String: Int] {
        var out: [String: Int] = [:]
        for stack in stacks {
            out["\(stack.cardID)|\(stack.cost)", default: 0] += stack.count
        }
        return out
    }

    private static func bottomDeckRows(_ stacks: [CardStack], idPrefix: String, note: String) -> [TrackerRowModel] {
        let db = CardDB.shared
        return stacks.enumerated().map { index, stack in
            let info = db.card(id: stack.cardID)
            return TrackerRowModel(
                id: "\(idPrefix)-\(stack.id)-\(index)",
                cost: stack.cost,
                cardID: stack.cardID,
                name: stack.name,
                count: stack.count,
                flag: "牌库底",
                flagTint: TrackerTheme.gold,
                tooltip: cardTooltip(
                    name: stack.name,
                    cost: stack.cost,
                    rarity: stack.rarity ?? info?.rarity,
                    text: stack.text ?? info?.text
                ) + "\n\n" + note,
                artTint: rarityArtTint(stack.rarity ?? info?.rarity)
            )
        }
    }

    // MARK: Opponent (left panel)

    private static func opponentSections(_ snap: GameSnapshot, manuallyExcludedSecretCardIDs: Set<String> = []) -> [TrackerSectionData] {
        let db = CardDB.shared

        // 牌库中：若用户手动导入了对手牌表，优先按牌表显示剩余（标注「牌表」，不是日志确认）；
        // 否则：公开/已知的牌（例如对战开始时藏进对手牌库的莱恩国王） + 其余未知卡牌数量
        let bottomTotal = snap.opponentDeckBottom.reduce(0) { $0 + $1.count }
        var bottomLeft = bottomDeckCounts(snap.opponentDeckBottom)
        let knownDeckCount = snap.opponentKnownDeck.reduce(0) { $0 + $1.count }
        let opponentInsertedUnknown = snap.deckInsertionEvents
            .filter { !$0.ownerIsLocal }
            .reduce(0) { $0 + $1.unknownInDeckCount }
        var deckRows: [TrackerRowModel] = []
        if let plan = snap.opponentPlanProgress {
            for (i, stack) in plan.remainingStacks.enumerated() {
                let info = db.card(id: stack.cardID)
                deckRows.append(TrackerRowModel(
                    id: "opp-plan-\(stack.cardID)-\(i)",
                    cost: stack.cost,
                    cardID: stack.cardID,
                    name: stack.name,
                    count: stack.count,
                    flag: "牌表",
                    flagTint: TrackerTheme.rareBlue,
                    tooltip: cardTooltip(
                        name: stack.name,
                        cost: stack.cost,
                        rarity: stack.rarity ?? info?.rarity,
                        text: stack.text ?? info?.text
                    ) + "\n\n来自手动导入的对手牌表「\(plan.planName)」；已扣除对手已打出/揭示的牌，不是日志确认的牌库。",
                    artTint: rarityArtTint(stack.rarity ?? info?.rarity)
                ))
            }
            if deckRows.isEmpty {
                deckRows.append(TrackerRowModel(
                    id: "opp-plan-empty",
                    kind: .empty,
                    name: "牌表已全部打出",
                    tooltip: "导入的对手牌表里所有牌都已确认离开牌库。"
                ))
            }
        } else {
            for (i, stack) in snap.opponentKnownDeck.enumerated() {
                let key = "\(stack.cardID)|\(stack.cost)"
                let taken = min(stack.count, bottomLeft[key] ?? 0)
                if taken > 0 { bottomLeft[key] = (bottomLeft[key] ?? 0) - taken }
                let displayCount = stack.count - taken
                guard displayCount > 0 else { continue }
                let info = db.card(id: stack.cardID)
                deckRows.append(TrackerRowModel(
                    id: "opp-deck-known-\(stack.id)-\(i)",
                    cost: stack.cost,
                    cardID: stack.cardID,
                    name: stack.name,
                    count: displayCount,
                    flag: "已知",
                    flagTint: TrackerTheme.rareBlue,
                    tooltip: cardTooltip(
                        name: stack.name,
                        cost: stack.cost,
                        rarity: stack.rarity ?? info?.rarity,
                        text: stack.text ?? info?.text
                    ) + "\n\n这张牌因效果被放进/留在对手牌库，现已可知。",
                    artTint: rarityArtTint(stack.rarity ?? info?.rarity)
                ))
            }
            let unknownDeckCount = max(0, snap.opponent.deckCount - knownDeckCount - opponentInsertedUnknown)
            if unknownDeckCount > 0 {
                deckRows.append(TrackerRowModel(
                    id: "opp-deck-unknown",
                    kind: .unknown,
                    name: "未知卡牌",
                    count: unknownDeckCount,
                    tooltip: knownDeckCount > 0
                        ? "这些牌仍未公开；上方列出的已知牌已从数量里扣除。"
                        : "对手牌库里剩下的牌：日志不会公开，只能知道数量。",
                    showCount: true
                ))
            }
            if deckRows.isEmpty && bottomTotal > 0 {
                deckRows.append(TrackerRowModel(
                    id: "opp-deck-only-bottom",
                    kind: .empty,
                    name: "其余牌均在牌库底",
                    tooltip: "对手牌库中剩余的可显示牌都已在「牌库底」分区。"
                ))
            }
        }

        if opponentInsertedUnknown > 0,
           let insertedRow = unknownInsertedDeckRow(snap, ownerIsLocal: false) {
            deckRows.append(insertedRow)
        }

        // 手牌中：日志里能确认的牌（例如后手幸运币、被揭示的牌）+ 其余未知手牌
        var handRows: [TrackerRowModel] = []
        for item in snap.opponentKnownHand {
            let info = db.card(id: item.cardID)
            let meta = handMetaText(item)
            handRows.append(TrackerRowModel(
                id: "opp-hand-\(item.id)",
                cost: item.cost,
                cardID: item.cardID,
                name: item.name,
                flag: item.isCoin ? "后手" : "已知",
                flagTint: item.isCoin ? TrackerTheme.gold : TrackerTheme.rareBlue,
                trailing: meta.isEmpty ? nil : meta,
                trailingTint: TrackerTheme.textDim,
                tooltip: cardTooltip(name: item.name, cost: item.cost, rarity: item.rarity ?? info?.rarity, text: item.text ?? info?.text) + handMetaTooltip(item),
                artTint: rarityArtTint(item.rarity ?? info?.rarity)
            ))
        }
        let unknownHand = max(0, snap.opponent.handCount - snap.opponentKnownHand.count)
        if unknownHand > 0 {
            handRows.append(TrackerRowModel(
                id: "opp-hand-unknown",
                kind: .unknown,
                name: "未知卡牌",
                count: unknownHand,
                tooltip: "对手还有 \(unknownHand) 张手牌没有公开。",
                showCount: true
            ))
        }

        // 其他：奥秘 → 已打出的牌（同名合并）
        var otherRows: [TrackerRowModel] = []
        for secret in snap.opponentSecrets {
            let info = db.card(id: secret.cardID)
            otherRows.append(TrackerRowModel(
                id: "opp-secret-\(secret.id)",
                cost: info?.cost ?? 0,
                cardID: secret.cardID,
                name: secret.name,
                flag: "奥秘",
                flagTint: TrackerTheme.gold,
                trailing: "\(TrackerFocus.roundLabel(secret.turn)) \(secret.isActive ? "未触发" : "已触发")",
                trailingTint: secret.isActive ? TrackerTheme.gold : TrackerTheme.textFaint,
                tooltip: cardTooltip(name: secret.name, cost: info?.cost, rarity: info?.rarity, text: info?.text),
                muted: !secret.isActive,
                artTint: secret.isActive ? Color(hex: 0x3F7FE8) : rarityArtTint(info?.rarity)
            ))
        }
        var order: [String] = []
        var grouped: [String: (first: PlayedCardInfo, count: Int)] = [:]
        for played in snap.opponentPlayed.reversed() {
            if let cur = grouped[played.cardID] {
                grouped[played.cardID] = (cur.first, cur.count + 1)
            } else {
                grouped[played.cardID] = (played, 1)
                order.append(played.cardID)
            }
        }
        for cardID in order {
            guard let g = grouped[cardID] else { continue }
            let info = db.card(id: cardID)
            otherRows.append(TrackerRowModel(
                id: "opp-played-\(cardID)",
                cost: g.first.cost,
                cardID: g.first.cardID,
                name: g.first.name,
                count: g.count,
                trailing: TrackerFocus.roundLabel(g.first.turn),
                trailingTint: TrackerTheme.textFaint,
                tooltip: cardTooltip(name: g.first.name, cost: g.first.cost, rarity: info?.rarity, text: info?.text),
                artTint: rarityArtTint(info?.rarity)
            ))
        }

        var sections: [TrackerSectionData] = []
        sections.append(TrackerSectionData(id: "opp-deck", title: "牌库中", count: max(0, snap.opponent.deckCount - bottomTotal), rows: deckRows))
        if !snap.opponentDeckBottom.isEmpty {
            sections.append(TrackerSectionData(
                id: "opp-deck-bottom",
                title: "牌库底",
                count: bottomTotal,
                rows: bottomDeckRows(snap.opponentDeckBottom, idPrefix: "opp-bottom", note: "这张牌因效果被置于对手牌库底。")
            ))
        }
        sections.append(TrackerSectionData(id: "opp-hand", title: "手牌中", count: snap.opponent.handCount, rows: handRows))
        sections.append(TrackerSectionData(id: "opp-board", title: "场面", count: snap.opponentBoard.count, rows: boardRows(snap.opponentBoard, idPrefix: "opp-board")))
        if !snap.opponentAuras.isEmpty {
            let rows = snap.opponentAuras.sorted { $0.active && !$1.active }.map { aura -> TrackerRowModel in
                let info = db.card(id: aura.cardID)
                let name = db.displayName(for: aura.cardID)
                return TrackerRowModel(id: "aura-" + String(aura.id), cost: info?.cost ?? 0,
                    cardID: aura.cardID, name: name, flag: "光环",
                    trailing: aura.active ? "生效中" : "已离场",
                    trailingTint: aura.active ? TrackerTheme.gold : TrackerTheme.textFaint,
                    tooltip: cardTooltip(name: name, cost: info?.cost, rarity: info?.rarity, text: info?.text),
                    muted: !aura.active)
            }
            sections.append(TrackerSectionData(id: "opp-auras", title: "光环记录", count: rows.count, rows: rows))
        }
        if !snap.opponentQuests.isEmpty {
            let rows = snap.opponentQuests.sorted { $0.active && !$1.active }.map { q -> TrackerRowModel in
                let card = db.card(id: q.cardID)
                let name = db.displayName(for: q.cardID)
                let status: String
                if let total = q.total, total > 0 {
                    status = q.progress >= total ? "已完成" : (q.active ? "\(q.progress)/\(total)" : "已离场")
                } else { status = q.active ? "进行中" : "已离场" }
                return TrackerRowModel(id: "quest-\(q.id)", cost: card?.cost ?? 0, cardID: q.cardID,
                    name: name, flag: q.objective ? "目标" : "任务", trailing: status,
                    trailingTint: q.active ? TrackerTheme.gold : TrackerTheme.textFaint,
                    tooltip: cardTooltip(name: name, cost: card?.cost, rarity: card?.rarity, text: card?.text), muted: !q.active)
            }
            sections.append(TrackerSectionData(id: "opp-quests", title: "任务记录", count: rows.count, rows: rows))
        }
        sections.append(TrackerSectionData(id: "opp-other", title: snap.opponentSecrets.isEmpty ? "出牌记录" : "出牌与奥秘", count: snap.opponentPlayed.count + snap.opponentSecrets.count, rows: otherRows))

        // 奥秘助手：还有未揭晓的奥秘时列出候选（按职业 / 模式筛过）
        let manualCandidates = SecretHelper.manuallyExcluding(snap.secretCandidates, cardIDs: manuallyExcludedSecretCardIDs)
        if !manualCandidates.isEmpty {
            let possible = manualCandidates.filter { !$0.isExcluded }.count
            let rows: [TrackerRowModel] = manualCandidates.map { cand in
                let info = db.card(id: cand.cardID)
                var tip = cardTooltip(name: cand.name, cost: cand.cost, rarity: info?.rarity, text: info?.text)
                tip += cand.isExcluded
                    ? "\n\n已排除：\(cand.reason ?? "与已知信息不符")"
                    : "\n\n对手当前未揭晓奥秘的候选之一（按职业与模式筛选），只是候选，不是确定答案。\n点击可手动标记为已排除。"
                return TrackerRowModel(
                    id: "opp-secret-cand-\(cand.cardID)",
                    cost: cand.cost,
                    cardID: cand.cardID,
                    name: cand.name,
                    flag: cand.isExcluded ? "排除" : "可能",
                    flagTint: cand.isExcluded ? TrackerTheme.textFaint : TrackerTheme.gold,
                    tooltip: tip,
                    muted: cand.isExcluded,
                    artTint: cand.isExcluded ? Color(hex: 0x5A667E) : Color(hex: 0x3F7FE8),
                    isSecretCandidate: true
                )
            }
            sections.append(TrackerSectionData(id: "opp-secret-candidates", title: "奥秘候选", count: possible, rows: rows))
        }
        return sections
    }

    /// 对手已知手牌的紧凑元数据：「T3 · +2/+1 · 锻造」
    private static func handMetaText(_ item: HandCardItem) -> String {
        var parts: [String] = []
        if let turn = item.drawnTurn { parts.append(TrackerFocus.roundLabel(turn)) }
        if item.buffAttack != 0 || item.buffHealth != 0 { parts.append("+\(item.buffAttack)/+\(item.buffHealth)") }
        if item.isForged { parts.append("锻造") }
        return parts.joined(separator: " · ")
    }

    private static func handMetaTooltip(_ item: HandCardItem) -> String {
        var parts: [String] = []
        if let turn = item.drawnTurn { parts.append("\(TrackerFocus.roundLabel(turn))抽到") }
        if item.buffAttack != 0 || item.buffHealth != 0 { parts.append("手牌增益 +\(item.buffAttack)/+\(item.buffHealth)") }
        if item.isForged { parts.append("已锻造") }
        return parts.isEmpty ? "" : "\n\n" + parts.joined(separator: " · ")
    }

    private static func statusTint(_ status: String) -> Color {
        switch status {
        case "已打出": return TrackerTheme.textDim
        case "已阵亡": return Color(hex: 0xFF8B7A)
        case "被移出", "已移出": return Color(hex: 0xB99CFF)
        case "奥秘": return TrackerTheme.gold
        default: return TrackerTheme.textFaint
        }
    }
}
