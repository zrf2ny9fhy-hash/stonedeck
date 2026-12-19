import Foundation
import CoreGraphics

// MARK: - 酒馆战棋会话模型（BG-2 · 048 排行榜悬停）

/// 一次交手时看到的随从。攻血是当时的值，不跟随战斗中的临时增益回写。
public struct BGUnit: Equatable, Sendable, Codable, Identifiable {
    public let entityID: Int
    public let cardID: String
    public let attack: Int
    public let health: Int
    public let tier: Int
    public let golden: Bool
    public let taunt: Bool
    public let divineShield: Bool
    public let reborn: Bool
    public let windfury: Bool

    public var id: Int { entityID }

    public init(entityID: Int, cardID: String, attack: Int, health: Int, tier: Int = 0,
                golden: Bool = false, taunt: Bool = false, divineShield: Bool = false,
                reborn: Bool = false, windfury: Bool = false) {
        self.entityID = entityID
        self.cardID = cardID
        self.attack = attack
        self.health = health
        self.tier = tier
        self.golden = golden
        self.taunt = taunt
        self.divineShield = divineShield
        self.reborn = reborn
        self.windfury = windfury
    }
}

/// 某个玩家在某一轮开战时被看到的阵容。`round` 是显示轮次（1 起算）。
public struct BGBoardSnapshot: Equatable, Sendable, Codable {
    public let playerID: Int
    public let round: Int
    public let units: [BGUnit]

    public init(playerID: Int, round: Int, units: [BGUnit]) {
        self.playerID = playerID
        self.round = round
        self.units = units
    }
}

/// 一轮交手的完整记录：开战前冻结的双方阵容 + 对手身份。
/// 同一局按显示轮次保存；双打同一轮多段战斗目前仍共用轮次键（双打尚未验收）。
public struct BGRoundRecord: Equatable, Sendable, Codable, Identifiable {
    public let round: Int
    public let opponentSeat: Int
    public let opponentHeroCardID: String
    public let localUnits: [BGUnit]
    public let opponentUnits: [BGUnit]

    public var id: Int { round }

    public init(round: Int, opponentSeat: Int, opponentHeroCardID: String,
                localUnits: [BGUnit], opponentUnits: [BGUnit]) {
        self.round = round
        self.opponentSeat = opponentSeat
        self.opponentHeroCardID = opponentHeroCardID
        self.localUnits = localUnits
        self.opponentUnits = opponentUnits
    }
}

public struct BGLobbyPlayer: Equatable, Sendable, Identifiable {
    /// 局内 PLAYER_ID（英雄实体上的 1…8），不是排行榜名次。
    public let playerID: Int
    public let heroCardID: String
    public var place: Int
    public var health: Int
    public var armor: Int
    public var tavernTier: Int
    public var isLocal: Bool
    /// 上一次交手（或对手翻牌）时冻结的战前阵容；从未见过为 nil。
    public var lastBoard: BGBoardSnapshot?
    /// 首次记录到升本行为的显示轮次；未知为 nil。
    public var latestUpgradeRound: Int?

    public var id: Int { playerID }

    public init(playerID: Int, heroCardID: String, place: Int, health: Int, armor: Int,
                tavernTier: Int, isLocal: Bool, lastBoard: BGBoardSnapshot? = nil,
                latestUpgradeRound: Int? = nil) {
        self.playerID = playerID
        self.heroCardID = heroCardID
        self.place = place
        self.health = health
        self.armor = armor
        self.tavernTier = tavernTier
        self.isLocal = isLocal
        self.lastBoard = lastBoard
        self.latestUpgradeRound = latestUpgradeRound
    }
}

/// 一局酒馆战棋从日志里能确认的事实。只包含可观察字段，不猜未见面板。
public struct BGSessionState: Equatable, Sendable {
    public var token: String
    public var round: Int
    public var inCombat: Bool
    public var ended: Bool
    public var localPlayerID: Int?
    /// 最近一次 `NEXT_OPPONENT_PLAYER_ID`。战斗中即本场对手。
    public var nextOpponentID: Int?
    /// 上一场交手的对手，按轮次先后。
    public var lastOpponentID: Int?
    public var players: [BGLobbyPlayer]
    public var localBoard: BGBoardSnapshot?
    public var combatCount: Int
    /// 按轮次顺序的每场交手记录（开战时冻结）。
    public var rounds: [BGRoundRecord]

