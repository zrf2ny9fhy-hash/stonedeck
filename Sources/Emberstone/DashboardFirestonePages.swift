import SwiftUI
import EmberstoneCore

// MARK: - Firestone-style app navigation

enum DashboardSection: String, CaseIterable, Identifiable {
    case constructed, arena, battlegrounds, collection, history, replays, achievements, profile, tools
    var id: String { rawValue }

    var title: String {
        switch self {
        case .constructed: return "构筑模式"
        case .arena: return "竞技场"
        case .battlegrounds: return "酒馆战棋"
        case .collection: return "收藏"
        case .history: return "对局记录"
        case .replays: return "回放"
        case .achievements: return "成就"
        case .profile: return "个人档案"
        case .tools: return "工具"
        }
    }

    var symbol: String {
        switch self {
        case .constructed: return "suit.spade.fill"
        case .arena: return "trophy.fill"
        case .battlegrounds: return "crown.fill"
        case .collection: return "square.grid.2x2.fill"
        case .history: return "clock.arrow.circlepath"
        case .replays: return "play.rectangle.fill"
        case .achievements: return "medal.fill"
        case .profile: return "person.crop.circle.fill"
        case .tools: return "gearshape.fill"
        }
    }
}

enum ConstructedTab: String, CaseIterable, Identifiable {
    case myDecks, metaDecks, metaArchetypes, stats, ranking, deckbuilder
    var id: String { rawValue }

    var title: String {
        switch self {
        case .myDecks: return "我的套牌"
        case .metaDecks: return "环境卡组"
        case .metaArchetypes: return "环境原型"
        case .stats: return "统计"
        case .ranking: return "排名"
        case .deckbuilder: return "组牌"
        }
    }

    var symbol: String {
        switch self {
        case .myDecks: return "rectangle.stack.fill"
        case .metaDecks: return "list.bullet.rectangle"
        case .metaArchetypes: return "square.stack.3d.up.fill"
        case .stats: return "chart.bar.fill"
        case .ranking: return "chart.line.uptrend.xyaxis"
        case .deckbuilder: return "hammer.fill"
        }
    }
}

enum ArenaTab: String, CaseIterable, Identifiable {
    case runs, archive, stats, classTier, cardStats, highWins
    var id: String { rawValue }

    var title: String {
        switch self {
        case .runs: return "我的轮次"
        case .archive: return "竞技场套牌"
        case .stats: return "我的统计"
        case .classTier: return "职业强度"
        case .cardStats: return "卡牌统计"
        case .highWins: return "高胜套牌"
        }
    }

    var symbol: String {
        switch self {
        case .runs: return "list.number"
        case .archive: return "rectangle.stack"
        case .stats: return "chart.bar.xaxis"
        case .classTier: return "shield.lefthalf.filled"
        case .cardStats: return "square.grid.2x2.fill"
        case .highWins: return "star.fill"
        }
    }
}

enum ArenaRunPeriod: String, CaseIterable, Identifiable {
    case all = "全部时间"
    case week = "最近 7 天"
    case month = "最近 30 天"
    var id: String { rawValue }

    func matches(_ date: Date, now: Date = Date()) -> Bool {
        switch self {
        case .all: return true
        case .week: return date >= now.addingTimeInterval(-7 * 86_400)
        case .month: return date >= now.addingTimeInterval(-30 * 86_400)
        }
    }
}

enum ArenaRunSort: String, CaseIterable, Identifiable {
    case newest = "最新优先"
    case highestWins = "最高胜场"
    var id: String { rawValue }
}

struct DashboardTabOption: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
}

/// Firestone app 顶部的页签条：文字 + 小图标，选中时金色下划线。
struct DashboardTabStrip: View {
    let options: [DashboardTabOption]
    let selectedID: String
    let onSelect: (String) -> Void
    @State private var hoveredID: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(options) { option in
                    let active = option.id == selectedID
                    Button {
                        onSelect(option.id)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: option.symbol)
                                .font(.system(size: 10, weight: .semibold))
                            Text(option.title)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(active ? Palette.gold : Palette.textSecondary)
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(active ? Palette.gold.opacity(0.10)
                                      : (option.id == hoveredID ? Palette.gold.opacity(0.065) : Color.clear))
                        )
                        .overlay(alignment: .bottom) {
                            if active {
                                Rectangle()
                                    .fill(Palette.gold)
                                    .frame(height: 1.5)
                                    .padding(.horizontal, 9)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hoveredID = option.id }
                        else if hoveredID == option.id { hoveredID = nil }
                    }
                }
            }
        }
    }
}

