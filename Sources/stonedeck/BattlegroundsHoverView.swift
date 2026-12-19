import SwiftUI
import StoneDeckCore

// MARK: - 048 排行榜悬停 · 对手上次交手阵容

/// 横向对手条：左侧英雄 + 血量，中间「上次交手时的阵容」，右侧升本 / 三连 / 任务奖励。
/// 只展示从日志确认的事实：未见过的玩家显示「尚未交手」，对应 057 的空态；
/// 三连与任务奖励尚未接入日志，统一显示「—」，不伪造数据。
struct BattlegroundsOpponentTooltipView: View {
    @ObservedObject var model: AppModel

    private static let width: CGFloat = 664
    private static let height: CGFloat = 112
    private let border = Color(hex: 0xD9AC5A)
    private let secondary = Color(hex: 0xC3A9C8)

    var body: some View {
        Group {
            if let session = model.battlegroundsSession,
               let place = model.battlegroundsHoverPlace,
               let player = session.player(atPlace: place) {
                content(session: session, player: player)
            } else {
                Color.clear
            }
        }
        .frame(width: Self.width, height: Self.height)
        .allowsHitTesting(false)
    }

    private func content(session: BGSessionState, player: BGLobbyPlayer) -> some View {
        HStack(spacing: 0) {
            heroSection(player)
                .frame(width: 168, alignment: .leading)
            separator
            boardSection(session: session, player: player)
                .frame(maxWidth: .infinity, alignment: .leading)
            separator
            infoSection(player)
                .frame(width: 128, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: Self.width, height: Self.height)
        .background(
            LinearGradient(colors: [Color(hex: 0x321638), Color(hex: 0x1E0F25)],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(border.opacity(0.7), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }

    private var separator: some View {
        Rectangle()
            .fill(Color(hex: 0x6E4A73).opacity(0.5))
            .frame(width: 1)
            .padding(.vertical, 5)
            .padding(.horizontal, 9)
    }

    private func heroSection(_ player: BGLobbyPlayer) -> some View {
        HStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                CardArtThumb(cardID: player.heroCardID)
                    .frame(width: 62, height: 80)
                    .background(Color.black.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(border.opacity(0.8), lineWidth: 1))
                Text("\(player.health)")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(Capsule().fill(Color(hex: 0x8D1E26)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                    .offset(x: 5, y: 3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(CardDB.shared.displayName(for: player.heroCardID))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text("第 \(player.place) 名")
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
                if player.armor > 0 {
                    Text("\(player.armor) 护甲")
                        .font(.system(size: 11))
                        .foregroundStyle(secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func boardSection(session: BGSessionState, player: BGLobbyPlayer) -> some View {
        if let board = player.lastBoard {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text("上次交手阵容")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("第 \(board.round) 轮")
                        .font(.system(size: 11))
                        .foregroundStyle(border)
                    Text(agoText(session, board))
                        .font(.system(size: 11))
                        .foregroundStyle(secondary)
                }
                if board.units.isEmpty {
                    Text("交手时对方没有随从")
                        .font(.system(size: 12))
                        .foregroundStyle(secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 3) {
                        ForEach(board.units) { unit in
                            BGTooltipUnitChip(unit: unit)
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("尚未交手")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("还没有见过这名玩家的阵容")
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
            }
        }
    }

    private func agoText(_ session: BGSessionState, _ board: BGBoardSnapshot) -> String {
        let ago = session.turnsAgo(board)
        return ago <= 0 ? "本轮" : "\(ago) 轮前"
    }

    private func infoSection(_ player: BGLobbyPlayer) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            infoRow("升本", player.latestUpgradeRound.map { "第 \($0) 轮" } ?? "—")
            infoRow("三连", "—")
            infoRow("任务奖励", "—")
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundStyle(secondary)
            Text(value).font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
        }
    }
}

/// 上次交手阵容里的单个随从：卡图 + 攻击/血量，金色随从用金边标出。
struct BGTooltipUnitChip: View {
    let unit: BGUnit

    var body: some View {
        ZStack(alignment: .bottom) {
            CardArtThumb(cardID: unit.cardID)
                .frame(width: 42, height: 50)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(unit.golden ? Color(hex: 0xE8B552) : Color.white.opacity(0.18),
                                      lineWidth: unit.golden ? 1.2 : 0.6)
                )
            HStack(spacing: 0) {
                Text("\(unit.attack)")
                    .foregroundStyle(Color(hex: 0xF2D06B))
                Text(" / ")
                    .foregroundStyle(.white.opacity(0.45))
                Text("\(unit.health)")
                    .foregroundStyle(Color(hex: 0xFF8B8B))
            }
            .font(.system(size: 9.5, weight: .bold))
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .background(Color.black.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .offset(y: 3)
        }
        .frame(width: 42, height: 58)
    }
}
