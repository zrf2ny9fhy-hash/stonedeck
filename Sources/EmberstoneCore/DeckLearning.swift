import Foundation

/// 「未导入卡组」时自动学习出来的卡组：从多局游戏中累计你实际用到的牌
/// （只统计初始牌库 30 个卡位里被揭示出来的牌，不含幸运币 / 衍生牌）。
/// 学满 30 张后，即使没有手动录入，也能像已导入卡组一样补全整副牌库；
/// 没学满时按已知张数部分补全，剩下的卡位继续显示未知卡牌。
public struct LearnedDeck: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var heroClassRaw: String
    /// 模式分组：`constructed`（标准/狂野/休闲等 30 张构筑）/ `arena` / `brawl` / `practice`（不同模式不混在一起）
    public var modeKey: String
    public var cards: [String: Int]
    public var gamesSeen: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, heroClassRaw: String, modeKey: String, cards: [String: Int], gamesSeen: Int = 1, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.heroClassRaw = heroClassRaw
        self.modeKey = modeKey
        self.cards = cards
        self.gamesSeen = gamesSeen
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var heroClass: HeroClass { HeroClass(rawValue: heroClassRaw) ?? .neutral }
    public var totalKnown: Int { cards.values.reduce(0, +) }
    public var isComplete: Bool { totalKnown >= LearnedDeckLearner.maxCards }
    public var modeTitle: String {
        switch modeKey {
        case "arena": return "竞技场"
        case "brawl": return "乱斗"
        case "practice": return "练习"
        default: return "构筑"
        }
    }

    /// 转成 `Deck` 供牌库补全复用（张数 = 已学到的张数）
    public func asDeck() -> Deck {
        let entries = cards.keys.sorted().compactMap { cid -> DeckCardEntry? in
            guard let n = cards[cid], n > 0 else { return nil }
            return DeckCardEntry(cardID: cid, count: n)
        }
        return Deck(
            id: id,
            name: name,
            heroClass: heroClass == .neutral ? nil : heroClass,
            cards: entries,
            format: nil,
            createdAt: createdAt
        )
    }
}

/// 自动学习卡组的纯逻辑：观察 → 合并/新建；对局中挑选最匹配的一副。
public enum LearnedDeckLearner {
    public static let maxCards = 30

    public static func modeKey(for mode: PlayMode) -> String {
        switch mode {
        case .arena: return "arena"
        case .tavernBrawl: return "brawl"
        case .practice: return "practice"
        case .battlegrounds: return "battlegrounds"
        default: return "constructed"
        }
    }

    public static func defaultName(heroClass: HeroClass, modeKey: String, existingCountForSameClass: Int) -> String {
        let base: String
        switch modeKey {
        case "arena": base = "\(heroClass.displayName)·竞技场"
        case "brawl": base = "\(heroClass.displayName)·乱斗"
        case "practice": base = "\(heroClass.displayName)·练习"
        default: base = "\(heroClass.displayName)·自动学习"
        }
        return existingCountForSameClass > 0 ? "\(base)\(existingCountForSameClass + 1)" : base
    }

    /// 观察一局游戏里「初始牌库中已揭示的牌」，合并进已有学习卡组或新建一副。
    /// - 只合并同一职业、同一模式分组、且不冲突的卡组（已学满 30 张的卡组遇到新牌就不再合并）；
    /// - 同一张牌的张数取两边的较大值（卡组张数固定，不是累加），合并后总张数不超过 30；
    /// - 合并要求至少有一定交集（避免把两套不相干的牌硬拼起来）。
    @discardableResult
    public static func observe(
        revealed: [String: Int],
        heroClass: HeroClass,
        mode: PlayMode,
        into decks: inout [LearnedDeck],
        countGame: Bool = true,
        now: Date = Date()
    ) -> LearnedDeck? {
        let cleaned = revealed.filter { !$0.key.isEmpty && $0.value > 0 }
        let observedTotal = cleaned.values.reduce(0, +)
        guard observedTotal > 0, observedTotal <= maxCards, heroClass != .neutral else { return nil }
        let key = modeKey(for: mode)

        var bestIndex: Int?
        var bestScore = -1
        for (i, deck) in decks.enumerated() where deck.heroClassRaw == heroClass.rawValue && deck.modeKey == key {
            var mergedTotal = 0
            var overlap = 0
            for (_, count) in deck.cards { mergedTotal += count }
            for (cid, count) in cleaned {
                let have = deck.cards[cid] ?? 0
                if have >= count {
                    overlap += count
                } else {
                    mergedTotal += count - have
                    if have > 0 { overlap += have }
                }
            }
            guard mergedTotal <= maxCards else { continue }
            let smaller = min(observedTotal, deck.totalKnown)
            let threshold = smaller >= 4 ? max(1, smaller / 3) : 1
            guard overlap >= threshold else { continue }
            if overlap > bestScore {
                bestScore = overlap
                bestIndex = i
            }
        }

        if let idx = bestIndex {
            var deck = decks[idx]
            for (cid, count) in cleaned {
                deck.cards[cid] = max(deck.cards[cid] ?? 0, count)
            }
            if countGame { deck.gamesSeen += 1 }
            deck.updatedAt = now
            decks[idx] = deck
            return deck
        }

        let sameClassCount = decks.filter { $0.heroClassRaw == heroClass.rawValue && $0.modeKey == key }.count
        let deck = LearnedDeck(
            id: UUID(),
            name: defaultName(heroClass: heroClass, modeKey: key, existingCountForSameClass: sameClassCount),
            heroClassRaw: heroClass.rawValue,
            modeKey: key,
            cards: cleaned,
            gamesSeen: countGame ? 1 : 0,
            createdAt: now,
            updatedAt: now
        )
        decks.append(deck)
        return deck
    }

    /// 为当前对局挑一副最匹配的学习卡组来补全牌库：
    /// - 同职业、同模式分组；
    /// - 当前对局已揭示的初始牌（`revealedInGame`）必须全部包含在学习卡组里且份数足够；
    /// - 取交集最多的一副；没有任何可佐证的牌时返回 nil（不凭空猜）。
    public static func bestMatch(
        revealedInGame: [String: Int],
        heroClass: HeroClass,
        mode: PlayMode,
        in decks: [LearnedDeck]
    ) -> LearnedDeck? {
        guard !revealedInGame.isEmpty, heroClass != .neutral else { return nil }
        let key = modeKey(for: mode)
        var best: (deck: LearnedDeck, score: Int)?
        for deck in decks where deck.heroClassRaw == heroClass.rawValue && deck.modeKey == key && !deck.cards.isEmpty {
            var score = 0
            var ok = true
            for (cid, count) in revealedInGame {
                let have = deck.cards[cid] ?? 0
                if have < count {
                    ok = false
                    break
                }
                score += count
            }
            guard ok, score > 0 else { continue }
            if best == nil || score > best!.score || (score == best!.score && deck.updatedAt > best!.deck.updatedAt) {
                best = (deck, score)
            }
        }
        return best?.deck
    }
}