    public init(token: String, round: Int, inCombat: Bool, ended: Bool, localPlayerID: Int?,
                nextOpponentID: Int?, lastOpponentID: Int?, players: [BGLobbyPlayer],
                localBoard: BGBoardSnapshot?, combatCount: Int, rounds: [BGRoundRecord] = []) {
        self.token = token
        self.round = round
        self.inCombat = inCombat
        self.ended = ended
        self.localPlayerID = localPlayerID
        self.nextOpponentID = nextOpponentID
        self.lastOpponentID = lastOpponentID
        self.players = players
        self.localBoard = localBoard
        self.combatCount = combatCount
        self.rounds = rounds
    }

    /// 选将未结束时候选英雄的 PLACE 全是 1，不能当成大厅：必须正好 8 个不同名次。
    public var lobbyReady: Bool {
        players.count == 8 && Set(players.map(\.place)).count == 8
    }

    public func player(atPlace place: Int) -> BGLobbyPlayer? {
        players.first { $0.place == place }
    }

    public func player(seat: Int) -> BGLobbyPlayer? {
        players.first { $0.playerID == seat }
    }

    /// 悬停条里的「N 轮前」。当前轮次内刚见过时返回 0。
    public func turnsAgo(_ board: BGBoardSnapshot) -> Int {
        max(0, round - board.round)
    }
}

/// 排行榜左侧竖排 8 行的命中检测。比例取自 Firestone 局内覆盖层对齐值
/// （left 0.03h、top 0.15h、height 0.74h、width 0.08h），向外放宽成可点范围。
/// `frame` 是炉石窗口的 CGWindow 坐标（左上原点），`point` 是 CGEvent 坐标。
public enum BattlegroundsLeaderboardHitTest {
    public static let topFraction: CGFloat = 0.13
    public static let bottomFraction: CGFloat = 0.92
    /// 排行榜竖栏占窗口宽度：现代 16:9 窗口约 9%，旧版/窄窗口窗口内缩后约 12–18%。
    public static let widthFraction: CGFloat = 0.20

    public static func place(point: CGPoint, frame: CGRect) -> Int? {
        guard frame.width > 0, frame.height > 0 else { return nil }
        let left = frame.minX
        let right = frame.minX + frame.width * widthFraction
        let top = frame.minY + frame.height * topFraction
        let bottom = frame.minY + frame.height * bottomFraction
        guard point.x >= left, point.x <= right, point.y >= top, point.y <= bottom else { return nil }
        let row = Int((point.y - top) / ((bottom - top) / 8))
        return min(8, max(1, row + 1))
    }

    /// 某一行（1…8）的中心 Y（CGWindow 坐标）。用于界面/测试。
    public static func rowCenterY(place: Int, frame: CGRect) -> CGFloat {
        let top = frame.minY + frame.height * topFraction
        let bottom = frame.minY + frame.height * bottomFraction
        let clamped = min(8, max(1, place))
        return top + (CGFloat(clamped) - 0.5) * (bottom - top) / 8
    }
}

// MARK: - 日志追踪

/// 只读 GameState.DebugPrintPower 的轻量战棋日志追踪器。
///
/// 与构筑/竞技场解析器分流后由 AppModel 调用。它只保留战棋需要的标签，
/// 并把「一次交手开战时」的阵容冻结成 `BGBoardSnapshot`。
public final class BattlegroundsLogTracker {
    private struct Record {
        var cardID = ""
        var controller = 0
        var zone = ""
        var zonePos = 0
        var tags: [String: String] = [:]
        var seq = 0
    }

    private var entities: [Int: Record] = [:]
    private var gameEntityID: Int?
    private var gameTags: [String: String] = [:]
    private var context: Int?
    private var namesToID: [String: Int] = [:]

    private var sessionActive = false
    private var token = ""
    private var localPlayerID: Int?
    private var opponentController: Int?
    private var nextOpponentSeat: Int?
    private var inCombat = false
    private var capturedThisCombat = false
    private var createdDuringCombat: Set<Int> = []
    private var seqCounter = 0

    private var lastBoards: [Int: BGBoardSnapshot] = [:]
    private var localBoard: BGBoardSnapshot?
    private var lastOpponentSeat: Int?
    private var combatCount = 0
    private var roundRecords: [BGRoundRecord] = []
    private var tierBySeat: [Int: Int] = [:]
    private var upgradeRoundBySeat: [Int: Int] = [:]
    private var cachedState: BGSessionState?

    public init() {}

    public var state: BGSessionState? { cachedState }

