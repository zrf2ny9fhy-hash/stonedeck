import Foundation

/// 炉石职业徽记资源。
///
/// 图标取自 Hearthstone Wiki 的 Class 页面（Death_Knight_icon.png 等官方职业徽记），
/// 统一重采样为 128×128 透明 PNG；仅用于本地界面展示，不修改游戏资源。
public enum ClassIconArtwork {
    public static func resourceName(for heroClass: HeroClass) -> String {
        "class_\(heroClass.rawValue.lowercased())"
    }

    public static func url(for heroClass: HeroClass) -> URL? {
        BundledResource.url(forResource: resourceName(for: heroClass), withExtension: "png")
    }
}
