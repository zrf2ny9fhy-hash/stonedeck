import SwiftUI
import AppKit
import StoneDeckCore

/// 悬浮窗分栏：左侧记录对手，右侧记录自己（仿 Firestone 局内双栏记牌器）。
enum TrackerSide {
    case opponent
    case local
}

extension TrackerSide {
    var key: String { self == .local ? "local" : "opponent" }
}

/// Firestone `decktracker-widget-icon`：最小化后留在原窗口位置的 80×80 火焰小图标。
/// 视觉取 `decktracker_widget_idle.svg`：`#07081f` 底、radial `#302380 → #18182b`（70%）、
/// 外框与内缩 4pt 的内框各 1px `#9fb6d7`、中央火焰 `#9fb6d7`（悬停切 active 态更亮）。点击恢复展开。
struct TrackerWidgetIconView: View {
    let side: TrackerSide
    let restore: () -> Void
    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Button(action: restore) {
            ZStack {
                TrackerTheme.color7
                RadialGradient(
                    colors: [Color(hex: 0x302380).opacity(0.7), Color(hex: 0x18182B).opacity(0.7)],
                    center: .center,
                    startRadius: 0,
                    endRadius: 42
                )
                Image(systemName: "flame.fill")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(hovering ? Color.white : TrackerTheme.color1)
                    .shadow(color: hovering ? TrackerTheme.color1.opacity(0.65) : .clear, radius: 5)
                Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1)
                Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1).padding(4)
            }
            .frame(width: 80, height: 80)
            .contentShape(Rectangle())
            .scaleEffect(pressed ? 1.1 : 1)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onLongPressGesture(minimumDuration: 0, maximumDistance: 6, pressing: { pressing in
            withAnimation(.easeOut(duration: 0.12)) { pressed = pressing }
        }, perform: {})
        .animation(.easeOut(duration: 0.14), value: hovering)
        .compositingGroup()
        .shadow(color: .black.opacity(0.75), radius: 5, x: 0, y: 0)
        .help("展开\(side == .local ? "我方" : "对手")记牌器")
        .accessibilityLabel("展开\(side == .local ? "我方" : "对手")记牌器")
    }
}

struct TrackerPanelView: View {
    @ObservedObject var model: AppModel
    let side: TrackerSide
    /// 分节区内容实际高度（用于判断是否需要显示「滚动查看全部」提示）
    @State var focus: TrackerFocus = .all
    @State var expandedStats = false
    var initialMana: Int? = nil
    @State var draws = 1
    @State var searching = false
    @State var query = ""
    @State private var searchCollapsed: Set<String> = []
    @State private var collapsed: Set<String> = []
    private var compact: Bool { model.compactPanels.contains(side.key) }
    @State private var bodyContentHeight: CGFloat = 0
    /// 面板当前实际高度：由几何信息实时测量（用户拖动窗口改大小时随窗口变化，用于滚动视口上限）
    @State private var headerHeight: CGFloat = 0
    @State private var measuredPanelHeight: CGFloat = 0

    static let panelWidth = TrackerTheme.width
    private var userSize: CGSize? { model.overlayPanelSizes[side.key] }
    /// 用户手动缩放时的面板高度（拖动中优先用实测值，实时跟随窗口；自动高度模式为 nil）。
    private var userPanelHeight: CGFloat? {
        guard userSize != nil else { return nil }
        return measuredPanelHeight > 0 ? measuredPanelHeight : userSize?.height
    }

