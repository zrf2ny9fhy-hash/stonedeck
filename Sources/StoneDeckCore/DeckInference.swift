import Foundation

extension GameSnapshot {

    /// 能否用这副卡组补全未知牌库：卡组张数不超过初始牌库张数（≤ 30），且至少还有未知卡位。
    /// - 完整卡组（已导入 / 自动检测到，30 张）要求正好填满全部未知卡位；
    /// - 「自动学习」的部分卡组（例如只见过 18 张）会尽量填：已知的张数先放回去，剩下的卡位继续显示未知卡牌。
    public func canCompleteDeck(with deck: Deck) -> Bool {
        unknownDeckCount > 0 && !deck.cards.isEmpty && deck.totalCards > 0 && deck.totalCards <= initialDeckCount
    }

    /// 现代炉石的 Power.log 里，还留在牌库的牌在抽到之前不会写出 CardID
    /// （`FULL_ENTITY - Creating ID=x CardID=`），因此日志本身只知道「有多少张未知牌」。
    /// 这里用已导入 / 自动检测 / 自动学习到的卡组补全这些未知卡位：
    ///   卡组 = 仍在牌库且已揭示的牌 + 已离开牌库的牌（手牌/已打出/阵亡/奥秘…） + 剩余未知牌
    /// 完整卡组要求两边数量正好对上，且不能出现「观察到的牌比卡组还多」的矛盾；
    /// 部分卡组（自动学习，张数 < 初始牌库）允许把已知的牌先填进去，未被学习的卡位保持未知。
    public func completingUnknownDeck(with deck: Deck, cardDB: CardDB = .shared) -> GameSnapshot {
        guard canCompleteDeck(with: deck) else { return self }

        func key(_ cardID: String) -> String { DeckDetector.canonicalKey(cardID, cardDB: cardDB) }

        // 卡组按中文名归一化后的需求量（兼容同一张牌的 CORE_ / 原版等不同系列 ID）
        var deckByKey: [String: [(cardID: String, count: Int)]] = [:]
        for entry in deck.cards {
            deckByKey[key(entry.cardID), default: []].append((entry.cardID, entry.count))
        }
        var needed: [String: Int] = [:]
        for (k, entries) in deckByKey {
            needed[k] = entries.reduce(0) { $0 + $1.count }
        }

        // 按初始实体首次揭示的身份扣牌，变形后的牌名只用于显示。
        // 生成、洗入的实体不属于这批卡位，不参与原牌表扣减。
        var accounted: [String: Int] = [:]
        for (id, count) in localInitialDeckRevealed {
            accounted[key(id), default: 0] += count
        }
        // 部分旧快照没有完整的首次揭示记录，保留按当前实体统计的回退。
        if accounted.values.reduce(0, +) != remainingCount + drawnCount {
            accounted.removeAll(keepingCapacity: true)
            for stack in remainingDeck { accounted[key(stack.cardID), default: 0] += stack.count }
            for group in drawnCards { accounted[key(group.cardID), default: 0] += group.count }
        }

        let isPartial = deck.totalCards < initialDeckCount

        // 还没揭示的牌库里，应当有哪些牌（按 key 排序保证结果稳定）
        var expected: [(key: String, cardID: String, count: Int)] = []
        var sumExpected = 0
        for k in needed.keys.sorted() {
            guard let need = needed[k] else { continue }
            let remain = need - (accounted[k] ?? 0)
            if remain < 0 {
                if isPartial {
                    // 部分卡组（自动学习）：可能是发现/衍生复制出了同一张牌的额外份数，忽略这一项的超出
                    continue
                }
                return self   // 完整卡组：观察到的牌比卡组里的还多 → 卡组不匹配
            }
            if remain > 0, let entry = deckByKey[k]?.first {
                expected.append((k, entry.cardID, remain))
                sumExpected += remain
            }
        }
        guard sumExpected > 0 else { return self }
        let difference = sumExpected - unknownDeckCount
        guard isPartial || abs(difference) <= 3 else { return self }
        // 超出的任意一份都可能已离开牌库。仅计入每种牌的保守下限，禁止按排序截断。
        let excess = max(0, difference)
        let fillTotal = expected.reduce(0) { $0 + max(0, $1.count - excess) }

        // 合并进 remainingDeck
        var remainingToFill = fillTotal
        var merged = remainingDeck
        for item in expected {
            guard remainingToFill > 0 else { break }
            let k = item.key
            let add = min(item.count - excess, remainingToFill)
            guard add > 0 else { continue }
            remainingToFill -= add
            if let idx = merged.firstIndex(where: { key($0.cardID) == k }) {
                let old = merged[idx]
                merged[idx] = CardStack(
                    id: old.id, cardID: old.cardID, name: old.name, cost: old.cost,
                    count: old.count + add, rarity: old.rarity, text: old.text, isGenerated: false
                )
            } else {
                let info = cardDB.card(id: item.cardID)
                let cost = info?.cost ?? 0
                merged.append(CardStack(
                    id: "\(item.cardID)|\(cost)", cardID: item.cardID,
                    name: cardDB.displayName(for: item.cardID), cost: cost, count: add,
                    rarity: info?.rarity, text: info?.text, isGenerated: false
                ))
            }
        }
        merged.sort { lhs, rhs in
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            return lhs.cardID < rhs.cardID
        }

        var resultSnapshot = GameSnapshot(
            phase: phase,
            turn: turn,
            result: result,
            local: local,
            opponent: opponent,
            remainingDeck: merged,
            generatedInDeck: generatedInDeck,
            localDeckBottom: localDeckBottom,
            opponentDeckBottom: opponentDeckBottom,
            drawnCards: drawnCards,
            initialDeckCount: initialDeckCount,
            unknownDeckCount: unknownDeckCount - fillTotal,
            hand: hand,
            opponentKnownHand: opponentKnownHand,
            opponentSlots: opponentSlots,
            actionClock: actionClock,
            opponentPlayed: opponentPlayed,
            opponentSecrets: opponentSecrets,
            opponentAuras: opponentAuras,
            opponentQuests: opponentQuests,
            localBoard: localBoard,
            opponentBoard: opponentBoard,
            mode: mode,
            gameCreatedToken: gameCreatedToken,
            turnStartedAtSeconds: turnStartedAtSeconds,
            turnStartedAt: turnStartedAt,
            gameStartedAt: gameStartedAt,
            gameEndedAt: gameEndedAt,
            lastEventAt: lastEventAt,
            gameTypeRaw: gameTypeRaw,
            formatTypeRaw: formatTypeRaw,
            buildNumberRaw: buildNumberRaw,
            localInitialDeckRevealed: localInitialDeckRevealed,
            opponentKnownDeck: opponentKnownDeck,
            startOfGameEffects: startOfGameEffects,
            globalEffects: globalEffects,
            copyEvents: copyEvents,
            burnedCards: burnedCards,
            tornCards: tornCards,
            choiceRecords: choiceRecords,
            playEvents: playEvents,
            opponentDeckGuess: opponentDeckGuess,
            localCounters: localCounters,
            opponentCounters: opponentCounters,
            localPeaks: localPeaks,
            opponentPeaks: opponentPeaks,
            secretCandidates: secretCandidates,
            opponentDeckPlan: opponentDeckPlan,
            opponentPlanProgress: opponentPlanProgress,
            deckInsertionEvents: deckInsertionEvents
        )
        if excess > 0 {
            resultSnapshot.uncertainDeckIDs = expected.map { $0.cardID }.sorted {
                (cardDB.card(id: $0)?.cost ?? 0, $0) < (cardDB.card(id: $1)?.cost ?? 0, $1)
            }
            resultSnapshot.uncertainDeckNames = resultSnapshot.uncertainDeckIDs.map { cardDB.displayName(for: $0) }
        }
        return resultSnapshot
    }
}
