import SwiftUI
import StoneDeckCore

enum BattlegroundsTab: String, CaseIterable, Identifiable {
    case overview, pool, heroes, quests, rewards, stats, rating, perfect, simulator
    var id: String { rawValue }

    var title: String {
        switch self {
        case .pool: return "卡池"
        case .overview: return "总览"
        case .heroes: return "英雄"
        case .quests: return "任务"
        case .rewards: return "奖励"
        case .stats: return "我的统计"
        case .rating: return "评分"
        case .perfect: return "完美对局"
        case .simulator: return "模拟器"
        }
    }

    var symbol: String {
        switch self {
        case .pool: return "square.stack.3d.up"
        case .overview: return "square.grid.2x2.fill"
        case .heroes: return "person.3.fill"
        case .quests: return "list.bullet.clipboard.fill"
        case .rewards: return "gift.fill"
        case .stats: return "chart.bar.fill"
        case .rating: return "chart.line.uptrend.xyaxis"
        case .perfect: return "rosette"
        case .simulator: return "slider.horizontal.3"
        }
    }
}

/// 酒馆战棋模块的 Firestone 式容器：总览保留现有实时分数；其它页面先完成布局、
/// 筛选和表头，环境数据/对手名单接口接入后再填值，不造假数据。
struct BattlegroundsPage: View {
    @ObservedObject var model: AppModel
    @State private var tab: BattlegroundsTab
    @State private var visited: Set<BattlegroundsTab>

    init(model: AppModel, initialTab: BattlegroundsTab = .overview) {
        _model = ObservedObject(wrappedValue: model)
        _tab = State(initialValue: initialTab)
        _visited = State(initialValue: [initialTab])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardTabStrip(
                options: BattlegroundsTab.allCases.map {
                    DashboardTabOption(id: $0.rawValue, title: $0.title, symbol: $0.symbol)
                },
                selectedID: tab.rawValue,
                onSelect: { raw in
                    guard let value = BattlegroundsTab(rawValue: raw) else { return }
                    tab = value
                    visited.insert(value)
                }
            )
            ZStack(alignment: .topLeading) {
                ForEach(BattlegroundsTab.allCases.filter { visited.contains($0) }) { value in
                    let active = value == tab
                    page(value)
                        .frame(height: active ? nil : 0, alignment: .topLeading)
                        .clipped()
                        .opacity(active ? 1 : 0)
                        .allowsHitTesting(active)
                        .accessibilityHidden(!active)
                        .zIndex(active ? 1 : 0)
                }
            }
        }
    }

    @ViewBuilder
    private func page(_ value: BattlegroundsTab) -> some View {
        switch value {
        case .pool:
            VStack(spacing: 8) {
                HStack {
                    Toggle("战棋开局自动显示卡池", isOn: $model.autoShowPool)
                    Toggle("悬停排行榜头像显示上次交手阵容", isOn: $model.showBGHoverTooltip)
                    Spacer()
                    Button(model.poolPanelOpen ? "收起悬浮卡池" : "打开悬浮卡池") { model.poolPanelOpen.toggle() }
                }
                HStack(spacing: 8) {
                    Toggle("手动拔线（仅就绪判定）", isOn: $model.manualDisconnectEnabled)
                    if model.manualDisconnectEnabled {
                        Text("可能重连失败或错过招募回合；实际断网尚未启用")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    Spacer()
                }
                BattlegroundsPoolView(revision: model.cardDBInfo.updatedAt)
                    .frame(height: 500)
            }
        case .overview:
            VStack(alignment: .leading, spacing: 10) {
                BGSessionReviewCard(model: model)
                BGLiveMatchCard(model: model)
                BattlegroundsScoreCard(model: model)
                    .frame(maxWidth: 440)
                BGPendingNotice(
                    title: "酒馆战棋环境数据尚未接入",
                    detail: "可先使用实时分数总览；英雄 / 任务 / 奖励 / 评分页前端已就绪，待数据接口接入。"
                )
            }
        case .heroes:
            BGPendingTable(
                title: "英雄排行", symbol: "person.3.fill",
                filters: ["全部种族", "全部等级"],
                columns: ["英雄", "平均排名", "选择率", "对局数"],
                message: "英雄排行需要酒馆战棋环境数据。"
            )
        case .quests:
            BGPendingTable(
                title: "任务排行", symbol: "list.bullet.clipboard.fill",
                filters: ["全部任务类型", "全部奖励"],
                columns: ["任务", "平均排名", "完成回合", "对局数"],
                message: "任务排行需要酒馆战棋环境数据。"
            )
        case .rewards:
            BGPendingTable(
                title: "奖励排行", symbol: "gift.fill",
                filters: ["全部等级", "全部奖励类型"],
                columns: ["奖励", "平均排名", "选择率", "对局数"],
                message: "奖励排行需要酒馆战棋环境数据。"
            )
        case .stats:
            BGLocalStatsPage(model: model)
        case .rating:
            BGRatingPage(model: model)
        case .perfect:
            BGPendingTable(
                title: "完美对局", symbol: "rosette",
                filters: ["全部英雄", "全部回合"],
                columns: ["回合", "英雄", "用时", "操作"],
                message: "酒馆战棋历史回放数据尚未接入。"
            )
        case .simulator:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("阵容模拟器")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.gold)
                    Spacer()
                    Button("开始模拟") { }
                        .buttonStyle(SecondaryButtonStyle(height: 26))
                        .disabled(true)
                }
                BGPendingNotice(
                    title: "模拟器数据尚未接入",
                    detail: "卡池、随从池和战斗模拟接口就绪后，这里会显示可搜索的随从并开始模拟。"
                )
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
        }
    }
}

