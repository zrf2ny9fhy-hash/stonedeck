import Foundation
import CryptoKit

/// 炉石在「开始匹配 / 进入对局」时写出的卡组来源类型。
public enum DeckStartKind: String, Codable, Sendable {
    case constructed
    case friendly
    case arena

    public var title: String {
        switch self {
        case .constructed: return "天梯 / 休闲"
        case .friendly: return "好友对战"
        case .arena: return "竞技场"
        }
    }
}

/// 从炉石 `Decks.log` 读到的卡组。
///
/// 日志里每个卡组由三行组成：
/// `### 卡组名`
/// `# Deck ID: 123456789`
/// `# AAEC...`（卡组代码 / deckstring）
public struct CollectionDeck: Codable, Hashable, Identifiable, Sendable {
    /// 炉石客户端的卡组 ID（日志 `Deck ID` 字段）；缺省时由名称+代码生成。
    public let id: String
    public var name: String
    public var code: String
    public var cards: [DeckCardEntry]
    public var heroClassRaw: String?
    public var format: String?
    public var updatedAt: Date

    public init(
        id: String,
        name: String,
        code: String,
        cards: [DeckCardEntry],
        heroClassRaw: String?,
        format: String?,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.code = code
        self.cards = cards
        self.heroClassRaw = heroClassRaw
        self.format = format
        self.updatedAt = updatedAt
    }

    public var heroClass: HeroClass? {
        guard let raw = heroClassRaw else { return nil }
        return HeroClass(rawValue: raw)
    }

    public var totalCards: Int { cards.reduce(0) { $0 + $1.count } }

    public var cardCounts: [String: Int] {
        var out: [String: Int] = [:]
        for c in cards { out[c.cardID, default: 0] += c.count }
        return out
    }

    /// 与 `Deck.id` 对应的稳定 UUID，便于检测结果、预取卡图等复用同一标识。
    public var bridgeID: UUID { StableDeckID.uuid(for: "collection:\(id)") }

    public func asDeck() -> Deck {
        Deck(
            id: bridgeID,
            name: name,
            heroClass: heroClass,
            cards: cards,
            format: format,
            createdAt: updatedAt,
            externalID: id,
            code: code
        )
    }
}

/// 一次 `Decks.log` 增量解析的结果。
public struct DecksLogUpdate: Equatable, Sendable {
    /// 当前收藏里的全部卡组（按日志顺序）。
    public var collectionDecks: [CollectionDeck]
    /// 这次解析是否更新了收藏卡组（新增、修改或整体刷新）。
    public var collectionChanged: Bool
    /// 这次解析是否读到「开始匹配 / 进入对局」的卡组。
    public var startedDeck: CollectionDeck?
    public var startedKind: DeckStartKind?
    /// 这次解析是否读到 `Finished Editing Deck:`（例如竞技场重选后弃牌完成的最终套牌）。
    public var finishedEditingDeck: CollectionDeck?
    /// 同一批可能包含多轮。只有最后一次匹配驱动界面，存档需保留每个 ID 的最后一版。
    public var arenaSnapshots: [CollectionDeck] = []
    public var edits: [CollectionDeck] = []
    /// 每次读到「开始匹配」会自增；用于判断是否是新的选牌事件。
    public var startedSequence: Int

    public static let empty = DecksLogUpdate(
        collectionDecks: [],
        collectionChanged: false,
        startedDeck: nil,
        startedKind: nil,
        finishedEditingDeck: nil,
        startedSequence: 0
    )
}

/// 解析炉石 `Decks.log`。
///
/// 日志中的三类关键行（都来自炉石客户端自身）：
/// - `Deck Contents Received:`：登录 / 收藏同步后，随后是收藏里的全部卡组（三行一组）；
/// - `Finished Editing Deck:`：保存卡组后，随后是一个卡组；
/// - `Finding Game With Deck:` / `Finding Friendly Game With Deck:` /
///   `Starting Arena Game With Deck:`：点击「开始」进入匹配时，随后是本次要使用的卡组。
///
/// 最后一种正是记牌器需要的「当前选中的卡组」：它比实际对局更早写出，
/// 所以可以在进入战斗前就显示整套卡组，并在开局时直接用来补全牌库。
public final class DecksLogParser {
    public private(set) var collectionDecks: [CollectionDeck] = []
    public private(set) var selectedDeck: CollectionDeck?
    public private(set) var selectedKind: DeckStartKind?
    public private(set) var selectedSequence: Int = 0

