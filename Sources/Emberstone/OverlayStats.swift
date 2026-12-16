import SwiftUI
import EmberstoneCore

/// Firestone 风格的局内战绩统计表：固定在我方悬浮面板顶部，位于英雄头与分节列表之间。
/// 局内只显示两行：「套牌胜率」与「对阵 本局对手职业」，三列网格：名称 | 胜率（带近期走势小柱图）| 胜 / 负。
struct TrackerStatsBlock: View {
    let stats: DeckWinStats

    static let rowHeight: CGFloat = 22
    static let verticalPadding: CGFloat = 6      // 上 3 + 下 3
    static let horizontalInset: CGFloat = 6
    static let dividerWidth: CGFloat = 0.8

    /// 整块统计表占用的高度（用于窗口高度封顶公式，必须与视图实际高度一致）
    static func height(rowCount: Int) -> CGFloat {
        verticalPadding + CGFloat(max(1, rowCount)) * rowHeight
    }

    private static let cellFill = Color(hex: 0x0C1424)
    private static let labelFill = Color(hex: 0x101A2C)
    private static let lineColor = Color(hex: 0x3C4B6B).opacity(0.90)
    private static let outerColor = Color(hex: 0x56678A).opacity(0.70)
    private static let rateWidth: CGFloat = 72
    private static let recordWidth: CGFloat = 44

    private struct RowModel: Identifiable {
        let id: String
        let heroClass: HeroClass?     // nil = 套牌胜率总览
        let rateText: String
        let recent: [MatchResult]
        let recordText: String
        let isOverall: Bool
    }

    private var rows: [RowModel] {
        var out: [RowModel] = [
            RowModel(
                id: "overall",
                heroClass: nil,
                rateText: stats.winRateText,
                recent: stats.recent,
                recordText: stats.recordText,
                isOverall: true
            )
        ]
        // 双保险：即便传入全量汇总，局内也只画「套牌胜率 + 本局对手职业」两行
        for (i, m) in stats.matchups.prefix(1).enumerated() {
            out.append(RowModel(
                id: "matchup-\(i)-\(m.heroClass.rawValue)",
                heroClass: m.heroClass,
                rateText: m.winRateText,
                recent: m.recent,
                recordText: m.recordText,
                isOverall: false
            ))
        }
        return out
    }

    var body: some View {
        let items = rows
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, row in
                HStack(spacing: 0) {
                    labelCell(row)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(Self.lineColor).frame(width: Self.dividerWidth)
                    rateCell(row)
                        .frame(width: Self.rateWidth)
                    Rectangle().fill(Self.lineColor).frame(width: Self.dividerWidth)
                    recordCell(row)
                        .frame(width: Self.recordWidth)
                }
                .frame(height: Self.rowHeight)
                .background(row.isOverall ? Self.labelFill : Self.cellFill)
                .overlay(alignment: .top) {
                    if index > 0 {
                        Rectangle().fill(Self.lineColor).frame(height: Self.dividerWidth)
                    }
                }
            }
        }
        .overlay(
            Rectangle()
                .strokeBorder(Self.outerColor, lineWidth: 0.8)
        )
        .padding(.horizontal, Self.horizontalInset)
        .padding(.vertical, Self.verticalPadding / 2)
        .frame(maxWidth: .infinity)
        .background(TrackerTheme.statBar.opacity(0.92))
        .overlay(alignment: .bottom) {
            Rectangle().fill(TrackerTheme.rowLine).frame(height: 1)
        }
    }

    // MARK: - Cells

    @ViewBuilder
    private func labelCell(_ row: RowModel) -> some View {
        HStack(spacing: 3) {
            if let cls = row.heroClass {
                ClassBadge(heroClass: cls, size: 13)
            }
            Text(row.isOverall ? "套牌胜率" : "对阵 \(row.heroClass?.displayName ?? "对手")")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(row.isOverall ? TrackerTheme.text : TrackerTheme.text.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if !row.isOverall {
                Text("本局")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 3)
                    .frame(height: 12)
                    .background(RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Palette.accent.opacity(0.22)))
            }
        }
        .padding(.leading, 5)
        .padding(.trailing, 2)
    }

    @ViewBuilder
    private func rateCell(_ row: RowModel) -> some View {
        HStack(spacing: 3) {
            if !row.recent.isEmpty {
                FormSparkline(results: row.recent)
            }
            Text(row.rateText)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .foregroundStyle(row.rateText == "—" ? TrackerTheme.textFaint : TrackerTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func recordCell(_ row: RowModel) -> some View {
        HStack(spacing: 3) {
            Text(row.recordText)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(row.recordText == "0 / 0" ? TrackerTheme.textFaint : TrackerTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 近期胜负走势小柱图：胜 = 高柱（绿）、负 = 矮柱（红）、平 = 中柱（灰）；旧 → 新从左到右。
struct FormSparkline: View {
    let results: [MatchResult]
    var width: CGFloat = 26
    var height: CGFloat = 11

    var body: some View {
        Canvas { context, size in
            let bars = Array(results.suffix(10))
            guard !bars.isEmpty else { return }
            let barWidth: CGFloat = 2
            let gap: CGFloat = 0.6
            let slot = barWidth + gap
            let total = CGFloat(bars.count) * slot - gap
            let startX = (size.width - total) / 2
            for (i, result) in bars.enumerated() {
                let fraction: CGFloat
                let color: Color
                switch result {
                case .win:
                    fraction = 1.0
                    color = Palette.green.opacity(0.95)
                case .loss:
                    fraction = 0.40
                    color = Palette.red.opacity(0.85)
                case .tie:
                    fraction = 0.65
                    color = Color(hex: 0x8E99AE)
                case .unknown:
                    fraction = 0.30
                    color = Color(hex: 0x5A6478)
                }
                let h = max(2, size.height * fraction)
                let rect = CGRect(x: startX + CGFloat(i) * slot, y: size.height - h, width: barWidth, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: 0.7), with: .color(color))
            }
        }
        .frame(width: width, height: height)
    }
}
