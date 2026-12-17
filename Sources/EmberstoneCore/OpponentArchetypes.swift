import Foundation

/// 主流环境里的一套「原型」卡表（用于对手卡组推测）。
/// 资源来自 Firestone 公开的 constructed meta 静态快照（past-7、全分段），只保留 30/40 张的完整卡组。
public struct OpponentArchetype: Codable, Hashable, Sendable, Identifiable {
    /// 形如 "standard:42869" / "wild:1234"
    public let id: String
    public let archetypeId: String
    public let name: String
    public let nameSlug: String?
    public let heroClassCode: String
    public let format: String
    /// 卡牌 ID → 张数（原始 ID，匹配时会按中文名归一化，兼容 CORE_/原版差异）
    public let cards: [String: Int]

    enum CodingKeys: String, CodingKey {
        case id, archetypeId, name, nameSlug, format, cards
        case heroClassCode = "heroClass"
    }

    public var heroClass: HeroClass { HeroClass(rawValue: heroClassCode.uppercased()) ?? .neutral }
    public var totalCards: Int { cards.values.reduce(0, +) }

    public init(
        id: String,
        archetypeId: String,
        name: String,
        nameSlug: String? = nil,
        heroClassCode: String,
        format: String,
        cards: [String: Int]
    ) {
        self.id = id
        self.archetypeId = archetypeId
        self.name = name
        self.nameSlug = nameSlug
        self.heroClassCode = heroClassCode
        self.format = format
        self.cards = cards
    }
}

public struct OpponentArchetypeFile: Codable, Sendable {
    public let source: String?
    public let version: Int?
    public let archetypes: [OpponentArchetype]

    public init(source: String? = nil, version: Int? = nil, archetypes: [OpponentArchetype]) {
        self.source = source
        self.version = version
        self.archetypes = archetypes
    }
}

/// 对手卡组推测结果（只用于展示「疑似」，不是确定身份）。
public struct OpponentDeckGuess: Equatable, Hashable, Sendable {
    public let archetypeID: String
    public let name: String
    public let heroClass: HeroClass
    public let evidenceCount: Int
    public let matchedCount: Int
    public let excessCount: Int
    /// 吻合/超出原型的证据卡牌 ID（均为规范化后的卡牌 ID，保持证据排序）。
    public let matchedCardIDs: [String]
    public let excessCardIDs: [String]
    /// 已打出/已知的牌里能对上这套原型的比例（matched / evidence）
    public let confidence: Double
    /// 与第二名的分差（越大越可靠）
    public let lead: Int

    public init(
        archetypeID: String,
        name: String,
        heroClass: HeroClass,
        evidenceCount: Int,
        matchedCount: Int,
        excessCount: Int,
        matchedCardIDs: [String] = [],
        excessCardIDs: [String] = [],
        confidence: Double,
        lead: Int
    ) {
        self.archetypeID = archetypeID
        self.name = name
        self.heroClass = heroClass
        self.evidenceCount = evidenceCount
        self.matchedCount = matchedCount
        self.excessCount = excessCount
        self.matchedCardIDs = matchedCardIDs
        self.excessCardIDs = excessCardIDs
        self.confidence = confidence
        self.lead = lead
    }
}

/// 内置 / 可覆盖的主流原型卡表。
public enum OpponentArchetypeStore {
    /// 高级用户可放 `~/Library/Application Support/Emberstone/cards/archetypes_zhCN.json` 覆盖内置表。
    public static var overrideURL: URL { CardDB.overrideDirectory.appendingPathComponent("archetypes_zhCN.json") }
    /// 下载更新的原型表；用户手工覆盖仍然优先。
    public static var downloadedURL: URL { CardDB.overrideDirectory.appendingPathComponent("archetypes_zhCN.downloaded.json") }
    public static let remoteURL = URL(string: "https://raw.githubusercontent.com/zrf2ny9fhy-hash/stonedeck/main/Sources/EmberstoneCore/Resources/archetypes_zhCN.json")!

