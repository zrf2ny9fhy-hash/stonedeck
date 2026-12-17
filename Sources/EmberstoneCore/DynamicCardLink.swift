import Foundation

/// 解析「你/你对手使用的上一张…牌」这类动态引用。
public struct DynamicCardLinkPredicate: Equatable, Sendable {
    public let ownerIsSelf: Bool
    public let cost: Int?
    public let cardType: String?
    public let requiresDeathrattle: Bool
    public let requiresAnotherClass: Bool
    /// 只检查紧邻的上一张牌（例如“如果你使用的上一张牌…”）；
    /// 否则向前搜符合条件的那一张（例如“上一张法力值消耗为（1）的牌”）。
    public let immediateOnly: Bool
}

public enum DynamicCardLink {
    public static func predicate(for rawText: String) -> DynamicCardLinkPredicate? {
        let text = CardText.stripMarkup(rawText)
        guard let anchor = text.range(of: "上一张") else { return nil }
        let before = String(text[..<anchor.lowerBound])
        let clause = before.split(whereSeparator: { "。；;\n".contains($0) }).last.map(String.init) ?? before
        let mentionsOpponent = clause.contains("对手")
        guard mentionsOpponent || clause.contains("你") else { return nil }

        let tail = String(text[anchor.upperBound...])
        let phrase = String(tail.prefix { !"。；;\n".contains($0) })
        let cardType: String? = phrase.contains("随从牌") ? "MINION"
            : phrase.contains("法术牌") ? "SPELL"
            : phrase.contains("武器牌") ? "WEAPON"
            : phrase.contains("地标牌") ? "LOCATION"
            : nil
        return DynamicCardLinkPredicate(
            ownerIsSelf: !mentionsOpponent,
            cost: costRequirement(in: phrase),
            cardType: cardType,
            requiresDeathrattle: phrase.contains("亡语"),
            requiresAnotherClass: phrase.contains("另一职业"),
            immediateOnly: phrase.hasPrefix("牌")
        )
    }

    public static func referencedCardID(
        sourceCardID: String,
        sourceIsLocal: Bool,
        playEvents: [PlayEvent],
        localPlayerID: Int,
        opponentPlayerID: Int,
        cardDB: CardDB
    ) -> String? {
        guard let source = cardDB.card(id: sourceCardID),
              let predicate = predicate(for: source.plainText) else { return nil }
        let targetPlayerID = predicate.ownerIsSelf
            ? (sourceIsLocal ? localPlayerID : opponentPlayerID)
            : (sourceIsLocal ? opponentPlayerID : localPlayerID)

        func matches(_ event: PlayEvent) -> Bool {
            guard let cardID = event.cardID, !cardID.isEmpty,
                  let info = cardDB.card(id: cardID) else { return false }
            if let cost = predicate.cost {
                let actual = event.cost ?? info.cost
                if actual != cost { return false }
            }
            if let cardType = predicate.cardType,
               (info.type ?? "").uppercased() != cardType { return false }
            if predicate.requiresDeathrattle,
               !(info.mechanics ?? []).contains("DEATHRATTLE") { return false }
            if predicate.requiresAnotherClass, !isAnotherClass(info, than: source) { return false }
            return true
        }

        if predicate.immediateOnly {
            guard let last = playEvents.reversed().first(where: { $0.playerEntityID == targetPlayerID }),
                  matches(last) else { return nil }
            return last.cardID
        }
        return playEvents.reversed().first(where: { $0.playerEntityID == targetPlayerID && matches($0) })?.cardID
    }

    private static func costRequirement(in phrase: String) -> Int? {
        guard let range = phrase.range(of: "法力值消耗为") else { return nil }
        var index = range.upperBound
        while index < phrase.endIndex, " （(".contains(phrase[index]) {
            index = phrase.index(after: index)
        }
        var digits = ""
        while index < phrase.endIndex, phrase[index].isNumber {
            digits.append(phrase[index])
            index = phrase.index(after: index)
        }
        return Int(digits)
    }

    private static func isAnotherClass(_ info: CardInfo, than source: CardInfo) -> Bool {
        guard let sourceClass = source.cardClass?.uppercased(),
              sourceClass != "NEUTRAL" else { return false }
        let classes = info.classNames.map { $0.uppercased() }
        return classes.contains(where: { $0 != "NEUTRAL" }) && !classes.contains(sourceClass)
    }
}
