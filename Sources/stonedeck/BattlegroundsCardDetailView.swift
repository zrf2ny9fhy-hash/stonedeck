import SwiftUI
import StoneDeckCore

/// 战棋卡池的完整卡牌详情：与构筑模式共用 `CardTooltipBody`（卡图、类型、属性、文本、
/// 衍生牌 / 相关牌 / 生成来源），上方再补酒馆战棋专属信息（星级、种族、机制、金色版本）。
///
/// 入口：战棋卡池里点击任意卡牌；卡池行悬停也复用构筑模式的 `CardTooltipController` 浮窗。
struct BattlegroundsCardDetailView: View {
    let cardID: String
    let onBack: () -> Void
    @State private var golden: Bool

    init(cardID: String, onBack: @escaping () -> Void, initialGolden: Bool = false) {
        self.cardID = cardID
        self.onBack = onBack
        _golden = State(initialValue: initialGolden)
    }

    private let accent = Color(hex: 0xF7C55A)
    private let dim = Color(hex: 0xA892AB)

    private var card: CardInfo? { CardDB.shared.card(id: cardID) }

    private var premium: CardInfo? {
        guard let card, let dbf = card.battlegroundsPremiumDbfId else { return nil }
        return CardDB.shared.card(dbfId: dbf)
    }

    private var shownID: String {
        if golden, let premium { return premium.id }
        return cardID
    }

    /// 当前显示的卡牌数据（普通 / 金色），顶部元信息与身材都跟着它走。
    private var shownCard: CardInfo? {
        if golden, let premium { return premium }
        return card
    }

    /// 金色数据（身材/文本）用金色卡牌，但卡图仍用普通战棋渲染：
    /// HearthstoneJSON 的 `v1/bgs` 只有普通战棋卡面，金色 `_G` 没有对应渲染图。
    private var shownContent: CardTooltipContent? {
        guard let base = CardTooltipContent.build(cardID: shownID, mode: .battlegrounds) else { return nil }
        guard golden, let premium, base.card.id == premium.id else { return base }
        return CardTooltipContent(cardID: cardID, mode: base.mode, card: premium,
                                  derived: base.derived, relatedPool: base.relatedPool,
                                  generators: base.generators,
                                  hiddenDerived: base.hiddenDerived,
                                  hiddenRelatedPool: base.hiddenRelatedPool,
                                  hiddenGenerators: base.hiddenGenerators,
                                  standardOnly: base.standardOnly, arenaOnly: base.arenaOnly,
                                  wildOnly: base.wildOnly, poolSeason: base.poolSeason)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let shownCard = shownCard {
                meta(shownCard)
                    .padding(.horizontal, 10)
                    .padding(.top, 7)
                    .padding(.bottom, 5)
                if golden {
                    Text("金色版数值（卡面图为普通版：HearthstoneJSON 没有战棋金色渲染）")
                        .font(.system(size: 9.5))
                        .foregroundStyle(dim)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let content = shownContent {
                CardTooltipBody(content: content, interactiveRelated: false)
            } else {
                Spacer()
                Text("暂时无法加载这张卡牌的详情")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(dim)
                Spacer()
            }
        }
        .background(Color(red: 0.13, green: 0.06, blue: 0.14))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button(action: onBack) {
                Label("返回卡池", systemImage: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                    .padding(.horizontal, 6)
                    .frame(height: 24)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut(.cancelAction)
            .help("返回战棋卡池（Esc）")
            Spacer(minLength: 0)
            if premium != nil {
                Button {
                    golden.toggle()
                } label: {
                    Text(golden ? "看普通版" : "看金色版")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.14)))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(accent.opacity(0.35), lineWidth: 1))
                }
                .help("切换普通 / 金色版本详情")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(.black.opacity(0.24))
    }

    private func meta(_ card: CardInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if let tier = card.techLevel, tier > 0 {
                    badge("\(tier)★", Palette.gold)
                }
                badge(card.isBattlegroundsPoolSpell == true ? "酒馆法术" : "随从", .white)
                if card.isBattlegroundsDuosExclusive == true { badge("双打专属", accent) }
                if golden { badge("金色", accent) }
                Spacer(minLength: 0)
                if let atk = card.attack, let hp = card.health {
                    Text("\(atk)/\(hp)")
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
            let races = card.races ?? card.race.map { [$0] } ?? []
            if !races.isEmpty {
                Text("种族  " + races.map { BattlegroundsPoolView.tribes[$0] ?? $0 }.joined(separator: " / "))
                    .font(.system(size: 10.5))
                    .foregroundStyle(dim)
            }
            if let mechs = card.mechanics, !mechs.isEmpty {
                Text("机制  " + mechs.map { BattlegroundsPoolView.mechanics[$0] ?? $0 }.joined(separator: "、"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(dim)
            }
        }
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(color.opacity(0.35), lineWidth: 0.8))
    }
}
