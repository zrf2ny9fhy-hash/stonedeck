import Foundation

/// 从卡牌文本推断「发现 / 随机获取 / 抽取 ... 某类牌」的候选池描述。
/// 例如“发现一张自然法术牌”会得到“法术 + 自然派系”的筛选条件。
public struct CardDiscoveryQuery: Equatable, Sendable {
    public var types: Set<String> = []
    public var races: Set<String> = []
    public var schools: Set<String> = []
    public var mechanics: Set<String> = []
    public var classes: Set<String> = []
    public var otherClass = false
    /// 文本明确写了「任意职业」时不按来源职业收窄。
    public var anyClass = false
    public var cost: Int?
    public var rarity: String?

    public var isEmpty: Bool {
        types.isEmpty && races.isEmpty && schools.isEmpty && mechanics.isEmpty
            && classes.isEmpty && !otherClass && !anyClass && cost == nil && rarity == nil
    }

    public init() {}

    public var signature: String {
        [
            types.sorted().joined(separator: ","),
            races.sorted().joined(separator: ","),
            schools.sorted().joined(separator: ","),
            mechanics.sorted().joined(separator: ","),
            classes.sorted().joined(separator: ","),
            otherClass ? "1" : "0",
            anyClass ? "1" : "0",
            cost.map(String.init) ?? "",
            rarity ?? "",
        ].joined(separator: "|")
    }
}

/// 单向卡牌影响：这张牌会影响某一类牌（例如“所有法术的法力值消耗增加”）。
/// 目标是单向的：只从来源牌指向目标牌，不反过来。
public struct CardLinkOneWay: Sendable, Equatable {
    public let query: CardDiscoveryQuery
    public let side: CardLinkSideRule

    public init(query: CardDiscoveryQuery, side: CardLinkSideRule) {
        self.query = query
        self.side = side
    }
}

public enum CardLinkSideRule: String, Sendable, Hashable {
    case both
    case sourceOwner
    case opponent
}

public enum CardEffectSemantics {
    private static let triggers = ["随机获得", "随机获取", "随机将", "随机施放", "发现", "获取", "抽"]

    private static let typeTokens: [(String, String)] = [
        ("随从", "MINION"), ("法术", "SPELL"), ("武器", "WEAPON"),
        ("地标", "LOCATION"), ("英雄牌", "HERO"),
    ]

    private static let schoolTokens: [(String, String)] = [
        ("自然", "NATURE"), ("火焰", "FIRE"), ("冰霜", "FROST"), ("奥术", "ARCANE"),
        ("暗影", "SHADOW"), ("神圣", "HOLY"), ("邪能", "FEL"),
    ]

    private static let raceTokens: [(String, String)] = [
        ("鱼人", "MURLOC"), ("海盗", "PIRATE"), ("野兽", "BEAST"), ("恶魔", "DEMON"),
        ("机械", "MECHANICAL"), ("元素", "ELEMENTAL"), ("图腾", "TOTEM"), ("龙", "DRAGON"),
        ("亡灵", "UNDEAD"), ("纳迦", "NAGA"), ("野猪人", "QUILBOAR"),
    ]

    private static let mechanicTokens: [(String, String)] = [
        ("战吼", "BATTLECRY"), ("亡语", "DEATHRATTLE"), ("嘲讽", "TAUNT"),
        ("圣盾", "DIVINE_SHIELD"), ("突袭", "RUSH"), ("冲锋", "CHARGE"),
        ("风怒", "WINDFURY"), ("潜行", "STEALTH"), ("吸血", "LIFESTEAL"),
        ("剧毒", "POISONOUS"), ("复生", "REBORN"), ("流放", "OUTCAST"),
        ("连击", "COMBO"), ("奥秘", "SECRET"), ("过载", "OVERLOAD"),
        ("快枪", "QUICKDRAW"), ("锻造", "FORGE"), ("双生", "TWINSPELL"),
        ("可交易", "TRADEABLE"), ("交易", "TRADEABLE"), ("激怒", "ENRAGE"),
        ("暴怒", "FRENZY"), ("注能", "INFUSE"), ("休眠", "DORMANT"),
    ]

    private static let classTokens: [(String, String)] = [
        ("恶魔猎手", "DEMONHUNTER"), ("死亡骑士", "DEATHKNIGHT"), ("圣骑士", "PALADIN"),
        ("德鲁伊", "DRUID"), ("潜行者", "ROGUE"), ("术士", "WARLOCK"),
        ("法师", "MAGE"), ("猎人", "HUNTER"), ("牧师", "PRIEST"),
        ("萨满", "SHAMAN"), ("战士", "WARRIOR"),
    ]

