import Foundation

/// 套牌编辑器右侧套牌列表的一行 OCR 文本；坐标为该裁剪区域的归一化坐标（原点左上）。
public struct DeckEditorOCRToken: Equatable, Sendable {
    public var text: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public var centerY: Double { y + height / 2 }

    public init(text: String, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct DeckEditorOCRDeck: Equatable, Sendable {
    public var name: String
    public var heroClass: HeroClass?
    public var cards: [DeckCardEntry]
    public var total: Int?
}

/// 解析炉石套牌编辑器右侧面板的 OCR。
/// 只有看到「卡牌」计数（如 `5/30 卡牌`）才认为是编辑器，避免误识别收藏/选牌页。
public enum DeckEditorOCRParser {
    public static func parse(
        tokens: [DeckEditorOCRToken],
        cardDB: CardDB = .shared
    ) -> DeckEditorOCRDeck? {
        guard tokens.contains(where: { text in
            let n = DeckSelectionMatch.normalize(text.text)
            return n.contains("卡牌") || text.text.contains("卡牌")
        }) else { return nil }
        // 编辑器底部有「完成」；竞技场选牌页只有「返回」，据此避免把选牌界面当套牌编辑器。
        guard tokens.contains(where: { $0.text.contains("完成") }) else { return nil }

        // 这行同时出现在普通选牌（如 5/30 卡牌）和编辑器中；调用方只把右侧面板送进来。
        let total = tokens.compactMap { token -> Int? in
            guard token.text.contains("/") else { return nil }
            return token.text.split(separator: "/").first.flatMap {
                Int($0.filter { $0.isNumber })
            }
        }.first

        guard let topY = tokens.map(\.y).min() else { return nil }
        let titleTokens = tokens
            .filter { $0.y <= topY + 0.06 && $0.x < 0.55 && $0.width < 0.6 }
            .sorted { $0.x < $1.x }
        let joinedTitle = titleTokens.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let title = joinedTitle.replacingOccurrences(
            of: "\\s+", with: " ", options: .regularExpression
        )
        let name = title.isEmpty ? "当前编辑套牌" : title

        let names = cardDB.collectibleCardNames()
        let excludedWords = ["完成", "套牌", "卡牌", "符文", "我的", "新套", "返回", "查找", "显示"]
        var counts: [String: (card: CardInfo, count: Int)] = [:]

        for token in tokens {
            let raw = token.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard raw.count >= 2, token.y > topY + 0.045, token.x < 0.55 else { continue }
            guard !excludedWords.contains(where: { raw.contains($0) }) else { continue }
            guard let card = matchCard(raw, names: names, db: cardDB) else { continue }

            // 同行的数量徽章（1 张时炉石不显示数字）。徽章在卡名右侧。
            let rowNumbers = tokens.compactMap { candidate -> Int? in
                guard candidate.x > token.x + token.width * 0.85,
                      abs(candidate.centerY - token.centerY) < max(0.012, token.height * 0.8),
                      candidate.text.allSatisfy({ $0.isNumber }),
                      let value = Int(candidate.text), (1...99).contains(value) else { return nil }
                return value
            }
            let count = rowNumbers.first ?? 1
            if let old = counts[card.id], old.count >= count { continue }
            counts[card.id] = (card, count)
        }

        guard !counts.isEmpty else { return nil }
        let entries = counts.values
            .map { DeckCardEntry(cardID: $0.card.id, count: $0.count) }
            .sorted { lhs, rhs in
                let lc = cardDB.cost(for: lhs.cardID), rc = cardDB.cost(for: rhs.cardID)
                if lc != rc { return lc < rc }
                return cardDB.displayName(for: lhs.cardID) < cardDB.displayName(for: rhs.cardID)
            }

        let heroClass = inferHeroClass(title: name, cards: entries, db: cardDB)
        var stableName = name
        if let heroClass {
            // OCR 有时会把「自定义 死亡骑士」连成「自定义死亡骑士」；
            // 炉石默认名带空格，统一成固定写法，避免标题宽度每帧跳动。
            let compact = strippedWhitespace(name)
            if compact == "自定义\(heroClass.displayName)" {
                stableName = "自定义 \(heroClass.displayName)"
            }
        }
        return DeckEditorOCRDeck(name: stableName, heroClass: heroClass, cards: entries, total: total)
    }

    private static func matchCard(_ raw: String, names: [String], db: CardDB) -> CardInfo? {
        if let exact = db.find(byName: raw) { return exact }
        let norm = DeckSelectionMatch.normalize(raw)
        guard norm.count >= 3 else { return nil }
        let pool = names.filter { abs(DeckSelectionMatch.normalize($0).count - norm.count) <= 1 }
        guard let index = DeckSelectionMatch.bestCandidateIndex(ocrLines: [raw], candidates: pool),
              index < pool.count else { return nil }
        return db.find(byName: pool[index])
    }

    private static func inferHeroClass(title: String, cards: [DeckCardEntry], db: CardDB) -> HeroClass? {
        for hero in HeroClass.allCases where hero != .neutral {
            if title.contains(hero.displayName) { return hero }
        }
        let classes = Set(cards.compactMap { db.heroClass(forCardID: $0.cardID) }.filter { $0 != .neutral })
        return classes.count == 1 ? classes.first : nil
    }

    private static func strippedWhitespace(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace })
    }
}
