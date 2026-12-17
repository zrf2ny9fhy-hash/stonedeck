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
        var wins: [RankBracket: Int] = [:]
        var losses: [RankBracket: Int] = [:]
        var ties: [RankBracket: Int] = [:]
        var uW = 0, uL = 0, uT = 0

        for record in records {
            guard record.result != .unknown else { continue }
            if let deckName {
                if let deckKey {
                    if let key = record.deckKey {
                        guard key == deckKey else { continue }
                    } else {
                        guard record.deckName == deckName else { continue }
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
