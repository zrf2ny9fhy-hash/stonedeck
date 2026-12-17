import Foundation

/// 某一对手职业的对阵战绩。
public struct ClassMatchup: Equatable, Sendable {
    public let heroClass: HeroClass
    public let wins: Int
    public let losses: Int
    public let ties: Int
    /// 最近若干场的结果（旧 → 新），用于胜率走势的小柱图
    public let recent: [MatchResult]

    public init(heroClass: HeroClass, wins: Int, losses: Int, ties: Int, recent: [MatchResult] = []) {
        self.heroClass = heroClass
        self.wins = wins
        self.losses = losses
        self.ties = ties
        self.recent = recent
    }

    public var decisiveGames: Int { wins + losses }
    public var games: Int { wins + losses + ties }
    /// 胜率只按分出胜负的场次计算（平局不计入分母）
    public var winRate: Double? { decisiveGames > 0 ? Double(wins) / Double(decisiveGames) : nil }
    public var winRateText: String { DeckWinStats.percentText(winRate) }
    public var recordText: String { "\(wins) / \(losses)" }
}

/// 某个卡组的历史战绩汇总（「套牌胜率」+「对阵各职业胜率」），对应 Firestone 悬浮窗顶部的统计表。
/// `summarize` 会给出所有交手过的职业；局内悬浮窗用 `focusing(on:)` 收窄到本局对手职业。
public struct DeckWinStats: Equatable, Sendable {
    public let deckName: String
    public let wins: Int
    public let losses: Int
    public let ties: Int
    /// 最近若干场结果（旧 → 新）
    public let recent: [MatchResult]
    /// 对阵各职业，按交手场次从多到少排序
    public let matchups: [ClassMatchup]

    public init(deckName: String, wins: Int, losses: Int, ties: Int, recent: [MatchResult] = [], matchups: [ClassMatchup] = []) {
        self.deckName = deckName
        self.wins = wins
        self.losses = losses
        self.ties = ties
        self.recent = recent
        self.matchups = matchups
    }

    public var decisiveGames: Int { wins + losses }
    public var games: Int { wins + losses + ties }
    /// 胜率只按分出胜负的场次计算（平局不计入分母）
    public var winRate: Double? { decisiveGames > 0 ? Double(wins) / Double(decisiveGames) : nil }
    public var winRateText: String { Self.percentText(winRate) }
    public var recordText: String { "\(wins) / \(losses)" }
    public var isEmpty: Bool { games == 0 }

    /// 统计表需要显示的行数：1 行「套牌胜率」+ 每个对手职业 1 行
    public var rowCount: Int { 1 + matchups.count }

    /// 局内悬浮窗专用：只保留「本局对手职业」这一条对阵行（总胜率行始终保留）。
    /// 从没和这个职业交手过时也给出一条 0 / 0 的占位行，让表格稳定为两行；
    /// 对手职业未知（nil / neutral）时只显示总胜率一行。
    public func focusing(on opponent: HeroClass?) -> DeckWinStats {
        guard let opponent, opponent != .neutral else {
            return DeckWinStats(deckName: deckName, wins: wins, losses: losses, ties: ties, recent: recent, matchups: [])
        }
        let matchup = matchups.first(where: { $0.heroClass == opponent })
            ?? ClassMatchup(heroClass: opponent, wins: 0, losses: 0, ties: 0, recent: [])
        return DeckWinStats(
            deckName: deckName,
            wins: wins, losses: losses, ties: ties,
            recent: recent,
            matchups: [matchup]
        )
    }

    /// 单场结果输入
    public struct Entry: Equatable, Sendable {
        public let deckName: String
        /// 卡组身份（炉石卡组 ID / 本工具导入的 UUID 等）。旧记录没有该字段时为 nil，退回按名称匹配。
        public let deckKey: String?
        public let opponentClass: HeroClass
        public let result: MatchResult
        public let date: Date

        public init(deckName: String, opponentClass: HeroClass, result: MatchResult, date: Date, deckKey: String? = nil) {
            self.deckName = deckName
            self.deckKey = deckKey
            self.opponentClass = opponentClass
            self.result = result
            self.date = date
        }
    }

    /// 把历史战绩按卡组过滤、按时间正序汇总：总胜率、各职业对阵、最近走势（`unknown` 结果忽略）。
    /// - 优先按 `deckKey` 过滤，保证「套牌胜率」是这一副牌的胜率，而不是同职业其他套牌的；
    /// - 旧记录没有 `deckKey` 时退回按卡组名匹配。
    public static func summarize(entries: [Entry], deckName: String, deckKey: String? = nil, recentLimit: Int = 12) -> DeckWinStats {
        if let deckKey {
            return summarize(entries: entries, deckName: deckName, deckKeys: [deckKey], legacyNames: [deckName], recentLimit: recentLimit)
        }
        let limit = max(1, recentLimit)
        let mine = entries
            .filter { $0.result != .unknown && $0.deckName == deckName }
            .sorted { $0.date < $1.date }
        return aggregate(entries: mine, deckName: deckName, limit: limit)
    }

