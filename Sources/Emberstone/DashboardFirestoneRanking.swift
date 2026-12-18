import SwiftUI
import EmberstoneCore

private enum RankingWindow: String, CaseIterable, Identifiable {
    case all = "全部时间"
    case month = "最近 30 天"
    case quarter = "最近 90 天"
    var id: String { rawValue }

    var cutoff: Date? {
        switch self {
        case .all: return nil
        case .month: return Date().addingTimeInterval(-30 * 86_400)
        case .quarter: return Date().addingTimeInterval(-90 * 86_400)
        }
    }
}

/// Firestone「Ranking」简化版：按天梯筛选历史对局里带精确段位的记录，画出段位走势。
struct RankingHistoryCard: View {
    @ObservedObject var model: AppModel
    @State private var ladder: RankedLadder = .standard
    @State private var window: RankingWindow = .all
    @State private var hoverIndex: Int?

    private struct Point: Identifiable {
        let id: UUID
        let date: Date
        let position: RankPosition
        let score: Int
    }

    private var points: [Point] {
        let cutoff = window.cutoff
        return model.history.compactMap { record in
            guard record.playMode == ladder.mode,
                  let position = record.rankPosition,
                  let score = rankScore(position) else { return nil }
            if let cutoff, record.date < cutoff { return nil }
            return Point(id: record.id, date: record.date, position: position, score: score)
        }.sorted { $0.date < $1.date }
    }

    private func rankScore(_ position: RankPosition) -> Int? {
        if position.league == .legend { return 51 }
        guard let tier = position.tier,
              let index = RankLeague.ordered.firstIndex(of: position.league) else { return nil }
        return index * 10 + (11 - tier)
    }

