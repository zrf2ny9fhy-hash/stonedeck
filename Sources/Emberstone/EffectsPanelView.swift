import SwiftUI
import EmberstoneCore

/// Firestone `grouped-counters` 紧凑计数器面板的尺寸与颜色（固定提交 0a30f06）：
/// - `.grouped-counters { min-width:220px; background:var(--color-7); border-radius:10px; color:var(--color-2) }`
/// - `.header { height:30px; margin-bottom:5px; justify-content:center }`，右侧 `.minimize-container` 正方形、hover 反色
/// - `.content { grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px }`
/// - `.grouped-counters-side .header { height:25px; margin-bottom:5px; color:#61ff47(player)/#ff4747(opponent) }`
/// - `.counters { gap:5px; padding-bottom:6px }`，玩家侧 padding-left 6、对手侧 padding-right 6
/// - `.grouped-counters-element { height:100%; border-radius:10px; padding-right:5px; player #2c891d69 / opponent #ff474769 }`
/// - `.icon { aspect-ratio:1; margin-right:10px }` 圆形卡图；`.value { color:white; flex-grow:1; justify-content:center }`
enum GlobalEffectsPanelMetrics {
    static let width: CGFloat = 300
    static let minWidth: CGFloat = 220
    static let minHeight: CGFloat = 90
    /// 兼容旧引用；实际窗口高度按内容自适应（`naturalHeight(for:)`）。
    static let height: CGFloat = 380
    /// 最小化时只保留 30pt 标题栏（Firestone `.header`）。
    static let collapsedHeight: CGFloat = 30
    static let headerHeight: CGFloat = 30
    static let headerGap: CGFloat = 5
    static let cornerRadius: CGFloat = 10
    static let counterHeight: CGFloat = 40
    static let counterGap: CGFloat = 5
    static let columnGap: CGFloat = 10
    static let sideHeaderHeight: CGFloat = 25
    static let sideBottomPadding: CGFloat = 6
    static let emptyHeight: CGFloat = 84
    static let counterRadius: CGFloat = 10

    static let playerFill = Color(hex: 0x2C891D).opacity(0x69 / 255.0)
    static let opponentFill = Color(hex: 0xFF4747).opacity(0x69 / 255.0)

    /// 按两侧最大计数器行数计算展开后的面板高度（标题 30 + 5 + 侧栏标题 25 + 5 + 行列表 + 底部 6）。
    static func naturalHeight(for counters: [GlobalEffectsCounter]) -> CGFloat {
        let local = counters.reduce(0) { $0 + ($1.side == .local ? 1 : 0) }
        let opponent = counters.reduce(0) { $0 + ($1.side == .opponent ? 1 : 0) }
        let rows = max(local, opponent)
        guard rows > 0 else { return headerHeight + headerGap + emptyHeight }
        let list = CGFloat(rows) * counterHeight + CGFloat(rows - 1) * counterGap
        return headerHeight + headerGap + sideHeaderHeight + counterGap + list + sideBottomPadding
    }
}

/// 一条 Firestone 计数器行所需的最小数据：归属侧、圆形图标、居中数值与悬停完整说明。
struct GlobalEffectsCounter: Identifiable {
    enum Side {
        case local
        case opponent
    }

    let id: String
    let side: Side
    let cardID: String?
    /// 无卡图（疲劳、未揭示洗入等）时的圆形占位图标。
    let symbol: String
    /// 图标右下角的小类别徽标（对战开始 / 光环 / 撕牌 / 爆牌 / 疲劳 / 复制 / 洗入）。
    let badgeSymbol: String
    let value: String
    let tooltip: String
}