    private enum Mode {
        case idle
        case all
        case single
        case selected(DeckStartKind)
    }

    private struct PartialDeck {
        var name: String?
        var id: String?
        var code: String?
    }

    private var mode: Mode = .idle
    private var pending: PartialDeck?

    private var collectionChanged = false
    private var startedDeck: CollectionDeck?
    private var startedKind: DeckStartKind?
    private var finishedEditingDeck: CollectionDeck?
    private var startedSequence = 0

    private var arenaIDs = Set<String>()
    private var edits: [CollectionDeck] = []
    private var snapshots: [CollectionDeck] = []

    public init() {}

    /// 日志 ID 才能用来跨来源关联。无 ID 时的 code: 回退键可能与构筑完全相同。
    public static func reliableID(_ id: String) -> Bool {
        !id.isEmpty && id != "0" && !id.hasPrefix("code:")
    }

    public func restoreCollection(_ cached: [CollectionDeck], arenaIDs: Set<String>) {
        self.arenaIDs.formUnion(arenaIDs.filter(Self.reliableID))
        collectionDecks = cached.filter { !self.arenaIDs.contains($0.id) }
    }

    /// Arena.log 可能晚于 Decks.log 到达。清除暂存的同 ID 收藏，保留其他同名牌表。
    @discardableResult
    public func markArena(_ id: String) -> CollectionDeck? {
        guard Self.reliableID(id) else { return nil }
        arenaIDs.insert(id)
        guard let index = collectionDecks.firstIndex(where: { $0.id == id }) else { return nil }
        collectionChanged = true
        return collectionDecks.remove(at: index)
    }

    /// 文件切换 / 被截断时重置流状态。收藏列表保留（等新的 `Deck Contents Received` 刷新），
    /// 但上一次的「选中的卡组」作废，避免把上一个会话的牌当成当前牌。
    public func resetStream(clearSelection: Bool = true) {
        mode = .idle
        pending = nil
        if clearSelection {
            selectedDeck = nil
            selectedKind = nil
        }
    }

    /// 丢弃当前文件里读到的卡组（例如炉石换了新会话、旧日志已不可信）。
    public func resetAll() {
        mode = .idle
        pending = nil
        collectionDecks = []
        selectedDeck = nil
        selectedKind = nil
        selectedSequence = 0
        arenaIDs.removeAll()
        edits.removeAll()
        snapshots.removeAll()
    }

    public func feed(_ lines: [String]) -> DecksLogUpdate {
        collectionChanged = false
        edits.removeAll(keepingCapacity: true)
        snapshots.removeAll(keepingCapacity: true)
        startedDeck = nil
        startedKind = nil
        finishedEditingDeck = nil
        startedSequence = 0
        for line in lines { feedLine(line) }
        var seen = Set<String>()
        let archived = snapshots.reversed().filter {
            arenaIDs.contains($0.id) && $0.totalCards == 30 && seen.insert($0.id).inserted
        }
        return DecksLogUpdate(
            collectionDecks: collectionDecks,
            collectionChanged: collectionChanged,
            startedDeck: startedDeck,
            startedKind: startedKind,
            finishedEditingDeck: finishedEditingDeck,
            arenaSnapshots: Array(archived.reversed()),
            edits: edits,
            startedSequence: startedSequence
        )
    }

    // MARK: - Line handling

    private func feedLine(_ rawLine: String) {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return }

        // 先识别卡组三行，避免卡组名里恰好包含触发文案时被误判。
        if let name = parseNameLine(line) {
            pending = PartialDeck(name: name, id: nil, code: nil)
            return
        }
        if let code = parseDeckCodeLine(line) {
            if pending == nil { pending = PartialDeck() }
            pending?.code = code
            finishPending()
            return
        }
        if let id = parseDeckIDLine(line) {
            if pending == nil { pending = PartialDeck() }
            pending?.id = id
            return
        }

