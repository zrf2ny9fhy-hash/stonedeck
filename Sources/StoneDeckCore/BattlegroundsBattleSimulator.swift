import Foundation

// MARK: - 酒馆战棋战斗胜率预测（基础机制 · 实验）

/// 一组固定种子的战斗模拟结果。胜/平/负以「我方」视角计。
public struct BGBattleForecast: Equatable, Sendable {
    public let samples: Int
    public let wins: Int
    public let ties: Int
    public let losses: Int
    public let rulesVersion: String
    public let seed: UInt64

    public init(samples: Int, wins: Int, ties: Int, losses: Int, rulesVersion: String, seed: UInt64) {
        self.samples = samples
        self.wins = wins
        self.ties = ties
        self.losses = losses
        self.rulesVersion = rulesVersion
        self.seed = seed
    }

    public var winRate: Double { samples > 0 ? Double(wins) / Double(samples) : 0 }
    public var tieRate: Double { samples > 0 ? Double(ties) / Double(samples) : 0 }
    public var lossRate: Double { samples > 0 ? Double(losses) / Double(samples) : 0 }
}

public enum BGBattleForecastResult: Equatable, Sendable {
    case ok(BGBattleForecast)
    /// 遇到未建模的机制或没有可模拟的随从：显示具体原因，**不给概率**。
    case unavailable(String)

    public var forecast: BGBattleForecast? {
        if case let .ok(value) = self { return value }
        return nil
    }

    public var reason: String? {
        if case let .unavailable(reason) = self { return reason }
        return nil
    }
}

/// 只模拟日志里能确认、且规则简单可验证的基础机制：
/// 先后手、随机攻击者、嘲讽、圣盾、风怒（每回合两次攻击）、复生、死亡清理、英雄胜负。
///
/// 任一随从带未建模的机制 / 文本 → 整个预测返回 `.unavailable(reason)`，
/// 不会把未知效果当作没有效果（doc §6.2）。
public enum BattlegroundsBattleSimulator {
    public static let rulesVersion = "bg-sim-v1"
    public static func supportedMechanics() -> Set<String> {
        ["TAUNT", "DIVINE_SHIELD", "WINDFURY", "REBORN"]
    }

    public static let mechanicNames: [String: String] = [
        "TAUNT": "嘲讽", "DIVINE_SHIELD": "圣盾", "WINDFURY": "风怒", "REBORN": "复生",
        "DEATHRATTLE": "亡语", "BATTLECRY": "战吼", "TRIGGER_VISUAL": "触发效果",
        "END_OF_TURN_TRIGGER": "回合结束效果", "BACON_RALLY": "进击", "AVENGE": "复仇",
        "START_OF_COMBAT": "战斗开始效果", "AURA": "光环", "MAGNETIC": "磁力",
        "VENOMOUS": "烈毒", "STEALTH": "潜行", "CHOOSE_ONE": "抉择",
        "POISONOUS": "剧毒", "DIVINE_SHIELD_DAMAGE": "圣盾伤害"
    ]

    public static func mechanicName(_ raw: String) -> String {
        mechanicNames[raw] ?? raw
    }

    /// 支持的关键词文字（卡面文本里只有这些词才允许模拟）。
    private static let allowedTextWords = ["嘲讽", "圣盾", "风怒", "复生"]
    /// 文本里出现这些词就视为有未建模的战斗效果（保守拒绝）。
    private static let combatWords = ["攻击", "伤害", "死亡", "消灭", "召唤", "战斗", "相邻", "受到",
                                      "生命值", "攻击力", "剧毒", "烈毒", "潜行", "免疫", "变形", "复制"]

    /// 检查双方阵容是否落在本版可验证的规则子集里。返回 nil 表示可以模拟。
    public static func unsupportedReason(local: [BGUnit], opponent: [BGUnit],
                                         cardDB: CardDB = .shared) -> String? {
        if local.isEmpty && opponent.isEmpty { return "双方都没有随从" }
        var reasons: [String] = []
        var seen = Set<String>()
        for unit in local + opponent where !seen.contains(unit.cardID) {
            seen.insert(unit.cardID)
            guard let card = cardDB.card(id: unit.cardID) else {
                reasons.append("卡库没有 \(unit.cardID)")
                continue
            }
            let allowed = supportedMechanics()
            let unknown = (card.mechanics ?? []).filter { !allowed.contains($0) }
            if !unknown.isEmpty {
                reasons.append("\(card.name)：有未支持机制（\(unknown.map(mechanicName).joined(separator: "、"))）")
                continue
            }
            // 没有机制标签、但文本还有别的战斗效果：同样视为未建模。
            // 先去掉已支持的关键词文字，再看余下文字里有没有战斗相关词。
            // 非战斗文本（出售、铸币、酒馆、手牌等）不会影响这场的胜负，允许模拟。
            var rest = CardText.stripMarkup(card.text ?? "")
            for word in allowedTextWords { rest = rest.replacingOccurrences(of: word, with: "") }
            if Self.combatWords.contains(where: { rest.contains($0) }) {
                reasons.append("\(card.name)：有未建模的卡牌文本（\(String(rest.prefix(18)))…）")
            }
        }
        if reasons.isEmpty { return nil }
        return reasons.prefix(3).joined(separator: "；") + (reasons.count > 3 ? "；等 \(reasons.count) 项" : "")
    }

