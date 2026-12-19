import Foundation

/// 只在牌库构成完整、可按随机顺序建模时提供估计。费用和显示筛选不参与计算。
public struct DrawForecast: Equatable, Sendable {
    public enum Blocker: String, Sendable {
        case empty = "牌库已空"
        case bottom = "有已知底牌，暂不估算"
        case incomplete = "牌库未补全，暂不估算"
        case mismatch = "牌库数量待同步"
    }
    public let total: Int
    public let blocker: Blocker?
    private let counts: [String: Int]

    public init(snapshot: GameSnapshot) {
        var cards = [String: Int]()
        for stack in snapshot.remainingDeck + snapshot.generatedInDeck {
            cards[stack.cardID, default: 0] += stack.count
        }
        self.init(total: snapshot.local.deckCount, counts: cards,
                  unknown: snapshot.unknownDeckCount + snapshot.localUnknownInsertedInDeckCount,
                  hasBottom: !snapshot.localDeckBottom.isEmpty)
    }

    init(total: Int, counts: [String: Int], unknown: Int, hasBottom: Bool) {
        self.total = total
        self.counts = counts
        if total == 0 { blocker = .empty }
        else if hasBottom { blocker = .bottom }
        else if unknown > 0 { blocker = .incomplete }
        else if counts.values.contains(where: { $0 < 1 }) || counts.values.reduce(0, +) != total {
            blocker = .mismatch
        } else { blocker = nil }
    }

    public func chance(cardID: String, draws: Int) -> Double? {
        guard blocker == nil, (1...3).contains(draws), let copies = counts[cardID] else { return nil }
        var miss = 1.0
        for i in 0..<min(draws, total) {
            if total - i <= copies { return 1 }
            miss *= Double(total - i - copies) / Double(total - i)
        }
        return 1 - miss
    }
}