    var body: some View {
        Group {
            if model.minimizedPanels.contains(side.key) {
                // Firestone 最小化：整块面板收起为 80×80 火焰小图标（decktracker-widget-icon），点击恢复。
                TrackerWidgetIconView(side: side) { model.restorePanel(side) }
            } else {
                expandedBody
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private var expandedBody: some View {
        Group {
            // 用户手动拖过尺寸后，内容直接填满窗口（窗口尺寸就是唯一真源）：
            // 拖动过程中不再依赖 @Published 尺寸回写，避免 SwiftUI 慢一拍重排导致的抖动。
            if userSize == nil {
                panelBody.frame(width: TrackerTheme.width, alignment: .top)
            } else {
                panelBody.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: TrackerPanelHeightKey.self, value: proxy.size.height)
            }
        )
        .onPreferenceChange(TrackerPanelHeightKey.self) { height in
            if abs(height - measuredPanelHeight) > 0.5 { measuredPanelHeight = height }
        }
        .background(TrackerPanelBackground())
        // Firestone 记牌器：直角面板 + 外投影（decktracker-overlay.component.scss .root / .backdrop），无圆角、无渐变描边。
        .compositingGroup()
        .shadow(color: .black.opacity(0.75), radius: 5, x: 0, y: 0)
    }

    private var panelBody: some View {
        VStack(spacing: 0) {
            TrackerTitleBar(model: model, side: side)
            if model.isShowingDeckPreview, let preview = model.previewDeck {
                TrackerDeckPreviewContent(model: model, deck: preview, panelHeight: userPanelHeight)
            } else if let snap = model.snapshot {
                TrackerHeroHeader(model: model, snapshot: snap, side: side)
                    .background(GeometryReader { geometry in
                        Color.clear.preference(key: CombatHeaderHeightKey.self, value: geometry.size.height)
                    })
                    .onPreferenceChange(CombatHeaderHeightKey.self) { headerHeight = $0 }
                if !compact, model.showCounters, countersVisible(snapshot: snap) {
                    TrackerCountersStrip(
                        counters: side == .local ? snap.localCounters : snap.opponentCounters,
                        peaks: side == .local ? snap.localPeaks : snap.opponentPeaks
                    )
                }
                if !compact && side == .local {
                    CombatRecordSummary(stats: model.winStats(), expanded: $expandedStats)
                }
                if side == .local && snap.phase == .ended {
                    TrackerResultStrip(snapshot: snap)
                }
                if snap.phase == .mulligan {
                    TrackerNotice(icon: "arrow.2.squarepath", tint: TrackerTheme.gold, text: "换牌阶段 · 留牌 / 换牌会实时同步")
                }
                // 分节列表放进滚动视口：内容少时与内容等高，内容多（牌库/手牌/其他很长）时高度封顶、在面板内滚动，
                // 保证整块面板始终完整落在屏幕可见区域内（窗口控制器按同样公式限制面板高度）。
                CombatNavigation(selection: $focus, searching: $searching, secrets: side == .opponent ? snap.opponentSecrets.filter { $0.isActive }.count : 0)
                if searching {
                    CombatSearch(query: $query, searching: $searching)
                }
                let limit = bodyViewportLimit(snapshot: snap)
                let overflows = bodyContentHeight > limit + 1
                ScrollViewReader { scroll in
                    ScrollView(.vertical, showsIndicators: overflows) {
                        VStack(spacing: 0) {
                            Color.clear.frame(height: 0).id("combat-top")
                            if !compact && side == .local && expandedStats { TrackerStatsBlock(stats: model.winStats()) }
                            TrackerBody(
                                snapshot: snap,
                                side: side,
                                focus: focus,
                                mana: initialMana,
                                collapsed: query.isEmpty ? $collapsed : $searchCollapsed,
                                draws: $draws,
                                query: query,
                                linkSource: model.activeLinkSource,
                                recentHandIDs: model.recentlyDrawnHandIDs,
                                manuallyExcludedSecretCardIDs: model.manuallyExcludedSecretCardIDs,
                                onRowHover: { row, sectionID, inside in
                                    model.setTrackerRowHover(
                                        cardID: row.cardID,
                                        name: row.name,
                                        rowID: row.id,
                                        sectionID: sectionID,
                                        inside: inside
                                    )
                                },
                                onSecretCandidateTap: { model.toggleSecretCandidateExclusion($0) }
                            )
                        }
                            .padding(.top, 2)
                            .padding(.bottom, 1)
                            .background(
                                GeometryReader { proxy in
                                    Color.clear.preference(key: TrackerBodyHeightKey.self, value: proxy.size.height)
                                }
                            )
                    }
                    .id("\(snap.gameCreatedToken)-\(focus.rawValue)")
                    .frame(maxHeight: userSize == nil ? limit : .infinity)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: query) { _, _ in
                        searchCollapsed.removeAll()
                        scroll.scrollTo("combat-top", anchor: .top)
                        CardTooltipController.shared.dismissAll()
                        model.clearTrackerRowHover()
                    }
                    .onChange(of: expandedStats) { _, open in
                        if open { scroll.scrollTo("combat-top", anchor: .top) }
                    }
                }
                .onChange(of: focus) { _, _ in
                    CardTooltipController.shared.dismissAll()
                    model.clearTrackerRowHover()
                }
                .onChange(of: searching) { _, open in
                    if !open { query = "" }
                    NotificationCenter.default.post(name: .trackerContentChanged, object: model)
                }
                .onChange(of: compact) { _, _ in
                    expandedStats = false
                    CardTooltipController.shared.dismissAll()
                    model.clearTrackerRowHover()
                    NotificationCenter.default.post(name: .trackerContentChanged, object: model)
                }
                .onChange(of: snap.gameCreatedToken) { _, _ in
                    searching = false
                    query = ""
                    collapsed.removeAll()
                    draws = 1
                    focus = .all
                    expandedStats = false
                }
                .onChange(of: snap.phase) { _, phase in
                    if phase == .ended { focus = .all }
                }
            } else {
                TrackerWaiting(side: side)
            }
        }
        .onChange(of: model.isShowingDeckPreview) { _, _ in
            searching = false
            query = ""
            focus = .all
            expandedStats = false
        }
        .onPreferenceChange(TrackerBodyHeightKey.self) { height in
            if abs(height - bodyContentHeight) > 0.5 {
                bodyContentHeight = height
                NotificationCenter.default.post(name: .trackerContentChanged, object: model)
            }
        }
    }

    /// 可滚动分节区的最大高度 = 屏幕可见高度 − 上下留白（56）− 固定头部（标题栏 24 + 英雄头 60 + 我方统计表 + 结算条/换牌提示）。
    private func bodyViewportLimit(snapshot snap: GameSnapshot) -> CGFloat {
        let visible = NSScreen.main?.visibleFrame.height ?? 886
        // 用户手动缩放面板时，用实测的窗口高度：拖动过程中滚动视口随窗口实时收放，不必等尺寸回写。
        // 自动高度模式（userSize == nil）仍按屏幕可用高度计算，否则会用「实测高度」反过来限制内容，
        // 让本次布局的 fittingSize 锁死在上一次高度（面板无法随内容长高）。
        let panelMax: CGFloat
        if userSize != nil, measuredPanelHeight > 0 {
            panelMax = measuredPanelHeight
        } else {
            panelMax = userSize?.height ?? max(240, visible - 56)
        }
        // 英雄头包含职业、身份、法力与资源栏。窄窗始终保留至少一行牌的滚动空间。
        let title = TrackerTheme.controlBarHeight + (snap.phase == .ended ? 0 : TrackerTheme.titleRowHeight * (compact ? 1 : 2))
        var fixed: CGFloat = title + (headerHeight > 0 ? headerHeight : (side == .local ? 99 : 60))
        if !compact, model.showCounters, countersVisible(snapshot: snap) { fixed += TrackerCountersStrip.height }
        fixed += 25 + (side == .local && !compact ? 21 : 0) // 分区导航与可展开的战绩摘要
        if searching { fixed += 26 }
        if side == .local && snap.phase == .ended { fixed += 24 }
        if snap.phase == .mulligan { fixed += 22 }
        return max(24, panelMax - fixed)
    }

    private func countersVisible(snapshot snap: GameSnapshot) -> Bool {
        let counters = side == .local ? snap.localCounters : snap.opponentCounters
        let peaks = side == .local ? snap.localPeaks : snap.opponentPeaks
        return !counters.isEmpty || peaks.peakMana > 0 || peaks.peakHealth > 0
    }
}

private struct CombatHeaderHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct TrackerBodyHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 面板自身高度（用于拖动改大小时实时计算滚动视口上限，不依赖模型回写）。
struct TrackerPanelHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 开局前的整副卡组预览（来自炉石 `Decks.log` 的「开始匹配」卡组）。
struct TrackerDeckPreviewContent: View {
    @ObservedObject var model: AppModel
    let deck: Deck
    /// 用户手动缩放后的面板高度；nil = 自动高度（按屏幕可用高度计算视口）。
    var panelHeight: CGFloat? = nil
    @State private var bodyContentHeight: CGFloat = 0

    var body: some View {
        let limit = bodyViewportLimit()
        let overflows = bodyContentHeight > limit + 1
        VStack(spacing: 0) {
            TrackerDeckPreviewHeader(model: model, deck: deck)
            if let notice = model.arenaPickNotice {
                TrackerNotice(
                    icon: "pencil.and.list.clipboard",
                    tint: TrackerTheme.gold,
                    text: notice
                )
            } else if model.deckEditorPreviewActive {
                TrackerNotice(
                    icon: "pencil.and.list.clipboard",
                    tint: TrackerTheme.gold,
                    text: "套牌编辑中 · 已选 \(deck.totalCards) 张，实时跟随"
                )
            } else {
                TrackerNotice(
                    icon: "checkmark.circle.fill",
                    tint: TrackerTheme.winGreen,
                    text: model.previewRankText.map { $0 + " · 已读取套牌" } ?? "已从炉石读取整套卡组 · 开局后牌库实时更新"
                )
            }
            ScrollView(.vertical, showsIndicators: false) {
                TrackerSectionsBody(
                    sections: TrackerRows.previewSections(deck: deck),
                    mode: .unknown,
                    showsSectionHeaders: false, collapsed: .constant([])
                )
                    .padding(.top, 2)
                    .padding(.bottom, 1)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(key: TrackerBodyHeightKey.self, value: proxy.size.height)
                        }
                    )
            }
            .frame(maxHeight: overflows ? max(80, limit - 21) : limit)
            .scrollBounceBehavior(.basedOnSize)
            if overflows {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .heavy))
                    Text("下方还有内容 · 滚动查看全部")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(TrackerTheme.textDim)
                .frame(maxWidth: .infinity)
                .frame(height: 21)
                .background(TrackerTheme.panelBottom.opacity(0.92))
                .overlay(alignment: .top) {
                    Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
                }
                .allowsHitTesting(false)
            }
        }
        .onPreferenceChange(TrackerBodyHeightKey.self) { height in
            if abs(height - bodyContentHeight) > 0.5 { bodyContentHeight = height }
        }
    }

    private func bodyViewportLimit() -> CGFloat {
        let visible = NSScreen.main?.visibleFrame.height ?? 886
        let panelMax = panelHeight ?? max(240, visible - 56)
        let fixed: CGFloat = 24 + 60 + 22
        return max(120, panelMax - fixed)
    }
}

struct TrackerDeckPreviewHeader: View {
    @ObservedObject var model: AppModel
    let deck: Deck

    private var subtitle: String {
        var parts: [String] = []
        if let hc = deck.heroClass, hc != .neutral { parts.append(hc.displayName) }
        parts.append("\(deck.totalCards) 张")
        if let fmt = deck.format, !fmt.isEmpty { parts.append(fmt) }
        return parts.joined(separator: " · ")
    }

