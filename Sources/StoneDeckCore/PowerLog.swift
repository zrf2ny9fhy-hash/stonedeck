import Foundation

/// 卡牌所在区域（炉石 ZONE 标签）。
public enum Zone: String, Sendable, Hashable {
    case play = "PLAY"
    case deck = "DECK"
    case hand = "HAND"
    case graveyard = "GRAVEYARD"
    case removed = "REMOVEDFROMGAME"
    case setAside = "SETASIDE"
    case secret = "SECRET"
    case invalid = "INVALID"

    public init(logValue: String) {
        switch logValue.uppercased() {
        case "PLAY": self = .play
        case "DECK": self = .deck
        case "HAND": self = .hand
        case "GRAVEYARD": self = .graveyard
        case "REMOVEDFROMGAME": self = .removed
        case "SETASIDE": self = .setAside
        case "SECRET": self = .secret
        default: self = .invalid
        }
    }
}

/// Power.log 中的一个实体（英雄、英雄技能、卡牌、附加效果等）。
public final class Entity {
    public let id: Int
    public var cardID: String?
    public var tags: [String: String] = [:]

    // 玩家实体专属
    public var playerID: Int?
    public var accountHi: Int = 0
    public var accountLo: Int = 0

    // 记牌器内部状态
    public var isInitialDeckCard = false
    public var enteredHandTurn: Int?
    public var drawnAtTurn: Int?
    public var everSecret = false
    public var secretTurn: Int?
    /// 这张牌被“置于/置入牌库底”时，触发它的来源实体 / 来源卡牌 / 来源 DBF ID。
    /// 日志不会给出牌库位置，只能根据效果文本和来源关系推断。
    public var deckBottomSourceEntityIDs: Set<Int> = []
    public var deckBottomSourceCardIDs: Set<String> = []
    public var deckBottomSourceDBIDs: Set<Int> = []
    /// 是否曾经进入牌库，以及首次进入时的回合/绝对时间。
    /// 用于记录非初始牌库的洗入/置入（例如「宇宙具象」洗入的未知牌）。
    public var hasEverBeenInDeck = false
    public var firstDeckEntryTurn: Int?
    public var firstDeckEntryAt: Date?

    public init(id: Int) {
        self.id = id
    }

    public var zone: Zone {
        guard let raw = tags["ZONE"] else { return .invalid }
        return Zone(logValue: raw)
    }

    public var controllerRaw: Int? {
        guard let raw = tags["CONTROLLER"] else { return nil }
        return Int(raw)
    }

    public var cardType: String? { tags["CARDTYPE"] }

    public func tag(_ name: String) -> String? { tags[name] }

    public func tagInt(_ name: String) -> Int? {
        guard let raw = tags[name] else { return nil }
        return Int(raw)
    }

    public func tagBool(_ name: String) -> Bool {
        tagInt(name) == 1
    }

    public var zonePosition: Int { tagInt("ZONE_POSITION") ?? 0 }

    public var isCardLike: Bool {
        guard let type = cardType else { return false }
        return !["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT", "INVALID", "BATTLEGROUND_HERO_BUDDY", "BATTLEGROUND_SPELL", "BATTLEGROUND_QUEST_REWARD", "BATTLEGROUND_ANOMALY", "BATTLEGROUND_TRINKET"].contains(type)
    }
}

public struct PlayEvent: Sendable, Equatable, Hashable {
    public let entityID: Int
    public let playerEntityID: Int
    public let turn: Int
    /// 打出瞬间的法力值消耗与卡牌 ID，供「上一张…牌」动态关联使用。
    public let cost: Int?
    public let cardID: String?
    /// 该次打出发生时的绝对时间（会话日期 + 日志行时间）；无法确定日期时为 nil。
    public let at: Date?

    public init(entityID: Int, playerEntityID: Int, turn: Int, cost: Int? = nil, cardID: String? = nil, at: Date? = nil) {
        self.entityID = entityID
        self.playerEntityID = playerEntityID
        self.turn = turn
        self.cost = cost
        self.cardID = cardID
        self.at = at
    }
}

/// 随从/地标进入战场的时序；`fromHand` 区分从手牌打出还是召唤/衍生。
public struct SummonEvent: Sendable, Hashable {
    public let entityID: Int
    public let playerEntityID: Int
    public let turn: Int
    public let fromHand: Bool
    public let originalCardID: String?
    public let at: Date?

    public init(entityID: Int, playerEntityID: Int, turn: Int, fromHand: Bool, at: Date? = nil, originalCardID: String? = nil) {
        self.originalCardID = originalCardID
        self.entityID = entityID
        self.playerEntityID = playerEntityID
        self.turn = turn
        self.fromHand = fromHand
        self.at = at
    }
}

/// 一张牌从牌库消失的事件：`torn` 是卡牌效果直接摧毁/撕掉，
/// `burned` 是手牌已满时抽牌造成的爆牌（日志 Meta=BURNED_CARD）。
public struct CardRemovalEvent: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case torn
        case burned
    }

    public let sequence: Int
    public let entityID: Int
    public let kind: Kind
    /// 炉石 PlayerID 或 CONTROLLER 原始值。
    public let ownerPlayerID: Int?
    public let fromZone: Zone
    public let turn: Int
    public let sourceEntityID: Int?
    public let at: Date?
}

/// 一次「对战开始时」触发。`targetDeckEntityIDs` 是这次效果放入牌库的隐藏实体
/// （例如莱恩国王藏进对手牌库时创建的隐藏牌实体）。
public struct StartOfGameEvent: Hashable, Sendable {
    public let triggerEntityID: Int?
    public let ownerPlayerID: Int?
    public let targetPlayerID: Int?
    public let targetDeckEntityIDs: [Int]
    public let cardID: String?
    public let turn: Int
    public let at: Date?
}

/// 一局游戏的原始解析状态。
public final class GameLogState {
    public var gameEntityID: Int?
    public var playerEntityIDs: [Int] = []
    public var entities: [Int: Entity] = [:]
    public var initialLocalDeckIDs: [Int] = []
    /// 初始化阶段按玩家实体收集到的牌库卡位（真实日志里本地玩家不一定是 PlayerID=1，确定身份后再取对应那份）
    public var setupDeckIDsByPlayer: [Int: [Int]] = [:]
    public var playEvents: [PlayEvent] = []
    /// 所有随从/地标进入战场的记录；用于完整入场顺序（不改变对手已打出列表）。
    public var summonEvents: [SummonEvent] = []
    /// 从牌库进入墓地/被移除的牌（撕牌候选）；爆牌会另外进入 `burnedRemovalEvents`。
    public var cardRemovalEvents: [CardRemovalEvent] = []
    public var burnedRemovalEvents: [CardRemovalEvent] = []
    /// F3：换牌 / 发现 / 其他选择的本地记录；快照层负责补齐隐藏牌 ID 和分类。
    public var choiceRecords: [ChoiceRecord] = []
    public var burnedEntityIDs: Set<Int> = []
    public var nextCardRemovalSequence = 0
    /// 实体 ID → 玩家名（由抉择日志中的 Player=[...] 解析得到）
    public var playerNames: [Int: String] = [:]
    /// `DebugPrintGame()` 里给出的初始玩家名（只有这里能作为「本地是谁」的身份依据；
    /// 对手的真实 BattleTag 会在换牌抉择等日志里后出现，不能因此把双方都当成「有名字」）。
    public var metaPlayerNames: [Int: String] = [:]
    /// 由本地玩家发出的选择（m_chosenEntities）推断出的本地玩家实体 ID，最可靠。
    public var localPlayerHint: Int?
    /// 上几局从可靠线索学到的本地账号（GameAccountId hi/lo），用于下一局直接锁定我方。
    public var preferredLocalAccountHi: Int?
    public var preferredLocalAccountLo: Int?
    /// 本局双方曾达到的最大法力（可用水晶）/ 最大生命（最大生命值）峰值，键为玩家实体 ID。
    public var peakManaByPlayer: [Int: Int] = [:]
    public var peakHealthByPlayer: [Int: Int] = [:]
    public enum LocalIdentitySource: String, Sendable {
        case preferredAccount
        case namedPlayer
        case hint
        case singleAccount
        case playerOneFallback
        case none
    }
    /// `DebugPrintGame()` 里的模式信息：GT_RANKED / GT_ARENA / GT_TAVERN_BRAWL … 与 FT_STANDARD / FT_WILD …
    public var gameTypeRaw: String?
    public var formatTypeRaw: String?
    public var buildNumberRaw: String?
    /// CREATE_GAME 那一行的时间戳部分；同一局在日志回放/重启后不变，用来去重战绩。
    public var gameCreatedToken: String?
    /// 当前回合开始的当日时间（秒）；由 GameEntity 的 STEP=MAIN_READY 事件记录。
    public var actionClock = ActionClock()
    public var turnStartedAtSeconds: Double?
    /// 本局开局、结束、回合开始和最近一条日志的绝对时间（会话目录日期 + 行时间）。
    public var gameStartedAt: Date?
    public var gameEndedAt: Date?
    public var turnStartedAt: Date?
    public var lastEventAt: Date?
    /// 实体第一次被揭示出的卡牌 ID：初始牌库实体用它保留「原始卡牌」（即使后来被变形/替换）
    public var firstRevealedCardID: [Int: String] = [:]
    /// 已触发的「对战开始时」效果。
    public var startOfGameEvents: [StartOfGameEvent] = []
    /// 隐藏实体（例如莱恩国王藏进对手牌库后的那张牌）→ 触发它的卡牌实体 ID。
    /// 用于把这张隐藏牌归到正确的卡名/卡图上，并在它被抽到/洗回后继续显示。
    public var hiddenCardTriggerEntityID: [Int: Int] = [:]

