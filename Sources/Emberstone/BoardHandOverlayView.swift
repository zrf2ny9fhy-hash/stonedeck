import SwiftUI
import AppKit
import EmberstoneCore

// MARK: - 覆盖层标记视图（T06 对手手牌 / T07 棋盘入场顺序）
//
// Firestone 把这两类信息直接叠加在炉石窗口上：对手手牌每个卡背上方显示入手回合号
// （`opponent-card-turn-number`，起手显示 M），随从上方显示入场顺序（`minion-on-board-overlay`
// 的 `playOrder`）。两者都不是屏幕像素识别，而是「覆盖层窗口 + 相对窗口坐标 + 手写偏移表」。
//
// 本文件的定位基准是「炉石窗口内容矩形」，由外部 `BoardHandOverlayController` 用 CGWindowList
// 取到窗口 frame 后，把整块透明覆盖层铺上去；窗口内用 GeometryReader 拿到尺寸，再按 Firestone
// `buildHandAdjustment` 的手写偏移表（相对手牌区中心，单位 vw）排对手手牌标记，按棋盘对称布局
// 排随从入场序号。覆盖层 `ignoresMouseEvents`，不拦截炉石的拖拽与点选。

// MARK: - Firestone 手牌偏移表（buildHandAdjustment 的移植）

/// 单张手牌的相对偏移（相对手牌区中心，单位是手牌区宽度的 0.2 倍，即 1 = 0.2 vw）。
struct HandSlotAdjustment {
    let positionLeft: [Int: Double]
    let positionTop: [Int: Double]
}

/// Firestone `buildHandAdjustment` 的 1…12 张手牌偏移表（原值是「相对中心像素数 / 5」，
/// 这里保留原数值；渲染时再乘以手牌区宽度的 0.2）。对手手牌区大致在窗口顶部 0…22% 高度。
enum FirestoneHandAdjustment {
    static let table: [Int: HandSlotAdjustment] = [
        1: HandSlotAdjustment(positionLeft: [0: -31], positionTop: [0: 29]),
        2: HandSlotAdjustment(positionLeft: [0: -58, 1: -4], positionTop: [0: 28, 1: 29]),
        3: HandSlotAdjustment(positionLeft: [0: -75, 1: -25, 2: 23], positionTop: [0: 28, 1: 28, 2: 28]),
        4: HandSlotAdjustment(positionLeft: [0: -95, 1: -52, 2: -7, 3: 39], positionTop: [0: 14, 1: 24, 2: 29, 3: 25]),
        5: HandSlotAdjustment(positionLeft: [0: -99, 1: -65, 2: -29, 3: 6, 4: 42], positionTop: [0: 15, 1: 23, 2: 30, 3: 27, 4: 21]),
        6: HandSlotAdjustment(positionLeft: [0: -103, 1: -75, 2: -45, 3: -15, 4: 17, 5: 45], positionTop: [0: 10, 1: 21, 2: 27, 3: 31, 4: 29, 5: 23]),
        7: HandSlotAdjustment(positionLeft: [0: -106, 1: -81, 2: -56, 3: -29, 4: -3, 5: 22, 6: 46], positionTop: [0: 11, 1: 21, 2: 28, 3: 31, 4: 30, 5: 26, 6: 19]),
        8: HandSlotAdjustment(positionLeft: [0: -104, 1: -84, 2: -62, 3: -40, 4: -17, 5: 6, 6: 28, 7: 48], positionTop: [0: 9, 1: 19, 2: 25, 3: 29, 4: 31, 5: 30, 6: 26, 7: 19]),
        9: HandSlotAdjustment(positionLeft: [0: -106, 1: -87, 2: -69, 3: -49, 4: -30, 5: -10, 6: 9, 7: 29, 8: 49], positionTop: [0: 3, 1: 14, 2: 23, 3: 29, 4: 31, 5: 30, 6: 28, 7: 23, 8: 15]),
        10: HandSlotAdjustment(positionLeft: [0: -108, 1: -90, 2: -74, 3: -56, 4: -39, 5: -21, 6: -3, 7: 15, 8: 33, 9: 50], positionTop: [0: 5, 1: 14, 2: 21, 3: 26, 4: 31, 5: 32, 6: 31, 7: 29, 8: 23, 9: 16]),
        11: HandSlotAdjustment(positionLeft: [0: -109, 1: -92, 2: -76, 3: -60, 4: -44, 5: -28, 6: -13, 7: 3, 8: 20, 9: 35, 10: 50], positionTop: [0: 7, 1: 15, 2: 22, 3: 28, 4: 32, 5: 34, 6: 34, 7: 32, 8: 28, 9: 23, 10: 19]),
        12: HandSlotAdjustment(positionLeft: [0: -109, 1: -95, 2: -80, 3: -66, 4: -51, 5: -37, 6: -22, 7: -7, 8: 9, 9: 23, 10: 38, 11: 53], positionTop: [0: 3, 1: 11, 2: 18, 3: 25, 4: 29, 5: 32, 6: 33, 7: 33, 8: 31, 9: 28, 10: 23, 11: 18]),
    ]
}

// MARK: - 覆盖层根视图

