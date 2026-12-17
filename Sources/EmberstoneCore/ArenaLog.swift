import Foundation

public enum ArenaDraftPhase: String, Equatable, Sendable {
    case idle
    case choosingHero
    case drafting
    case activeDeck
    case redrafting
    case rewards
}

public struct ArenaDraftSnapshot: Equatable, Sendable {
    public var deckID: String?
    public var heroCardID: String?
    public var cards: [String] = []
    /// 重选阶段新挑的 5 张牌。此时 `cards` 还没有反映它们，App 可把它叠加到上一份完整套牌上。
    public var redraftPicks: [String] = []
    public var phase: ArenaDraftPhase = .idle

    public init() {}

    public var isDrafting: Bool {
        phase == .drafting || phase == .redrafting
    }
}

/// 炉石 `[Arena]` 日志解析（需要 log.config 的 `[Arena]` 段）：
/// `DraftManager.OnChoicesAndContents` 提供当前套牌，`Client chooses` 提供每一抓。
/// 不侵入游戏，不依赖屏幕 OCR。
public final class ArenaLogParser {
    public private(set) var state = ArenaDraftSnapshot()
    private var pendingDeckCards: [String]?
    private var readingDeck = false

    public init() {}

    public func reset() {
        state = ArenaDraftSnapshot()
        pendingDeckCards = nil
        readingDeck = false
    }

    @discardableResult
    public func feed(_ lines: [String]) -> ArenaDraftSnapshot {
        for line in lines { feed(line) }
        return state
    }

    public func feed(_ line: String) {
        if line.contains("DraftManager.OnBegin - Got new draft deck with ID:") {
            let id = Self.value(after: "with ID:", in: line)?.split(separator: " ").first.map(String.init)
            state = ArenaDraftSnapshot()
            state.deckID = id
            state.phase = .choosingHero
            pendingDeckCards = nil
            readingDeck = false
            return
        }
        if line.contains("DraftManager.OnChosen(): hero=") {
            if let hero = Self.value(after: "hero=", in: line)?.split(separator: " ").first.map(String.init) {
                state.heroCardID = hero
            }
            state.phase = .drafting
            return
        }
        if line.contains("DraftManager.OnChoicesAndContents - Draft Deck ID:") {
            if let id = Self.value(after: "Draft Deck ID:", in: line)?.split(separator: ",").first
                .map({ $0.trimmingCharacters(in: .whitespaces) }) {
                if state.deckID != id {
                    state.cards = []
                }
                state.deckID = id
            }
            if let hero = Self.value(after: "Hero Card =", in: line)?.split(separator: " ").first {
                state.heroCardID = String(hero)
            }
            if !state.redraftPicks.isEmpty { state.redraftPicks = [] }
            pendingDeckCards = []
            readingDeck = true
            return
        }
        if line.contains("DraftManager.OnChoicesAndContents - Draft deck contains card") {
            guard readingDeck,
                  let card = Self.value(after: "Draft deck contains card", in: line)?
                    .split(separator: " ").first.map(String.init),
                  !card.isEmpty else { return }
            pendingDeckCards?.append(card)
            return
        }
        if line.contains("SetDraftMode - DRAFTING") {
            commitPendingDeck()
            state.phase = .drafting
            return
        }
        if line.contains("SetDraftMode - ACTIVE_DRAFT_DECK") {
            commitPendingDeck()
            state.phase = .activeDeck
            return
        }
        if line.contains("SetDraftMode - REDRAFTING") {
            commitPendingDeck()
            state.redraftPicks = []
            state.phase = .redrafting
            return
        }
        if line.contains("SetDraftMode - IN_REWARDS") {
            commitPendingDeck()
            state.phase = .rewards
            return
        }
        if line.contains("Client chooses:") {
            guard let picked = Self.pickedCardID(in: line), !picked.isEmpty else { return }
            // 重选/换牌阶段由 Draft deck contains card 的完整列表决定，避免把 5 张追加到 30 张。
            if state.phase == .drafting {
                state.cards.append(picked)
            } else if state.phase == .redrafting {
                state.redraftPicks.append(picked)
            }
        }
    }

    /// `Decks.log` 的 `Finished Editing Deck:` 有重选并弃牌后的最终套牌：立刻替换掉重选阶段的暂态牌表。
    public func adoptEditedDeck(cards: [String]) {
        state.cards = cards
        state.redraftPicks = []
        state.phase = .activeDeck
    }

    private func commitPendingDeck() {
        guard readingDeck else { return }
        readingDeck = false
        if let pending = pendingDeckCards, !pending.isEmpty {
            state.cards = pending
        }
        pendingDeckCards = nil
    }

    private static func value(after marker: String, in line: String) -> String? {
        guard let range = line.range(of: marker) else { return nil }
        return String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
    }

    private static func pickedCardID(in line: String) -> String? {
        guard let open = line.lastIndex(of: "("), let close = line.lastIndex(of: ")"), open < close else { return nil }
        let id = line[line.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
        return id.isEmpty ? nil : id
    }
}
