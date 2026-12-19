import Foundation

/// 人工补充 / 排除的衍生牌关系（`card_relations.json`，放在卡牌数据覆盖目录里）。
/// 版本更新出现新机制或想纠正某条自动推断时，不用改代码：
/// ```json
/// {
///   "extra":   { "父卡ID": ["衍生卡ID", "…"] },
///   "exclude": { "父卡ID": ["要剔除的衍生卡ID"] }
/// }
/// ```
public struct CardRelationOverride: Codable, Sendable, Equatable {
    public var extra: [String: [String]]?
    public var exclude: [String: [String]]?

    public init(extra: [String: [String]]? = nil, exclude: [String: [String]]? = nil) {
        self.extra = extra
        self.exclude = exclude
    }
}

/// 卡牌 → 衍生牌 / 生成来源 的关系图（悬停卡牌详情用）。
///
/// HearthstoneJSON 当前的 `cards.json` 并不带 `childIds`，所以关系由三条规则在加载时即时推断，
/// 每次更新卡牌库都会自动重建，新卡无需改代码：
/// 1. **ID 令牌规则**：非收藏卡 `X t…`（如 `TIME_020t1`、`CS2_101t`）是 `X` 的令牌/衍生形态；
/// 2. **卡名提及规则**：卡牌文本里点名了某张令牌（如「召唤三个…白银之手新兵」「获得一张幸运币」）；
///    令牌按名字归并（同名 8 个 `CS2_101t*` 只保留一个代表），过滤关键词 / 通用种族词等噪声名；
/// 3. **`childIds` 字段**（若数据源提供）与**同名重印归并**（`CORE_` / `VAN_` 复刻卡与原名卡共享衍生牌）；
/// 4. 最后合并 `CardRelationOverride`（extra / exclude）。
public struct CardRelations: Sendable {
    /// 父卡 ID → 衍生牌 ID 列表（令牌已归并到代表卡，按费用 / 名称排序）
    public let derivedByParent: [String: [String]]
    /// 令牌代表 ID → 能生成它的卡牌 ID 列表（按收藏卡优先、名称排序、同名去重）
    public let generatorsByCard: [String: [String]]
    /// 同名令牌变体 ID → 代表 ID（例如 `CS2_101t7` → `CS2_101t`）
    public let canonicalTokenID: [String: String]
    /// 令牌名 → 同名全部令牌变体 ID（代表卡在前），标准模式筛选时可从中换用「标准合法」的那个版本
    public let variantsByName: [String: [String]]

    public var edgeCount: Int { derivedByParent.values.reduce(0) { $0 + $1.count } }
    public var derivedParentCount: Int { derivedByParent.count }

    public func derivedIDs(of cardID: String) -> [String] { derivedByParent[cardID] ?? [] }

    public func generatorIDs(of cardID: String) -> [String] {
        let key = canonicalTokenID[cardID] ?? cardID
        return generatorsByCard[key] ?? []
    }

    public func canonicalID(for cardID: String) -> String { canonicalTokenID[cardID] ?? cardID }

    // MARK: - Rules

    static let playableTypes: Set<String> = ["MINION", "SPELL", "WEAPON", "LOCATION"]

    static let excludedSets: Set<String> = [
        "LETTUCE", "BATTLEGROUNDS", "TB", "HERO_SKINS", "CREDITS", "DEBUG", "SYSTEM",
        "BLIZZCON", "MISSIONS", "TUTORIAL",
    ]

    /// 单人冒险 / 谜题 / 乱斗的令牌命名空间：里面的「复活」「传说」「升级」等通用词不是真正的衍生牌
    static let excludedIDPrefixes: [String] = [
        "DALA_", "LOOTA_", "TB_", "LETL_", "BGS_", "BG", "GILA_", "BOTA_", "TRLA_",
        "Story_", "BOM_", "ULDA_", "ICCA_", "DRGA_",
    ]

