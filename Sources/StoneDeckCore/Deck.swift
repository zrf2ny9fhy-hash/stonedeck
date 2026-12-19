import Foundation

public struct DeckCardEntry: Codable, Hashable, Sendable {
    public let cardID: String
    public let count: Int

    public init(cardID: String, count: Int) {
        self.cardID = cardID
        self.count = count
    }
}

public struct Deck: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var heroClass: HeroClass?
    public var cards: [DeckCardEntry]
    public var format: String?
    public var createdAt: Date
    /// 来自炉石收藏时的 Blizzard deck ID；手动导入/自动学习的卡组为 nil。
    public var externalID: String?
    /// 卡组代码（deckstring）。导入代码/收藏卡组时保留原样；文本导入/学习卡组可按需生成。
    public var code: String?
    /// 历史战绩使用的卡组身份键（例如自动学习转正后可沿用 learned:<id>）；nil 时按 externalID / UUID 计算。
    public var historyKey: String?

    public init(id: UUID = UUID(), name: String, heroClass: HeroClass?, cards: [DeckCardEntry], format: String? = nil, createdAt: Date = Date(), externalID: String? = nil, code: String? = nil, historyKey: String? = nil) {
        self.id = id
        self.name = name
        self.heroClass = heroClass
        self.cards = cards
        self.format = format
        self.createdAt = createdAt
        self.externalID = externalID
        self.code = code
        self.historyKey = historyKey
    }

    public var totalCards: Int { cards.reduce(0) { $0 + $1.count } }

    /// 以「CardID -> 数量」表达，便于和日志中的初始牌库比较。
    public var cardCounts: [String: Int] {
        var out: [String: Int] = [:]
        for c in cards { out[c.cardID, default: 0] += c.count }
        return out
    }

    /// 把牌库内容整理成按费用、名称排序的条目。
    public func sortedEntries(cardDB: CardDB = .shared) -> [DeckCardEntry] {
        cards.sorted {
            let a = cardDB.card(id: $0.cardID)
            let b = cardDB.card(id: $1.cardID)
            let ca = a?.cost ?? 0, cb = b?.cost ?? 0
            if ca != cb { return ca < cb }
            return cardDB.displayName(for: $0.cardID) < cardDB.displayName(for: $1.cardID)
        }
    }

    public func matches(cardCounts other: [String: Int]) -> Bool {
        let mine = cardCounts
        let allKeys = Set(mine.keys).union(other.keys)
        for key in allKeys where (mine[key] ?? 0) != (other[key] ?? 0) {
            return false
        }
        return true
    }
}

/// 死亡骑士套牌的符文需求：每色取所有牌中的最大需求。
/// 炉石的符文是 3 个槽位，不是把所有牌的符文相加；例如两张 1 血牌仍只需要 1 血。
public struct DeckRuneRequirement: Equatable, Sendable {
    public let blood: Int
    public let frost: Int
    public let unholy: Int

    public var total: Int { blood + frost + unholy }
    public var isValid: Bool { total <= 3 }

    public init(blood: Int = 0, frost: Int = 0, unholy: Int = 0) {
        self.blood = blood
        self.frost = frost
        self.unholy = unholy
    }
}

public extension Deck {
    func runeRequirement(cardDB: CardDB = .shared) -> DeckRuneRequirement {
        var blood = 0, frost = 0, unholy = 0
        for entry in cards {
            guard let rune = cardDB.card(id: entry.cardID)?.runeCost else { continue }
            blood = max(blood, rune.blood)
            frost = max(frost, rune.frost)
            unholy = max(unholy, rune.unholy)
        }
        return DeckRuneRequirement(blood: blood, frost: frost, unholy: unholy)
    }
}

public struct DeckImportOutcome: Sendable {
    public let deck: Deck
    public let unknown: [String]
    public let requestedCount: Int
}

public enum DeckImportError: Error, LocalizedError, Equatable {
    case emptyInput
    case invalidDeckstring
    case noRecognizedCards
    case textTooLong

    public var errorDescription: String? {
        switch self {
        case .emptyInput: return "请粘贴卡组代码或卡组文本"
        case .invalidDeckstring: return "卡组代码格式无法识别，请检查是否完整"
        case .noRecognizedCards: return "没有识别出任何卡牌"
        case .textTooLong: return "卡组文本过长"
        }
    }
}