    private var badgeText: String {
        if model.arenaDraftInProgress { return "选牌中" }
        if model.deckEditorPreviewActive { return "编辑中" }
        return model.previewDeckKind == .arena ? "竞技场" : "已选卡组"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            ClassBadge(heroClass: deck.heroClass ?? .neutral, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(deck.name)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(TrackerTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .layoutPriority(1)
                    Text(badgeText)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(TrackerTheme.winGreen)
                        .padding(.horizontal, 4)
                        .frame(height: 13)
                        .fixedSize()
                        .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(TrackerTheme.winGreen.opacity(0.16)))
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(TrackerTheme.winGreen.opacity(0.34), lineWidth: 0.8))
                }
                Text(subtitle)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(TrackerTheme.textFaint)
                    .lineLimit(1)
                DeckRuneStrip(
                    requirement: deck.runeRequirement(),
                    slots: model.previewDeckKind != .arena && model.deckEditorPreviewActive ? model.deckEditorRuneSlots : nil,
                    provisional: model.arenaPreviewPending
                )
            }
            Spacer(minLength: 2)
        }
        .padding(.horizontal, 7)
        .frame(height: 60)
        .background(TrackerTheme.heroBar)
    }
}

struct TrackerPanelBackground: View {
    var body: some View {
        // Firestone decktracker-overlay：.backdrop 背景 #07081f、opacity 0.7，铺满整块面板。
        TrackerTheme.color7.opacity(TrackerTheme.panelOpacity)
    }
}

// MARK: - Title bar（Firestone decktracker-control-bar + title-bar）

/// 顶部 30pt 控制栏 + 30pt 标题行，逐项对齐 Firestone 开源组件：
/// - `decktracker-control-bar.component.ts`：logo 左，controls 右，顺序 bug → settings → minimize → close；
///   按钮 30×30，图标色 #9fb6d7，hover 背景 #303352，关闭键 hover 反色（#9fb6d7 底 + #101530 图标）。
/// - `decktracker-title-bar`：牌组名格（30 高、1px #9fb6d7 边框、#07081f 底、serif 14、右端复制图标）
///   + 两个 60×30 计数格（#1f2142 底、1px #9fb6d7 边框、30pt 图标区 + 24×24 #07081f 数字格、serif bold 13）。
struct TrackerTitleBar: View {
    @ObservedObject var model: AppModel
    let side: TrackerSide
    @State private var clockOpen = false
    @State private var hoveredControl: String?
    @State private var copiedTitle = false

    private var compact: Bool { model.compactPanels.contains(side.key) }

    private var phaseText: String {
        if model.isShowingDeckPreview {
            if model.arenaDraftInProgress { return "选牌" }
            if model.deckEditorPreviewActive { return "编辑" }
            return model.previewDeckKind == .arena ? "竞技场" : "已选"
        }
        guard let snap = model.snapshot else { return "待机" }
        switch snap.phase {
        case .mulligan: return "换牌"
        case .playing: return "回合 \(snap.round)"
        case .ended: return "结束"
        }
    }

    /// 计时器只在实时对局的 playing 阶段显示（v2.1.6：点击标题栏计时器展开双方累计）。
    private var turnTimerStart: Double? {
        guard !model.isShowingDeckPreview, let snap = model.snapshot, snap.phase == .playing,
              !model.isDemoRunning else { return nil }
        return snap.actionClock.start ?? snap.turnStartedAtSeconds
    }

    private var acting: Bool {
        guard !model.isShowingDeckPreview, let snap = model.snapshot else { return false }
        return side == .local ? snap.isLocalTurn : snap.isOpponentTurn
    }

    private var sideLabel: String { side == .opponent ? "对手" : "我方" }

    private var player: PlayerSnapshot? {
        guard let snap = model.snapshot else { return nil }
        return side == .local ? snap.local : snap.opponent
    }

    /// 牌组名格：我方显示识别到的我方身份（BattleTag，其次账号 ID）；无快照的选牌预览沿用上次识别的身份。
    /// 对手侧按 Firestone 习惯显示对手名（没有名字时显示职业）；两侧都未识别时回退到卡组名。
    private var deckNameText: String {
        if side == .local {
            if let identity = player?.trackerIdentity { return identity }
            if let stored = model.storedLocalIdentity { return stored }
        }
        if model.isShowingDeckPreview {
            return model.previewDeck?.name ?? model.deckTitle
        }
        guard let p = player else { return model.deckTitle }
        if side == .local { return model.deckTitle }
        if let name = PlayerSnapshot.realName(from: p.name) { return name }
        return p.heroClass == .neutral ? "对手" : "\(p.heroClass.displayName) · 对手"
    }

    /// 标题栏身份格的悬停说明：显示完整身份、账号 ID 与当前卡组名。
    private var deckNameHelp: String {
        var lines: [String] = [deckNameText]
        if side == .local {
            if let p = player {
                var bits: [String] = []
                if let name = p.realName { bits.append("我方 \(name)") }
                if let id = p.accountID { bits.append("账号 ID \(id)") }
                if !bits.isEmpty { lines.append(bits.joined(separator: " · ")) }
            }
            let deck = model.isShowingDeckPreview ? (model.previewDeck?.name ?? model.deckTitle) : model.deckTitle
            if !deck.isEmpty { lines.append("卡组：\(deck)") }
        }
        return lines.joined(separator: "\n")
    }

    /// 标题格右端复制按钮要复制的身份：双方都复制识别到的 BattleTag（其次账号 ID），不是卡组代码。
    /// 我方在没有快照的选牌预览阶段沿用上次识别的我方身份；对手只取当前快照。
    private var titleCopyText: String? {
        let identity: String? = {
            if side == .local {
                return player?.trackerIdentity ?? model.storedLocalIdentity
            }
            return player?.trackerIdentity
        }()
        guard let identity else { return nil }
        let trimmed = identity.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var copyButtonHelp: String {
        if copiedTitle {
            return side == .opponent ? "已复制对手 ID" : "已复制我方 ID"
        }
        if titleCopyText == nil {
            return side == .opponent ? "尚未识别到对手 ID" : "尚未识别到我方 ID"
        }
        return side == .opponent ? "复制对手 ID" : "复制我方 ID"
    }

    private func copyTitleIdentity() {
        guard let text = titleCopyText else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copiedTitle = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copiedTitle = false }
    }

    /// 只有真正在对局中（换牌 / 进行中）才显示标题行 + 信息行；
    /// 对局结束、待机页面、选牌/选套牌预览阶段都直接省去这两行，只保留控制栏。
    private var showHeaderRows: Bool {
        guard !model.isShowingDeckPreview, let snap = model.snapshot else { return false }
        return snap.phase != .ended
    }

    var body: some View {
        VStack(spacing: 0) {
            controlBar
            if showHeaderRows {
                // 标题行 + 信息行共用一圈 1pt 外框，内部用 1pt 分隔线，避免相邻描边叠成粗线。
                VStack(spacing: 0) {
                    titleRow
                    if !compact {
                        infoRow
                    }
                }
                .overlay(Rectangle().strokeBorder(TrackerTheme.color1, lineWidth: 1))
            }
        }
    }

    // MARK: 控制栏（30pt）