    public func reset() {
        entities.removeAll()
        gameTags.removeAll()
        gameEntityID = nil
        context = nil
        namesToID.removeAll()
        sessionActive = false
        token = ""
        localPlayerID = nil
        opponentController = nil
        nextOpponentSeat = nil
        inCombat = false
        capturedThisCombat = false
        createdDuringCombat.removeAll()
        seqCounter = 0
        lastBoards.removeAll()
        localBoard = nil
        lastOpponentSeat = nil
        combatCount = 0
        roundRecords.removeAll()
        tierBySeat.removeAll()
        upgradeRoundBySeat.removeAll()
        cachedState = nil
    }

    @discardableResult
    public func feed(_ lines: [String]) -> BGSessionState? {
        for line in lines { consume(line) }
        rebuild()
        return cachedState
    }

    // MARK: - 解析

    private func consume(_ line: String) {
        guard let marker = line.range(of: "GameState.DebugPrintPower() - ") else { return }
        let prefix = line[..<marker.lowerBound]
        let payload = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty else { return }
        let timestamp = prefix.split(separator: " ").first(where: { $0.contains(":") }).map(String.init) ?? ""

        if payload.hasPrefix("tag=") {
            if let id = context, let (name, value) = tagPair(payload) {
                applyTag(id, name, value)
            }
            return
        }
        context = nil

        if payload == "CREATE_GAME" {
            startNewGame(token: timestamp)
            return
        }
        if payload.hasPrefix("GameEntity ") {
            if let id = integerToken(payload, after: "EntityID=") {
                gameEntityID = id
            }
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
            handleReveal(payload)
            return
        }
        if payload.hasPrefix("HIDE_ENTITY") {
            handleHide(payload)
            return
        }
        if payload.hasPrefix("TAG_CHANGE") {
            handleTagChange(payload)
            return
        }
        if payload.hasPrefix("BLOCK_START BlockType=ATTACK") {
            captureCombatBoardsIfNeeded()
            return
        }
    }

    private func startNewGame(token: String) {
        reset()
        sessionActive = true
        self.token = token
    }

    private func handlePlayerLine(_ payload: String) {
        guard let entityID = integerToken(payload, after: "EntityID="),
              let playerID = integerToken(payload, after: "PlayerID=") else { return }
        _ = entityID
        // GameAccountId=[hi=... lo=...]：本地玩家带非零账号，其余 Player 实体是 0。
        if let range = payload.range(of: "GameAccountId=[") {
            let rest = payload[range.upperBound...]
            let hi = integerToken(String(rest), after: "hi=") ?? 0
            let lo = integerToken(String(rest), after: "lo=") ?? 0
            if hi != 0 || lo != 0 {
                localPlayerID = playerID
            } else if opponentController == nil && playerID != localPlayerID {
                opponentController = playerID
            }
        }
    }

    private func handleFullEntity(_ payload: String) {
        if let id = integerToken(payload, after: "Creating ID=") {
            let isNew = entities[id] == nil
            ensure(id)
            if isNew && inCombat { createdDuringCombat.insert(id) }
            context = id
            if let card = tokenValue(payload, after: "CardID="), !card.isEmpty {
                entities[id]?.cardID = card
            }
            return
        }
        // FULL_ENTITY - Updating [entityName=... id=... ...] CardID=...
        if let id = integerToken(payload, after: " id=") {
            ensure(id)
            context = id
            if let card = tokenValue(payload, after: "CardID="), !card.isEmpty {
                entities[id]?.cardID = card
            }
            rememberName(payload, id: id)
        }
    }

    private func handleReveal(_ payload: String) {
        if let id = integerToken(payload, after: " id=") {
            ensure(id)
            if let card = tokenValue(payload, after: "CardID="), !card.isEmpty {
                entities[id]?.cardID = card
            }
            rememberName(payload, id: id)
            return
        }
        if let id = integerToken(payload, after: "Entity=") {
            ensure(id)
            if let card = tokenValue(payload, after: "CardID="), !card.isEmpty {
                entities[id]?.cardID = card
            }
        }
    }

    private func handleHide(_ payload: String) {
        guard let id = integerToken(payload, after: " id=") else { return }
        guard let p = tagPair(payload), p.0 == "ZONE" else { return }
        if entities[id]?.zone != p.1 { entities[id]?.zone = p.1; touch(id) }
    }

