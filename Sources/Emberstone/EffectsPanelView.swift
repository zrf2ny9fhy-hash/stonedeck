import SwiftUI
import EmberstoneCore

enum GlobalEffectsPanelMetrics {
    static let width: CGFloat = 300
    static let height: CGFloat = 380
    /// 最小化时只保留标题栏的高度。
    static let collapsedHeight: CGFloat = 28
}

/// 仿 Firestone 的「显示全局效果」小面板：
/// 记录对战开始时效果、场上光环/本局持续效果、牌库变化（如莱恩国王藏进对手牌库）与跨玩家复制。
struct GlobalEffectsPanelView: View {
    @ObservedObject var model: AppModel
    @State private var closeHovering = false
    @State private var minimizeHovering = false

    private var snapshot: GameSnapshot? { model.snapshot }

    private var deckTargetEffects: [StartOfGameEffectInfo] {
        (snapshot?.startOfGameEffects ?? []).filter { $0.targetIsLocalDeck || $0.targetIsOpponentDeck }
    }

    private var tornCards: [CardLossInfo] { snapshot?.tornCards ?? [] }
    private var burnedCards: [CardLossInfo] { snapshot?.burnedCards ?? [] }
    private var deckInsertionEvents: [DeckInsertionEventInfo] { snapshot?.deckInsertionEvents ?? [] }

