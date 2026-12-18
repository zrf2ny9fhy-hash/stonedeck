import SwiftUI
import EmberstoneCore

/// Firestone「Stats」的本机数据版本：按模式/时间筛选，展示总场次、胜率、先手胜率、
/// 回合与时长，以及我方/对手职业分布。只做本机历史统计，不伪造环境数据。
struct ConstructedStatsPage: View {
    @ObservedObject var model: AppModel
    @State private var ladder: RankedLadder = .standard
    @State private var recentOnly = false

    private struct ClassLine: Identifiable {
        let heroClass: HeroClass
        let games: Int
        let wins: Int
        let losses: Int
        var id: String { heroClass.rawValue }
        var winRate: Double? { wins + losses > 0 ? Double(wins) / Double(wins + losses) : nil }
    }

    private var records: [MatchRecord] {
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        return model.history.filter { record in
            guard record.result != .unknown, record.playMode == ladder.mode else { return false }
            return !recentOnly || record.date >= cutoff
        }
    }

    private var wins: Int { records.filter { $0.result == .win }.count }
    private var losses: Int { records.filter { $0.result == .loss }.count }
    private var ties: Int { records.filter { $0.result == .tie }.count }
    private var firstRecords: [MatchRecord] { records.filter { $0.localIsFirst == true } }
    private var secondRecords: [MatchRecord] { records.filter { $0.localIsFirst == false } }
    private var averageRounds: Double? {
        records.isEmpty ? nil : Double(records.reduce(0) { $0 + $1.roundCount }) / Double(records.count)
    }
    private var averageDuration: TimeInterval? {
        let durations = records.compactMap { record -> TimeInterval? in
            guard let start = record.startedAt, let end = record.endedAt, end > start else { return nil }
            return end.timeIntervalSince(start)
        }
        guard !durations.isEmpty else { return nil }
        return durations.reduce(0, +) / Double(durations.count)
    }

    private func rate(wins: Int, losses: Int) -> String {
        wins + losses > 0 ? String(format: "%.1f%%", Double(wins) * 100 / Double(wins + losses)) : "—"
    }

    private func sideRate(_ records: [MatchRecord]) -> String {
        let w = records.filter { $0.result == .win }.count
        let l = records.filter { $0.result == .loss }.count
        return rate(wins: w, losses: l)
    }

    private var heroBreakdown: [ClassLine] {
        let grouped = Dictionary(grouping: records, by: \.heroClass)
        return grouped.map { heroClass, rows in
            ClassLine(
                heroClass: heroClass,
                games: rows.count,
                wins: rows.filter { $0.result == .win }.count,
                losses: rows.filter { $0.result == .loss }.count
            )
        }.sorted { $0.games > $1.games }
    }

    private var opponentBreakdown: [ClassLine] {
        let grouped = Dictionary(grouping: records, by: \.opponentClass)
        return grouped.map { heroClass, rows in
            ClassLine(
                heroClass: heroClass,
                games: rows.count,
                wins: rows.filter { $0.result == .win }.count,
                losses: rows.filter { $0.result == .loss }.count
            )
        }.sorted { $0.games > $1.games }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("对局统计")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Picker("", selection: Binding(
                    get: { ladder },
                    set: { newValue in
                        guard newValue != ladder else { return }
                        ladder = newValue
                        model.selectRankLadder(newValue)
                    }
                )) {
                    ForEach([RankedLadder.standard, .wild], id: \.self) { value in
                        Text(value.title).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)
                .controlSize(.small)
                Toggle("最近 30 天", isOn: $recentOnly)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10.5))
            }

            if records.isEmpty {
                Text("还没有 \(ladder.title) 对局记录。完成后这里会显示本机统计。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 24)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    stat("总场次", "\(records.count)", symbol: "number")
                    stat("胜率", rate(wins: wins, losses: losses), symbol: "percent")
                    stat("先手胜率", sideRate(firstRecords), symbol: "arrow.up.right")
                    stat("后手胜率", sideRate(secondRecords), symbol: "arrow.down.left")
                    stat("胜", "\(wins)", symbol: "checkmark")
                    stat("负", "\(losses)", symbol: "xmark")
                    stat("平均回合", averageRounds.map { String(format: "%.1f", $0) } ?? "—", symbol: "clock")
                    stat("平均时长", durationText(averageDuration), symbol: "timer")
                }
                HStack(alignment: .top, spacing: 12) {
                    breakdownCard("我方职业", rows: heroBreakdown, total: records.count, tint: Palette.gold)
                    breakdownCard("对手职业", rows: opponentBreakdown, total: records.count, tint: Palette.blue)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func stat(_ title: String, _ value: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(title)
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke.opacity(0.7), lineWidth: 1))
    }

    private func breakdownCard(_ title: String, rows: [ClassLine], total: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Palette.textPrimary)
            ForEach(rows.prefix(7)) { row in
                HStack(spacing: 6) {
                    ClassBadge(heroClass: row.heroClass, size: 20)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(row.heroClass.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Palette.textSecondary)
                            Spacer()
                            Text("\(row.games) 场 · \(rate(wins: row.wins, losses: row.losses))")
                                .font(.system(size: 9))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Palette.cardStroke)
                                Capsule().fill(tint.opacity(0.75))
                                    .frame(width: geo.size.width * CGFloat(row.games) / CGFloat(max(1, total)))
                            }
                        }
                        .frame(height: 3)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func durationText(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "—" }
        let total = Int(seconds.rounded())
        return "\(total / 60)分\(String(format: "%02d", total % 60))秒"
    }
}
