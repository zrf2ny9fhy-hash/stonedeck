import Foundation

/// 炉石职业（与 HearthstoneJSON 的 cardClass 取值一致）。
public enum HeroClass: String, CaseIterable, Codable, Sendable {
    case warrior = "WARRIOR"
    case shaman = "SHAMAN"
    case rogue = "ROGUE"
    case paladin = "PALADIN"
    case hunter = "HUNTER"
    case druid = "DRUID"
    case warlock = "WARLOCK"
    case mage = "MAGE"
    case priest = "PRIEST"
    case demonHunter = "DEMONHUNTER"
    case deathKnight = "DEATHKNIGHT"
    case neutral = "NEUTRAL"

    public var displayName: String {
        switch self {
        case .warrior: return "战士"
        case .shaman: return "萨满祭司"
        case .rogue: return "潜行者"
        case .paladin: return "圣骑士"
        case .hunter: return "猎人"
        case .druid: return "德鲁伊"
        case .warlock: return "术士"
        case .mage: return "法师"
        case .priest: return "牧师"
        case .demonHunter: return "恶魔猎手"
        case .deathKnight: return "死亡骑士"
        case .neutral: return "中立"
        }
    }

    public init?(logValue: String) {
        let up = logValue.uppercased()
        if let value = HeroClass(rawValue: up) {
            self = value
            return
        }
        if let byName = HeroClass.allCases.first(where: { $0.displayName == logValue }) {
            self = byName
            return
        }
        return nil
    }
}

/// 一张卡牌的完整元数据（HearthstoneJSON 的卡牌子集，未知字段自动忽略）。
public struct RuneCost: Codable, Hashable, Sendable {
    public let blood: Int
    public let frost: Int
    public let unholy: Int
}

public struct CardInfo: Decodable, Hashable, Sendable {
    public let id: String
    public let dbfId: Int?
    public let name: String
    public let cost: Int?
    public let type: String?
    public let rarity: String?
    public let cardClass: String?
    public let set: String?
    public let text: String?
    public let attack: Int?
    public let health: Int?
    public let mechanics: [String]?
    public let durability: Int?
    public let collectible: Bool?
    public let classes: [String]?
    public let battlegroundsPremiumDbfId: Int?
    public let techLevel: Int?
    public let races: [String]?
    public let isBattlegroundsPoolMinion: Bool?
    public let isBattlegroundsPoolSpell: Bool?
    public let isBattlegroundsDuosExclusive: Bool?
    /// 死亡骑士卡牌的符文需求（HearthstoneJSON 的 runeCost 字段）。
    public let runeCost: RuneCost?
    // 悬停卡牌详情 / 衍生牌关系用到的扩展字段（随包内置的裁剪版里也可以没有）
    public let armor: Int?
    public let flavor: String?
    public let race: String?
    public let spellSchool: String?
    public let elite: Bool?
    public let artist: String?
    public let howToEarn: String?
    public let linkedEntity: Bool?
    public let targetingArrowText: String?
    public let referencedTags: [String]?
    /// HearthstoneJSON 旧版/未来版本可能提供的衍生卡列表（有则优先并入衍生关系）
    public let childIds: [String]?

    public var heroClass: HeroClass? {
        if let cc = cardClass, let hc = HeroClass(rawValue: cc), hc != .neutral {
            return hc
        }
        return nil
    }

    public var isClassCard: Bool {
        guard let cc = cardClass, let hc = HeroClass(rawValue: cc) else { return false }
        return hc != .neutral
    }

    public var isSecret: Bool {
        (mechanics ?? []).contains("SECRET")
    }

    /// 去掉富文本标签（`<b>` / `<i>` 等）后的可读卡牌文本
    public var plainText: String {
        CardText.stripMarkup(text ?? "")
    }

    /// 卡牌所属职业列表（多职业卡用 `classes`，否则用 `cardClass`）
    public var classNames: [String] {
        if let classes, !classes.isEmpty { return classes }
        if let cardClass { return [cardClass] }
        return []
    }
}

