import SwiftUI
import StoneDeckCore

/// HDT 风格「时段回顾」：等级积分开始→当前、最近 8 局、可用随从/禁用随从/随从类型。
/// 数据只来自本机日志；日志拿不到的（禁用种族等）明确显示「未接入」，不猜。
struct BGSessionReviewCard: View {
    @ObservedObject var model: AppModel

    private let dim = Color(hex: 0xA892AB)
    private let faint = Color(hex: 0x7D6A82)

    private var entries: [BGBattleHistoryEntry] { model.battlegroundsHistory }
    private var recent: [BGBattleHistoryEntry] { Array(entries.suffix(8).reversed()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                Text("时段回顾")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text("最近 \(min(8, entries.count)) 局")
                    .font(.system(size: 10))
                    .foregroundStyle(dim)
            }

            HStack(spacing: 14) {
                ratingSummary
                Text("可用随从 / 禁用随从 / 随从类型：未接入（日志不提供本局禁用种族）")
                    .font(.system(size: 10))
                    .foregroundStyle(faint)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }

            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本时段里没有进行过对局。")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(dim)
                    Text("打完一局酒馆战棋（日志收到 STATE=COMPLETE）后，最近 8 场会显示在这里。")
                        .font(.system(size: 10))
                        .foregroundStyle(faint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
            } else {
                table
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    @ViewBuilder
    private var ratingSummary: some View {
        let start = entries.compactMap(\.startRating).first
        let current = entries.compactMap(\.endRating).last
        HStack(spacing: 5) {
            Text("等级积分").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(dim)
            if let start, let current {
                Text("\(start)").font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.textPrimary)
                Text("→").foregroundStyle(faint)
                Text("\(current)").font(.system(size: 11, weight: .bold)).monospacedDigit().foregroundStyle(Palette.gold)
            } else if let current {
                Text("\(current)").font(.system(size: 11, weight: .bold)).monospacedDigit().foregroundStyle(Palette.gold)
            } else {
                Text("未记录").font(.system(size: 10.5)).foregroundStyle(faint)
            }
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("英雄").frame(maxWidth: .infinity, alignment: .leading)
                Text("名次").frame(width: 44, alignment: .trailing)
                Text("轮数").frame(width: 44, alignment: .trailing)
                Text("等级积分").frame(width: 76, alignment: .trailing)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(faint)
            .padding(.horizontal, 6)
            .padding(.bottom, 3)

            ForEach(recent) { entry in
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        CardArtThumb(cardID: entry.heroCardID)
                            .frame(width: 22, height: 26)
                            .background(Color.black.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        Text(CardDB.shared.displayName(for: entry.heroCardID))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(entry.placement.map { "第 \($0) 名" } ?? "—")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(placementColor(entry.placement))
                        .frame(width: 44, alignment: .trailing)
                    Text("\(entry.rounds)")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(dim)
                        .frame(width: 44, alignment: .trailing)
                    Text(ratingText(entry))
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(dim)
                        .frame(width: 76, alignment: .trailing)
                }
                .padding(.horizontal, 6)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.045)))
            }
        }
    }

    private func placementColor(_ place: Int?) -> Color {
        guard let place else { return faint }
        if place <= 4 { return Palette.green }
        return Palette.red
    }

    private func ratingText(_ entry: BGBattleHistoryEntry) -> String {
        if let s = entry.startRating, let e = entry.endRating, s != e {
            return (e >= s ? "+" : "") + "\(e - s)"
        }
        if let e = entry.endRating { return "\(e)" }
        return "—"
    }
}