    private var controlBar: some View {
        HStack(spacing: 0) {
            // Firestone control-bar `.logo`：width 73px / height 20px / margin-left 10px（火焰图标 + 衬线应用名）。
            HStack(spacing: 7) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(TrackerTheme.color1)
                Text("stonedeck")
                    .lineLimit(1).minimumScaleFactor(0.64)
                    .font(.system(size: 15, weight: .regular, design: .serif))
                    .foregroundStyle(TrackerTheme.color1)
            }
            .padding(.leading, 10)
            .help("\(AppVersion.title) \(AppVersion.short)")
            Spacer(minLength: 2)
            // Firestone control-bar `.controls` 顺序固定为 bug → settings → minimize → close，四个按钮始终渲染（含选牌预览 / 精简模式）。
            // 与 Firestone control-bug / control-settings 同映射：bug 打开设置里的问题反馈/诊断页；齿轮打开设置窗口（记牌器悬浮窗设置）。
            controlButton(id: "bug", icon: "ladybug.fill", iconSize: 15.5, help: "问题反馈与诊断（打开主界面 › 工具 › 开发者诊断）") {
                NotificationCenter.default.post(name: .openTrackerDiagnostics, object: nil)
            }
            controlButton(id: "settings", icon: "gearshape.fill", iconSize: 15, help: "记牌器设置（打开主界面 › 工具 › 记牌器悬浮窗）") {
                NotificationCenter.default.post(name: .openTrackerSettings, object: nil)
            }
            controlButton(id: "minimize", icon: nil, help: "最小化（收起为小图标，点击图标恢复）") {
                model.minimizePanel(side)
            }
            controlButton(id: "close", icon: "xmark", iconSize: 12.5, help: "关闭记牌器悬浮窗（下一局自动恢复，也可从菜单栏重新显示）", isClose: true) {
                model.dismissOverlay()
            }
        }
        .frame(height: TrackerTheme.controlBarHeight)
        .background(TrackerTheme.color7)
    }

    private func controlButton(id: String, icon: String?, iconSize: CGFloat = 15, help: String, isClose: Bool = false, active: Bool = false, action: @escaping () -> Void) -> some View {
        let hovering = hoveredControl == id
        let base: Color = active ? TrackerTheme.gold : TrackerTheme.color1
        let fg: Color = hovering ? (isClose ? TrackerTheme.color6 : TrackerTheme.color1) : base
        return Button(action: action) {
            Group {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: iconSize, weight: .regular))
                } else {
                    // Firestone `control_minimize.svg`：约 12×2.4 的短横线（非 SF minus 的小横杠）。
                    Rectangle().fill(fg).frame(width: 12, height: 2.4)
                }
            }
            .foregroundStyle(fg)
            .frame(width: 30, height: 30)
            .background(hovering ? (isClose ? TrackerTheme.color1 : TrackerTheme.color4) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredControl = id } else if hoveredControl == id { hoveredControl = nil }
        }
        .help(help)
        .accessibilityLabel(help)
    }

    // MARK: 标题行（30pt）：牌组名格 + 手牌 / 牌库计数格

    /// Firestone `decktracker-title-bar`：`decktracker-deck-name`（flex 占满剩余）+ `decktracker-cards-recap`（固定 120px = 两个 60px `.recap`）。
    /// 三个框紧贴无间距（`title-bar` 为 flex 无 gap）；相邻 1px 边框叠成 Firestone 同款 2px 亮色接缝。
    private var titleRow: some View {
        HStack(spacing: 0) {
            deckNameCell
            recapCell(icon: "rectangle.portrait.on.rectangle.portrait", value: recapHandCount, help: "\(sideLabel)手牌数")
            recapCell(icon: "rectangle.stack", value: recapDeckCount, help: "\(sideLabel)牌库剩余")
        }
        .frame(height: TrackerTheme.titleRowHeight)
    }

    /// 待机 / 选牌预览阶段只预览卡组，不沿用上一局残留快照里的手牌、牌库计数（统一显示 0）。
    private var recapHandCount: Int {
        if model.isShowingDeckPreview { return 0 }
        return player?.handCount ?? 0
    }

    private var recapDeckCount: Int {
        if model.isShowingDeckPreview { return 0 }
        return player?.deckCount ?? 0
    }

    /// Firestone `decktracker-deck-name`：height 30（border-box）、1px `--color-1` 边框、`--color-7` 底、padding-left 3 / right 10、
    /// Sumana 14 `--color-1` 单行省略；右端 `copy-deckstring` margin-left 7（始终显示）。
    private var deckNameCell: some View {
        HStack(spacing: 7) {
            Text(deckNameText)
                .font(.system(size: 14, weight: .regular, design: .serif))
                .foregroundStyle(TrackerTheme.color1)
                .lineLimit(1)
                // 长 BattleTag（如「山有木丨木有丶枝#5277」「瘦长的法师#59633」）优先整体缩放显示完整 #编号，
                // 不先省略；layoutPriority 保证先压缩文字宽度而不是把剩余宽度分给 Spacer。
                .minimumScaleFactor(0.5)
                .allowsTightening(true)
                .layoutPriority(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(deckNameHelp)
            Button { copyTitleIdentity() } label: {
                Image(systemName: copiedTitle ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(copiedTitle ? TrackerTheme.winGreen : TrackerTheme.color1)
                    .frame(width: 22, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(copyButtonHelp)
            .accessibilityLabel(copyButtonHelp)
        }
        .padding(.leading, 4)
        .padding(.trailing, 11)
        .frame(maxWidth: .infinity, minHeight: TrackerTheme.titleRowHeight, maxHeight: TrackerTheme.titleRowHeight)
        .background(TrackerTheme.color7)
    }

    /// Firestone `decktracker-cards-recap` `.recap`：60×30（border-box）+ 1px 边框 + padding 2 + `--color-5` 底。
    /// 内容区 54×24：左 `.icon` 30 宽居中，右 `.count` 24×24 `--color-7` 底。
    private func recapCell(icon: String, value: Int, help: String) -> some View {
        HStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(TrackerTheme.color1)
                .frame(width: 30, height: 24)
            Text("\(value)")
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundStyle(TrackerTheme.color1)
                .frame(width: 24, height: 24)
                .background(TrackerTheme.color7)
        }
        .frame(width: 60, height: TrackerTheme.titleRowHeight)
        .background(TrackerTheme.color5)
        .overlay(alignment: .leading) { Rectangle().fill(TrackerTheme.color1).frame(width: 1) }
        .help(help)
        .accessibilityLabel("\(help)：\(value)")
    }

    // MARK: 信息行（30pt）：阵营 / 计时 / 回合·模式（Firestone winrate-recap 同款 60×30 格）

    private var infoRow: some View {
        HStack(spacing: 0) {
            infoCell(text: sideLabel, help: "当前面板：\(sideLabel)")
            if let turnStart = turnTimerStart, let snap = model.snapshot {
                Button { clockOpen.toggle() } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let text = TurnTimerChip.elapsedText(startSeconds: turnStart, now: context.date) ?? "—"
                        infoCellLabel(text: text, active: clockOpen)
                    }
                }
                .buttonStyle(.plain)
                .help("本回合已用时间 · 点击查看双方累计行动时间")
                .popover(isPresented: $clockOpen, arrowEdge: .bottom) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        CombatClockDetails(snapshot: snap, date: context.date)
                    }
                }
                .onChange(of: snap.gameCreatedToken) { _, _ in clockOpen = false }
            } else {
                infoCell(text: phaseText, help: "当前阶段：\(phaseText)")
            }
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                if model.isDemoRunning {
                    Text("演示")
                        .font(.system(size: 10.5, weight: .bold, design: .serif))
                        .foregroundStyle(TrackerTheme.gold)
                }
                if let mode = model.snapshot?.mode, !mode.shortName.isEmpty {
                    Text(mode.shortName)
                        .font(.system(size: 10.5, weight: .bold, design: .serif))
                        .foregroundStyle(TrackerTheme.color2)
                }
                if turnTimerStart != nil {
                    Text(phaseText)
                        .font(.system(size: 11, weight: .regular, design: .serif))
                        .foregroundStyle(acting ? TrackerTheme.gold : TrackerTheme.color1)
                        .help(acting ? "当前行动方：\(sideLabel)（行动中）" : "当前阶段：\(phaseText)")
                }
            }
            .lineLimit(1)
            .padding(.trailing, 6)
        }
        .frame(height: TrackerTheme.titleRowHeight)
        .background(TrackerTheme.color7)
        .overlay(alignment: .top) { Rectangle().fill(TrackerTheme.color1).frame(height: 1) }
    }

    private func infoCell(text: String, help: String) -> some View {
        infoCellLabel(text: text, active: false)
            .help(help)
    }

    private func infoCellLabel(text: String, active: Bool) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .regular, design: .serif))
            .foregroundStyle(active ? TrackerTheme.gold : TrackerTheme.color1)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: 60, height: TrackerTheme.titleRowHeight)
            .background(active ? TrackerTheme.color4 : TrackerTheme.color7)
            .overlay(alignment: .trailing) { Rectangle().fill(TrackerTheme.color1).frame(width: 1) }
    }
}

