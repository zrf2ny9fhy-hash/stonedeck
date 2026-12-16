import Foundation

/// 把工具里的卡组还原成炉石可识别的卡组代码（deckstring）。
public enum DecklistExporter {

    /// 有原始代码就原样返回（收藏卡组 / 代码导入的卡组）；否则按当前卡牌与职业生成一份。
    public static func deckstring(for deck: Deck, cardDB: CardDB = .shared) -> String? {
        if let code = deck.code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return code
        }
        return generatedDeckstring(for: deck, cardDB: cardDB)
    }

    public static func generatedDeckstring(for deck: Deck, cardDB: CardDB = .shared) -> String? {
        guard !deck.cards.isEmpty else { return nil }
        let format = formatCode(deck.format, cards: deck.cards, cardDB: cardDB)
        let heroClass: HeroClass? = {
            if let hc = deck.heroClass, hc != .neutral { return hc }
            var votes: [HeroClass: Int] = [:]
            for entry in deck.cards {
                if let hc = cardDB.heroClass(forCardID: entry.cardID), hc != .neutral {
                    votes[hc, default: 0] += entry.count
                }
            }
            return votes.max(by: { $0.value < $1.value })?.key
        }()
        guard let heroClass, let heroDbf = cardDB.defaultHeroDbfId(for: heroClass, standardOnly: format == 2)
                      ?? cardDB.defaultHeroDbfId(for: heroClass, standardOnly: false) else {
            return nil
        }

        var singles: [Int] = []
        var doubles: [Int] = []
        var others: [(dbfId: Int, count: Int)] = []
        for entry in deck.cards {
            guard entry.count > 0, let card = cardDB.card(id: entry.cardID), let dbf = card.dbfId, dbf > 0 else {
                // 有未识别的卡牌时不生成残缺代码，避免复制到炉石后缺牌。
                return nil
            }
            switch entry.count {
            case 1: singles.append(dbf)
            case 2: doubles.append(dbf)
            default: others.append((dbf, entry.count))
            }
        }
        singles.sort()
        doubles.sort()
        others.sort { $0.dbfId < $1.dbfId }

        var bytes: [UInt8] = []
        func writeVarint(_ value: Int) {
            var v = value
            while v >= 0x80 {
                bytes.append(UInt8(v & 0x7F) | 0x80)
                v >>= 7
            }
            bytes.append(UInt8(v & 0x7F))
        }

        writeVarint(0)          // reserved
        writeVarint(1)          // version
        writeVarint(format)
        writeVarint(1)          // heroes
        writeVarint(heroDbf)
        writeVarint(singles.count)
        for id in singles { writeVarint(id) }
        writeVarint(doubles.count)
        for id in doubles { writeVarint(id) }
        writeVarint(others.count)
        for item in others {
            writeVarint(item.dbfId)
            writeVarint(item.count)
        }
        return Data(bytes).base64EncodedString()
    }

    private static func formatCode(_ format: String?, cards: [DeckCardEntry], cardDB: CardDB) -> Int {
        let f = (format ?? "").lowercased()
        if f.contains("狂野") || f.contains("wild") { return 1 }
        if f.contains("经典") || f.contains("classic") { return 3 }
        if f.contains("幻变") || f.contains("twist") { return 4 }
        if f.contains("标准") || f.contains("standard") { return 2 }
        // 没有写模式时：全部是标准合法卡就按标准生成，否则按狂野生成。
        let sets = cardDB.info().standardSets
        guard !sets.isEmpty else { return 1 }
        let allStandard = cards.allSatisfy { entry in
            guard let card = cardDB.card(id: entry.cardID) else { return false }
            return StandardRotation.isStandard(set: card.set, in: sets)
        }
        return allStandard ? 2 : 1
    }
}