/// 把 AppModel 的全局效果数据（对战开始、光环、持续、撕牌、爆牌、疲劳、复制、牌库洗入）
/// 映射成 Firestone grouped-counters 的「我方 / 对手」两列计数器。
enum GlobalEffectsCounterBuilder {
    static func build(snapshot snap: GameSnapshot?) -> [GlobalEffectsCounter] {
        guard let snap else { return [] }
        var out: [GlobalEffectsCounter] = []

        for effect in snap.startOfGameEffects {
            var tip = "对战开始时 · \(effect.name)"
            if let text = effect.text, !text.isEmpty { tip += "\n\(text)" }
            if effect.targetIsOpponentDeck { tip += "\n目标：对方牌库" }
            else if effect.targetIsLocalDeck { tip += "\n目标：我方牌库" }
            out.append(GlobalEffectsCounter(
                id: "start-\(effect.id)",
                side: effect.ownerIsLocal ? .local : .opponent,
                cardID: effect.cardID,
                symbol: "flag.fill",
                badgeSymbol: "flag.fill",
                value: effect.name,
                tooltip: tip
            ))
        }

        for card in snap.tornCards {
            var tip = "撕牌 · \(card.cardName)"
            tip += card.fromDeck ? "\n从牌库移除" : "\n从手牌移除"
            if let source = card.sourceName { tip += "\n来源：\(source)" }
            out.append(GlobalEffectsCounter(
                id: "torn-\(card.id)",
                side: card.ownerIsLocal ? .local : .opponent,
                cardID: card.cardID,
                symbol: "scissors",
                badgeSymbol: "scissors",
                value: card.cardName,
                tooltip: tip
            ))
        }

        for card in snap.burnedCards {
            var tip = "爆牌 · \(card.cardName)"
            if let source = card.sourceName { tip += "\n\(source) 抽牌" }
            tip += "\n手牌已满"
            out.append(GlobalEffectsCounter(
                id: "burned-\(card.id)",
                side: card.ownerIsLocal ? .local : .opponent,
                cardID: card.cardID,
                symbol: "flame.fill",
                badgeSymbol: "flame.fill",
                value: card.cardName,
                tooltip: tip
            ))
        }

        for effect in snap.globalEffects {
            let kindLabel = effect.kind == .aura ? "场上光环" : "本局持续"
            var tip = "\(kindLabel) · \(effect.name)\(effect.count > 1 ? " ×\(effect.count)" : "")"
            if let text = effect.text, !text.isEmpty { tip += "\n\(text)" }
            if let source = effect.sourceName { tip += "\n由 \(source) 释放" }
            out.append(GlobalEffectsCounter(
                id: "global-\(effect.id)",
                side: effect.ownerIsLocal ? .local : .opponent,
                cardID: effect.cardID.isEmpty ? nil : effect.cardID,
                symbol: effect.kind == .aura ? "circle.hexagongrid.fill" : "sparkles",
                badgeSymbol: effect.kind == .aura ? "circle.hexagongrid.fill" : "sparkles",
                value: effect.count > 1 ? "\(effect.name) ×\(effect.count)" : effect.name,
                tooltip: tip
            ))
        }

        if snap.local.hasFatigueWarning {
            let value = snap.local.fatigue
            out.append(GlobalEffectsCounter(
                id: "fatigue-local",
                side: .local,
                cardID: nil,
                symbol: "bolt.fill",
                badgeSymbol: "bolt.fill",
                value: value > 0 ? "疲劳 \(value)" : "牌库已空",
                tooltip: "我方 疲劳值 \(value)\n下一抽将受到 \(value + 1) 点疲劳伤害"
            ))
        }
        if snap.opponent.hasFatigueWarning {
            let value = snap.opponent.fatigue
            out.append(GlobalEffectsCounter(
                id: "fatigue-opponent",
                side: .opponent,
                cardID: nil,
                symbol: "bolt.fill",
                badgeSymbol: "bolt.fill",
                value: value > 0 ? "疲劳 \(value)" : "牌库已空",
                tooltip: "对手 疲劳值 \(value)\n下一抽将受到 \(value + 1) 点疲劳伤害"
            ))
        }

        for event in snap.copyEvents {
            let source = event.sourceOwnerIsLocal ? "我方" : "对手"
            let destination = event.destinationOwnerIsLocal ? "我方" : "对手"
            var tip = "复制 · \(event.creatorName ?? "效果") 复制\(source)的 \(event.cardName)\(event.count > 1 ? " ×\(event.count)" : "")"
            tip += "\n\(source) → \(destination)"
            out.append(GlobalEffectsCounter(
                id: "copy-\(event.id)",
                side: event.destinationOwnerIsLocal ? .local : .opponent,
                cardID: event.cardID,
                symbol: "doc.on.doc.fill",
                badgeSymbol: "doc.on.doc.fill",
                value: event.count > 1 ? "\(event.cardName) ×\(event.count)" : event.cardName,
                tooltip: tip
            ))
        }

        for event in snap.deckInsertionEvents {
            let owner = event.ownerIsLocal ? "我方" : "对手"
            let source = event.creatorName ?? "未知来源"
            var tip = "牌库洗入 · \(owner)牌库 +\(event.count) 张 · \(source)"
            if event.unknownCount > 0 { tip += "\n牌名未揭示 ×\(event.unknownCount)" }
            if !event.knownCardIDs.isEmpty {
                let names = event.knownCardIDs.prefix(3).map { CardDB.shared.displayName(for: $0) }
                tip += "\n已揭示：\(names.joined(separator: "、"))\(event.knownCardIDs.count > 3 ? "…" : "")"
            }
            tip += "\n当前仍在牌库 \(event.inDeckCount) 张"
            out.append(GlobalEffectsCounter(
                id: "insert-\(event.id)",
                side: event.ownerIsLocal ? .local : .opponent,
                cardID: event.creatorCardID,
                symbol: "arrow.down.to.line",
                badgeSymbol: "arrow.down.to.line",
                value: "洗入 +\(event.count)",
                tooltip: tip
            ))
        }

        return out
    }
}