    /// 关键词 / 通用词：即使存在同名令牌也不按「文本提及」建立衍生关系
    static let stopNames: Set<String> = [
        // 关键词
        "冲锋", "嘲讽", "圣盾", "风怒", "潜行", "冻结", "剧毒", "吸血", "亡语", "复生", "突袭", "激励",
        "抉择", "发现", "过载", "连击", "战吼", "光环", "免疫", "魔免", "扰魔", "法术伤害", "可交易",
        "锻造", "快枪", "交易", "回响", "休眠", "泰坦", "巨型", "注能", "探底", "沉没", "灌注", "星舰",
        "星舰组件", "磁力", "双生", "超杀", "激怒", "腐蚀", "祈求", "流放", "荣誉消灭", "暴怒", "复仇",
        // 通用名词 / 动作 / 种族
        "武器", "法术", "随从", "英雄", "手牌", "牌库", "战场", "攻击力", "生命值", "护甲", "伤害",
        "消灭", "召唤", "获得", "抽牌", "变形", "沉默", "爆牌", "奥秘", "任务", "任务线", "地标",
        "随从牌", "法术牌", "武器牌", "法力", "法力值", "水晶", "英雄技能", "套牌", "宇宙", "额外",
        "效果", "目标", "随机", "消耗", "减少", "增加", "复制", "置入", "洗入", "抽取", "弃掉", "摧毁",
        "移回", "补满", "刷新", "复原", "敌方", "友方", "所有", "一个", "两个", "三个", "其他", "相同",
        "不同", "本回合", "下回合", "下一张", "本局对战", "鱼人", "海盗", "野兽", "恶魔", "机械", "元素",
        "图腾", "龙", "亡灵", "纳迦", "野猪人",
        // 单人内容 / 通用动作噪声
        "复活", "黑暗", "夺取", "清场", "斩杀", "升级", "传说", "炉石", "融合", "诅咒", "镜像实体",
    ]

    /// 允许按名称提及建立关系的 2 字令牌名（其余 2 字名歧义太大，只在 3 字及以上启用）
    static let twoCharMentionable: Set<String> = [
        "树人", "小鬼", "香蕉", "绵羊", "野猪", "青蛙", "镜像", "骷髅", "炸弹", "蜡烛", "孢子", "火花",
        "甲虫", "雏龙", "迅猛龙", "古树", "小精灵", "僵尸", "蝗虫", "老鼠", "猎犬", "猎豹", "蝙蝠",
        "松鼠", "树苗", "植物", "触须", "蛛魔",
    ]

    private static let punctuation: Set<Character> = ["：", ":", "（", "(", "·", "、", "？", "?", "…", "！", "!", "，", ",", "。"]

    static func isExcludedID(_ id: String) -> Bool {
        excludedIDPrefixes.contains { id.hasPrefix($0) } || id.contains("Puzzle") || id.contains("_Puzzle")
    }

    static func isPlayable(_ c: CardInfo) -> Bool {
        guard let t = c.type else { return false }
        return playableTypes.contains(t)
    }

    /// 「通用令牌」系列：基础/经典里的令牌（如白银之手新兵 LEGACY）没有退环境概念，任何模式都可用
    static let universalTokenSets: Set<String> = ["LEGACY", "VANILLA", "EXPERT1", "CORE", "BASIC"]

    /// 能作为「父卡」（扫描文本 / 令牌模式 / 参与同名归并）的卡牌
    static func isParentCandidate(_ c: CardInfo) -> Bool {
        guard isPlayable(c), !isExcludedID(c.id), let set = c.set, !excludedSets.contains(set) else { return false }
        return true
    }

    /// 可能作为衍生牌（令牌）展示的卡牌：非收藏、可打出类型、多人内容、名字像一张具体卡牌
    static func isTokenCandidate(_ c: CardInfo) -> Bool {
        guard c.collectible != true, isPlayable(c), !isExcludedID(c.id) else { return false }
        if let set = c.set, excludedSets.contains(set) { return false }
        let name = c.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count >= 2, !stopNames.contains(name) else { return false }
        if name.contains(where: { punctuation.contains($0) }) { return false }
        return true
    }

    static func isPlaceholderName(_ name: String) -> Bool {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.allSatisfy { $0 == "？" || $0 == "?" }
    }

