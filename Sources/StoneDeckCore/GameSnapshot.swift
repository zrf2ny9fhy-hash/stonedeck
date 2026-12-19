import Foundation

public enum GamePhase: String, Sendable {
    case mulligan
    case playing
    case ended
}

/// 对局模式（由 Power.log 里 `DebugPrintGame()` 的 `GameType=` / `FormatType=` 行解析）。
public enum PlayMode: String, CaseIterable, Sendable {
    case standard
    case wild
    case classic
    case twist
    case arena
    case tavernBrawl
    case casual
    case friendly
    case practice
    case battlegrounds
    case unknown

    public var displayName: String {
        switch self {
        case .standard: return "标准模式"
        case .wild: return "狂野模式"
        case .classic: return "经典模式"
        case .twist: return "幻变模式"
        case .arena: return "竞技场"
        case .tavernBrawl: return "乱斗模式"
        case .casual: return "休闲模式"
        case .friendly: return "好友对战"
        case .practice: return "练习模式"
        case .battlegrounds: return "酒馆战棋"
        case .unknown: return "未知模式"
        }
    }

    /// 窄面板 / 徽章上的短名
    public var shortName: String {
        switch self {
        case .standard: return "标准"
        case .wild: return "狂野"
        case .classic: return "经典"
        case .twist: return "幻变"
        case .arena: return "竞技场"
        case .tavernBrawl: return "乱斗"
        case .casual: return "休闲"
        case .friendly: return "好友"
        case .practice: return "练习"
        case .battlegrounds: return "战棋"
        case .unknown: return ""
        }
    }

    /// 标准模式：查看衍生牌 / 生成来源时只保留标准系列合法的牌，隐藏狂野专属牌
    public var filtersDerivedByStandard: Bool { self == .standard }

    /// 由日志里的 GameType / FormatType 取值解析；未知取值回退 `.unknown`（不筛衍生牌）
    public static func resolve(gameType: String?, formatType: String?) -> PlayMode {
        let gt = (gameType ?? "").uppercased()
        let ft = (formatType ?? "").uppercased()
        // 新版竞技场使用 GT_UNDERGROUND_ARENA；它同时会带 FormatType=FT_WILD，
        // 必须先按 GameType 判成竞技场，不能落到下面按 FormatType 判成狂野。
        if gt.contains("ARENA") { return .arena }
        if gt == "GT_TAVERN_BRAWL" { return .tavernBrawl }
        if gt == "GT_BATTLEGROUNDS" || gt.hasPrefix("GT_BATTLEGROUNDS_") { return .battlegrounds }
        if gt == "GT_FRIENDLY" { return .friendly }
        if gt == "GT_VS_AI" { return .practice }
        if gt == "GT_RANKED" || gt == "GT_CASUAL" {
            switch ft {
            case "FT_STANDARD": return .standard
            case "FT_WILD": return .wild
            case "FT_CLASSIC": return .classic
            case "FT_TWIST": return .twist
            default: return gt == "GT_CASUAL" ? .casual : .unknown
            }
        }
        if gt == "GT_FIRESIDE_GATHERING" || gt == "GT_FRIENDLY" { return .friendly }
        if gt.isEmpty && ft.isEmpty { return .unknown }
        // 只拿到 FormatType（极少数日志）时也尽量判断
        switch ft {
        case "FT_STANDARD": return .standard
        case "FT_WILD": return .wild
        case "FT_CLASSIC": return .classic
        case "FT_TWIST": return .twist
        default: return .unknown
        }
    }
}

public enum MatchResult: String, Sendable {
    case win
    case loss
    case tie
    case unknown
}

public struct CardStack: Identifiable, Hashable, Sendable {
    public let id: String
    public let cardID: String
    public let name: String
    public let cost: Int
    public let count: Int
    public let rarity: String?
    public let text: String?
    public let isGenerated: Bool
}

public struct DrawnCardGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let cardID: String
    public let name: String
    public let cost: Int
    public let count: Int
    public let status: String
    public let rarity: String?
    public let text: String?
}

public struct HandCardItem: Identifiable, Hashable, Sendable {
    public let id: Int
    public let cardID: String
    public let name: String
    public let cost: Int
    public let rarity: String?
    public let text: String?
    public let isCoin: Bool
    /// 从牌库抽到这张牌时的回合（起手牌 / 日志没给时为 nil）
    public let drawnTurn: Int?
    /// 手牌里相对基础版本的攻击力 / 生命值增益（0 表示没有增益）
    public let buffAttack: Int
    public let buffHealth: Int
    /// 是否已锻造（`FORGED` 标签）
    public let isForged: Bool
}

/// 「对战开始时」效果：一张带 START_OF_GAME_KEYWORD 的牌触发，可能把一张隐藏牌放进某个牌库。
public struct StartOfGameEffectInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let cardID: String?
    public let name: String
    public let text: String?
    public let ownerIsLocal: Bool
    public let targetIsLocalDeck: Bool
    public let targetIsOpponentDeck: Bool
    public let hiddenEntityIDs: [Int]
    public let turn: Int
}

/// 全局效果：场上持续的光环，或已经打出并影响整局的效果。
public struct GlobalEffectInfo: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case aura
        case persistent
    }

    public let id: String
    public let cardID: String
    public let name: String
    public let text: String?
    public let ownerIsLocal: Bool
    public let kind: Kind
    public let count: Int
    public let turn: Int
    /// 非手牌释放的全局法术：CREATOR 对应的来源牌（例如混乱触须）。
    public let sourceCardID: String?
    public let sourceName: String?
}

/// 跨玩家的复制事件（例如拟态：对手抽牌，你获得复制）。
public struct CopyEventInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let creatorCardID: String?
    public let creatorName: String?
    public let cardID: String
    public let cardName: String
    public let sourceOwnerIsLocal: Bool
    public let destinationOwnerIsLocal: Bool
    public let count: Int
    public let turn: Int
}

/// 非初始牌进入牌库的记录（例如「宇宙具象」的随机洗入）。
/// 牌名未揭示时 `unknownCount` 保留数量；不能把未知牌伪造成具体卡牌。
public struct DeckInsertionEventInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let creatorCardID: String?
    public let creatorName: String?
    public let ownerIsLocal: Bool
    /// 本局通过该来源进入过牌库的实体总数。
    public let count: Int
    /// 当前仍在牌库中的数量。
    public let inDeckCount: Int
    /// 其中仍未揭示牌名的总数。
    public let unknownCount: Int
    /// 当前仍在牌库、且牌名仍未揭示的数量（用于记牌器里的未知洗入牌行）。
    public let unknownInDeckCount: Int
    public let knownCardIDs: [String]
    public let turn: Int

    public init(
        id: String, creatorCardID: String?, creatorName: String?,
        ownerIsLocal: Bool, count: Int, inDeckCount: Int,
        unknownCount: Int, unknownInDeckCount: Int,
        knownCardIDs: [String], turn: Int
    ) {
        self.id = id
        self.creatorCardID = creatorCardID
        self.creatorName = creatorName
        self.ownerIsLocal = ownerIsLocal
        self.count = count
        self.inDeckCount = inDeckCount
        self.unknownCount = unknownCount
        self.unknownInDeckCount = unknownInDeckCount
        self.knownCardIDs = knownCardIDs
        self.turn = turn
    }
}

/// 被撕掉或爆掉的牌（面板「撕牌 / 爆牌」两节）。
public struct CardLossInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let cardID: String?
    public let cardName: String
    public let ownerIsLocal: Bool
    public let fromDeck: Bool
    public let sourceCardID: String?
    public let sourceName: String?
    public let turn: Int
}

public struct PlayedCardInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let cardID: String
    public let name: String
    public let cost: Int
    public let turn: Int
    public let isSecret: Bool
}

public struct QuestStatus: Equatable, Sendable {
    public let id: Int
    public let cardID: String
    public let active: Bool
    public let progress: Int
    public let total: Int?
    public let objective: Bool
}

public struct AuraStatus: Equatable, Sendable {
    public let id: Int
    public let cardID: String
    public let turn: Int
    public let active: Bool
}

enum SecretZoneKind: String {
    case aura = "光环", quest = "任务", objective = "目标", secret = "奥秘"
}

