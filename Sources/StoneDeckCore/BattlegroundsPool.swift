import Foundation

public struct BattlegroundsFilter: Equatable, Sendable {
    public var tiers: Set<Int> = []
    public var tribe = ""
    public var mechanic = ""
    public var spells = false
    public var duos = false
    public var query = ""
    public var pinnedOnly = false

    public init() {}

    public func apply(to cards: [CardInfo], pinned: Set<String>) -> [CardInfo] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return cards.filter { card in
            guard (spells ? card.isBattlegroundsPoolSpell : card.isBattlegroundsPoolMinion) == true,
                  duos || card.isBattlegroundsDuosExclusive != true,
                  tiers.isEmpty || tiers.contains(card.techLevel ?? 0),
                  !pinnedOnly || pinned.contains(card.id) else { return false }
            if !spells {
                let races = card.races ?? card.race.map { [$0] } ?? []
                guard tribe.isEmpty || races.contains(tribe) || races.contains("ALL"),
                      mechanic.isEmpty || card.mechanics?.contains(mechanic) == true else { return false }
            }
            return needle.isEmpty || card.name.localizedCaseInsensitiveContains(needle)
                || card.plainText.localizedCaseInsensitiveContains(needle)
        }
    }
}
