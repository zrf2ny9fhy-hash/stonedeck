import SwiftUI
import StoneDeckCore

/// 酒馆战棋「本局」卡片：从 GameState 日志重建的实时大厅与交手时间轴。
///
/// 只展示日志能确认的事实（名次、血量、护甲、酒馆等级、开战时冻结的阵容），
/// 没有数据时不画空壳。点击时间轴上的某一轮可以回看该轮双方的战前站位。
struct BGLiveMatchCard: View {
    @ObservedObject var model: AppModel
    @State private var selectedRound: Int?

    private let secondary = Color(hex: 0xA892AB)

    var body: some View {
        if let session = model.battlegroundsSession {
            content(session)
        }
    }

    @ViewBuilder
    private func content(_ session: BGSessionState) -> some View {
        let rounds = session.rounds.sorted { $0.round < $1.round }
        let selected = rounds.last { $0.round == selectedRound } ?? rounds.last

        VStack(alignment: .leading, spacing: 8) {
            header(session, rounds: rounds)
            if !session.players.isEmpty {
                roster(session)
            }
            if let selected {
                timeline(session, rounds: rounds, selected: selected)
            } else {
                Text(session.ended ? "本局没有记录到交手。" : "本局已确认，等待第一场交手…")
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func header(_ session: BGSessionState, rounds: [BGRoundRecord]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "flag.checkered")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.gold)
            Text("本局战棋")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.gold)
            Text(session.ended ? "已结束" : (session.inCombat ? "战斗进行中" : "招募中"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(session.inCombat ? Palette.red : Palette.green)
            Spacer()
            Text("第 \(session.round) 轮")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textPrimary)
            if let hero = session.players.first(where: { $0.isLocal })?.heroCardID, !hero.isEmpty {
                Text("· \(CardDB.shared.displayName(for: hero))")
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
            }
        }
    }

    private func roster(_ session: BGSessionState) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(session.players) { player in
                VStack(spacing: 2) {
                    ZStack(alignment: .bottomTrailing) {
                        CardArtThumb(cardID: player.heroCardID)
                            .frame(width: 42, height: 48)
                            .background(Color.black.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(player.isLocal ? Palette.gold : Color.white.opacity(0.16),
                                                  lineWidth: player.isLocal ? 1.4 : 0.6)
                            )
                        Text("\(player.health)")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3)
                            .background(Capsule().fill(Color(hex: 0x8D1E26)))
                            .offset(x: 3, y: 2)
                    }
                    Text("#\(player.place)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(secondary)
                }
                .opacity(player.health <= 0 ? 0.5 : 1)
                .help(heroHelp(player))
            }
            Spacer(minLength: 0)
        }
    }

    private func heroHelp(_ player: BGLobbyPlayer) -> String {
        var text = "\(CardDB.shared.displayName(for: player.heroCardID)) · 第 \(player.place) 名 · \(player.health) 血"
        if player.armor > 0 { text += " · \(player.armor) 甲" }
        text += " · \(player.tavernTier) 本"
        if player.isLocal { text += " · 我方" }
        if let board = player.lastBoard {
            let ago = board.round
            text += "\n上次交手：第 \(ago) 轮 · \(board.units.count) 个随从"
        }
        return text
    }

    private func timeline(_ session: BGSessionState, rounds: [BGRoundRecord], selected: BGRoundRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider().overlay(Palette.cardStroke)
            HStack(spacing: 6) {
                Text("交手时间轴")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text("点击轮次可回看双方战前站位")
                    .font(.system(size: 10))
                    .foregroundStyle(secondary)
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(rounds) { record in
                        Button {
                            selectedRound = record.round
                        } label: {
                            Text("第 \(record.round) 轮")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(record.round == selected.round ? Color.black : Palette.textPrimary)
                                .padding(.horizontal, 7)
                                .frame(height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(record.round == selected.round ? Palette.gold : Color(hex: 0x150B19))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(Palette.cardStroke, lineWidth: record.round == selected.round ? 0 : 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 5) {
                Text("第 \(selected.round) 轮对手")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(secondary)
                Text(CardDB.shared.displayName(for: selected.opponentHeroCardID))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                Text("· 玩家 #\(selected.opponentSeat)")
                    .font(.system(size: 10))
                    .foregroundStyle(secondary)
                Spacer()
            }
            boardRow("我方", units: selected.localUnits, session: session)
            boardRow("对方", units: selected.opponentUnits, session: session)
        }
    }

    @ViewBuilder
    private func boardRow(_ title: String, units: [BGUnit], session: BGSessionState) -> some View {
        if units.isEmpty {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(secondary)
                    .frame(width: 26, alignment: .leading)
                Text(title == "我方" ? "当时没有随从" : "当时对方没有随从")
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
            }
        } else {
            HStack(alignment: .top, spacing: 6) {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(secondary)
                    .frame(width: 26, alignment: .leading)
                    .padding(.top, 4)
                HStack(spacing: 3) {
                    ForEach(units) { unit in
                        BGTooltipUnitChip(unit: unit)
                            .help(unitHelp(unit))
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func unitHelp(_ unit: BGUnit) -> String {
        var parts = [CardDB.shared.displayName(for: unit.cardID)]
        if unit.golden { parts.append("金色") }
        if unit.taunt { parts.append("嘲讽") }
        if unit.divineShield { parts.append("圣盾") }
        if unit.windfury { parts.append("风怒") }
        if unit.reborn { parts.append("复生") }
        if unit.tier > 0 { parts.append("\(unit.tier)★") }
        return parts.joined(separator: " · ")
    }
}