/// 炉石卡组代码（deckstring）与中文/英文卡组文本解析器。
public enum DecklistImporter {

    public static func importDeck(from rawText: String, cardDB: CardDB = .shared, fallbackName: String? = nil) throws -> DeckImportOutcome {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw DeckImportError.emptyInput }
        guard text.utf16.count < 20_000 else { throw DeckImportError.textTooLong }

        // 先找卡组代码：任意一行以 AA 开头且足够长
        if let codeLine = text.components(separatedBy: .newlines)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { $0.hasPrefix("AA") && $0.count >= 24 && isBase64Like($0) }) {
            return try importDeckstring(codeLine, cardDB: cardDB, fallbackName: fallbackName)
        }
        if text.hasPrefix("AA") && text.count >= 24 && !text.contains("\n") && isBase64Like(text) {
            return try importDeckstring(text, cardDB: cardDB, fallbackName: fallbackName)
        }
        return try importDeckText(text, cardDB: cardDB, fallbackName: fallbackName)
    }

    // MARK: - Deckstring

    public static func importDeckstring(_ rawCode: String, cardDB: CardDB = .shared, fallbackName: String? = nil) throws -> DeckImportOutcome {
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let decoded = try decodeDeckstring(code)

        var unknown: [String] = []
        var counts: [String: Int] = [:]
        var classVotes: [HeroClass: Int] = [:]
        var heroClass: HeroClass?
        var requested = 0

        for heroDbf in decoded.heroes {
            if let card = cardDB.card(dbfId: heroDbf), let hc = cardDB.heroClass(forCardID: card.id) {
                heroClass = hc
            }
        }
        for item in decoded.cards {
            guard let card = cardDB.card(dbfId: item.dbfId), !card.id.isEmpty else {
                unknown.append("#\(item.dbfId)")
                requested += item.count
                continue
            }
            requested += item.count
            // 幸运币等非牌库卡牌不计入
            if card.id == "GAME_005" { continue }
            counts[card.id, default: 0] += item.count
            if let cc = card.cardClass, let hc = HeroClass(rawValue: cc), hc != .neutral {
                classVotes[hc, default: 0] += item.count
            }
        }
        if heroClass == nil || heroClass == .neutral {
            heroClass = classVotes.max(by: { $0.value < $1.value })?.key
        }
        guard !counts.isEmpty else { throw DeckImportError.noRecognizedCards }

        let entries = counts.map { DeckCardEntry(cardID: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                let ca = cardDB.cost(for: lhs.cardID), cb = cardDB.cost(for: rhs.cardID)
                if ca != cb { return ca < cb }
                return cardDB.displayName(for: lhs.cardID) < cardDB.displayName(for: rhs.cardID)
            }
        let formatText: String?
        switch decoded.format {
        case 1: formatText = "狂野"
        case 2: formatText = "标准"
        case 3: formatText = "经典"
        default: formatText = nil
        }
        let autoName: String
        if let fallbackName, !fallbackName.trimmingCharacters(in: .whitespaces).isEmpty {
            autoName = fallbackName
        } else if let hc = heroClass, hc != .neutral {
            autoName = "\(hc.displayName)卡组"
        } else {
            autoName = "导入的卡组"
        }
        let deck = Deck(name: autoName, heroClass: heroClass, cards: entries, format: formatText, code: code)
        return DeckImportOutcome(deck: deck, unknown: unknown, requestedCount: requested)
    }

    /// 解码 deckstring，返回英雄 dbfId 列表与卡牌列表（含数量）。支持 v1 / v2（忽略附加的备牌数据）。
    public static func decodeDeckstring(_ rawCode: String) throws -> (version: Int, format: Int, heroes: [Int], cards: [(dbfId: Int, count: Int)]) {
        var code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        // 去掉非 base64 字符
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
        code = String(code.filter { allowed.contains($0) })
        while code.count % 4 != 0 { code.append("=") }
        guard let data = Data(base64Encoded: code), !data.isEmpty else {
            throw DeckImportError.invalidDeckstring
        }
        let bytes = [UInt8](data)
        var pos = 0
        func readVarint() throws -> Int {
            var result = 0
            var shift = 0
            while true {
                guard pos < bytes.count, shift <= 35 else { throw DeckImportError.invalidDeckstring }
                let b = bytes[pos]
                pos += 1
                result |= Int(b & 0x7F) << shift
                if b & 0x80 == 0 { break }
                shift += 7
            }
            return result
        }
        _ = try readVarint()          // reserved
        let version = try readVarint()
        guard version >= 1, version <= 2 else { throw DeckImportError.invalidDeckstring }
        let format = try readVarint()
        let numHeroes = try readVarint()
        guard numHeroes >= 0, numHeroes <= 16 else { throw DeckImportError.invalidDeckstring }
        var heroes: [Int] = []
        for _ in 0..<numHeroes { heroes.append(try readVarint()) }

        var cards: [(dbfId: Int, count: Int)] = []
        // 卡牌区按 deckstring 规范依次是：单张区、双张区、n 张区（每区都是「数量 + 数组」）。
        let singleCount = try readVarint()
        guard singleCount >= 0, singleCount <= 128 else { throw DeckImportError.invalidDeckstring }
        for _ in 0..<singleCount {
            cards.append((try readVarint(), 1))
        }
        let doubleCount = try readVarint()
        guard doubleCount >= 0, doubleCount <= 128 else { throw DeckImportError.invalidDeckstring }
        for _ in 0..<doubleCount {
            cards.append((try readVarint(), 2))
        }
        if pos < bytes.count {
            let nCount = try readVarint()
            guard nCount >= 0, nCount <= 128 else { throw DeckImportError.invalidDeckstring }
            for _ in 0..<nCount {
                let dbf = try readVarint()
                let count = try readVarint()
                cards.append((dbf, count))
            }
        }
        return (version, format, heroes, cards)
    }

    // MARK: - Text decklist

    public static func importDeckText(_ text: String, cardDB: CardDB = .shared, fallbackName: String? = nil) throws -> DeckImportOutcome {
        var deckName: String?
        var headerClass: HeroClass?
        var formatText: String?
        var counts: [String: Int] = [:]
        var unknown: [String] = []
        var requested = 0
        var classVotes: [HeroClass: Int] = [:]
        var parsedAnyLine = false

        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("###") {
                let n = line.replacingOccurrences(of: "###", with: "").trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { deckName = n }
                continue
            }
            // 炉石游戏内导出的列表每行以 "# " 开头
            if line.hasPrefix("#") {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                if line.isEmpty { continue }
            }
            if line.contains("职业：") || line.contains("職業：") || line.uppercased().contains("CLASS:") {
                let value = line.components(separatedBy: CharacterSet(charactersIn: "：:")).last ?? ""
                headerClass = HeroClass(logValue: value.trimmingCharacters(in: .whitespaces))
                continue
            }
            if line.contains("模式：") || line.uppercased().contains("FORMAT:") {
                let value = line.components(separatedBy: CharacterSet(charactersIn: "：:")).last ?? ""
                let up = value.uppercased()
                if value.contains("狂野") || up.contains("WILD") {
                    formatText = "狂野"
                } else if value.contains("标准") || up.contains("STANDARD") {
                    formatText = "标准"
                } else if value.contains("经典") || up.contains("CLASSIC") {
                    formatText = "经典"
                } else if value.contains("幻变") || up.contains("TWIST") {
                    formatText = "幻变"
                }
                continue
            }
            if line.hasPrefix("AA") && line.count >= 24 && isBase64Like(line) {
                // 嵌在文本中的 deckstring
                let sub = try importDeckstring(line, cardDB: cardDB, fallbackName: fallbackName)
                return sub
            }

            parsedAnyLine = true
            var count = 1
            var rest = line

            // 数量前缀：2x / 2× / 2 x / 2*
            if let (c, remainder) = parseCountPrefix(rest) {
                count = c
                rest = remainder
            }
            // 费用标记：(1) （1） [1]
            rest = stripCostPrefix(rest)
            // 行尾注释（如 " # 核心系列"）
            if let hash = rest.range(of: " #") {
                rest = String(rest[..<hash.lowerBound])
            }
            rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            // 去掉英雄/卡牌后缀标记（如 "(Core)" 之类）
            guard !rest.isEmpty else { continue }

            if let card = cardDB.find(byName: rest) {
                counts[card.id, default: 0] += count
                requested += count
                if let cc = card.cardClass, let hc = HeroClass(rawValue: cc), hc != .neutral {
                    classVotes[hc, default: 0] += count
                }
            } else if let (name, card) = findLoose(named: rest, in: cardDB) {
                counts[card.id, default: 0] += count
                requested += count
                if let cc = card.cardClass, let hc = HeroClass(rawValue: cc), hc != .neutral {
                    classVotes[hc, default: 0] += count
                }
                _ = name
            } else {
                unknown.append(rest)
                requested += count
            }
        }

        guard parsedAnyLine, !counts.isEmpty else {
            if !unknown.isEmpty { throw DeckImportError.noRecognizedCards }
            throw DeckImportError.emptyInput
        }

        var heroClass = headerClass
        if heroClass == nil || heroClass == .neutral {
            heroClass = classVotes.max(by: { $0.value < $1.value })?.key
        }
        let entries = counts.map { DeckCardEntry(cardID: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                let ca = cardDB.cost(for: lhs.cardID), cb = cardDB.cost(for: rhs.cardID)
                if ca != cb { return ca < cb }
                return cardDB.displayName(for: lhs.cardID) < cardDB.displayName(for: rhs.cardID)
            }
        let autoName: String
        if let fallbackName, !fallbackName.trimmingCharacters(in: .whitespaces).isEmpty {
            autoName = fallbackName
        } else if let n = deckName, !n.isEmpty {
            autoName = n.replacingOccurrences(of: "自定义", with: "").trimmingCharacters(in: .whitespaces).isEmpty ? "导入的卡组" : n
        } else if let hc = heroClass, hc != .neutral {
            autoName = "\(hc.displayName)卡组"
        } else {
            autoName = "导入的卡组"
        }
        var deck = Deck(name: autoName, heroClass: heroClass, cards: entries, format: formatText)
        // 文本导入没有原始代码：按卡牌、职业与模式生成一份可复制的 deckstring。
        deck.code = DecklistExporter.deckstring(for: deck)
        return DeckImportOutcome(deck: deck, unknown: unknown, requestedCount: requested)
    }

    private static func parseCountPrefix(_ line: String) -> (Int, String)? {
        let chars = Array(line)
        var idx = 0
        while idx < chars.count, chars[idx].isNumber { idx += 1 }
        guard idx > 0, idx <= 2, let count = Int(String(chars[0..<idx])), count >= 1, count <= 10 else { return nil }
        // 数字后面必须紧跟 x / ×，或空格（如 "2 银色侍从" 不常见，这里要求 x）
        guard idx < chars.count else { return nil }
        let marker = chars[idx]
        guard marker == "x" || marker == "X" || marker == "×" || marker == "*" else { return nil }
        var next = idx + 1
        while next < chars.count, chars[next] == " " { next += 1 }
        return (count, String(chars[next...]))
    }

    private static func stripCostPrefix(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return s }
        let pairs: [(Character, Character)] = [("(", ")"), ("（", "）"), ("[", "]"), ("【", "】")]
        for (open, close) in pairs {
            if s.first == open, let closeIdx = s.firstIndex(of: close) {
                let inside = s[s.index(after: s.startIndex)..<closeIdx].trimmingCharacters(in: .whitespaces)
                if Int(inside) != nil {
                    var rest = s[s.index(after: closeIdx)...]
                    rest = rest.drop(while: { $0 == " " || $0 == "-" || $0 == "：" || $0 == ":" })
                    return String(rest)
                }
            }
        }
        return s
    }

    /// 宽松匹配：如文本中带 "（核心）"、"(Wild)" 或异体符号（·/・/‧）时仍能命中。
    private static func findLoose(named raw: String, in db: CardDB) -> (String, CardInfo)? {
        var name = raw
        // 去掉行尾括号内容
        if let open = name.lastIndex(where: { $0 == "(" || $0 == "（" }), name.hasSuffix(")") || name.hasSuffix("）") {
            name = String(name[..<open]).trimmingCharacters(in: .whitespaces)
        }
        if let card = db.find(byName: name) { return (name, card) }
        // 归一化后前缀匹配（处理 "提里奥·弗丁" 等标点差异已由 normalizeName 处理）
        let key = CardDB.normalizeName(name)
        guard key.count >= 2 else { return nil }
        // 通过遍历全部卡牌做前缀/包含匹配的成本较高，这里仅对短列表做兜底：
        // 使用名称的「首 2 字 + 尾 1 字」无法索引，直接返回 nil。
        return nil
    }

    private static func isBase64Like(_ s: String) -> Bool {
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=-_")
        return s.allSatisfy { allowed.contains($0) }
    }
}