/// 卡牌文本本地化辅助（类型 / 系列 / 富文本）。
public enum CardText {
    /// 去掉 `<b>`、`<i>`、`</b>` 之类的富文本标签与 `{0}` 这类占位符，保留换行与正文。
    public static func stripMarkup(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        var inTag = false
        for ch in raw {
            if ch == "<" { inTag = true; continue }
            if ch == ">" { inTag = false; continue }
            if !inTag { out.append(ch) }
        }
        // 去掉 {0} / {1} 占位符（炉石文本模板里用于插入衍生牌名/数值，显示时直接省略）
        if out.contains("{") {
            var cleaned = ""
            cleaned.reserveCapacity(out.count)
            var idx = out.startIndex
            while idx < out.endIndex {
                let ch = out[idx]
                if ch == "{", let close = out[idx...].firstIndex(of: "}") {
                    let inner = out[out.index(after: idx)..<close]
                    if !inner.isEmpty, inner.allSatisfy({ $0.isNumber }) {
                        idx = out.index(after: close)
                        continue
                    }
                }
                cleaned.append(ch)
                idx = out.index(after: idx)
            }
            out = cleaned
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func typeName(_ type: String?) -> String {
        switch (type ?? "").uppercased() {
        case "MINION": return "随从"
        case "SPELL": return "法术"
        case "WEAPON": return "武器"
        case "LOCATION": return "地标"
        case "HERO": return "英雄"
        case "HERO_POWER": return "英雄技能"
        case "ENCHANTMENT": return "附魔"
        case "BATTLEGROUND_MINION": return "酒馆战棋随从"
        case "BATTLEGROUND_SPELL": return "酒馆战棋法术"
        case "BATTLEGROUND_HERO_BUDDY": return "酒馆战棋伙伴"
        case "BATTLEGROUND_TRINKET": return "酒馆战棋饰品"
        case "BATTLEGROUND_QUEST_REWARD": return "酒馆战棋任务奖励"
        case "BATTLEGROUND_ANOMALY": return "酒馆战棋畸变"
        case "LETTUCE_ABILITY": return "佣兵技能"
        default: return (type ?? "卡牌").capitalized
        }
    }

    private static let setNames: [String: String] = [
        "CORE": "核心系列", "CORE_HIDDEN": "核心系列（隐藏）", "EXPERT1": "专家级", "LEGACY": "传承",
        "VANILLA": "经典", "VANILLA_EXTENDED": "经典（扩展）", "CLASSIC": "经典",
        "NAXX": "纳克萨玛斯的诅咒", "GVG": "地精大战侏儒", "BRM": "黑石山的火焰", "TGT": "冠军的试炼",
        "LOE": "探险者协会", "KARA": "卡拉赞之夜", "OG": "上古之神的低语", "GANGS": "龙争虎斗加基森",
        "UNGORO": "勇闯安戈洛", "ICECROWN": "冰封王座的骑士", "LOOTAPALOOZA": "狗头人与地下世界",
        "TROLL": "拉斯塔哈的大乱斗", "DALARAN": "暗影崛起", "ULDUM": "奥丹姆奇兵", "DRAGONS": "巨龙降临",
        "YEAR_OF_THE_DRAGON": "巨龙年", "SCHOLOMANCE": "通灵学园", "DARKMOON_FAIRE": "疯狂的暗月马戏团",
        "THE_BARRENS": "贫瘠之地的锤炼", "STORMWIND": "暴风城下的集结", "ALTERAC_VALLEY": "奥特兰克的决裂",
        "THE_SUNKEN_CITY": "探寻沉没之城", "REVENDRETH": "纳斯利亚堡的悬案", "RETURN_OF_THE_LICH_KING": "巫妖王的进军",
        "TITANS": "泰坦诸神", "WILD_WEST": "决战荒芜之地", "WHIZBANGS_WORKSHOP": "威兹班的工坊",
        "ISLAND_VACATION": "胜地历险记", "SPACE": "深暗领域", "EMERALD_DREAM": "漫游翡翠梦境",
        "TIME_TRAVEL": "时光之旅", "CATACLYSM": "大灾变", "EVENT": "活动", "TB": "乱斗模式",
        "BATTLEGROUNDS": "酒馆战棋", "LETTUCE": "佣兵战纪", "HERO_SKINS": "英雄皮肤",
    ]

    public static func setName(_ set: String?) -> String {
        guard let set, !set.isEmpty else { return "" }
        if let name = setNames[set] { return name }
        return set
    }

    /// 把系列代码转成展示名：已收录中文名的用中文，否则原样显示代码（新的未知系列不乱翻译）
    public static func setDisplayName(_ set: String?) -> String {
        guard let set, !set.isEmpty else { return "" }
        return setNames[set] ?? set
    }
}

/// 卡牌数据库：按 CardID / dbfId / 名称查询卡牌，并把 Power.log 中的 CardID 映射为中文名称与费用。
/// 支持运行时热更新：`shared` 是一层稳定外壳，内部存储可整体替换（`reloadFromDisk()` / `replace(with:)`）。
public struct RelatedPoolResult: Sendable {
    public let cards: [CardInfo]
    public let hidden: Int
}

public final class CardDB: @unchecked Sendable {
    public enum Source: String, Sendable {
        case bundled      // 随包内置
        case downloaded   // 下载更新后的覆盖文件
        case custom       // 内存构造（测试 / 特殊用途）
    }

    public struct Info: Sendable {
        public let cardCount: Int
        public let source: Source
        public let updatedAt: Date?
        public let location: String?
        /// 自动推断 / 补充的衍生关系条数（父卡 → 衍生牌）
        public let relationCount: Int
        public let relationOverrideApplied: Bool
        /// 当前采用的标准模式系列白名单（来自内置默认值或 standard_sets.json）
        public let standardSets: Set<String>
        /// 当前采用的狂野环境系列白名单
        public let wildSets: Set<String>
        /// 当前采用的竞技场赛季系列白名单
        public let arenaSets: Set<String>
        /// 三套环境数据的完整快照（含赛季/更新时间）
        public let formatPools: FormatPools

        public var sourceText: String {
            switch source {
            case .bundled: return "随包内置"
            case .downloaded: return "已下载更新"
            case .custom: return "内存加载"
            }
        }
    }

    private struct Storage {
        let byID: [String: CardInfo]
        let byDbf: [Int: CardInfo]
        let byName: [String: CardInfo]
        let relations: CardRelations
        let info: Info
        let standardSets: Set<String>
        let wildSets: Set<String>
        let arenaSets: Set<String>
        var poolCache: [String: [CardInfo]] = [:]
    }

    private let lock = NSLock()
    private var storage: Storage

    /// 全局共享数据库（启动时优先读取 `overrideDirectory/cards_zhCN.json`，否则用随包内置数据）
    public static let shared: CardDB = CardDB.loadBest()

    /// 可覆盖数据目录：`cards_zhCN.json`（更新后的完整卡牌库）与 `card_relations.json`（人工补充/排除的衍生关系）
    public static var overrideDirectory: URL = {
        StoneDeckStorage.directory.appendingPathComponent("cards", isDirectory: true)
    }()

    public static var overrideCardsURL: URL { overrideDirectory.appendingPathComponent("cards_zhCN.json") }
    public static var overrideRelationsURL: URL { overrideDirectory.appendingPathComponent("card_relations.json") }

    // MARK: - Init

    public init(cards: [CardInfo]) {
        self.storage = Self.makeStorage(cards: cards, source: .custom, updatedAt: nil, location: nil, relationOverride: nil, formatPools: nil)
    }

    public init(cards: [CardInfo], formatPools: FormatPools) {
        self.storage = Self.makeStorage(cards: cards, source: .custom, updatedAt: nil, location: nil, relationOverride: nil, formatPools: formatPools)
    }

    private init(storage: Storage) {
        self.storage = storage
    }

    private static func makeStorage(cards: [CardInfo], source: Source, updatedAt: Date?, location: String?, relationOverride: CardRelationOverride?, formatPools: FormatPools?) -> Storage {
        var idMap: [String: CardInfo] = [:]
        var dbfMap: [Int: CardInfo] = [:]
        var nameMap: [String: CardInfo] = [:]
        var nameScore: [String: Int] = [:]
        idMap.reserveCapacity(cards.count)
        dbfMap.reserveCapacity(cards.count)

        for card in cards {
            idMap[card.id] = card
            if let dbf = card.dbfId { dbfMap[dbf] = card }

            let key = CardDB.normalizeName(card.name)
            guard !key.isEmpty else { continue }
            var score = 0
            if card.collectible == true { score += 100 }
            switch card.set {
            case "CORE": score += 30
            case "CORE_HIDDEN": score += 24
            case "VANILLA": score += 0
            default: score += 10
            }
            if let t = card.type, ["MINION", "SPELL", "WEAPON", "LOCATION"].contains(t) { score += 5 }
            if card.cost != nil { score += 3 }
            // 英雄/皮肤同名时优先级最低
            if card.type == "HERO" || card.type == "HERO_POWER" { score -= 50 }
            if (nameScore[key] ?? Int.min) <= score {
                nameScore[key] = score
                nameMap[key] = card
            }
        }

        let relations = CardRelations(cards: cards, override: relationOverride)
        let pools = formatPools ?? FormatPoolStore.loadPools()
        let sets = pools.standard.normalizedSets
        let wildSets = pools.wild.normalizedSets
        let arenaSets = pools.arena.normalizedSets
        let info = Info(
            cardCount: cards.count,
            source: source,
            updatedAt: updatedAt,
            location: location,
            relationCount: relations.edgeCount,
            relationOverrideApplied: relationOverride != nil,
            standardSets: sets,
            wildSets: wildSets,
            arenaSets: arenaSets,
            formatPools: pools
        )
        return Storage(
            byID: idMap, byDbf: dbfMap, byName: nameMap, relations: relations, info: info,
            standardSets: sets, wildSets: wildSets, arenaSets: arenaSets
        )
    }

    // MARK: - Loading

    private static func bundledURL() -> URL? {
        if let url = BundledResource.url(forResource: "cards_zhCN", withExtension: "json") { return url }
        // 兜底：工作目录下的资源（方便在未打包环境运行）
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/cards_zhCN.json")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    public static func loadRelationsOverride(at url: URL) -> CardRelationOverride? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CardRelationOverride.self, from: data)
    }

    private static func bundledRelationsURL() -> URL? {
        if let url = BundledResource.url(forResource: "card_relations", withExtension: "json") { return url }
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/card_relations.json")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    /// 随包的基础修正 + 用户手工覆盖；用户的 extra/exclude 与基础修正合并。
    private static func mergedRelationOverride(user: CardRelationOverride?) -> CardRelationOverride? {
        let bundled = bundledRelationsURL().flatMap { loadRelationsOverride(at: $0) }
        guard let bundled else { return user }
        guard let user else { return bundled }
        func merge(_ a: [String: [String]]?, _ b: [String: [String]]?) -> [String: [String]]? {
            var out = a ?? [:]
            for (key, values) in b ?? [:] { out[key, default: []].append(contentsOf: values) }
            return out.mapValues { Array(Set($0)) }
        }
        return CardRelationOverride(
            extra: merge(bundled.extra, user.extra),
            exclude: merge(bundled.exclude, user.exclude)
        )
    }

    /// 读取一个覆盖/自定义卡牌 JSON（例如下载更新的卡牌库或测试用临时文件），同时可选并入衍生关系覆盖文件。
    public static func loadOverride(cardsURL: URL, relationsURL: URL? = nil) -> CardDB? {
        guard let data = try? Data(contentsOf: cardsURL),
              let cards = try? JSONDecoder().decode([CardInfo].self, from: data),
              !cards.isEmpty else { return nil }
        let attrs = try? FileManager.default.attributesOfItem(atPath: cardsURL.path)
        let override = mergedRelationOverride(user: relationsURL.flatMap { loadRelationsOverride(at: $0) })
        let storage = makeStorage(cards: cards, source: .downloaded, updatedAt: attrs?[.modificationDate] as? Date, location: cardsURL.path, relationOverride: override, formatPools: nil)
        return CardDB(storage: storage)
    }

    private static func loadBest() -> CardDB {
        if let db = loadOverride(cardsURL: overrideCardsURL, relationsURL: overrideRelationsURL) { return db }
        if let url = bundledURL(), let data = try? Data(contentsOf: url),
           let cards = try? JSONDecoder().decode([CardInfo].self, from: data), !cards.isEmpty {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let override = mergedRelationOverride(user: loadRelationsOverride(at: overrideRelationsURL))
            let storage = makeStorage(cards: cards, source: .bundled, updatedAt: attrs?[.modificationDate] as? Date, location: url.path, relationOverride: override, formatPools: nil)
            return CardDB(storage: storage)
        }
        return CardDB(cards: [])
    }

    public static func loadBundled() -> CardDB {
        guard let url = bundledURL(), let data = try? Data(contentsOf: url),
              let cards = try? JSONDecoder().decode([CardInfo].self, from: data) else {
            return CardDB(cards: [])
        }
        return CardDB(cards: cards)
    }

    public static func load(url: URL) throws -> CardDB {
        let data = try Data(contentsOf: url)
        let cards = try JSONDecoder().decode([CardInfo].self, from: data)
        return CardDB(cards: cards)
    }

    // MARK: - Runtime replacement / reload

    /// 用另一份数据库整体替换当前内容；持有 `CardDB.shared` 的所有调用方立即看到新数据。
    public func replace(with other: CardDB) {
        let incoming = other.lock.withLock { other.storage }
        lock.withLock {
            storage = incoming
            storage.poolCache.removeAll()
        }
    }

    /// 重新读取覆盖目录（`cards_zhCN.json` 不存在或损坏时回到随包内置库），并重新合并 `card_relations.json`。
    @discardableResult
    public func reloadFromDisk() -> CardDB.Info {
        let fresh = CardDB.loadBest()
        replace(with: fresh)
        return fresh.info()
    }

    // MARK: - Queries

    public var count: Int { lock.withLock { storage.byID.count } }

    public func battlegroundsPool() -> [CardInfo] {
        let cards = lock.withLock { storage.byID }
        return cards.values.filter {
            ($0.isBattlegroundsPoolMinion == true || $0.isBattlegroundsPoolSpell == true)
                && (1...7).contains($0.techLevel ?? 0)
        }.sorted {
            ($0.techLevel ?? 0, $0.name, $0.id) < ($1.techLevel ?? 0, $1.name, $1.id)
        }
    }

    public func card(id: String) -> CardInfo? { lock.withLock { storage.byID[id] } }
    public func card(dbfId: Int) -> CardInfo? { lock.withLock { storage.byDbf[dbfId] } }
    public func find(byName raw: String) -> CardInfo? { lock.withLock { storage.byName[CardDB.normalizeName(raw)] } }

    /// 供屏幕 OCR 做卡名回退匹配：去重后的可收藏卡牌中文名。
    public func collectibleCardNames() -> [String] {
        lock.withLock {
            Set(storage.byID.values.compactMap { $0.collectible == true ? $0.name : nil }).sorted()
        }
    }

    /// 构筑组牌器的卡池：按职业、标准/狂野与关键字搜索过滤可收藏卡牌。
    public func collectibleCards(
        heroClass: HeroClass,
        standardOnly: Bool = false,
        wildOnly: Bool = false,
        query: String = ""
    ) -> [CardInfo] {
        lock.withLock {
            let cards = Array(storage.byID.values)
            let sets = standardOnly ? storage.standardSets : storage.wildSets
            let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let cacheKey = "\(heroClass.rawValue)|\(standardOnly)|\(wildOnly)|\(needle)"
            if let cached = storage.poolCache[cacheKey] { return cached }
            let filtered = cards.filter { card in
                guard card.collectible == true else { return false }
                let type = (card.type ?? "").uppercased()
                guard ["MINION", "SPELL", "WEAPON", "LOCATION"].contains(type) else { return false }
                if heroClass != .neutral {
                    let names = card.classNames.map { $0.uppercased() }
                    if !names.isEmpty, !names.contains(heroClass.rawValue), !names.contains("NEUTRAL") { return false }
                }
                if standardOnly || wildOnly,
                   !StandardRotation.isStandard(set: card.set, in: sets) { return false }
                if !needle.isEmpty,
                   !card.name.localizedCaseInsensitiveContains(needle),
                   !card.plainText.localizedCaseInsensitiveContains(needle) { return false }
                return true
            }.sorted {
                let ac = $0.cost ?? 99
                let bc = $1.cost ?? 99
                if ac != bc { return ac < bc }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            // 同名复刻（如 CORE 与扩展各一份）在组牌器只展示一次，避免同一张卡
            // 被当成两种卡分别加到 4 张；实际卡牌身份仍用选中的那一份。
            // 用 Set 做 O(n) 去重（之前逐项 contains 在每次切页都会 O(n²) 卡主线程）。
            var seen = Set<String>()
            seen.reserveCapacity(filtered.count)
            let result = filtered.filter {
                seen.insert(CardDB.normalizeName($0.name)).inserted
            }
            if storage.poolCache.count >= 48 { storage.poolCache.removeAll(keepingCapacity: true) }
            storage.poolCache[cacheKey] = result
            return result
        }
    }

    public var relations: CardRelations { lock.withLock { storage.relations } }
    public func info() -> Info { lock.withLock { storage.info } }

    /// 某张卡牌的衍生牌（它会生成 / 召唤 / 变形出的牌），已去重并按费用排序。
    /// `standardOnly` / `wildOnly` / `arenaOnly` 分别按三套环境数据筛选：
    /// - 同名衍生令牌有该环境合法的版本时换用该版本；
    /// - 父卡本身是该环境合法牌时，它生成的令牌都保留；
    /// - 父卡不在该环境时，只保留该环境 / 通用令牌系列的衍生牌（隐藏数量见 `hiddenDerivedCount`）。
    public func derivedCards(of cardID: String, standardOnly: Bool = false, arenaOnly: Bool = false, wildOnly: Bool = false) -> [CardInfo] {
        let (rels, byID, pools) = lock.withLock { (storage.relations, storage.byID, storage.info.formatPools) }
        let filtered = standardOnly || arenaOnly || wildOnly
        let parentAllowed = Self.passesFormatFilter(
            set: byID[cardID]?.set, standardOnly: standardOnly, arenaOnly: arenaOnly,
            wildOnly: wildOnly, pools: pools
        )
        var picked: [CardInfo] = []
        for cid in rels.derivedIDs(of: cardID) {
            guard let card = byID[cid] else { continue }
            if !filtered {
                picked.append(card)
                continue
            }
            let isToken = card.collectible != true
            // 同名令牌换用该环境合法的版本
            if let alt = rels.variantsByName[card.name]?.compactMap({ byID[$0] }).first(where: {
                Self.passesFormatFilter(set: $0.set, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly, pools: pools)
            }) {
                picked.append(alt)
                continue
            }
            if Self.passesFormatFilter(set: card.set, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly, pools: pools) {
                picked.append(card)
            } else if isToken, parentAllowed || CardRelations.universalTokenSets.contains((card.set ?? "").uppercased()) {
                // 令牌随该环境的父卡可用；或属于通用令牌系列
                picked.append(card)
            }
        }
        var seen = Set<String>()
        return picked.filter { seen.insert(CardDB.normalizeName($0.name)).inserted }
    }

    /// 由卡牌文本推断的“发现 / 随机获取 / 抽取”候选池（例如“发现一张自然法术牌”→ 所有自然法术）。
    /// 只收录可收藏、可打出类型、非冒险/战棋专属的卡牌，并按卡名去重。
    /// `standardOnly` / `wildOnly` / `arenaOnly` 分别按三套环境数据筛选。
    public func relatedPool(of cardID: String, standardOnly: Bool = false, arenaOnly: Bool = false, wildOnly: Bool = false) -> RelatedPoolResult {
        let (byID, sets, wildSets, arenaSets, arenaBalance) = lock.withLock {
            (storage.byID, storage.standardSets, storage.wildSets, storage.arenaSets, storage.info.formatPools.arena.balance)
        }
        guard let source = byID[cardID] else { return RelatedPoolResult(cards: [], hidden: 0) }
        let queries = CardEffectSemantics.discoveryQueries(from: source.plainText)
        guard !queries.isEmpty else { return RelatedPoolResult(cards: [], hidden: 0) }
        let sourceClasses = Set(source.classNames.map { $0.uppercased() })

        var allNames = Set<String>()
        var allowedNames = Set<String>()
        var chosen: [String: CardInfo] = [:]

        for card in byID.values {
            guard card.collectible == true, card.id != cardID, CardRelations.isParentCandidate(card) else { continue }
            guard queries.contains(where: {
                CardEffectSemantics.matches(card, query: $0, sourceClasses: sourceClasses)
            }) else { continue }
            let key = CardDB.normalizeName(card.name)
            guard !key.isEmpty else { continue }
            allNames.insert(key)
            if standardOnly && !StandardRotation.isStandard(set: card.set, in: sets) { continue }
            if arenaOnly && !ArenaRotation.isArena(set: card.set, in: arenaSets) { continue }
            if wildOnly && !wildSets.contains((card.set ?? "").uppercased()) { continue }
            if arenaOnly, let arenaBalance,
               !arenaBalance.isAllowed(cardID: card.id, sourceClasses: sourceClasses) { continue }
            allowedNames.insert(key)
            if let old = chosen[key] {
                if poolRepresentativeScore(card) > poolRepresentativeScore(old) { chosen[key] = card }
            } else {
                chosen[key] = card
            }
        }

        let cards = chosen.values.sorted { lhs, rhs in
            if (lhs.cost ?? 0) != (rhs.cost ?? 0) { return (lhs.cost ?? 0) < (rhs.cost ?? 0) }
            return lhs.name < rhs.name
        }
        let hidden = (standardOnly || arenaOnly || wildOnly) ? max(0, allNames.count - allowedNames.count) : 0
        return RelatedPoolResult(cards: cards, hidden: hidden)
    }

    /// 共享 token 词条的联动组：例如所有提到/就是“淤泥桶”的牌。
    /// 组内任意一张悬浮时，其余成员都双向联动；也包含该 token 的生成来源。
    public func linkGroup(for cardID: String) -> Set<String> {
        let (relations, byID) = lock.withLock { (storage.relations, storage.byID) }
        guard let card = byID[cardID] else { return [] }
        var tokens = Set<String>()
        if card.collectible != true, CardRelations.isTokenCandidate(card) {
            tokens.insert(cardID)
        }
        for tokenID in relations.derivedIDs(of: cardID) {
            tokens.insert(tokenID)
        }
        var group = tokens
        for tokenID in tokens {
            group.formUnion(relations.generatorIDs(of: tokenID))
            group.insert(relations.canonicalID(for: tokenID))
        }
        group.insert(cardID)
        return group
    }

    private func poolRepresentativeScore(_ card: CardInfo) -> Int {
        let setRank: Int
        switch (card.set ?? "").uppercased() {
        case "CORE": setRank = 3
        case "EVENT": setRank = 2
        case "VANILLA", "LEGACY", "EXPERT1": setRank = 1
        default: setRank = 0
        }
        return setRank * 1000 + (100 - (card.cost ?? 99))
    }

    /// 某个职业可用的奥秘牌（用于奥秘助手候选）。
    /// `standardOnly` / `wildOnly` / `arenaOnly` 分别按三套环境数据筛选，按费用、名称排序。
    public func secretCards(for heroClass: HeroClass, standardOnly: Bool = false, arenaOnly: Bool = false, wildOnly: Bool = false) -> [CardInfo] {
        let (byID, sets, wildSets, arenaSets, arenaBalance) = lock.withLock {
            (storage.byID, storage.standardSets, storage.wildSets, storage.arenaSets, storage.info.formatPools.arena.balance)
        }
        let raw = heroClass.rawValue.uppercased()
        return byID.values.filter { card in
            guard card.isSecret else { return false }
            let owns = (card.cardClass ?? "").uppercased() == raw
                || (card.classes ?? []).contains { $0.uppercased() == raw }
            guard owns else { return false }
            if standardOnly && !StandardRotation.isStandard(set: card.set, in: sets) { return false }
            if arenaOnly && !ArenaRotation.isArena(set: card.set, in: arenaSets) { return false }
            if wildOnly && !wildSets.contains((card.set ?? "").uppercased()) { return false }
            if arenaOnly, let arenaBalance,
               !arenaBalance.isAllowed(cardID: card.id, sourceClasses: [raw]) { return false }
            return true
        }.sorted { lhs, rhs in
            let lc = lhs.cost ?? 0, rc = rhs.cost ?? 0
            if lc != rc { return lc < rc }
            return lhs.name < rhs.name
        }
    }

    /// 能生成 / 召唤 / 变形出这张卡的卡牌（令牌反查；同名衍生牌会归并到正规卡牌）。
    /// 按所选环境筛选合法的来源卡。
    public func generatorCards(of cardID: String, standardOnly: Bool = false, arenaOnly: Bool = false, wildOnly: Bool = false) -> [CardInfo] {
        let (rels, byID, pools) = lock.withLock { (storage.relations, storage.byID, storage.info.formatPools) }
        let cards = rels.generatorIDs(of: cardID).compactMap { byID[$0] }
        guard standardOnly || arenaOnly || wildOnly else { return cards }
        return cards.filter {
            Self.passesFormatFilter(set: $0.set, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly, pools: pools)
        }
    }

    /// 按环境筛选后被隐藏的衍生牌数量（不含被同名版本替换的）。
    public func hiddenDerivedCount(of cardID: String, standardOnly: Bool, arenaOnly: Bool = false, wildOnly: Bool = false) -> Int {
        guard standardOnly || arenaOnly || wildOnly else { return 0 }
        let all = derivedCards(of: cardID, standardOnly: false)
        let shown = derivedCards(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly)
        return max(0, all.count - shown.count)
    }

    /// 按环境筛选后被隐藏的生成来源数量。
    public func hiddenGeneratorCount(of cardID: String, standardOnly: Bool, arenaOnly: Bool = false, wildOnly: Bool = false) -> Int {
        guard standardOnly || arenaOnly || wildOnly else { return 0 }
        let all = generatorCards(of: cardID, standardOnly: false)
        let shown = generatorCards(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly)
        return max(0, all.count - shown.count)
    }

    public func displayName(for id: String?) -> String {
        guard let id, !id.isEmpty else { return "未知卡牌" }
        if let name = lock.withLock({ storage.byID[id]?.name }), !name.isEmpty { return name }
        return id
    }

    public func cost(for id: String?) -> Int {
        guard let id else { return 0 }
        return lock.withLock { storage.byID[id]?.cost } ?? 0
    }

    /// 有效稀有度：先取卡牌自身 rarity；衍生牌（如 TIME_020t1 塞纳留斯之斧）rarity 为空但
    /// HearthstoneJSON 标了 `elite: true`（游戏内传说框），按 LEGENDARY 处理，用于黄星与费用块配色。
    public func effectiveRarity(for id: String?) -> String? {
        guard let id, !id.isEmpty else { return nil }
        return lock.withLock {
            guard let info = storage.byID[id] else { return nil }
            if let r = info.rarity, !r.isEmpty, r != "NONE" { return r }
            if info.elite == true { return "LEGENDARY" }
            return nil
        }
    }

    public func heroClass(forCardID id: String?) -> HeroClass? {
        guard let id else { return nil }
        if let c = card(id: id) {
            if let hc = c.heroClass { return hc }
            if c.type == "HERO" || c.type == "HERO_POWER" {
                // 部分皮肤卡没有 cardClass，用名字/ID 前缀回退
                return HeroClass.fallbackFromCardID(id)
            }
        }
        return HeroClass.fallbackFromCardID(id)
    }

    /// 为某个职业找一个可用于生成 deckstring 的英雄 DBF ID。
    /// 优先标准系列合法、可收藏、DBF ID 较小的英雄。
    public func defaultHeroDbfId(for heroClass: HeroClass, standardOnly: Bool = false) -> Int? {
        guard heroClass != .neutral else { return nil }
        let (cards, sets) = lock.withLock { (Array(storage.byID.values), storage.standardSets) }
        let candidates = cards.filter { card in
            guard (card.type ?? "").uppercased() == "HERO", let dbf = card.dbfId else { return false }
            guard self.heroClass(forCardID: card.id) == heroClass else { return false }
            if standardOnly, !StandardRotation.isStandard(set: card.set, in: sets) { return false }
            return dbf > 0
        }
        return candidates.sorted { a, b in
            let ac = a.collectible == true ? 0 : 1
            let bc = b.collectible == true ? 0 : 1
            if ac != bc { return ac < bc }
            return (a.dbfId ?? Int.max) < (b.dbfId ?? Int.max)
        }.first?.dbfId
    }

    public static func normalizeName(_ raw: String) -> String {
        let lowered = raw.lowercased()
        var out = String.UnicodeScalarView()
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                out.append(scalar)
            }
        }
        return String(out)
    }

    private static func passesFormatFilter(
        set: String?, standardOnly: Bool, arenaOnly: Bool, wildOnly: Bool, pools: FormatPools
    ) -> Bool {
        guard standardOnly || arenaOnly || wildOnly else { return true }
        guard let set = set?.uppercased(), !set.isEmpty else { return false }
        if standardOnly && !pools.standard.normalizedSets.contains(set) { return false }
        if arenaOnly && !pools.arena.normalizedSets.contains(set) { return false }
        if wildOnly && !pools.wild.normalizedSets.contains(set) { return false }
        return true
    }
}

extension HeroClass {
    /// 卡牌数据缺失时的兜底：HERO_01 战士，HERO_02 萨满……（仅用于皮肤/英雄牌）
    static func fallbackFromCardID(_ id: String) -> HeroClass? {
        let up = id.uppercased()
        guard up.contains("HERO_") else { return nil }
        if up.contains("HERO_01") { return .warrior }
        if up.contains("HERO_02") { return .shaman }
        if up.contains("HERO_03") { return .rogue }
        if up.contains("HERO_04") { return .paladin }
        if up.contains("HERO_05") { return .hunter }
        if up.contains("HERO_06") { return .druid }
        if up.contains("HERO_07") { return .warlock }
        if up.contains("HERO_08") { return .mage }
        if up.contains("HERO_09") { return .priest }
        if up.contains("HERO_10") || up.contains("HERO_11") { return .demonHunter }
        if up.contains("HERO_12") { return .deathKnight }
        if up.contains("HERO_13") { return .deathKnight }
        return nil
    }
}