/// 标题栏里的回合计时：只显示当前行动方本回合已经过的时间。
private struct TurnTimerChip: View {
    let turnStartedAtSeconds: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let text = Self.elapsedText(startSeconds: turnStartedAtSeconds, now: context.date) {
                Text(text)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 4)
                    .frame(height: 14)
                    .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Palette.accent.opacity(0.14)))
                    .help("本回合已用时间（按炉石日志时间计算）")
                    .accessibilityLabel("本回合已用时间")
            }
        }
    }

    static func elapsedText(startSeconds: Double, now: Date) -> String? {
        let cal = Calendar.current
        let parts = cal.dateComponents([.hour, .minute, .second, .nanosecond], from: now)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let second = parts.second ?? 0
        let nano = parts.nanosecond ?? 0
        let nowSeconds = Double(hour * 3600 + minute * 60 + second) + Double(nano) / 1_000_000_000
        var delta = nowSeconds - startSeconds
        if delta < 0 { delta += 86_400 }
        // 超过 1 小时说明不是当前实时回合（例如回放/旧日志），宁可隐藏也不显示错误计时。
        guard delta >= 0, delta < 3600 else { return nil }
        let total = Int(delta.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Mode badge

/// 标题栏里的对局模式小徽章：标准（蓝）/ 狂野（金）/ 竞技场（紫）/ 乱斗（橙）…
struct ModeBadge: View {
    let mode: PlayMode

    private var tint: Color {
        switch mode {
        case .standard: return Color(hex: 0x62B8FF)
        case .wild: return Color(hex: 0xF7C55A)
        case .arena: return Color(hex: 0xC08CFF)
        case .tavernBrawl: return Color(hex: 0xFF9A5C)
        case .classic, .twist: return Color(hex: 0x7CE0C3)
        default: return TrackerTheme.textDim
        }
    }

    var body: some View {
        Text(mode.shortName)
            .font(.system(size: 8.5, weight: .heavy))
            .foregroundStyle(tint)
            .padding(.horizontal, 4)
            .frame(height: 14)
            .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(tint.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(tint.opacity(0.36), lineWidth: 0.7))
            .fixedSize()
            .help("当前对局模式：\(mode.displayName)")
    }
}

// MARK: - Hero header

struct TrackerStatItem: Identifiable {
    let id: String
    let icon: String
    let text: String
    let iconTint: Color
}

struct TrackerHeroHeader: View {
    @ObservedObject var model: AppModel
    let snapshot: GameSnapshot
    let side: TrackerSide

    private var player: PlayerSnapshot {
        side == .local ? snapshot.local : snapshot.opponent
    }

    private var title: String {
        if side == .local { return model.deckTitle }
        return player.heroClass == .neutral ? "对手" : player.heroClass.displayName
    }

    private var stateText: String {
        switch snapshot.phase {
        case .mulligan: return "换牌阶段"
        case .playing:
            if side == .local {
                if snapshot.isLocalTurn { return "你的回合" }
                if snapshot.isOpponentTurn { return "对手回合" }
                return "等待行动"
            }
            // 对手面板以「我方 / 对手」的视角描述当前轮到谁，避免和左侧的对手信息混淆
            if snapshot.isLocalTurn { return "我方回合" }
            if snapshot.isOpponentTurn { return "对手回合" }
            return "等待行动"
        case .ended:
            // 每块面板显示各自一方的结果：我方胜 → 对手面板显示「失败」，反之亦然
            let isOpponent = side == .opponent
            switch snapshot.result {
            case .win: return isOpponent ? "失败" : "胜利"
            case .loss: return isOpponent ? "胜利" : "失败"
            case .tie: return "平局"
            case .unknown: return "对局结束"
            }
        }
    }

    private var subtitle: String {
        if side == .local {
            if player.heroClass == .neutral { return stateText }
            if snapshot.phase == .playing && snapshot.isLocalTurn { return player.heroClass.displayName }
            return "\(player.heroClass.displayName) · \(stateText)"
        }
        let who = (player.name.isEmpty || player.name == "对手") ? "对手" : player.name
        return "\(who) · \(stateText)"
    }

    /// 我方面板底部显示自己的 BattleTag 与账号 ID（对手面板不再显示 ID 行，ID 仍记录在对局历史里）。
    private var idLine: String {
        let role = side == .local ? "我方" : "对方"
        let id = player.accountID ?? "—"
        if side == .local, let name = player.realName {
            return "\(role) \(name) · ID \(id)"
        }
        return "\(role) ID \(id)"
    }

    @ViewBuilder private func starControl(_ position: RankPosition) -> some View {
        if position.league != .legend {
            let caption = model.currentGameRankStars.map { "\($0)★" } ?? "?★"
            Menu {
                Text(position.title + " · 本局星数")
                ForEach(0...3, id: \.self) { value in
                    Button {
                        model.correctGameStars(value, token: snapshot.gameCreatedToken, position: position)
                    } label: {
                        if value == model.currentGameRankStars {
                            Label("\(value) 星", systemImage: "checkmark")
                        } else { Text("\(value) 星") }
                    }
                }
            } label: {
                Text(caption).font(.system(size: 10, weight: .bold)).foregroundStyle(TrackerTheme.gold)
                    .frame(minWidth: 20, minHeight: 18)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .disabled(model.isDemoRunning || snapshot.phase == .ended)
            .help(model.currentGameRankStars == nil ? "星数待确认，点击选择本局星数" : "点击校正本局星数")
        }
    }

    private var compactHeader: some View {
        HStack(spacing: 4) {
            ClassBadge(heroClass: player.heroClass, size: 17)
            Text(title).font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(TrackerTheme.text).lineLimit(1).minimumScaleFactor(0.8).help(title)
            Spacer(minLength: 0)
            if side == .local && snapshot.mode == .arena {
                Text("\(model.currentArenaWins)胜\(model.currentArenaLosses)负")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(TrackerTheme.gold).fixedSize()
            } else if side == .local, let pos = model.currentGameRankPosition {
                Text(pos.tinyTitle)
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(TrackerTheme.gold).fixedSize()
                starControl(pos)
            }
            TrackerHealthBadge(player: player).fixedSize()
        }
        .padding(.horizontal, 6).frame(height: 26)
    }

    private var stats: [TrackerStatItem] {
        if side == .local {
            let attack = snapshot.localBoard.reduce(0) { $0 + $1.attack }
            return [
                TrackerStatItem(id: "hand", icon: "hand.raised.fill", text: "手牌 \(player.handCount)", iconTint: TrackerTheme.textFaint),
                TrackerStatItem(id: "deck", icon: "square.stack.3d.up.fill", text: "牌库 \(player.deckCount)", iconTint: TrackerTheme.textFaint),
                TrackerStatItem(id: "atk", icon: "flame.fill", text: "场攻 \(attack)", iconTint: Palette.accentSoft),
            ]
        }
        let attack = snapshot.opponentBoard.reduce(0) { $0 + $1.attack }
        let activeSecrets = snapshot.opponentSecrets.filter { $0.isActive }.count
        return [
            TrackerStatItem(id: "hand", icon: "hand.raised.fill", text: "手牌 \(player.handCount)", iconTint: TrackerTheme.textFaint),
            TrackerStatItem(id: "deck", icon: "square.stack.3d.up.fill", text: "牌库 \(player.deckCount)", iconTint: TrackerTheme.textFaint),
            TrackerStatItem(id: "secrets", icon: "eye.fill", text: "奥秘 \(activeSecrets)", iconTint: TrackerTheme.gold),
            TrackerStatItem(id: "atk", icon: "flame.fill", text: "场攻 \(attack)", iconTint: Color(hex: 0xFF8B7A)),
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.compactPanels.contains(side.key) {
                compactHeader
            } else {
            HStack(alignment: .center, spacing: 6) {
                ClassBadge(heroClass: player.heroClass, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(title)
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(TrackerTheme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .layoutPriority(1)
                            .help(title)
                        if side == .local, snapshot.mode == .arena {
                            ArenaCompactScoreBadge(wins: model.currentArenaWins, losses: model.currentArenaLosses)
                                .padding(.leading, 6)
                        }
                        if side == .local, !model.isDemoRunning, snapshot.mode != .arena,
                           model.currentGameRankBracket != nil || model.currentGameRankPosition != nil {
                            let modeName = snapshot.mode.displayName
                            let helpText: String = {
                                if let pos = model.currentGameRankPosition {
                                    return "\(modeName)段位：\(pos.title)（记录到「\(pos.bracket.title)」段位胜率）"
                                }
                                if let bracket = model.currentGameRankBracket {
                                    return "本局结束时按「\(bracket.title)」记入段位胜率（可在菜单栏或主控制台「记录胜率」切换）"
                                }
                                return ""
                            }()
                            if let pos = model.currentGameRankPosition {
                                HStack(spacing: 3) {
                                    RankEmblemView(position: pos, size: 28, showsStars: false)
                                    Text(pos.tinyTitle)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(TrackerTheme.gold)
                                    starControl(pos)
                                }
                                .padding(.horizontal, 3)
                                .frame(height: 28)
                                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(TrackerTheme.gold.opacity(0.16)))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(TrackerTheme.gold.opacity(0.32), lineWidth: 0.7))
                                .fixedSize()
                                .padding(.leading, 6)
                                .help(helpText)
                            } else if model.currentGameRankBracket != nil {
                                Text("段位待确认")
                                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(TrackerTheme.gold)
                                    .padding(.horizontal, 4)
                                    .frame(height: 14)
                                    .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(TrackerTheme.gold.opacity(0.16)))
                                    .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(TrackerTheme.gold.opacity(0.32), lineWidth: 0.7))
                                    .fixedSize()
                                    .padding(.leading, 6)
                                    .help(model.rankDetectionStatus ?? helpText)
                            }
                        }
                        if side == .opponent, let progress = snapshot.opponentPlanProgress {
                            Text("已导入牌表")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(TrackerTheme.rareBlue)
                                .padding(.horizontal, 4)
                                .frame(height: 13)
                                .fixedSize()
                                .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(TrackerTheme.rareBlue.opacity(0.16)))
                                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(TrackerTheme.rareBlue.opacity(0.34), lineWidth: 0.8))
                                .help("对手牌表：\(progress.planName) · 剩余 \(progress.remainingCount)/\(progress.totalCards)（手动导入，已扣除对手已打出/揭示的牌，不是日志确认）")
                        }
                        if side == .opponent, snapshot.opponentPlanProgress == nil, let guess = snapshot.opponentDeckGuess, !guess.name.isEmpty {
                            Text("疑似 \(guess.name)")
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0xB99CFF))
                                .padding(.horizontal, 4)
                                .frame(height: 13)
                                .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color(hex: 0xB99CFF).opacity(0.16)))
                                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color(hex: 0xB99CFF).opacity(0.34), lineWidth: 0.8))
                                .opacity(snapshot.opponentPlanProgress == nil ? 1 : 0.55)
                                .help("根据对手已亮出的 \(guess.evidenceCount) 张牌推测（\(Int((guess.confidence * 100).rounded()))% 吻合），只是猜测，不是确定卡组")
                        }
                    }
                    HStack(spacing: 4) {
                        Text(subtitle)
                            .foregroundStyle(TrackerTheme.textDim)
                            .lineLimit(1).minimumScaleFactor(0.78)
                        if side == .local && model.isAutoDetectedDeck {
                            Text(model.usingCollectionDeck ? "炉石" : "自动")
                                .font(.system(size: 8, weight: .bold)).foregroundStyle(TrackerTheme.winGreen)
                                .lineLimit(1)
                        }
                    }.font(.system(size: 9.5, weight: .semibold))
                    if side == .local {
                        Text(idLine)
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(TrackerTheme.textFaint.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }
                }
                Spacer(minLength: 2)
                TrackerHealthBadge(player: player)
            }
            .padding(.horizontal, 7)
            .padding(.top, 6)
            .padding(.bottom, 5)

            // 我方：炉石传说同款法力水晶（1~10 颗，可用亮蓝、已用暗色、过载灰紫）
            if side == .local {
                TrackerManaCrystals(player: player)
            }

            }
            TrackerStatStrip(stats: stats)
        }
        .background(TrackerTheme.heroBar)
    }
}