extension Entity {
    /// SECRET 是共用区域。圣骑士光环同时带有 OBJECTIVE 和 OBJECTIVE_AURA。
    func secretZoneKind(cardID: String, cardDB: CardDB) -> SecretZoneKind {
        let card = cardID.isEmpty ? nil : cardDB.card(id: cardID)
        let tags = card?.mechanics ?? []
        if tagBool("OBJECTIVE_AURA") || tags.contains("OBJECTIVE_AURA") { return .aura }
        if card?.isSecret == true || tagBool("SECRET") { return .secret }
        // 有些随包法术缺失机制字段，先于完整日志标签到达。
        if let card, card.type == "SPELL", card.name.hasSuffix("光环") { return .aura }
        if tagBool("QUEST") || tagBool("SIDEQUEST") || tagBool("QUESTLINE") ||
            tags.contains(where: { ["QUEST", "SIDEQUEST", "QUESTLINE"].contains($0) }) { return .quest }
        if tagBool("OBJECTIVE") || tags.contains("OBJECTIVE") { return .objective }
        if (tagInt("QUEST_PROGRESS_TOTAL") ?? 0) > 0 { return .quest }
        return .secret
    }
}

public struct SecretInfo: Identifiable, Hashable, Sendable {
    public let id: Int
    public let cardID: String
    public let name: String
    public let isActive: Bool
    public let turn: Int
}

public struct MinionKeywords: Hashable, Sendable {
    public let taunt: Bool
    public let divineShield: Bool
    public let windfury: Bool
    public let stealth: Bool
    public let frozen: Bool
    public let poisonous: Bool
    public let lifesteal: Bool
    public let deathrattle: Bool
    public let reborn: Bool

    public var badges: [String] {
        var out: [String] = []
        if taunt { out.append("嘲讽") }
        if divineShield { out.append("圣盾") }
        if windfury { out.append("风怒") }
        if stealth { out.append("潜行") }
        if frozen { out.append("冻结") }
        if poisonous { out.append("剧毒") }
        if lifesteal { out.append("吸血") }
        if deathrattle { out.append("亡语") }
        if reborn { out.append("复生") }
        return out
    }
}

public struct MinionInfo: Identifiable, Hashable, Sendable {
    public let id: Int
    public let cardID: String
    public let name: String
    public let attack: Int
    public let health: Int
    public let maxHealth: Int
    public let keywords: MinionKeywords
    public let exhausted: Bool
    public let cardText: String?
    public let zonePosition: Int
    /// 该随从是第几个进入战场的（按玩家各自计数，1 起）；没有入场记录时为 nil
    public let playOrder: Int?
    /// 入场是否来自手牌；nil 表示没有可确认的入场事件。
    public let entryFromHand: Bool?
}

/// 局内紧凑计数器条的一条计数（例如「下抽疲劳 +3」「尸体 5」）。
public struct CounterInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

/// 对局内曾达到的最大资源峰值（只增不减）。
public struct PlayerPeaks: Equatable, Sendable {
    public let peakMana: Int
    public let peakHealth: Int

    public init(peakMana: Int, peakHealth: Int) {
        self.peakMana = peakMana
        self.peakHealth = peakHealth
    }

    public static let zero = PlayerPeaks(peakMana: 0, peakHealth: 0)
}

public struct PlayerSnapshot: Identifiable, Equatable, Sendable {
    public let id: Int
    public let isLocal: Bool
    public let name: String
    /// 炉石 `GameAccountId` 的高位 / 低位；低位（lo）是同一命名空间下区分账号的稳定数字。
    public let accountHi: Int
    public let accountLo: Int
    public let heroCardID: String?
    public let heroClass: HeroClass
    public let health: Int
    public let maxHealth: Int
    public let armor: Int
    public let heroAttack: Int
    public let mana: Int
    public let maxMana: Int
    public let overloaded: Int
    public let handCount: Int
    public let deckCount: Int
    public let fatigue: Int
    public let isCurrent: Bool
    public let isFirst: Bool
    public let playState: String

    /// 用于显示的账号 ID（优先低位 lo，其次高位 hi）。
    public var accountID: String? {
        if accountLo != 0 { return String(accountLo) }
        if accountHi != 0 { return String(accountHi) }
        return nil
    }

    /// 日志里的真实玩家名（BattleTag）；`你` / `对手` / `UNKNOWN…` 等占位名返回 nil。
    public var realName: String? {
        Self.realName(from: name)
    }

    /// 识别到的玩家身份（标题栏显示用）：优先真实 BattleTag，其次账号数字 ID（`ID 123456`）。
    public var trackerIdentity: String? {
        Self.trackerIdentity(name: name, accountHi: accountHi, accountLo: accountLo)
    }

    /// 清理日志玩家名：占位名（你 / 对手 / UNKNOWN…）视为未识别。
    public static func realName(from rawName: String?) -> String? {
        let trimmed = (rawName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "你", trimmed != "对手" else { return nil }
        guard !trimmed.uppercased().hasPrefix("UNKNOWN") else { return nil }
        return trimmed
    }

    /// 由玩家名与账号 ID 组合出显示身份：真实 BattleTag 优先，其次账号数字 ID，否则 nil。
    public static func trackerIdentity(name: String?, accountHi: Int, accountLo: Int) -> String? {
        if let name = realName(from: name) { return name }
        if accountLo != 0 { return "ID \(accountLo)" }
        if accountHi != 0 { return "ID \(accountHi)" }
        return nil
    }

    /// 已经吃到或即将吃到疲劳：有 FATIGUE 标签，或牌库已经为空。
    public var hasFatigueWarning: Bool { fatigue > 0 || deckCount == 0 }
}

public struct GameSnapshot: Equatable, Sendable {
    public let phase: GamePhase
    public let turn: Int
    public let result: MatchResult
    public let local: PlayerSnapshot
    public let opponent: PlayerSnapshot
    public let remainingDeck: [CardStack]
    public let generatedInDeck: [CardStack]
    /// 已确认被放到牌库底的牌（独立于牌库中列表展示）。
    public let localDeckBottom: [CardStack]
    public let opponentDeckBottom: [CardStack]
    public let drawnCards: [DrawnCardGroup]
    public let initialDeckCount: Int
    /// 初始牌库中仍在牌库且尚未揭示身份的卡位。
    public let unknownDeckCount: Int
    public internal(set) var uncertainDeckIDs: [String] = []
    public internal(set) var uncertainDeckNames: [String] = []
    public let hand: [HandCardItem]
    public let opponentKnownHand: [HandCardItem]
    public let opponentSlots: [HandSlot]
    public let actionClock: ActionClock
    public let opponentPlayed: [PlayedCardInfo]
    public let opponentSecrets: [SecretInfo]
    public var opponentAuras: [AuraStatus] = []
    public var opponentQuests: [QuestStatus] = []
    public let localBoard: [MinionInfo]
    public let opponentBoard: [MinionInfo]
    /// 对局模式（标准 / 狂野 / 竞技场 / 乱斗…）
    public let mode: PlayMode
    /// CREATE_GAME 时间戳，用于跨重启识别同一局、避免历史战绩重复。
    public let gameCreatedToken: String
    /// 当前行动方回合开始的日志当日时间（秒）；用于标题栏回合计时。
    public let turnStartedAtSeconds: Double?
    /// 由会话目录日期 + 行时间得到的绝对时间；无法确定日期时为 nil。
    public let turnStartedAt: Date?
    public let gameStartedAt: Date?
    public let gameEndedAt: Date?
    public let lastEventAt: Date?
    /// 原始 GameType / FormatType / BuildNumber，用于历史上下文。
    public let gameTypeRaw: String?
    public let formatTypeRaw: String?
    public let buildNumberRaw: String?
    /// 我方初始牌库 30 个卡位里已经揭示出来的牌（卡牌 ID → 张数）。
    /// 这些牌可以确定来自你的卡组（不是衍生/幸运币），用于「未导入卡组时自动学习卡组」。
    public let localInitialDeckRevealed: [String: Int]
    /// 已知的对手牌库内容（例如对战开始时藏进对手牌库的莱恩国王）。
    public let opponentKnownDeck: [CardStack]
    /// 对战开始时触发的效果（卡牌 + 目标）。
    public let startOfGameEffects: [StartOfGameEffectInfo]
    /// 场上光环 / 本局持续的全局效果。
    public let globalEffects: [GlobalEffectInfo]
    /// 复制对手牌的事件（拟态等）。
    public let copyEvents: [CopyEventInfo]
    /// 手牌已满时抽牌被爆掉的牌。
    public let burnedCards: [CardLossInfo]
    /// 被卡牌效果直接撕掉/摧毁的牌库牌。
    public let tornCards: [CardLossInfo]
    /// F3：换牌 / 发现 / 其他选择的本地记录（未知牌保持 nil，不猜）。
    public let choiceRecords: [ChoiceRecord]
    /// 双方手牌打出的顺序、费用和卡牌 ID；供「上一张牌」动态关联使用。
    public let playEvents: [PlayEvent]
    /// 对手卡组的原型推测（证据不足 / 模式不支持时为 nil）
    public var opponentDeckGuess: OpponentDeckGuess? = nil
    /// 我方 / 对手的紧凑计数器条（疲劳、尸体、法强、墓地等；没有内容时为空）
    public var localCounters: [CounterInfo] = []
    public var opponentCounters: [CounterInfo] = []
    /// 双方本局曾达到的最大法力 / 生命峰值
    public var localPeaks: PlayerPeaks = .zero
    public var opponentPeaks: PlayerPeaks = .zero
    /// 对手有未揭晓奥秘时的可能候选（候选，非确切答案）
    public var secretCandidates: [SecretCandidate] = []
    /// A13：用户手动导入的对手牌表（未导入时为 nil；只在对手职业匹配时生效）
    public var opponentDeckPlan: OpponentDeckPlan? = nil
    /// A13：按导入牌表推算的对手牌库剩余（牌表 − 已确认离开牌库的牌；不是日志确认）
    public var opponentPlanProgress: OpponentPlanProgress? = nil
    /// 非初始牌进入牌库的事件（洗入/置入），例如「宇宙具象」。
    public var deckInsertionEvents: [DeckInsertionEventInfo] = []