        // 触发行
        if line.contains("Deck Contents Received:") {
            mode = .all
            pending = nil
            collectionDecks = []
            collectionChanged = true
        } else if line.contains("Finished Editing Deck:") {
            mode = .single
            pending = nil
        } else if line.contains("Finding Friendly Game With Deck:") {
            mode = .selected(.friendly)
            pending = nil
        } else if line.contains("Starting Arena Game With Deck:") {
            mode = .selected(.arena)
            pending = nil
        } else if line.contains("Finding Game With Deck:") {
            mode = .selected(.constructed)
            pending = nil
        }
    }

    private func finishPending() {
        guard let partial = pending, let code = partial.code, !code.isEmpty else { return }
        pending = nil

        let trimmedName = (partial.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedID = (partial.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let outcome = try? DecklistImporter.importDeckstring(code, fallbackName: trimmedName.isEmpty ? nil : trimmedName) else {
            return
        }
        let decoded = outcome.deck
        let name: String
        if !trimmedName.isEmpty {
            name = trimmedName
        } else if !decoded.name.isEmpty {
            name = decoded.name
        } else {
            name = "炉石卡组"
        }
        let deckID = trimmedID.isEmpty ? "code:\(code)" : trimmedID
        let deck = CollectionDeck(
            id: deckID,
            name: name,
            code: code,
            cards: decoded.cards,
            heroClassRaw: decoded.heroClass?.rawValue,
            format: decoded.format,
            updatedAt: Date()
        )

        switch mode {
        case .all:
            upsert(deck)
        case .single:
            upsert(deck)
            edits.append(deck)
            snapshots.append(deck)
            finishedEditingDeck = deck
            mode = .idle
        case .selected(let kind):
            // 天梯/休闲/好友的卡组来自收藏；竞技场是现场选牌，不放进收藏列表。
            if kind == .arena {
                markArena(deck.id)
                snapshots.append(deck)
            } else {
                upsert(deck)
            }
            selectedDeck = deck
            selectedKind = kind
            selectedSequence += 1
            startedDeck = deck
            startedKind = kind
            startedSequence = selectedSequence
            mode = .idle
        case .idle:
            break
        }
    }

    private func upsert(_ deck: CollectionDeck) {
        guard !arenaIDs.contains(deck.id) else { return }
        collectionChanged = true
        if let idx = collectionDecks.firstIndex(where: { $0.id == deck.id }) {
            collectionDecks[idx] = deck
        } else {
            collectionDecks.append(deck)
        }
    }

    // MARK: - Field extraction

    private func parseNameLine(_ line: String) -> String? {
        guard let range = line.range(of: "###") else { return nil }
        var rest = String(line[range.upperBound...])
        if rest.hasPrefix(" ") { rest.removeFirst() }
        return rest.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func parseDeckIDLine(_ line: String) -> String? {
        guard let range = line.range(of: "Deck ID:") else { return nil }
        let rest = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        // 通常是一串数字；若遇到别的格式，取第一个空白分隔的 token。
        let token = rest.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) ?? rest
        return token.isEmpty ? nil : token
    }

    /// 卡组代码行的最后一个 token 是 `AA...` 开头的 base64 串。
    private func parseDeckCodeLine(_ line: String) -> String? {
        let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard let last = tokens.last else { return nil }
        let token = String(last)
        guard token.hasPrefix("AA"), token.count >= 8, Self.isBase64Like(token) else { return nil }
        return token
    }

    private static func isBase64Like(_ s: String) -> Bool {
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=-_")
        return s.allSatisfy { allowed.contains($0) }
    }
}

/// 把字符串稳定映射成 UUID（同一个收藏卡组跨重启保持同一个 bridge ID）。
enum StableDeckID {
    static func uuid(for raw: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(raw.utf8)).prefix(16))
        var bytes = digest
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
