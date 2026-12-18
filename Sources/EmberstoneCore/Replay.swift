import Foundation
import CryptoKit

/// 回放中可见的一张卡；对手未知手牌不会写入 ReplayCard。
public struct ReplayCard: Codable, Hashable, Sendable {
    public var cardID: String
    public var name: String
    public var count: Int
    public var cost: Int?
    public var attack: Int?
    public var health: Int?
    public var maxHealth: Int?
    public var isUnknown: Bool

    public init(
        cardID: String, name: String, count: Int = 1, cost: Int? = nil,
        attack: Int? = nil, health: Int? = nil, maxHealth: Int? = nil,
        isUnknown: Bool = false
    ) {
        self.cardID = cardID
        self.name = name
        self.count = count
        self.cost = cost
        self.attack = attack
        self.health = health
        self.maxHealth = maxHealth
        self.isUnknown = isUnknown
    }

    init(hand: HandCardItem) {
        self.init(
            cardID: hand.cardID, name: hand.name, count: 1, cost: hand.cost,
            isUnknown: hand.cardID.isEmpty
        )
    }

    init(minion: MinionInfo, cardDB: CardDB) {
        self.init(
            cardID: minion.cardID, name: minion.name, count: 1,
            cost: cardDB.card(id: minion.cardID)?.cost,
            attack: minion.attack, health: minion.health, maxHealth: minion.maxHealth,
            isUnknown: minion.cardID.isEmpty
        )
    }
}

public struct ReplayPlayerState: Codable, Hashable, Sendable {
    public var heroClassRaw: String
    public var health: Int
    public var armor: Int
    public var mana: Int
    public var maxMana: Int
    public var handCount: Int
    public var deckCount: Int
    public var fatigue: Int
    public var isCurrent: Bool

    public init(snapshot: PlayerSnapshot) {
        self.heroClassRaw = snapshot.heroClass.rawValue
        self.health = snapshot.health
        self.armor = snapshot.armor
        self.mana = snapshot.mana
        self.maxMana = snapshot.maxMana
        self.handCount = snapshot.handCount
        self.deckCount = snapshot.deckCount
        self.fatigue = snapshot.fatigue
        self.isCurrent = snapshot.isCurrent
    }
}

/// C21 的逐回合精简快照；只保存 GameSnapshot 已对观众可见的信息。
public struct ReplayFrame: Codable, Hashable, Sendable {
    public var at: Date?
    public var turn: Int
    public var round: Int
    public var phaseRaw: String
    public var resultRaw: String
    public var local: ReplayPlayerState
    public var opponent: ReplayPlayerState
    public var localHand: [ReplayCard]
    public var opponentKnownHand: [ReplayCard]
    public var localBoard: [ReplayCard]
    public var opponentBoard: [ReplayCard]

    public init(snapshot: GameSnapshot, cardDB: CardDB = .shared) {
        self.at = snapshot.lastEventAt ?? snapshot.gameEndedAt ?? snapshot.turnStartedAt
        self.turn = snapshot.turn
        self.round = snapshot.round
        self.phaseRaw = snapshot.phase.rawValue
        self.resultRaw = snapshot.result.rawValue
        self.local = ReplayPlayerState(snapshot: snapshot.local)
        self.opponent = ReplayPlayerState(snapshot: snapshot.opponent)
        self.localHand = snapshot.hand.map { ReplayCard(hand: $0) }
        self.opponentKnownHand = snapshot.opponentKnownHand.map { ReplayCard(hand: $0) }
        self.localBoard = snapshot.localBoard.map { ReplayCard(minion: $0, cardDB: cardDB) }
        self.opponentBoard = snapshot.opponentBoard.map { ReplayCard(minion: $0, cardDB: cardDB) }
    }
}

public struct ReplayDocument: Codable, Hashable, Identifiable, Sendable {
    public var schemaVersion: Int
    public var id: String
    public var startedAt: Date?
    public var endedAt: Date?
    public var deckName: String
    public var localHeroClassRaw: String
    public var opponentHeroClassRaw: String
    public var resultRaw: String
    public var modeRaw: String?
    public var savedAt: Date
    public var frames: [ReplayFrame]

    public init(
        schemaVersion: Int = 1, id: String, startedAt: Date?, endedAt: Date?,
        deckName: String, localHeroClassRaw: String, opponentHeroClassRaw: String,
        resultRaw: String, modeRaw: String?, savedAt: Date = Date(), frames: [ReplayFrame]
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.deckName = deckName
        self.localHeroClassRaw = localHeroClassRaw
        self.opponentHeroClassRaw = opponentHeroClassRaw
        self.resultRaw = resultRaw
        self.modeRaw = modeRaw
        self.savedAt = savedAt
        self.frames = frames
    }

    public var durationLabel: String {
        guard let startedAt, let endedAt, endedAt >= startedAt else { return "时长未知" }
        let seconds = Int(endedAt.timeIntervalSince(startedAt))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    public var resultText: String {
        switch resultRaw {
        case "win": return "胜"
        case "loss": return "负"
        case "tie": return "平"
        default: return "—"
        }
    }
}

/// 从 GameSnapshot 增量录制逐回合回放；同一玩家回合同一阶段只保留最后状态。
public struct ReplayRecorder: Sendable {
    public private(set) var frames: [ReplayFrame] = []
    public private(set) var gameKey: String = ""

    public init() {}

    public mutating func reset() {
        frames.removeAll()
        gameKey = ""
    }

