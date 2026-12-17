import SwiftUI
import AppKit
import EmberstoneCore

/// C21 回放列表：完成对战后自动保存到本地，不联网。
struct ReplaySessionsCard: View {
    @ObservedObject var model: AppModel
    @State private var selected: ReplayDocument?

    var body: some View {
        CardShell(
            "对局回放",
            icon: "play.rectangle",
            trailing: {
                if !model.replays.isEmpty {
                    Text("\(model.replays.count) 局 · 仅本机")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 6) {
                if model.replays.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                        Text("还没有回放")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                        Text("完成一局对战后会自动保存逐回合回放。回放只含日志里的可见信息，仅保存在本机、不上传。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.textTertiary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 12)
                } else {
                    ForEach(Array(model.replays.prefix(8))) { replay in
                        Button { selected = replay } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.accentSoft)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(replay.deckName) · \(replay.resultText)")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Palette.textPrimary)
                                        .lineLimit(1)
                                    Text("\(formatDateTime(replay.endedAt ?? replay.startedAt ?? replay.savedAt)) · \(replay.frames.count) 个回合节点")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Palette.textTertiary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.035)))
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("点一条打开回放：支持时间轴、上一/下一回合和自动播放。")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textTertiary)
                        .padding(.top, 2)
                }
            }
        }
        .sheet(item: $selected) { replay in
            ReplayViewerView(replay: replay)
        }
    }
}

/// 逐回合回放查看器：只读取本地记录，不访问炉石或网络。
struct ReplayViewerView: View {
    let replay: ReplayDocument
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int = 0
    @State private var playing = false
    @State private var speed: Double = 1
    @State private var elapsed: Double = 0

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var frame: ReplayFrame? {
        guard !replay.frames.isEmpty else { return nil }
        return replay.frames[min(max(0, index), replay.frames.count - 1)]
    }

    private var phaseText: String {
        switch frame?.phaseRaw {
        case "mulligan": return "换牌"
        case "playing": return "对战中"
        case "ended": return "对局结束"
        default: return "—"
        }
    }

    private var localHero: String {
        HeroClass(rawValue: frame?.local.heroClassRaw ?? replay.localHeroClassRaw)?.displayName ?? "未知职业"
    }

    private var opponentHero: String {
        HeroClass(rawValue: frame?.opponent.heroClassRaw ?? replay.opponentHeroClassRaw)?.displayName ?? "未知职业"
    }

