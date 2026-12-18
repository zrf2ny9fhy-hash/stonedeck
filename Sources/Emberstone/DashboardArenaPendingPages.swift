import SwiftUI
import EmberstoneCore

private enum ArenaDataWindow: String, CaseIterable, Identifiable {
    case week = "最近 7 天"
    case month = "最近 30 天"
    case season = "本赛季"
    var id: String { rawValue }
}

private struct ArenaPendingNotice: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "hourglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("环境数据尚未接入")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text("筛选与表格前端已就绪；数据源补齐后自动填充。")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.gold.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.gold.opacity(0.22), lineWidth: 1))
    }
}

private func arenaPendingColumnHeader(_ title: String, width: CGFloat? = nil) -> some View {
    Text(title)
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(Palette.textTertiary)
        .frame(width: width, alignment: .trailing)
}

/// Firestone「Class Tier List」的前端骨架：筛选、表头、职业行已备好，环境统计接口未接入。
struct ArenaClassTierPage: View {
    @State private var window: ArenaDataWindow = .season

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("职业强度")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Picker("", selection: $window) {
                    ForEach(ArenaDataWindow.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 238)
                .controlSize(.small)
            }
            ArenaPendingNotice()
            HStack(spacing: 7) {
                arenaPendingColumnHeader("职业", width: nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                arenaPendingColumnHeader("Tier", width: 46)
                arenaPendingColumnHeader("胜率", width: 64)
                arenaPendingColumnHeader("选择率", width: 64)
                arenaPendingColumnHeader("样本", width: 70)
            }
            .padding(.horizontal, 8)
            LazyVStack(spacing: 3) {
                ForEach(HeroClass.allCases.filter { $0 != .neutral }, id: \.rawValue) { heroClass in
                    HStack(spacing: 7) {
                        ClassBadge(heroClass: heroClass, size: 20)
                        Text(heroClass.displayName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                        Spacer()
                        Text("—").frame(width: 46, alignment: .trailing)
                        Text("—").frame(width: 64, alignment: .trailing)
                        Text("—").frame(width: 64, alignment: .trailing)
                        Text("—").frame(width: 70, alignment: .trailing)
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.horizontal, 8)
                    .frame(height: 29)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1A0F1E)))
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

/// Firestone「Card Stats」的前端骨架：搜索、职业/费用筛选与表头可用；胜率数据待接入。
struct ArenaCardStatsPage: View {
    @State private var query = ""
    @State private var heroClassRaw = "ALL"
    @State private var costFilter = "全部费用"
    @State private var window: ArenaDataWindow = .season

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("卡牌统计")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Picker("", selection: $window) {
                    ForEach(ArenaDataWindow.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 238)
                .controlSize(.small)
            }
            ArenaPendingNotice()
            HStack(spacing: 8) {
                TextField("搜索卡牌名称或效果…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Menu {
                    Button("全部职业") { heroClassRaw = "ALL" }
                    Divider()
                    ForEach(HeroClass.allCases, id: \.rawValue) { heroClass in
                        Button(heroClass.displayName) { heroClassRaw = heroClass.rawValue }
                    }
                } label: {
                    compactMenuLabel(classTitle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Menu {
                    ForEach(["全部费用", "0–2", "3–4", "5+"], id: \.self) { value in
                        Button(value) { costFilter = value }
                    }
                } label: {
                    compactMenuLabel(costFilter)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            HStack(spacing: 7) {
                arenaPendingColumnHeader("卡牌", width: nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                arenaPendingColumnHeader("职业", width: 62)
                arenaPendingColumnHeader("费用", width: 36)
                arenaPendingColumnHeader("选择率", width: 64)
                arenaPendingColumnHeader("胜率", width: 64)
                arenaPendingColumnHeader("样本", width: 70)
            }
            .padding(.horizontal, 8)
            VStack(spacing: 6) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
                Text("暂无卡牌统计数据")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                Text("接入环境数据后，这里会按当前筛选显示卡牌选择率与胜率。")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x150B19)))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func compactMenuLabel(_ text: String) -> some View {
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
