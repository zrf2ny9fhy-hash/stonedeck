import Foundation

/// 一局对局里自动检测卡组的结果。
public struct DeckDetection: Equatable, Sendable {
    public enum EvidenceSource: String, Sendable {
        case none
        /// 来自初始牌库实体：已经抽到/打出/阵亡，或仍在牌库里且已揭示的牌。
        case deckCards
        /// 还没追踪到初始牌库实体时的退路：用已知手牌与己方场面推断。
        case handAndBoard
    }

    public let deck: Deck?
    public let matchedCount: Int
    public let excessCount: Int
    public let evidenceCount: Int
    public let candidateCount: Int
    public let isConfident: Bool
    public let source: EvidenceSource

    public var didDetect: Bool { deck != nil }

    public static let none = DeckDetection(
        deck: nil,
        matchedCount: 0,
        excessCount: 0,
        evidenceCount: 0,
        candidateCount: 0,
        isConfident: false,
        source: .none
    )
}

/// 仿 Firestone / HDT 的自动卡组检测：
/// 不完全依赖「开局就拿到整副牌库」——真实 Power.log 里初始牌库的卡牌 ID 要等抽到时才揭示。
/// 因此这里根据已经揭示的牌逐步排除不匹配的卡组，越打越准。
public enum DeckDetector {

    public static func detect(
        snapshot: GameSnapshot,
        decks: [Deck],
        preferredID: UUID? = nil,
        cardDB: CardDB = .shared
    ) -> DeckDetection {
        guard !decks.isEmpty else { return .none }

        // 1) 可靠证据：初始牌库实体中已经揭示的牌（抽到/打出/阵亡/仍在牌库）。
        //    注意 generatedInDeck（洗入/生成的牌）不属于原始卡组，不能作为线索。
        var reliable: [String: Int] = [:]
        for g in snapshot.drawnCards {
            reliable[canonicalKey(g.cardID, cardDB: cardDB), default: 0] += g.count
        }
        for s in snapshot.remainingDeck {
            reliable[canonicalKey(s.cardID, cardDB: cardDB), default: 0] += s.count
        }

        var source: DeckDetection.EvidenceSource = .deckCards
        var seen = reliable

        if seen.isEmpty {
            // 2) 退路：用已知手牌（不含幸运币）与己方场面推断。
            source = .handAndBoard
            var soft: [String: Int] = [:]
            for h in snapshot.hand where !h.isCoin {
                soft[canonicalKey(h.cardID, cardDB: cardDB), default: 0] += 1
            }
            for m in snapshot.localBoard {
                soft[canonicalKey(m.cardID, cardDB: cardDB), default: 0] += 1
            }
            // 完全不属于任何已导入卡组的牌（衍生物、幸运币、借来的牌等）不作为线索
            let known = Set(decks.flatMap { deck in
                deck.cards.map { canonicalKey($0.cardID, cardDB: cardDB) }
            })
            soft = soft.filter { known.contains($0.key) }
            guard !soft.isEmpty else {
                return DeckDetection(
                    deck: nil, matchedCount: 0, excessCount: 0, evidenceCount: 0,
                    candidateCount: 0, isConfident: false, source: .none
                )
            }
            seen = soft
        }

        let heroClass = snapshot.local.heroClass
        let evidenceCount = seen.values.reduce(0, +)

        struct Candidate {
            let deck: Deck
            let matched: Int
            let excess: Int
            let score: Int
            let isPreferred: Bool
        }

        var candidates: [Candidate] = []
        for deck in decks {
            // 职业对不上（双方都已知时）直接排除
            if heroClass != .neutral, let dc = deck.heroClass, dc != .neutral, dc != heroClass {
                continue
            }
            var need: [String: Int] = [:]
            for c in deck.cards {
                need[canonicalKey(c.cardID, cardDB: cardDB), default: 0] += c.count
            }
            var matched = 0
            var excess = 0
            for (key, count) in seen {
                let hit = min(count, need[key] ?? 0)
                matched += hit
                excess += count - hit
            }
            guard matched > 0 else { continue }
            // 多出来的牌重罚：可能是完全不同的卡组，或者只是变形/衍生造成的少量噪声
            let score = matched - excess * 2
            guard score >= 1 else { continue }
            candidates.append(Candidate(
                deck: deck,
                matched: matched,
                excess: excess,
                score: score,
                isPreferred: deck.id == preferredID
            ))
        }

        guard !candidates.isEmpty else {
            return DeckDetection(
                deck: nil, matchedCount: 0, excessCount: 0, evidenceCount: evidenceCount,
                candidateCount: 0, isConfident: false, source: source
            )
        }

        candidates.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            if a.matched != b.matched { return a.matched > b.matched }
            if a.excess != b.excess { return a.excess < b.excess }
            if a.isPreferred != b.isPreferred { return a.isPreferred }
            if a.deck.createdAt != b.deck.createdAt { return a.deck.createdAt > b.deck.createdAt }
            return a.deck.name < b.deck.name
        }

        let best = candidates[0]
        let topTied = candidates.filter { $0.score == best.score }
        // 已经能唯一确定，或者并列时当前选中的卡组就是其中之一
        let confident = topTied.count == 1 || topTied.contains(where: { $0.isPreferred })

        return DeckDetection(
            deck: best.deck,
            matchedCount: best.matched,
            excessCount: best.excess,
            evidenceCount: evidenceCount,
            candidateCount: candidates.count,
            isConfident: confident,
            source: source
        )
    }

    /// 归一化卡牌标识：同一张牌在不同系列（CORE / VANILLA / 原版）里的 CardID 不同，
    /// 但中文名相同；用名字作为 canonical key，避免因为版本 ID 差异导致自动检测失败。
    public static func canonicalKey(_ cardID: String, cardDB: CardDB = .shared) -> String {
        if let name = cardDB.card(id: cardID)?.name, !name.isEmpty {
            let normalized = CardDB.normalizeName(name)
            if !normalized.isEmpty { return "n:\(normalized)" }
        }
        return "id:\(cardID)"
    }
}