    var body: some View {
        ZStack {
            DashboardBackground()
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "play.rectangle.fill")
                        .foregroundStyle(Palette.accentSoft)
                    Text("对局回放")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Palette.textPrimary)
                    Text("\(replay.deckName) · \(replay.resultText)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 8)
                    if let ended = replay.endedAt ?? replay.startedAt {
                        Text(formatDateTime(ended))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    Button("关闭") { dismiss() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                }

                if let frame {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("第 \(frame.round) 回合 · \(phaseText)")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(Palette.textPrimary)
                            Text("我方 \(localHero)  vs  对手 \(opponentHero) · 回放节点 \(index + 1)/\(replay.frames.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.textSecondary)
                        }
                        Spacer(minLength: 8)
                        if let at = frame.at {
                            Text(formatClock(at))
                                .font(.system(size: 24, weight: .heavy, design: .monospaced))
                                .foregroundStyle(Palette.accentSoft)
                        }
                    }
                    .padding(.horizontal, 12)

                    replayTimeline
                        .padding(.horizontal, 12)

                    HStack(alignment: .top, spacing: 10) {
                        playerColumn(title: "我方", side: frame.local, hand: frame.localHand,
                                     board: frame.localBoard, isLocal: true)
                        playerColumn(title: "对手", side: frame.opponent, hand: frame.opponentKnownHand,
                                     board: frame.opponentBoard, isLocal: false)
                    }
                    .padding(.horizontal, 12)

                    HStack(spacing: 7) {
                        Button("上一回合") { jumpTurn(-1) }
                            .buttonStyle(SecondaryButtonStyle(height: 27))
                            .disabled(!hasEarlierTurn)
                        Button("上一节点") { step(-1) }
                            .buttonStyle(SecondaryButtonStyle(height: 27))
                            .disabled(index <= 0)
                        Button(playing ? "暂停" : "播放") {
                            if !playing, index >= replay.frames.count - 1 { index = 0 }
                            playing.toggle()
                            elapsed = 0
                        }
                        .buttonStyle(PrimaryButtonStyle(height: 27))
                        .disabled(replay.frames.count < 2)
                        Button("下一节点") { step(1) }
                            .buttonStyle(SecondaryButtonStyle(height: 27))
                            .disabled(index >= replay.frames.count - 1)
                        Button("下一回合") { jumpTurn(1) }
                            .buttonStyle(SecondaryButtonStyle(height: 27))
                            .disabled(!hasLaterTurn)
                        Spacer(minLength: 4)
                        Picker("速度", selection: $speed) {
                            Text("0.5×").tag(0.5)
                            Text("1×").tag(1.0)
                            Text("2×").tag(2.0)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 112)
                        .font(.system(size: 9.5, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                } else {
                    Spacer()
                    Text("这条回放没有可播放的帧")
                        .foregroundStyle(Palette.textSecondary)
                    Spacer()
                }
            }
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .frame(width: 860, height: 640)
        .preferredColorScheme(.dark)
        .onReceive(ticker) { _ in
            guard playing else { return }
            elapsed += 0.25
            let interval = 1.2 / max(0.5, speed)
            if elapsed >= interval {
                elapsed = 0
                if index < replay.frames.count - 1 { index += 1 } else { playing = false }
            }
        }
        .onDisappear { playing = false }
    }

    private var replayTimeline: some View {
        VStack(alignment: .leading, spacing: 3) {
            Slider(
                value: Binding(get: { Double(index) }, set: { index = Int($0.rounded()) }),
                in: 0...Double(max(1, replay.frames.count - 1)),
                step: 1
            )
            .tint(Palette.accent)
            HStack {
                Text("换牌")
                Spacer()
                Text("第 \(frame?.round ?? 0) 回合")
                Spacer()
                Text("结束")
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Palette.textTertiary)
        }
        .disabled(replay.frames.count < 2)
    }

    private func playerColumn(
        title: String, side: ReplayPlayerState?, hand: [ReplayCard],
        board: [ReplayCard], isLocal: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(isLocal ? Palette.accentSoft : Palette.blue)
                if let side {
                    Text(heroName(side.heroClassRaw))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Spacer(minLength: 4)
                    if side.isCurrent {
                        MiniChip(text: "行动中", tint: Palette.green)
                    }
                }
            }
            if let side {
                Text("生命 \(side.health) · 护甲 \(side.armor) · 法力 \(side.mana)/\(side.maxMana)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text("手牌 \(side.handCount) · 牌库 \(side.deckCount) · 疲劳 \(side.fatigue)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
            cardLine(title: isLocal ? "手牌" : "已知手牌", cards: hand, combat: false)
            cardLine(title: "场面", cards: board, combat: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 0.8))
    }

    private func heroName(_ raw: String) -> String {
        HeroClass(rawValue: raw)?.displayName ?? "未知职业"
    }

    private func cardLine(title: String, cards: [ReplayCard], combat: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(Palette.textTertiary)
            if cards.isEmpty {
                Text("—")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.textTertiary)
            } else {
                let text = cards.prefix(14).map { card -> String in
                    if combat { return "\(card.name) \(card.attack ?? 0)/\(card.health ?? 0)" }
                    return "\(card.name)"
                }.joined(separator: "  ·  ")
                Text(text)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hasEarlierTurn: Bool {
        replay.frames.prefix(max(0, index)).contains { $0.round < (frame?.round ?? 0) }
    }

    private var hasLaterTurn: Bool {
        replay.frames.dropFirst(min(index + 1, replay.frames.count)).contains { $0.round > (frame?.round ?? 0) }
    }

    private func step(_ delta: Int) {
        playing = false
        index = min(max(0, index + delta), max(0, replay.frames.count - 1))
        elapsed = 0
    }

    private func jumpTurn(_ direction: Int) {
        guard let current = frame else { return }
        if direction < 0, let target = replay.frames.lastIndex(where: { $0.round < current.round }) {
            index = target
        } else if direction > 0,
                  let target = replay.frames.firstIndex(where: { $0.round > current.round }) {
            index = target
        }
        playing = false
        elapsed = 0
    }
}
