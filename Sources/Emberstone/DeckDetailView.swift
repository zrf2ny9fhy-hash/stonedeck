import SwiftUI
import AppKit
import EmberstoneCore

/// 主页面「我的卡组」/「炉石卡组」点开的卡组详情。
enum DeckDetailTarget: Identifiable {
    case imported(Deck)
    case collection(CollectionDeck)
    /// 只来自历史战绩的卡组（本机没有卡表）：仍可看总胜率与对阵各职业胜率。
    case history(name: String, key: String?, heroClass: HeroClass)

    var id: String {
        switch self {
        case .imported(let deck): return "imported-\(deck.id.uuidString)"
        case .collection(let deck): return "collection-\(deck.id)"
        case .history(let name, let key, let cls): return "history-\(key ?? name)-\(cls.rawValue)"
        }
    }
}

struct DeckDetailView: View {
    @ObservedObject var model: AppModel
    let target: DeckDetailTarget

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCardID: String?
    @State private var copied = false
    @State private var copyReset: DispatchWorkItem?
    @State private var showVariantEditor = false
    @State private var variantSelection: Set<String> = []
    @State private var variantGroupName = ""

    init(model: AppModel, target: DeckDetailTarget, initialSelectedCardID: String? = nil) {
        self.model = model
        self.target = target
        self._selectedCardID = State(initialValue: initialSelectedCardID)
    }

    private var isHistoryOnly: Bool {
        if case .history = target { return true }
        return false
    }

    private var displayDeck: Deck {
        switch target {
        case .imported(let deck): return deck
        case .collection(let deck): return deck.asDeck()
        case .history(let name, _, let heroClass):
            return Deck(name: name, heroClass: heroClass == .neutral ? nil : heroClass, cards: [])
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
        case .imported(let deck): return model.winStats(forDeck: deck)
        case .collection(let deck): return model.winStats(forCollectionDeck: deck)
        case .history(let name, let key, let heroClass):
            return model.winStatsForHistoryDeck(name: name, key: key, heroClass: heroClass)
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
        model.historyRankFilter.map { "\($0.title)" }
    }

    // MARK: - D3 卡组版本合并

    private var currentKey: String {
        switch target {
        case .imported(let deck): return model.deckKey(for: deck)
        case .collection(let deck): return model.deckKey(forCollectionDeck: deck)
        case .history(let name, let key, _): return key ?? "history:\(name)"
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
        }
    }

    private var playMode: PlayMode {
        let f = (displayDeck.format ?? "").lowercased()
        if f.contains("标准") || f.contains("standard") { return .standard }
        if f.contains("狂野") || f.contains("wild") { return .wild }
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
                topBar
                header
                codeBar
                if !isHistoryOnly { variantBar }
                Divider().overlay(Color.white.opacity(0.07))
                if isHistoryOnly {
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
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .frame(width: 960, height: 700)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onDisappear {
            copyReset?.cancel()
            copyReset = nil
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.stack.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
            Text("卡组详情")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .heavy))
                    Text("关闭")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x1B2538)))
            }
            .buttonStyle(.plain)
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
                        MiniChip(text: fmt, tint: Color(hex: 0x62B8FF))
                    }
                }
                Text(isHistoryOnly
                     ? "\(displayDeck.heroClass?.displayName ?? "未知职业") · 历史战绩卡组 · \(bracketContext.map { "段位：\($0)" } ?? "全部段位")"
                     : "\(displayDeck.heroClass?.displayName ?? "未知职业") · \(displayDeck.totalCards) 张 · 点击卡牌查看详情\(bracketContext.map { " · 段位：\($0)" } ?? "")")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                DeckRuneStrip(requirement: displayDeck.runeRequirement())
            }
            Spacer(minLength: 12)
            winRateCard
        }
    }

    private var winRateCard: some View {
        VStack(alignment: .trailing, spacing: 1) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(stats.winRateText)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(winTint)
                    Text("本副卡组累计胜率\(bracketContext.map { " · \($0)" } ?? "")")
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
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x141D2D)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x2B3A52), lineWidth: 1)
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
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0x0E1522)))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0x243047), lineWidth: 1)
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
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x0B111C)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x2A3A52), lineWidth: 1))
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
        .background(Color(hex: 0x121A29))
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
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(selected ? Palette.accent.opacity(0.12) : Color(hex: 0x172132)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(selected ? Palette.accent.opacity(0.5) : Color(hex: 0x25334A), lineWidth: 1))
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
                Text(isHistoryOnly ? "该卡组来自历史战绩，本机没有卡表，无法生成卡组代码" : "有未识别的卡牌，暂时无法生成完整卡组代码")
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
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0x0E1522)))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0x243047), lineWidth: 1)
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
                Text("两列排布 · 点击卡牌查看详情")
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
                        Button {
                            if let id = row.cardID { selectedCardID = id }
                        } label: {
                            TrackerRowView(row: row, mode: playMode, enableHover: false)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(
                                            selectedCardID == row.cardID ? Palette.accent.opacity(0.85) : Color.clear,
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Rectangle())
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x101825)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x25334A), lineWidth: 1)
        )
    }

    // MARK: - Right sidebar: card detail or matchup summary

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let selectedCardID, let content = CardTooltipContent.build(cardID: selectedCardID, mode: playMode) {
                HStack(spacing: 6) {
                    Text(CardDB.shared.displayName(for: selectedCardID))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Button("关闭") { self.selectedCardID = nil }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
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
                    Text("点击左侧任意卡牌，查看卡图与完整卡牌详情")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .frame(width: 300, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x101825)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color(hex: 0x25334A), lineWidth: 1)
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
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x172132)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color(hex: 0x25334A), lineWidth: 1)
        )
    }
}