/// 照搬 Firestone `grouped-counters` 的「全局效果」面板：
/// `#07081f` 圆角 10 底、居中标题与右侧折叠箭头、绿色我方 / 红色对手两列、
/// 每行 40pt 圆角半透明绿/红底 + 圆形卡图 + 白色数值；悬停显示完整效果说明。
struct GlobalEffectsPanelView: View {
    @ObservedObject var model: AppModel
    @State private var minimizeHovering = false

    private var snapshot: GameSnapshot? { model.snapshot }
    private var counters: [GlobalEffectsCounter] {
        GlobalEffectsCounterBuilder.build(snapshot: snapshot)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !model.globalEffectsPanelMinimized {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(TrackerTheme.color7)
        .clipShape(RoundedRectangle(cornerRadius: GlobalEffectsPanelMetrics.cornerRadius, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Header（30pt：居中标题 + 右侧正方形折叠按钮）

    private var header: some View {
        ZStack {
            Text("全局效果")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(TrackerTheme.color2)
                .lineLimit(1)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Button {
                    model.globalEffectsPanelMinimized.toggle()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(minimizeHovering ? TrackerTheme.color7 : TrackerTheme.color2)
                        .rotationEffect(.degrees(model.globalEffectsPanelMinimized ? 180 : 0))
                        .frame(width: GlobalEffectsPanelMetrics.headerHeight,
                               height: GlobalEffectsPanelMetrics.headerHeight)
                        .background(minimizeHovering ? TrackerTheme.color2 : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { minimizeHovering = $0 }
                .help(model.globalEffectsPanelMinimized ? "展开全局效果面板" : "最小化全局效果面板")
                .accessibilityLabel(model.globalEffectsPanelMinimized ? "展开全局效果面板" : "最小化全局效果面板")
            }
        }
        .frame(height: GlobalEffectsPanelMetrics.headerHeight)
        .padding(.bottom, model.globalEffectsPanelMinimized ? 0 : GlobalEffectsPanelMetrics.headerGap)
    }

    // MARK: - Content（两列计数器 / 空态）

    @ViewBuilder
    private var content: some View {
        if counters.isEmpty {
            emptyState
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                HStack(alignment: .top, spacing: GlobalEffectsPanelMetrics.columnGap) {
                    sideColumn(.local)
                    sideColumn(.opponent)
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 4) {
            Image(systemName: "sparkles")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(TrackerTheme.color3)
            Text(snapshot == nil ? "等待对局开始…" : "本局暂无全局影响")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(TrackerTheme.color2)
            Text(snapshot == nil
                 ? "对战开始时效果、光环、撕牌/爆牌、疲劳与牌库洗入会出现在这里。"
                 : "对战开始时效果、光环、持续效果、撕牌/爆牌、疲劳与牌库洗入会出现在这里。")
                .font(.system(size: 10.5))
                .foregroundStyle(TrackerTheme.color3)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: GlobalEffectsPanelMetrics.emptyHeight, alignment: .center)
    }

    private func sideColumn(_ side: GlobalEffectsCounter.Side) -> some View {
        let rows = counters.filter { $0.side == side }
        let isLocal = side == .local
        let edgePadding = isLocal
            ? EdgeInsets(top: 0, leading: 6, bottom: GlobalEffectsPanelMetrics.sideBottomPadding, trailing: 0)
            : EdgeInsets(top: 0, leading: 0, bottom: GlobalEffectsPanelMetrics.sideBottomPadding, trailing: 6)
        return VStack(spacing: 0) {
            Text(isLocal ? "我方" : "对手")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isLocal ? TrackerTheme.winGreen : TrackerTheme.lossRed)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: GlobalEffectsPanelMetrics.sideHeaderHeight)
                .padding(.bottom, GlobalEffectsPanelMetrics.counterGap)
            VStack(spacing: GlobalEffectsPanelMetrics.counterGap) {
                ForEach(rows) { counter in
                    GlobalEffectCounterRow(counter: counter)
                }
            }
            .padding(edgePadding)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

/// Firestone `.grouped-counters-element`：40pt 高、圆角 10、半透明绿/红底（69 hex）、
/// 左 40×40 圆形图标 + 10pt 间距、右侧居中白色数值、右内边距 5。
private struct GlobalEffectCounterRow: View {
    let counter: GlobalEffectsCounter
    @State private var art: NSImage?

    private var isLocal: Bool { counter.side == .local }
    private var tint: Color { isLocal ? TrackerTheme.winGreen : TrackerTheme.lossRed }
    private var fill: Color {
        isLocal ? GlobalEffectsPanelMetrics.playerFill : GlobalEffectsPanelMetrics.opponentFill
    }

    var body: some View {
        HStack(spacing: 0) {
            icon
                .padding(.trailing, 10)
            Text(counter.value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.trailing, 5)
        .frame(height: GlobalEffectsPanelMetrics.counterHeight)
        .background(
            RoundedRectangle(cornerRadius: GlobalEffectsPanelMetrics.counterRadius, style: .continuous)
                .fill(fill)
        )
        .help(counter.tooltip)
        .accessibilityLabel(counter.tooltip.replacingOccurrences(of: "\n", with: "，"))
    }

    private var icon: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle().fill(Color.black.opacity(0.35))
                if let art {
                    Image(nsImage: art)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                } else {
                    // 卡图未缓存 / 离线时退回类别图标，圆形底色仍保持 Firestone 计数器的轮廓。
                    Image(systemName: counter.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(TrackerTheme.color1)
                }
            }
            .frame(width: GlobalEffectsPanelMetrics.counterHeight,
                   height: GlobalEffectsPanelMetrics.counterHeight)
            .clipShape(Circle())
            // Firestone 计数器只有圆形卡图；本地面板类别更多，卡图加载后在右下角加 14pt 小徽标区分，
            // 完整类别、数值含义与效果说明放在悬停提示里。
            if art != nil {
                Image(systemName: counter.badgeSymbol)
                    .font(.system(size: 6.5, weight: .bold))
                    .foregroundStyle(TrackerTheme.color7)
                    .frame(width: 14, height: 14)
                    .background(Circle().fill(tint))
                    .offset(x: 1, y: 1)
            }
        }
        .frame(width: GlobalEffectsPanelMetrics.counterHeight,
               height: GlobalEffectsPanelMetrics.counterHeight)
        .onAppear {
            guard let cardID = counter.cardID, !cardID.isEmpty else { return }
            if art == nil { art = CardArtStore.shared.image(for: cardID) }
            CardArtStore.shared.request(cardID)
        }
        .onReceive(CardArtStore.shared.$revision) { _ in
            guard art == nil, let cardID = counter.cardID, !cardID.isEmpty else { return }
            if let loaded = CardArtStore.shared.image(for: cardID) { art = loaded }
        }
    }
}
