import SwiftUI
import AppKit
import EmberstoneCore

/// 主页面「我的卡组」/「炉石卡组」点开的卡组详情。
enum DeckDetailTarget: Identifiable {
    case imported(Deck)
    case collection(CollectionDeck)
    /// 只来自历史战绩的卡组（本机没有卡表）：仍可看总胜率与对阵各职业胜率。
    case history(name: String, key: String?, heroClass: HeroClass)
    /// 竞技场单轮：竞技场套牌牌表（若已记录）+ 本轮对阵全职业胜率 + 本轮详细对局记录。
    case arenaRun(ArenaRun)
    case arenaArchive(ArenaDeckRecord)

    var id: String {
        switch self {
        case .imported(let deck): return "imported-\(deck.id.uuidString)"
        case .collection(let deck): return "collection-\(deck.id)"
        case .history(let name, let key, let cls): return "history-\(key ?? name)-\(cls.rawValue)"
        case .arenaArchive(let record): return "archive-\(record.deckID)"
        case .arenaRun(let run): return "arena-\(run.id)"
        }
    }
}

struct DeckDetailView: View {
    @ObservedObject var model: AppModel
    let target: DeckDetailTarget
    /// 从「记录胜率」打开时固定该卡所展示的天梯；其他入口为 nil，继续跟随「最近对局」的模式筛选。
    let statsLadder: RankedLadder?

    @Environment(\.dismiss) private var dismiss
    /// 点击固定住的卡牌（停留显示，直到点另一张或点别处）
    @State private var selectedCardID: String?
    /// 鼠标当前悬停的卡牌（未点击时移走即消失；已固定时移走回落到固定牌）
    @State private var hoveredCardID: String?
    @State private var copied = false
    @State private var copyReset: DispatchWorkItem?
    @State private var showVariantEditor = false
    @State private var variantSelection: Set<String> = []
    @State private var variantGroupName = ""

    init(model: AppModel, target: DeckDetailTarget, initialSelectedCardID: String? = nil, statsLadder: RankedLadder? = nil) {
        self.model = model
        self.target = target
        self.statsLadder = statsLadder
        self._selectedCardID = State(initialValue: initialSelectedCardID)
    }

    /// 当前要在右侧唯一详情位显示的卡牌：悬停优先（预览），否则显示点击固定的卡牌。
    private var activeCardID: String? { hoveredCardID ?? selectedCardID }

    private func dismissCardPreview() {
        selectedCardID = nil
        hoveredCardID = nil
    }

    /// 竞技场单轮目标（非竞技场为 nil）。
    private var arenaRun: ArenaRun? {
        if case .arenaRun(let run) = target { return run }
        return nil
    }
    private var isArenaDetail: Bool {
        if case .arenaArchive = target { return true }
        return arenaRun != nil
    }

    /// 这一轮是否记录到了竞技场牌表（旧记录可能没有）。
    private var arenaDeckRecord: ArenaDeckRecord? {
        if case .arenaArchive(let record) = target { return model.arenaDecks[record.deckID] ?? record }
        guard let run = arenaRun else { return nil }
        return model.arenaDeckRecord(for: run)
    }
    private var hasArenaCards: Bool {
        guard let record = arenaDeckRecord else { return false }
        return !record.cards.isEmpty
    }
    private var arenaRecords: [MatchRecord] {
        guard let run = arenaRun else { return [] }
        return model.arenaRunMatches(run)
    }

    private var isHistoryOnly: Bool {
        if case .history = target { return true }
        if isArenaDetail { return !hasArenaCards }
        return false
    }

    private var displayDeck: Deck {
        switch target {
        case .imported(let deck): return deck
        case .collection(let deck): return deck.asDeck()
        case .history(let name, _, let heroClass):
            return Deck(name: name, heroClass: heroClass == .neutral ? nil : heroClass, cards: [])
        case .arenaArchive(let record):
            let d = arenaDeckRecord ?? record
            return Deck(name: d.name, heroClass: d.heroClass, cards: d.cards, format: "竞技场", externalID: d.deckID, code: d.code)
        case .arenaRun(let run):
            if let deck = model.arenaRunDeck(run) { return deck }
            return Deck(name: run.deckName, heroClass: run.heroClass == .neutral ? nil : run.heroClass, cards: [], format: "竞技场")
        }
    }