    private func handleTagChange(_ payload: String) {
        guard let tagRange = payload.range(of: " tag="),
              let valueRange = payload.range(of: " value="),
              let entityStart = payload.range(of: "Entity=") else { return }
        let tag = String(payload[tagRange.upperBound..<valueRange.lowerBound])
        let value = String(payload[valueRange.upperBound...]).trimmingCharacters(in: .whitespaces)
        let ref = String(payload[entityStart.upperBound..<tagRange.lowerBound])

        if tag == "NEXT_OPPONENT_PLAYER_ID" {
            if let v = Int(value), (1...8).contains(v) { nextOpponentSeat = v }
        }
        if tag == "BACON_IN_COMBAT_PHASE" && ref == "GameEntity" {
            let now = value == "1"
            if now && !inCombat {
                inCombat = true
                capturedThisCombat = false
                createdDuringCombat.removeAll()
            } else if !now {
                inCombat = false
            }
            gameTags[tag] = value
            return
        }
        if ref == "GameEntity" {
            gameTags[tag] = value
            return
        }

        guard let id = resolve(ref) else { return }
        applyTag(id, tag, value)
    }

    private func resolve(_ ref: String) -> Int? {
        if ref.hasPrefix("[") {
            return integerToken(ref, after: " id=")
        }
        if let n = Int(ref) { ensure(n); return n }
        return namesToID[ref]
    }

    private func applyTag(_ id: Int, _ name: String, _ value: String) {
        ensure(id)
        entities[id]?.tags[name] = value
        switch name {
        case "CONTROLLER": entities[id]?.controller = Int(value) ?? 0
        case "ZONE": entities[id]?.zone = value
        case "ZONE_POSITION": entities[id]?.zonePos = Int(value) ?? 0
        default: break
        }
        touch(id)
    }

    private func ensure(_ id: Int) {
        if entities[id] == nil { entities[id] = Record() }
    }

    private func touch(_ id: Int) {
        seqCounter += 1
        entities[id]?.seq = seqCounter
    }

    private func rememberName(_ payload: String, id: Int) {
        guard let a = payload.range(of: "entityName="),
              let b = payload.range(of: " id=", range: a.upperBound..<payload.endIndex) else { return }
        let name = String(payload[a.upperBound..<b.lowerBound])
        if !name.isEmpty && !name.hasPrefix("UNKNOWN") { namesToID[name] = id }
    }

    // MARK: - 开战面板冻结

    private func captureCombatBoardsIfNeeded() {
        guard inCombat, !capturedThisCombat else { return }
        capturedThisCombat = true
        combatCount += 1
        let round = currentRound
        let localController = localPlayerID

        let localUnits: [BGUnit] = entities.compactMap { id, rec in
            guard rec.tags["CARDTYPE"] == "MINION",
                  rec.zone == "PLAY", rec.zonePos > 0,
                  localController == nil || rec.controller == localController,
                  !rec.cardID.hasPrefix("TB_BaconShop") else { return nil }
            return unit(id, rec)
        }.sorted { $0.id < $1.id }

        let opponentUnits: [BGUnit] = entities.compactMap { id, rec in
            guard createdDuringCombat.contains(id),
                  rec.tags["CARDTYPE"] == "MINION",
                  rec.zone == "PLAY", rec.zonePos > 0,
                  localController == nil || rec.controller != localController else { return nil }
            return unit(id, rec)
        }.sorted { $0.id < $1.id }

        let seat = nextOpponentSeat
        if let seat, let localController {
            lastBoards[seat] = BGBoardSnapshot(playerID: seat, round: round, units: opponentUnits)
            localBoard = BGBoardSnapshot(playerID: localController, round: round, units: localUnits)
            lastOpponentSeat = seat
            let record = BGRoundRecord(round: round, opponentSeat: seat,
                                       opponentHeroCardID: heroCardID(forSeat: seat),
                                       localUnits: localUnits, opponentUnits: opponentUnits)
            if let i = roundRecords.firstIndex(where: { $0.round == round }) {
                roundRecords[i] = record
            } else {
                roundRecords.append(record)
            }
        } else if let localController {
            localBoard = BGBoardSnapshot(playerID: localController, round: round, units: localUnits)
        }
    }

    private func heroCardID(forSeat seat: Int) -> String {
        var best: Record?
        for rec in entities.values {
            guard rec.tags["PLAYER_ID"] == String(seat),
                  rec.tags["PLAYER_LEADERBOARD_PLACE"] != nil else { continue }
            if best == nil || rec.seq > best!.seq { best = rec }
        }
        return best?.cardID ?? ""
    }

