import Foundation

public enum ChoiceKind: String, Codable, Hashable, Sendable {
    case mulligan
    case discover
    case chooseOne
    case general
    case unknown
}

public struct ChoiceOption: Codable, Hashable, Sendable {
    public var entityID: Int
    public var cardID: String?
    public var name: String?

    public init(entityID: Int, cardID: String? = nil, name: String? = nil) {
        self.entityID = entityID
        self.cardID = cardID
        self.name = name
    }
}

/// F3：换牌、发现与其他选择的本地记录。
public struct ChoiceRecord: Codable, Hashable, Sendable {
    public var gameID: String
    public var choiceID: Int
    public var playerEntityID: Int?
    public var playerIsLocal: Bool?
    public var rawType: String?
    public var kind: ChoiceKind
    public var sourceEntityID: Int?
    public var sourceCardID: String?
    public var options: [ChoiceOption]
    public var chosenEntityIDs: [Int]
    public var chosenCardIDs: [String]
    public var turn: Int
    public var startedAt: Date?
    public var resolvedAt: Date?

    public init(
        gameID: String = "", choiceID: Int, playerEntityID: Int? = nil,
        playerIsLocal: Bool? = nil, rawType: String? = nil, kind: ChoiceKind = .unknown,
        sourceEntityID: Int? = nil, sourceCardID: String? = nil,
        options: [ChoiceOption] = [], chosenEntityIDs: [Int] = [],
        chosenCardIDs: [String] = [], turn: Int = 0,
        startedAt: Date? = nil, resolvedAt: Date? = nil
    ) {
        self.gameID = gameID
        self.choiceID = choiceID
        self.playerEntityID = playerEntityID
        self.playerIsLocal = playerIsLocal
        self.rawType = rawType
        self.kind = kind
        self.sourceEntityID = sourceEntityID
        self.sourceCardID = sourceCardID
        self.options = options
        self.chosenEntityIDs = chosenEntityIDs
        self.chosenCardIDs = chosenCardIDs
        self.turn = turn
        self.startedAt = startedAt
        self.resolvedAt = resolvedAt
    }

    public var isResolved: Bool {
        resolvedAt != nil || !chosenEntityIDs.isEmpty
    }
}
