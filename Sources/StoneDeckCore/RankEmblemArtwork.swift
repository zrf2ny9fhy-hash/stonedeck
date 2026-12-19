import Foundation

/// 炉石段位徽记资源（青铜/白银/黄金/铂金/钻石的 10→1 阶，以及传说）。
///
/// 51 张图片来自用户提供的 BoostRoyal 网站段位图（boostroyal.cn/hearthstone-boosting
/// 引用的 `boostroyal.com/images/divisions/hearthstone/*.png`），由本项目的代码用
/// 96×96 透明 PNG 打包；只用于本地界面展示，不修改游戏资源。
public enum RankEmblemArtwork {
    public static func resourceName(for position: RankPosition) -> String {
        if position.league == .legend {
            return "rank_emblems/rank_legend"
        }
        let tier = position.tier ?? 10
        return "rank_emblems/rank_\(position.league.rawValue)_\(tier)"
    }

    public static func url(for position: RankPosition) -> URL? {
        let name = resourceName(for: position)
        if position.league != .legend {
            let tier = position.tier ?? 10
            guard (1...10).contains(tier) else { return nil }
        }
        return BundledResource.url(forResource: name, withExtension: "png")
    }

    /// 客户端/记牌器共用的无星版徽记；星数改由界面按实时识别结果绘制。
    /// 传说徽记本身没有星星，沿用原图。
    public static func starlessResourceName(for position: RankPosition) -> String {
        if position.league == .legend { return resourceName(for: position) }
        let tier = position.tier ?? 10
        return "rank_emblems_starless/rank_\(position.league.rawValue)_\(tier)"
    }

    public static func starlessURL(for position: RankPosition) -> URL? {
        if position.league == .legend { return url(for: position) }
        let tier = position.tier ?? 10
        guard (1...10).contains(tier) else { return nil }
        return BundledResource.url(forResource: starlessResourceName(for: position), withExtension: "png")
    }

    /// 竞技场胜场翅膀徽记（中心数字由 SwiftUI 叠加，不在图片里写死）。
    public static var arenaWinsWingsURL: URL? {
        BundledResource.url(forResource: "arena_wins_wings", withExtension: "png")
    }
}