    private static let rarityTokens: [(String, String)] = [
        ("传说", "LEGENDARY"), ("史诗", "EPIC"), ("稀有", "RARE"), ("普通", "COMMON"),
    ]

    private static let bottomVerbs = ["置于", "置入", "移至", "移到", "洗入", "放入"]

    /// 从一条卡牌文本中提取所有“发现/获取/抽到某类牌”的候选池查询。
    public static func discoveryQueries(from rawText: String) -> [CardDiscoveryQuery] {
        let text = stripWhitespace(CardText.stripMarkup(rawText))
        let sentences = text.split(whereSeparator: { "。；;".contains($0) }).map(String.init)
        var result: [CardDiscoveryQuery] = []
        for sentence in sentences {
            for trigger in triggers {
                var searchStart = sentence.startIndex
                while let range = sentence.range(of: trigger, range: searchStart..<sentence.endIndex) {
                    let tail = String(sentence[range.upperBound...])
                    if let query = parseQuery(from: tail), !query.isEmpty {
                        result.append(query)
                    }
                    searchStart = range.upperBound
                }
            }
        }
        var seen = Set<String>()
        return result.filter { seen.insert($0.signature).inserted }
    }

    /// 某张牌是否会把目标牌放到牌库底（“置于/置入/移至/……牌库底”在同一句里）。
    public static func isBottomDeckPlacement(_ rawText: String) -> Bool {
        let text = stripWhitespace(CardText.stripMarkup(rawText))
        let sentences = text.split(whereSeparator: { "。；;".contains($0) }).map(String.init)
        for sentence in sentences {
            guard let bottom = sentence.range(of: "牌库底") else { continue }
            for verb in bottomVerbs {
                if let v = sentence.range(of: verb), v.upperBound <= bottom.lowerBound {
                    return true
                }
            }
        }
        return false
    }

    /// 是否影响整场对战。
    public static func hasWholeGameEffect(_ rawText: String) -> Bool {
        let text = CardText.stripMarkup(rawText)
        if text.contains("本局对战") || text.contains("整局对战") || text.contains("整场对战") {
            return true
        }
        // 永久替换/强化英雄技能（如“灵魂献祭”：你的英雄技能变为坍缩之星）也影响整局。
        let replacesHeroPower = text.contains("英雄技能变为")
            || text.contains("英雄技能改为")
            || text.contains("英雄技能替换为")
            || text.contains("英雄技能替换成")
        // 弃明投暗这类「英雄技能 + 其他卡牌一起永久替换」的效果。
        let replacesHeroPowerAndCards = text.contains("将你的英雄技能")
            && (text.contains("卡牌替换成") || text.contains("卡牌替换为"))
        if (replacesHeroPower || replacesHeroPowerAndCards),
           !text.contains("本回合"), !text.contains("本回合中"),
           !text.contains("直到回合结束"), !text.contains("直到你的下个回合") {
            return true
        }
        // 伊莉达·寻罪（恶魔猎手 4/7/7）：把牌库送入虚空，并在之后每个回合开始取回牌；
        // 它不会写「本局对战」，但同样是持续整局的全局效果。
        if text.contains("从虚空中获取")
            && (text.contains("回合开始时") || text.contains("每回合")) {
            return true
        }
        return false
    }

    // MARK: - Query parsing

    private static func parseQuery(from text: String) -> CardDiscoveryQuery? {
        var query = CardDiscoveryQuery()
        var classText = text
        for (token, code) in classTokens where classText.contains(token) {
            query.classes.insert(code)
            classText = classText.replacingOccurrences(of: token, with: "")
        }
        if text.contains("另一职业") { query.otherClass = true }
        if text.contains("任意职业") { query.anyClass = true }

        for (token, code) in typeTokens where text.contains(token) {
            query.types.insert(code)
        }
        for (token, code) in schoolTokens where text.contains(token) {
            query.schools.insert(code)
        }
        // 先移除职业词再识别种族，避免「恶魔猎手」误触发「恶魔」。
        for (token, code) in raceTokens where classText.contains(token) {
            query.races.insert(code)
        }
        for (token, code) in mechanicTokens where text.contains(token) {
            query.mechanics.insert(code)
        }
        for (token, code) in rarityTokens where text.contains(token) {
            query.rarity = code
            break
        }
        if let cost = parseCost(in: text) { query.cost = cost }
        return query
    }