    private var code: String? {
        if isHistoryOnly { return nil }
        if let code = displayDeck.code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return code
        }
        return DecklistExporter.deckstring(for: displayDeck)
    }

    private var stats: DeckWinStats {
        switch target {
        case .imported(let deck): return model.winStats(forDeck: deck, ladderScope: statsLadder)
        case .collection(let deck): return model.winStats(forCollectionDeck: deck, ladderScope: statsLadder)
        case .history(let name, let key, let heroClass):
            return model.winStatsForHistoryDeck(name: name, key: key, heroClass: heroClass, ladderScope: statsLadder)
        case .arenaRun(let run):
            return model.arenaRunStats(run)
        case .arenaArchive(let record): return DeckWinStats(deckName: record.name, wins: 0, losses: 0, ties: 0)
        }
    }

    /// 对阵全职业：已交手的按场次排前，没交手过的职业也列出来（显示 — / 0 : 0）。
    private var allMatchups: [ClassMatchup] {
        var list = stats.matchups
        let played = Set(list.map(\.heroClass))
        for cls in HeroClass.allCases where cls != .neutral && !played.contains(cls) {
            list.append(ClassMatchup(heroClass: cls, wins: 0, losses: 0, ties: 0, recent: []))
        }
        return list
    }

    private var bracketContext: String? {
        if isArenaDetail { return nil }
        return model.historyRankFilter.map { "\($0.title)" }
    }

    // MARK: - D3 卡组版本合并

    private var currentKey: String {
        switch target {
        case .imported(let deck): return model.deckKey(for: deck)
        case .collection(let deck): return model.deckKey(forCollectionDeck: deck)
        case .history(let name, let key, _): return key ?? "history:\(name)"
        case .arenaArchive(let record): return "blizzard:" + record.deckID
        case .arenaRun(let run): return run.deckKey ?? "arena:\(run.id)"
        }
    }

    private var currentName: String { displayDeck.name }

    private var currentGroup: DeckVariantGroup? {
        model.deckVariantGroup(forKey: currentKey)
    }

    private var variantCandidates: [DeckVariantCandidate] {
        model.deckVariantCandidates().filter { $0.key != currentKey }
    }

    private func openVariantEditor() {
        if let group = currentGroup {
            variantSelection = Set(group.keys).subtracting([currentKey])
            variantGroupName = group.name
        } else {
            variantSelection = []
            variantGroupName = "\(currentName)（合并）"
        }
        showVariantEditor = true
    }

    private func applyVariantMerge() {
        let selected = variantCandidates.filter { variantSelection.contains($0.key) }
        guard !selected.isEmpty else { return }
        model.mergeDeckVariants(
            key: currentKey,
            name: currentName,
            otherKeys: selected.map(\.key),
            groupName: variantGroupName
        )
        showVariantEditor = false
    }

    private var sourceTitle: String {
        switch target {
        case .collection: return "炉石收藏"
        case .imported(let deck):
            if deck.historyKey?.hasPrefix("learned:") == true { return "自动学习" }
            return "导入卡组"
        case .history: return "历史战绩"
        case .arenaRun: return "竞技场单轮"
        case .arenaArchive: return "竞技场套牌"
        }
    }

    private var playMode: PlayMode {
        let f = (displayDeck.format ?? "").lowercased()
        if f.contains("标准") || f.contains("standard") { return .standard }
        if f.contains("狂野") || f.contains("wild") { return .wild }
        if f.contains("竞技场") || f.contains("arena") { return .arena }
        if f.contains("经典") || f.contains("classic") { return .classic }
        if f.contains("幻变") || f.contains("twist") { return .twist }
        return .unknown
    }

    private var winTint: Color {
        guard let rate = stats.winRate else { return Palette.textTertiary }
        return rate >= 0.5 ? Palette.green : Palette.gold
    }

    var body: some View {
        ZStack {
            DashboardBackground()
            VStack(spacing: 10) {
                header
                codeBar
                if !isHistoryOnly && !isArenaDetail { variantBar }
                Divider().overlay(Color.white.opacity(0.07))
                if isArenaDetail, let run = arenaRun {
                    if hasArenaCards {
                        HStack(alignment: .top, spacing: 12) {
                            deckList
                            arenaSidePanel(run)
                        }
                        .frame(maxHeight: .infinity)
                    } else {
                        arenaNoDeckPanel(run)
                            .frame(maxHeight: .infinity)
                    }
                } else if isHistoryOnly {
                    historyMatchupsPanel
                        .frame(maxHeight: .infinity)
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        deckList
                        sidebar
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 30)
            .padding(.bottom, 14)
            // 点击卡牌以外的空白 / 标题等区域：取消固定的卡牌详情（悬停预览由移出卡牌自动消失）
            .contentShape(Rectangle())
            .onTapGesture { dismissCardPreview() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onDisappear {
            copyReset?.cancel()
            copyReset = nil
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ClassBadge(heroClass: displayDeck.heroClass ?? .neutral, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(displayDeck.name)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.64)
                        .layoutPriority(1)
                    MiniChip(text: sourceTitle, tint: Palette.accent)
                    if let fmt = displayDeck.format, !fmt.isEmpty {
                        MiniChip(text: fmt, tint: Color(hex: 0xD4B5F0))
                    }
                }
                Text(headerSubtitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                DeckRuneStrip(requirement: displayDeck.runeRequirement())
            }
            Spacer(minLength: 12)
            winRateCard
        }
    }

    private var headerSubtitle: String {
        if let run = arenaRun {
            let hero = displayDeck.heroClass?.displayName ?? run.heroClass.displayName
            let deckPart = hasArenaCards ? "\(displayDeck.totalCards) 张（已记录牌表）" : "未记录牌表"
            let span = "\(formatDateTime(run.startedAt)) ~ \(formatDateTime(run.endedAt))"
            return "\(hero) · 竞技场 · 本轮 \(run.recordText) · \(deckPart) · \(span)"
        }
        return isHistoryOnly
            ? "\(displayDeck.heroClass?.displayName ?? "未知职业") · 历史战绩卡组 · \(bracketContext.map { "段位：\($0)" } ?? "全部段位")"
            : "\(displayDeck.heroClass?.displayName ?? "未知职业") · \(displayDeck.totalCards) 张 · 悬停预览 / 点击固定卡牌详情\(bracketContext.map { " · 段位：\($0)" } ?? "")"
    }

    private var winRateCard: some View {
        VStack(alignment: .trailing, spacing: 1) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(stats.winRateText)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(winTint)
                    Text(isArenaDetail ? "本轮竞技场胜率" : "本副卡组累计胜率\(bracketContext.map { " · \($0)" } ?? "")")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
                FormSparkline(results: stats.recent, width: 86, height: 26)
            }
            Text(recordText)
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x2B142D)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x4F2B52), lineWidth: 1)
        )
    }

    private var recordText: String {
        var parts = ["\(stats.wins) 胜", "\(stats.losses) 负"]
        if stats.ties > 0 { parts.append("\(stats.ties) 平") }
        return parts.joined(separator: " · ")
    }

    // MARK: - Deck variant merge bar

    private var variantBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.accentSoft)
            if let group = currentGroup {
                Text("版本组：\(group.name)")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text("合并 \(group.members.count) 个版本 · \(group.members.map(\.name).joined(separator: " / "))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Button("管理") { openVariantEditor() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                Button("拆分") {
                    if let g = currentGroup { model.splitDeckVariantGroup(g.id) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.gold)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.gold.opacity(0.14)))
            } else {
                Text("卡组版本")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text("未合并 · 同一副牌改了牌、换了卡组 ID 时可以合并统计胜率（不改动历史记录）")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Button("合并其他版本…") { openVariantEditor() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(variantCandidates.isEmpty ? Palette.textTertiary : Palette.accentSoft)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(variantCandidates.isEmpty ? 0.05 : 0.16)))
                    .disabled(variantCandidates.isEmpty)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0x200E22)))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0x442447), lineWidth: 1)
        )
        .popover(isPresented: $showVariantEditor, arrowEdge: .bottom) {
            variantEditor
        }
    }

    private var variantEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("合并卡组版本")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.textPrimary)
            Text("把同一副牌的不同版本（例如改了一张牌、炉石里新建了一套）合并到一组，胜率、对阵职业与段位统计会一起计算。历史记录仍保留原来的卡组身份，拆分后自动恢复独立统计；旧记录没有卡组 ID 时按卡组名兜底。")
                .font(.system(size: 10.5))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text("版本组名")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize()
                TextField("版本组名称", text: $variantGroupName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, 7)
                    .frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1B0B1C)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x4F2A52), lineWidth: 1))
            }
            Text("选择要合并的其它版本")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
            if variantCandidates.isEmpty {
                Text("还没有其它卡组。先导入或让炉石读取到另一套卡组后再来合并。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(variantCandidates) { cand in
                            variantCandidateRow(cand)
                        }
                    }
                }
                .frame(maxHeight: 190)
            }
            HStack(spacing: 8) {
                Text("当前：\(currentName)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let group = currentGroup {
                    Button("拆分版本组") {
                        model.splitDeckVariantGroup(group.id)
                        showVariantEditor = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.gold)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.gold.opacity(0.14)))
                }
                Button("取消") { showVariantEditor = false }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                Button(currentGroup == nil ? "合并" : "保存合并") { applyVariantMerge() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(variantSelection.isEmpty ? Palette.textTertiary : Palette.accentSoft)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(variantSelection.isEmpty ? 0.06 : 0.18)))
                    .disabled(variantSelection.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(Color(hex: 0x271229))
    }

    private func variantCandidateRow(_ cand: DeckVariantCandidate) -> some View {
        let selected = variantSelection.contains(cand.key)
        let otherGroup = model.deckVariantGroup(forKey: cand.key)
        return Button {
            if selected { variantSelection.remove(cand.key) } else { variantSelection.insert(cand.key) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Palette.accentSoft : Palette.textTertiary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(cand.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Text(otherGroup.map { "已在版本组「\($0.name)」· 合并后移入本组" } ?? "\(cand.sourceLabel)卡组")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(cand.key.hasPrefix("blizzard:") ? "炉石 ID" : (cand.key.hasPrefix("learned:") ? "自动学习" : "本机导入"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.horizontal, 5)
                    .frame(height: 15)
                    .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.white.opacity(0.06)))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(selected ? Palette.accent.opacity(0.12) : Color(hex: 0x301732)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(selected ? Palette.accent.opacity(0.5) : Color(hex: 0x47254A), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Copyable deck code

    private var codeBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.accentSoft)
            Text("卡组代码")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize()
            if let code {
                Text(code)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(isArenaDetail ? "这一轮没有记录到套牌牌表（之后的竞技场对局会自动保存 30 张牌表）" : (isHistoryOnly ? "该卡组来自历史战绩，本机没有卡表，无法生成卡组代码" : "有未识别的卡牌，暂时无法生成完整卡组代码"))
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(copied ? "已复制" : "复制代码") {
                copyCode()
            }
            .buttonStyle(.plain)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(code == nil ? Palette.textTertiary : Palette.accentSoft)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
            .disabled(code == nil)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0x200E22)))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0x442447), lineWidth: 1)
        )
    }

    private func copyCode() {
        guard let code else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(code, forType: .string)
        copied = true
        copyReset?.cancel()
        let item = DispatchWorkItem { copied = false }
        copyReset = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: item)
    }

    // MARK: - Deck list (columns)

    private var deckList: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("卡组 (\(displayDeck.totalCards) 张)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Spacer(minLength: 0)
                Text("两列排布 · 悬停预览，点击固定")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
            }
            ScrollView(.vertical, showsIndicators: false) {
                let rows = TrackerRows.deckRows(deck: displayDeck)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                ], alignment: .leading, spacing: 5) {
                    ForEach(rows) { row in
                        // 注意：TrackerRowView 自身带 onTapGesture（用于局内点牌），会把外层 Button 的点击吞掉，
                        // 所以这里不要用 Button 包，而是直接用 onRowTap 处理点击。
                        // 卡牌详情统一只显示在右侧详情位：悬停在此处预览（移走消失），点击固定（点另一张切换、点别处消失）；
                        // 不再弹出局内那种独立悬浮卡牌窗，避免同一张牌出现两个详情。
                        TrackerRowView(
                            row: row,
                            mode: playMode,
                            enableHover: false,
                            onRowTap: {
                                if let id = row.cardID {
                                    selectedCardID = id
                                    hoveredCardID = nil
                                }
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(
                                    rowCardBorder(row),
                                    lineWidth: selectedCardID == row.cardID ? 1.4 : 1
                                )
                                .allowsHitTesting(false)
                        )
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside {
                                if let id = row.cardID { hoveredCardID = id }
                            } else if hoveredCardID == row.cardID {
                                hoveredCardID = nil
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rowCardBorder(_ row: TrackerRowModel) -> Color {
        guard let id = row.cardID else { return Color.clear }
        if selectedCardID == id { return Palette.accent.opacity(0.9) }
        if hoveredCardID == id { return Palette.accent.opacity(0.45) }
        return Color.clear
    }

    // MARK: - Arena run detail（套牌牌表 + 本轮对阵胜率 + 本轮详细对局）

    /// 有牌表时：右侧栏（宽 330）= 卡牌详情（点击左侧卡牌后显示）/ 对阵全职业胜率（紧凑两列）
    /// + 本轮对局记录（可滚动）。
    private func arenaSidePanel(_ run: ArenaRun) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 8) {
                if let cardID = activeCardID, let content = CardTooltipContent.build(cardID: cardID, mode: playMode) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "rectangle.stack.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Palette.accentSoft)
                            Text(CardDB.shared.displayName(for: cardID))
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                            Button {
                                dismissCardPreview()
                            } label: {
                                HStack(spacing: 2) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 7.5, weight: .bold))
                                    Text("返回对阵")
                                }
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Palette.accentSoft)
                                .padding(.horizontal, 6)
                                .frame(height: 20)
                                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.7)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("关闭卡牌详情，返回对阵全职业胜率")
                        }
                        CardTooltipBody(content: content, interactiveRelated: false)
                            .frame(width: 306)
                        if selectedCardID == cardID {
                            Text("已固定显示 · 点另一张切换，点别处或「返回对阵」取消")
                                .font(.system(size: 9))
                                .foregroundStyle(Palette.textTertiary)
                        } else if hoveredCardID == cardID {
                            Text("悬停预览 · 点击卡牌可固定显示")
                                .font(.system(size: 9))
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    // 点详情区域本身不触发「点别处消失」
                    .contentShape(Rectangle())
                    .onTapGesture { }
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("对阵全职业胜率")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                            Text("本轮 \(stats.games) 场 · \(recordText)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Palette.textTertiary)
                            Spacer(minLength: 0)
                        }
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 5),
                            GridItem(.flexible(), spacing: 5),
                        ], alignment: .leading, spacing: 4) {
                            ForEach(allMatchups, id: \.heroClass) { matchup in
                                arenaCompactMatchupRow(matchup)
                            }
                        }
                        HStack(spacing: 4) {
                            Image(systemName: "hand.tap.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(Palette.accentSoft)
                            Text("悬停左侧卡牌即可预览，点击固定显示；点另一张切换，点别处消失")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Palette.textTertiary)
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 2)
                    }
                }
                Divider().overlay(Color.white.opacity(0.07))
                arenaMatchesSection(run)
            }
            .padding(10)
        }
        .frame(width: 330)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x231025)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    /// 紧凑单行对阵格（侧栏两列布局用）。
    private func arenaCompactMatchupRow(_ matchup: ClassMatchup) -> some View {
        HStack(spacing: 4) {
            ClassBadge(heroClass: matchup.heroClass, size: 15)
            Text(matchup.heroClass.displayName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(matchup.games > 0 ? Palette.textPrimary : Palette.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.70)
            Spacer(minLength: 2)
            Text(matchup.games > 0 ? "\(matchup.wins)-\(matchup.losses)" : "—")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.textTertiary)
            Text(matchup.winRateText)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(matchup.decisiveGames > 0 ? Palette.textPrimary : Palette.textTertiary)
                .frame(width: 38, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x301732)))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    /// 没有记录到牌表时：整宽展示「未记录牌表」说明 + 对阵全职业胜率 + 本轮对局记录。
    private func arenaNoDeckPanel(_ run: ArenaRun) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.gold)
                    Text("这一轮没有记录到套牌牌表（从 v1.20 起，竞技场开局 / 选牌完成会自动保存 30 张牌表）；以下为本轮的对阵胜率与对局记录。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.gold.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.gold.opacity(0.25), lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("对阵全职业胜率")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Palette.textPrimary)
                        Text("本轮 \(stats.games) 场 · \(recordText)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                        Spacer(minLength: 0)
                    }
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                    ], alignment: .leading, spacing: 6) {
                        ForEach(allMatchups, id: \.heroClass) { matchup in
                            matchupRow(matchup)
                        }
                    }
                }
                Divider().overlay(Color.white.opacity(0.07))
                arenaMatchesSection(run)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x231025)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    private func arenaMatchesSection(_ run: ArenaRun) -> some View {
        let records = arenaRecords
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("对局记录")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text("本轮 \(records.count) 场 · \(run.recordText)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
                Spacer(minLength: 0)
            }
            if records.isEmpty {
                Text("这一轮还没有可显示的对局记录。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 4) {
                    ForEach(records) { record in
                        arenaMatchRow(record)
                    }
                }
            }
        }
    }

    private func arenaMatchRow(_ record: MatchRecord) -> some View {
        let start = record.startedAt ?? record.date
        let tint: Color = record.result == .win ? Palette.green : (record.result == .loss ? Palette.gold : Palette.textTertiary)
        let durationText: String? = {
            guard let s = record.startedAt, let e = record.endedAt else { return nil }
            let sec = Int(e.timeIntervalSince(s).rounded())
            guard sec >= 60 else { return nil }
            return "\(sec / 60)分\(String(format: "%02d", sec % 60))秒"
        }()
        let turnOrder: String? = record.localIsFirst.map { $0 ? "先手" : "后手" }
        let detailParts: [String] = [
            formatDateTime(start),
            "\(record.roundCount) 回合",
            turnOrder,
            durationText,
        ].compactMap { $0 }
        let replay = model.replays.first { $0.id == record.gameID }
        return HStack(alignment: .top, spacing: 7) {
            Text(record.resultText)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
                .frame(width: 22, height: 20)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(tint.opacity(0.14)))
            ClassBadge(heroClass: record.opponentClass, size: 20)
            VStack(alignment: .leading, spacing: 1.5) {
                Text("对阵 \(record.opponentClass.displayName)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text(detailParts.joined(separator: " · "))
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let opponent = record.opponentIDText {
                    Text("对手：\(opponent)")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 2)
            if let replay {
                Button {
                    ReplayDetailWindowManager.shared.show(replay: replay)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "play.circle.fill")
                        Text("回放")
                    }
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .help("打开这一局的逐回合回放（仅含可见信息，本机存储）")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x301732)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    // MARK: - History-only: all-class matchups

    private var historyMatchupsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("对阵全职业胜率")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Text("\(displayDeck.heroClass?.displayName ?? "未知职业") · \(stats.games) 场 · \(recordText)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textTertiary)
                Spacer(minLength: 0)
                Text("当前筛选：\(model.historyModeFilter.title)\(bracketContext.map { " · \($0)" } ?? "")")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.accentSoft)
            }
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                ], alignment: .leading, spacing: 6) {
                    ForEach(allMatchups, id: \.heroClass) { matchup in
                        matchupRow(matchup)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x231025)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    // MARK: - Right sidebar: card detail or matchup summary

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let cardID = activeCardID, let content = CardTooltipContent.build(cardID: cardID, mode: playMode) {
                HStack(spacing: 6) {
                    Text(CardDB.shared.displayName(for: cardID))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Button("关闭") { dismissCardPreview() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
                Text(selectedCardID == cardID ? "已固定 · 点另一张切换，点别处消失" : "悬停预览 · 点击固定")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textTertiary)
                CardTooltipBody(content: content, interactiveRelated: false)
                    .frame(width: 276)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                Text("对阵职业")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(allMatchups, id: \.heroClass) { matchup in
                            matchupRow(matchup)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Palette.accentSoft)
                    Text("悬停左侧卡牌即可预览，点击固定显示；点另一张切换，点别处消失")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .frame(width: 300, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x231025)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }

    private func matchupRow(_ matchup: ClassMatchup) -> some View {
        HStack(spacing: 6) {
            ClassBadge(heroClass: matchup.heroClass, size: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(matchup.heroClass.displayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text("\(matchup.wins) 胜 \(matchup.losses) 负\(matchup.ties > 0 ? " \(matchup.ties) 平" : "")")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer(minLength: 2)
            FormSparkline(results: matchup.recent, width: 42, height: 14)
            Text(matchup.winRateText)
                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x301732)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
        )
    }
}
