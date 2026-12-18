import Foundation

/// 局内筛选只改变展示，统计仍来自完整快照。
public enum TrackerFocus: String, CaseIterable, Sendable {
    case all = "全部", deck = "牌库", hand = "手牌", board = "场面", log = "记录"

    public func includes(_ id: String) -> Bool {
        if self == .all || id == "dynamic-link" { return true }
        let key = id.hasPrefix("opp-") ? String(id.dropFirst(4)) : id
        switch self {
        case .all: return true
        case .deck: return key == "deck" || key == "deck-bottom"
        case .hand: return key == "hand"
        case .board: return key == "board"
        case .log: return ["key-cards", "other", "secret-candidates", "discoveries"].contains(key)
        }
    }

    public static func roundLabel(_ turn: Int) -> String {
        turn > 0 ? "第\((turn + 1) / 2)回合" : "起手"
    }

    public static func manaBucket(_ cost: Int) -> Int {
        min(7, max(0, cost))
    }
}
