import Foundation

/// 卡牌环境：标准 / 狂野 / 竞技场各自维护一份系列池。
public enum CardFormat: String, CaseIterable, Codable, Sendable {
    case standard
    case wild
    case arena

    public var displayName: String {
        switch self {
        case .standard: return "标准"
        case .wild: return "狂野"
        case .arena: return "竞技场"
        }
    }

    /// `~/Library/Application Support/Emberstone/cards/` 下的覆盖文件名（兼容旧文件名）。
    public var userFileName: String {
        switch self {
        case .standard: return "standard_sets.json"
        case .wild: return "wild_sets.json"
        case .arena: return "arena_sets.json"
        }
    }

    /// 随包 JSON 的资源名。
    public var bundledResourceName: String {
        "format_\(rawValue)"
    }
}

/// 一个环境的一份系列池记录。可单独更新；旧式只含 `sets` 的覆盖文件仍能解码。
public struct FormatPool: Codable, Equatable, Sendable {
    public var format: String?
    public var season: String?
    public var updatedAt: String?
    public var sets: [String]
    public var balance: ArenaBalance?

    public init(format: String? = nil, season: String? = nil, updatedAt: String? = nil, sets: [String], balance: ArenaBalance? = nil) {
        self.format = format
        self.season = season
        self.updatedAt = updatedAt
        self.sets = sets
        self.balance = balance
    }

