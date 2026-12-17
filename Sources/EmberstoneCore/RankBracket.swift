import Foundation

/// 天梯段位分段（D2 的手动数据源）。
///
/// 炉石日志不提供稳定段位/排名，因此这里不猜测、不伪造：由用户在控制台选择「当前段位」，
/// 之后记录的对局会写入该段位；未选择时对局按「未记段位」处理，不混入任何分段。
public enum RankBracket: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    /// 钻石 5 以下（含所有更低段位）
    case belowDiamond5 = "below_diamond5"
    /// 钻石 5 到传说（不含传说）
    case diamond5ToLegend = "diamond5_to_legend"
    /// 传说 10000 名开外
    case legendOutside10000 = "legend_outside_10000"
    /// 传说 10000–5000
    case legend10000To5000 = "legend_10000_to_5000"
    /// 传说 5000–500
    case legend5000To500 = "legend_5000_to_500"
    /// 传说前 500 名
    case legendTop500 = "legend_top500"

    public var id: String { rawValue }

    /// 按段位从低到高排列（界面与统计固定顺序）。
    public static let ordered: [RankBracket] = [
        .belowDiamond5,
        .diamond5ToLegend,
        .legendOutside10000,
        .legend10000To5000,
        .legend5000To500,
        .legendTop500,
    ]

    public var title: String {
        switch self {
        case .belowDiamond5: return "钻五以下"
        case .diamond5ToLegend: return "钻五到传说"
        case .legendOutside10000: return "传说 10000 开外"
        case .legend10000To5000: return "传说 10000–5000"
        case .legend5000To500: return "传说 5000–500"
        case .legendTop500: return "传说 500 以内"
        }
    }

    public var shortTitle: String {
        switch self {
        case .belowDiamond5: return "钻五以下"
        case .diamond5ToLegend: return "钻五-传说"
        case .legendOutside10000: return "传 1 万+"
        case .legend10000To5000: return "传 1 万-5 千"
        case .legend5000To500: return "传 5 千-500"
        case .legendTop500: return "传 500 内"
        }
    }

    /// 悬浮窗标题栏用的极短标签。
    public var tinyTitle: String {
        switch self {
        case .belowDiamond5: return "钻5↓"
        case .diamond5ToLegend: return "钻5-传"
        case .legendOutside10000: return "传1万+"
        case .legend10000To5000: return "1万-5千"
        case .legend5000To500: return "5千-500"
        case .legendTop500: return "500内"
        }
    }

    /// 是否属于传说段位（只有传说才按名次细分）。
    public var isLegend: Bool {
        switch self {
        case .belowDiamond5, .diamond5ToLegend: return false
        default: return true
        }
    }

    /// 旧数据/未知值不崩溃。
    public var localizedTitle: String { title }
}

/// 某个段位分段下的胜率汇总。
public struct RankBracketStats: Identifiable, Equatable, Sendable {
    public let bracket: RankBracket
    public let wins: Int
    public let losses: Int
    public let ties: Int

    public init(bracket: RankBracket, wins: Int, losses: Int, ties: Int) {
        self.bracket = bracket
        self.wins = wins
        self.losses = losses
        self.ties = ties
    }

    public var id: String { bracket.rawValue }
    public var decisiveGames: Int { wins + losses }
    public var games: Int { wins + losses + ties }
    /// 胜率只按分出胜负的场次计算（平局不计入分母）。
    public var winRate: Double? { decisiveGames > 0 ? Double(wins) / Double(decisiveGames) : nil }
    public var winRateText: String { DeckWinStats.percentText(winRate) }
    public var recordText: String { "\(wins) / \(losses)" }
}

/// 段位分段胜率汇总结果：固定 6 个段位 + 未记段位（旧记录/未选择段位时）的计数。
public struct RankBracketSummary: Equatable, Sendable {
    public let brackets: [RankBracketStats]
    public let unrankedWins: Int
    public let unrankedLosses: Int
    public let unrankedTies: Int

    public var unrankedDecided: Int { unrankedWins + unrankedLosses }
    public var unrankedGames: Int { unrankedWins + unrankedLosses + unrankedTies }
    public var hasRankedGames: Bool { brackets.contains { $0.games > 0 } }
}