    /// D3：按「一组卡组身份」汇总（卡组版本合并）。历史记录本身不改，查询时把组内所有版本一起算。
    /// - `deckKeys`：参与的卡组身份（`deckKey`）。
    /// - `legacyNames`：旧历史没有 `deckKey` 时按名字兜底匹配的名称集合。
    public static func summarize(entries: [Entry], deckName: String, deckKeys: Set<String>, legacyNames: Set<String> = [], recentLimit: Int = 12) -> DeckWinStats {
        let limit = max(1, recentLimit)
        let mine = entries
            .filter { entry in
                guard entry.result != .unknown else { return false }
                if let entryKey = entry.deckKey { return deckKeys.contains(entryKey) }
                // 旧记录没有身份信息，只能按名字兜底
                return legacyNames.contains(entry.deckName) || entry.deckName == deckName
            }
            .sorted { $0.date < $1.date }
        return aggregate(entries: mine, deckName: deckName, limit: limit)
    }

    /// 按一组确定的记录直接汇总（竞技场单轮详情等场景：记录集合已由调用方限定，不再按卡组身份过滤）。
    public static func summarize(records: [MatchRecord], deckName: String, recentLimit: Int = 12) -> DeckWinStats {
        let entries = records.compactMap { record -> Entry? in
            guard record.result != .unknown else { return nil }
            return Entry(
                deckName: deckName,
                opponentClass: record.opponentClass,
                result: record.result,
                date: record.startedAt ?? record.date,
                deckKey: record.deckKey
            )
        }.sorted { $0.date < $1.date }
        return aggregate(entries: entries, deckName: deckName, limit: max(1, recentLimit))
    }

    private static func aggregate(entries mine: [Entry], deckName: String, limit: Int) -> DeckWinStats {

        var wins = 0, losses = 0, ties = 0
        var buckets: [HeroClass: (w: Int, l: Int, t: Int, recent: [MatchResult])] = [:]
        for entry in mine {
            switch entry.result {
            case .win: wins += 1
            case .loss: losses += 1
            case .tie: ties += 1
            case .unknown: continue
            }
            var bucket = buckets[entry.opponentClass] ?? (0, 0, 0, [])
            switch entry.result {
            case .win: bucket.w += 1
            case .loss: bucket.l += 1
            case .tie: bucket.t += 1
            case .unknown: break
            }
            bucket.recent.append(entry.result)
            if bucket.recent.count > limit { bucket.recent.removeFirst(bucket.recent.count - limit) }
            buckets[entry.opponentClass] = bucket
        }

        let matchups: [ClassMatchup] = buckets
            .map { cls, b in
                ClassMatchup(heroClass: cls, wins: b.w, losses: b.l, ties: b.t, recent: b.recent)
            }
            .sorted { a, b in
                if a.games != b.games { return a.games > b.games }
                if a.wins != b.wins { return a.wins > b.wins }
                return a.heroClass.rawValue < b.heroClass.rawValue
            }

        return DeckWinStats(
            deckName: deckName,
            wins: wins,
            losses: losses,
            ties: ties,
            recent: Array(mine.suffix(limit).map(\.result)),
            matchups: matchups
        )
    }

    /// 胜率文本（一位小数，无有效场次显示「—」）。
    public static func percentText(_ rate: Double?) -> String {
        guard let rate else { return "—" }
        return String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), rate * 100)
    }

    /// 演示模式的示例战绩：仅用于演示对局 / 文档截图展示统计表样式，不代表真实数据。
    public static func demo(deckName: String) -> DeckWinStats {
        let specs: [(HeroClass, String)] = [
            (.mage, "WWLWW"),     // 4 - 1
            (.druid, "WLWW"),     // 3 - 1
            (.rogue, "WLL"),      // 1 - 2
            (.warlock, "WW"),     // 2 - 0
            (.priest, "WW"),      // 2 - 0
            (.warrior, "WL"),     // 1 - 1
            (.shaman, "LW"),      // 1 - 1
        ]
        var matchups: [ClassMatchup] = []
        var overallRecent: [MatchResult] = []
        var wins = 0, losses = 0
        let parsed: [(HeroClass, [MatchResult])] = specs.map { cls, pattern in
            (cls, pattern.map { $0 == "W" ? MatchResult.win : .loss })
        }
        for (cls, results) in parsed {
            let w = results.filter { $0 == .win }.count
            let l = results.filter { $0 == .loss }.count
            wins += w
            losses += l
            matchups.append(ClassMatchup(heroClass: cls, wins: w, losses: l, ties: 0, recent: results))
        }
        // 总走势：轮流从各职业取一场，模拟真实交错的对局顺序（旧 → 新）
        let maxLen = parsed.map { $0.1.count }.max() ?? 0
        for i in 0..<maxLen {
            for (_, results) in parsed where i < results.count {
                overallRecent.append(results[i])
            }
        }
        matchups.sort { a, b in
            if a.games != b.games { return a.games > b.games }
            if a.wins != b.wins { return a.wins > b.wins }
            return a.heroClass.rawValue < b.heroClass.rawValue
        }
        return DeckWinStats(
            deckName: deckName,
            wins: wins, losses: losses, ties: 0,
            recent: Array(overallRecent.suffix(12)),
            matchups: matchups
        )
    }
}