/// 点击「疑似 xxx」徽章后展示的完整证据卡牌列表。
private struct GuessEvidencePopover: View {
    let guess: OpponentDeckGuess

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("疑似 \(guess.name)")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(TrackerTheme.text)
            Text("证据 \(guess.evidenceCount) 张 · 吻合 \(guess.matchedCount) · 不吻合 \(guess.excessCount)")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Palette.textSecondary)
            if !guess.matchedCardIDs.isEmpty {
                evidenceSection("吻合的牌", ids: guess.matchedCardIDs)
            }
            if !guess.excessCardIDs.isEmpty {
                evidenceSection("不在该原型中的牌", ids: guess.excessCardIDs)
            }
            Text("仅根据对手已亮出的牌推测，不是确定卡组。")
                .font(.system(size: 9.5))
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(12)
        .frame(width: 250, alignment: .leading)
        .environment(\.colorScheme, .dark)
    }

    private func evidenceSection(_ title: String, ids: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
            Text(Self.grouped(ids))
                .font(.system(size: 10.5))
                .foregroundStyle(TrackerTheme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func grouped(_ ids: [String]) -> String {
        var counts: [String: Int] = [:]
        for id in ids { counts[id, default: 0] += 1 }
        return counts
            .map { (name: CardDB.shared.displayName(for: $0.key), count: $0.value) }
            .sorted { $0.name < $1.name }
            .map { $0.count > 1 ? "\($0.name) ×\($0.count)" : $0.name }
            .joined(separator: "、")
    }
}

// MARK: - Mana crystals（炉石 / Firestone 同款）

/// 炉石传说游戏内同款法力水晶：平顶六边形（上下为平边、左右为尖角），
/// 内部由中心向 6 个顶点辐射出 6 个三角切面（宝石俯视效果）。
struct ManaCrystalShape: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let pts = Self.vertices(in: rect.insetBy(dx: inset, dy: inset))
        var p = Path()
        p.move(to: pts[0])
        for pt in pts.dropFirst() { p.addLine(to: pt) }
        p.closeSubpath()
        return p
    }

    /// 顺时针：左上 → 右上 → 右尖 → 右下 → 左下 → 左尖
    static func vertices(in rect: CGRect) -> [CGPoint] {
        let w = rect.width, h = rect.height
        let x = rect.minX, y = rect.minY
        return [
            CGPoint(x: x + w * 0.37, y: y + h * 0.02),
            CGPoint(x: x + w * 0.63, y: y + h * 0.02),
            CGPoint(x: x + w * 0.99, y: y + h * 0.50),
            CGPoint(x: x + w * 0.63, y: y + h * 0.98),
            CGPoint(x: x + w * 0.37, y: y + h * 0.98),
            CGPoint(x: x + w * 0.01, y: y + h * 0.50),
        ]
    }
}