    /// 同名令牌里选代表：优先非 `VAN_`、非 `EVENT`，再选 ID 较短的
    static func canonicalRank(_ c: CardInfo) -> (Int, Int, String) {
        var penalty = 0
        if c.id.hasPrefix("VAN_") { penalty += 8 }
        if c.id.hasPrefix("CORE_") { penalty += 2 }
        if c.set == "EVENT" { penalty += 4 }
        if c.id.hasPrefix("BG") || c.id.hasPrefix("LETL_") { penalty += 16 }
        return (penalty, c.id.count, c.id)
    }

    /// `TIME_020t1` → `TIME_020`；`CS2_101t` → `CS2_101`；不是令牌后缀时返回 nil
    static func idTokenBase(_ id: String) -> String? {
        var s = id
        while let last = s.last, last.isNumber { s.removeLast() }
        guard s.count >= 2, s.hasSuffix("t") else { return nil }
        return String(s.dropLast())
    }

    // MARK: - Trie for name mentions

    private final class TrieNode {
        var next: [Unicode.Scalar: TrieNode] = [:]
        var tokenID: String?
    }

    // MARK: - Build

    public init(cards: [CardInfo], override: CardRelationOverride? = nil) {
        var byID: [String: CardInfo] = [:]
        byID.reserveCapacity(cards.count)
        for c in cards where byID[c.id] == nil { byID[c.id] = c }

        // 1) 令牌候选 → 按名字选代表卡
        var tokensByName: [String: [CardInfo]] = [:]
        for c in cards where Self.isTokenCandidate(c) {
            tokensByName[c.name, default: []].append(c)
        }
        var canonicalByID: [String: String] = [:]
        var canonicalByTokenName: [String: String] = [:]
        var variantsByName: [String: [String]] = [:]
        for (name, list) in tokensByName {
            let ranked = list.sorted { Self.canonicalRank($0) < Self.canonicalRank($1) }
            guard let best = ranked.first else { continue }
            canonicalByTokenName[name] = best.id
            variantsByName[name] = ranked.map(\.id)
            for t in ranked where t.id != best.id { canonicalByID[t.id] = best.id }
        }

        // 2) 名称提及用的 Trie（只放入可提及的名字）
        let root = TrieNode()
        var maxNameLength = 0
        for (name, cid) in canonicalByTokenName {
            let count = name.count
            if count < 3 && !(count == 2 && Self.twoCharMentionable.contains(name)) { continue }
            let scalars = Array(name.unicodeScalars)
            maxNameLength = max(maxNameLength, scalars.count)
            var node = root
            for s in scalars {
                if let existing = node.next[s] {
                    node = existing
                } else {
                    let fresh = TrieNode()
                    node.next[s] = fresh
                    node = fresh
                }
            }
            node.tokenID = cid
        }

        // 3) 图构建
        var derived: [String: [String]] = [:]
        var edgeSets: [String: Set<String>] = [:]

        func addEdge(_ parent: String, _ rawChild: String) {
            let child = canonicalByID[rawChild] ?? rawChild
            guard parent != child, byID[parent] != nil, let childCard = byID[child], !Self.isPlaceholderName(childCard.name) else { return }
            if edgeSets[parent]?.contains(child) == true { return }
            edgeSets[parent, default: []].insert(child)
            derived[parent, default: []].append(child)
        }

        // 3a) 卡名提及（最长匹配优先，匹配到的片段跳过，避免短名在长名内部重复命中）
        if maxNameLength > 0 {
            for card in cards where Self.isParentCandidate(card) {
                guard let text = card.text, !text.isEmpty else { continue }
                let scalars = Array(text.unicodeScalars)
                var i = 0
                let n = scalars.count
                while i < n {
                    var node = root
                    var j = i
                    var bestChild: String?
                    var bestEnd = i
                    let limit = min(n, i + maxNameLength)
                    while j < limit, let next = node.next[scalars[j]] {
                        node = next
                        j += 1
                        if let tokenID = node.tokenID {
                            bestChild = tokenID
                            bestEnd = j
                        }
                    }
                    if let bestChild {
                        addEdge(card.id, bestChild)
                        i = bestEnd
                    } else {
                        i += 1
                    }
                }
            }
        }

        // 3b) ID 令牌模式（X + t + 可选数字）
        for card in cards where Self.isPlayable(card) && card.collectible != true && !Self.isExcludedID(card.id) {
            if let set = card.set, Self.excludedSets.contains(set) { continue }
            guard let base = Self.idTokenBase(card.id), base != card.id,
                  let parent = byID[base], parent.id != card.id, Self.isParentCandidate(parent) else { continue }
            addEdge(parent.id, card.id)
        }

        // 3c) 数据源自带 childIds（若有）
        for card in cards {
            guard let childIDs = card.childIds, !childIDs.isEmpty else { continue }
            for raw in childIDs { addEdge(card.id, raw) }
        }

        // 3d) 同名重印归并：CORE_ / VAN_ 复刻卡与同名原版共享衍生牌
        var groupsByName: [String: [String]] = [:]
        for card in cards where card.collectible == true && Self.isParentCandidate(card) {
            let key = CardDB.normalizeName(card.name)
            guard !key.isEmpty else { continue }
            groupsByName[key, default: []].append(card.id)
        }
        for (_, ids) in groupsByName where ids.count > 1 {
            var union: [String] = []
            for id in ids {
                for child in derived[id] ?? [] where !union.contains(child) { union.append(child) }
            }
            for id in ids {
                for child in union { addEdge(id, child) }
            }
        }

        // 4) 人工覆盖：extra 补边、exclude 删边
        if let override {
            for (parent, kids) in override.extra ?? [:] {
                for k in kids { addEdge(parent, k) }
            }
            if let exclude = override.exclude {
                for (parent, kids) in exclude {
                    guard var list = derived[parent], !list.isEmpty else { continue }
                    var remove = Set(kids)
                    for k in kids { remove.insert(canonicalByID[k] ?? k) }
                    list.removeAll { remove.contains($0) || kids.contains(canonicalByID[$0] ?? $0) }
                    derived[parent] = list
                }
            }
        }

        // 5) 衍生列表排序（费用 → 名称 → 非 VAN_ 优先 → ID）并按名称去重，清理空项
        func cost(_ id: String) -> Int { byID[id]?.cost ?? 0 }
        func name(_ id: String) -> String { byID[id]?.name ?? id }
        func variantRank(_ id: String) -> Int { id.hasPrefix("VAN_") ? 1 : 0 }
        var sortedDerived: [String: [String]] = [:]
        for (parent, kids) in derived where !kids.isEmpty {
            let ordered = kids.sorted { a, b in
                let ca = cost(a), cb = cost(b)
                if ca != cb { return ca < cb }
                let na = name(a), nb = name(b)
                if na != nb { return na < nb }
                let va = variantRank(a), vb = variantRank(b)
                if va != vb { return va < vb }
                return a < b
            }
            var seenNames = Set<String>()
            var unique: [String] = []
            for k in ordered {
                let key = CardDB.normalizeName(name(k))
                if seenNames.insert(key).inserted { unique.append(k) }
            }
            sortedDerived[parent] = unique
        }

        // 6) 反查生成来源（收藏卡优先，同名去重）
        var rawGenerators: [String: [String]] = [:]
        for (parent, kids) in sortedDerived {
            for kid in kids { rawGenerators[kid, default: []].append(parent) }
        }
        var generators: [String: [String]] = [:]
        for (child, list) in rawGenerators {
            let ranked = list.sorted { a, b in
                let pa = (byID[a]?.collectible == true) ? 0 : 1
                let pb = (byID[b]?.collectible == true) ? 0 : 1
                if pa != pb { return pa < pb }
                let na = name(a), nb = name(b)
                if na != nb { return na < nb }
                return a < b
            }
            var seen = Set<String>()
            var out: [String] = []
            for pid in ranked {
                let key = name(pid)
                if seen.insert(key).inserted { out.append(pid) }
            }
            generators[child] = out
        }

        self.derivedByParent = sortedDerived
        self.generatorsByCard = generators
        self.canonicalTokenID = canonicalByID
        self.variantsByName = variantsByName
    }
}