/// Firestone app window 的左侧窄图标栏：一级模块在这里切换，当前项金色。
struct DashboardSideRail: View {
    let selectedID: String
    let onSelect: (String) -> Void
    @State private var hoveredID: String?

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(DashboardSection.allCases.enumerated()), id: \.offset) { index, section in
                let active = section.rawValue == selectedID
                Button {
                    onSelect(section.rawValue)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: section.symbol)
                            .font(.system(size: 16, weight: .semibold))
                        Text(section.title)
                            .font(.system(size: 8.5, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(active ? Palette.gold : Palette.textSecondary)
                    .frame(width: 55, height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(active ? Palette.gold.opacity(0.11)
                                  : (section.rawValue == hoveredID ? Palette.gold.opacity(0.055) : Color.clear))
                    )
                    .overlay(alignment: .leading) {
                        if active {
                            Rectangle()
                                .fill(Palette.gold)
                                .frame(width: 2.5, height: 28)
                                .clipShape(Capsule())
                                .offset(x: -5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                .onHover { inside in
                    if inside { hoveredID = section.rawValue }
                    else if hoveredID == section.rawValue { hoveredID = nil }
                }
                .help("\(section.title)（⌘\(index + 1)）")
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.horizontal, 5)
        .frame(width: 66)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Meta decks / archetypes

private extension OpponentArchetype {
    var firestoneFormatTitle: String { format == "wild" ? "狂野" : "标准" }

    var firestoneDeck: Deck {
        Deck(
            name: name,
            heroClass: heroClass,
            cards: cards.map { DeckCardEntry(cardID: $0.key, count: $0.value) }
                .sorted { $0.cardID < $1.cardID },
            format: firestoneFormatTitle
        )
    }
}

/// 参考 Firestone「Meta Decks」：格式、职业和搜索筛选 + 卡组卡片网格；点击卡片打开现有卡组详情。
struct MetaDecksPage: View {
    let openDeckDetail: (DeckDetailTarget) -> Void
    @State private var format = "standard"
    @State private var heroClassRaw = "ALL"
    @State private var query = ""

    private var list: [OpponentArchetype] {
        OpponentArchetypeStore.shared.filter { archetype in
            guard archetype.format == format else { return false }
            guard heroClassRaw == "ALL" || archetype.heroClass.rawValue == heroClassRaw else { return false }
            return query.isEmpty || archetype.name.localizedCaseInsensitiveContains(query)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("环境卡组")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer(minLength: 4)
                Picker("", selection: $format) {
                    Text("标准").tag("standard")
                    Text("狂野").tag("wild")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)
                .controlSize(.small)
            }
            HStack(spacing: 8) {
                TextField("搜索卡组…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(hex: 0x150B19))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Palette.cardStroke, lineWidth: 1)
                    )
                Menu {
                    Button("全部职业") { heroClassRaw = "ALL" }
                    Divider()
                    ForEach(HeroClass.allCases, id: \.rawValue) { heroClass in
                        Button(heroClass.displayName) { heroClassRaw = heroClass.rawValue }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(classTitle)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            HStack {
                Text("\(list.count) 套 · 来自环境快照")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textTertiary)
                Spacer()
            }
            if list.isEmpty {
                Text("没有符合筛选条件的卡组。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 20)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 248), spacing: 9)], spacing: 9) {
                    ForEach(list) { archetype in
                        Button {
                            openDeckDetail(.imported(archetype.firestoneDeck))
                        } label: {
                            HStack(spacing: 9) {
                                ClassBadge(heroClass: archetype.heroClass, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(archetype.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.textPrimary)
                                        .lineLimit(1)
                                    Text("\(archetype.firestoneFormatTitle) · \(archetype.heroClass.displayName) · \(archetype.totalCards) 张")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                Spacer(minLength: 2)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(Palette.textTertiary)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(hex: 0x1A0F1E))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Palette.cardStroke, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

/// 参考 Firestone「Meta Archetypes」：按职业聚合的原型列表；点击原型同样打开卡组详情。
struct MetaArchetypesPage: View {
    let openDeckDetail: (DeckDetailTarget) -> Void
    @State private var format = "standard"

    private var grouped: [(HeroClass, [OpponentArchetype])] {
        let list = OpponentArchetypeStore.shared.filter { $0.format == format }
        return HeroClass.allCases.compactMap { heroClass in
            let members = list.filter { $0.heroClass == heroClass }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return members.isEmpty ? nil : (heroClass, members)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("环境原型")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Picker("", selection: $format) {
                    Text("标准").tag("standard")
                    Text("狂野").tag("wild")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)
                .controlSize(.small)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 10)], spacing: 10) {
                ForEach(grouped, id: \.0.rawValue) { heroClass, members in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            ClassBadge(heroClass: heroClass, size: 22)
                            Text(heroClass.displayName)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                            Spacer()
                            Text("\(members.count) 套")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        ForEach(members) { archetype in
                            Button {
                                openDeckDetail(.imported(archetype.firestoneDeck))
                            } label: {
                                HStack {
                                    Text(archetype.name)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Palette.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(archetype.totalCards) 张")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Palette.textTertiary)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 7.5, weight: .bold))
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x1A0F1E)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.card))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }
}

// MARK: - Arena summary

struct ArenaStatsOverviewCard: View {
    @ObservedObject var model: AppModel
    @State private var period: ArenaRunPeriod = .all
    @State private var heroClassRaw = "ALL"

    private var allRuns: [ArenaRun] { ArenaRunBuilder.build(from: model.history) }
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
    private var wins: Int { runs.reduce(0) { $0 + $1.wins } }
    private var losses: Int { runs.reduce(0) { $0 + $1.losses } }

    var body: some View {
        CardShell("我的统计", icon: "chart.bar.xaxis") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(ArenaRunPeriod.allCases) { value in
                            Button(value.rawValue) { period = value }
                        }
                    } label: {
                        filterLabel(period.rawValue)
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
                        filterLabel(classTitle)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    Spacer()
                }
                if runs.isEmpty {
                    Text(allRuns.isEmpty ? "还没有竞技场轮次；完成一轮后会在这里显示统计。" : "没有符合筛选条件的轮次。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 12)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        stat("轮次", "\(runs.count)")
                        stat("胜场", "\(wins)")
                        stat("负场", "\(losses)")
                        stat("平均胜场", String(format: "%.1f", Double(wins) / Double(runs.count)))
                        stat("最高胜场", "\(runs.map(\.wins).max() ?? 0)")
                        stat("胜率", String(format: "%.1f%%", wins + losses > 0 ? Double(wins) * 100 / Double(wins + losses) : 0))
                        if let rating = model.arenaRating { stat("竞技场等级", "\(rating)") }
                    }
                    winDistribution
                }
            }
        }
    }

    private var winDistribution: some View {
        let buckets: [(String, Int)] = [
            ("0–2", runs.filter { $0.wins <= 2 }.count),
            ("3–5", runs.filter { (3...5).contains($0.wins) }.count),
            ("6–8", runs.filter { (6...8).contains($0.wins) }.count),
            ("9–11", runs.filter { (9...11).contains($0.wins) }.count),
            ("12", runs.filter { $0.wins >= 12 }.count),
        ]
        let peak = max(1, buckets.map(\.1).max() ?? 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text("胜场分布")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
            HStack(alignment: .bottom, spacing: 7) {
                ForEach(Array(buckets.enumerated()), id: \.offset) { _, bucket in
                    VStack(spacing: 2) {
                        Text("\(bucket.1)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Palette.textTertiary)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(bucket.1 > 0 ? Palette.gold.opacity(0.8) : Palette.cardStroke)
                            .frame(height: max(3, CGFloat(bucket.1) * 22 / CGFloat(peak)))
                        Text(bucket.0)
                            .font(.system(size: 8.5))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 72, alignment: .bottom)
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x1A0F1E)))
        }
    }

    private func filterLabel(_ text: String) -> some View {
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

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1A0F1E)))
    }
}

// MARK: - Placeholder

struct DashboardPlaceholderCard: View {
    let title: String
    let symbol: String
    let detail: String

    var body: some View {
        CardShell(title, icon: symbol) {
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(Palette.textSecondary)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
