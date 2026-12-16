import Foundation

enum TrackerZone: Equatable {
    case deck
    case hand
    case board
    case other
}

/// 鼠标当前悬停的来源牌：来自游戏手牌/场面，或来自记牌器里的某一行。
struct TrackerLinkSource: Equatable {
    let cardID: String
    let name: String?
    let side: TrackerSide
    let zone: TrackerZone

    /// 只有手牌/场面上的来源牌才视为“生效中”的费用光环；牌库/其他区域不触发单向影响。
    var isActiveEffectSource: Bool { zone == .hand || zone == .board }
}
