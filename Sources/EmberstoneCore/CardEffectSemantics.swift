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
    public var cost: Int?
    public var rarity: String?

    public var isEmpty: Bool {
        types.isEmpty && races.isEmpty && schools.isEmpty && mechanics.isEmpty
            && classes.isEmpty && !otherClass && cost == nil && rarity == nil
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
            cost.map(String.init) ?? "",
            rarity ?? "",
        ].joined(separator: "|")
    }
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
        return text.contains("本局对战") || text.contains("整局对战") || text.contains("整场对战")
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
        if query.otherClass {
            let nonNeutral = cardClasses.subtracting(["NEUTRAL"])
            guard !nonNeutral.isEmpty, nonNeutral.isDisjoint(with: sourceClasses) else { return false }
        }
        return true
    }
}
