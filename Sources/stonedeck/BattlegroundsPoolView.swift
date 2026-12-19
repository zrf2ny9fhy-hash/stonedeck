import SwiftUI
import StoneDeckCore

struct BattlegroundsPoolView: View {
    let revision: Date?
    var onClose: (() -> Void)? = nil
    @State private var cards: [CardInfo] = []
    @State private var filter = BattlegroundsFilter()
    @State private var selected: String?
    @State private var loaded = false
    @AppStorage("bgPinnedIDs") private var pinnedRaw = ""
    private var pinned: Set<String> { Set(pinnedRaw.split(separator: ",").map(String.init)) }
    private static let mechanics = ["BATTLECRY":"战吼", "DEATHRATTLE":"亡语", "DIVINE_SHIELD":"圣盾",
                                    "TAUNT":"嘲讽", "REBORN":"复生", "WINDFURY":"风怒", "MAGNETIC":"磁力",
                                    "BACON_RALLY":"进击", "AVENGE":"复仇", "VENOMOUS":"烈毒",
                                    "STEALTH":"潜行", "CHOOSE_ONE":"抉择", "END_OF_TURN_TRIGGER":"回合结束",
                                    "START_OF_COMBAT":"战斗开始"]
    private static let tribes = ["ABERRATION":"畸变怪", "BEAST":"野兽", "DEMON":"恶魔", "DRAGON":"龙", "ELEMENTAL":"元素", "MECHANICAL":"机械", "MURLOC":"鱼人", "NAGA":"纳迦", "PIRATE":"海盗", "QUILBOAR":"野猪人", "UNDEAD":"亡灵", "ALL":"全部种族随从"]
    private let rose = Color(red: 0.91, green: 0.58, blue: 0.77)

    private struct Group: Identifiable {
        let id: String
        let cards: [CardInfo]
    }

    private func groups(_ results: [CardInfo]) -> [Group] {
        if filter.spells || !filter.tribe.isEmpty { return [Group(id: "", cards: results)] }
        // 双种族随从只列一次，筛选仍可从任一种族找到。
        let groups = Dictionary(grouping: results) { $0.race ?? $0.races?.first ?? "NONE" }
        return groups.keys.sorted().map { Group(id: $0, cards: groups[$0] ?? []) }
    }

