import Foundation

/// 段位/星数屏幕识别的置信度稳态门：单个候选必须连续出现两帧、且达到最低置信度，
/// 才允许覆盖已经保存的值。用于避免 OCR 单帧抽风或页面切换时的过渡画面。
public struct RankObservationGate: Sendable {
    public let requiredHits: Int
    public let minimumConfidence: Double
    public let timeout: TimeInterval
    private var pendingKey: String?
    private var hits = 0
    private var lastSeenAt: Date?

    public init(requiredHits: Int = 2, minimumConfidence: Double = 0.55, timeout: TimeInterval = 6) {
        self.requiredHits = max(1, requiredHits)
        self.minimumConfidence = minimumConfidence
        self.timeout = timeout
    }

    /// 返回 true 表示该候选已经确认，可以由调用方写入段位簿。
    public mutating func observe(_ key: String, confidence: Double, now: Date = Date()) -> Bool {
        guard confidence >= minimumConfidence else {
            reset()
            return false
        }
        if let lastSeenAt, now.timeIntervalSince(lastSeenAt) > timeout {
            reset()
        }
        if pendingKey == key {
            hits += 1
        } else {
            pendingKey = key
            hits = 1
        }
        lastSeenAt = now
        if hits >= requiredHits {
            reset()
            return true
        }
        return false
    }

    public mutating func reset() {
        pendingKey = nil
        hits = 0
        lastSeenAt = nil
    }

    public var pendingHitCount: Int { hits }
}

/// 仅在页面证据唯一时允许写入。模式选择菜单可能同时包含多个标题。
public enum LobbyPage: Equatable, Sendable {
    case unknown, conflict, arena, battlegrounds, ranked(RankedLadder)
    public static func resolve(titles: [String], arena: Bool, battlegrounds: Bool) -> LobbyPage {
        // Vision 在金色标题背景下会把“标准对战”读为“标淮对战”。仅对完整标题纠错。
        let titles = titles.map { $0 == "标淮对战" ? "标准对战" : $0 }
        let ladders = RankedLadder.allCases.filter { ladder in titles.contains { $0.contains(ladder.title) } }
        let count = ladders.count + (arena ? 1 : 0) + (battlegrounds ? 1 : 0)
        if count > 1 { return .conflict }
        if arena { return .arena }
        if battlegrounds { return .battlegrounds }
        return ladders.first.map(LobbyPage.ranked) ?? .unknown
    }
}
