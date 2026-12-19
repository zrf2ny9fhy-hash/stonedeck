import Foundation

/// C19.1：从历史对局推导出的竞技场轮次。
/// 炉石日志没有竞技场 run ID，这里按竞技场套牌 ID 分组，并在满 3 负或 12 胜后切分下一轮；
/// 这是本地推断，不伪装成 Blizzard 官方 run 记录。
public struct ArenaRun: Identifiable, Equatable, Sendable {
    public let id: String
    public let deckName: String
    public let heroClassRaw: String
    public let startedAt: Date
    public let endedAt: Date
    public let wins: Int
    public let losses: Int
    public let gameCount: Int
    public let hasReliableDeckKey: Bool
    public let isClosed: Bool
    /// 竞技场套牌身份（如 `blizzard:9611377314`）；旧记录可能为 nil。
    public let deckKey: String?
    /// 属于这一轮的历史对局 id（按时间从新到旧展示；用于单轮详情的对阵胜率与详细对局列表）。
    public let matchIDs: [UUID]

    public var heroClass: HeroClass { HeroClass(rawValue: heroClassRaw) ?? .neutral }
    public var recordText: String { "\(wins)-\(losses)" }
    public var winRate: Double? {
        let decided = wins + losses
        guard decided > 0 else { return nil }
        return Double(wins) / Double(decided)
    }
    public var winRateText: String {
        guard let winRate else { return "—" }
        return String(format: "%.1f%%", winRate * 100)
    }
}

public enum ArenaRunBuilder {
    /// 炉石经典竞技场上限；同时覆盖 GT_UNDERGROUND_ARENA 的 5-3 这类记录。
    public static let maxWins = 12
    public static let maxLosses = 3

    public static func build(from records: [MatchRecord]) -> [ArenaRun] {
        struct Draft {
            let key: String
            let id: String
            let deckName: String
            let heroClassRaw: String
            let hasReliableDeckKey: Bool
            let deckKey: String?
            var startedAt: Date
            var endedAt: Date
            var wins: Int
            var losses: Int
            var gameCount: Int
            var isClosed: Bool
            var matchIDs: [UUID]
        }

        let arena = records
            .filter { $0.playMode == .arena }
            .sorted { ($0.startedAt ?? $0.date) < ($1.startedAt ?? $1.date) }
        var drafts: [Draft] = []

        for record in arena {
            let start = record.startedAt ?? record.date
            let end = record.endedAt ?? record.date
            let reliable = !(record.deckKey ?? "").isEmpty
            let key = reliable
                ? "deck:\(record.deckKey ?? "")|\(record.heroClassRaw)"
                : "legacy:\(record.deckName)|\(record.heroClassRaw)"
            let canAppend = drafts.last.map {
                $0.key == key && !$0.isClosed
            } ?? false
            let isWin = record.result == .win
            let isLoss = record.result == .loss

            if canAppend {
                drafts[drafts.count - 1].endedAt = max(drafts[drafts.count - 1].endedAt, end)
                drafts[drafts.count - 1].wins += isWin ? 1 : 0
                drafts[drafts.count - 1].losses += isLoss ? 1 : 0
                drafts[drafts.count - 1].gameCount += 1
                drafts[drafts.count - 1].matchIDs.append(record.id)
                let draft = drafts[drafts.count - 1]
                drafts[drafts.count - 1].isClosed = draft.wins >= maxWins || draft.losses >= maxLosses
            } else {
                let id = record.gameID.flatMap { $0.isEmpty ? nil : $0 }
                    ?? "arena-run|\(key)|\(start.timeIntervalSince1970)|\(drafts.count)"
                drafts.append(Draft(
                    key: key,
                    id: id,
                    deckName: record.deckName,
                    heroClassRaw: record.heroClassRaw,
                    hasReliableDeckKey: reliable,
                    deckKey: record.deckKey,
                    startedAt: start,
                    endedAt: end,
                    wins: isWin ? 1 : 0,
                    losses: isLoss ? 1 : 0,
                    gameCount: 1,
                    isClosed: (isWin ? 1 : 0) >= maxWins || (isLoss ? 1 : 0) >= maxLosses,
                    matchIDs: [record.id]
                ))
            }
        }

        return drafts.map { draft in
            ArenaRun(
                id: draft.id,
                deckName: draft.deckName,
                heroClassRaw: draft.heroClassRaw,
                startedAt: draft.startedAt,
                endedAt: draft.endedAt,
                wins: draft.wins,
                losses: draft.losses,
                gameCount: draft.gameCount,
                hasReliableDeckKey: draft.hasReliableDeckKey,
                isClosed: draft.isClosed,
                deckKey: draft.deckKey,
                matchIDs: draft.matchIDs
            )
        }
        .sorted { $0.endedAt > $1.endedAt }
    }
}

public extension ArenaRunBuilder {
    /// 某一轮包含的历史对局（按开局时间从新到旧排序）。
    static func records(in run: ArenaRun, from records: [MatchRecord]) -> [MatchRecord] {
        let ids = Set(run.matchIDs)
        return records
            .filter { ids.contains($0.id) }
            .sorted { ($0.startedAt ?? $0.date) > ($1.startedAt ?? $1.date) }
    }

    /// 某一轮的套牌 ID（去掉 `blizzard:` 前缀）；旧记录没有可靠 deckKey 时为 nil。
    static func arenaDeckID(from run: ArenaRun) -> String? {
        guard let key = run.deckKey, key.hasPrefix("blizzard:") else { return nil }
        let id = String(key.dropFirst("blizzard:".count)).trimmingCharacters(in: .whitespaces)
        return id.isEmpty ? nil : id
    }
}