    /// A10：只暴露本地玩家已分类为发现、且确实做出了选择（超时不算）的记录。
    public var discoverRecords: [ChoiceRecord] {
        choiceRecords.filter {
            $0.playerIsLocal == true && $0.kind == .discover && !$0.chosenEntityIDs.isEmpty
        }
    }

    /// A8：本局关键牌回顾（资源条目 + 全局/开局效果自动补充，按同侧同牌合并）。
    public var keyCardRecaps: [KeyCardRecap] {
        KeyCardReviewBuilder.build(snapshot: self)
    }

    public var remainingCount: Int { remainingDeck.reduce(0) { $0 + $1.count } }
    public var generatedCount: Int { generatedInDeck.reduce(0) { $0 + $1.count } }
    public var drawnCount: Int { drawnCards.reduce(0) { $0 + $1.count } }
    /// 当前仍在我方牌库、但尚未揭示牌名的非初始牌（例如被随机洗入的未知牌）。
    public var localUnknownInsertedInDeckCount: Int {
        deckInsertionEvents.filter(\.ownerIsLocal).reduce(0) { $0 + $1.unknownInDeckCount }
    }
    /// 玩家对战中双方各行动一次算一个完整回合。日志的 TURN 每换一方加 1，
    /// 所以第 1、2 个玩家回合都属于第 1 回合，第 3、4 个属于第 2 回合。
    public var round: Int { max(1, (turn + 1) / 2) }
    public var isLocalTurn: Bool { phase == .playing && local.isCurrent }
    public var isOpponentTurn: Bool { phase == .playing && opponent.isCurrent }
    public var boardCount: Int { localBoard.count + opponentBoard.count }
    public var isLocalDeckEmpty: Bool { remainingCount == 0 && generatedCount == 0 }
}

public enum GameSnapshotBuilder {

    private static let nonCardTypes: Set<String> = [
        "HERO", "HERO_POWER", "PLAYER", "GAME", "ENCHANTMENT",
        "BATTLEGROUND_HERO_BUDDY", "BATTLEGROUND_SPELL", "BATTLEGROUND_QUEST_REWARD",
        "BATTLEGROUND_ANOMALY", "BATTLEGROUND_TRINKET", "BATTLEGROUND_HERO"
    ]

