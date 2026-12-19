import Foundation

/// 局内筛选只改变展示，统计仍来自完整快照。
public enum TrackerFocus: String, CaseIterable, Sendable {
    case all = "全部", deck = "牌库", hand = "手牌", board = "场面", log = "记录"

    public func includes(_ id: String) -> Bool {
        if self == .all || id == "dynamic-link" { return true }
        let key = id.hasPrefix("opp-") ? String(id.dropFirst(4)) : id
        switch self {
        case .all: return true
        case .deck: return key == "deck" || key == "deck-bottom" || key == "deck-generated" || key == "deck-candidates"
        case .hand: return key == "hand"
        case .board: return key == "board"
        case .log: return ["key-cards", "other", "secret-candidates", "quests", "auras", "discoveries"].contains(key)
        }
    }

    public static func roundLabel(_ turn: Int) -> String {
        turn > 0 ? "第\((turn + 1) / 2)回合" : "起手"
    }

    public static func matches(name: String, cost: Int, query: String, mana: Int?) -> Bool {
        if let mana, manaBucket(cost) != mana { return false }
        return query.isEmpty || name.range(of: query, options: [.caseInsensitive, .widthInsensitive]) != nil
    }

    public static func manaBucket(_ cost: Int) -> Int {
        min(7, max(0, cost))
    }
}

/// 按 CURRENT_PLAYER 切换累计行动时间。只有日志能确认的区间才计入。
public struct ActionClock: Equatable, Sendable {
    public private(set) var active: Int?
    public private(set) var start: Double?
    private var totals: [Int: Double] = [:]

    public static func interval(from start: Double, to end: Double) -> Double? {
        let delta = end - start
        let seconds = delta < -43200 ? delta + 86400 : delta
        return (0..<3600).contains(seconds) ? seconds : nil
    }

    mutating func change(player: Int?, at time: Double) {
        guard player != active else { return }
        if let active, let start, let elapsed = Self.interval(from: start, to: time) {
            totals[active, default: 0] += elapsed
        }
        active = player
        start = player == nil ? nil : time
    }

    public func seconds(for player: Int, now: Double) -> Double {
        let current = active == player ? start.flatMap { Self.interval(from: $0, to: now) } : nil
        return (totals[player] ?? 0) + (current ?? 0)
    }
}

public struct HandSlot: Identifiable, Equatable, Sendable {
    public let id: Int
    public let position: Int
    public let entered: Int?
    public let knownName: String?
    public var label: String {
        guard let entered else { return "?" }
        return entered == 0 ? "起" : String((entered + 1) / 2)
    }
}

extension GameSnapshot {
    /// 两个计时视图共用同一截止时刻，缺少结算时间时也不采用当前墙钟继续计时。
    public func combatTimes(at date: Date) -> (ours: Double, theirs: Double, total: Double?) {
        let cutoff = phase == .ended ? gameEndedAt ?? lastEventAt : date
        let seconds = cutoff.map { $0.timeIntervalSince(Calendar.current.startOfDay(for: $0)) }
            ?? actionClock.start ?? 0
        let elapsed = gameStartedAt.flatMap { start in cutoff?.timeIntervalSince(start) }
        return (actionClock.seconds(for: local.id, now: seconds),
                actionClock.seconds(for: opponent.id, now: seconds),
                elapsed.flatMap { (0..<86400).contains($0) ? $0 : nil })
    }
}
