import Foundation

/// 奥秘助手：对手有尚未揭晓的奥秘时，按职业 / 模式 / 已打出牌筛出可能的候选。
/// 候选 ≠ 确定答案，界面必须标注「候选」。
public struct SecretCandidate: Identifiable, Hashable, Sendable {
    public let cardID: String
    public let name: String
    public let cost: Int
    /// 被排除的候选（本局已经触发过、或与已打出的限定理不合）
    public let isExcluded: Bool
    public let reason: String?

    public var id: String { cardID }

    public init(cardID: String, name: String, cost: Int, isExcluded: Bool = false, reason: String? = nil) {
        self.cardID = cardID
        self.name = name
        self.cost = cost
        self.isExcluded = isExcluded
        self.reason = reason
    }
}

public enum SecretHelper {
    /// 「火焰奥秘」「冰霜奥秘」这类文本会把候选限定到对应法术派系。
    private static let schoolTokens: [(String, String)] = [
        ("火焰", "FIRE"), ("冰霜", "FROST"), ("奥术", "ARCANE"), ("自然", "NATURE"),
        ("暗影", "SHADOW"), ("神圣", "HOLY"), ("邪能", "FEL"),
    ]

    /// 从已打出的卡牌文本里找出「X奥秘」的派系限制（取最后出现的，通常是最新打出的牌）。
    public static func narrowedSchool(fromPlayedTexts texts: [String]) -> (token: String, school: String)? {
        for text in texts.reversed() {
            for (token, school) in schoolTokens where text.contains("\(token)奥秘") {
                return (token, school)
            }
        }
        return nil
    }

    /// 生成候选列表。
    /// - Parameters:
    ///   - heroClass: 对手职业（中立 / 未知时返回空）
    ///   - standardOnly: 标准模式只列标准合法的奥秘
    ///   - playedTexts: 对手已打出卡牌的纯文本（用于按「X奥秘」缩小候选）
    ///   - excludedCardIDs: 本局已经触发过的奥秘 / 已经确认在场上的奥秘
    public static func candidates(
        heroClass: HeroClass,
        standardOnly: Bool,
        arenaOnly: Bool = false,
        wildOnly: Bool = false,
        playedTexts: [String] = [],
        excludedCardIDs: Set<String> = [],
        cardDB: CardDB = .shared
    ) -> [SecretCandidate] {
        guard heroClass != .neutral else { return [] }
        let pool = cardDB.secretCards(for: heroClass, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly)
        guard !pool.isEmpty else { return [] }
        let narrowed = narrowedSchool(fromPlayedTexts: playedTexts)

        var out: [SecretCandidate] = []
        for card in pool {
            let name = cardDB.displayName(for: card.id)
            var excluded = false
            var reason: String?
            if excludedCardIDs.contains(card.id) {
                excluded = true
                reason = "本局已经出现过"
            } else if let narrowed {
                let school = (card.spellSchool ?? "").uppercased()
                if school != narrowed.school {
                    excluded = true
                    reason = "已限定为\(narrowed.token)奥秘"
                }
            }
            out.append(SecretCandidate(cardID: card.id, name: name, cost: card.cost ?? 0, isExcluded: excluded, reason: reason))
        }
        out.sort { lhs, rhs in
            if lhs.isExcluded != rhs.isExcluded { return !lhs.isExcluded }
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            return lhs.name < rhs.name
        }
        return out
    }

    /// 仅影响当前显示的手动排除：不改变日志事实，也不写回 SecretCandidate 的原始判断。
    public static func manuallyExcluding(_ candidates: [SecretCandidate], cardIDs: Set<String>) -> [SecretCandidate] {
        guard !cardIDs.isEmpty else { return candidates }
        return candidates.map { candidate in
            guard cardIDs.contains(candidate.cardID) else { return candidate }
            return SecretCandidate(
                cardID: candidate.cardID,
                name: candidate.name,
                cost: candidate.cost,
                isExcluded: true,
                reason: candidate.reason ?? "手动标记为已排除"
            )
        }.sorted { lhs, rhs in
            if lhs.isExcluded != rhs.isExcluded { return !lhs.isExcluded }
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            return lhs.name < rhs.name
        }
    }
}