    public static func build(state: GameLogState, cardDB: CardDB = .shared) -> GameSnapshot? {
        guard let gameEntity = state.gameEntity,
              !state.localPlayerIsAmbiguous,
              let localEntity = state.localPlayerEntity(),
              let opponentEntity = state.opponentPlayerEntity() else { return nil }
        let localID = localEntity.id
        let oppID = opponentEntity.id

        let phase = resolvePhase(state: state, gameEntity: gameEntity, local: localEntity)
        let turn = state.currentTurn
        let mode = PlayMode.resolve(gameType: state.gameTypeRaw, formatType: state.formatTypeRaw)

        let localHero = heroEntity(for: localEntity, state: state)
        let opponentHero = heroEntity(for: opponentEntity, state: state)

        // 手牌
        let handItems = makeHandItems(ownerID: localID, state: state, cardDB: cardDB)
        let oppKnownHand = makeHandItems(ownerID: oppID, state: state, cardDB: cardDB)

        // 牌库
        var remainingStacks: [String: (cardID: String, cost: Int, count: Int)] = [:]
        var drawnGroups: [String: (cardID: String, cost: Int, status: String, count: Int)] = [:]
        let initialSet = Set(state.initialLocalDeckIDs)

        for id in state.initialLocalDeckIDs {
            guard let e = state.entities[id], let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            let cost = e.tagInt("COST") ?? cardDB.card(id: cid)?.cost ?? 0
            switch e.zone {
            case .deck:
                let key = "\(cid)|\(cost)"
                let cur = remainingStacks[key]
                remainingStacks[key] = (cid, cost, (cur?.count ?? 0) + 1)
            default:
                let status = e.zone == .secret ? e.secretZoneKind(cardID: cid, cardDB: cardDB).rawValue : statusText(for: e.zone)
                let key = "\(cid)|\(status)"
                let cur = drawnGroups[key]
                drawnGroups[key] = (cid, cost, status, (cur?.count ?? 0) + 1)
            }
        }

        var generatedStacks: [String: (cardID: String, cost: Int, count: Int)] = [:]
        for e in state.entities.values {
            guard !initialSet.contains(e.id), let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            guard e.zone == .deck, ownerEntityID(of: e, state: state) == localID, isPlayableCard(e) else { continue }
            let cost = e.tagInt("COST") ?? cardDB.card(id: cid)?.cost ?? 0
            let key = "\(cid)|\(cost)"
            let cur = generatedStacks[key]
            generatedStacks[key] = (cid, cost, (cur?.count ?? 0) + 1)
        }

        let remainingDeck = buildStacks(remainingStacks, db: cardDB, generated: false)
        let generatedInDeck = buildStacks(generatedStacks, db: cardDB, generated: true)
        var localBottom: [String: (cardID: String, cost: Int, count: Int)] = [:]
        var opponentBottom: [String: (cardID: String, cost: Int, count: Int)] = [:]
        for e in state.entities.values where e.zone == .deck {
            guard let owner = ownerEntityID(of: e, state: state), owner == localID || owner == oppID else { continue }
            guard hasBottomDeckSource(e, state: state, cardDB: cardDB) else { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty, isPlayableCard(e) else { continue }
            let cost = e.tagInt("COST") ?? cardDB.card(id: cid)?.cost ?? 0
            let key = "\(cid)|\(cost)"
            if owner == localID {
                let cur = localBottom[key]
                localBottom[key] = (cid, cost, (cur?.count ?? 0) + 1)
            } else {
                let cur = opponentBottom[key]
                opponentBottom[key] = (cid, cost, (cur?.count ?? 0) + 1)
            }
        }
        let localDeckBottom = buildStacks(localBottom, db: cardDB, generated: false)
        let opponentDeckBottom = buildStacks(opponentBottom, db: cardDB, generated: false)
        let drawnCards: [DrawnCardGroup] = drawnGroups.map { key, v in
            let info = cardDB.card(id: v.cardID)
            return DrawnCardGroup(id: key, cardID: v.cardID, name: cardDB.displayName(for: v.cardID), cost: v.cost, count: v.count, status: v.status, rarity: info?.rarity, text: info?.text)
        }.sorted { lhs, rhs in
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            if lhs.status != rhs.status { return statusOrder(lhs.status) < statusOrder(rhs.status) }
            return lhs.name < rhs.name
        }

        // 对手已打出的牌
        var played: [PlayedCardInfo] = []
        var seq = 0
        for ev in state.playEvents where ev.playerEntityID == oppID {
            guard let e = state.entities[ev.entityID] else { continue }
            if e.everSecret { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            seq += 1
            let cost = cardDB.card(id: cid)?.cost ?? 0
            played.append(PlayedCardInfo(id: "\(ev.entityID)-\(seq)", cardID: cid, name: cardDB.displayName(for: cid), cost: cost, turn: ev.turn, isSecret: false))
        }

        // 对手奥秘
        var secrets: [SecretInfo] = []
        var quests: [QuestStatus] = []
        var auras: [AuraStatus] = []
        for e in state.entities.values where e.everSecret {
            guard ownerEntityID(of: e, state: state) == oppID, isPlayableCard(e) else { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            let kind = e.secretZoneKind(cardID: cid, cardDB: cardDB)
            if kind == .aura {
                auras.append(AuraStatus(id: e.id, cardID: cid, turn: e.secretTurn ?? 0, active: e.zone == .secret))
                continue
            }
            if kind == .quest || kind == .objective {
                quests.append(QuestStatus(id: e.id, cardID: cid, active: e.zone == .secret,
                                          progress: e.tagInt("QUEST_PROGRESS") ?? 0,
                                          total: e.tagInt("QUEST_PROGRESS_TOTAL"), objective: kind == .objective))
                continue
            }
            secrets.append(SecretInfo(id: e.id, cardID: cid, name: cardDB.displayName(for: cid), isActive: e.zone == .secret, turn: e.secretTurn ?? 0))
        }
        secrets.sort { ($0.turn, $0.id) < ($1.turn, $1.id) }

        // 奥秘助手：对手还有未揭晓的奥秘时，按职业 / 模式 / 已打出牌给出候选
        let secretCandidates = makeSecretCandidates(
            state: state, oppID: oppID, heroClass: cardDB.heroClass(forCardID: opponentHero?.cardID) ?? .neutral,
            mode: mode, played: played, cardDB: cardDB
        )

        // 场面随从：按 summonEvents 计算每个随从/地标的入场序号（按玩家各自计数）
        var playOrderByEntity: [Int: Int] = [:]
        var entryFromHandByEntity: [Int: Bool] = [:]
        var playSeqByPlayer: [Int: Int] = [:]
        for ev in state.summonEvents {
            guard let e = state.entities[ev.entityID] else { continue }
            let type = e.cardType ?? ""
            guard type == "MINION" || type == "LOCATION" else { continue }
            let seq = (playSeqByPlayer[ev.playerEntityID] ?? 0) + 1
            playSeqByPlayer[ev.playerEntityID] = seq
            playOrderByEntity[ev.entityID] = seq
            entryFromHandByEntity[ev.entityID] = ev.fromHand
        }
        var localBoard: [MinionInfo] = []
        var oppBoard: [MinionInfo] = []
        for e in state.entities.values where e.zone == .play {
            guard let type = e.cardType, type == "MINION" || type == "LOCATION" else { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            let owner = ownerEntityID(of: e, state: state)
            guard owner == localID || owner == oppID else { continue }
            let info = cardDB.card(id: cid)
            let maxHP = e.tagInt("HEALTH") ?? info?.health ?? 0
            let dmg = e.tagInt("DAMAGE") ?? 0
            let atk = e.tagInt("ATK") ?? info?.attack ?? 0
            let kw = MinionKeywords(
                taunt: e.tagBool("TAUNT"),
                divineShield: e.tagBool("DIVINE_SHIELD"),
                windfury: e.tagBool("WINDFURY"),
                stealth: e.tagBool("STEALTH"),
                frozen: e.tagBool("FROZEN"),
                poisonous: e.tagBool("POISONOUS"),
                lifesteal: e.tagBool("LIFESTEAL"),
                deathrattle: e.tagBool("DEATHRATTLE"),
                reborn: e.tagBool("REBORN")
            )
            let m = MinionInfo(id: e.id, cardID: cid, name: cardDB.displayName(for: cid), attack: atk, health: max(0, maxHP - dmg), maxHealth: maxHP, keywords: kw, exhausted: e.tagBool("EXHAUSTED"), cardText: info?.text, zonePosition: e.zonePosition, playOrder: playOrderByEntity[e.id], entryFromHand: entryFromHandByEntity[e.id])
            if owner == localID { localBoard.append(m) } else { oppBoard.append(m) }
        }
        localBoard.sort { ($0.zonePosition, $0.id) < ($1.zonePosition, $1.id) }
        oppBoard.sort { ($0.zonePosition, $0.id) < ($1.zonePosition, $1.id) }

        var unknownDeck = 0
        for id in state.initialLocalDeckIDs {
            guard let e = state.entities[id] else { continue }
            if e.zone == .deck, (state.effectiveCardID(for: e) ?? "").isEmpty { unknownDeck += 1 }
        }

        // 已知的对手牌库内容（莱恩国王等被效果放进对手牌库的已知牌）
        var knownOppDeckStacks: [String: (cardID: String, cost: Int, count: Int)] = [:]
        for e in state.entities.values where e.zone == .deck {
            guard ownerEntityID(of: e, state: state) == oppID, isPlayableCard(e) else { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            let cost = e.tagInt("COST") ?? cardDB.card(id: cid)?.cost ?? 0
            let key = "\(cid)|\(cost)"
            if let cur = knownOppDeckStacks[key] {
                knownOppDeckStacks[key] = (cid, cost, cur.count + 1)
            } else {
                knownOppDeckStacks[key] = (cid, cost, 1)
            }
        }
        let opponentKnownDeck = buildStacks(knownOppDeckStacks, db: cardDB, generated: false)

        // 对战开始时效果
        var startEffects: [StartOfGameEffectInfo] = []
        for (idx, ev) in state.startOfGameEvents.enumerated() {
            var cardID = ev.cardID
            if (cardID ?? "").isEmpty, let triggerID = ev.triggerEntityID, let trigger = state.entities[triggerID] {
                cardID = state.effectiveCardID(for: trigger)
            }
            let info = cardID.flatMap { cardDB.card(id: $0) }
            let targetLocal = ev.targetPlayerID != nil && ev.targetPlayerID == localEntity.playerID
            let targetOpp = ev.targetPlayerID != nil && ev.targetPlayerID == opponentEntity.playerID
            let hasDeckTarget = !ev.targetDeckEntityIDs.isEmpty
            startEffects.append(StartOfGameEffectInfo(
                id: "sog-\(ev.triggerEntityID ?? -1)-\(idx)",
                cardID: cardID,
                name: cardID.map { cardDB.displayName(for: $0) } ?? "未知卡牌",
                text: info?.plainText,
                ownerIsLocal: ev.ownerPlayerID == localEntity.playerID,
                targetIsLocalDeck: targetLocal && hasDeckTarget,
                targetIsOpponentDeck: targetOpp && hasDeckTarget,
                hiddenEntityIDs: ev.targetDeckEntityIDs,
                turn: ev.turn
            ))
        }
        startEffects.sort { lhs, rhs in
            if lhs.turn != rhs.turn { return lhs.turn < rhs.turn }
            return lhs.name < rhs.name
        }

        // 全局效果：场上 AURA + 已打出且文本为「本局对战」的牌
        struct GlobalAgg {
            let cardID: String
            let name: String
            let text: String?
            let ownerIsLocal: Bool
            let kind: GlobalEffectInfo.Kind
            var count: Int
            let turn: Int
            var sourceCardID: String?
            var sourceName: String?
        }
        var globalByKey: [String: GlobalAgg] = [:]
        func mergeGlobal(
            cardID: String, ownerIsLocal: Bool, kind: GlobalEffectInfo.Kind, turn: Int,
            sourceCardID: String? = nil, sourceName: String? = nil
        ) {
            let key = "\(kind.rawValue)|\(cardID)|\(ownerIsLocal)"
            if var cur = globalByKey[key] {
                cur.count += 1
                if cur.sourceCardID == nil {
                    cur.sourceCardID = sourceCardID
                    cur.sourceName = sourceName
                }
                globalByKey[key] = cur
            } else {
                let info = cardDB.card(id: cardID)
                globalByKey[key] = GlobalAgg(
                    cardID: cardID,
                    name: cardDB.displayName(for: cardID),
                    text: info?.plainText,
                    ownerIsLocal: ownerIsLocal,
                    kind: kind,
                    count: 1,
                    turn: turn,
                    sourceCardID: sourceCardID,
                    sourceName: sourceName
                )
            }
        }
        for e in state.entities.values where e.zone == .secret {
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty,
                  e.secretZoneKind(cardID: cid, cardDB: cardDB) == .aura,
                  let owner = ownerEntityID(of: e, state: state), owner == localID || owner == oppID else { continue }
            mergeGlobal(cardID: cid, ownerIsLocal: owner == localID, kind: .aura, turn: e.secretTurn ?? 0)
        }
        // 场上与历史记录按实体去重，变形不应改写打出时的牌。
        let entered = Set(state.summonEvents.map(\.entityID))
        for e in state.entities.values where e.zone == .play {
            guard let cid = state.effectiveCardID(for: e), let info = cardDB.card(id: cid) else { continue }
            let owner = ownerEntityID(of: e, state: state)
            guard owner == localID || owner == oppID else { continue }
            let isAura = (info.mechanics ?? []).contains("AURA")
            // 「本牌/本随从」是牌自身的减费/成长，不是全局影响（例如恩佐斯的自我减费）。
            let isSelfOnlyText = info.plainText.contains("本牌") || info.plainText.contains("本随从")
            let hasPersistentText = hasWholeGameEffectText(info.plainText) && !isSelfOnlyText
            guard !e.tagBool("SILENCED"), isAura || hasPersistentText else { continue }
            if !isAura && entered.contains(e.id) { continue }
            var sourceCardID: String?
            var sourceName: String?
            if (info.type ?? "").uppercased() == "ENCHANTMENT",
               let creatorID = e.tagInt("CREATOR"),
               let creator = state.entities[creatorID],
               let creatorCID = state.effectiveCardID(for: creator),
               creatorCID != cid, cardDB.card(id: creatorCID) != nil {
                sourceCardID = creatorCID
                sourceName = cardDB.displayName(for: creatorCID)
            }
            mergeGlobal(
                cardID: cid, ownerIsLocal: owner == localID, kind: isAura ? .aura : .persistent,
                turn: state.currentTurn, sourceCardID: sourceCardID, sourceName: sourceName
            )
        }
        for ev in state.summonEvents {
            guard let e = state.entities[ev.entityID], let cid = ev.originalCardID ?? state.effectiveCardID(for: e), let info = cardDB.card(id: cid) else { continue }
            let isSelfOnlyText = info.plainText.contains("本牌") || info.plainText.contains("本随从")
            guard hasWholeGameEffectText(info.plainText), !isSelfOnlyText else { continue }
            guard ev.playerEntityID == localID || ev.playerEntityID == oppID else { continue }
            // 召唤出的战吼随从不等同于从手牌打出。
            if !ev.fromHand && info.plainText.contains("战吼") { continue }
            if (info.mechanics ?? []).contains("AURA") { continue }
            let ownerIsLocal = ev.playerEntityID == localID
            var sourceCardID: String?
            var sourceName: String?
            if (e.cardType ?? "").uppercased() == "SPELL", !ev.fromHand,
               let creatorID = e.tagInt("CREATOR"), let creator = state.entities[creatorID],
               let sourceCID = state.effectiveCardID(for: creator), !sourceCID.isEmpty, sourceCID != cid {
                sourceCardID = sourceCID
                sourceName = cardDB.displayName(for: sourceCID)
            }
            mergeGlobal(
                cardID: cid, ownerIsLocal: ownerIsLocal, kind: .persistent, turn: ev.turn,
                sourceCardID: sourceCardID, sourceName: sourceName
            )
        }
        let globalEffects = globalByKey.values.map { agg in
            GlobalEffectInfo(
                id: "\(agg.kind.rawValue)-\(agg.cardID)-\(agg.ownerIsLocal ? "local" : "opponent")",
                cardID: agg.cardID,
                name: agg.name,
                text: agg.text,
                ownerIsLocal: agg.ownerIsLocal,
                kind: agg.kind,
                count: agg.count,
                turn: agg.turn,
                sourceCardID: agg.sourceCardID,
                sourceName: agg.sourceName
            )
        }.sorted { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind == .aura && rhs.kind != .aura }
            if lhs.ownerIsLocal != rhs.ownerIsLocal { return lhs.ownerIsLocal }
            return lhs.name < rhs.name
        }

        // 跨玩家复制事件（拟态：对手抽牌，你获得复制）
        var copyAggs: [String: (creatorCardID: String?, creatorName: String?, cardID: String, cardName: String, sourceLocal: Bool, destLocal: Bool, count: Int, turn: Int)] = [:]
        for e in state.entities.values {
            guard let srcID = e.tagInt("COPIED_FROM_ENTITY_ID"), let src = state.entities[srcID] else { continue }
            guard let cid = state.effectiveCardID(for: e),
                  let destOwner = ownerEntityID(of: e, state: state),
                  let srcOwner = ownerEntityID(of: src, state: state) else { continue }
            guard destOwner == localID || destOwner == oppID,
                  srcOwner == localID || srcOwner == oppID else { continue }
            if destOwner == srcOwner { continue }
            var creatorCardID: String?
            if let creatorID = e.tagInt("CREATOR"), let creator = state.entities[creatorID] {
                creatorCardID = state.effectiveCardID(for: creator)
            }
            if creatorCardID == nil, let dbf = e.tagInt("CREATOR_DBID"), let info = cardDB.card(dbfId: dbf) {
                creatorCardID = info.id
            }
            let key = "\(creatorCardID ?? "?")|\(cid)|\(srcOwner == localID)|\(destOwner == localID)"
            if var cur = copyAggs[key] {
                cur.count += 1
                copyAggs[key] = cur
            } else {
                copyAggs[key] = (
                    creatorCardID,
                    creatorCardID.map { cardDB.displayName(for: $0) },
                    cid,
                    cardDB.displayName(for: cid),
                    srcOwner == localID,
                    destOwner == localID,
                    1,
                    state.currentTurn
                )
            }
        }
        let copyEvents = copyAggs.map { key, v in
            CopyEventInfo(
                id: "copy-\(key)",
                creatorCardID: v.creatorCardID,
                creatorName: v.creatorName,
                cardID: v.cardID,
                cardName: v.cardName,
                sourceOwnerIsLocal: v.sourceLocal,
                destinationOwnerIsLocal: v.destLocal,
                count: v.count,
                turn: v.turn
            )
        }.sorted { lhs, rhs in
            if lhs.creatorName != rhs.creatorName { return (lhs.creatorName ?? "") < (rhs.creatorName ?? "") }
            return lhs.cardName < rhs.cardName
        }

        let burnedCards = makeCardLossInfos(
            events: state.burnedRemovalEvents,
            localID: localID,
            localPlayerID: localEntity.playerID,
            state: state,
            cardDB: cardDB
        )
        let tornCards = makeCardLossInfos(
            events: state.cardRemovalEvents.filter { !state.burnedEntityIDs.contains($0.entityID) },
            localID: localID,
            localPlayerID: localEntity.playerID,
            state: state,
            cardDB: cardDB
        )
        let deckInsertionEvents = makeDeckInsertionEvents(
            state: state, localID: localID, oppID: oppID, cardDB: cardDB
        )

        let localSnap = makePlayerSnapshot(entity: localEntity, isLocal: true, hero: localHero, state: state, cardDB: cardDB, handCount: handItems.count, turn: turn)
        let slots = state.entities.values.compactMap { e -> HandSlot? in
            guard e.zone == .hand, ownerEntityID(of: e, state: state) == oppID, isPlayableCard(e) else { return nil }
            return HandSlot(id: e.id, position: e.zonePosition, entered: e.enteredHandTurn,
                            knownName: oppKnownHand.first(where: { $0.id == e.id })?.name)
        }.sorted { ($0.position, $0.id) < ($1.position, $1.id) }
        let oppSnap = makePlayerSnapshot(entity: opponentEntity, isLocal: false, hero: opponentHero, state: state, cardDB: cardDB, handCount: slots.count, turn: turn)

        let result = resolveResult(local: localEntity, opponent: opponentEntity, phase: phase)
        let choiceRecords = makeChoiceRecords(state: state, localID: localID, cardDB: cardDB)

        // 对手卡组原型推测（只在内置/覆盖原型表里有数据时生效；证据不足时自动为 nil）
        let deckGuess: OpponentDeckGuess? = {
            guard phase != .ended else { return nil }
            return OpponentDeckDetector.detect(
                playedCardIDs: played.map(\.cardID),
                knownHandCardIDs: oppKnownHand.filter { !$0.isCoin }.map(\.cardID),
                knownDeckCardIDs: opponentKnownDeck.map(\.cardID),
                heroClass: oppSnap.heroClass,
                mode: mode,
                cardDB: cardDB
            )
        }()

        // 紧凑计数器条 + 峰值
        let localCounters = makeCounters(playerEntity: localEntity, hero: localHero, state: state, ownerID: localID, cardDB: cardDB)
        let opponentCounters = makeCounters(playerEntity: opponentEntity, hero: opponentHero, state: state, ownerID: oppID, cardDB: cardDB)
        let localPeaks = PlayerPeaks(
            peakMana: max(state.peakManaByPlayer[localID] ?? 0, localSnap.maxMana),
            peakHealth: max(state.peakHealthByPlayer[localID] ?? 0, localSnap.maxHealth)
        )
        let opponentPeaks = PlayerPeaks(
            peakMana: max(state.peakManaByPlayer[oppID] ?? 0, oppSnap.maxMana),
            peakHealth: max(state.peakHealthByPlayer[oppID] ?? 0, oppSnap.maxHealth)
        )

        return GameSnapshot(
            phase: phase,
            turn: turn,
            result: result,
            local: localSnap,
            opponent: oppSnap,
            remainingDeck: remainingDeck,
            generatedInDeck: generatedInDeck,
            localDeckBottom: localDeckBottom,
            opponentDeckBottom: opponentDeckBottom,
            drawnCards: drawnCards,
            initialDeckCount: state.initialLocalDeckIDs.count,
            unknownDeckCount: unknownDeck,
            hand: handItems,
            opponentKnownHand: oppKnownHand,
            opponentSlots: slots,
            actionClock: state.actionClock,
            opponentPlayed: played,
            opponentSecrets: secrets,
            opponentAuras: auras.sorted { ($0.turn, $0.id) < ($1.turn, $1.id) },
            opponentQuests: quests.sorted { $0.id < $1.id },
            localBoard: localBoard,
            opponentBoard: oppBoard,
            mode: mode,
            gameCreatedToken: state.gameCreatedToken ?? "",
            turnStartedAtSeconds: state.turnStartedAtSeconds,
            turnStartedAt: state.turnStartedAt,
            gameStartedAt: state.gameStartedAt,
            gameEndedAt: state.gameEndedAt,
            lastEventAt: state.lastEventAt,
            gameTypeRaw: state.gameTypeRaw,
            formatTypeRaw: state.formatTypeRaw,
            buildNumberRaw: state.buildNumberRaw,
            localInitialDeckRevealed: state.revealedInitialDeckCards(),
            opponentKnownDeck: opponentKnownDeck,
            startOfGameEffects: startEffects,
            globalEffects: globalEffects,
            copyEvents: copyEvents,
            burnedCards: burnedCards,
            tornCards: tornCards,
            choiceRecords: choiceRecords,
            playEvents: state.playEvents,
            opponentDeckGuess: deckGuess,
            localCounters: localCounters,
            opponentCounters: opponentCounters,
            localPeaks: localPeaks,
            opponentPeaks: opponentPeaks,
            secretCandidates: secretCandidates,
            deckInsertionEvents: deckInsertionEvents
        )
    }

    // MARK: - Helpers

    /// 非初始牌库实体进入牌库的记录。只读日志里的实体/来源牌，
    /// 未知牌名用计数表示，不猜卡牌。
    private static func makeDeckInsertionEvents(
        state: GameLogState, localID: Int, oppID: Int, cardDB: CardDB
    ) -> [DeckInsertionEventInfo] {
        let startOfGameEntityIDs = Set(state.startOfGameEvents.flatMap(\.targetDeckEntityIDs))
        struct Aggregate {
            let ownerIsLocal: Bool
            let creatorCardID: String?
            var count = 0
            var inDeckCount = 0
            var unknownCount = 0
            var unknownInDeckCount = 0
            var knownCardIDs = Set<String>()
            var turn = Int.max
        }
        var aggregates: [String: Aggregate] = [:]

        for entity in state.entities.values {
            guard entity.zone == .deck || entity.hasEverBeenInDeck else { continue }
            guard let owner = ownerEntityID(of: entity, state: state),
                  owner == localID || owner == oppID else { continue }
            let initialIDs: Set<Int>
            if let ids = state.setupDeckIDsByPlayer[owner], !ids.isEmpty {
                initialIDs = Set(ids)
            } else if owner == localID {
                initialIDs = Set(state.initialLocalDeckIDs)
            } else {
                continue
            }
            guard !initialIDs.isEmpty, !initialIDs.contains(entity.id),
                  !startOfGameEntityIDs.contains(entity.id),
                  isPlayableCard(entity) else { continue }

            let creatorID = entity.tagInt("DISPLAYED_CREATOR") ?? entity.tagInt("CREATOR")
            let creator = creatorID.flatMap { state.entities[$0] }
            let creatorCardID = creator.flatMap { state.effectiveCardID(for: $0) }
            let ownerIsLocal = owner == localID
            let key = "deck-insertion-\(ownerIsLocal ? "local" : "opp")-\(creatorCardID ?? "unknown")"
            var aggregate = aggregates[key] ?? Aggregate(
                ownerIsLocal: ownerIsLocal,
                creatorCardID: creatorCardID
            )
            aggregate.count += 1
            let inDeck = entity.zone == .deck
            if inDeck { aggregate.inDeckCount += 1 }
            if let cid = state.effectiveCardID(for: entity), !cid.isEmpty {
                aggregate.knownCardIDs.insert(cid)
            } else {
                aggregate.unknownCount += 1
                if inDeck { aggregate.unknownInDeckCount += 1 }
            }
            aggregate.turn = min(aggregate.turn, entity.firstDeckEntryTurn ?? state.currentTurn)
            aggregates[key] = aggregate
        }

        return aggregates.map { key, value in
            DeckInsertionEventInfo(
                id: key,
                creatorCardID: value.creatorCardID,
                creatorName: value.creatorCardID.map { cardDB.displayName(for: $0) },
                ownerIsLocal: value.ownerIsLocal,
                count: value.count,
                inDeckCount: value.inDeckCount,
                unknownCount: value.unknownCount,
                unknownInDeckCount: value.unknownInDeckCount,
                knownCardIDs: value.knownCardIDs.sorted(),
                turn: value.turn == Int.max ? state.currentTurn : value.turn
            )
        }.sorted { lhs, rhs in
            if lhs.turn != rhs.turn { return lhs.turn < rhs.turn }
            if lhs.ownerIsLocal != rhs.ownerIsLocal { return lhs.ownerIsLocal }
            return (lhs.creatorName ?? "") < (rhs.creatorName ?? "")
        }
    }

    private static func makeCardLossInfos(
        events: [CardRemovalEvent],
        localID: Int,
        localPlayerID: Int?,
        state: GameLogState,
        cardDB: CardDB
    ) -> [CardLossInfo] {
        var result: [CardLossInfo] = []
        var seenBurned = Set<Int>()
        for ev in events.sorted(by: { $0.sequence < $1.sequence }) {
            if ev.kind == .burned, !seenBurned.insert(ev.entityID).inserted { continue }
            let entity = state.entities[ev.entityID]
            let rawCardID = entity.flatMap { state.effectiveCardID(for: $0) } ?? ""
            let cardID = rawCardID.isEmpty ? nil : rawCardID
            let ownerEntityID = ev.ownerPlayerID.flatMap { state.playerEntity(forControllerRaw: $0).map(\.id) }
            let ownerIsLocal = ownerEntityID == localID
                || (ownerEntityID == nil && ev.ownerPlayerID != nil && ev.ownerPlayerID == localPlayerID)
            var sourceCardID: String?
            if let sourceID = ev.sourceEntityID,
               let source = state.entities[sourceID] {
                let raw = state.effectiveCardID(for: source) ?? ""
                if !raw.isEmpty { sourceCardID = raw }
            }
            result.append(CardLossInfo(
                id: "\(ev.kind.rawValue)-\(ev.sequence)",
                cardID: cardID,
                cardName: cardID.map { cardDB.displayName(for: $0) } ?? "未知卡牌",
                ownerIsLocal: ownerIsLocal,
                fromDeck: ev.fromZone == .deck,
                sourceCardID: sourceCardID,
                sourceName: sourceCardID.map { cardDB.displayName(for: $0) },
                turn: ev.turn
            ))
        }
        return result
    }

    private static func resolvePhase(state: GameLogState, gameEntity: Entity, local: Entity) -> GamePhase {
        if gameEntity.tag("STATE")?.uppercased() == "COMPLETE" { return .ended }
        if let step = gameEntity.tag("STEP"), step.uppercased().contains("MULLIGAN") { return .mulligan }
        // 真实日志中起手阶段玩家会带有 MULLIGAN_STATE=INPUT / DEALING / WAITING，换牌结束后变为 DONE
        let mulliganStates = state.playerEntitiesInOrder().compactMap { $0.tag("MULLIGAN_STATE")?.uppercased() }
        if mulliganStates.contains(where: { $0 == "INPUT" || $0 == "DEALING" || $0 == "WAITING" }) {
            return .mulligan
        }
        if gameEntity.tag("STEP") == nil && mulliganStates.isEmpty {
            let anyCurrent = state.playerEntitiesInOrder().contains(where: { $0.tagInt("CURRENT_PLAYER") == 1 })
            if !anyCurrent && state.playEvents.isEmpty && (gameEntity.tagInt("TURN") ?? 0) == 0 {
                return .mulligan
            }
        }
        return .playing
    }

    private static func resolveResult(local: Entity, opponent: Entity, phase: GamePhase) -> MatchResult {
        let lp = local.tag("PLAYSTATE")?.uppercased() ?? ""
        let op = opponent.tag("PLAYSTATE")?.uppercased() ?? ""
        if lp == "WON" { return .win }
        if lp == "LOST" || lp == "CONCEDED" { return .loss }
        if lp == "TIED" { return .tie }
        if op == "WON" { return .loss }
        if op == "TIED" { return .tie }
        return .unknown
    }

    /// F3/A10：用当前实体状态补齐隐藏选项和选择结果，并把 GENERAL + 发现来源识别为发现。
    private static func makeChoiceRecords(state: GameLogState, localID: Int, cardDB: CardDB) -> [ChoiceRecord] {
        state.choiceRecords.map { raw in
            var choice = raw
            if (choice.sourceCardID ?? "").isEmpty,
               let sourceID = choice.sourceEntityID,
               let source = state.entities[sourceID],
               let cardID = state.effectiveCardID(for: source), !cardID.isEmpty {
                choice.sourceCardID = cardID
            }
            if choice.playerEntityID == nil,
               let sourceID = choice.sourceEntityID,
               let source = state.entities[sourceID],
               let ctrl = source.controllerRaw,
               let player = state.playerEntity(forControllerRaw: ctrl) {
                choice.playerEntityID = player.id
            }
            if choice.playerEntityID == nil,
               let first = choice.options.first,
               let option = state.entities[first.entityID],
               let ctrl = option.controllerRaw,
               let player = state.playerEntity(forControllerRaw: ctrl) {
                choice.playerEntityID = player.id
            }
            choice.playerIsLocal = choice.playerEntityID.map { $0 == localID }

            for i in choice.options.indices {
                let entityID = choice.options[i].entityID
                if let entity = state.entities[entityID],
                   let cardID = state.effectiveCardID(for: entity), !cardID.isEmpty {
                    choice.options[i].cardID = cardID
                    choice.options[i].name = cardDB.displayName(for: cardID)
                } else if let cardID = choice.options[i].cardID, !cardID.isEmpty {
                    choice.options[i].name = cardDB.displayName(for: cardID)
                }
            }
            let resolvedChosen = choice.chosenEntityIDs.compactMap { entityID -> String? in
                guard let entity = state.entities[entityID],
                      let cardID = state.effectiveCardID(for: entity), !cardID.isEmpty else { return nil }
                return cardID
            }
            if !resolvedChosen.isEmpty {
                choice.chosenCardIDs = resolvedChosen
            }
            choice.kind = classifyChoice(choice, cardDB: cardDB)
            if choice.gameID.isEmpty {
                choice.gameID = state.gameCreatedToken ?? ""
            }
            return choice
        }
        .sorted { $0.choiceID < $1.choiceID }
    }

    private static func classifyChoice(_ choice: ChoiceRecord, cardDB: CardDB) -> ChoiceKind {
        let raw = (choice.rawType ?? "").uppercased()
        if raw.contains("MULLIGAN") { return .mulligan }
        if raw.contains("CHOOSE_ONE") || raw.contains("CHOOSEONE") { return .chooseOne }
        if raw == "GENERAL" || raw == "UNKNOWN" || raw.isEmpty {
            if let sourceCardID = choice.sourceCardID,
               let info = cardDB.card(id: sourceCardID) {
                let text = info.plainText.lowercased()
                if text.contains("发现") || text.contains("discover") {
                    return .discover
                }
            }
            if raw == "GENERAL" { return .general }
        }
        return choice.kind
    }

    private static func heroEntity(for player: Entity, state: GameLogState) -> Entity? {
        if let hid = player.tagInt("HERO_ENTITY"), let e = state.entities[hid] { return e }
        let pid = player.id
        return state.entities.values.first { e in
            e.cardType == "HERO" && ownerEntityID(of: e, state: state) == pid
        }
    }

    private static func ownerEntityID(of e: Entity, state: GameLogState) -> Int? {
        guard let ctrl = e.controllerRaw else { return nil }
        return state.playerEntity(forControllerRaw: ctrl)?.id
    }

    /// 来源牌文本是否确实把牌放到牌库底。日志的 ZONE_POSITION 对牌库恒为 0，
    /// 只能结合触发来源 / CREATOR 链和效果文本判断，避免把牌库顶移动或普通洗牌算进来。
    private static func hasBottomDeckSource(_ e: Entity, state: GameLogState, cardDB: CardDB) -> Bool {
        for cid in e.deckBottomSourceCardIDs {
            if let info = cardDB.card(id: cid), CardEffectSemantics.isBottomDeckPlacement(info.plainText) {
                return true
            }
        }
        for sid in e.deckBottomSourceEntityIDs {
            guard let source = state.entities[sid],
                  let cid = state.effectiveCardID(for: source),
                  let info = cardDB.card(id: cid) else { continue }
            if CardEffectSemantics.isBottomDeckPlacement(info.plainText) { return true }
        }
        for dbf in e.deckBottomSourceDBIDs {
            if let info = cardDB.card(dbfId: dbf), CardEffectSemantics.isBottomDeckPlacement(info.plainText) {
                return true
            }
        }
        return false
    }

    /// 「整场对战」类持续效果：本局对战 / 整局对战 / 整场对战。常见的「在本局对战的剩余时间内」也包含在其中。
    private static func hasWholeGameEffectText(_ text: String) -> Bool {
        CardEffectSemantics.hasWholeGameEffect(text)
    }

    /// 是否是可计入手牌/牌库的卡牌（未知的隐藏牌也计入）。
    private static func isPlayableCard(_ e: Entity) -> Bool {
        guard let type = e.cardType?.uppercased() else { return true }
        return !nonCardTypes.contains(type)
    }

    private static func makeHandItems(ownerID: Int, state: GameLogState, cardDB: CardDB) -> [HandCardItem] {
        var items: [HandCardItem] = []
        for e in state.entities.values {
            guard e.zone == .hand, ownerEntityID(of: e, state: state) == ownerID, isPlayableCard(e) else { continue }
            guard let cid = state.effectiveCardID(for: e), !cid.isEmpty else { continue }
            let info = cardDB.card(id: cid)
            let cost = e.tagInt("COST") ?? info?.cost ?? 0
            // 手牌里的随从：当前 ATK / HEALTH 标签相对卡牌基础值的正增益（日志里被 buff 后会直接写在这两个标签上）
            let buffAttack: Int = {
                guard let cur = e.tagInt("ATK"), let base = info?.attack else { return 0 }
                return max(0, cur - base)
            }()
            let buffHealth: Int = {
                guard let cur = e.tagInt("HEALTH"), let base = info?.health else { return 0 }
                return max(0, cur - base)
            }()
            let forged = e.tagBool("FORGED") || e.tagBool("FORGE")
            items.append(HandCardItem(
                id: e.id,
                cardID: cid,
                name: cardDB.displayName(for: cid),
                cost: cost,
                rarity: info?.rarity,
                text: info?.text,
                isCoin: cid == "GAME_005" || cid.hasSuffix("GAME_005"),
                drawnTurn: e.drawnAtTurn,
                buffAttack: buffAttack,
                buffHealth: buffHealth,
                isForged: forged
            ))
        }
        return items.sorted { lhs, rhs in
            if lhs.isCoin != rhs.isCoin { return !lhs.isCoin }
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            return (lhs.name, lhs.id) < (rhs.name, rhs.id)
        }
    }

    /// 对手有尚未揭晓的奥秘时，生成候选列表；没有未揭晓的奥秘时返回空。
    private static func makeSecretCandidates(
        state: GameLogState,
        oppID: Int,
        heroClass: HeroClass,
        mode: PlayMode,
        played: [PlayedCardInfo],
        cardDB: CardDB
    ) -> [SecretCandidate] {
        guard heroClass != .neutral else { return [] }
        var unknownActive = false
        var excluded = Set<String>()   // 本局已经触发过 / 已确认在场上的奥秘
        for e in state.entities.values where e.everSecret && ownerEntityID(of: e, state: state) == oppID {
            let cid = state.effectiveCardID(for: e) ?? ""
            guard e.secretZoneKind(cardID: cid, cardDB: cardDB) == .secret else { continue }
            if e.zone == .secret {
                if cid.isEmpty {
                    unknownActive = true
                } else {
                    excluded.insert(cid)
                }
            } else if !cid.isEmpty {
                excluded.insert(cid)
            }
        }
        guard unknownActive else { return [] }
        let playedTexts = played.compactMap { cardDB.card(id: $0.cardID)?.plainText }
        return SecretHelper.candidates(
            heroClass: heroClass,
            standardOnly: mode == .standard,
            arenaOnly: mode == .arena,
            wildOnly: mode == .wild,
            playedTexts: playedTexts,
            excludedCardIDs: excluded,
            cardDB: cardDB
        )
    }

    /// 紧凑计数器条：疲劳 / 尸体 / 法强 / 墓地 / 挖宝 / 场攻 / 法术派系 / 任务进度。
    private static func makeCounters(playerEntity: Entity, hero: Entity?, state: GameLogState, ownerID: Int, cardDB: CardDB) -> [CounterInfo] {
        var out: [CounterInfo] = []
        let fatigue = playerEntity.tagInt("FATIGUE") ?? 0
        if fatigue > 0 {
            out.append(CounterInfo(id: "fatigue", text: "下抽疲劳 +\(fatigue + 1)"))
        }
        if let corpses = playerEntity.tagInt("CORPSES"), corpses > 0 {
            out.append(CounterInfo(id: "corpses", text: "尸体 \(corpses)"))
        }
        let spellPower = max(hero?.tagInt("SPELLPOWER") ?? 0, playerEntity.tagInt("SPELLPOWER") ?? 0)
        if spellPower != 0 {
            out.append(CounterInfo(id: "spellpower", text: spellPower > 0 ? "法强 +\(spellPower)" : "法强 \(spellPower)"))
        }
        let excavate = max(hero?.tagInt("EXCAVATE") ?? 0, playerEntity.tagInt("EXCAVATE") ?? 0)
        if excavate > 0 {
            out.append(CounterInfo(id: "excavate", text: "挖宝 \(excavate)"))
        }
        let grave = state.entities.values.filter {
            $0.zone == .graveyard && ownerEntityID(of: $0, state: state) == ownerID && isPlayableCard($0)
        }.count
        if grave > 0 {
            out.append(CounterInfo(id: "graveyard", text: "墓地 \(grave)"))
        }
        let boardAttack = state.entities.values.reduce(0) { sum, e in
            guard e.zone == .play,
                  let type = e.cardType, type == "MINION" || type == "LOCATION",
                  ownerEntityID(of: e, state: state) == ownerID else { return sum }
            let cid = state.effectiveCardID(for: e) ?? ""
            return sum + (e.tagInt("ATK") ?? cardDB.card(id: cid)?.attack ?? 0)
        }
        if boardAttack > 0 {
            out.append(CounterInfo(id: "boardAttack", text: "场攻 \(boardAttack)"))
        }
        var schoolCounts: [String: Int] = [:]
        for ev in state.playEvents where ev.playerEntityID == ownerID {
            guard let e = state.entities[ev.entityID],
                  (e.cardType ?? "").uppercased() == "SPELL",
                  let cid = state.effectiveCardID(for: e),
                  let school = cardDB.card(id: cid)?.spellSchool?.uppercased(),
                  !school.isEmpty else { continue }
            schoolCounts[school, default: 0] += 1
        }
        for (school, count) in schoolCounts.sorted(by: { $0.key < $1.key }) {
            out.append(CounterInfo(id: "school-\(school)", text: "\(spellSchoolName(school)) \(count)"))
        }
        for e in state.entities.values where e.zone == .play || e.zone == .secret {
            guard ownerEntityID(of: e, state: state) == ownerID,
                  let total = e.tagInt("QUEST_PROGRESS_TOTAL"), total > 0,
                  e.secretZoneKind(cardID: state.effectiveCardID(for: e) ?? "", cardDB: cardDB) == .quest else { continue }
            out.append(CounterInfo(id: "quest-\(e.id)", text: "任务 \(e.tagInt("QUEST_PROGRESS") ?? 0)/\(total)"))
        }
        return out
    }

    private static func spellSchoolName(_ code: String) -> String {
        switch code.uppercased() {
        case "FIRE": return "火焰"
        case "FROST": return "冰霜"
        case "ARCANE": return "奥术"
        case "NATURE": return "自然"
        case "SHADOW": return "暗影"
        case "HOLY": return "神圣"
        case "FEL": return "邪能"
        case "PHYSICAL": return "物理"
        default: return code
        }
    }

    private static func makePlayerSnapshot(entity: Entity, isLocal: Bool, hero: Entity?, state: GameLogState, cardDB: CardDB, handCount: Int, turn: Int) -> PlayerSnapshot {
        let heroInfo = hero?.cardID.flatMap { cardDB.card(id: $0) }
        let maxHealth = hero?.tagInt("HEALTH") ?? heroInfo?.health ?? 30
        let damage = hero?.tagInt("DAMAGE") ?? 0
        let armor = hero?.tagInt("ARMOR") ?? entity.tagInt("ARMOR") ?? 0
        let heroAttack = hero?.tagInt("ATK") ?? 0
        let heroClass = cardDB.heroClass(forCardID: hero?.cardID) ?? .neutral

        // 真实日志里 MAXRESOURCES 恒为 10（上限），RESOURCES 才是“本回合拥有的水晶数”；
        // 过载锁住的水晶仍计入本回合水晶总数，但不可用。
        let resources = entity.tagInt("RESOURCES") ?? 0
        let used = entity.tagInt("RESOURCES_USED") ?? 0
        let temp = entity.tagInt("TEMP_RESOURCES") ?? 0
        let overloaded = entity.tagInt("OVERLOAD_LOCKED") ?? entity.tagInt("OVERLOAD_OWED") ?? 0
        let crystals = min(10, resources + overloaded)
        var available = max(0, resources - used) + max(0, temp)
        available = min(10, max(0, available))
        let maxMana = max(crystals, available)

        let deckCount = state.entities.values.filter { e in
            e.zone == .deck && ownerEntityID(of: e, state: state) == entity.id && isPlayableCard(e)
        }.count

        let name = state.playerNames[entity.id] ?? (isLocal ? "你" : "对手")

        // 记录本局曾达到的最大法力 / 生命峰值（只增不减）
        state.peakManaByPlayer[entity.id] = max(state.peakManaByPlayer[entity.id] ?? 0, maxMana)
        state.peakHealthByPlayer[entity.id] = max(state.peakHealthByPlayer[entity.id] ?? 0, maxHealth)

        return PlayerSnapshot(
            id: entity.id,
            isLocal: isLocal,
            name: name,
            accountHi: entity.accountHi,
            accountLo: entity.accountLo,
            heroCardID: hero?.cardID,
            heroClass: heroClass,
            health: max(0, maxHealth - damage),
            maxHealth: maxHealth,
            armor: max(0, armor),
            heroAttack: max(0, heroAttack),
            mana: available,
            maxMana: maxMana,
            overloaded: max(0, overloaded),
            handCount: handCount,
            deckCount: deckCount,
            fatigue: entity.tagInt("FATIGUE") ?? 0,
            isCurrent: entity.tagInt("CURRENT_PLAYER") == 1,
            isFirst: entity.tagInt("FIRST_PLAYER") == 1,
            playState: entity.tag("PLAYSTATE") ?? "PLAYING"
        )
    }

    private static func buildStacks(_ raw: [String: (cardID: String, cost: Int, count: Int)], db: CardDB, generated: Bool) -> [CardStack] {
        raw.map { key, v in
            let info = db.card(id: v.cardID)
            return CardStack(id: key, cardID: v.cardID, name: db.displayName(for: v.cardID), cost: v.cost, count: v.count, rarity: info?.rarity, text: info?.text, isGenerated: generated)
        }.sorted { lhs, rhs in
            if lhs.cost != rhs.cost { return lhs.cost < rhs.cost }
            return lhs.name < rhs.name
        }
    }

    private static func statusText(for zone: Zone) -> String {
        switch zone {
        case .hand: return "手牌中"
        case .play: return "已打出"
        case .graveyard: return "已阵亡"
        case .removed: return "已移出"
        case .setAside: return "被移出"
        case .secret: return "奥秘"
        default: return "其他"
        }
    }

    private static func statusOrder(_ status: String) -> Int {
        switch status {
        case "手牌中": return 0
        case "已打出": return 1
        case "已阵亡": return 2
        case "奥秘": return 3
        default: return 4
        }
    }
}
