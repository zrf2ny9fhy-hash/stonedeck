import Foundation

public struct PlaystyleClassStat: Identifiable, Equatable, Sendable {
    public let id: String
    public let heroClass: HeroClass
    public let games: Int
    public let wins: Int
    public let losses: Int
    public var winRate: Double? {
        let decided = wins + losses
        guard decided > 0 else { return nil }
        return Double(wins) / Double(decided)
    }
}

public struct PlaystyleSideStat: Equatable, Sendable {
    public let games: Int
    public let wins: Int
    public let losses: Int
    public var winRate: Double? {
        let decided = wins + losses
        guard decided > 0 else { return nil }
        return Double(wins) / Double(decided)
    }
}

public struct PlaystyleKeepCard: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let kept: Int
    public let opportunities: Int
    public var keepRate: Double? {
        guard opportunities > 0 else { return nil }
        return Double(kept) / Double(opportunities)
    }
}

/// D1 本地打法画像：只基于本机历史与 choices 归档做统计，不联网、不伪造结论。
public struct PlaystyleProfile: Equatable, Sendable {
    public let totalGames: Int
    public let decidedGames: Int
    public let wins: Int
    public let losses: Int
    public let classStats: [PlaystyleClassStat]
    public let firstSide: PlaystyleSideStat
    public let secondSide: PlaystyleSideStat
    public let averageRounds: Double?
    public let averageDurationSeconds: TimeInterval?
    public let mulliganGames: Int
    public let mulliganRecords: Int
    public let totalMulliganOptions: Int
    public let keptOptions: Int
    public let topKeptCards: [PlaystyleKeepCard]
    public let arenaRunCount: Int
    public let arenaDecidedGames: Int

    public var winRate: Double? {
        guard decidedGames > 0 else { return nil }
        return Double(wins) / Double(decidedGames)
    }
    public var mulliganKeepRate: Double? {
        guard totalMulliganOptions > 0 else { return nil }
        return Double(keptOptions) / Double(totalMulliganOptions)
    }
    public var favoriteClass: PlaystyleClassStat? {
        classStats.max { lhs, rhs in
            if lhs.games != rhs.games { return lhs.games < rhs.games }
            return (lhs.winRate ?? -1) < (rhs.winRate ?? -1)
        }
    }
    /// 至少 3 场已分胜负才给「更擅长」的候选，避免 1 场 100% 的误导。
    public var bestClass: PlaystyleClassStat? {
        classStats
            .filter { $0.wins + $0.losses >= 3 }
            .max { lhs, rhs in (lhs.winRate ?? -1) < (rhs.winRate ?? -1) }
    }
}

public enum PlaystyleProfileBuilder {
    public static func build(
        history: [MatchRecord],
        choiceArchives: [ChoiceArchive],
        cardDB: CardDB = .shared
    ) -> PlaystyleProfile {
        let decided = history.filter { $0.result == .win || $0.result == .loss }
        let wins = decided.filter { $0.result == .win }.count
        let losses = decided.filter { $0.result == .loss }.count

        var byClass: [HeroClass: (games: Int, wins: Int, losses: Int)] = [:]
        for record in history {
            let hero = record.heroClass
            guard hero != .neutral else { continue }
            var item = byClass[hero] ?? (0, 0, 0)
            item.games += 1
            if record.result == .win { item.wins += 1 }
            if record.result == .loss { item.losses += 1 }
            byClass[hero] = item
        }
        let classStats = byClass.map { hero, item in
            PlaystyleClassStat(
                id: hero.rawValue, heroClass: hero, games: item.games,
                wins: item.wins, losses: item.losses
            )
        }.sorted { lhs, rhs in
            if lhs.games != rhs.games { return lhs.games > rhs.games }
            return (lhs.winRate ?? -1) > (rhs.winRate ?? -1)
        }

        let first = history.filter { $0.localIsFirst == true && ($0.result == .win || $0.result == .loss) }
        let second = history.filter { $0.localIsFirst == false && ($0.result == .win || $0.result == .loss) }
        func side(_ records: [MatchRecord]) -> PlaystyleSideStat {
            PlaystyleSideStat(
                games: records.count,
                wins: records.filter { $0.result == .win }.count,
                losses: records.filter { $0.result == .loss }.count
            )
        }

        let rounds = history.filter { $0.turns > 0 }.map { Double($0.roundCount) }
        let averageRounds = rounds.isEmpty ? nil : rounds.reduce(0, +) / Double(rounds.count)
        let durations = history.compactMap { record -> TimeInterval? in
            guard let start = record.startedAt, let end = record.endedAt else { return nil }
            let seconds = end.timeIntervalSince(start)
            guard seconds > 0, seconds < 24 * 60 * 60 else { return nil }
            return seconds
        }
        let averageDuration = durations.isEmpty ? nil : durations.reduce(0, +) / Double(durations.count)

        var mulliganGames = Set<String>()
        var mulliganRecords = 0
        var totalOptions = 0
        var keptOptions = 0
        var opportunities: [String: Int] = [:]
        var keptByCard: [String: Int] = [:]
        for archive in choiceArchives {
            for record in archive.records where record.kind == .mulligan && record.playerIsLocal == true {
                mulliganGames.insert(archive.gameID)
                mulliganRecords += 1
                totalOptions += record.options.count
                let chosen = Set(record.chosenEntityIDs)
                for option in record.options {
                    if chosen.contains(option.entityID) { keptOptions += 1 }
                    guard let cardID = option.cardID, !cardID.isEmpty else { continue }
                    opportunities[cardID, default: 0] += 1
                    if chosen.contains(option.entityID) { keptByCard[cardID, default: 0] += 1 }
                }
            }
        }
        let topKept = keptByCard.map { cardID, kept in
            PlaystyleKeepCard(
                id: cardID, name: cardDB.displayName(for: cardID), kept: kept,
                opportunities: opportunities[cardID] ?? kept
            )
        }.sorted { lhs, rhs in
            if lhs.kept != rhs.kept { return lhs.kept > rhs.kept }
            if lhs.opportunities != rhs.opportunities { return lhs.opportunities > rhs.opportunities }
            return lhs.name < rhs.name
        }

        let arenaRuns = ArenaRunBuilder.build(from: history)
        return PlaystyleProfile(
            totalGames: history.count,
            decidedGames: decided.count,
            wins: wins,
            losses: losses,
            classStats: classStats,
            firstSide: side(first),
            secondSide: side(second),
            averageRounds: averageRounds,
            averageDurationSeconds: averageDuration,
            mulliganGames: mulliganGames.count,
            mulliganRecords: mulliganRecords,
            totalMulliganOptions: totalOptions,
            keptOptions: keptOptions,
            topKeptCards: Array(topKept.prefix(5)),
            arenaRunCount: arenaRuns.count,
            arenaDecidedGames: decided.filter { $0.playMode == .arena }.count
        )
    }
}
