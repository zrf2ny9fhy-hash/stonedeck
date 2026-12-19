import Foundation
import StoneDeckCore

/// 同一快照的展示副本。费用柱、概率、分区张数都从过滤前的完整数据产生。
struct CombatProjection {
    let side: TrackerSide
    let focus: TrackerFocus
    let mulligan: Bool
    let mana: Int?
    let draws: Int
    let forecast: DrawForecast?
    let query: String

    func annotate(_ sections: [TrackerSectionData]) -> [TrackerSectionData] {
        guard draws > 0, let forecast, forecast.blocker == nil else { return sections }
        return sections.map { section in
            guard section.id == "deck" || section.id == "deck-generated" else { return section }
            let rows = section.rows.map { row in
                guard let id = row.cardID, let chance = forecast.chance(cardID: id, draws: draws) else { return row }
                var copy = row
                let value = chance == 1 ? "100%" : String(format: "%.1f%%", 100 * chance)
                copy.trailing = value
                copy.trailingTint = Palette.green
                copy.tooltip = (row.tooltip ?? row.name) + "\n按当前牌表估算，未来 \(draws) 抽至少抽到一张同 ID 卡牌的概率为 \(value)"
                return copy
            }
            return TrackerSectionData(id: section.id, title: section.title, count: section.count, rows: rows)
        }
    }

    func visibleSections(_ input: [TrackerSectionData]) -> [TrackerSectionData] {
        let visible = input.filter { focus.includes($0.id) && (!$0.rows.isEmpty || $0.count > 0) }
        guard side == .opponent else {
            if focus == .all && mulligan {
                return visible.filter { $0.id == "hand" } + visible.filter { $0.id != "hand" }
            }
            return visible
        }
        // 优先显示能操作的奥秘和公开信息，将纯未知牌库放在最后。
        let order = ["opp-secret-candidates", "opp-quests", "opp-auras", "opp-hand", "opp-board", "opp-other", "opp-deck", "opp-deck-bottom"]
        return visible.sorted { (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count) }
    }

    func manaCounts(_ sections: [TrackerSectionData]) -> [Int:Int] {
        guard focus == .deck else { return [:] }
        var counts: [Int:Int] = [:]
        for section in sections where section.id != "dynamic-link" && section.id != "deck-candidates" {
            for row in section.rows where row.kind == .card && row.cardID != nil {
                counts[TrackerFocus.manaBucket(row.cost), default: 0] += row.count
            }
        }
        return counts
    }

    func filtered(_ sections: [TrackerSectionData]) -> [TrackerSectionData] {
        let cost = focus == .deck ? mana : nil
        guard cost != nil || !query.isEmpty else { return sections }
        return sections.compactMap { section in
            guard section.id != "dynamic-link" else { return query.isEmpty ? section : nil }
            let rows = section.rows.filter {
                $0.kind == .card && $0.cardID != nil &&
                    TrackerFocus.matches(name: $0.name, cost: $0.cost, query: query, mana: cost)
            }
            guard !rows.isEmpty else { return nil }
            return TrackerSectionData(id: section.id, title: section.title,
                                      count: rows.reduce(0) { $0 + $1.count }, rows: rows)
        }
    }
}
