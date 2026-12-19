import Foundation

/// A13：用户手动导入的对手牌表。
///
/// 只在本机保存，不上传、不参与任何上传字段；它与日志确认的「已知牌」严格区分：
/// 牌表只是用户提供的预期清单，显示时标注「牌表」，不把牌表里的牌当成已抽到/已确认。
public struct OpponentDeckPlan: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var heroClassRaw: String?
    public var format: String?
    /// 原始卡组代码（若有），便于复制/复用。
    public var code: String?
    /// CardID → 张数（只含已识别的牌；未能识别的行数见 `unknownCount`，不伪造卡牌）。
    public var cards: [String: Int]
    public var unknownCount: Int
    public var importedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        heroClassRaw: String? = nil,
        format: String? = nil,
        code: String? = nil,
        cards: [String: Int],
        unknownCount: Int = 0,
        importedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.heroClassRaw = heroClassRaw
        self.format = format
        self.code = code
        self.cards = cards
        self.unknownCount = unknownCount
        self.importedAt = importedAt
    }

    public var totalCards: Int { cards.values.reduce(0, +) }

    /// 牌表职业；未指定或中立视为「未知」（不对职业做限制）。
    public var heroClass: HeroClass? {
        guard let raw = heroClassRaw, let hc = HeroClass(rawValue: raw), hc != .neutral else { return nil }
        return hc
    }

    /// 从卡组导入结果构造对手牌表（复用 `DecklistImporter` 的代码/文本解析）。
    public static func make(from outcome: DeckImportOutcome, name: String? = nil, importedAt: Date = Date()) -> OpponentDeckPlan {
        let deck = outcome.deck
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return OpponentDeckPlan(
            name: trimmed.isEmpty ? deck.name : trimmed,
            heroClassRaw: deck.heroClass?.rawValue,
            format: deck.format,
            code: deck.code,
            cards: deck.cardCounts,
            unknownCount: outcome.unknown.count,
            importedAt: importedAt
        )
    }
}

/// 按导入牌表推算出的对手牌库剩余。
/// 只是「牌表 − 已确认离开牌库的牌」，**不是**日志确认的牌库；未知手牌/未知牌库不猜。
public struct OpponentPlanProgress: Equatable, Sendable {
    public let planID: UUID
    public let planName: String
    public let heroClassRaw: String?
    public let totalCards: Int
    /// 已确认离开牌库（已打出、已揭示在手、被爆/被撕）的张数。
    public let seenCount: Int
    public let remainingStacks: [CardStack]

    public init(planID: UUID, planName: String, heroClassRaw: String?, totalCards: Int, seenCount: Int, remainingStacks: [CardStack]) {
        self.planID = planID
        self.planName = planName
        self.heroClassRaw = heroClassRaw
        self.totalCards = totalCards
        self.seenCount = seenCount
        self.remainingStacks = remainingStacks
    }

    public var remainingCount: Int { remainingStacks.reduce(0) { $0 + $1.count } }
}

public enum OpponentDeckPlanResolver {
    /// 牌表是否适用于当前对局：
    /// - 牌表未指定职业 → 适用；
    /// - 牌表带职业 → 对手职业已知且与牌表一致才适用（不一致或未知都不自动套用，避免张冠李戴）。
    public static func applies(plan: OpponentDeckPlan, snapshot: GameSnapshot) -> Bool {
        guard let planClass = plan.heroClass else { return true }
        let oppClass = snapshot.opponent.heroClass
        guard oppClass != .neutral else { return false }
        return planClass == oppClass
    }

    /// 把对手牌表挂到快照上并计算剩余。不适用时清空这两个字段。
    public static func applying(plan: OpponentDeckPlan?, to snapshot: GameSnapshot, cardDB: CardDB = .shared) -> GameSnapshot {
        var copy = snapshot
        guard let plan, applies(plan: plan, snapshot: snapshot) else {
            copy.opponentDeckPlan = nil
            copy.opponentPlanProgress = nil
            return copy
        }
        copy.opponentDeckPlan = plan
        copy.opponentPlanProgress = progress(plan: plan, snapshot: snapshot, cardDB: cardDB)
        return copy
    }