    var body: some View {
        CardShell("排名", icon: "chart.line.uptrend.xyaxis") {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Picker("", selection: $ladder) {
                        ForEach([RankedLadder.standard, .wild], id: \.self) { value in
                            Text(value.title).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 118)
                    .controlSize(.small)
                    Picker("", selection: $window) {
                        ForEach(RankingWindow.allCases) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 226)
                    .controlSize(.small)
                    Spacer()
                    if let last = points.last {
                        Text(last.position.title)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Palette.gold)
                    }
                }
                if points.count < 2 {
                    Text(points.isEmpty
                         ? "还没 \(ladder.title) 带精确段位的历史对局；完成一局并识别段位后会出现排名走势。"
                         : "至少需要 2 局带精确段位的历史对局，才能画出排名走势。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 16)
                } else {
                    GeometryReader { geo in
                        ZStack(alignment: .topLeading) {
                            Canvas { context, size in
                                draw(points: points, context: context, size: size, hoverIndex: hoverIndex)
                            }
                            if let hoverIndex, points.indices.contains(hoverIndex) {
                                let point = points[hoverIndex]
                                let xy = chartPoint(index: hoverIndex, score: point.score, size: geo.size)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(point.position.title)
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Palette.gold)
                                    Text(formatDateTime(point.date))
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(Palette.textSecondary)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .frame(width: 136, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1A0F1E).opacity(0.97)))
                                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.gold.opacity(0.4), lineWidth: 1))
                                .position(
                                    x: min(max(xy.x, 75), geo.size.width - 75),
                                    y: max(25, xy.y - 28)
                                )
                            }
                        }
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                hoverIndex = nearestIndex(at: location, size: geo.size)
                            case .ended:
                                hoverIndex = nil
                            }
                        }
                    }
                    .frame(height: 150)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0x150B19))
                    )
                    HStack(spacing: 8) {
                        Text("\(points.first?.position.title ?? "—") → \(points.last?.position.title ?? "—")")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                        Spacer()
                        Text("\(points.count) 条记录 · 最高 \(highestTitle)")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    ForEach(points.suffix(5).reversed()) { point in
                        HStack(spacing: 8) {
                            Text(point.position.title)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                                .frame(width: 80, alignment: .leading)
                            Text(formatDateTime(point.date))
                                .font(.system(size: 9.5))
                                .foregroundStyle(Palette.textTertiary)
                            Spacer()
                            Text("段位分 \(point.score)")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 23)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x1A0F1E)))
                    }
                }
            }
        }
        .onChange(of: ladder) { _, _ in hoverIndex = nil }
        .onChange(of: window) { _, _ in hoverIndex = nil }
    }

    private var highestTitle: String {
        guard let best = points.max(by: { $0.score < $1.score }) else { return "—" }
        return best.position.title
    }

    private func chartPoint(index: Int, score: Int, size: CGSize) -> CGPoint {
        let pad: CGFloat = 12
        let scores = points.map(\.score)
        let lo = scores.min() ?? 0
        let hi = scores.max() ?? 1
        let span = max(1, hi - lo)
        let stepX = (size.width - pad * 2) / CGFloat(max(1, points.count - 1))
        return CGPoint(
            x: pad + CGFloat(index) * stepX,
            y: size.height - pad - (CGFloat(score - lo) / CGFloat(span)) * (size.height - pad * 2)
        )
    }

    private func nearestIndex(at location: CGPoint, size: CGSize) -> Int? {
        guard !points.isEmpty else { return nil }
        let pad: CGFloat = 12
        let stepX = (size.width - pad * 2) / CGFloat(max(1, points.count - 1))
        guard stepX > 0 else { return nil }
        return min(max(Int(((location.x - pad) / stepX).rounded()), 0), points.count - 1)
    }

    private func draw(points: [Point], context: GraphicsContext, size: CGSize, hoverIndex: Int?) {
        let pad: CGFloat = 12
        var path = Path()
        for (index, point) in points.enumerated() {
            let xy = chartPoint(index: index, score: point.score, size: size)
            if index == 0 { path.move(to: xy) }
            else { path.addLine(to: xy) }
        }
        context.stroke(path, with: .color(Palette.gold.opacity(0.85)), lineWidth: 1.6)
        if let hoverIndex, points.indices.contains(hoverIndex) {
            let xy = chartPoint(index: hoverIndex, score: points[hoverIndex].score, size: size)
            var guide = Path()
            guide.move(to: CGPoint(x: xy.x, y: pad))
            guide.addLine(to: CGPoint(x: xy.x, y: size.height - pad))
            context.stroke(guide, with: .color(Palette.gold.opacity(0.3)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        for (index, point) in points.enumerated() {
            let xy = chartPoint(index: index, score: point.score, size: size)
            let radius: CGFloat = index == hoverIndex ? 4.5 : 2.2
            context.fill(
                Path(ellipseIn: CGRect(x: xy.x - radius, y: xy.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Palette.gold)
            )
        }
    }
}

/// Firestone「High-win runs」的本机数据版本：只在本机竞技场记录中筛选高胜轮次。
struct ArenaHighWinsCard: View {
    @ObservedObject var model: AppModel
    let openDeckDetail: (DeckDetailTarget) -> Void
    @State private var period: ArenaRunPeriod = .all
    @State private var heroClassRaw = "ALL"

    private var allRuns: [ArenaRun] {
        ArenaRunBuilder.build(from: model.history)
            .filter { $0.wins >= 10 }
            .sorted { ($0.endedAt, $0.wins) > ($1.endedAt, $1.wins) }
    }
    private var runs: [ArenaRun] {
        allRuns.filter {
            period.matches($0.endedAt) &&
                (heroClassRaw == "ALL" || $0.heroClass.rawValue == heroClassRaw)
        }
    }
    private var presentClasses: [HeroClass] {
        Array(Set(allRuns.map(\.heroClass))).sorted { $0.rawValue < $1.rawValue }
    }
    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    var body: some View {
        CardShell("高胜套牌", icon: "star.fill") {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(ArenaRunPeriod.allCases) { value in
                            Button(value.rawValue) { period = value }
                        }
                    } label: {
                        highWinFilterLabel(period.rawValue)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    Menu {
                        Button("全部职业") { heroClassRaw = "ALL" }
                        Divider()
                        ForEach(presentClasses, id: \.rawValue) { value in
                            Button(value.displayName) { heroClassRaw = value.rawValue }
                        }
                    } label: {
                        highWinFilterLabel(classTitle)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    Spacer()
                }
                if runs.isEmpty {
                    Text(allRuns.isEmpty ? "还没有 10 胜以上的竞技场轮次。" : "没有符合筛选条件的高胜轮次。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 14)
                } else {
                    VStack(spacing: 5) {
                        ForEach(runs) { run in
                        Button {
                            openDeckDetail(model.deckDetailTarget(for: run))
                        } label: {
                            HStack(spacing: 8) {
                                ClassBadge(heroClass: run.heroClass, size: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(run.deckName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Palette.textPrimary)
                                        .lineLimit(1)
                                    Text("\(run.heroClass.displayName) · \(run.recordText) · \(formatDateTime(run.endedAt))")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                Spacer()
                                Text("\(run.wins) 胜")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Palette.gold)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 42)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1A0F1E)))
                        }
                        .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func highWinFilterLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}
