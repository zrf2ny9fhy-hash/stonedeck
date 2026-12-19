import SwiftUI
import StoneDeckCore

struct BattlegroundsPoolView: View {
    let revision: Date?
    @State private var cards: [CardInfo] = []
    @State private var tier = 0
    @State private var tribe = ""
    @State private var spells = false
    @State private var duos = false
    @State private var query = ""
    @State private var loaded = false

    private static let tribes = ["ABERRATION":"畸变怪", "BEAST":"野兽", "DEMON":"恶魔", "DRAGON":"龙", "ELEMENTAL":"元素", "MECHANICAL":"机械", "MURLOC":"鱼人", "NAGA":"纳迦", "PIRATE":"海盗", "QUILBOAR":"野猪人", "UNDEAD":"亡灵", "ALL":"全部种族随从"]
    private func races(_ card: CardInfo) -> [String] {
        card.races ?? card.race.map { [$0] } ?? []
    }

    var body: some View {
        let base = cards.filter { (spells ? $0.isBattlegroundsPoolSpell : $0.isBattlegroundsPoolMinion) == true && (duos || $0.isBattlegroundsDuosExclusive != true) }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = base.filter { card in
            (tier == 0 || tier == card.techLevel) &&
            (tribe.isEmpty || races(card).contains(tribe) || races(card).contains("ALL")) &&
            (needle.isEmpty || card.name.localizedCaseInsensitiveContains(needle) || card.plainText.localizedCaseInsensitiveContains(needle))
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("版本基础卡池").font(.headline)
                Spacer()
                Text("\(results.count) 张").monospacedDigit()
                Toggle("含双打专属", isOn: $duos)
            }
            HStack {
                Picker("类型", selection: $spells) {
                    Text("随从").tag(false)
                    Text("酒馆法术").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 200)
                Picker("星级", selection: $tier) {
                    Text("全部星级").tag(0)
                    ForEach(1...7, id: \.self) { Text("\($0) 星").tag($0) }
                }.labelsHidden()
                Picker("种族", selection: $tribe) {
                    Text("全部种族").tag("")
                    ForEach(Set(base.flatMap(races)).sorted(), id: \.self) { Text(Self.tribes[$0] ?? $0).tag($0) }
                }.labelsHidden()
            }
            TextField("搜索卡名或效果", text: $query)
            if results.isEmpty {
                Text(loaded ? "没有符合条件的卡牌" : "正在读取卡池…").foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(results, id: \.id) { card in
                        HStack(alignment: .top) {
                            Text("\(card.techLevel ?? 0)★").foregroundStyle(Palette.gold)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.name).bold()
                                if !card.plainText.isEmpty { Text(card.plainText).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let atk = card.attack, let hp = card.health { Text("\(atk)/\(hp)").monospacedDigit() }
                        }.padding(7).background(Palette.card, in: RoundedRectangle(cornerRadius: 5))
                    }
                }
            }.frame(height: 410)
        }.padding(12)
        .onChange(of: spells) { _, _ in tribe = "" }
        .onChange(of: duos) { _, _ in tribe = "" }
        .task(id: revision) {
            let next = await Task.detached(priority: .utility) { CardDB.shared.battlegroundsPool() }.value
            guard !Task.isCancelled else { return }
            cards = next
            loaded = true
        }
    }
}
