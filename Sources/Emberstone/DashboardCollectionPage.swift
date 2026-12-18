import SwiftUI
import EmberstoneCore

/// Firestone「Collection」的本地卡池浏览器前端。
/// 卡牌库来自 CardDB；收藏拥有状态需要后端/账号数据，当前先展示全卡池并标明待接入。
struct CollectionPage: View {
    @State private var format = "标准"
    @State private var heroClassRaw = "ALL"
    @State private var query = ""
    @State private var typeFilter = "全部类型"
    @State private var cards: [CardInfo] = []
    @State private var loading = true

    private var filterKey: String {
        "\(format)|\(heroClassRaw)|\(typeFilter)|\(query)"
    }

    /// 卡池过滤放到后台线程且只在筛选变化时执行，避免切页时主线程扫描 3 万多张卡造成卡顿。
    private func loadCards() async {
        let key = filterKey
        let hero = heroClassRaw == "ALL" ? HeroClass.neutral : (HeroClass(rawValue: heroClassRaw) ?? .neutral)
        let standard = format == "标准"
        let wild = format == "狂野"
        let text = query
        let type = typeFilter
        loading = true
        if !text.isEmpty { try? await Task.sleep(nanoseconds: 80_000_000) }
        guard !Task.isCancelled else { return }
        let raw = await Task.detached(priority: .userInitiated) {
            CardDB.shared.collectibleCards(
                heroClass: hero, standardOnly: standard, wildOnly: wild, query: text
            )
        }.value
        guard !Task.isCancelled, key == filterKey else { return }
        cards = type == "全部类型" ? raw : raw.filter { typeLabel($0.type) == type }
        loading = false
    }

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("卡牌收藏")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text(loading && cards.isEmpty ? "加载中…" : "\(cards.count) 张")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textTertiary)
            }
            HStack(spacing: 8) {
                TextField("搜索卡牌名称或效果…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Picker("", selection: $format) {
                    Text("标准").tag("标准")
                    Text("狂野").tag("狂野")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 112)
                .controlSize(.small)
                Menu {
                    Button("全部职业") { heroClassRaw = "ALL" }
                    Divider()
                    ForEach(HeroClass.allCases.filter { $0 != .neutral }, id: \.rawValue) { heroClass in
                        Button(heroClass.displayName) { heroClassRaw = heroClass.rawValue }
                    }
                } label: {
                    filterLabel(classTitle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Menu {
                    ForEach(["全部类型", "随从", "法术", "武器", "地标"], id: \.self) { value in
                        Button(value) { typeFilter = value }
                    }
                } label: {
                    filterLabel(typeFilter)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            HStack(spacing: 7) {
                Image(systemName: "info.circle")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
                Text("卡牌库已接入；收藏拥有数量与金色/异画状态尚未接入，先展示标准/狂野卡池。")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textTertiary)
                Spacer()
            }
            if cards.isEmpty {
                Text(loading ? "正在加载卡牌…" : "没有符合筛选条件的卡牌。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 24)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 9)], spacing: 9) {
                    ForEach(cards, id: \.id) { card in
                        cardTile(card)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
        .task(id: filterKey) { await loadCards() }
    }

    private func cardTile(_ card: CardInfo) -> some View {
        HStack(spacing: 9) {
            Text("\(card.cost ?? 0)")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 25, height: 27)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x3B2443)))
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text("\(typeLabel(card.type)) · \(rarityLabel(card.rarity))")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                if let text = card.text, !text.isEmpty {
                    Text(CardText.stripMarkup(text))
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke.opacity(0.65), lineWidth: 1))
        .help(card.plainText)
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

    private func typeLabel(_ raw: String?) -> String {
        switch (raw ?? "").uppercased() {
        case "MINION": return "随从"
        case "SPELL": return "法术"
        case "WEAPON": return "武器"
        case "LOCATION": return "地标"
        default: return "其他"
        }
    }

    private func rarityLabel(_ raw: String?) -> String {
        switch (raw ?? "").uppercased() {
        case "FREE": return "基础"
        case "COMMON": return "普通"
        case "RARE": return "稀有"
        case "EPIC": return "史诗"
        case "LEGENDARY": return "传说"
        default: return raw ?? "未知"
        }
    }
}