/// 铺满整个炉石窗口的透明覆盖层：上层是对手手牌入手回合标记，下层是双方棋盘随从入场序号。
/// 只在实时对局的 playing / mulligan 阶段显示；结束、待机、选牌预览都不画。
struct BoardHandOverlayView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        GeometryReader { geo in
            let snap = model.snapshot
            let inGame = snap != nil && !model.isShowingDeckPreview && snap!.phase != .ended
            if inGame, let snap {
                ZStack {
                    if model.showBoardOrderOverlay {
                        boardOrderMarkers(snap, size: geo.size)
                    }
                    if model.showOpponentHandOverlay, !snap.opponentSlots.isEmpty {
                        opponentHandMarkers(snap, size: geo.size)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: T06 对手手牌入手回合

    private func opponentHandMarkers(_ snap: GameSnapshot, size: CGSize) -> some View {
        let slots = snap.opponentSlots.sorted { $0.position < $1.position }
        guard let adj = FirestoneHandAdjustment.table[min(12, max(1, slots.count))] else {
            return AnyView(EmptyView())
        }
        // 对手手牌区中心：窗口宽度中点，垂直约在顶部 11% 处（对手手牌卡背所在带）。
        let centerX = size.width * 0.5
        let centerY = size.height * 0.11
        // Firestone `cardPositionLeft` = 0.2 * positionLeft（单位 vw，即窗口宽的 1%）。
        // 这里直接换算成点：偏移 = 0.2 * positionLeft * width / 100。
        let unitX = size.width * 0.2 / 100.0
        let unitY = size.width * 0.2 / 100.0
        return AnyView(
            ZStack(alignment: .topLeading) {
                ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                    let left = centerX + (adj.positionLeft[index] ?? 0) * unitX
                    let top = centerY + (adj.positionTop[index] ?? 0) * unitY
                    OpponentHandTurnMarker(slot: slot, turn: snap.turn)
                        .position(x: left, y: top)
                }
            }
        )
    }

    // MARK: T07 棋盘随从入场顺序

    private func boardOrderMarkers(_ snap: GameSnapshot, size: CGSize) -> some View {
        // 按 zonePosition 排序后，用「排序后的 index」均分位置（zonePosition 是全局递增槽位号，非 0..N 连续）。
        let local = snap.localBoard.sorted { $0.zonePosition < $1.zonePosition }
        let opponent = snap.opponentBoard.sorted { $0.zonePosition < $1.zonePosition }
        guard !local.isEmpty || !opponent.isEmpty else { return AnyView(EmptyView()) }
        // 炉石棋盘：我方随从在下半区（约 80% 高），对手在上半区（约 34% 高），两侧随从沿中线对称排列。
        return AnyView(
            ZStack(alignment: .topLeading) {
                ForEach(Array(local.enumerated()), id: \.element.id) { index, m in
                    BoardOrderMarker(order: m.playOrder)
                        .position(x: boardX(index: index, count: local.count, width: size.width),
                                  y: size.height * 0.80)
                }
                ForEach(Array(opponent.enumerated()), id: \.element.id) { index, m in
                    BoardOrderMarker(order: m.playOrder)
                        .position(x: boardX(index: index, count: opponent.count, width: size.width),
                                  y: size.height * 0.34)
                }
            }
        )
    }

    /// 随从在场上的水平位置：按 zonePosition 均分在中央区域（左右各留约 18% 给英雄/牌库）。
    private func boardX(index: Int, count: Int, width: CGFloat) -> CGFloat {
        guard count > 1 else { return width * 0.5 }
        let left = width * 0.18
        let right = width * 0.82
        let step = (right - left) / CGFloat(max(1, count - 1))
        return left + step * CGFloat(max(0, min(count - 1, index)))
    }
}

// MARK: - 单个标记

/// 对手手牌一张卡背的入手回合标记：起手显示「M」，否则显示回合号；已知牌名时用金色。
private struct OpponentHandTurnMarker: View {
    let slot: HandSlot
    let turn: Int

    private var label: String {
        if let t = slot.entered { return t == 0 ? "M" : String((t + 1) / 2) }
        return "·"
    }

    private var color: Color {
        if slot.knownName != nil { return TrackerTheme.gold }
        if slot.entered == turn && turn > 0 { return TrackerTheme.winGreen }
        return TrackerTheme.color1
    }

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            .frame(minWidth: 18, minHeight: 18)
            .background(Circle().fill(TrackerTheme.color7.opacity(0.92)))
            .overlay(Circle().strokeBorder(color.opacity(0.7), lineWidth: 1))
            .help(handHelp)
            .allowsHitTesting(false)
    }

    private var handHelp: String {
        let name = slot.knownName ?? "未公开"
        guard let t = slot.entered else { return name + " · 入手时间未知" }
        return name + " · " + (t == 0 ? "起手保留" : "第\((t + 1) / 2)回合入手")
    }
}

/// 随从入场顺序标记：第几个入场；没有入场记录（召唤/衍生）不显示。
private struct BoardOrderMarker: View {
    let order: Int?

    var body: some View {
        if let order {
            Text("\(order)")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(TrackerTheme.color1)
                .frame(minWidth: 16, minHeight: 16)
                .background(RoundedRectangle(cornerRadius: 3).fill(TrackerTheme.color7.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(TrackerTheme.color1.opacity(0.6), lineWidth: 1))
                .help("入场顺序：第 \(order) 个")
                .allowsHitTesting(false)
        }
    }
}