private struct BGPendingNotice: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "hourglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text(detail)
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

/// 英雄 / 任务 / 奖励等战棋列表页共用的前端结构：时间筛选 + 两个下拉 + 表头 + 空态。
private struct BGPendingTable: View {
    let title: String
    let symbol: String
    let filters: [String]
    let columns: [String]
    let message: String

    @State private var period: ArenaRunPeriod = .month
    @State private var firstFilter: String
    @State private var secondFilter: String
    @State private var query = ""

    init(title: String, symbol: String, filters: [String], columns: [String], message: String) {
        self.title = title
        self.symbol = symbol
        self.filters = filters
        self.columns = columns
        self.message = message
        _firstFilter = State(initialValue: filters.first ?? "全部")
        _secondFilter = State(initialValue: filters.dropFirst().first ?? "全部")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Picker("", selection: $period) {
                    ForEach(ArenaRunPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 238)
                .controlSize(.small)
            }
            BGPendingNotice(title: "酒馆战棋环境数据尚未接入", detail: "筛选、表头和空态已就绪；数据源补齐后自动填入真实数值。")
            HStack(spacing: 8) {
                TextField("搜索…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                BGMenuLabel(text: firstFilter, options: [filters.first ?? "全部"] + ["全部", "其他"], selection: $firstFilter)
                BGMenuLabel(text: secondFilter, options: [filters.dropFirst().first ?? "全部"] + ["全部", "其他"], selection: $secondFilter)
            }
            HStack(spacing: 7) {
                ForEach(columns.indices, id: \.self) { i in
                    Text(columns[i])
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                        .frame(maxWidth: i == 0 ? .infinity : 86, alignment: i == 0 ? .leading : .trailing)
                }
            }
            .padding(.horizontal, 8)
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
                Text(message)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                Text("数据接口接入后，这里会显示酒馆战棋的真实排名、选择率与样本数。")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x150B19)))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

private struct BGMenuLabel: View {
    let text: String
    let options: [String]
    @Binding var selection: String

    var body: some View {
        Menu {
            ForEach(Array(Set(options)).sorted(), id: \.self) { option in
                Button(option) { selection = option }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selection)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

private struct BGLocalStatsPage: View {
    @ObservedObject var model: AppModel

    private var records: [MatchRecord] {
        model.history.filter { $0.playMode == .battlegrounds }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("酒馆战棋 · 我的统计")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.gold)
            if records.isEmpty {
                BGPendingNotice(
                    title: "尚未记录酒馆战棋历史",
                    detail: "本机历史里还没有酒馆战棋对局；当前可先查看实时分数。"
                )
            } else {
                let wins = records.filter { $0.result == .win }.count
                let losses = records.filter { $0.result == .loss }.count
                HStack(spacing: 8) {
                    BGSmallStat(title: "总场次", value: "\(records.count)")
                    BGSmallStat(title: "胜场", value: "\(wins)")
                    BGSmallStat(title: "负场", value: "\(losses)")
                    BGSmallStat(title: "胜率", value: wins + losses > 0 ? String(format: "%.1f%%", Double(wins) * 100 / Double(wins + losses)) : "—")
                }
            }
            BattlegroundsScoreCard(model: model)
                .frame(maxWidth: 440)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

private struct BGSmallStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.textPrimary)
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x1A0F1E)))
    }
}

private struct BGRatingPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("酒馆战棋评分")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text(model.battlegroundsRating.map { "当前 \($0)" } ?? "当前评分 —")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.gold)
            }
            BGPendingNotice(
                title: "评分历史曲线尚未接入",
                detail: "当前仅能显示从游戏页面识别到的实时评分；历史评分曲线待对局数据接入。"
            )
            BattlegroundsScoreCard(model: model)
                .frame(maxWidth: 440)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}
