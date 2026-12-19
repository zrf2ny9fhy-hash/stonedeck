import Foundation

public enum RankInput: String, Sendable {
    case lobby = "大厅", inGame = "局内", postGame = "结算", manual = "手动"
}

public struct RankReading: Sendable {
    public let ladder: RankedLadder
    public let position: RankPosition
    public let stars: Int?
    public let source: RankInput
    public let at: Date
}

/// 只持久化每条天梯的最新结果。候选、手动锁和开局快照不跨进程复用。
public struct RankBook: Codable, Equatable {
    public var positions: [String: RankPosition] = [:]
    public var brackets: [String: RankBracket] = [:]
    public var stars: [String: Int] = [:]
    public init() {}

    public mutating func apply(_ reading: RankReading) {
        let key = reading.ladder.rawValue
        positions[key] = reading.position
        brackets[key] = reading.position.bracket
        stars[key] = reading.stars
    }
}

public struct RankCoordinator {
    private struct Channel: Hashable {
        let ladder: RankedLadder
        let source: RankInput
    }
    private var gates: [Channel: RankObservationGate] = [:]
    private var pendingManual: [RankedLadder: RankReading] = [:]
    private var settlementClosed = false
    public private(set) var token: String?
    public private(set) var ladder: RankedLadder?
    public private(set) var ended = true
    public private(set) var lobby: RankReading?
    public private(set) var game: RankReading?
    public private(set) var locked = false
    public init() {}

    public mutating func pageChanged(_ page: LobbyPage) {
        gates.removeAll()
        if page != .unknown, let lobby, page != .ranked(lobby.ladder) { self.lobby = nil }
    }

    public mutating func rescan(_ target: RankedLadder) {
        gates = gates.filter { $0.key.ladder != target }
        pendingManual[target] = nil
        if ladder == target { locked = false }
        if lobby?.ladder == target { lobby = nil }
    }

    /// 同一局允许稍后才读到模式。结束事件只封存开局快照。
    public mutating func sync(token id: String, ladder mode: RankedLadder?, ended done: Bool, now: Date = Date()) -> Bool {
        guard !id.isEmpty else { return false }
        if id != token {
            guard !done else { return false }
            token = id
            ladder = nil
            game = nil
            ended = false
            locked = false
            settlementClosed = false
            gates.removeAll()
        } else if ended { return false }
        if done {
            gates.removeAll()
            ended = true
            locked = false
            lobby = nil
            return true
        }
        guard let mode, mode != ladder else { return false }
        ladder = mode
        gates.removeAll()
        let manual = pendingManual.removeValue(forKey: mode)
        locked = manual != nil
        game = manual
        if let lobby, lobby.ladder == mode, !locked, (0..<60).contains(now.timeIntervalSince(lobby.at)) {
            game = lobby
        }
        lobby = nil
        return true
    }

    public mutating func submit(_ source: RankInput, ladder target: RankedLadder, position: RankPosition,
                                stars: Int?, token id: String? = nil, confidence: Double = 1,
                                now: Date = Date()) -> RankReading? {
        let channel = Channel(ladder: target, source: source)
        guard stars.map({ (0...3).contains($0) && position.league != .legend }) ?? true else {
            gates[channel] = nil
            return nil
        }
        let live = !ended && ladder == target
        switch source {
        case .lobby:
            guard ended, pendingManual[target] == nil else { return nil }
        case .inGame:
            guard live, !locked, id == token, stars == nil else { return nil }
        case .postGame:
            guard ended, !settlementClosed, id != nil, id == token, target == ladder,
                  pendingManual[target] == nil else { return nil }
        case .manual:
            rescan(target)
        }
        if source != .manual {
            let key = position.encoded + "|" + (stars.map(String.init) ?? "-")
            guard gates[channel, default: RankObservationGate()].observe(key, confidence: confidence, now: now)
            else { return nil }
        }
        let inherited = live && game?.position == position ? game?.stars : nil
        let reading = RankReading(ladder: target, position: position, stars: stars ?? inherited,
                                  source: source, at: now)
        switch source {
        case .manual where !live:
            pendingManual[target] = reading
            if ended && ladder == target { settlementClosed = true }
        case .manual, .inGame:
            game = reading
            locked = source == .manual
        case .lobby:
            lobby = reading
            settlementClosed = true
        case .postGame:
            settlementClosed = true
        }
        return reading
    }
}
