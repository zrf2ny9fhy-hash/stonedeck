import SwiftUI
import EmberstoneCore

private enum AchievementGroup: String, CaseIterable, Identifiable {
    case all = "全部"
    case hearthstone = "对战"
    case arena = "竞技场"
    case battlegrounds = "酒馆战棋"
    case collection = "收藏"
    case career = "生涯"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .all: return "trophy.fill"
        case .hearthstone: return "suit.spade.fill"
        case .arena: return "trophy"
        case .battlegrounds: return "crown.fill"
        case .collection: return "rectangle.stack.fill"
        case .career: return "star.fill"
        }
    }
}

/// Firestone「Achievements」前端：分类 / 状态 / 搜索与列表结构已就绪；
/// 成就进度需要账号数据，当前明确待接入，不显示虚假的解锁数字。
struct AchievementsPage: View {
    @State private var group: AchievementGroup = .all
    @State private var status = "全部状态"
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("成就")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text("成就进度待接入")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textTertiary)
            }
            HStack(spacing: 8) {
                TextField("搜索成就…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Menu {
                    ForEach(["全部状态", "已解锁", "未解锁"], id: \.self) { value in
                        Button(value) { status = value }
                    }
                } label: {
                    filterLabel(status)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 188), spacing: 9)], spacing: 9) {
                ForEach(AchievementGroup.allCases) { item in
                    let active = item == group
                    Button {
                        group = item
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(active ? Palette.gold : Palette.textSecondary)
                                .frame(width: 24)
                            Text(item.rawValue)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(active ? Palette.gold : Palette.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 5).fill(active ? Palette.gold.opacity(0.10) : Color(hex: 0x1A0F1E)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(active ? Palette.gold.opacity(0.45) : Palette.cardStroke.opacity(0.7), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(spacing: 6) {
                Image(systemName: "medal")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
                Text("成就数据尚未接入")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                Text("接入账号成就数据后，这里会按分类 / 状态 / 搜索显示成就与进度。")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x150B19)))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func filterLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

/// Firestone「Profile」的本机前端：先展示本地能计算的档案指标 + 已有打法画像；
/// 战网账号 / 好友 / 完整赛季档案需要后端或官方账号数据，明确留空。
struct ProfilePage: View {
    @ObservedObject var model: AppModel

    private var totalGames: Int { model.history.count }
    private var wins: Int { model.history.filter { $0.result == .win }.count }
    private var losses: Int { model.history.filter { $0.result == .loss }.count }
    private var winRate: String {
        wins + losses > 0 ? String(format: "%.1f%%", Double(wins) * 100 / Double(wins + losses)) : "—"
    }
    private var favoriteClass: String {
        Dictionary(grouping: model.history, by: \.heroClass)
            .max { $0.value.count < $1.value.count }?.key.displayName ?? "—"
    }
    private var currentRank: String {
        model.currentRankPosition?.title ?? model.currentRankBracket?.title ?? "未设置"
    }

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("个人档案")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.gold)
                    Spacer()
                    Text("本机数据")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Palette.textTertiary)
                }
                HStack(spacing: 8) {
                    SummaryStat(value: "\(totalGames)", title: "总场次", tint: Palette.gold)
                    SummaryStat(value: winRate, title: "总胜率", tint: Palette.green)
                    SummaryStat(value: favoriteClass, title: "最常玩职业", tint: Palette.blue)
                    SummaryStat(value: currentRank, title: "当前段位", tint: Palette.gold)
                }
                HStack(spacing: 8) {
                    Text("竞技场等级 \(model.arenaRating.map(String.init) ?? "—")")
                    Text("·")
                    Text("酒馆战棋 \(model.battlegroundsRating.map(String.init) ?? "—")")
                    Spacer()
                    Text("战网账号 / 好友 / 完整云端档案待接入")
                }
                .font(.system(size: 10))
                .foregroundStyle(Palette.textTertiary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))

            PlaystyleProfileCard(model: model)

            DashboardPlaceholderCard(
                title: "云端个人档案", symbol: "person.crop.circle",
                detail: "战网账号、好友列表、完整赛季档案尚未接入；当前展示本机历史与打法画像。"
            )
        }
    }
}