    /// 从牌表中扣除「已确认离开对手牌库」的牌：
    /// 对手已打出的牌、奥秘、已揭示在对手手牌里的牌、从对手牌库被爆掉/被撕掉的牌。
    /// 牌表里没有的牌（衍生/生成/幸运币）不影响扣除；未知手牌与未知牌库不猜。
    public static func progress(plan: OpponentDeckPlan, snapshot: GameSnapshot, cardDB: CardDB = .shared) -> OpponentPlanProgress {
        var remaining = plan.cards

        func consume(_ cardID: String?) {
            guard let cid = cardID, let cur = remaining[cid], cur > 0 else { return }
            if cur <= 1 { remaining.removeValue(forKey: cid) } else { remaining[cid] = cur - 1 }
        }

        for played in snapshot.opponentPlayed { consume(played.cardID) }
        for secret in snapshot.opponentSecrets { consume(secret.cardID) }
        for hand in snapshot.opponentKnownHand where !hand.isCoin { consume(hand.cardID) }
        for burned in snapshot.burnedCards where !burned.ownerIsLocal && burned.fromDeck { consume(burned.cardID) }
        for torn in snapshot.tornCards where !torn.ownerIsLocal && torn.fromDeck { consume(torn.cardID) }

        let stacks: [CardStack] = remaining.map { cardID, count in
            let info = cardDB.card(id: cardID)
            return CardStack(
                id: "opp-plan|\(cardID)",
                cardID: cardID,
                name: cardDB.displayName(for: cardID),
                cost: info?.cost ?? 0,
                count: count,
                rarity: info?.rarity,
                text: info?.text,
                isGenerated: false
            )
        }.sorted { lhs, rhs in
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            return lhs.cardID < rhs.cardID
        }
        let total = plan.totalCards
        let left = stacks.reduce(0) { $0 + $1.count }
        return OpponentPlanProgress(
            planID: plan.id,
            planName: plan.name,
            heroClassRaw: plan.heroClassRaw,
            totalCards: total,
            seenCount: max(0, total - left),
            remainingStacks: stacks
        )
    }
}

/// `opponent_plans.json` 的本地信封（带 schemaVersion，便于以后迁移）。
public struct OpponentDeckPlanStoreFile: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var activePlanID: UUID?
    public var plans: [OpponentDeckPlan]

    public init(schemaVersion: Int = 1, activePlanID: UUID? = nil, plans: [OpponentDeckPlan] = []) {
        self.schemaVersion = schemaVersion
        self.activePlanID = activePlanID
        self.plans = plans
    }
}

public enum OpponentDeckPlanStore {
    /// 最多保留最近导入的几份牌表，避免无限增长。
    public static let maxSavedPlans = 8

    public static func encode(activePlanID: UUID?, plans: [OpponentDeckPlan]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(OpponentDeckPlanStoreFile(activePlanID: activePlanID, plans: plans))
    }

    /// 容错解码：优先读信封；旧/损坏格式返回 nil（调用方保留空状态，不崩溃）。
    public static func decode(_ data: Data) -> OpponentDeckPlanStoreFile? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let file = try? decoder.decode(OpponentDeckPlanStoreFile.self, from: data) {
            return file
        }
        // 兼容裸数组（早期可能的写法）
        if let plans = try? decoder.decode([OpponentDeckPlan].self, from: data) {
            return OpponentDeckPlanStoreFile(activePlanID: nil, plans: plans)
        }
        return nil
    }

    /// 合并新导入的牌表：同名且同牌 → 更新原条目（保留 id）；否则插入到最前，并裁剪到上限。
    public static func upserting(_ plan: OpponentDeckPlan, into plans: [OpponentDeckPlan]) -> [OpponentDeckPlan] {
        var out = plans
        if let idx = out.firstIndex(where: { $0.id == plan.id || ($0.name == plan.name && $0.cards == plan.cards) }) {
            var updated = plan
            updated.id = out[idx].id
            out[idx] = updated
            out.remove(at: idx)
            out.insert(updated, at: 0)
        } else {
            out.insert(plan, at: 0)
        }
        if out.count > maxSavedPlans { out = Array(out.prefix(maxSavedPlans)) }
        return out
    }
}
