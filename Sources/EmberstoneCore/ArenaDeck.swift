import Foundation

/// 竞技场套牌快照：选牌完成 / 点击开始匹配时炉石日志里带着完整 30 张牌表，
/// 按竞技场套牌 ID 保存到本机，供「竞技场战绩」的套牌详情与单轮详情使用。
public struct ArenaDeckRecord: Codable, Equatable, Sendable {
    /// 炉石竞技场套牌 ID（Decks.log / Arena.log 的 Deck ID），不含 `blizzard:` 前缀。
    public var deckID: String
    public var name: String
    public var heroClassRaw: String?
    public var code: String?
    public var cards: [DeckCardEntry]
    public var savedAt: Date

    public init(deckID: String, name: String, heroClassRaw: String?, code: String?, cards: [DeckCardEntry], savedAt: Date = Date()) {
        self.deckID = deckID
        self.name = name
        self.heroClassRaw = heroClassRaw
        self.code = code
        self.cards = cards
        self.savedAt = savedAt
    }

    public var heroClass: HeroClass? {
        heroClassRaw.flatMap { HeroClass(rawValue: $0) }
    }
}

public enum ArenaDeckStore {
    /// 读取本机保存的竞技场套牌（损坏 / 不存在时返回空）。
    public static func load(from url: URL) -> [String: ArenaDeckRecord] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: ArenaDeckRecord].self, from: data)) ?? [:]
    }

    public static func save(_ records: [String: ArenaDeckRecord], to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