    public func noteRevealed(entityID: Int, cardID: String) {
        guard !cardID.isEmpty, firstRevealedCardID[entityID] == nil else { return }
        firstRevealedCardID[entityID] = cardID
    }

    /// 我方初始牌库 30 个卡位中已经揭示的牌（卡牌 ID → 张数）：确定来自卡组本身，不含幸运币/衍生牌。
    public func revealedInitialDeckCards() -> [String: Int] {
        var out: [String: Int] = [:]
        guard !initialLocalDeckIDs.isEmpty else { return out }
        for eid in initialLocalDeckIDs {
            let cid = firstRevealedCardID[eid] ?? entities[eid].flatMap { effectiveCardID(for: $0) }
            guard let cid, !cid.isEmpty else { continue }
            out[cid, default: 0] += 1
        }
        return out
    }

    /// 实体当前可用的卡牌 ID：优先实体自己的 cardID，其次隐藏实体映射到的触发牌。
    public func effectiveCardID(for entity: Entity) -> String? {
        if let cid = entity.cardID, !cid.isEmpty { return cid }
        if let triggerID = hiddenCardTriggerEntityID[entity.id],
           let cid = entities[triggerID]?.cardID, !cid.isEmpty {
            return cid
        }
        return nil
    }

    public func playerEntitiesInOrder() -> [Entity] {
        playerEntityIDs.compactMap { entities[$0] }
    }

    public var gameEntity: Entity? {
        guard let id = gameEntityID else { return nil }
        return entities[id]
    }

    public var currentTurn: Int {
        gameEntity?.tagInt("TURN") ?? 0
    }

    /// 把 CONTROLLER 标签的原始数值映射到玩家实体。
    /// 现代日志里 CONTROLLER 等于 PlayerID；旧日志里可能是 1/2 的序号，这里都兼容。
    public func playerEntity(forControllerRaw raw: Int) -> Entity? {
        let players = playerEntitiesInOrder()
        if let exact = players.first(where: { ($0.playerID ?? Int.min) == raw }) {
            return exact
        }
        if raw >= 1, raw <= players.count {
            return players[raw - 1]
        }
        return nil
    }

    public func resolvedLocalPlayerEntityID() -> Int? {
        if let preferred = preferredLocalPlayerEntity() { return preferred.id }
        if let named = namedPlayerEntityID { return named }
        if let hint = localPlayerHint, entities[hint] != nil {
            return hint
        }
        let players = playerEntitiesInOrder()
        guard !players.isEmpty else { return nil }
        let withAccount = players.filter { $0.accountHi != 0 || $0.accountLo != 0 }
        if withAccount.count == 1 {
            return withAccount[0].id
        }
        if let p1 = players.first(where: { $0.playerID == 1 }) {
            return p1.id
        }
        return players.first?.id
    }

    public func localPlayerEntity() -> Entity? {
        guard let id = resolvedLocalPlayerEntityID() else { return nil }
        return entities[id]
    }

    /// 现代日志里双方都带 GameAccountId，开局时无法立刻分辨哪边是本地玩家；
    /// 此时应等起手牌揭示 / 本地抉择给出线索后再输出对局快照，避免把双方短暂读反。
    public var localPlayerIsAmbiguous: Bool {
        if preferredLocalPlayerEntity() != nil { return false }
        if namedPlayerEntityID != nil { return false }
        if localPlayerHint != nil { return false }
        let players = playerEntitiesInOrder()
        let withAccount = players.filter { $0.accountHi != 0 || $0.accountLo != 0 }
        if withAccount.count == 1 { return false }
        if withAccount.count >= 2 {
            // 已经进入正式回合仍无线索时退回旧规则（PlayerID=1），避免完全丢失跟踪
            let step = gameEntity?.tag("STEP")?.uppercased() ?? ""
            if step.isEmpty || step.contains("MULLIGAN") { return true }
        }
        return false
    }

    /// 当前这些玩家实体里，哪一个与「已学到的本地账号」匹配（必须唯一）。
    public func preferredLocalPlayerEntity() -> Entity? {
        guard let hi = preferredLocalAccountHi, let lo = preferredLocalAccountLo, hi != 0 || lo != 0 else { return nil }
        let matches = playerEntitiesInOrder().filter { $0.accountHi == hi && $0.accountLo == lo }
        return matches.count == 1 ? matches[0] : nil
    }

    /// 日志里通常只有本地玩家会显示真实 BattleTag（对手常为 UNKNOWN HUMAN PLAYER）。
    /// 只统计 `DebugPrintGame()` 的初始名字：恰好一位有真实名字时，优先将其视为本地玩家。
    public var namedPlayerEntityID: Int? {
        let players = playerEntitiesInOrder()
        let named = players.filter { entity in
            guard let name = metaPlayerNames[entity.id] else { return false }
            return !name.uppercased().hasPrefix("UNKNOWN")
        }
        return named.count == 1 ? named[0].id : nil
    }

    /// 当前本地身份的来源，用于判断是否足够可靠、可以学习并持久化账号。
    public var localIdentitySource: LocalIdentitySource {
        if preferredLocalPlayerEntity() != nil { return .preferredAccount }
        if namedPlayerEntityID != nil { return .namedPlayer }
        if let hint = localPlayerHint, entities[hint] != nil { return .hint }
        let withAccount = playerEntitiesInOrder().filter { $0.accountHi != 0 || $0.accountLo != 0 }
        if withAccount.count == 1 { return .singleAccount }
        if !playerEntitiesInOrder().isEmpty { return .playerOneFallback }
        return .none
    }

    public func opponentPlayerEntity() -> Entity? {
        let localID = resolvedLocalPlayerEntityID()
        return playerEntitiesInOrder().first(where: { $0.id != localID })
    }
}

/// 增量解析 Hearthstone 的 Power.log。
/// 支持现代（GameState.DebugPrintPower，命名 tag）与旧式（PowerTaskList，数字 tag）日志。
public final class PowerLogParser {

    public private(set) var game = GameLogState()
    private var currentContext: Int?
    private var nameToPlayer: [String: Int] = [:]
    private var pendingNameTags: [String: [(tag: String, value: String)]] = [:]
    private var isSetupComplete = false
    private var linesProcessed = 0
    /// 同一个日志文件里可能同时存在 GameState 与 PowerTaskList 两套 DebugPrintPower 输出；
    /// 一旦见到 GameState 的实时输出，就忽略滞后重放的 PowerTaskList 行。
    private var sawGameStatePower = false
    /// 当前正在处理的原始日志行时间戳（CREATE_GAME 时作为该局的稳定标识）。
    private var currentLineTimestampToken = ""
    /// 当前日志行时间换算成当日秒数；用于回合计时等时间事件。
    private var currentLineSeconds: Double?
    /// 从会话目录取到的当日零点；配合行时间计算绝对时间，处理跨午夜。
    private var sessionDayStart: Date?
    private var sessionDayOffset = 0
    private var lastLogSeconds: Double?
    private var currentLineDate: Date?
    private var choiceRecordIndexByID: [Int: Int] = [:]
    private var activeChoiceID: Int?
    private var activeResolvedChoiceID: Int?
    /// 正在读取的 `META_DATA - Meta=BURNED_CARD` 的 Info 行。
    private var pendingBurnInfoCount = 0
    private var pendingBurnEntityIDs: [Int] = []
    private var pendingBurnPlayers: [Int?] = []
    /// 旧式日志里 Player=名字 出现在抉择包头部，需结合随后 Entities[..] 的 controller 反推玩家实体。
    private var pendingChoicePlayerName: String?
    /// 当前正在解析的 BLOCK 栈；只关心是否处于 START_OF_GAME_KEYWORD 触发块。
    private struct BlockFrame {
        let isStartOfGame: Bool
        let triggerEntityID: Int?
        let ownerPlayerID: Int?
        var createdEntityIDs: [Int] = []
    }
    private var blockStack: [BlockFrame] = []
    /// 上一局确认识别出的本地账号，用于本局直接锁定我方。
    public private(set) var preferredLocalAccountHi: Int?
    public private(set) var preferredLocalAccountLo: Int?

    public init() {}

    public func reset() {
        game = GameLogState()
        currentContext = nil
        nameToPlayer = [:]
        pendingNameTags = [:]
        isSetupComplete = false
        linesProcessed = 0
        sawGameStatePower = false
        pendingChoicePlayerName = nil
        choiceRecordIndexByID.removeAll()
        activeChoiceID = nil
        activeResolvedChoiceID = nil
        blockStack.removeAll()
    }

    public func feed(_ lines: [String]) {
        for line in lines { feed(line) }
    }

    /// `LogMonitor` 在切换到新的会话日志时调用；`date` 是会话目录里的开始时间。
    public func setSessionStartDate(_ date: Date?) {
        guard let date else {
            sessionDayStart = nil
            sessionDayOffset = 0
            lastLogSeconds = nil
            currentLineDate = nil
            return
        }
        sessionDayStart = Calendar.current.startOfDay(for: date)
        sessionDayOffset = 0
        lastLogSeconds = nil
        currentLineDate = nil
    }