    /// 有 FATIGUE 标签，或牌库已空（下一次抽牌即将进入疲劳）时显示这一节。
    /// 观战从对局中途开始，有时要等下一次 FATIGUE 标签才出现；牌库为 0 就先给提示。
    private var fatiguedPlayers: [(label: String, value: Int)] {
        guard let snap = snapshot else { return [] }
        var rows: [(String, Int)] = []
        if snap.local.hasFatigueWarning { rows.append(("我方", snap.local.fatigue)) }
        if snap.opponent.hasFatigueWarning { rows.append(("对手", snap.opponent.fatigue)) }
        return rows
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !model.globalEffectsPanelMinimized {
                if let snap = snapshot {
                    if snap.startOfGameEffects.isEmpty && snap.globalEffects.isEmpty
                        && snap.copyEvents.isEmpty && snap.burnedCards.isEmpty && snap.tornCards.isEmpty
                        && deckTargetEffects.isEmpty && fatiguedPlayers.isEmpty && snap.deckInsertionEvents.isEmpty {
                        emptyState(
                            title: "本局暂无全局影响",
                            detail: "对战开始时效果、场上光环、本局持续效果、撕牌/爆牌，以及牌库洗入/复制变动会出现在这里。"
                        )
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 8) {
                                if !snap.startOfGameEffects.isEmpty {
                                    startOfGameSection(snap)
                                }
                                if !tornCards.isEmpty {
                                    tornSection()
                                }
                                if !burnedCards.isEmpty {
                                    burnedSection()
                                }
                                if !snap.globalEffects.isEmpty {
                                    globalSection(snap)
                                }
                                if !fatiguedPlayers.isEmpty {
                                    fatigueSection()
                                }
                                if !deckTargetEffects.isEmpty || !snap.copyEvents.isEmpty {
                                    changeSection(snap)
                                }
                                if !snap.deckInsertionEvents.isEmpty {
                                    deckInsertionSection(snap)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                        }
                    }
                } else {
                    emptyState(title: "等待对局开始…", detail: "开始对局后，这里会记录对战开始时效果、全局光环、撕牌/爆牌、牌库洗入、牌库变化和复制。")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(TrackerPanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), Color.white.opacity(0.05), Color.white.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
            Text("全局效果")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(TrackerTheme.text)
            Spacer()
            Button {
                model.globalEffectsPanelMinimized.toggle()
            } label: {
                Image(systemName: model.globalEffectsPanelMinimized ? "plus" : "minus")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(minimizeHovering ? Palette.accentSoft : TrackerTheme.textDim)
                    .frame(width: 18, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.06)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { minimizeHovering = $0 }
            .help(model.globalEffectsPanelMinimized ? "展开全局效果面板" : "最小化全局效果面板")
            Button {
                model.showGlobalEffectsPanel = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(closeHovering ? Palette.red : TrackerTheme.textDim)
                    .frame(width: 18, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.06)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { closeHovering = $0 }
            .help("隐藏全局效果面板")
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
            LinearGradient(
                colors: [TrackerTheme.titleBarTop, TrackerTheme.titleBarBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func emptyState(title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 40)
            Image(systemName: "sparkles")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(TrackerTheme.textFaint)
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(TrackerTheme.text)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(TrackerTheme.textDim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionTitle(_ title: String, count: Int, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(TrackerTheme.text)
            Text("(\(count))")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(TrackerTheme.textFaint)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .padding(.top, 2)
    }

    private func startOfGameSection(_ snap: GameSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle("对战开始时", count: snap.startOfGameEffects.count, icon: "flag.fill")
            ForEach(snap.startOfGameEffects) { effect in
                EffectCardRow(
                    ownerIsLocal: effect.ownerIsLocal,
                    title: effect.name,
                    text: effect.text,
                    cardID: effect.cardID,
                    badge: "对战开始时",
                    target: effect.targetIsOpponentDeck ? "→ 对方牌库" : (effect.targetIsLocalDeck ? "→ 我方牌库" : nil),
                    tint: Palette.gold
                )
            }
        }
    }

    private func globalSection(_ snap: GameSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle("全局影响", count: snap.globalEffects.count, icon: "circle.hexagongrid.fill")
            ForEach(snap.globalEffects) { effect in
                EffectCardRow(
                    ownerIsLocal: effect.ownerIsLocal,
                    title: effect.count > 1 ? "\(effect.name) ×\(effect.count)" : effect.name,
                    text: effect.text,
                    cardID: effect.cardID,
                    badge: effect.kind == .aura ? "场上光环" : "本局持续",
                    target: effect.sourceName.map { "由 \($0) 释放" },
                    tint: effect.kind == .aura ? Palette.accentSoft : Palette.blue
                )
            }
        }
    }

    private func tornSection() -> some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle("撕牌", count: tornCards.count, icon: "scissors")
            ForEach(tornCards) { card in
                EffectCardRow(
                    ownerIsLocal: card.ownerIsLocal,
                    title: card.cardName,
                    text: cardLossDetail(card, burned: false),
                    cardID: card.cardID,
                    badge: "撕牌",
                    target: card.fromDeck ? "牌库" : "手牌",
                    tint: Palette.gold
                )
            }
        }
    }

    private func burnedSection() -> some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle("爆牌", count: burnedCards.count, icon: "flame.fill")
            ForEach(burnedCards) { card in
                EffectCardRow(
                    ownerIsLocal: card.ownerIsLocal,
                    title: card.cardName,
                    text: cardLossDetail(card, burned: true),
                    cardID: card.cardID,
                    badge: "爆牌",
                    target: "手牌已满",
                    tint: Color(hex: 0xFFA08C)
                )
            }
        }
    }

    private func cardLossDetail(_ card: CardLossInfo, burned: Bool) -> String? {
        var parts: [String] = []
        if burned {
            if let source = card.sourceName { parts.append("\(source) 抽牌") }
            parts.append("手牌已满")
        } else {
            parts.append(card.fromDeck ? "从牌库移除" : "从手牌移除")
            if let source = card.sourceName { parts.append("来源：\(source)") }
        }
        return parts.joined(separator: " · ")
    }

    private func fatigueSection() -> some View {
        let rows = fatiguedPlayers
        return VStack(alignment: .leading, spacing: 3) {
            sectionTitle("疲劳", count: rows.count, icon: "bolt.fill")
            ForEach(rows, id: \.label) { player in
                EffectChangeRow(
                    icon: "person.fill",
                    tint: player.label == "我方" ? Palette.accentSoft : Color(hex: 0xFFA08C),
                    title: player.value > 0
                        ? "\(player.label) 疲劳值 \(player.value)"
                        : "\(player.label) 牌库已空",
                    detail: "下一抽将受到 \(player.value + 1) 点疲劳伤害"
                )
            }
        }
    }

    private func changeSection(_ snap: GameSnapshot) -> some View {
        let total = deckTargetEffects.count + snap.copyEvents.count
        return VStack(alignment: .leading, spacing: 3) {
            sectionTitle("牌库 / 复制", count: total, icon: "arrow.left.arrow.right")
            ForEach(deckTargetEffects) { effect in
                EffectChangeRow(
                    icon: "square.stack.3d.up.fill",
                    tint: Palette.gold,
                    title: "\(effect.targetIsOpponentDeck ? "对方" : "我方")牌库 +1 · \(effect.name)",
                    detail: "对战开始时效果"
                )
            }
            ForEach(snap.copyEvents) { event in
                let source = event.sourceOwnerIsLocal ? "我方" : "对手"
                let destination = event.destinationOwnerIsLocal ? "我方" : "对手"
                EffectChangeRow(
                    icon: "doc.on.doc.fill",
                    tint: Palette.blue,
                    title: "\(event.creatorName ?? "效果") 复制\(source)的 \(event.cardName)\(event.count > 1 ? " ×\(event.count)" : "")",
                    detail: "\(source) → \(destination)"
                )
            }
        }
    }

    /// 宇宙具象等把非初始牌洗入/置入牌库的效果。
    /// 日志没揭示牌名时只显示未知数量，不猜具体卡牌。
    private func deckInsertionSection(_ snap: GameSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionTitle("牌库洗入", count: snap.deckInsertionEvents.count, icon: "arrow.down.to.line")
            ForEach(snap.deckInsertionEvents, id: \.id) { event in
                let owner = event.ownerIsLocal ? "我方" : "对手"
                let source = event.creatorName ?? "未知来源"
                EffectChangeRow(
                    icon: "square.stack.3d.up.fill",
                    tint: Palette.blue,
                    title: "\(owner)牌库 +\(event.count) 张 · \(source)",
                    detail: deckInsertionDetail(event)
                )
            }
        }
    }

    private func deckInsertionDetail(_ event: DeckInsertionEventInfo) -> String {
        var parts: [String] = []
        if event.unknownCount > 0 {
            parts.append("牌名未揭示 ×\(event.unknownCount)")
        }
        if !event.knownCardIDs.isEmpty {
            let names = event.knownCardIDs.prefix(3).map { CardDB.shared.displayName(for: $0) }
            parts.append("已揭示：\(names.joined(separator: "、"))\(event.knownCardIDs.count > 3 ? "…" : "")")
        }
        parts.append("当前仍在牌库 \(event.inDeckCount) 张")
        return parts.joined(separator: " · ")
    }
}

private struct EffectCardRow: View {
    let ownerIsLocal: Bool
    let title: String
    let text: String?
    let cardID: String?
    let badge: String
    let target: String?
    let tint: Color

    var body: some View {
        ZStack(alignment: .trailing) {
            if let cardID {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    CardArtThumb(cardID: cardID)
                        .frame(width: 108, height: 46)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.0), location: 0.0),
                                    .init(color: .white.opacity(0.65), location: 0.45),
                                    .init(color: .white, location: 0.75),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .opacity(0.32)
                        .allowsHitTesting(false)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    MiniChip(text: ownerIsLocal ? "我方" : "对方", tint: ownerIsLocal ? Palette.accent : Palette.blue)
                    Text(badge)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(tint)
                    if let target {
                        Text(target)
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(TrackerTheme.textDim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(TrackerTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                if let text, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 9.5))
                        .foregroundStyle(TrackerTheme.textDim)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(TrackerTheme.rowBase))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8)
        )
    }
}

private struct EffectChangeRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(TrackerTheme.text)
                    .lineLimit(2)
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundStyle(TrackerTheme.textFaint)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(TrackerTheme.rowBase.opacity(0.8)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 0.8)
        )
    }
}