    public var normalizedSets: Set<String> {
        Set(sets.map { $0.uppercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }
}

/// 竞技场单卡平衡：全局禁选、按职业限制可用、降低出现率。
public struct ArenaBalance: Codable, Equatable, Sendable {
    public struct ClassRestriction: Codable, Equatable, Sendable {
        public var cardID: String
        public var allowedClasses: [String]

        public init(cardID: String, allowedClasses: [String]) {
            self.cardID = cardID
            self.allowedClasses = allowedClasses
        }
    }

    public var source: String?
    public var updatedAt: String?
    public var banned: [String]?
    public var classRestricted: [ClassRestriction]?
    public var reducedOccurrence: [String]?

    public init(
        source: String? = nil, updatedAt: String? = nil, banned: [String]? = nil,
        classRestricted: [ClassRestriction]? = nil, reducedOccurrence: [String]? = nil
    ) {
        self.source = source
        self.updatedAt = updatedAt
        self.banned = banned
        self.classRestricted = classRestricted
        self.reducedOccurrence = reducedOccurrence
    }

    /// 某张候选牌对指定来源职业是否仍在竞技场池中。
    /// 来源是中立 / 未知职业时，只应用全局禁选，不应用职业例外（没有职业信息可判断）。
    public func isAllowed(cardID: String, sourceClasses: Set<String>) -> Bool {
        if (banned ?? []).contains(cardID) { return false }
        guard let restriction = (classRestricted ?? []).first(where: { $0.cardID == cardID }) else { return true }
        let raw = Set(sourceClasses.map { $0.uppercased() })
        if raw.isEmpty || raw.contains("NEUTRAL") { return true }
        let allowed = Set(restriction.allowedClasses.map { $0.uppercased() })
        guard !allowed.isEmpty else { return false }
        return !raw.isDisjoint(with: allowed)
    }
}

public struct FormatPools: Equatable, Sendable {
    public var standard: FormatPool
    public var wild: FormatPool
    public var arena: FormatPool

    public init(standard: FormatPool, wild: FormatPool, arena: FormatPool) {
        self.standard = standard
        self.wild = wild
        self.arena = arena
    }

    public func pool(for format: CardFormat) -> FormatPool {
        switch format {
        case .standard: return standard
        case .wild: return wild
        case .arena: return arena
        }
    }

    public func sets(for format: CardFormat) -> Set<String> {
        pool(for: format).normalizedSets
    }
}

/// 三个环境的卡牌系列池。卡牌库重建时读取随包文件，用户覆盖文件优先；
/// 下载更新器把文件写入用户覆盖目录，随后 `CardDB.reloadFromDisk()` 热替换。
public enum FormatPoolStore {
    public static let updatedAt = "2026-12-17"
    /// 使用 refs/heads/main 的 raw 路径，避免 GitHub 对不带 refs 前缀的 main 路径继续返回旧缓存。
    public static let bundleBase = "https://raw.githubusercontent.com/zrf2ny9fhy-hash/stonedeck/refs/heads/main/Sources/EmberstoneCore/Resources/"

    /// 内置回退：标准环境（2026 标准年）。
    private static let standardFallback: [String] = [
        "CORE", "EVENT", "EMERALD_DREAM", "THE_LOST_CITY", "WONDERS",
        "TIME_TRAVEL", "CATACLYSM", "ESCAPEFROM_VIOLET_HOLD", "BE",
    ]

    /// 内置回退：狂野（所有已上线、可构筑的系列；不含核心系列储备和英雄皮肤）。
    private static let wildFallback: [String] = [
        "ALTERAC_VALLEY", "BATTLE_OF_THE_BANDS", "BE", "BLACK_TEMPLE", "BOOMSDAY",
        "BRM", "CATACLYSM", "CORE", "DALARAN", "DARKMOON_FAIRE",
        "DEMON_HUNTER_INITIATE", "DRAGONS", "EMERALD_DREAM", "ESCAPEFROM_VIOLET_HOLD",
        "EVENT", "EXPERT1", "GANGS", "GILNEAS", "GVG", "ICECROWN", "ISLAND_VACATION",
        "KARA", "LEGACY", "LOE", "LOOTAPALOOZA", "NAXX", "OG", "PATH_OF_ARTHAS",
        "RETURN_OF_THE_LICH_KING", "REVENDRETH", "SCHOLOMANCE", "SPACE", "STORMWIND",
        "TGT", "THE_BARRENS", "THE_LOST_CITY", "THE_SUNKEN_CITY", "TIME_TRAVEL",
        "TITANS", "TROLL", "ULDUM", "UNGORO", "VANILLA", "WHIZBANGS_WORKSHOP",
        "WILD_WEST", "WONDERS", "YEAR_OF_THE_DRAGON",
    ]

    /// 内置回退：37.0 竞技场赛季（2026-10-13 起；37.2/37.2.2 未轮换）。
    private static let arenaFallback: [String] = [
        "BE", "TIME_TRAVEL", "TITANS", "WILD_WEST", "ISLAND_VACATION", "CORE", "EVENT",
    ]

    private static func fallback(for format: CardFormat) -> FormatPool {
        switch format {
        case .standard:
            return FormatPool(format: "standard", season: "2026 标准年", updatedAt: updatedAt, sets: standardFallback)
        case .wild:
            return FormatPool(format: "wild", season: "狂野", updatedAt: updatedAt, sets: wildFallback)
        case .arena:
            return FormatPool(format: "arena", season: "37.0 赛季（2026-10-13 起）", updatedAt: updatedAt, sets: arenaFallback)
        }
    }

    public static func defaultPool(for format: CardFormat) -> FormatPool {
        if let url = bundledURL(for: format), let data = try? Data(contentsOf: url),
           let pool = decode(data, expectedFormat: format) {
            return pool
        }
        return fallback(for: format)
    }

    public static func bundledURL(for format: CardFormat) -> URL? {
        if let url = BundledResource.url(forResource: format.bundledResourceName, withExtension: "json") {
            return url
        }
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/\(format.bundledResourceName).json")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    public static func userURL(for format: CardFormat) -> URL {
        CardDB.overrideDirectory.appendingPathComponent(format.userFileName)
    }

    public static func remoteURL(for format: CardFormat) -> URL {
        URL(string: bundleBase + "\(format.bundledResourceName).json")!
    }

    private static func decode(_ data: Data, expectedFormat: CardFormat) -> FormatPool? {
        guard let pool = try? JSONDecoder().decode(FormatPool.self, from: data),
              !pool.normalizedSets.isEmpty else { return nil }
        if let declared = pool.format?.lowercased(), !declared.isEmpty, declared != expectedFormat.rawValue {
            return nil
        }
        var result = pool
        result.format = expectedFormat.rawValue
        if result.season?.isEmpty ?? true { result.season = fallback(for: expectedFormat).season }
        if result.updatedAt?.isEmpty ?? true { result.updatedAt = fallback(for: expectedFormat).updatedAt }
        result.sets = Array(result.normalizedSets).sorted()
        return result
    }

    /// 用户覆盖 > 随包资源 > 内置回退。
    public static func loadPool(for format: CardFormat, userURL: URL? = nil, bundledURL: URL? = nil) -> FormatPool {
        let user = userURL ?? Self.userURL(for: format)
        let bundle = bundledURL ?? Self.bundledURL(for: format)
        let bundleData = bundle.flatMap { try? Data(contentsOf: $0) }
        if let data = try? Data(contentsOf: user), var pool = decode(data, expectedFormat: format) {
            // 旧版的下载覆盖文件只有 sets；平衡名单/赛季等字段仍应从新随包资源补齐。
            if pool.balance == nil, let bundleData,
               let bundledPool = decode(bundleData, expectedFormat: format), bundledPool.balance != nil {
                pool.balance = bundledPool.balance
            }
            return pool
        }
        if let bundleData, let pool = decode(bundleData, expectedFormat: format) {
            return pool
        }
        return fallback(for: format)
    }

    public static func loadPools() -> FormatPools {
        FormatPools(
            standard: loadPool(for: .standard),
            wild: loadPool(for: .wild),
            arena: loadPool(for: .arena)
        )
    }

    /// 校验并安装一个环境的下载结果；写入对应的用户覆盖文件，调用方负责热替换 CardDB。
    @discardableResult
    public static func installDownloaded(data: Data, for format: CardFormat, destination: URL? = nil) throws -> FormatPool {
        guard let pool = decode(data, expectedFormat: format) else {
            throw NSError(domain: "FormatPoolStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(format.displayName)环境数据为空或格式不正确"])
        }
        let url = destination ?? userURL(for: format)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        return pool
    }
}