    private func unit(_ id: Int, _ rec: Record) -> BGUnit {
        let t = rec.tags
        let atk = Int(t["ATK"] ?? "") ?? 0
        let health = max(0, (Int(t["HEALTH"] ?? "") ?? 0) - (Int(t["DAMAGE"] ?? "") ?? 0))
        return BGUnit(entityID: id, cardID: rec.cardID, attack: atk, health: health,
                      tier: Int(t["TECH_LEVEL"] ?? "") ?? 0,
                      golden: t["PREMIUM"] == "1",
                      taunt: t["TAUNT"] == "1",
                      divineShield: t["DIVINE_SHIELD"] == "1",
                      reborn: t["REBORN"] == "1",
                      windfury: t["WINDFURY"] == "1")
    }

    // MARK: - 状态汇总

    private var currentRound: Int {
        let turn = Int(gameTags["TURN"] ?? "") ?? 0
        return max(1, (turn + 1) / 2)
    }

    private func rebuild() {
        guard sessionActive else { cachedState = nil; return }
        let round = currentRound

        var bySeat: [Int: Record] = [:]
        for rec in entities.values {
            guard let seat = Int(rec.tags["PLAYER_ID"] ?? ""), (1...8).contains(seat),
                  let place = Int(rec.tags["PLAYER_LEADERBOARD_PLACE"] ?? ""), (1...8).contains(place) else { continue }
            if let old = bySeat[seat], old.seq >= rec.seq { continue }
            bySeat[seat] = rec
        }

        var players: [BGLobbyPlayer] = []
        for (seat, rec) in bySeat {
            let t = rec.tags
            let place = Int(t["PLAYER_LEADERBOARD_PLACE"] ?? "") ?? seat
            let hp = Int(t["HEALTH"] ?? "") ?? 0
            let damage = Int(t["DAMAGE"] ?? "") ?? 0
            let armor = Int(t["ARMOR"] ?? "") ?? 0
            let tier = Int(t["PLAYER_TECH_LEVEL"] ?? t["TECH_LEVEL"] ?? "") ?? 0
            if let old = tierBySeat[seat], tier > old { upgradeRoundBySeat[seat] = round }
            if tier > 0 { tierBySeat[seat] = tier }
            players.append(BGLobbyPlayer(playerID: seat, heroCardID: rec.cardID, place: place,
                                         health: max(0, hp - damage), armor: armor, tavernTier: tier,
                                         isLocal: seat == localPlayerID,
                                         lastBoard: lastBoards[seat],
                                         latestUpgradeRound: upgradeRoundBySeat[seat]))
        }
        players.sort { $0.place < $1.place }

        cachedState = BGSessionState(token: token, round: round, inCombat: inCombat,
                                     ended: gameTags["STATE"] == "COMPLETE",
                                     localPlayerID: localPlayerID, nextOpponentID: nextOpponentSeat,
                                     lastOpponentID: lastOpponentSeat, players: players,
                                     localBoard: localBoard, combatCount: combatCount,
                                     rounds: roundRecords)
    }

    // MARK: - 文本小工具

    private func integerToken(_ text: String, after marker: String) -> Int? {
        guard let r = text.range(of: marker) else { return nil }
        var digits = ""
        for ch in text[r.upperBound...] {
            if ch.isNumber { digits.append(ch) } else if digits.isEmpty && ch == "-" { continue } else { break }
        }
        return Int(digits)
    }

    private func tokenValue(_ text: String, after marker: String) -> String? {
        guard let r = text.range(of: marker) else { return nil }
        var out = ""
        for ch in text[r.upperBound...] {
            if ch == " " || ch == "]" || ch == "," { break }
            out.append(ch)
        }
        return out
    }

    private func tagPair(_ text: String) -> (String, String)? {
        guard let a = text.range(of: "tag="), let b = text.range(of: " value=", range: a.upperBound..<text.endIndex) else { return nil }
        return (String(text[a.upperBound..<b.lowerBound]), String(text[b.upperBound...]).trimmingCharacters(in: .whitespaces))
    }
}

/// 一局酒馆战棋的结算摘要，用于「时段回顾 · 最近对局」。
public struct BGBattleHistoryEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var heroCardID: String
    public var placement: Int?
    public var rounds: Int
    public var endedAt: Date
    public var startRating: Int?
    public var endRating: Int?

    public init(id: String, heroCardID: String, placement: Int?, rounds: Int, endedAt: Date,
                startRating: Int? = nil, endRating: Int? = nil) {
        self.id = id
        self.heroCardID = heroCardID
        self.placement = placement
        self.rounds = rounds
        self.endedAt = endedAt
        self.startRating = startRating
        self.endRating = endRating
    }
}
