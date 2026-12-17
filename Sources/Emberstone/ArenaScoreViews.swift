import SwiftUI
import AppKit
import EmberstoneCore

/// 炉石竞技场的金色翅膀胜场徽记。图片来自用户提供的竞技场结算画面；
/// 中央数字由 SwiftUI 覆盖绘制（不能写死截图里的 0）。
struct ArenaWinEmblemView: View {
    let wins: Int
    var width: CGFloat = 116

    private var height: CGFloat { width * 116.0 / 198.0 }

    var body: some View {
        ZStack {
            if let image = ArenaWingsImageCache.image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: width, height: height)
            } else {
                RoundedRectangle(cornerRadius: width * 0.16)
                    .fill(LinearGradient(colors: [Color(hex: 0xE5BD63), Color(hex: 0x8B5A1C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: width, height: height)
            }
            Text("\(wins)")
                .font(.system(size: width * (wins >= 10 ? 0.35 : 0.48), weight: .black, design: .serif))
                .foregroundStyle(Color(hex: 0x1A100C))
                .lineLimit(1)
                .minimumScaleFactor(0.40)
                .frame(width: width * 0.32, height: height * 0.70)
                .background(Ellipse().fill(Color(hex: 0xFFFBF1)))
                .overlay(Ellipse().stroke(Color(hex: 0x100A08), lineWidth: max(1.1, width * 0.032)))
                .offset(y: height * 0.045)
        }
        .frame(width: width, height: height)
        .accessibilityLabel(Text("竞技场 \(wins) 胜"))
    }
}

/// 三个负场方格，和炉石竞技场画面一致：未满 3 负时逐格点亮红叉。
struct ArenaLossPips: View {
    let losses: Int
    var boxSize: CGFloat = 18
    var spacing: CGFloat = 4

    private var clampedLosses: Int { min(max(losses, 0), 3) }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<3, id: \.self) { index in
                ZStack {
                    RoundedRectangle(cornerRadius: boxSize * 0.14, style: .continuous)
                        .fill(index < clampedLosses ? Color(hex: 0x54191E) : Color(hex: 0x160C0D))
                    RoundedRectangle(cornerRadius: boxSize * 0.14, style: .continuous)
                        .strokeBorder(index < clampedLosses ? Color(hex: 0xDF655B) : Color(hex: 0x7E6F69), lineWidth: max(0.8, boxSize * 0.09))
                    if index < clampedLosses {
                        Image(systemName: "xmark")
                            .font(.system(size: boxSize * 0.52, weight: .heavy))
                            .foregroundStyle(Color(hex: 0xFFA18C))
                    }
                }
                .frame(width: boxSize, height: boxSize)
            }
        }
        .accessibilityLabel(Text("竞技场 \(clampedLosses) 负"))
    }
}

/// 主控制台「竞技场战绩」顶部的胜场面板，按炉石竞技场画面排布：
/// 「当前游戏胜场」→ 金色翅膀大数字 → 「失败：」→ 三个负场方格。
struct ArenaScorePanel: View {
    let wins: Int
    let losses: Int
    let isCurrent: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(isCurrent ? "当前游戏胜场" : "最近一轮胜场")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(hex: 0xFFE9C1))
                .shadow(color: .black.opacity(0.75), radius: 1, y: 1)
            ArenaWinEmblemView(wins: wins, width: 118)
            Text("失败：")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: 0xFFE9C1))
                .shadow(color: .black.opacity(0.75), radius: 1, y: 1)
            ArenaLossPips(losses: losses, boxSize: 20, spacing: 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x431C20), Color(hex: 0x261317)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color(hex: 0x6A3A30), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(isCurrent ? "当前游戏" : "最近一轮")竞技场 \(wins) 胜 \(losses) 负"))
    }
}

/// 记牌器顶栏用的紧凑版：金色翅膀 + 胜场数字 + 3 个负场方格。
struct ArenaCompactScoreBadge: View {
    let wins: Int
    let losses: Int

    var body: some View {
        HStack(spacing: 3) {
            ArenaWinEmblemView(wins: wins, width: 31)
            ArenaLossPips(losses: losses, boxSize: 5.5, spacing: 1.2)
        }
        .padding(.horizontal, 3)
        .frame(height: 20)
        .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color(hex: 0x431C20).opacity(0.70)))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color(hex: 0xB58A45).opacity(0.55), lineWidth: 0.7))
        .fixedSize()
        .help("当前竞技场轮次战绩（按已结束的本地对局推断）：\(wins) 胜 \(losses) 负")
    }
}

private enum ArenaWingsImageCache {
    static let image: NSImage? = {
        guard let url = RankEmblemArtwork.arenaWinsWingsURL else { return nil }
        return NSImage(contentsOf: url)
    }()
}