    var body: some View {
        let marks = pinned
        let results = filter.apply(to: cards, pinned: marks)
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "rectangle.stack.fill").foregroundStyle(Palette.gold)
                Text("战棋卡池").bold()
                Text("· 基础池").foregroundStyle(.secondary).font(.caption)
                Spacer()
                Text("\(results.count) 张").monospacedDigit().foregroundStyle(Palette.gold)
                if let onClose {
                    Button(action: onClose) { Image(systemName: "xmark").frame(width: 24, height: 24) }
                        .help("收起战棋卡池")
                }
            }.padding(.horizontal, 10).frame(height: 30).background(.black.opacity(0.24))
            controls.padding(.horizontal, 10).padding(.vertical, 7)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        Color.clear.frame(height: 0).id("top")
                        ForEach(groups(results)) { group in
                            Section {
                                ForEach(group.cards, id: \.id) { card in
                                    row(card, marked: marks.contains(card.id))
                                }
                            } header: {
                                if !group.id.isEmpty {
                                    HStack {
                                        Text(Self.tribes[group.id] ?? (group.id == "NONE" ? "无种族" : group.id))
                                        Text("· \(group.cards.count)").foregroundStyle(.secondary)
                                        Spacer()
                                    }.foregroundStyle(Palette.gold).padding(.horizontal, 10).frame(height: 24)
                                }
                            }
                        }
                    }
                }
                .onChange(of: filter) { _, _ in
                    selected = nil
                    proxy.scrollTo("top", anchor: .top)
                }
                .overlay {
                    if results.isEmpty {
                        Text(loaded ? "没有符合条件的卡牌" : "正在读取卡池…").foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Toggle("含双打专属", isOn: $filter.duos).toggleStyle(.checkbox)
                Spacer()
                Button("重置筛选") { filter = BattlegroundsFilter(); selected = nil }
                    .foregroundStyle(Palette.gold)
            }.padding(10).background(.black.opacity(0.24))
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
        .buttonStyle(.plain).environment(\.colorScheme, .dark)
        .background(Color(red: 0.13, green: 0.06, blue: 0.14))
        .overlay(Rectangle().strokeBorder(rose.opacity(0.35)))
        .task(id: revision) {
            let next = await Task.detached(priority: .utility) { CardDB.shared.battlegroundsPool() }.value
            guard !Task.isCancelled else { return }
            cards = next
            loaded = true
        }
    }

    private var controls: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                chip("随从", !filter.spells) { filter.spells = false }
                chip("酒馆法术", filter.spells) { filter.spells = true }
                chip("标记", filter.pinnedOnly) { filter.pinnedOnly.toggle() }
            }
            HStack(spacing: 3) {
                ForEach(1...7, id: \.self) { tier in
                    chip("\(tier)★", filter.tiers.contains(tier)) {
                        if filter.tiers.remove(tier) == nil { filter.tiers.insert(tier) }
                    }.help("多选星级，取消全部选择时显示所有星级")
                }
            }
            if !filter.spells {
                HStack {
                    selector("全部种族", Self.tribes, $filter.tribe)
                    selector("全部机制", Self.mechanics, $filter.mechanic)
                }
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(rose)
                TextField("搜索卡名或效果", text: $filter.query).textFieldStyle(.plain)
                if !filter.query.isEmpty {
                    Button { filter.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                }
            }.padding(5).background(.black.opacity(0.32))
        }
    }

    private func chip(_ name: String, _ active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(name).lineLimit(1).frame(maxWidth: .infinity, minHeight: 23)
                .foregroundStyle(active ? Palette.gold : rose)
                .background(active ? Palette.gold.opacity(0.14) : .white.opacity(0.055))
                .overlay(alignment: .bottom) { if active { Palette.gold.frame(height: 2) } }
                .contentShape(Rectangle())
        }
    }

    private func selector(_ name: String, _ options: [String: String], _ value: Binding<String>) -> some View {
        Menu {
            Picker(name, selection: value) {
                Text(name).tag("")
                ForEach(options.keys.sorted(), id: \.self) { key in Text(options[key] ?? key).tag(key) }
            }.labelsHidden()
        } label: {
            HStack {
                Text(options[value.wrappedValue] ?? name)
                Spacer()
                Image(systemName: "chevron.down").font(.caption2)
            }.padding(.horizontal, 7).frame(height: 23)
                .foregroundStyle(value.wrappedValue.isEmpty ? Color.white : Palette.gold)
                .background(.white.opacity(0.06))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden)
    }

    private func row(_ card: CardInfo, marked: Bool) -> some View {
        let expanded = selected == card.id
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { selected = expanded ? nil : card.id } label: {
                    HStack(spacing: 6) {
                        Text("\(card.techLevel ?? 0)★").foregroundStyle(Palette.gold).frame(width: 28)
                        Text(card.name).bold().lineLimit(1)
                        Spacer(minLength: 0)
                        if let key = card.mechanics?.first(where: { Self.mechanics[$0] != nil }),
                           let label = Self.mechanics[key] {
                            Text(label).font(.system(size: 9, weight: .medium)).foregroundStyle(Palette.gold)
                                .padding(2).background(.black.opacity(0.55)).lineLimit(1).fixedSize()
                        }
                        if let attack = card.attack, let health = card.health {
                            Text("\(attack)/\(health)").monospacedDigit().fixedSize()
                        } else if let cost = card.cost { Text("\(cost) 金") }
                    }
                    .padding(.leading, 6).frame(height: 31)
                    .background(alignment: .trailing) {
                        CardArtThumb(cardID: card.id).frame(width: 98, height: 31).clipped()
                            .mask(LinearGradient(colors: [.clear, .white, .white.opacity(0.35)], startPoint: .leading, endPoint: .trailing))
                            .opacity(0.66).allowsHitTesting(false)
                    }.contentShape(Rectangle())
                }.help(card.name + "\n" + card.plainText)
                Button {
                    var ids = pinned
                    if ids.remove(card.id) == nil { ids.insert(card.id) }
                    pinnedRaw = ids.sorted().joined(separator: ",")
                    if filter.pinnedOnly { selected = nil }
                } label: {
                    Image(systemName: marked ? "pin.fill" : "pin").frame(width: 31, height: 31)
                        .foregroundStyle(marked ? Palette.gold : rose.opacity(0.7)).contentShape(Rectangle())
                }.help(marked ? "取消标记" : "标记卡牌")
            }.background(expanded ? rose.opacity(0.2) : .white.opacity(0.07))
            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    let races = card.races ?? card.race.map { [$0] } ?? []
                    Text(([card.name] + races.compactMap { Self.tribes[$0] }).joined(separator: " · ")).bold()
                    if !card.plainText.isEmpty { Text(card.plainText) }
                    if let id = card.battlegroundsPremiumDbfId, let gold = CardDB.shared.card(dbfId: id) {
                        Divider()
                        let stats = [gold.attack, gold.health].compactMap { $0 }.map(String.init).joined(separator: "/")
                        Text("金色  " + stats).foregroundStyle(Palette.gold)
                        Text(gold.plainText)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
        }
    }
}