struct ManaCrystal: View {
    enum State { case ready, spent, overloaded }
    let state: State

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size)
            let pts = ManaCrystalShape.vertices(in: rect)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            ZStack {
                // 已填充水晶的蓝色外发光
                if state == .ready {
                    ManaCrystalShape()
                        .fill(Color(hex: 0x2F9BFF).opacity(0.55))
                        .blur(radius: 2.2)
                        .scaleEffect(1.22)
                }

                // 6 个由中心辐射到相邻顶点的三角切面（炉石宝石俯视效果）
                ForEach(0..<6, id: \.self) { i in
                    facet(center: center, a: pts[i], b: pts[(i + 1) % 6])
                        .fill(facetColors[i])
                }

                // 中心到右上的一整块亮白高光面（官方图里最显眼的镜面反射）
                facet(center: center, a: pts[1], b: pts[2])
                    .fill(
                        LinearGradient(
                            colors: highlightColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // 切面之间的细棱线
                ForEach(0..<6, id: \.self) { i in
                    Path { p in
                        p.move(to: center)
                        p.addLine(to: pts[i])
                    }
                    .stroke(seamColor, lineWidth: 0.45)
                }

                // 已填充水晶左下的亮蓝内发光
                if state == .ready {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: 0x53D8FF).opacity(0.95), Color(hex: 0x1E7BFF).opacity(0.0)],
                                center: .center, startRadius: 0, endRadius: rect.width * 0.34
                            )
                        )
                        .frame(width: rect.width * 0.55, height: rect.height * 0.42)
                        .position(x: rect.width * 0.34, y: rect.height * 0.66)
                        .blur(radius: 1.1)
                }

                ManaCrystalShape().stroke(strokeColor, lineWidth: 0.9)
                ManaCrystalShape(inset: 0.9)
                    .stroke(innerRim, lineWidth: 0.5)

                // 过载：仿游戏内的灰色挂锁
                if state == .overloaded {
                    Image(systemName: "lock.fill")
                        .font(.system(size: min(7, rect.width * 0.52), weight: .bold))
                        .foregroundStyle(Color(hex: 0xB9B3CE).opacity(0.9))
                        .position(center)
                }
            }
        }
    }

    private func facet(center: CGPoint, a: CGPoint, b: CGPoint) -> Path {
        var p = Path()
        p.move(to: center)
        p.addLine(to: a)
        p.addLine(to: b)
        p.closeSubpath()
        return p
    }

    /// 顺时针 6 个切面的底色：上/右上/右下/下/左下/左上
    private var facetColors: [Color] {
        switch state {
        case .ready:
            return [
                Color(hex: 0x1B3576), Color(hex: 0x2E63C8), Color(hex: 0x2C86E8),
                Color(hex: 0x14419B), Color(hex: 0x2B9CF0), Color(hex: 0x1D4EA8),
            ]
        case .spent:
            return [
                Color(hex: 0x0E1526), Color(hex: 0x1B2740), Color(hex: 0x16223A),
                Color(hex: 0x0B1220), Color(hex: 0x182641), Color(hex: 0x111B2E),
            ]
        case .overloaded:
            return [
                Color(hex: 0x211C33), Color(hex: 0x3A3255), Color(hex: 0x2E2745),
                Color(hex: 0x1A1629), Color(hex: 0x342B4E), Color(hex: 0x251F39),
            ]
        }
    }

    private var highlightColors: [Color] {
        switch state {
        case .ready: return [Color.white.opacity(0.96), Color(hex: 0xC9EAFF).opacity(0.92), Color(hex: 0x8FC8FF).opacity(0.72)]
        case .spent: return [Color(hex: 0x8DA0BC).opacity(0.42), Color(hex: 0x6B7D9A).opacity(0.30), Color.clear.opacity(0.18)]
        case .overloaded: return [Color(hex: 0xA29BBE).opacity(0.5), Color(hex: 0x857CA6).opacity(0.36), Color.clear.opacity(0.2)]
        }
    }

    private var seamColor: Color {
        switch state {
        case .ready: return Color(hex: 0x9ED8FF).opacity(0.55)
        case .spent: return Color(hex: 0x35476A).opacity(0.6)
        case .overloaded: return Color(hex: 0x6A5F92).opacity(0.6)
        }
    }

    private var strokeColor: Color {
        switch state {
        case .ready: return Color(hex: 0xBFE7FF).opacity(0.9)
        case .spent: return Color(hex: 0x2C3B57).opacity(0.95)
        case .overloaded: return Color(hex: 0x5D5480).opacity(0.95)
        }
    }

    private var innerRim: Color {
        switch state {
        case .ready: return Color(hex: 0x0C2470).opacity(0.85)
        case .spent: return Color(hex: 0x070C16).opacity(0.8)
        case .overloaded: return Color(hex: 0x141021).opacity(0.8)
        }
    }
}

/// 法力水晶栏：最多显示 10 颗水晶 + 右侧「可用/上限」数字
struct TrackerManaCrystals: View {
    let player: PlayerSnapshot

    private var maxMana: Int { max(0, player.maxMana) }
    private var available: Int { max(0, min(player.mana, maxMana)) }
    private var crystals: Int { min(10, maxMana) }
    private var overloaded: Int { max(0, min(player.overloaded, crystals - min(available, crystals))) }

    var body: some View {
        HStack(spacing: 4) {
            HStack(spacing: 1.2) {
                if crystals == 0 {
                        ManaCrystal(state: .spent)
                            .frame(width: 14, height: 15)
                } else {
                    ForEach(0..<crystals, id: \.self) { index in
                        ManaCrystal(state: state(at: index))
                            .frame(width: 14, height: 15)
                    }
                }
            }
            Spacer(minLength: 2)
            Text("\(available)/\(maxMana)")
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .foregroundStyle(maxMana > 0 && available == 0 ? TrackerTheme.textFaint : Color(hex: 0x8FD4FF))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 7)
        .frame(height: 17)
        .background(
            LinearGradient(colors: [Color(hex: 0x0D1524).opacity(0.85), Color(hex: 0x0B111D).opacity(0.85)], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
        .help(overloaded > 0 ? "法力水晶 \(available)/\(maxMana)（过载 \(player.overloaded)）" : "法力水晶 \(available)/\(maxMana)")
    }

    private func state(at index: Int) -> ManaCrystal.State {
        if index < min(available, crystals) { return .ready }
        if index < min(available, crystals) + overloaded { return .overloaded }
        return .spent
    }
}

struct TrackerHealthBadge: View {
    let player: PlayerSnapshot

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "heart.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Palette.red)
            Text("\(player.health)")
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(player.health <= 10 ? Palette.red : TrackerTheme.text)
                .contentTransition(.numericText())
            if player.armor > 0 {
                Image(systemName: "shield.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color(hex: 0xA9C2EA))
                    .padding(.leading, 1)
                Text("\(player.armor)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0xA9C2EA))
            }
        }
    }
}

struct TrackerStatStrip: View {
    let stats: [TrackerStatItem]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                if index > 0 {
                    Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1, height: 11)
                }
                HStack(spacing: 3) {
                    Image(systemName: stat.icon)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(stat.iconTint)
                    Text(stat.text)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(TrackerTheme.text.opacity(0.88))
                        .lineLimit(1).minimumScaleFactor(0.75).allowsTightening(true)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 21)
        .background(TrackerTheme.statBar)
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
    }
}

// MARK: - Counters strip（局内紧凑计数器条）

/// 悬浮窗头部统计条下方的紧凑计数器条：法力/生命峰值 + 疲劳/尸体/法强/墓地等。
/// 内容超出宽度时在条内横向滚动，点左侧小箭头可收起。
struct TrackerCountersStrip: View {
    static let height: CGFloat = 20

    private struct Chip: Identifiable {
        let id: String
        let text: String
        let tint: Color
    }

    let counters: [CounterInfo]
    let peaks: PlayerPeaks
    @State private var collapsed = false

