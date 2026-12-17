import Foundation

/// 本地 `choices/<gameID>.json` 的信封。默认只保存本地玩家的选择记录。
public struct ChoiceArchive: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let gameID: String
    public let savedAt: Date
    public let records: [ChoiceRecord]

    public init(schemaVersion: Int = 1, gameID: String, savedAt: Date = Date(), records: [ChoiceRecord]) {
        self.schemaVersion = schemaVersion
        self.gameID = gameID
        self.savedAt = savedAt
        self.records = records
    }
}

public enum ChoiceArchiveCodec {
    public static func encode(gameID: String, records: [ChoiceRecord], savedAt: Date = Date()) throws -> Data {
        var normalized = records
        for i in normalized.indices { normalized[i].gameID = gameID }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(ChoiceArchive(gameID: gameID, savedAt: savedAt, records: normalized))
    }

    public static func decode(from data: Data) throws -> ChoiceArchive {
        try JSONDecoder().decode(ChoiceArchive.self, from: data)
    }

    /// 把包含 `|`、`:` 的 gameID 变成安全的单层文件名。
    public static func fileName(for gameID: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        var out = ""
        for scalar in gameID.unicodeScalars {
            out.unicodeScalars.append(allowed.contains(scalar) ? scalar : "_")
        }
        if out.isEmpty { out = "game" }
        return String(out.prefix(180)) + ".json"
    }
}
