import SwiftUI
import AppKit
import EmberstoneCore

private enum BuilderCostFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case low = "0–2"
    case mid = "3–4"
    case high = "5+"
    var id: String { rawValue }

    func matches(_ cost: Int) -> Bool {
        switch self {
        case .all: return true
        case .low: return cost <= 2
        case .mid: return cost == 3 || cost == 4
        case .high: return cost >= 5
        }
    }
}

/// Firestone「Deckbuilder」的本机版本：左侧卡池 + 右侧牌组（30 张目标），
/// 支持卡牌搜索、费用筛选、职业/格式切换、加减牌、费用曲线、保存/更新、复制代码。
struct DeckBuilderPage: View {
    @ObservedObject var model: AppModel
    @State private var heroClass: HeroClass = .mage
    @State private var format = "标准"
    @State private var query = ""
    @State private var costFilter: BuilderCostFilter = .all
    @State private var deckName = "新卡组"
    @State private var deckCounts: [String: Int] = [:]
    @State private var savedDeckID: UUID?
    @State private var feedback: ImportFeedback?
    @State private var copied = false
    @State private var detailCardID: String?
    @State private var cardPool: [CardInfo] = []
    @State private var cardPoolLoading = true
    @State private var dropTargeted = false

    private var standardOnly: Bool { format == "标准" }
    private var wildOnly: Bool { format == "狂野" }
    private var totalCards: Int { deckCounts.values.reduce(0, +) }

    private var poolKey: String {
        "\(heroClass.rawValue)|\(format)|\(costFilter.rawValue)|\(query)"
    }

    /// 卡池过滤放在后台线程并只在筛选条件变化时执行；AppModel 高频发布数据时不会反复扫描 38k 张卡。
    private func loadCardPool() async {
        let key = poolKey
        let hero = heroClass
        let standard = standardOnly
        let wild = wildOnly
        let query = query
        let filter = costFilter
        cardPoolLoading = true
        if !query.isEmpty { try? await Task.sleep(nanoseconds: 80_000_000) }
        guard !Task.isCancelled else { return }
        let result = await Task.detached(priority: .userInitiated) {
            CardDB.shared.collectibleCards(
                heroClass: hero, standardOnly: standard, wildOnly: wild, query: query
            ).filter { filter.matches($0.cost ?? 0) }
        }.value
        guard !Task.isCancelled, key == poolKey else { return }
        cardPool = result
        cardPoolLoading = false
    }

    private struct SelectedCard: Identifiable {
        let card: CardInfo
        let count: Int
        var id: String { card.id }
    }

    private var selectedCards: [SelectedCard] {
        deckCounts.compactMap { id, count -> SelectedCard? in
            guard count > 0, let card = CardDB.shared.card(id: id) else { return nil }
            return SelectedCard(card: card, count: count)
        }.sorted {
            let ac = $0.card.cost ?? 99
            let bc = $1.card.cost ?? 99
            if ac != bc { return ac < bc }
            return $0.card.name.localizedStandardCompare($1.card.name) == .orderedAscending
        }
    }

    private func maxCopies(_ card: CardInfo) -> Int {
        card.rarity == "LEGENDARY" ? 1 : 2
    }

