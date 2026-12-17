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
            ArenaOutlinedNumber(
                text: "\(wins)",
                fontSize: width * (wins >= 10 ? 0.40 : 0.58),
                outline: max(1.3, width * 0.055)
            )
            .frame(width: width * 0.48, height: height * 0.72)
            .offset(y: height * 0.045)
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("竞技场 \(wins) 胜"))
    }
}

/// 炉石竞技场同款数字：白色字心 + 黑色描边（0 的中心是透明的，会露出金色徽记）。
private struct ArenaOutlinedNumber: View {
    let text: String
    let fontSize: CGFloat
    let outline: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<16, id: \.self) { index in
                let angle = Double(index) * .pi * 2.0 / 16.0
                Text(text)
                    .font(.system(size: fontSize, weight: .black, design: .serif))
                    .foregroundStyle(Color(hex: 0x080604))
                    .lineLimit(1)
                    .minimumScaleFactor(0.40)
                    .offset(x: CGFloat(cos(angle)) * outline, y: CGFloat(sin(angle)) * outline)
            }
            Text(text)
                .font(.system(size: fontSize, weight: .black, design: .serif))
                .foregroundStyle(Color(hex: 0xFFFCF5))
                .lineLimit(1)
                .minimumScaleFactor(0.40)
        }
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("竞技场 \(clampedLosses) 负"))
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
        .help("竞技场战绩（按已结束的本地对局推断）：\(wins) 胜 \(losses) 负")
    }
}

private enum ArenaWingsImageCache {
    static let image: NSImage? = {
        guard let url = RankEmblemArtwork.arenaWinsWingsURL else { return nil }
        return NSImage(contentsOf: url)
    }()
}