public enum RankBracketStatsBuilder {
    /// 按段位分段汇总胜率。
    /// - 只统计已分出胜负/平局的对局（`unknown` 忽略；平局计入场次但不进胜率分母）。
    /// - 传 `deckName`（可选 `deckKey`）时按与 `DeckWinStats.summarize` 相同的卡组匹配规则过滤。
    /// - 没有段位的记录只进入 `unranked*`，不混入任何段位分段。
    public static func build(records: [MatchRecord], deckName: String? = nil, deckKey: String? = nil) -> RankBracketSummary {
        if let deckName {
            if let deckKey {
                return buildForClass(records: records, localClass: nil, deckName: deckName, deckKeys: [deckKey], legacyNames: [deckName])
            }
            return buildForClass(records: records, localClass: nil, deckName: deckName, deckKeys: nil, legacyNames: nil)
        }
        return buildForClass(records: records, localClass: nil, deckName: nil, deckKeys: nil, legacyNames: nil)
    }

    /// D3：按一组卡组身份（版本合并）汇总段位分段胜率。
    public static func build(records: [MatchRecord], deckName: String?, deckKeys: Set<String>?, legacyNames: Set<String>?) -> RankBracketSummary {
        buildForClass(records: records, localClass: nil, deckName: deckName, deckKeys: deckKeys, legacyNames: legacyNames)
    }

    /// 按段位分段汇总，并可选择只看某个我方职业（`localClass`）与某副卡组身份。
    public static func buildForClass(
        records: [MatchRecord],
        localClass: HeroClass?,
        deckName: String? = nil,
        deckKeys: Set<String>? = nil,
        legacyNames: Set<String>? = nil
    ) -> RankBracketSummary {
        var wins: [RankBracket: Int] = [:]
        var losses: [RankBracket: Int] = [:]
        var ties: [RankBracket: Int] = [:]
        var uW = 0, uL = 0, uT = 0

        for record in records {
            guard record.result != .unknown else { continue }
            if let localClass, record.heroClass != localClass { continue }
            if let deckName {
                if let deckKeys {
                    if let key = record.deckKey {
                        guard deckKeys.contains(key) else { continue }
                    } else {
                        let allowed = legacyNames ?? [deckName]
                        guard allowed.contains(record.deckName) || record.deckName == deckName else { continue }
                    }
                } else {
                    guard record.deckName == deckName else { continue }
                }
            }
            if let bracket = record.rankBracket {
                switch record.result {
                case .win: wins[bracket, default: 0] += 1
                case .loss: losses[bracket, default: 0] += 1
                case .tie: ties[bracket, default: 0] += 1
                case .unknown: break
                }
            } else {
                switch record.result {
                case .win: uW += 1
                case .loss: uL += 1
                case .tie: uT += 1
                case .unknown: break
                }
            }
        }

        let stats = RankBracket.ordered.map { bracket in
            RankBracketStats(
                bracket: bracket,
                wins: wins[bracket] ?? 0,
                losses: losses[bracket] ?? 0,
                ties: ties[bracket] ?? 0
            )
        }
        return RankBracketSummary(brackets: stats, unrankedWins: uW, unrankedLosses: uL, unrankedTies: uT)
    }
}

/// 按「我方职业」汇总的胜率（段位卡片第一行职业筛选用）。
public struct ClassWinStat: Identifiable, Equatable, Sendable {
    public let heroClass: HeroClass
    public let wins: Int
    public let losses: Int
    public let ties: Int

    public init(heroClass: HeroClass, wins: Int, losses: Int, ties: Int) {
        self.heroClass = heroClass
        self.wins = wins
        self.losses = losses
        self.ties = ties
    }

    public var id: String { heroClass.rawValue }
    public var decisiveGames: Int { wins + losses }
    public var games: Int { wins + losses + ties }
    public var winRate: Double? { decisiveGames > 0 ? Double(wins) / Double(decisiveGames) : nil }
    public var winRateText: String { DeckWinStats.percentText(winRate) }
    public var recordText: String { "\(wins) / \(losses)" }
}

/// 某个我方职业下的单副卡组胜率（段位卡片「各职业里的卡组胜率」）。
public struct DeckClassWinStat: Identifiable, Equatable, Sendable {
    /// 聚合键：有 `deckKey` 用 key，旧记录用 `name:<卡组名>`。
    public let id: String
    public let deckKey: String?
    public let deckName: String
    public let heroClass: HeroClass
    public let bestRank: RankBracket?
    public let wins: Int
    public let losses: Int
    public let ties: Int