    private func key(for snapshot: GameSnapshot) -> String {
        if !snapshot.gameCreatedToken.isEmpty { return snapshot.gameCreatedToken }
        let start = snapshot.gameStartedAt?.timeIntervalSince1970 ?? 0
        return "\(start)|\(snapshot.gameTypeRaw ?? "")|\(snapshot.local.heroClass.rawValue)|\(snapshot.opponent.heroClass.rawValue)"
    }

    @discardableResult
    public mutating func observe(_ snapshot: GameSnapshot, cardDB: CardDB = .shared) -> Bool {
        let newKey = key(for: snapshot)
        if newKey != gameKey {
            reset()
            gameKey = newKey
        }
        let frame = ReplayFrame(snapshot: snapshot, cardDB: cardDB)
        if let last = frames.last, last.turn == frame.turn,
           last.phaseRaw == frame.phaseRaw, last.resultRaw == frame.resultRaw {
            if last == frame { return false }
            frames[frames.count - 1] = frame
            return true
        }
        if frames.last == frame { return false }
        frames.append(frame)
        return true
    }

    /// 生成可落盘的回放；总会包含当前最终快照。
    public func document(
        gameID: String, snapshot: GameSnapshot, deckName: String, cardDB: CardDB = .shared
    ) -> ReplayDocument? {
        var all = frames
        let final = ReplayFrame(snapshot: snapshot, cardDB: cardDB)
        if all.last != final { all.append(final) }
        guard !all.isEmpty else { return nil }
        return ReplayDocument(
            id: gameID,
            startedAt: snapshot.gameStartedAt,
            endedAt: snapshot.gameEndedAt ?? snapshot.lastEventAt,
            deckName: deckName,
            localHeroClassRaw: snapshot.local.heroClass.rawValue,
            opponentHeroClassRaw: snapshot.opponent.heroClass.rawValue,
            resultRaw: snapshot.result.rawValue,
            modeRaw: snapshot.mode == .unknown ? nil : snapshot.mode.rawValue,
            frames: all
        )
    }
}

/// 本地逐回合回放存储：`~/Library/Application Support/Emberstone/replays/<hash>.jsonl`。
/// 第一行是带 schemaVersion 的头部，后续每行是一帧精简快照；写入使用原子替换。
public enum ReplayStore {
    public struct Header: Codable, Hashable, Sendable {
        public var schemaVersion: Int
        public var id: String
        public var startedAt: Date?
        public var endedAt: Date?
        public var deckName: String
        public var localHeroClassRaw: String
        public var opponentHeroClassRaw: String
        public var resultRaw: String
        public var modeRaw: String?
        public var savedAt: Date
    }

    public static var defaultDirectory: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Emberstone/replays", isDirectory: true)
    }

    public static func fileURL(for id: String, in directory: URL = defaultDirectory) -> URL {
        let digest = SHA256.hash(data: Data(id.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined().prefix(32)
        return directory.appendingPathComponent("\(name).jsonl")
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }

    public static func encode(_ document: ReplayDocument) throws -> Data {
        let encoder = encoder()
        let header = Header(
            schemaVersion: document.schemaVersion, id: document.id,
            startedAt: document.startedAt, endedAt: document.endedAt,
            deckName: document.deckName,
            localHeroClassRaw: document.localHeroClassRaw,
            opponentHeroClassRaw: document.opponentHeroClassRaw,
            resultRaw: document.resultRaw, modeRaw: document.modeRaw, savedAt: document.savedAt
        )
        var lines: [Data] = [try encoder.encode(header)]
        for frame in document.frames { lines.append(try encoder.encode(frame)) }
        return Data(lines.map { String(decoding: $0, as: UTF8.self) }.joined(separator: "\n").utf8)
    }

    public static func decode(from data: Data) -> ReplayDocument? {
        let lines = data.split(separator: 0x0A).map { Data($0) }
        guard lines.count >= 2 else { return nil }
        let decoder = decoder()
        guard let header = try? decoder.decode(Header.self, from: lines[0]),
              header.schemaVersion >= 1 else { return nil }
        var frames: [ReplayFrame] = []
        for line in lines.dropFirst() where !line.isEmpty {
            guard let frame = try? decoder.decode(ReplayFrame.self, from: line) else { return nil }
            frames.append(frame)
        }
        guard !frames.isEmpty else { return nil }
        return ReplayDocument(
            schemaVersion: header.schemaVersion, id: header.id,
            startedAt: header.startedAt, endedAt: header.endedAt,
            deckName: header.deckName,
            localHeroClassRaw: header.localHeroClassRaw,
            opponentHeroClassRaw: header.opponentHeroClassRaw,
            resultRaw: header.resultRaw, modeRaw: header.modeRaw, savedAt: header.savedAt,
            frames: frames
        )
    }

    public static func save(_ document: ReplayDocument, in directory: URL = defaultDirectory) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try encode(document)
        try data.write(to: fileURL(for: document.id, in: directory), options: .atomic)
    }

    public static func load(id: String, in directory: URL = defaultDirectory) -> ReplayDocument? {
        guard let data = try? Data(contentsOf: fileURL(for: id, in: directory)) else { return nil }
        return decode(from: data)
    }

    public static func loadAll(in directory: URL = defaultDirectory) -> [ReplayDocument] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "jsonl" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap { decode(from: $0) }
            .sorted { ($0.endedAt ?? $0.savedAt) > ($1.endedAt ?? $1.savedAt) }
    }

    public static func delete(id: String, in directory: URL = defaultDirectory) {
        try? FileManager.default.removeItem(at: fileURL(for: id, in: directory))
    }

    public static func deleteAll(in directory: URL = defaultDirectory) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )) ?? []
        for url in urls where url.pathExtension.lowercased() == "jsonl" {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
