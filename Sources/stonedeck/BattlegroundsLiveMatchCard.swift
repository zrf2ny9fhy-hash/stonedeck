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
            BGCombatForecastView(localUnits: selected.localUnits, opponentUnits: selected.opponentUnits)
            disconnectRow
        }
    }

    @ViewBuilder
    private var disconnectRow: some View {
        if model.manualDisconnectEnabled {
            HStack(spacing: 6) {
                Button("手动拔线") { model.requestManualDisconnect() }
                    .buttonStyle(BGSmallButtonStyle())
                    .disabled(model.manualDisconnectBlockReason != nil)
                    .help(model.manualDisconnectBlockReason ?? "本轮已确认战斗，可以尝试拔线（每轮一次）")
                Text(model.manualDisconnectBlockReason ?? "可拔线 · 每轮一次")
                    .font(.system(size: 10))
                    .foregroundStyle(model.manualDisconnectBlockReason == nil ? Palette.green : secondary)
                Spacer(minLength: 0)
            }
            if let notice = model.manualDisconnectNotice {
                Text(notice)
                    .font(.system(size: 10))
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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


/// 基础机制的战斗胜率预测（实验）。未建模机制不给概率，只说明原因。
private struct BGCombatForecastView: View {
    let localUnits: [BGUnit]
    let opponentUnits: [BGUnit]

    @State private var result: BGBattleForecastResult?
    @State private var computing = false

    private var inputKey: String {
        let l = localUnits.map { "\($0.cardID):\($0.attack):\($0.health):\($0.golden):\($0.taunt):\($0.divineShield):\($0.reborn):\($0.windfury)" }.joined(separator: ",")
        let o = opponentUnits.map { "\($0.cardID):\($0.attack):\($0.health):\($0.golden):\($0.taunt):\($0.divineShield):\($0.reborn):\($0.windfury)" }.joined(separator: ",")
        return l + "|" + o
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            switch result {
            case .some(.ok(let f)):
                HStack(spacing: 8) {
                    Text("胜率预测")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.gold)
                    Text("胜 " + percent(f.winRate) + " · 平 " + percent(f.tieRate) + " · 负 " + percent(f.lossRate))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.textPrimary)
                    Spacer(minLength: 0)
                    Text("\(f.samples) 次抽样 · \(f.rulesVersion)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color(hex: 0x7D6A82))
                }
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        Rectangle().fill(Palette.green).frame(width: geo.size.width * f.winRate)
                        Rectangle().fill(Color(hex: 0x8A7A93)).frame(width: geo.size.width * f.tieRate)
                        Rectangle().fill(Palette.red).frame(width: geo.size.width * f.lossRate)
                    }
                }
                .frame(height: 6)
                .clipShape(RoundedRectangle(cornerRadius: 3))
            case .some(.unavailable(let reason)):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("胜率预测")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.gold)
                    Text("未给出概率：\(reason)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: 0xA892AB))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .none:
                Text(computing ? "正在计算胜率预测…" : "胜率预测（等待输入）")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(hex: 0x7D6A82))
            }
        }
        .task(id: inputKey) { await compute() }
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }

    @MainActor
    private func compute() async {
        computing = true
        let local = localUnits
        let opponent = opponentUnits
        let value = await Task.detached(priority: .utility) {
            BattlegroundsBattleSimulator.forecast(local: local, opponent: opponent, samples: 2000)
        }.value
        if !Task.isCancelled {
            result = value
            computing = false
        }
    }
}


private struct BGSmallButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Palette.gold)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 4).fill(Palette.gold.opacity(configuration.isPressed ? 0.25 : 0.12)))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.gold.opacity(0.35), lineWidth: 1))
    }
}
