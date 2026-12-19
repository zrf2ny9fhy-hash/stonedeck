import SwiftUI
import EmberstoneCore

struct ArenaArchive: View {
    @ObservedObject var model: AppModel
    let open: (DeckDetailTarget) -> Void
    @State private var query = ""

    var body: some View {
        let runs = ArenaRunBuilder.build(from: model.history)
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let records = model.arenaDecks.values.filter { record in
            term.isEmpty || record.name.localizedCaseInsensitiveContains(term) ||
            record.deckID.contains(term) || record.cards.contains { CardDB.shared.displayName(for: $0.cardID).localizedCaseInsensitiveContains(term) }
        }.sorted { $0.savedAt > $1.savedAt }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("竞技场套牌", systemImage: "rectangle.stack").font(.headline).foregroundStyle(Palette.gold)
                Spacer()
                Text("按保存时间排序 · \(records.count) 副").foregroundStyle(Palette.textSecondary)
            }
            TextField("搜索套牌、卡牌或套牌 ID", text: $query)
                .textFieldStyle(.roundedBorder)
            if records.isEmpty {
                Text(term.isEmpty ? "选牌结束后，完整的 30 张牌表会保存在这里。" : "没有匹配的竞技场套牌")
                    .foregroundStyle(Palette.textSecondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 255), spacing: 12)], spacing: 12) {
                ForEach(records, id: \.deckID) { record in
                    let run = runs.first { ArenaRunBuilder.arenaDeckID(from: $0) == record.deckID }
                    let hero = record.heroClass ?? .neutral
                    Button { open(run.map { .arenaRun($0) } ?? .arenaArchive(record)) } label: {
                        VStack(spacing: 12) {
                            HStack {
                                ClassBadge(heroClass: hero, size: 42)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.name).font(.headline).lineLimit(1)
                                    Text("ID " + record.deckID).font(.caption.monospacedDigit()).foregroundStyle(Palette.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Palette.gold)
                            }
                            Divider()
                            HStack {
                                Text(record.savedAt.formatted(.dateTime.month().day().hour().minute()))
                                Spacer()
                                Text(run?.recordText ?? "暂无对局").foregroundStyle(Palette.gold)
                            }.font(.caption)
                        }
                        .padding(14)
                        .background(LinearGradient(colors: [hero.color.opacity(0.32), Palette.card], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Palette.cardStroke))
                    }.buttonStyle(.plain).help("查看保存的牌表与对应轮次")
                }
            }
        }.padding(16).foregroundStyle(Palette.textPrimary)
    }
}