    /// Monte Carlo：固定 seeds 下可复现；`samples` 默认 2000 次。
    public static func forecast(local: [BGUnit], opponent: [BGUnit],
                                samples: Int = 2000, seed: UInt64 = 0x9E3779B97F4A7C15) -> BGBattleForecastResult {
        if let reason = unsupportedReason(local: local, opponent: opponent) {
            return .unavailable(reason)
        }
        let n = max(1, min(samples, 20000))
        var rng = SplitMix64(state: seed)
        var wins = 0, ties = 0, losses = 0
        for _ in 0..<n {
            switch simulate(local: local, opponent: opponent, rng: &rng) {
            case 1: wins += 1
            case 0: ties += 1
            default: losses += 1
            }
        }
        return .ok(BGBattleForecast(samples: n, wins: wins, ties: ties, losses: losses,
                                   rulesVersion: rulesVersion, seed: seed))
    }

    // MARK: - 基础机制模拟

    private struct SimUnit {
        var attack: Int
        var health: Int
        var taunt: Bool
        var divineShield: Bool
        var windfury: Bool
        var reborn: Bool
        var isRebornCopy = false
        var attacksLeft = 1
    }

    /// 返回 1 = 我方胜，0 = 平，-1 = 我方负。
    private static func simulate(local: [BGUnit], opponent: [BGUnit], rng: inout SplitMix64) -> Int {
        var boards = [local.map(makeUnit), opponent.map(makeUnit)]
        // 首攻方随机；之后每回合轮换。
        var attackerSide = rng.next() & 1 == 0 ? 0 : 1

        for _ in 0..<3000 {
            if boards[0].isEmpty && boards[1].isEmpty { return 0 }
            if boards[0].isEmpty { return -1 }
            if boards[1].isEmpty { return 1 }

            // 该方回合开始：重置本回合可攻击次数（风怒 2 次）。
            for i in boards[attackerSide].indices {
                boards[attackerSide][i].attacksLeft = boards[attackerSide][i].windfury ? 2 : 1
            }
            let defenderSide = 1 - attackerSide

            while boards[attackerSide].contains(where: { $0.attacksLeft > 0 }) {
                if boards[defenderSide].isEmpty { break }
                let eligible = boards[attackerSide].indices.filter { boards[attackerSide][$0].attacksLeft > 0 }
                let attackerIndex = eligible[rng.int(below: eligible.count)]

                let tauntIndices = boards[defenderSide].indices.filter { boards[defenderSide][$0].taunt }
                let targetPool = tauntIndices.isEmpty ? Array(boards[defenderSide].indices) : tauntIndices
                let defenderIndex = targetPool[rng.int(below: targetPool.count)]

                let attackDamage = boards[attackerSide][attackerIndex].attack
                let counterDamage = boards[defenderSide][defenderIndex].attack
                var attacker = boards[attackerSide][attackerIndex]
                var defender = boards[defenderSide][defenderIndex]
                applyDamage(&defender, attackDamage)
                applyDamage(&attacker, counterDamage)
                attacker.attacksLeft -= 1
                boards[attackerSide][attackerIndex] = attacker
                boards[defenderSide][defenderIndex] = defender
                var first = boards[0]
                var second = boards[1]
                retireDead(&first, &second)
                boards[0] = first
                boards[1] = second
                if boards[0].isEmpty || boards[1].isEmpty { break }
            }

            attackerSide = defenderSide
        }
        // 长时间未分胜负（例如双方全是 0 攻）按平局处理。
        if boards[0].isEmpty && boards[1].isEmpty { return 0 }
        if boards[0].isEmpty { return -1 }
        if boards[1].isEmpty { return 1 }
        return 0
    }

    private static func makeUnit(_ unit: BGUnit) -> SimUnit {
        SimUnit(attack: max(0, unit.attack), health: max(1, unit.health),
                taunt: unit.taunt, divineShield: unit.divineShield, windfury: unit.windfury,
                reborn: unit.reborn)
    }

    private static func applyDamage(_ unit: inout SimUnit, _ amount: Int) {
        guard amount > 0 else { return }
        if unit.divineShield { unit.divineShield = false; return }
        unit.health -= amount
    }

    private static func retireDead(_ local: inout [SimUnit], _ opponent: inout [SimUnit]) {
        for side in 0..<2 {
            var alive: [SimUnit] = []
            var reborn: [SimUnit] = []
            let units: [SimUnit]
            if side == 0 { units = local } else { units = opponent }
            for unit in units {
                if unit.health > 0 { alive.append(unit); continue }
                if unit.reborn && !unit.isRebornCopy {
                    var copy = unit
                    copy.health = 1
                    copy.divineShield = false
                    copy.windfury = false
                    copy.reborn = false
                    copy.isRebornCopy = true
                    copy.attacksLeft = 1
                    reborn.append(copy)
                }
            }
            alive.append(contentsOf: reborn)
            if side == 0 { local = alive } else { opponent = alive }
        }
    }
}

/// SplitMix64：小、快、可复现的伪随机数（测试用）。
struct SplitMix64 {
    var state: UInt64

    init(state: UInt64) { self.state = state }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func int(below bound: Int) -> Int {
        bound <= 0 ? 0 : Int(next() % UInt64(bound))
    }
}
