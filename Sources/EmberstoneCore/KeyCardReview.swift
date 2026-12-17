import Foundation

public struct KeyCardDefinition: Codable, Hashable, Sendable {
    public let cardID: String
    public let reason: String
    public let mode: String?
    public let priority: Int
}

public enum KeyCardSource: String, Sendable {
    case curated
    case globalEffect
    case startOfGame
}

/// A8：结算条下方的关键牌回顾项。
public struct KeyCardRecap: Identifiable, Equatable, Sendable {
    public let id: String
    public let cardID: String
    public let name: String
    public let reason: String
    public let ownerIsLocal: Bool
    public let turn: Int
    public let count: Int
    public let priority: Int
    public let source: KeyCardSource
    /// 首次打出的绝对时间；全局/开局自动补充的条目不提供。
    public var at: Date? = nil
}

public enum KeyCardCatalog {
    public static var overrideURL: URL {
        CardDB.overrideDirectory.appendingPathComponent("key_cards_zhCN.json")
    }

    /// 从项目仓库的 main 分支下载的更新表；用户手工覆盖文件仍然优先。
    public static var downloadedURL: URL {
        CardDB.overrideDirectory.appendingPathComponent("key_cards_zhCN.downloaded.json")
    }

    public static let remoteURL = URL(string: "https://raw.githubusercontent.com/zrf2ny9fhy-hash/stonedeck/main/Sources/EmberstoneCore/Resources/key_cards_zhCN.json")!

    public static func load(from url: URL) -> [KeyCardDefinition]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    private static func decode(_ data: Data) -> [KeyCardDefinition]? {
        guard let decoded = try? JSONDecoder().decode([KeyCardDefinition].self, from: data),
              !decoded.isEmpty else { return nil }
        let valid = decoded.allSatisfy { def in
            !def.cardID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !def.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return valid ? decoded : nil
    }

    /// 用户覆盖 > 下载更新 > 随包内置。
    public static func loadBest(
        overrideURL: URL? = nil,
        downloadedURL: URL? = nil,
        bundledURL: URL? = nil
    ) -> [KeyCardDefinition] {
        if let list = load(from: overrideURL ?? Self.overrideURL), !list.isEmpty { return list }
        if let list = load(from: downloadedURL ?? Self.downloadedURL), !list.isEmpty { return list }
        if let url = bundledURL ?? BundledResource.url(forResource: "key_cards_zhCN", withExtension: "json"),
           let list = load(from: url), !list.isEmpty {
            return list
        }
        return []
    }

    /// 校验并安装从远端下载的关键牌表；不覆盖用户手工覆盖文件。
    @discardableResult
    public static func installDownloaded(data: Data, to destination: URL? = nil) throws -> Int {
        guard let list = decode(data), !list.isEmpty else {
            throw NSError(domain: "KeyCardCatalog", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "下载的关键牌数据为空或格式不正确"])
        }
        let fm = FileManager.default
        let target = destination ?? downloadedURL
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
        return list.count
    }

    public static var bundled: [KeyCardDefinition] {
        guard let url = BundledResource.url(forResource: "key_cards_zhCN", withExtension: "json"),
              let list = load(from: url) else { return [] }
        return list
    }

    public static var all: [KeyCardDefinition] { loadBest() }

    public static func allows(_ definition: KeyCardDefinition, mode: PlayMode) -> Bool {
        switch (definition.mode ?? "any").lowercased() {
        case "standard": return mode == .standard
        case "wild": return mode == .wild || mode == .arena || mode == .tavernBrawl
        case "arena": return mode == .arena
        default: return true
        }
    }

    public static func definitions(for mode: PlayMode) -> [KeyCardDefinition] {
        all.filter { allows($0, mode: mode) }
    }
}

public enum KeyCardReviewBuilder {
    public static func build(snapshot: GameSnapshot, cardDB: CardDB = .shared) -> [KeyCardRecap] {
        let defs = Dictionary(
            KeyCardCatalog.definitions(for: snapshot.mode).map { ($0.cardID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var recaps: [String: KeyCardRecap] = [:]

        for event in snapshot.playEvents {
            guard let cardID = event.cardID, !cardID.isEmpty,
                  let def = defs[cardID] else { continue }
            let ownerIsLocal = event.playerEntityID == snapshot.local.id
            let key = "\(ownerIsLocal ? "local" : "opponent")|\(cardID)"
            if var existing = recaps[key] {
                let firstAt = ([existing.at, event.at].compactMap { $0 }).min()
                existing = KeyCardRecap(
                    id: existing.id, cardID: existing.cardID, name: existing.name,
                    reason: existing.reason, ownerIsLocal: existing.ownerIsLocal,
                    turn: min(existing.turn, event.turn), count: existing.count + 1,
                    priority: existing.priority, source: existing.source, at: firstAt
                )
                recaps[key] = existing
            } else {
                recaps[key] = KeyCardRecap(
                    id: key, cardID: cardID, name: cardDB.displayName(for: cardID),
                    reason: def.reason, ownerIsLocal: ownerIsLocal, turn: event.turn,
                    count: 1, priority: def.priority, source: .curated, at: event.at
                )
            }
        }

        for effect in snapshot.globalEffects {
            let key = "\(effect.ownerIsLocal ? "local" : "opponent")|\(effect.cardID)"
            guard recaps[key] == nil else { continue }
            var reason = "全局影响 · 本局持续效果"
            if let sourceName = effect.sourceName, !sourceName.isEmpty {
                reason = "全局影响 · 由\(sourceName)释放"
            }
            recaps[key] = KeyCardRecap(
                id: key, cardID: effect.cardID, name: cardDB.displayName(for: effect.cardID),
                reason: reason, ownerIsLocal: effect.ownerIsLocal, turn: effect.turn,
                count: max(1, effect.count), priority: 70, source: .globalEffect
            )
        }

        for effect in snapshot.startOfGameEffects {
            guard let cardID = effect.cardID, !cardID.isEmpty else { continue }
            let key = "\(effect.ownerIsLocal ? "local" : "opponent")|\(cardID)"
            guard recaps[key] == nil else { continue }
            recaps[key] = KeyCardRecap(
                id: key, cardID: cardID, name: cardDB.displayName(for: cardID),
                reason: "对战开始时效果", ownerIsLocal: effect.ownerIsLocal,
                turn: effect.turn, count: 1, priority: 75, source: .startOfGame
            )
        }

        return recaps.values.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.ownerIsLocal != rhs.ownerIsLocal { return lhs.ownerIsLocal }
            if lhs.turn != rhs.turn { return lhs.turn < rhs.turn }
            return lhs.name < rhs.name
        }
    }
}