    private static func bundledResourceURL() -> URL? {
        if let url = BundledResource.url(forResource: "archetypes_zhCN", withExtension: "json") { return url }
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/archetypes_zhCN.json")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    /// 解析一个原型 JSON 文件（同时兼容裸数组与 `{ "archetypes": [...] }` 两种格式）。
    public static func load(from url: URL) -> [OpponentArchetype]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    private static func decode(_ data: Data) -> [OpponentArchetype]? {
        let decoder = JSONDecoder()
        if let file = try? decoder.decode(OpponentArchetypeFile.self, from: data) {
            return file.archetypes
        }
        return try? decoder.decode([OpponentArchetype].self, from: data)
    }

    /// 用户覆盖 > 下载更新 > 随包内置。
    public static func loadBest(overrideURL: URL? = nil, downloadedURL: URL? = nil, bundledURL: URL? = nil) -> [OpponentArchetype] {
        let override = overrideURL ?? Self.overrideURL
        if let list = load(from: override), !list.isEmpty { return list }
        let downloaded = downloadedURL ?? Self.downloadedURL
        if let list = load(from: downloaded), !list.isEmpty { return list }
        if let bundled = bundledURL ?? bundledResourceURL(), let list = load(from: bundled), !list.isEmpty { return list }
        return []
    }

    /// 当前原型表；支持资源更新后热替换。
    private static let cacheLock = NSLock()
    private static var cached: [OpponentArchetype] = loadBest()
    public static var shared: [OpponentArchetype] { cacheLock.withLock { cached } }

    public static func reload() {
        let list = loadBest()
        cacheLock.withLock { cached = list }
    }

    /// 校验并安装从远端下载的原型数据；不覆盖用户手工覆盖文件。
    @discardableResult
    public static func installDownloaded(data: Data) throws -> Int {
        guard let list = decode(data), !list.isEmpty else {
            throw NSError(domain: "OpponentArchetypeStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "下载的对手原型数据为空或格式不正确"])
        }
        let fm = FileManager.default
        try fm.createDirectory(at: downloadedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: downloadedURL, options: .atomic)
        reload()
        return list.count
    }
}

/// 根据对手已经打出的牌，在内置原型表里找最像的一套。
/// 只做「猜测」：证据不足、或第一名与第二名分差不够时直接返回 nil。
public enum OpponentDeckDetector {

    /// 最少需要多少张可确认来自对手卡组的证据。
    public static let minimumEvidence = 4
    /// 必须达到的最低分（matched - excess * 2）。
    public static let minimumScore = 5
    /// 领先第二名的分差。
    public static let minimumLead = 2

    public static func detect(
        playedCardIDs: [String],
        knownHandCardIDs: [String] = [],
        knownDeckCardIDs: [String] = [],
        heroClass: HeroClass,
        mode: PlayMode,
        archetypes: [OpponentArchetype] = OpponentArchetypeStore.shared,
        cardDB: CardDB = .shared
    ) -> OpponentDeckGuess? {
        let format: String
        switch mode {
        case .standard: format = "standard"
        case .wild: format = "wild"
        default: return nil   // 竞技场/乱斗等模式没有稳定原型池，不做猜测
        }
        guard heroClass != .neutral, !archetypes.isEmpty else { return nil }

        // 1) 收集证据：只采信可收藏的卡牌，排除幸运币、衍生物、未知牌。
        var evidence: [String: Int] = [:]
        func add(_ rawID: String) {
            guard !rawID.isEmpty else { return }
            if rawID == "GAME_005" || rawID.hasSuffix("GAME_005") { return }
            if let info = cardDB.card(id: rawID) {
                if info.collectible == false { return }
                if info.isSecret { return }   // 奥秘密牌对推断原型帮助不大，且可能是衍生
            }
            let key = DeckDetector.canonicalKey(rawID, cardDB: cardDB)
            evidence[key, default: 0] += 1
        }
        playedCardIDs.forEach(add)
        knownDeckCardIDs.forEach(add)
        knownHandCardIDs.forEach(add)

        let evidenceCount = evidence.values.reduce(0, +)
        guard evidenceCount >= minimumEvidence else { return nil }

        struct Scored {
            let archetype: OpponentArchetype
            let matched: Int
            let excess: Int
            let score: Int
            let matchedCardIDs: [String]
            let excessCardIDs: [String]
        }

        var scored: [Scored] = []
        for archetype in archetypes {
            guard archetype.format.lowercased() == format else { continue }
            guard archetype.heroClass == heroClass else { continue }
            guard archetype.totalCards > 0 else { continue }
            var need: [String: Int] = [:]
            for (rawID, count) in archetype.cards {
                need[DeckDetector.canonicalKey(rawID, cardDB: cardDB), default: 0] += count
            }
            var matched = 0
            var excess = 0
            var matchedIDs: [String] = []
            var excessIDs: [String] = []
            for (key, count) in evidence.sorted(by: { $0.key < $1.key }) {
                let hit = min(count, need[key] ?? 0)
                matched += hit
                excess += count - hit
                if hit > 0 { matchedIDs.append(contentsOf: Array(repeating: key, count: hit)) }
                if count > hit { excessIDs.append(contentsOf: Array(repeating: key, count: count - hit)) }
            }
            guard matched > 0 else { continue }
            let score = matched - excess * 2
            guard score >= minimumScore else { continue }
            scored.append(Scored(
                archetype: archetype, matched: matched, excess: excess, score: score,
                matchedCardIDs: matchedIDs, excessCardIDs: excessIDs
            ))
        }

        guard !scored.isEmpty else { return nil }
        scored.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.matched != rhs.matched { return lhs.matched > rhs.matched }
            if lhs.excess != rhs.excess { return lhs.excess < rhs.excess }
            return lhs.archetype.name < rhs.archetype.name
        }
        let best = scored[0]
        let secondScore = scored.dropFirst().first?.score ?? Int.min
        // 同名原型（不同 archetypeId 但显示名相同）视为并列最佳，不惩罚分差
        let tiedSameName = scored.dropFirst().contains {
            $0.archetype.name == best.archetype.name && $0.score == best.score
        }
        let lead = tiedSameName ? Int.max : best.score - (secondScore == Int.min ? -999 : secondScore)
        guard tiedSameName || lead >= minimumLead else { return nil }

        let confidence = Double(best.matched) / Double(max(1, evidenceCount))
        return OpponentDeckGuess(
            archetypeID: best.archetype.id,
            name: best.archetype.name,
            heroClass: heroClass,
            evidenceCount: evidenceCount,
            matchedCount: best.matched,
            excessCount: best.excess,
            matchedCardIDs: best.matchedCardIDs,
            excessCardIDs: best.excessCardIDs,
            confidence: confidence,
            lead: lead
        )
    }
}
