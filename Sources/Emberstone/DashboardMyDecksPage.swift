import SwiftUI
import EmberstoneCore

/// Firestone「My Decks」风格：套牌 tile 网格 + 搜索 / 格式 / 职业筛选。
/// 只负责展示与筛选；详情窗口、悬浮套牌预览仍复用现有入口。
struct MyDecksPage: View {
    @ObservedObject var model: AppModel
    let openDeckDetail: (CollectionDeck) -> Void
    @State private var query = ""
    @State private var format = "全部格式"
    @State private var heroClassRaw = "ALL"

    private var classes: [HeroClass] {
        Array(Set(model.collectionDecks.compactMap(\.heroClass))).sorted { $0.rawValue < $1.rawValue }
    }

    private var filtered: [CollectionDeck] {
        model.collectionDecks.filter { deck in
            let matchesQuery = query.isEmpty || deck.name.localizedCaseInsensitiveContains(query)
            let matchesFormat = format == "全部格式" || (deck.format ?? "未分类") == format
            let matchesClass = heroClassRaw == "ALL" || deck.heroClass?.rawValue == heroClassRaw
            return matchesQuery && matchesFormat && matchesClass
        }.sorted { $0.updatedAt > $1.updatedAt }
    }

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("我的套牌")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text("\(filtered.count) / \(model.collectionDecks.count) 副")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textTertiary)
            }
            HStack(spacing: 8) {
                TextField("搜索套牌…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Menu {
                    Button("全部格式") { format = "全部格式" }
                    Divider()
                    ForEach(["标准", "狂野", "经典", "未分类"], id: \.self) { value in
                        Button(value) { format = value }
                    }
                } label: {
                    filterLabel(format)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Menu {
                    Button("全部职业") { heroClassRaw = "ALL" }
                    Divider()
                    ForEach(classes, id: \.rawValue) { heroClass in
                        Button(heroClass.displayName) { heroClassRaw = heroClass.rawValue }
                    }
                } label: {
                    filterLabel(classTitle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if model.collectionDecks.isEmpty {
                Text("还没有读到炉石卡组。进入收藏或卡组选择页后，这里会自动出现你的套牌。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 18)
            } else if filtered.isEmpty {
                Text("没有符合筛选条件的套牌。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 18)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { deck in
                        deckTile(deck)
                    }
                }
            }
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
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func deckTile(_ deck: CollectionDeck) -> some View {
        let stats = model.winStats(forCollectionDeck: deck)
        let heroClass = deck.heroClass ?? .neutral
        return VStack(spacing: 0) {
            Button {
                openDeckDetail(deck)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        LinearGradient(
                            colors: [heroClass.color.opacity(0.50), Color(hex: 0x1A0F1E)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                        ClassBadge(heroClass: heroClass, size: 46)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(9)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(deck.name)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                            Text("\(heroClass.displayName) · \(deck.format ?? "未分类") · \(deck.totalCards) 张")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Palette.textSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.bottom, 7)
                    }
                    .frame(height: 72)
                    .clipped()
                }
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                Text(stats.isEmpty ? "胜率 —" : "胜率 \(stats.winRateText)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(stats.isEmpty ? Palette.textTertiary : Palette.gold)
                if !stats.isEmpty {
                    Text("\(stats.wins)胜\(stats.losses)负")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Palette.textTertiary)
                }
                Spacer(minLength: 2)
                Button("详情") { openDeckDetail(deck) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                Button("悬浮") { model.previewCollectionDeck(deck.id) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x3F2342)))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contextMenu {
            Button("查看详情") { openDeckDetail(deck) }
            Button("设为悬浮牌组") { model.previewCollectionDeck(deck.id) }
        }
    }
}