    private func typeLabel(_ raw: String?) -> String {
        switch (raw ?? "").uppercased() {
        case "MINION": return "随从"
        case "SPELL": return "法术"
        case "WEAPON": return "武器"
        case "LOCATION": return "地标"
        default: return raw ?? ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("组牌器")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Menu {
                    if model.decks.isEmpty {
                        Text("还没有保存卡组")
                    } else {
                        ForEach(model.decks) { deck in
                            Button("\(deck.name) · \(deck.totalCards) 张") { loadDeck(deck) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("载入我的卡组")
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Button("清空") { clearBuilder() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }

            HStack(spacing: 8) {
                TextField("卡组名称", text: $deckName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Menu {
                    ForEach(HeroClass.allCases.filter { $0 != .neutral }, id: \.rawValue) { value in
                        Button(value.displayName) { switchClass(to: value) }
                    }
                } label: {
                    filterLabel(heroClass.displayName)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Picker("", selection: Binding(
                    get: { format },
                    set: { newValue in
                        guard newValue != format else { return }
                        format = newValue
                        clearBuilder()
                    }
                )) {
                    Text("标准").tag("标准")
                    Text("狂野").tag("狂野")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 112)
                .controlSize(.small)
            }

            HStack(alignment: .top, spacing: 14) {
                cardBrowser
                    .frame(maxWidth: .infinity)
                deckPane
                    .frame(width: 320)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
        .sheet(isPresented: Binding(
            get: { detailCardID != nil },
            set: { if !$0 { detailCardID = nil } }
        )) {
            if let id = detailCardID,
               let content = CardTooltipContent.build(cardID: id, mode: format == "狂野" ? .wild : .standard) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(content.card.name)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Palette.gold)
                            .lineLimit(1)
                        Spacer()
                        Button("关闭") { detailCardID = nil }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                            .keyboardShortcut(.cancelAction)
                    }
                    ScrollView(.vertical, showsIndicators: true) {
                        CardTooltipBody(content: content, interactiveRelated: false)
                    }
                }
                .padding(14)
                .frame(width: 360, height: 620)
                .background(Palette.bgBottom)
            } else {
                VStack(spacing: 12) {
                    Text("暂时无法加载这张卡牌的详情")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Button("关闭") { detailCardID = nil }
                }
                .padding(24)
                .frame(width: 320, height: 160)
                .background(Palette.bgBottom)
            }
        }
        .task(id: poolKey) { await loadCardPool() }
    }

    private var cardBrowser: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("搜索卡牌名称或效果…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Picker("", selection: $costFilter) {
                    ForEach(BuilderCostFilter.allCases) { value in
                        Text(value.rawValue).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 178)
                .controlSize(.small)
            }
            HStack {
                Text(cardPoolLoading ? "正在加载卡池…" : "\(cardPool.count) 张可用")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textTertiary)
                Spacer()
                if totalCards >= 30 {
                    Text("已达 30 张")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Palette.gold)
                }
            }
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 5) {
                    ForEach(cardPool, id: \.id) { card in
                        cardRow(card)
                    }
                }
            }
            .frame(height: 390)
        }
    }

    private func cardRow(_ card: CardInfo) -> some View {
        let count = deckCounts[card.id] ?? 0
        let canAdd = totalCards < 30 && count < maxCopies(card)
        let isSelected = count > 0
        return ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isSelected ? Color(hex: 0x3B1F40) : Color(hex: 0x180D1D))
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                CardArtThumb(cardID: card.id)
                    .frame(width: 132, height: 42)
                    .mask(LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0), location: 0),
                            .init(color: .white.opacity(0.55), location: 0.30),
                            .init(color: .white, location: 0.65),
                        ],
                        startPoint: .leading, endPoint: .trailing
                    ))
                    .opacity(isSelected ? 0.95 : 0.78)
                    .allowsHitTesting(false)
            }
            HStack(spacing: 9) {
                Text("\(card.cost ?? 0)")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.textPrimary)
                    .frame(width: 25, height: 27)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x3B2443)))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(card.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        if count > 0 {
                            Text("已选 \(count)").font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(Palette.gold)
                        }
                    }
                    Text("\(typeLabel(card.type)) · \(card.rarity.map(rarityLabel) ?? "")")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                Button {
                    detailCardID = card.id
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("查看卡牌详情")
                Button {
                    add(card)
                } label: {
                    Text("+")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(canAdd ? Palette.gold : Palette.textTertiary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .help(count >= maxCopies(card) ? "已达到该卡上限" : "加入卡牌")
            }
            .padding(.horizontal, 8)
            .frame(height: 42)
        }
        .frame(height: 42)
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(isSelected ? Palette.gold.opacity(0.45) : Palette.cardStroke.opacity(0.65), lineWidth: 1)
        )
        .onDrag { NSItemProvider(object: card.id as NSString) }
    }

    private var deckPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("我的牌组")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.textPrimary)
                Spacer()
                Text("\(totalCards)/30")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(totalCards == 30 ? Palette.gold : Palette.textPrimary)
            }
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<8, id: \.self) { cost in
                    let count = deckCounts.reduce(0) { acc, pair in
                        acc + ((CardDB.shared.cost(for: pair.key) == cost ? pair.value : 0))
                    }
                    VStack(spacing: 2) {
                        Text(count > 0 ? "\(count)" : "")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Palette.textTertiary)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(count > 0 ? Palette.gold.opacity(0.85) : Palette.cardStroke)
                            .frame(height: max(2, CGFloat(count) * 8))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 76, alignment: .bottom)
            .padding(.horizontal, 5)
            .padding(.top, 4)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 4) {
                    ForEach(selectedCards) { entry in
                        ZStack(alignment: .trailing) {
                            RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1A0F1E))
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                CardArtThumb(cardID: entry.card.id)
                                    .frame(width: 78, height: 25)
                                    .mask(LinearGradient(
                                        colors: [.clear, .white.opacity(0.7), .white],
                                        startPoint: .leading, endPoint: .trailing
                                    ))
                                    .opacity(0.62)
                                    .allowsHitTesting(false)
                            }
                            HStack(spacing: 6) {
                                Text("\(entry.card.cost ?? 0)")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Palette.gold)
                                    .frame(width: 18)
                                Button {
                                    detailCardID = entry.card.id
                                } label: {
                                    Text(entry.card.name)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Palette.textPrimary)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                                .help("查看卡牌详情")
                                Spacer(minLength: 2)
                                Text("×\(entry.count)")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Palette.textSecondary)
                                Button {
                                    remove(entry.card)
                                } label: {
                                    Image(systemName: "minus.circle")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 7)
                            .frame(height: 25)
                        }
                        .frame(height: 25)
                    }
                    if selectedCards.isEmpty {
                        Text("从左侧点击 + 或拖入卡牌，凑齐 30 张后保存。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.vertical, 16)
                    }
                }
            }
            .frame(minHeight: 120, maxHeight: 250)

            HStack(spacing: 7) {
                Button("保存为卡组") {
                    let result = model.saveBuiltDeck(
                        name: deckName, heroClass: heroClass,
                        cards: deckCounts.map { DeckCardEntry(cardID: $0.key, count: $0.value) },
                        format: format, existingID: savedDeckID
                    )
                    feedback = result.feedback
                    if result.feedback.ok { savedDeckID = result.deckID }
                }
                .buttonStyle(PrimaryButtonStyle(height: 29))
                .disabled(totalCards != 30 || deckName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(copied ? "已复制" : "复制代码") {
                    let candidate = Deck(
                        name: deckName, heroClass: heroClass,
                        cards: deckCounts.map { DeckCardEntry(cardID: $0.key, count: $0.value) },
                        format: format
                    )
                    if let code = DecklistExporter.generatedDeckstring(for: candidate) {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(code, forType: .string)
                        copied = true
                    }
                }
                .buttonStyle(SecondaryButtonStyle(height: 29))
                .disabled(totalCards != 30)
            }
            if let feedback {
                Text(feedback.message)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(feedback.ok ? Palette.green : Palette.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.cardStroke, lineWidth: 1))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(dropTargeted ? Palette.gold.opacity(0.8) : Color.clear, lineWidth: 2)
                .allowsHitTesting(false)
        )
        .dropDestination(for: String.self) { items, _ in
            guard !items.isEmpty else { return false }
            for cardID in items { addCardID(cardID) }
            return true
        } isTargeted: { dropTargeted = $0 }
    }

    private func filterLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func rarityLabel(_ raw: String) -> String {
        switch raw.uppercased() {
        case "FREE": return "基础"
        case "COMMON": return "普通"
        case "RARE": return "稀有"
        case "EPIC": return "史诗"
        case "LEGENDARY": return "传说"
        default: return raw
        }
    }

    private func add(_ card: CardInfo) {
        let count = deckCounts[card.id] ?? 0
        guard totalCards < 30, count < maxCopies(card) else { return }
        deckCounts[card.id] = count + 1
        feedback = nil
        copied = false
    }

    private func addCardID(_ id: String) {
        guard let card = cardPool.first(where: { $0.id == id }) else { return }
        add(card)
    }

    private func remove(_ card: CardInfo) {
        guard let count = deckCounts[card.id] else { return }
        if count <= 1 { deckCounts.removeValue(forKey: card.id) }
        else { deckCounts[card.id] = count - 1 }
        feedback = nil
        copied = false
    }

    private func clearBuilder() {
        deckCounts = [:]
        savedDeckID = nil
        feedback = nil
        copied = false
    }

    private func switchClass(to newClass: HeroClass) {
        guard newClass != heroClass else { return }
        heroClass = newClass
        clearBuilder()
    }

    private func loadDeck(_ deck: Deck) {
        deckName = deck.name
        if let hc = deck.heroClass, hc != .neutral { heroClass = hc }
        format = deck.format == "狂野" ? "狂野" : "标准"
        deckCounts = Dictionary(uniqueKeysWithValues: deck.cards.map { ($0.cardID, $0.count) })
        savedDeckID = deck.id
        feedback = nil
        copied = false
    }
}
