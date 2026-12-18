import Foundation

/// 历史对局记录。新增字段全部可选，旧 JSON 没有这些字段时保持 nil，不伪造。
public struct MatchRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var date: Date = Date()
    public var deckName: String
    public var heroClassRaw: String
    public var opponentClassRaw: String
    public var resultRaw: String
    public var turns: Int
    /// 对局模式（PlayMode.rawValue；旧记录没有该字段时为 nil）
    public var modeRaw: String? = nil
    /// 卡组身份（炉石卡组 ID / 导入卡组的 UUID）；旧记录为 nil。
    public var deckKey: String? = nil
    /// 对手的真实 BattleTag（日志里通常是 UNKNOWN HUMAN PLAYER，所以可能为 nil）
    public var opponentName: String? = nil
    /// 对手的炉石 GameAccountId 低位（稳定账号数字 ID）
    public var opponentAccountID: String? = nil
    /// 稳定的对局标识（CREATE_GAME 时间戳 + 对局指纹）；旧记录没有该字段。
    public var gameID: String? = nil
    /// F2 MatchContext：由日志会话日期 + 行时间得到的真实开局/结束时间。
    public var startedAt: Date? = nil
    public var endedAt: Date? = nil
    public var localIsFirst: Bool? = nil
    public var gameBuild: String? = nil
    public var gameTypeRaw: String? = nil
    public var formatRaw: String? = nil
    /// D2：记录本局时的天梯段位分段（手动选择的当前段位；旧记录 / 未选择时为 nil，不混入任何段位）
    public var rankBracketRaw: String? = nil
    /// 记录本局时的精确段位（`platinum:9` / `legend:1234`；旧记录或未精确识别时为 nil）
    public var rankPositionRaw: String? = nil

    public init(
        id: UUID = UUID(), date: Date = Date(), deckName: String,
        heroClassRaw: String, opponentClassRaw: String, resultRaw: String, turns: Int,
        modeRaw: String? = nil, deckKey: String? = nil, opponentName: String? = nil,
        opponentAccountID: String? = nil, gameID: String? = nil,
        startedAt: Date? = nil, endedAt: Date? = nil, localIsFirst: Bool? = nil,
        gameBuild: String? = nil, gameTypeRaw: String? = nil, formatRaw: String? = nil,
        rankBracketRaw: String? = nil,
        rankPositionRaw: String? = nil
    ) {
        self.id = id
        self.date = date
        self.deckName = deckName
        self.heroClassRaw = heroClassRaw
        self.opponentClassRaw = opponentClassRaw
        self.resultRaw = resultRaw
        self.turns = turns
        self.modeRaw = modeRaw
        self.deckKey = deckKey
        self.opponentName = opponentName
        self.opponentAccountID = opponentAccountID
        self.gameID = gameID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.localIsFirst = localIsFirst
        self.gameBuild = gameBuild
        self.gameTypeRaw = gameTypeRaw
        self.formatRaw = formatRaw
        self.rankBracketRaw = rankBracketRaw
        self.rankPositionRaw = rankPositionRaw
    }

    public var heroClass: HeroClass { HeroClass(rawValue: heroClassRaw) ?? .neutral }
    public var opponentClass: HeroClass { HeroClass(rawValue: opponentClassRaw) ?? .neutral }
    public var result: MatchResult { MatchResult(rawValue: resultRaw) ?? .unknown }
    /// 历史记录里的 turns 仍保存玩家回合数；展示时换算为完整回合（双方各行动一次）。
    public var roundCount: Int { max(1, (turns + 1) / 2) }
    /// 兼容旧历史的指纹（不含日期），用于清理同一局被多次回放写下的重复记录。
    public var legacyDedupeKey: String {
        [
            deckKey ?? "",
            deckName,
            heroClassRaw,
            opponentClassRaw,
            resultRaw,
            String(turns),
            modeRaw ?? "",
            opponentName ?? "",
            opponentAccountID ?? ""
        ].joined(separator: "|")
    }
    public var playMode: PlayMode? {
        guard let modeRaw, let m = PlayMode(rawValue: modeRaw), m != .unknown else { return nil }
        return m
    }
    /// 本局记录的段位分段；旧记录/未选择段位时为 nil。
    public var rankBracket: RankBracket? {
        guard let rankBracketRaw else { return nil }
        return RankBracket(rawValue: rankBracketRaw)
    }
    /// 本局记录的精确段位；旧记录 / 未精确识别时为 nil。
    public var rankPosition: RankPosition? {
        guard let rankPositionRaw else { return nil }
        return RankPosition(encoded: rankPositionRaw)
    }
    /// 历史列表里展示的段位文本：优先精确段位（铂金 9），否则退回 6 段分组简称。
    public var rankDisplayText: String? {
        rankPosition?.title ?? rankBracket?.shortTitle
    }

    public var resultText: String {
        switch result {
        case .win: return "胜"
        case .loss: return "负"
        case .tie: return "平"
        case .unknown: return "—"
        }
    }

    /// 对局记录里显示的对手 ID：有真实 BattleTag 就带上，否则显示账号数字 ID。
    public var opponentIDText: String? {
        let name = (opponentName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let account = (opponentAccountID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, !account.isEmpty { return "\(name) · ID \(account)" }
        if !name.isEmpty { return name }
        if !account.isEmpty { return "ID \(account)" }
        return nil
    }
}

/// F2 历史文件 v2：带 schemaVersion 的信封；读取仍兼容旧裸数组。
public struct MatchHistoryEnvelope: Codable, Sendable {
    public var schemaVersion: Int
    public var matches: [MatchRecord]

    public init(schemaVersion: Int = 2, matches: [MatchRecord]) {
        self.schemaVersion = schemaVersion
        self.matches = matches
    }
}

public enum MatchHistoryCodec {
    public static func decode(from data: Data) throws -> (matches: [MatchRecord], wasLegacy: Bool) {
        let decoder = JSONDecoder()
        if let envelope = try? decoder.decode(MatchHistoryEnvelope.self, from: data) {
            return (envelope.matches, false)
        }
        let legacy = try decoder.decode([MatchRecord].self, from: data)
        return (legacy, true)
    }

    public static func encode(_ matches: [MatchRecord]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(MatchHistoryEnvelope(matches: matches))
    }
}

extension MatchRecord {
    // 缺少游戏 ID 时，职业、胜负与回合数相同仍可能是连续两局。
    public var timedLegacyKey: String {
        legacyDedupeKey + "|" + String((startedAt ?? endedAt ?? date).timeIntervalSince1970.rounded(.down))
    }

    public static func uniqueGames(_ records: [MatchRecord]) -> [MatchRecord] {
        var seen = Set<String>()
        return records.sorted { $0.date < $1.date }.filter { record in
            let key = record.gameID.flatMap { $0.isEmpty ? nil : $0 } ?? "legacy:" + record.timedLegacyKey
            return seen.insert(key).inserted
        }.sorted { $0.date > $1.date }
    }
}
