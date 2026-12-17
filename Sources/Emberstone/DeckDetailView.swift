import SwiftUI
import AppKit
import EmberstoneCore

/// 主页面「我的卡组」/「炉石卡组」点开的卡组详情。
enum DeckDetailTarget: Identifiable {
    case imported(Deck)
    case collection(CollectionDeck)

    var id: String {
        switch self {
        case .imported(let deck): return "imported-\(deck.id.uuidString)"
        case .collection(let deck): return "collection-\(deck.id)"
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

    init(model: AppModel, target: DeckDetailTarget, initialSelectedCardID: String? = nil) {
        self.model = model
        self.target = target
        self._selectedCardID = State(initialValue: initialSelectedCardID)
    }

    private var displayDeck: Deck {
        switch target {
        case .imported(let deck): return deck
        case .collection(let deck): return deck.asDeck()
        }
    }

    private var code: String? {
        if let code = displayDeck.code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return code
        }
        return DecklistExporter.deckstring(for: displayDeck)
    }

    private var stats: DeckWinStats {
        switch target {
        case .imported(let deck): return model.winStats(forDeck: deck)
        case .collection(let deck): return model.winStats(forCollectionDeck: deck)
        }
    }

    private var sourceTitle: String {
        switch target {
        case .collection: return "炉石收藏"
        case .imported(let deck):
            if deck.historyKey?.hasPrefix("learned:") == true { return "自动学习" }
            return "导入卡组"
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
                Divider().overlay(Color.white.opacity(0.07))
                HStack(alignment: .top, spacing: 12) {
                    deckList
                    sidebar
                }
                .frame(maxHeight: .infinity)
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
                Text("\(displayDeck.heroClass?.displayName ?? "未知职业") · \(displayDeck.totalCards) 张 · 点击卡牌查看详情")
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
                    Text("本副卡组累计胜率")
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
                Text("有未识别的卡牌，暂时无法生成完整卡组代码")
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
                if stats.matchups.isEmpty {
                    Text("还没有对阵记录。完成对局后这里会按对手职业统计。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(stats.matchups, id: \.heroClass) { matchup in
                                matchupRow(matchup)
                            }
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
