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
    /// 初抓的传说组合在浏览时也会写 Client chooses，附带的三张牌不一定逐张写出。
    public fileprivate(set) var openingBundlePending = false
    public var browsingBundle: Bool { openingBundlePending && cards.count == 1 && phase == .drafting }

    /// 重选阶段新挑的 5 张牌。此时 `cards` 还没有反映它们，App 可把它叠加到上一份完整套牌上。
    public var redraftPicks: [String] = []
    /// 本轮最后一次由 Decks.log 确认的牌表，优先于缓存和局部刷新。
    public var confirmed: CollectionDeck?

    public func previewCards(saved: ArenaDeckRecord?) -> [String] {
        guard phase == .activeDeck || phase == .redrafting || phase == .rewards else { return cards }
        let entries = confirmed?.cards ?? (saved?.deckID == deckID ? saved?.cards : nil)
        let base = entries?.flatMap { Array(repeating: $0.cardID, count: max(0, $0.count)) } ?? []
        return (base.count == 30 ? base : cards) + redraftPicks
    }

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
    /// 一批回放可能连续切换多轮，保留本次流中出现过的全部选牌 ID。
    public private(set) var observedDeckIDs = Set<String>()
    private var pendingDeckCards: [String]?
    private var readingDeck = false
    private var interrupted: ArenaDraftSnapshot?
    private var pickLines = Set<String>()

    /// 仅在日志监视器重连时保留一份候选，直到相同 ID 再次出现。
    public func reconnect() {
        let backup = state.deckID == nil ? interrupted : state
        let seen = pickLines
        reset()
        if let backup, backup.phase == .activeDeck || backup.phase == .redrafting {
            interrupted = backup
            pickLines = seen
        }
    }

    // 两个日志监视器独立回调。仅在短时间内等待相同 ID 的重选批次。
    private var waitingEdit: (CollectionDeck, TimeInterval)?

    public func receiveEdit(_ deck: CollectionDeck, at time: TimeInterval) -> Bool {
        guard deck.totalCards == 30, !deck.id.isEmpty else { return false }
        if confirm(deck) {
            waitingEdit = nil
            return true
        }
        waitingEdit = (deck, time)
        return false
    }

    public func finishBatch(at time: TimeInterval) -> ArenaDraftSnapshot {
        guard let (edit, arrival) = waitingEdit else { return state }
        if time < arrival || time - arrival > 5 {
            waitingEdit = nil
        } else if !state.redraftPicks.isEmpty, confirm(edit) {
            waitingEdit = nil
        }
        return state
    }

    @discardableResult
    public func confirm(_ deck: CollectionDeck) -> Bool {
        guard deck.id == state.deckID, !deck.id.isEmpty, deck.totalCards == 30,
              deck.cards.allSatisfy({ $0.count > 0 }),
              state.phase == .redrafting || state.phase == .activeDeck else { return false }
        adoptEditedDeck(cards: deck.cards.flatMap { Array(repeating: $0.cardID, count: $0.count) })
        waitingEdit = nil
        state.confirmed = deck
        return true
    }

    public init() {}

    public func reset() {
        interrupted = nil
        observedDeckIDs.removeAll()
        pickLines.removeAll()
        waitingEdit = nil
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
            interrupted = nil
            pickLines.removeAll()
            state = ArenaDraftSnapshot()
            state.deckID = id
            if let id { observedDeckIDs.insert(id) }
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
                    if let previous = interrupted, previous.deckID == id {
                        state = previous
                    } else {
                        state = ArenaDraftSnapshot()
                        pickLines.removeAll()
                    }
                    interrupted = nil
                }
                state.deckID = id
                observedDeckIDs.insert(id)
            }
            if let hero = Self.value(after: "Hero Card =", in: line)?.split(separator: " ").first {
                state.heroCardID = String(hero)
            }
            // 同一 ID 的刷新可能只有 28 张，不能据此结束重选。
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
            // 「DRAFTING」在选英雄阶段也会出现（选英雄也是 draft 模式的一部分）。
            // 只有已经收到 `OnChosen(): hero=`（即真正开始选牌）才切到 drafting，
            // 否则保持 choosingHero，避免把选英雄的 `Client chooses: 安海尔德 (HERO_xx)` 误算成选牌。
            if state.heroCardID != nil {
                state.phase = .drafting
            }
            return
        }
        if line.contains("SetDraftMode - ACTIVE_DRAFT_DECK") {
            commitPendingDeck()
            state.phase = .activeDeck
            return
        }
        if line.contains("SetDraftMode - REDRAFTING") {
            commitPendingDeck()
            // ACTIVE → REDRAFTING 也可能只是同一轮重连。仅最终确认后清空。
            if state.phase != .redrafting && state.redraftPicks.isEmpty {
                pickLines.removeAll()
            }
            state.phase = .redrafting
            return
        }
        if line.contains("SetDraftMode - IN_REWARDS") {
            commitPendingDeck()
            state.redraftPicks = []
            waitingEdit = nil
            interrupted = nil
            pickLines.removeAll()
            state.phase = .rewards
            return
        }
        if line.contains("Client chooses:") {
            guard let picked = Self.pickedCardID(in: line), !picked.isEmpty else { return }
            // 选英雄也是一次 `Client chooses`（`Client chooses: 安海尔德 (HERO_01e)`），
            // 英雄卡（HERO_ 前缀）不是选牌，直接忽略，避免误算入 30 张牌表。
            guard !picked.hasPrefix("HERO_") else { return }
            // 重选/换牌阶段由 Draft deck contains card 的完整列表决定，避免把 5 张追加到 30 张。
            if state.phase == .drafting {
                if line.hasPrefix("D "), !pickLines.insert(line).inserted { return }
                // 只合并开头连续浏览的传说。进入普通选牌或收到牌表快照后，保留所有实际重复选牌。
                if (state.cards.isEmpty || state.browsingBundle),
                   CardDB.shared.card(id: picked)?.rarity == "LEGENDARY" {
                    state.openingBundlePending = true
                    state.cards = [picked]
                } else {
                    state.cards.append(picked)
                }
            } else if state.phase == .redrafting {
                // 相同时间戳的同一行仅处理一次。同名不同时间的牌仍要保留。
                guard state.redraftPicks.count < 5 else { return }
                if line.hasPrefix("D "), !pickLines.insert(line).inserted { return }
                state.redraftPicks.append(picked)
            }
        }
    }

    /// `Decks.log` 的 `Finished Editing Deck:` 有重选并弃牌后的最终套牌：立刻替换掉重选阶段的暂态牌表。
    public func adoptEditedDeck(cards: [String]) {
        pendingDeckCards = nil
        readingDeck = false
        state.confirmed = nil
        state.cards = cards
        state.openingBundlePending = false
        state.redraftPicks = []
        state.phase = .activeDeck
    }

    private func commitPendingDeck() {
        guard readingDeck else { return }
        readingDeck = false
        if let pending = pendingDeckCards, !pending.isEmpty, state.redraftPicks.isEmpty, state.confirmed == nil {
            state.cards = pending
            state.openingBundlePending = false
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