    public func feed(_ rawLine: String) {
        let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
        guard let marker = line.range(of: ") - ") else { return }
        // 注意要包含 ") - "，否则 loggerPart 会停在 "DebugPrintPower("，导致 "DebugPrintPower()" 判断永远不成立
        let loggerPart = line[..<marker.upperBound]
        guard loggerPart.contains("GameState.") || loggerPart.contains("PowerTaskList.") || loggerPart.contains("DebugPrintPower") else { return }
        let isGSPower = loggerPart.contains("GameState.") && loggerPart.contains("DebugPrintPower()")
        let isPTLPower = loggerPart.contains("PowerTaskList.") && loggerPart.contains("DebugPrintPower()")
        let isEntityChoicesLog = loggerPart.contains("DebugPrintEntityChoices()")
        let isSendChoicesLog = loggerPart.contains("SendChoices()")
        let isEntitiesChosenLog = loggerPart.contains("DebugPrintEntitiesChosen()")
        if isPTLPower && sawGameStatePower { return }
        if isGSPower { sawGameStatePower = true }
        let payload = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty else { return }
        linesProcessed += 1
        currentLineTimestampToken = Self.timestampToken(in: line)
        currentLineSeconds = Self.timestampSeconds(currentLineTimestampToken)
        currentLineDate = nil
        if let dayStart = sessionDayStart, let seconds = currentLineSeconds {
            if let last = lastLogSeconds, seconds < last - 12 * 60 * 60 {
                sessionDayOffset += 1
            }
            currentLineDate = dayStart.addingTimeInterval(Double(sessionDayOffset) * 86_400 + seconds)
            lastLogSeconds = seconds
        }
        process(payload)
        if isEntityChoicesLog {
            handleChoiceLog(payload, kind: .entityChoices)
        } else if isSendChoicesLog {
            handleChoiceLog(payload, kind: .sendChoices)
        } else if isEntitiesChosenLog {
            handleChoiceLog(payload, kind: .entitiesChosen)
        }
        if let date = currentLineDate {
            game.lastEventAt = date
            if game.gameCreatedToken != nil, game.gameStartedAt == nil {
                game.gameStartedAt = date
            }
            if game.gameEndedAt == nil, game.gameEntity?.tag("STATE")?.uppercased() == "COMPLETE" {
                game.gameEndedAt = date
            }
        }
    }

    /// 从一行日志里提取 "Logger() - " 之后的内容。
    static func payload(from line: String) -> String? {
        guard let marker = line.range(of: ") - ") else { return nil }
        let loggerPart = line[..<marker.upperBound]
        // 只关心炉石的 GameState / PowerTaskList 日志
        guard loggerPart.contains("GameState.") || loggerPart.contains("PowerTaskList.") || loggerPart.contains("DebugPrintPower") else {
            return nil
        }
        let payload = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        return payload.isEmpty ? nil : payload
    }

