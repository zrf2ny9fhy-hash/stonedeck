import Foundation

/// 炉石标准天梯的具体段位（比 6 段胜率分组更细：联赛 + 级数 / 传说名次）。
///
/// 日志里只有 `GameType=GT_RANKED`，没有段位字段；具体段位来自屏幕识别（读取对局左下角
/// 段位徽章）或用户手动设置。`RankPosition.bracket` 负责把它映射到 6 个统计分段
/// `RankBracket`，因此统计口径不受影响。
public enum RankLeague: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case bronze
    case silver
    case gold
    case platinum
    case diamond
    case legend

    public var id: String { rawValue }

    /// 由低到高（界面与手动选择顺序）。
    public static let ordered: [RankLeague] = [.bronze, .silver, .gold, .platinum, .diamond, .legend]

    public var title: String {
        switch self {
        case .bronze: return "青铜"
        case .silver: return "白银"
        case .gold: return "黄金"
        case .platinum: return "铂金"
        case .diamond: return "钻石"
        case .legend: return "传说"
        }
    }

    /// 只有青铜到钻石才有 10→1 的级数；传说按名次。
    public var hasTiers: Bool { self != .legend }
}

/// 天梯各自独立的段位簿：标准、狂野、经典、幻变互不覆盖。
public enum RankedLadder: String, CaseIterable, Codable, Hashable, Sendable {
    case standard
    case wild
    case classic
    case twist

    public init?(mode: PlayMode) {
        switch mode {
        case .standard: self = .standard
        case .wild: self = .wild
        case .classic: self = .classic
        case .twist: self = .twist
        default: return nil
        }
    }

    public var mode: PlayMode {
        switch self {
        case .standard: return .standard
        case .wild: return .wild
        case .classic: return .classic
        case .twist: return .twist
        }
    }

    public var title: String {
        switch self {
        case .standard: return "标准"
        case .wild: return "狂野"
        case .classic: return "经典"
        case .twist: return "幻变"
        }
    }
}

/// 精确段位的来源。
public enum RankPositionSource: String, Codable, Sendable {
    /// 屏幕识别段位徽章
    case screen
    /// 用户手动选择
    case manual
}

/// 具体段位：`league` + `tier`（1…10，数字越小段位越高）或 `legendRank`（传说名次，1 起）。
public struct RankPosition: Codable, Hashable, Sendable, Equatable {
    public let league: RankLeague
    /// 青铜…钻石的级数：1…10（1 最高，10 最低）。
    public let tier: Int?
    /// 传说名次：1…（越大越靠后）。仅 `league == .legend` 时有值。
    public let legendRank: Int?

    public init(league: RankLeague, tier: Int) {
        self.league = league
        self.tier = min(10, max(1, tier))
        self.legendRank = nil
    }

    public init(legendRank: Int) {
        self.league = .legend
        self.tier = nil
        self.legendRank = max(1, legendRank)
    }

    /// 解析持久化字符串：`platinum:9` / `legend:1234`。
    public init?(encoded raw: String) {
        let parts = raw.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count == 2, let league = RankLeague(rawValue: parts[0]) else { return nil }
        guard let n = Int(parts[1]) else { return nil }
        if league == .legend {
            self.init(legendRank: n)
        } else {
            guard (1...10).contains(n) else { return nil }
            self.init(league: league, tier: n)
        }
    }

    public var encoded: String {
        if league == .legend { return "legend:\(legendRank ?? 10000)" }
        return "\(league.rawValue):\(tier ?? 10)"
    }

    /// 映射到 6 个胜率统计分段。
    public var bracket: RankBracket {
        switch league {
        case .bronze, .silver, .gold, .platinum:
            return .belowDiamond5
        case .diamond:
            // 钻 10–6 仍属于「钻五以下」，钻 5–1 属于「钻五到传说」。
            return (tier ?? 10) >= 6 ? .belowDiamond5 : .diamond5ToLegend
        case .legend:
            let rank = legendRank ?? 10000
            if rank <= 500 { return .legendTop500 }
            if rank <= 5000 { return .legend5000To500 }
            if rank <= 10000 { return .legend10000To5000 }
            return .legendOutside10000
        }
    }

    /// 完整显示：`铂金 9` / `传说 1234`。
    public var title: String {
        if league == .legend { return "传说 \(legendRank ?? 0)" }
        return "\(league.title) \(tier ?? 10)"
    }

    /// 悬浮窗极短标签：`铂金9` / `传1234`。
    public var tinyTitle: String {
        if league == .legend { return "传\(legendRank ?? 0)" }
        return "\(league.title)\(tier ?? 10)"
    }

    /// 带统计分段的说明：`铂金 9（钻五以下）`。
    public var titledWithBracket: String {
        "\(title)（\(bracket.title)）"
    }

    /// 传说名次是否落在当前记录的传说名次区间内（用于手动输入校验，不合法返回 nil）。
    public static func legendBracketTitle(for rank: Int) -> RankBracket {
        RankPosition(legendRank: rank).bracket
    }
}