    private var chips: [Chip] {
        var out: [Chip] = []
        if peaks.peakMana > 0 {
            out.append(Chip(id: "peakMana", text: "法力峰 \(peaks.peakMana)", tint: Color(hex: 0x62B8FF)))
        }
        if peaks.peakHealth > 0 {
            out.append(Chip(id: "peakHealth", text: "生命峰 \(peaks.peakHealth)", tint: TrackerTheme.winGreen))
        }
        for counter in counters where counter.id != "boardAttack" {
            out.append(Chip(id: counter.id, text: counter.text, tint: Self.tint(for: counter.id)))
        }
        return out
    }

    private static func tint(for id: String) -> Color {
        switch id {
        case "fatigue": return Color(hex: 0xFF8B7A)
        case "corpses": return Color(hex: 0xB99CFF)
        case "spellpower": return Color(hex: 0x62B8FF)
        case "excavate": return TrackerTheme.gold
        case "boardAttack": return Color(hex: 0xE8B356)
        case let id where id.hasPrefix("school-"): return Color(hex: 0xB99CFF)
        case let id where id.hasPrefix("quest-"): return TrackerTheme.gold
        default: return TrackerTheme.textDim
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            Button(action: { collapsed.toggle() }) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 7, weight: .heavy))
                    .foregroundStyle(TrackerTheme.textFaint)
                    .frame(width: 13, height: Self.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(collapsed ? "展开计数器" : "收起计数器")
            if collapsed {
                Text("计数器 \(chips.count)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(TrackerTheme.textFaint)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(chips) { chip in
                            Text(chip.text)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(chip.tint)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .padding(.trailing, 5)
                }
            }
        }
        .padding(.leading, 3)
        .frame(height: Self.height)
        .background(TrackerTheme.statBar)
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
    }
}

// MARK: - Status strips

struct TrackerResultStrip: View {
    let snapshot: GameSnapshot

    private var title: String {
        switch snapshot.result {
        case .win: return "胜利"
        case .loss: return "失败"
        case .tie: return "平局"
        case .unknown: return "对局结束"
        }
    }

    private var tint: Color {
        switch snapshot.result {
        case .win: return TrackerTheme.gold
        case .loss: return TrackerTheme.rareBlue
        case .tie, .unknown: return TrackerTheme.textDim
        }
    }

    private var icon: String {
        switch snapshot.result {
        case .win: return "trophy.fill"
        case .loss: return "flag.fill"
        case .tie: return "equal.circle.fill"
        case .unknown: return "flag.checkered"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 11.5, weight: .heavy))
                .foregroundStyle(TrackerTheme.text)
            Spacer(minLength: 2)
            Text("\(snapshot.round) 回合 · \(snapshot.local.health) : \(snapshot.opponent.health)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(TrackerTheme.textDim)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background(
            LinearGradient(colors: [tint.opacity(0.30), tint.opacity(0.08)], startPoint: .leading, endPoint: .trailing)
        )
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
    }
}

struct TrackerNotice: View {
    let icon: String
    let tint: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(TrackerTheme.textDim)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(tint.opacity(0.11))
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
    }
}

struct TrackerWaiting: View {
    let side: TrackerSide

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.accent.opacity(0.16))
                    .frame(width: 34, height: 34)
                Image(systemName: "flame.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
            }
            Text(side == .local ? "等待对局开始" : "等待对手出现")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(TrackerTheme.textDim)
            Text("同步 Power.log 后这里会实时刷新")
                .font(.system(size: 10))
                .foregroundStyle(TrackerTheme.textFaint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }
}

// MARK: - Shared small components (also used by dashboard)

struct ClassBadge: View {
    let heroClass: HeroClass
    var size: CGFloat = 24

    private var icon: NSImage? { ClassBadgeIconCache.image(for: heroClass) }

    private var glyphColor: Color {
        switch heroClass {
        case .warrior, .rogue, .warlock, .demonHunter:
            return .white
        default:
            return Color(hex: 0x11141C)
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0x0B111D))
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(Circle())
            } else {
                // 资源缺失时才回退单字，正常界面显示炉石职业徽记。
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [heroClass.color.opacity(0.98), heroClass.color.opacity(0.62)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text(heroClass.glyph)
                    .font(.system(size: size * 0.5, weight: .heavy))
                    .foregroundStyle(glyphColor)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(heroClass.color.opacity(0.9), lineWidth: max(0.75, size * 0.05)))
        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
        .accessibilityLabel(Text(heroClass.displayName))
        .help(heroClass.displayName)
    }
}

/// 职业徽记按 heroClass 缓存，避免列表/悬浮窗反复从磁盘读 12 个小 PNG。
private enum ClassBadgeIconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(for heroClass: HeroClass) -> NSImage? {
        let key = heroClass.rawValue as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = ClassIconArtwork.url(for: heroClass),
              let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// 死亡骑士套牌符文需求：鲜血 / 冰霜 / 邪恶。
struct DeckRuneStrip: View {
    let requirement: DeckRuneRequirement
    var slots: [RuneKind]? = nil
    var provisional = false
    var iconSize: CGFloat = 18

    private var kinds: [RuneKind] {
        if let slots { return Array(slots.prefix(3)) }
        var result: [RuneKind] = []
        result.append(contentsOf: Array(repeating: .blood, count: requirement.blood))
        result.append(contentsOf: Array(repeating: .frost, count: requirement.frost))
        result.append(contentsOf: Array(repeating: .unholy, count: requirement.unholy))
        return Array(result.prefix(3))
    }

    var body: some View {
        let kinds = kinds
        let overrun = slots == nil && !requirement.isValid
        if !kinds.isEmpty || overrun {
            HStack(spacing: 2) {
                if !overrun || !provisional {
                    ForEach(Array(kinds.enumerated()), id: \.offset) { _, kind in
                        RuneSlotIcon(kind: kind, size: iconSize)
                    }
                }
                if provisional || overrun {
                    Text(provisional ? (overrun ? "符文待确认" : "已知需求") : "符文超限")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(TrackerTheme.gold)
                }
            }
        }
    }
}

/// 炉石同款符文图标（鲜血菱形 / 冰霜圆形 / 邪恶方形）。
struct RuneSlotIcon: View {
    let kind: RuneKind
    let size: CGFloat

    var body: some View {
        if let url = RuneIconArtwork.url(for: kind), let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityLabel("\(kind.displayName)符文")
        } else {
            Circle()
                .fill(kind == .blood ? Color(hex: 0xD9574F) : (kind == .frost ? Color(hex: 0x4A9CE8) : Color(hex: 0x5BBF65)))
                .frame(width: size * 0.75, height: size * 0.75)
                .accessibilityLabel("\(kind.displayName)符文")
        }
    }
}

struct MiniChip: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .frame(height: 16)
            .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(tint.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 0.8))
    }
}

func rarityLabel(_ rarity: String?) -> String {
    switch (rarity ?? "").uppercased() {
    case "RARE": return "稀有"
    case "EPIC": return "史诗"
    case "LEGENDARY": return "传说"
    case "COMMON", "FREE": return "普通"
    default: return "卡牌"
    }
}

func rarityArtTint(_ rarity: String?) -> Color {
    switch (rarity ?? "").uppercased() {
    case "RARE": return Color(hex: 0x3F7FE8)
    case "EPIC": return Color(hex: 0x8D55E0)
    case "LEGENDARY": return Color(hex: 0xF08A2C)
    case "COMMON", "FREE": return Color(hex: 0x707C94)
    default: return Color(hex: 0x5A667E)
    }
}

func cardTooltip(name: String, cost: Int? = nil, rarity: String? = nil, text: String? = nil) -> String {
    var lines: [String] = [name]
    var meta: [String] = []
    if let cost { meta.append("\(cost) 费") }
    if let rarity { meta.append(rarityLabel(rarity)) }
    if !meta.isEmpty { lines.append(meta.joined(separator: " · ")) }
    if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        lines.append(text)
    }
    return lines.joined(separator: "\n")
}