    public init(id: String, deckKey: String?, deckName: String, heroClass: HeroClass, bestRank: RankBracket?, wins: Int, losses: Int, ties: Int) {
        self.id = id
        self.deckKey = deckKey
        self.deckName = deckName
        self.heroClass = heroClass
        self.bestRank = bestRank
        self.wins = wins
        self.losses = losses
        self.ties = ties
    }

    public var decisiveGames: Int { wins + losses }
    public var games: Int { wins + losses + ties }
    public var winRate: Double? { decisiveGames > 0 ? Double(wins) / Double(decisiveGames) : nil }
    public var winRateText: String { DeckWinStats.percentText(winRate) }
    public var recordText: String { "\(wins) / \(losses)" }
}

public extension RankBracketStatsBuilder {
    /// 当前记录里出现过的我方职业（按场次从多到少；非中立）。
    static func classBreakdown(records: [MatchRecord], rankBracket: RankBracket? = nil) -> [ClassWinStat] {
        var buckets: [HeroClass: (w: Int, l: Int, t: Int)] = [:]
        for r in records where r.result != .unknown && r.heroClass != .neutral {
            if let rankBracket, r.rankBracket != rankBracket { continue }
            var b = buckets[r.heroClass] ?? (0, 0, 0)
            switch r.result {
            case .win: b.w += 1
            case .loss: b.l += 1
            case .tie: b.t += 1
            case .unknown: break
            }
            buckets[r.heroClass] = b
        }
        return buckets.map { cls, b in
            ClassWinStat(heroClass: cls, wins: b.w, losses: b.l, ties: b.t)
        }.sorted { a, b in
            if a.games != b.games { return a.games > b.games }
            if a.wins != b.wins { return a.wins > b.wins }
            return a.heroClass.rawValue < b.heroClass.rawValue
        }
    }

    /// 按我方职业列出各卡组胜率（可按 `localClass` 过滤；旧记录没有 `deckKey` 时按卡组名归并）。
    static func deckBreakdown(records: [MatchRecord], localClass: HeroClass? = nil, rankBracket: RankBracket? = nil) -> [DeckClassWinStat] {
        var buckets: [String: (key: String?, name: String, cls: HeroClass, w: Int, l: Int, t: Int, rank: RankBracket?)] = [:]
        for r in records where r.result != .unknown {
            guard r.heroClass != .neutral else { continue }
            if let localClass, r.heroClass != localClass { continue }
            if let rankBracket, r.rankBracket != rankBracket { continue }
            let id = r.deckKey ?? "name:\(r.deckName)"
            var b = buckets[id] ?? (r.deckKey, r.deckName, r.heroClass, 0, 0, 0, nil)
            switch r.result {
            case .win: b.w += 1
            case .loss: b.l += 1
            case .tie: b.t += 1
            case .unknown: break
            }
            if let rank = r.rankBracket {
                if b.rank == nil || RankBracket.ordered.firstIndex(of: rank)! > RankBracket.ordered.firstIndex(of: b.rank!)! {
                    b.rank = rank
                }
            }
            b.name = r.deckName
            buckets[id] = b
        }
        return buckets.map { id, b in
            DeckClassWinStat(id: id, deckKey: b.key, deckName: b.name, heroClass: b.cls, bestRank: b.rank, wins: b.w, losses: b.l, ties: b.t)
        }.sorted { a, b in
            if a.games != b.games { return a.games > b.games }
            if a.wins != b.wins { return a.wins > b.wins }
            return (a.deckName, a.id) < (b.deckName, b.id)
        }
    }
}

public extension RankBracket {
    /// 只有天梯（排名）对局才记录段位：竞技场 / 乱斗 / 休闲 / 好友 / 练习都不记段位。
    /// 日志里有 `GameType` 时以 `GT_RANKED` 为准；极少数读不到 `GameType` 的日志按模式兜底
    /// （标准/狂野/经典/幻变视为天梯，其它模式不记）。
    static func isRankedLadder(gameTypeRaw: String?, mode: PlayMode) -> Bool {
        let gt = (gameTypeRaw ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        if !gt.isEmpty { return gt == "GT_RANKED" }
        switch mode {
        case .standard, .wild, .classic, .twist: return true
        default: return false
        }
    }
}