    private static func parseCost(in text: String) -> Int? {
        for marker in ["法力值消耗为", "消耗为"] {
            guard let range = text.range(of: marker) else { continue }
            var digits = ""
            for ch in text[range.upperBound...] {
                if ch.isNumber {
                    digits.append(ch)
                } else if digits.isEmpty && (ch == "（" || ch == "(") {
                    continue
                } else if digits.isEmpty && ch == " " {
                    continue
                } else {
                    break
                }
            }
            if let value = Int(digits), value >= 0 { return value }
        }
        return nil
    }

    private static func stripWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines).joined()
    }

    /// 解析“所有/你的/对手的法术/随从/武器...的法力值消耗增加/减少”这类整场费用光环。
    /// 只识别全局费用修改；把“发现一张自然法术牌，其法力值消耗减少（2）点”这种单卡减费排除掉。
    public static func costModifierLinks(from rawText: String) -> [CardLinkOneWay] {
        let text = stripWhitespace(CardText.stripMarkup(rawText))
        let sentences = text.split(whereSeparator: { "。；;".contains($0) }).map(String.init)
        var result: [CardLinkOneWay] = []
        for sentence in sentences {
            guard sentence.contains("法力值消耗增加") || sentence.contains("法力值消耗减少") else { continue }
            guard let costRange = sentence.range(of: "法力值消耗") else { continue }
            var prefix = String(sentence[..<costRange.lowerBound])
            guard !prefix.contains("下一张"), !prefix.contains("下一个"),
                  !prefix.contains("其"), !prefix.contains("该牌"), !prefix.contains("本牌") else { continue }
            let side: CardLinkSideRule
            if prefix.contains("所有") {
                side = .both
            } else if prefix.contains("对手") || prefix.contains("敌方") {
                side = .opponent
            } else if prefix.contains("你的") {
                side = .sourceOwner
            } else {
                continue
            }
            for token in ["所有", "你的", "对手的", "敌方的", "对手", "敌方"] {
                prefix = prefix.replacingOccurrences(of: token, with: "")
            }
            if prefix.hasSuffix("的") { prefix.removeLast() }
            if let colon = prefix.lastIndex(of: "："), colon < prefix.endIndex {
                prefix = String(prefix[prefix.index(after: colon)...])
            }
            guard let query = categoryQuery(from: prefix), !query.isEmpty else { continue }
            result.append(CardLinkOneWay(query: query, side: side))
        }
        var seen = Set<String>()
        return result.filter { seen.insert("\($0.side.rawValue)|\($0.query.signature)").inserted }
    }

    /// 仅解析卡牌类别（类型/法术派系/种族/机制/职业/费用/稀有度），不要求出现“发现/获取”等触发词。
    public static func categoryQuery(from rawText: String) -> CardDiscoveryQuery? {
        let text = stripWhitespace(CardText.stripMarkup(rawText))
        guard let query = parseQuery(from: text), !query.isEmpty else { return nil }
        return query
    }

    // MARK: - Candidate matching

    public static func matches(_ card: CardInfo, query: CardDiscoveryQuery, sourceClasses: Set<String>) -> Bool {
        if let cost = query.cost, card.cost != cost { return false }
        if let rarity = query.rarity, (card.rarity ?? "").uppercased() != rarity { return false }
        if !query.types.isEmpty {
            guard let type = card.type?.uppercased(), query.types.contains(type) else { return false }
        }
        if !query.schools.isEmpty {
            guard let school = card.spellSchool?.uppercased(), query.schools.contains(school) else { return false }
        }
        if !query.races.isEmpty {
            guard let race = card.race?.uppercased(), query.races.contains(race) else { return false }
        }
        if !query.mechanics.isEmpty {
            let mechanics = Set((card.mechanics ?? []).map { $0.uppercased() })
            guard query.mechanics.isSubset(of: mechanics) else { return false }
        }
        let cardClasses = Set(card.classNames.map { $0.uppercased() })
        if !query.classes.isEmpty, cardClasses.isDisjoint(with: query.classes) { return false }
        // 「发现一个奥秘」没有写职业/任意职业时，只发现来源职业的奥秘；
        // 例：猎人的泰坦锻造陷阱只能发现猎人奥秘，不是法师奥秘。
        if query.mechanics.contains("SECRET"), query.classes.isEmpty, !query.otherClass,
           !query.anyClass, !sourceClasses.isEmpty {
            let nonNeutral = cardClasses.subtracting(["NEUTRAL"])
            guard !nonNeutral.isEmpty, !nonNeutral.isDisjoint(with: sourceClasses) else { return false }
        }
        if query.otherClass {
            let nonNeutral = cardClasses.subtracting(["NEUTRAL"])
            guard !nonNeutral.isEmpty, nonNeutral.isDisjoint(with: sourceClasses) else { return false }
        }
        return true
    }
}
