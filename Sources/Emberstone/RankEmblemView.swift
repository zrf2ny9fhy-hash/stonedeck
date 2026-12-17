import SwiftUI
import AppKit
import EmberstoneCore

/// 炉石段位徽记：展示对应联赛/级数的炉石原版徽章。
/// 青铜/白银/黄金/铂金/钻石各 10 阶，传说共用金色徽记；数字已烘在图里。
/// 实时星数改由独立控件绘制：客户端与记牌器均不展示资源图里烘死的三颗星。
/// 资源缺失时才退回简化的六边形盾牌，避免界面出现空白。
struct RankEmblemView: View {
    let position: RankPosition
    var size: CGFloat = 22
    var showsStars: Bool = true

    var body: some View {
        Group {
            if let image = RankEmblemImageCache.image(for: position, showsStars: showsStars) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                fallbackEmblem
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text(position.title))
        .help(position.title)
    }

    private var fallbackEmblem: some View {
        ZStack {
            RankEmblemShape()
                .fill(
                    LinearGradient(
                        colors: fallbackColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RankEmblemShape()
                .fill(Color.black.opacity(0.14))
                .padding(size * 0.13)
            Text(position.league == .legend ? "\(position.legendRank ?? 0)" : "\(position.tier ?? 10)")
                .font(.system(size: size * (position.league == .legend ? 0.36 : 0.48), weight: .black, design: .serif))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.32)
        }
    }

    private var fallbackColors: [Color] {
        switch position.league {
        case .bronze: return [Color(hex: 0xE7B282), Color(hex: 0x8F542D), Color(hex: 0x5D321B)]
        case .silver: return [Color(hex: 0xF1F6FC), Color(hex: 0x9CAABC), Color(hex: 0x5D6876)]
        case .gold: return [Color(hex: 0xFFE9A6), Color(hex: 0xD49A32), Color(hex: 0x805219)]
        case .platinum: return [Color(hex: 0xE6F7FA), Color(hex: 0xA9BCC4), Color(hex: 0x60757E)]
        case .diamond: return [Color(hex: 0xA9E8FF), Color(hex: 0x4CA8DB), Color(hex: 0x22577B)]
        case .legend: return [Color(hex: 0xFFD27A), Color(hex: 0xF05C1B), Color(hex: 0x8C2F0D)]
        }
    }
}

private enum RankEmblemImageCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(for position: RankPosition, showsStars: Bool = true) -> NSImage? {
        let name = showsStars
            ? RankEmblemArtwork.resourceName(for: position)
            : RankEmblemArtwork.starlessResourceName(for: position)
        let key = "\(name)|\(showsStars)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = showsStars
                ? RankEmblemArtwork.url(for: position)
                : RankEmblemArtwork.starlessURL(for: position),
              let image = NSImage(contentsOf: url), image.isValid else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// 资源缺失时使用的六边形轮廓。
private struct RankEmblemShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.00))
        path.addLine(to: CGPoint(x: w * 0.94, y: h * 0.23))
        path.addLine(to: CGPoint(x: w * 0.83, y: h * 0.70))
        path.addLine(to: CGPoint(x: w * 0.50, y: h * 1.00))
        path.addLine(to: CGPoint(x: w * 0.17, y: h * 0.70))
        path.addLine(to: CGPoint(x: w * 0.06, y: h * 0.23))
        path.closeSubpath()
        return path
    }
}