    /// 日志行前缀形如 `D 22:23:47.2693360 ...`；提取时间戳部分。
    private static func timestampToken(in line: String) -> String {
        for part in line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true).prefix(4) {
            if part.contains(":") { return String(part) }
        }
        return ""
    }

    private static func timestampSeconds(_ token: String) -> Double? {
        let parts = token.split(separator: ":")
        guard parts.count == 3,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              let second = Double(parts[2]) else { return nil }
        return Double(hour * 3600 + minute * 60) + second
    }

    public func snapshot(cardDB: CardDB = .shared) -> GameSnapshot? {
        // 若只解析了 CREATE_GAME 块、还没遇到任何 TAG_CHANGE，也先把初始牌库识别出来。
        // 注意：日志是分片喂入的（LogMonitor 每次读到新内容立刻取快照），快照可能落在
        // CREATE_GAME 块中间——此时只能“试算”牌库卡位，不能锁定初始化结束，否则会漏掉后半段实体。
        refreshSetupDeckSlotsIfOpen()
        return GameSnapshotBuilder.build(state: game, cardDB: cardDB)
    }

    // MARK: - Line dispatch

    private func process(_ payload: String) {
        let isChoiceLine = payload.hasPrefix("id=") || payload.hasPrefix("Entities[") || payload.contains("Player=") || payload.contains("m_chosenEntities[")
        if !isChoiceLine { pendingChoicePlayerName = nil }

        if payload.hasPrefix("tag=") {
            handleContextTag(payload)
            return
        }
        if payload.hasPrefix("Entities[") {
            handleChoiceLine(payload)
            return
        }
        if payload.hasPrefix("META_DATA") {
            ensureSetupFinalized()
            handleMetaData(payload)
            return
        }
        if payload.hasPrefix("Info[") {
            handleMetaInfo(payload)
            return
        }
        if payload == "CREATE_GAME" {
            startNewGame()
            game.gameCreatedToken = currentLineTimestampToken
            return
        }
        if payload.hasPrefix("GameEntity ") {
            handleGameEntityLine(payload)
            return
        }
        if payload.hasPrefix("Player ") && payload.contains("EntityID=") {
            handlePlayerLine(payload)
            return
        }
        if payload.hasPrefix("FULL_ENTITY") {
            handleFullEntity(payload)
            return
        }
        if payload.hasPrefix("SHOW_ENTITY") || payload.hasPrefix("CHANGE_ENTITY") {
            ensureSetupFinalized()
            handleRevealEntity(payload)
            return
        }
        if payload.hasPrefix("HIDE_ENTITY") {
            ensureSetupFinalized()
            handleHideEntity(payload)
            return
        }
        if payload.hasPrefix("TAG_CHANGE") {
            ensureSetupFinalized()
            handleTagChange(payload)
            return
        }
        if payload.hasPrefix("RESET_GAME") {
            // 重置当前对局的实体，但保留已识别出的东西
            return
        }
        if payload.hasPrefix("SHUFFLE_DECK") {
            handleShuffleDeck(payload)
            return
        }
        if payload.hasPrefix("GameType=") {
            game.gameTypeRaw = String(payload.dropFirst("GameType=".count)).trimmingCharacters(in: .whitespaces)
            return
        }
        if payload.hasPrefix("FormatType=") {
            game.formatTypeRaw = String(payload.dropFirst("FormatType=".count)).trimmingCharacters(in: .whitespaces)
            return
        }
        if payload.hasPrefix("BuildNumber=") {
            game.buildNumberRaw = String(payload.dropFirst("BuildNumber=".count)).trimmingCharacters(in: .whitespaces)
            return
        }
        if payload.hasPrefix("PlayerID="), let comma = payload.firstIndex(of: ",") {
            // GameState.DebugPrintGame() - PlayerID=1, PlayerName=xxx#1234
            handlePlayerMeta(payload, comma: comma)
            return
        }
        if payload.hasPrefix("id=") || payload.contains("Player=") || payload.contains("m_chosenEntities[") {
            handleChoiceLine(payload)
            return
        }
        if payload.hasPrefix("BLOCK_START") {
            ensureSetupFinalized()
            handleBlockStart(payload)
            return
        }
        if payload.hasPrefix("BLOCK_END") {
            handleBlockEnd()
            return
        }
        if payload.hasPrefix("ACTION_START") {
            ensureSetupFinalized()
        }
    }

    private func startNewGame() {
        game = GameLogState()
        game.preferredLocalAccountHi = preferredLocalAccountHi
        game.preferredLocalAccountLo = preferredLocalAccountLo
        game.gameStartedAt = currentLineDate
        currentContext = nil
        nameToPlayer = [:]
        pendingNameTags = [:]
        isSetupComplete = false
        choiceRecordIndexByID.removeAll()
        activeChoiceID = nil
        activeResolvedChoiceID = nil
        blockStack.removeAll()
    }

    // MARK: - Block parsing (start-of-game effects)

    private func handleBlockStart(_ payload: String) {
        let token = PowerLogParser.entityToken(in: payload)
        let triggerID = token.flatMap { token -> Int? in
            if token.hasPrefix("[") { return PowerLogParser.bracketID(token) }
            return Int(token)
        }
        let ownerPlayerID = token.flatMap { PowerLogParser.controllerRaw(in: $0) }
        let isStartOfGame = payload.contains("TriggerKeyword=START_OF_GAME_KEYWORD")
        blockStack.append(BlockFrame(
            isStartOfGame: isStartOfGame,
            triggerEntityID: triggerID,
            ownerPlayerID: ownerPlayerID
        ))
    }

    private func handleBlockEnd() {
        guard let frame = blockStack.popLast() else { return }
        guard frame.isStartOfGame else { return }

        let cardID = frame.triggerEntityID.flatMap { game.entities[$0]?.cardID }
        let deckChildren = frame.createdEntityIDs.compactMap { game.entities[$0] }.filter { $0.zone == .deck }
        if deckChildren.isEmpty {
            game.startOfGameEvents.append(StartOfGameEvent(
                triggerEntityID: frame.triggerEntityID,
                ownerPlayerID: frame.ownerPlayerID,
                targetPlayerID: nil,
                targetDeckEntityIDs: [],
                cardID: cardID,
                turn: game.currentTurn,
                at: currentLineDate
            ))
            return
        }

        if let triggerID = frame.triggerEntityID {
            for child in deckChildren {
                game.hiddenCardTriggerEntityID[child.id] = triggerID
            }
        }
        game.startOfGameEvents.append(StartOfGameEvent(
            triggerEntityID: frame.triggerEntityID,
            ownerPlayerID: frame.ownerPlayerID,
            targetPlayerID: deckChildren.compactMap { $0.controllerRaw }.first,
            targetDeckEntityIDs: deckChildren.map(\.id),
            cardID: cardID,
            turn: game.currentTurn,
            at: currentLineDate
        ))
    }

    // MARK: - Setup lines

    private func handleGameEntityLine(_ payload: String) {
        guard let id = PowerLogParser.intValue(after: "EntityID=", in: payload) else { return }
        let e = entity(id)
        game.gameEntityID = id
        currentContext = id
        _ = e
    }

    private func handlePlayerLine(_ payload: String) {
        guard let id = PowerLogParser.intValue(after: "EntityID=", in: payload) else { return }
        let e = entity(id)
        if let pid = PowerLogParser.intValue(after: "PlayerID=", in: payload) {
            e.playerID = pid
            e.tags["PLAYER_ID"] = String(pid)
        }
        if let hi = PowerLogParser.intValue(after: "hi=", in: payload) { e.accountHi = hi }
        if let lo = PowerLogParser.intValue(after: "lo=", in: payload) { e.accountLo = lo }
        if !game.playerEntityIDs.contains(id) { game.playerEntityIDs.append(id) }
        currentContext = id
        if isSetupComplete { refreshLocalDeckSelectionIfNeeded() }
    }

    private func handleFullEntity(_ payload: String) {
        var id: Int?
        var cardID: String?
        if payload.hasPrefix("FULL_ENTITY - Creating") {
            if let r = payload.range(of: " Creating ID=") {
                id = PowerLogParser.leadingInt(payload[r.upperBound...])
            }
            if let cr = payload.range(of: "CardID=") {
                let raw = payload[cr.upperBound...].trimmingCharacters(in: .whitespaces)
                cardID = raw.isEmpty ? nil : String(raw.split(separator: " ").first ?? "")
            }
        } else {
            // FULL_ENTITY - Updating Entity=[...] CardID=XXX 或 FULL_ENTITY - Updating [name=...] CardID=
            let token = PowerLogParser.entityToken(in: payload) ?? PowerLogParser.bracketAfterUpdating(payload)
            if let token {
                id = token.hasPrefix("[") ? PowerLogParser.bracketID(token) : Int(token)
            }
            if let cr = payload.range(of: "CardID=") {
                let raw = payload[cr.upperBound...].trimmingCharacters(in: .whitespaces)
                cardID = raw.isEmpty ? nil : String(raw.split(separator: " ").first ?? "")
            }
        }
        guard let entityID = id else { return }
        let isNewEntity = game.entities[entityID] == nil
        let e = entity(entityID)
        if let cardID, !cardID.isEmpty {
            e.cardID = cardID
        } else if let token = PowerLogParser.entityToken(in: payload) ?? PowerLogParser.bracketAfterUpdating(payload),
                  let bracketed = PowerLogParser.bracketCardID(token) {
            e.cardID = bracketed
        }
        if let cid = e.cardID, !cid.isEmpty {
            game.noteRevealed(entityID: entityID, cardID: cid)
            noteLocalEvidence(from: e)
        }
        currentContext = entityID
        if isNewEntity {
            for i in blockStack.indices where blockStack[i].isStartOfGame {
                blockStack[i].createdEntityIDs.append(entityID)
            }
        }
    }

    private func handleRevealEntity(_ payload: String) {
        guard let token = PowerLogParser.entityToken(in: payload) else { return }
        guard let id = resolveEntityToken(token, allowQueue: false) else { return }
        let wasKnown = game.entities[id] != nil
        let e = entity(id)
        if !wasKnown, e.tags["ZONE"] == nil, let zone = PowerLogParser.bracketZone(token) {
            e.tags["ZONE"] = zone.rawValue
        }
        if let cr = payload.range(of: "CardID=") {
            let raw = payload[cr.upperBound...].trimmingCharacters(in: .whitespaces)
            if let cid = raw.split(separator: " ").first.map(String.init), !cid.isEmpty {
                e.cardID = cid
            }
        }
        // SHOW_ENTITY / CHANGE_ENTITY 的括号里通常也带 cardId=XXX；有些日志只在这里揭示。
        // 但 CHANGE_ENTITY 后面括号中的 cardId 可能仍是变形前的旧牌（CardID= 才是新牌），
        // 因此只能在实体尚无身份时用括号兜底，不能覆盖上面刚解析出的新 CardID。
        if token.hasPrefix("["), let cid = PowerLogParser.bracketCardID(token),
           e.cardID == nil || e.cardID?.isEmpty == true {
            e.cardID = cid
        }
        if let cid = e.cardID, !cid.isEmpty {
            game.noteRevealed(entityID: id, cardID: cid)
            noteLocalEvidence(from: e)
        }
        currentContext = id
    }

    private func handleHideEntity(_ payload: String) {
        guard let token = PowerLogParser.entityToken(in: payload), let id = resolveEntityToken(token, allowQueue: false) else { return }
        guard let tagToken = PowerLogParser.token(after: "tag=", in: payload),
              let value = PowerLogParser.value(after: "value=", in: payload) else { return }
        let tag = PowerLogParser.normalizeTag(tagToken)
        applyTag(entity(id), tag: tag, value: tagValue(tag: tag, raw: value), transitions: true)
    }

    private func handleContextTag(_ payload: String) {
        guard let ctx = currentContext, let e = game.entities[ctx] else { return }
        guard let tagToken = PowerLogParser.token(after: "tag=", in: payload),
              let rawValue = PowerLogParser.value(after: "value=", in: payload) else { return }
        let tag = PowerLogParser.normalizeTag(tagToken)
        let value = tagValue(tag: tag, raw: rawValue)
        applyTag(e, tag: tag, value: value, transitions: isSetupComplete)
        if tag == "ENTITY_ID", game.playerEntityIDs.contains(ctx) {
            // 玩家实体的 ENTITY_ID 不会用于名字解析，这里忽略
        }
    }

    private func handleTagChange(_ payload: String) {
        guard let token = PowerLogParser.entityToken(in: payload) else { return }
        guard let tagToken = PowerLogParser.token(after: " tag=", in: payload) ?? PowerLogParser.token(after: "tag=", in: payload),
              let rawValue = PowerLogParser.value(after: "value=", in: payload) else { return }
        let tag = PowerLogParser.normalizeTag(tagToken)
        let value = tagValue(tag: tag, raw: rawValue)

        // 玩家名字引用（Entity=玩家名）
        if !token.hasPrefix("[") , Int(token) == nil, token != "GameEntity" {
            if let playerID = nameToPlayer[token] {
                applyTag(entity(playerID), tag: tag, value: value, transitions: true)
            } else if token == "UNKNOWN HUMAN PLAYER" || token == "UNKNOWN" {
                if let localID = game.resolvedLocalPlayerEntityID(),
                   let opp = game.playerEntitiesInOrder().first(where: { $0.id != localID }) {
                    applyTag(opp, tag: tag, value: value, transitions: true)
                }
            } else if tag == "ENTITY_ID", let n = Int(value) {
                // Entity=<玩家名> tag=ENTITY_ID value=2 → 直接建立映射
                registerPlayerName(token, entityID: n)
            } else {
                pendingNameTags[token, default: []].append((tag, value))
                // 名字只以 `Entity=对手#1234` 出现且尚未映射：若是玩家专属标签且另一名玩家已识别，
                // 立即按排除法绑定并补放 pending 标签（否则对手的 MULLIGAN_STATE 等会一直挂着）。
                if PowerLogParser.playerScopedTags.contains(tag) {
                    bindUnnamedPlayerIfUnambiguous(token)
                }
            }
            return
        }
        guard let id = resolveEntityToken(token, allowQueue: false) else { return }
        let wasKnown = game.entities[id] != nil
        let e = entity(id)
        if !wasKnown, e.tags["ZONE"] == nil, token.hasPrefix("["), let zone = PowerLogParser.bracketZone(token) {
            e.tags["ZONE"] = zone.rawValue
        }
        // 现代日志里牌被揭示后，TAG_CHANGE 的 Entity=[... cardId=XXX ...] 会带上卡牌 ID
        if token.hasPrefix("["), let cid = PowerLogParser.bracketCardID(token),
           e.cardID == nil || e.cardID?.isEmpty == true {
            // TAG_CHANGE 的括号在 CHANGE_ENTITY（如历战无面者→星辰的学生）之后仍可能显示旧 cardId；
            // 只在实体还没有身份时补全，不能把 CHANGE_ENTITY 写入的新身份覆盖回旧牌。
            e.cardID = cid
            game.noteRevealed(entityID: id, cardID: cid)
            noteLocalEvidence(from: e)
        }
        applyTag(e, tag: tag, value: value, transitions: true)
    }

    private func resolveEntityToken(_ token: String, allowQueue: Bool) -> Int? {
        if token == "GameEntity" { return game.gameEntityID ?? 1 }
        if token.hasPrefix("[") { return PowerLogParser.bracketID(token) }
        if let n = Int(token) { return n }
        return nameToPlayer[token]
    }

    // MARK: - Choice lines（玩家名字 / 本地玩家判定）

    /// 只有玩家实体才会带的 tag：用于把「只出现名字」的 TAG_CHANGE 绑定到尚未命名的玩家实体。
    private static let playerScopedTags: Set<String> = [
        "MULLIGAN_STATE", "CURRENT_PLAYER", "FIRST_PLAYER", "PLAYSTATE",
        "RESOURCES", "RESOURCES_USED", "TEMP_RESOURCES", "MAXRESOURCES",
        "OVERLOAD_LOCKED", "OVERLOAD_OWED", "TURN", "FATIGUE",
        "NUM_CARDS_DRAWN_THIS_TURN", "NUM_CARDS_PLAYED_THIS_TURN", "TIMEOUT",
    ]

    /// 把日志里只以名字出现（`Entity=名字#1234` / `Player=名字#1234`）的玩家绑定到玩家实体。
    ///
    /// 真实日志里对手的 BattleTag 常先出现在 `TAG_CHANGE Entity=对手#1234 tag=MULLIGAN_STATE ...`
    /// 这类行里，但此时还没有名字→实体的映射。若名字已经在已知玩家名里（如 DebugPrintGame 的
    /// PlayerName）就直接绑定；否则对局只有两名玩家，当其中一名已有名字时，另一个未知名字必属于剩下的
    /// 那名玩家，按排除法绑定。绑定后 `registerPlayerName` 会把此前暂存的 pending 标签一并补上，
    /// 避免对手的 MULLIGAN_STATE 等状态长期不生效（表现为阶段卡在换牌、对手只显示「对手」）。
    @discardableResult
    private func bindUnnamedPlayerIfUnambiguous(_ rawName: String) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.uppercased().hasPrefix("UNKNOWN"), name != "你", name != "对手" else { return false }
        if nameToPlayer[name] != nil { return true }
        let players = game.playerEntitiesInOrder()
        guard players.count == 2 else { return false }
        // 名字已经是某位玩家的已知名字（例如 DebugPrintGame 的 PlayerName）→ 直接绑定到那位玩家。
        if let owner = players.first(where: { game.playerNames[$0.id] == name || game.metaPlayerNames[$0.id] == name }) {
            registerPlayerName(name, entityID: owner.id)
            return true
        }
        let named = players.filter { p in
            let a = game.playerNames[p.id] ?? ""
            let b = game.metaPlayerNames[p.id] ?? ""
            return !a.isEmpty || !b.isEmpty
        }
        let unnamed = players.filter { p in
            let a = game.playerNames[p.id] ?? ""
            let b = game.metaPlayerNames[p.id] ?? ""
            return a.isEmpty && b.isEmpty
        }
        guard named.count == 1, unnamed.count == 1 else { return false }
        registerPlayerName(name, entityID: unnamed[0].id)
        return true
    }

    private func handleChoiceLine(_ payload: String) {
        // 1) 现代日志：Player=[name=xxx id=2 ...]，直接得到玩家实体 ID
        let bracketRefs = PowerLogParser.playerReferences(in: payload)
        if !bracketRefs.isEmpty {
            for (name, id) in bracketRefs {
                registerPlayerName(name, entityID: id)
            }
        } else if !payload.hasPrefix("Entities["), let r = payload.range(of: "Player=") {
            // 旧式日志：Player=BehEh TaskList=4 ChoiceType=MULLIGAN ...
            var name = payload[r.upperBound...]
            for stop in [" TaskList=", " EntitiesCount=", " ChoiceType=", " CountMin="] {
                if let sr = name.range(of: stop) { name = name[..<sr.lowerBound] }
            }
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                pendingChoicePlayerName = trimmed
                // 对手的换牌确认（EntitiesCount=0）等行只会带名字；尽早绑定，后续 TAG_CHANGE 才能生效。
                bindUnnamedPlayerIfUnambiguous(trimmed)
            }
        }

        // 2) 旧式日志：利用抉择候选项的 controller 反推玩家实体
        if payload.hasPrefix("Entities[") {
            if let name = pendingChoicePlayerName,
               let ctrl = PowerLogParser.controllerRaw(in: payload),
               let player = game.playerEntity(forControllerRaw: ctrl) {
                registerPlayerName(name, entityID: player.id)
                pendingChoicePlayerName = nil
            }
            return
        }

        // 3) 本地玩家发出的抉择（m_chosenEntities）→ 这些牌的控制者即本地玩家
        //    仅在换牌阶段采信：换牌时选的必然是自己的手牌；进入对局后的抉择可能选中
        //    对手的随从（例如指向性效果），若还按控制者推断会把本地玩家认成对手。
        if let r = payload.range(of: "m_chosenEntities["), isMulliganPhase {
            let rest = payload[r.upperBound...]
            if let bracketStart = rest.firstIndex(of: "["),
               let close = rest[bracketStart...].firstIndex(of: "]") {
                let bracket = String(rest[bracketStart...close])
                if let chosenEntityID = PowerLogParser.bracketID(bracket),
                   let chosen = game.entities[chosenEntityID],
                   let ctrl = chosen.controllerRaw,
                   let player = game.playerEntity(forControllerRaw: ctrl) {
                    setLocalHint(player.id)
                }
            }
        }
    }

    // MARK: - F3 ChoiceRecord（独立于本地身份推断）

    private enum ChoiceLogKind {
        case entityChoices
        case sendChoices
        case entitiesChosen
    }

    private func handleChoiceLog(_ payload: String, kind: ChoiceLogKind) {
        switch kind {
        case .entityChoices:
            if payload.hasPrefix("id=") {
                handleEntityChoicesHeader(payload)
            } else if payload.hasPrefix("Source=") {
                handleChoiceSource(payload)
            } else if payload.hasPrefix("Entities[") {
                handleChoiceOption(payload)
            }
        case .sendChoices:
            if payload.hasPrefix("id=") {
                handleChoiceResolutionHeader(payload)
            } else if payload.contains("m_chosenEntities[") {
                handleChosenEntity(payload)
            }
        case .entitiesChosen:
            if payload.hasPrefix("id=") {
                handleChoiceResolutionHeader(payload)
            } else if payload.hasPrefix("Entities[") {
                handleChosenEntity(payload)
            }
        }
    }

    private func handleEntityChoicesHeader(_ payload: String) {
        guard let choiceID = PowerLogParser.intValue(after: "id=", in: payload),
              payload.contains("ChoiceType=") else { return }
        activeChoiceID = choiceID
        activeResolvedChoiceID = nil
        guard choiceRecordIndexByID[choiceID] == nil else { return }
        let rawType = PowerLogParser.choiceTypeToken(payload)
        let playerID = choicePlayerEntityID(in: payload)
        let record = ChoiceRecord(
            gameID: game.gameCreatedToken ?? "",
            choiceID: choiceID,
            playerEntityID: playerID,
            rawType: rawType,
            kind: PowerLogParser.initialChoiceKind(rawType),
            turn: game.currentTurn,
            startedAt: currentLineDate
        )
        choiceRecordIndexByID[choiceID] = game.choiceRecords.count
        game.choiceRecords.append(record)
    }

    private func choicePlayerEntityID(in payload: String) -> Int? {
        let refs = PowerLogParser.playerReferences(in: payload)
        if let first = refs.first {
            registerPlayerName(first.name, entityID: first.id)
            return first.id
        }
        guard let range = payload.range(of: "Player=") else { return nil }
        var name = String(payload[range.upperBound...])
        for stop in [" TaskList=", " EntitiesCount=", " ChoiceType=", " CountMin="] {
            if let sr = name.range(of: stop) { name = String(name[..<sr.lowerBound]) }
        }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : nameToPlayer[trimmed]
    }

    private func handleChoiceSource(_ payload: String) {
        guard let choiceID = activeChoiceID,
              let idx = choiceRecordIndexByID[choiceID] else { return }
        let value = payload.dropFirst("Source=".count).trimmingCharacters(in: .whitespaces)
        if value == "GameEntity" {
            game.choiceRecords[idx].sourceEntityID = game.gameEntityID
            return
        }
        guard let bracket = PowerLogParser.choiceValueBracket(in: payload),
              let sourceID = PowerLogParser.bracketID(bracket) else { return }
        game.choiceRecords[idx].sourceEntityID = sourceID
        if let cardID = PowerLogParser.bracketCardID(bracket), !cardID.isEmpty {
            game.choiceRecords[idx].sourceCardID = cardID
        } else if let source = game.entities[sourceID],
                  let cardID = game.effectiveCardID(for: source), !cardID.isEmpty {
            game.choiceRecords[idx].sourceCardID = cardID
        }
    }

    private func handleChoiceOption(_ payload: String) {
        guard let choiceID = activeChoiceID,
              let idx = choiceRecordIndexByID[choiceID],
              let bracket = PowerLogParser.choiceValueBracket(in: payload),
              let entityID = PowerLogParser.bracketID(bracket) else { return }
        guard !game.choiceRecords[idx].options.contains(where: { $0.entityID == entityID }) else { return }
        let cardID = PowerLogParser.bracketCardID(bracket)
        game.choiceRecords[idx].options.append(ChoiceOption(entityID: entityID, cardID: cardID))
    }

    private func handleChoiceResolutionHeader(_ payload: String) {
        guard let choiceID = PowerLogParser.intValue(after: "id=", in: payload) else { return }
        activeResolvedChoiceID = choiceID
        if choiceRecordIndexByID[choiceID] == nil {
            let rawType = PowerLogParser.choiceTypeToken(payload)
            let record = ChoiceRecord(
                gameID: game.gameCreatedToken ?? "",
                choiceID: choiceID,
                rawType: rawType,
                kind: PowerLogParser.initialChoiceKind(rawType),
                turn: game.currentTurn,
                startedAt: currentLineDate,
                resolvedAt: currentLineDate
            )
            choiceRecordIndexByID[choiceID] = game.choiceRecords.count
            game.choiceRecords.append(record)
            return
        }
        if let idx = choiceRecordIndexByID[choiceID], game.choiceRecords[idx].resolvedAt == nil {
            game.choiceRecords[idx].resolvedAt = currentLineDate
        }
    }

    private func handleChosenEntity(_ payload: String) {
        guard let choiceID = activeResolvedChoiceID,
              let idx = choiceRecordIndexByID[choiceID],
              let bracket = PowerLogParser.choiceValueBracket(in: payload),
              let entityID = PowerLogParser.bracketID(bracket) else { return }
        if !game.choiceRecords[idx].chosenEntityIDs.contains(entityID) {
            game.choiceRecords[idx].chosenEntityIDs.append(entityID)
        }
        if let cardID = PowerLogParser.bracketCardID(bracket),
           !cardID.isEmpty,
           !game.choiceRecords[idx].chosenCardIDs.contains(cardID) {
            game.choiceRecords[idx].chosenCardIDs.append(cardID)
        }
    }

    private static func choiceTypeToken(_ payload: String) -> String? {
        guard let range = payload.range(of: "ChoiceType=") else { return nil }
        let token = payload[range.upperBound...].prefix { $0 != " " }
        return token.isEmpty ? nil : String(token)
    }

    private static func initialChoiceKind(_ rawType: String?) -> ChoiceKind {
        switch (rawType ?? "").uppercased() {
        case "MULLIGAN": return .mulligan
        case "CHOOSE_ONE": return .chooseOne
        case "GENERAL": return .general
        default: return .unknown
        }
    }

    private static func firstBracket(in s: String) -> String? {
        guard let start = s.firstIndex(of: "[") else { return nil }
        var depth = 0
        var idx = start
        while idx < s.endIndex {
            let ch = s[idx]
            if ch == "[" { depth += 1 }
            else if ch == "]" {
                depth -= 1
                if depth == 0 { return String(s[start...idx]) }
            }
            idx = s.index(after: idx)
        }
        return nil
    }

    /// `Entities[0]=[...]` / `m_chosenEntities[0]=[...]` 的索引括号不能当成值；
    /// 从 `=[` 开始取真正的实体括号，`Source=[...]` 仍回退到 firstBracket。
    private static func choiceValueBracket(in s: String) -> String? {
        if let range = s.range(of: "=[") {
            return firstBracket(in: String(s[range.lowerBound...]))
        }
        return firstBracket(in: s)
    }

    private func handlePlayerMeta(_ payload: String, comma: String.Index) {
        let afterID = payload[payload.index(payload.startIndex, offsetBy: "PlayerID=".count)..<comma]
        guard let pid = Int(afterID.trimmingCharacters(in: .whitespaces)) else { return }
        guard let range = payload.range(of: "PlayerName=") else { return }
        let name = payload[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if let entity = game.playerEntitiesInOrder().first(where: { $0.playerID == pid }) {
            registerPlayerName(name, entityID: entity.id)
            // 对手在 DebugPrintGame 里常是占位名 UNKNOWN HUMAN PLAYER；它不是身份依据，
            // 否则会变成「双方都有名字」，导致退回 PlayerID=1 而在本地是后手（PlayerID=2）时读反。
            if !name.uppercased().hasPrefix("UNKNOWN") {
                game.metaPlayerNames[entity.id] = name
            }
            // 真实 BattleTag 通常只出现在本地玩家身上；名字出现后重新确认我方初始牌库。
            if isSetupComplete { refreshLocalDeckSelectionIfNeeded() }
        }
    }

    /// 设定 / 更新本地账号身份。跨会话持久化的账号会让新对局在开局就锁定我方。
    public func setPreferredLocalAccount(hi: Int?, lo: Int?) {
        preferredLocalAccountHi = hi
        preferredLocalAccountLo = lo
        game.preferredLocalAccountHi = hi
        game.preferredLocalAccountLo = lo
        if isSetupComplete { refreshLocalDeckSelectionIfNeeded() }
    }

    /// 本地身份来源发生变化（名字、账号、提示）后，重新选一次我方初始牌库。
    private func refreshLocalDeckSelectionIfNeeded() {
        guard let localID = game.resolvedLocalPlayerEntityID() else { return }
        let desired = game.setupDeckIDsByPlayer[localID] ?? []
        if game.initialLocalDeckIDs != desired {
            applyLocalDeckSelection()
        }
    }

    /// 是否仍处于开局 / 换牌阶段（决定能否用揭示牌或本地抉择来推断我方）。
    private var isMulliganPhase: Bool {
        if let step = game.gameEntity?.tag("STEP")?.uppercased() {
            if step.contains("MULLIGAN") || step.contains("BEGIN") { return true }
            // 正式回合之后不再用「本地抉择选中的牌」推断身份。
            if step.contains("MAIN") || step.contains("FINAL") || step.contains("END") { return false }
        }
        let states = game.playerEntitiesInOrder().compactMap { $0.tag("MULLIGAN_STATE")?.uppercased() }
        if states.isEmpty { return true }
        return states.contains { $0 == "INPUT" || $0 == "DEALING" || $0 == "WAITING" }
    }

    private func registerPlayerName(_ rawName: String, entityID: Int) {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.uppercased().hasPrefix("UNKNOWN") else { return }
        guard entityID > 0 else { return }
        // 只注册看起来像玩家实体的对象（存在且是 Player，或者由 Player= 引用）
        let e = entity(entityID)
        nameToPlayer[name] = entityID
        if game.playerNames[entityID] == nil {
            game.playerNames[entityID] = name
        }
        if let pending = pendingNameTags.removeValue(forKey: name) {
            for item in pending {
                applyTag(entity(entityID), tag: item.tag, value: item.value, transitions: true)
            }
        }
        _ = e
    }

    // MARK: - Tag application & transitions

    private func applyTag(_ e: Entity, tag: String, value: String, transitions: Bool) {
        // 复制牌（例如拟态）的 COPIED_FROM_ENTITY_ID 指向被复制的原牌实体。
        // 原牌若仍是隐藏牌，复制牌已经揭示了它的身份，这里顺手把原牌也标记为已知，
        // 这样对手手牌里被抽到/复制的牌就能显示真实卡名。
        if tag == "COPIED_FROM_ENTITY_ID", let sourceID = Int(value) {
            e.tags[tag] = value
            if let cid = e.cardID, !cid.isEmpty,
               let source = game.entities[sourceID],
               (source.cardID ?? "").isEmpty {
                source.cardID = cid
                game.noteRevealed(entityID: sourceID, cardID: cid)
            }
            return
        }
        if tag == "ZONE" {
            let newZone = Zone(logValue: value)
            let oldZone = e.zone
            if oldZone != newZone {
                e.tags["ZONE"] = newZone.rawValue
                if newZone == .hand {
                    // 发牌时 TURN 可能已是 1。仅在换牌阶段记作起手，重连快照不猜回合。
                    if game.currentTurn <= 1 && isMulliganPhase {
                        e.enteredHandTurn = 0
                    } else {
                        e.enteredHandTurn = transitions && game.currentTurn > 0 ? game.currentTurn : nil
                    }
                } else if oldZone == .hand {
                    e.enteredHandTurn = nil
                }
                if newZone == .deck {
                    if !e.hasEverBeenInDeck {
                        e.hasEverBeenInDeck = true
                        e.firstDeckEntryTurn = game.currentTurn
                        e.firstDeckEntryAt = currentLineDate
                    }
                    recordDeckBottomSources(for: e)
                } else if oldZone == .deck {
                    clearDeckBottomSources(for: e)
                }
                if newZone == .secret {
                    e.everSecret = true
                    if e.secretTurn == nil { e.secretTurn = game.currentTurn }
                }
                if transitions {
                    handleZoneTransition(e, from: oldZone, to: newZone)
                }
            }
            return
        }
        if tag == "CONTROLLER", let raw = Int(value) {
            e.tags["CONTROLLER"] = String(raw)
            return
        }
        if tag == "CREATOR" || tag == "CREATOR_DBID" {
            e.tags[tag] = value
            if e.zone == .deck { recordDeckBottomSources(for: e) }
            return
        }
        // 结算后仍会收到玩家标签。最后一段只结算一次，不再启动行动计时。
        if tag == "STATE", e.id == game.gameEntityID, value.uppercased() == "COMPLETE",
           let seconds = currentLineSeconds {
            game.actionClock.change(player: nil, at: seconds)
        }
        if tag == "CURRENT_PLAYER", game.playerEntityIDs.contains(e.id),
           game.gameEntity?.tag("STATE")?.uppercased() != "COMPLETE",
           let seconds = currentLineSeconds {
            if value == "1" {
                game.actionClock.change(player: e.id, at: seconds)
            } else if value == "0", game.actionClock.active == e.id {
                game.actionClock.change(player: nil, at: seconds)
            }
        }
        if tag == "HERO_ENTITY" || tag == "CURRENT_PLAYER" || tag == "TURN" {
            e.tags[tag] = value
            return
        }
        if tag == "STEP" {
            e.tags[tag] = value
            if e.id == game.gameEntityID, value.uppercased() == "MAIN_READY",
               let seconds = currentLineSeconds {
                game.turnStartedAtSeconds = seconds
                game.turnStartedAt = currentLineDate
            }
            return
        }
        e.tags[tag] = value
    }

    private func handleZoneTransition(_ e: Entity, from old: Zone, to new: Zone) {
        if old == .deck && (new == .graveyard || new == .removed) {
            recordDeckRemoval(e)
        }
        // 牌回到牌库（如起手换牌）→ 清除抽到标记
        if new == .deck {
            e.drawnAtTurn = nil
        }
        if old == .deck && new == .hand {
            if e.drawnAtTurn == nil { e.drawnAtTurn = game.currentTurn }
            return
        }
        // 任何进入战场的随从/地标都记录一次入场事件；手牌打出与召唤/衍生的 fromHand 不同。
        if new == .play && old != .play {
            let type = e.cardType ?? ""
            if !["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT"].contains(type),
               let ctrl = e.controllerRaw,
               let player = game.playerEntity(forControllerRaw: ctrl) {
                game.summonEvents.append(SummonEvent(
                    entityID: e.id,
                    playerEntityID: player.id,
                    turn: game.currentTurn,
                    fromHand: old == .hand,
                    at: currentLineDate, originalCardID: game.effectiveCardID(for: e)
                ))
            }
        }
        // 从手牌打出：进入战场，或奥秘直接进入奥秘区
        if old == .hand && (new == .play || new == .secret) {
            // 过滤英雄技能/英雄等非卡牌
            let type = e.cardType ?? ""
            if ["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT"].contains(type) { return }
            if let ctrl = e.controllerRaw, let player = game.playerEntity(forControllerRaw: ctrl) {
                game.playEvents.append(PlayEvent(
                    entityID: e.id,
                    playerEntityID: player.id,
                    turn: game.currentTurn,
                    cost: e.tagInt("COST"),
                    cardID: game.effectiveCardID(for: e),
                    at: currentLineDate
                ))
            }
        }
    }

    /// 牌从牌库进入墓地/被移除且不属于爆牌 → 撕牌。
    /// 只跟踪牌库，避免把换牌、弃牌和变形时的旧卡实体误当成撕牌。
    private func recordDeckRemoval(_ e: Entity) {
        let type = e.cardType ?? ""
        if ["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT"].contains(type) { return }
        let owner = e.controllerRaw ?? e.tagInt("OWNER")
        let sequence = game.nextCardRemovalSequence
        game.nextCardRemovalSequence += 1
        game.cardRemovalEvents.append(CardRemovalEvent(
            sequence: sequence,
            entityID: e.id,
            kind: .torn,
            ownerPlayerID: owner,
            fromZone: .deck,
            turn: game.currentTurn,
            sourceEntityID: currentSourceEntityID(),
            at: currentLineDate
        ))
    }

    private func currentSourceEntityID() -> Int? {
        for frame in blockStack.reversed() {
            if let id = frame.triggerEntityID { return id }
        }
        return nil
    }

    private func handleMetaData(_ payload: String) {
        pendingBurnInfoCount = 0
        pendingBurnEntityIDs.removeAll()
        pendingBurnPlayers.removeAll()
        guard payload.contains("Meta=BURNED_CARD"),
              let count = PowerLogParser.intValue(after: "InfoCount=", in: payload),
              count > 0 else { return }
        pendingBurnInfoCount = count
    }

    private func handleMetaInfo(_ payload: String) {
        guard pendingBurnInfoCount > 0,
              let entityID = PowerLogParser.bracketID(payload) else { return }
        pendingBurnEntityIDs.append(entityID)
        pendingBurnPlayers.append(PowerLogParser.intValue(after: "player=", in: payload))
        guard pendingBurnEntityIDs.count >= pendingBurnInfoCount else { return }

        let source = currentSourceEntityID()
        for (index, id) in pendingBurnEntityIDs.enumerated() {
            let e = entity(id)
            let player = index < pendingBurnPlayers.count ? pendingBurnPlayers[index] : nil
            let owner = player ?? e.controllerRaw ?? e.tagInt("OWNER")
            let sequence = game.nextCardRemovalSequence
            game.nextCardRemovalSequence += 1
            game.burnedRemovalEvents.append(CardRemovalEvent(
                sequence: sequence,
                entityID: id,
                kind: .burned,
                ownerPlayerID: owner,
                fromZone: .deck,
                turn: game.currentTurn,
                sourceEntityID: source,
                at: currentLineDate
            ))
            game.burnedEntityIDs.insert(id)
        }
        pendingBurnInfoCount = 0
        pendingBurnEntityIDs.removeAll()
        pendingBurnPlayers.removeAll()
    }

    /// 牌库位置在日志里恒为 0（防作弊设计），所以“牌库底”只能靠效果文本与触发来源推断：
    /// 记录触发块的来源实体、CREATOR/CREATOR_DBID 链；快照层再确认来源牌文本是否真的写有
    /// “置于/置入/移至…牌库底”，避免把普通的洗牌或牌库顶移动误判成牌库底。
    private func recordDeckBottomSources(for e: Entity) {
        guard e.zone == .deck else { return }
        for frame in blockStack {
            if let sourceID = frame.triggerEntityID {
                addDeckBottomSource(entityID: sourceID, to: e)
            }
        }
        if let creator = e.tagInt("CREATOR") {
            addDeckBottomSource(entityID: creator, to: e)
        }
        if let dbf = e.tagInt("CREATOR_DBID") {
            e.deckBottomSourceDBIDs.insert(dbf)
        }
    }

    private func addDeckBottomSource(entityID: Int, to target: Entity, depth: Int = 0) {
        guard depth < 4, entityID != target.id, let source = game.entities[entityID] else { return }
        target.deckBottomSourceEntityIDs.insert(entityID)
        if let cid = game.effectiveCardID(for: source) {
            target.deckBottomSourceCardIDs.insert(cid)
        }
        if let dbf = source.tagInt("CREATOR_DBID") {
            target.deckBottomSourceDBIDs.insert(dbf)
        }
        if let creator = source.tagInt("CREATOR") {
            addDeckBottomSource(entityID: creator, to: target, depth: depth + 1)
        }
    }

    private func clearDeckBottomSources(for e: Entity) {
        e.deckBottomSourceEntityIDs.removeAll()
        e.deckBottomSourceCardIDs.removeAll()
        e.deckBottomSourceDBIDs.removeAll()
    }

    private func handleShuffleDeck(_ payload: String) {
        guard let range = payload.range(of: "PlayerID=") else { return }
        var digits = ""
        for ch in payload[range.upperBound...] {
            if ch.isNumber { digits.append(ch) } else { break }
        }
        guard let playerID = Int(digits), let player = game.playerEntity(forControllerRaw: playerID) else { return }
        // 洗牌会随机打乱牌库，之前记录的任何“牌库底”位置都不再可靠。
        for e in game.entities.values where e.zone == .deck {
            guard let ctrl = e.controllerRaw,
                  game.playerEntity(forControllerRaw: ctrl)?.id == player.id else { continue }
            clearDeckBottomSources(for: e)
        }
    }

    /// 初始化阶段结束：此时所有初始实体已经创建完毕，按玩家分别记录牌库卡位。
    /// 注意：真实日志里本地玩家不一定是 PlayerID=1（例如本地是 controller 2），
    /// 而且本地身份的线索（开局揭示的起手牌 / 玩家抉择）可能在之后才出现，
    /// 所以这里先把两位玩家的牌库卡位都存下来，等身份确定后再选出本地的那份。
    private func ensureSetupFinalized() {
        guard !isSetupComplete else { return }
        collectSetupDeckSlots(lock: true)
    }

    /// 初始化块尚未结束时（分片日志中途取快照）：重算但不锁定，等真正的事件边界到来再定稿。
    private func refreshSetupDeckSlotsIfOpen() {
        guard !isSetupComplete else { return }
        collectSetupDeckSlots(lock: false)
    }

    private func collectSetupDeckSlots(lock: Bool) {
        if lock { isSetupComplete = true }
        var byPlayer: [Int: [Int]] = [:]
        for id in game.entities.keys.sorted() {
            guard let e = game.entities[id] else { continue }
            guard e.id != game.gameEntityID, !game.playerEntityIDs.contains(e.id) else { continue }
            // 起手阶段牌可能已经从 DECK 移到 HAND（或直接用 zone=HAND 揭示），两边都算作牌库卡位
            guard e.zone == .deck || e.zone == .hand else { continue }
            guard let ctrl = e.controllerRaw, let owner = game.playerEntity(forControllerRaw: ctrl) else { continue }
            let type = (e.cardType ?? "").uppercased()
            // 未揭示的牌可能是空类型或 INVALID，不能因此漏掉牌库卡位
            if ["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT", "BATTLEGROUND_HERO"].contains(type) { continue }
            byPlayer[owner.id, default: []].append(e.id)
        }
        for key in byPlayer.keys { byPlayer[key]?.sort() }
        game.setupDeckIDsByPlayer = byPlayer
        applyLocalDeckSelection()
    }

    /// 把当前认定的本地玩家对应的牌库卡位设为 initialLocalDeckIDs。
    private func applyLocalDeckSelection() {
        guard let localID = game.resolvedLocalPlayerEntityID() else { return }
        let ids = game.setupDeckIDsByPlayer[localID] ?? []
        game.initialLocalDeckIDs = ids
        let idSet = Set(ids)
        for (id, e) in game.entities {
            e.isInitialDeckCard = idSet.contains(id)
        }
    }

    /// 设置本地玩家提示；变化时重新选择本地初始牌库。
    private func setLocalHint(_ playerEntityID: Int) {
        guard game.playerEntityIDs.contains(playerEntityID) else { return }
        let changed = game.localPlayerHint != playerEntityID
        game.localPlayerHint = playerEntityID
        if changed || game.initialLocalDeckIDs.isEmpty {
            applyLocalDeckSelection()
        }
    }

    /// 从一张「已揭示卡牌 ID」的牌推断本地玩家。
    /// 依据：开局/换牌阶段，只有本地玩家的起手牌与牌库顶会被揭示（对手的保持隐藏），
    /// 因此此时任何揭示出的非英雄卡牌，其控制者就是本地玩家。进入正式回合后不再采信，
    /// 以免把对手打出的牌误判成本地。
    private func noteLocalEvidence(from e: Entity) {
        let type = (e.cardType ?? "").uppercased()
        if ["HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT", "BATTLEGROUND_HERO"].contains(type) { return }
        // 仅限开局 / 换牌阶段（GameEntity 的 STEP 尚未进入 MAIN_* 等正式阶段）
        if let step = game.gameEntity?.tag("STEP")?.uppercased() {
            if !step.contains("MULLIGAN") && !step.contains("BEGIN") { return }
        }
        // 只采信手牌/牌库/候选区的牌，排除战场与墓地等（正式对局中的公开信息）
        let zone = e.zone
        guard zone == .deck || zone == .hand || zone == .setAside || zone == .invalid else { return }
        guard let ctrl = e.controllerRaw, let player = game.playerEntity(forControllerRaw: ctrl) else { return }
        setLocalHint(player.id)
    }

    private func entity(_ id: Int) -> Entity {
        if let e = game.entities[id] { return e }
        let e = Entity(id: id)
        game.entities[id] = e
        return e
    }

    // MARK: - Tag helpers

    private static let numericTagNames: [Int: String] = [
        17: "PLAYSTATE", 19: "STEP", 20: "TURN", 22: "FATIGUE", 23: "CURRENT_PLAYER", 24: "FIRST_PLAYER",
        25: "RESOURCES_USED", 26: "RESOURCES", 27: "HERO_ENTITY", 30: "PLAYER_ID", 38: "ATTACKING",
        43: "EXHAUSTED", 44: "DAMAGE", 45: "HEALTH", 47: "ATK", 48: "COST", 49: "ZONE", 50: "CONTROLLER",
        53: "ENTITY_ID", 176: "MAXRESOURCES", 187: "DURABILITY", 188: "SILENCED", 189: "WINDFURY",
        190: "TAUNT", 191: "STEALTH", 194: "DIVINE_SHIELD", 197: "CHARGE", 202: "CARDTYPE", 204: "STATE",
        208: "FREEZE", 215: "OVERLOAD", 217: "DEATHRATTLE", 218: "BATTLECRY", 219: "SECRET", 240: "IMMUNE",
        260: "FROZEN", 263: "ZONE_POSITION", 269: "NUM_CARDS_PLAYED_THIS_TURN", 271: "NUM_TURNS_IN_PLAY",
        292: "ARMOR", 295: "TEMP_RESOURCES", 296: "OVERLOAD_OWED", 297: "NUM_ATTACKS_THIS_TURN",
        313: "CREATOR", 334: "WEAPON", 363: "POISONOUS", 380: "HERO_POWER", 393: "OVERLOAD_LOCKED",
        399: "NUM_CARDS_DRAWN_THIS_TURN", 462: "QUEST", 685: "LIFESTEAL", 1085: "REBORN", 2311: "OBJECTIVE"
    ]

    static func normalizeTag(_ raw: String) -> String {
        if let n = Int(raw) {
            return numericTagNames[n] ?? raw
        }
        return raw.uppercased()
    }

    private func tagValue(tag: String, raw: String) -> String {
        // 命名值一般已是最终形式；数字值按常见枚举翻译
        guard let n = Int(raw) else { return raw }
        switch tag {
        case "ZONE":
            switch n { case 1: return "PLAY"; case 2: return "DECK"; case 3: return "HAND"; case 4: return "GRAVEYARD"; case 5: return "REMOVEDFROMGAME"; case 6: return "SETASIDE"; case 7: return "SECRET"; default: return "INVALID" }
        case "CARDTYPE":
            switch n { case 3: return "HERO"; case 4: return "MINION"; case 5: return "SPELL"; case 6: return "ENCHANTMENT"; case 7: return "WEAPON"; case 10: return "HERO_POWER"; case 39: return "LOCATION" ; default: return raw }
        case "PLAYSTATE":
            switch n { case 1: return "PLAYING"; case 2: return "WINNING"; case 3: return "LOSING"; case 4: return "WON"; case 5: return "LOST"; case 6: return "TIED"; case 7: return "DISCONNECTED"; case 8: return "CONCEDED"; default: return raw }
        case "STATE":
            switch n { case 1: return "LOADING"; case 2: return "RUNNING"; case 3: return "COMPLETE"; default: return raw }
        default:
            return raw
        }
    }

    // MARK: - Small parsing helpers

    private static func leadingInt(_ s: Substring) -> Int? {
        var digits = ""
        for ch in s { if ch.isNumber { digits.append(ch) } else { break } }
        return Int(digits)
    }

    static func intValue(after key: String, in s: String) -> Int? {
        guard let r = s.range(of: key) else { return nil }
        let rest = s[r.upperBound...]
        if let n = leadingInt(rest) { return n }
        // 支持负数
        if rest.hasPrefix("-") {
            let after = rest.dropFirst()
            if let v = leadingInt(after) { return -v }
        }
        return nil
    }

    static func token(after key: String, in s: String) -> String? {
        guard let r = s.range(of: key) else { return nil }
        let rest = s[r.upperBound...]
        guard let first = rest.first, first != " " else { return nil }
        let token = rest.prefix(while: { $0 != " " })
        return String(token)
    }

    static func value(after key: String, in s: String) -> String? {
        guard let r = s.range(of: key) else { return nil }
        let rest = s[r.upperBound...].drop(while: { $0 == " " })
        guard let first = rest.first else { return nil }
        if first == "[" {
            // 值不是括号形式时不会走到这里；简单取到空格
            return String(rest.prefix(while: { $0 != " " }))
        }
        return String(rest.prefix(while: { $0 != " " }))
    }

    /// 提取 "Entity=..." 的值：方括号形式返回完整括号串（处理嵌套括号），否则返回 token。
    static func entityToken(in s: String) -> String? {
        guard let r = s.range(of: "Entity=") else {
            return nil
        }
        let rest = s[r.upperBound...]
        guard let first = rest.first else { return nil }
        if first == "[" {
            var depth = 0
            var idx = rest.startIndex
            while idx < rest.endIndex {
                let ch = rest[idx]
                if ch == "[" { depth += 1 }
                else if ch == "]" {
                    depth -= 1
                    if depth == 0 {
                        return String(rest[rest.startIndex...idx])
                    }
                }
                idx = rest.index(after: idx)
            }
            return String(rest)
        }
        // 玩家名里可能带空格（例如 “The Innkeeper”），因此按 " tag=" 截断而不是按空格
        if let tagRange = rest.range(of: " tag=") {
            return String(rest[..<tagRange.lowerBound])
        }
        return String(rest.prefix(while: { $0 != " " }))
    }

    /// 从实体引用（如 "[... player=1]" 或 "Entities[0] = [.. player=2]"）中读取 controller 数值。
    static func controllerRaw(in s: String) -> Int? {
        guard let r = s.range(of: " player=") else { return nil }
        return leadingInt(s[r.upperBound...])
    }

    static func bracketAfterUpdating(_ s: String) -> String? {
        guard let r = s.range(of: "Updating ") else { return nil }
        let rest = s[r.upperBound...].drop(while: { $0 == " " })
        guard rest.first == "[" else { return nil }
        var depth = 0
        var idx = rest.startIndex
        while idx < rest.endIndex {
            let ch = rest[idx]
            if ch == "[" { depth += 1 }
            else if ch == "]" {
                depth -= 1
                if depth == 0 { return String(rest[rest.startIndex...idx]) }
            }
            idx = rest.index(after: idx)
        }
        return nil
    }

    /// 从实体括号引用里读取已揭示的卡牌 ID：`[entityName=火球术 id=12 ... cardId=CS2_029 player=1]`。
    /// 隐藏牌（cardId= 为空）或 name 字段里的干扰文本都不会命中。
    static func bracketCardID(_ bracket: String) -> String? {
        guard bracket.hasPrefix("[") else { return nil }
        var searchStart = bracket.startIndex
        while let r = bracket.range(of: "cardId=", range: searchStart..<bracket.endIndex) {
            let prev = r.lowerBound == bracket.startIndex ? "[" : bracket[bracket.index(before: r.lowerBound)]
            if prev == " " || prev == "[" {
                let rest = bracket[r.upperBound...]
                let token = rest.prefix(while: { $0 != " " && $0 != "]" })
                if !token.isEmpty {
                    return String(token)
                }
            }
            searchStart = r.upperBound
        }
        return nil
    }

    static func bracketZone(_ bracket: String) -> Zone? {
        guard let r = bracket.range(of: "zone=") else { return nil }
        let raw = bracket[r.upperBound...].prefix { $0 != " " && $0 != "]" }
        guard !raw.isEmpty else { return nil }
        return Zone(logValue: String(raw))
    }

    /// 从 "[name=xxx id=12 zone=HAND ...]" 里取出实体 ID。
    static func bracketID(_ bracket: String) -> Int? {
        var idx = bracket.startIndex
        while idx < bracket.endIndex {
            if bracket[idx...].hasPrefix("id=") {
                let prev = idx == bracket.startIndex ? "[" : bracket[bracket.index(before: idx)]
                if prev == " " || prev == "[" || prev == "," {
                    let after = bracket[bracket.index(idx, offsetBy: 3)...]
                    if let n = leadingInt(after) { return n }
                }
            }
            idx = bracket.index(after: idx)
        }
        return nil
    }

    /// 从任意 Choice 类日志里找出 "Player=[name=xxx id=2 ...]" 引用。
    static func playerReferences(in s: String) -> [(name: String, id: Int)] {
        var out: [(String, Int)] = []
        var searchStart = s.startIndex
        while let r = s.range(of: "Player=[", range: searchStart..<s.endIndex) {
            let rest = s[r.upperBound...]
            guard let close = rest.firstIndex(of: "]") else { break }
            let inner = String(rest[..<close])
            if let nameRange = inner.range(of: "name=") ?? inner.range(of: "entityName="),
               let idRange = inner.range(of: " id=", range: nameRange.upperBound..<inner.endIndex) {
                let name = String(inner[nameRange.upperBound..<idRange.lowerBound])
                let afterID = inner[idRange.upperBound...]
                if let id = leadingInt(afterID) {
                    out.append((name, id))
                }
            }
            searchStart = rest.index(after: close)
        }
        return out
    }
}
