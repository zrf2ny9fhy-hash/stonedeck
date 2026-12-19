import Foundation
import CoreGraphics

/// 炉石死亡骑士的三种构筑符文。
public enum RuneKind: String, CaseIterable, Codable, Sendable {
    case blood
    case frost
    case unholy

    public var displayName: String {
        switch self {
        case .blood: return "鲜血"
        case .frost: return "冰霜"
        case .unholy: return "邪恶"
        }
    }

    public var resourceName: String {
        switch self {
        case .blood: return "rune_blood"
        case .frost: return "rune_frost"
        case .unholy: return "rune_unholy"
        }
    }
}

public enum RuneIconArtwork {
    /// 取自暴雪官方 Death Knight Deep Dive 文章的符文图标（透明底）。
    public static func url(for kind: RuneKind) -> URL? {
        BundledResource.url(forResource: kind.resourceName, withExtension: "png")
    }
}

/// 从套牌编辑器顶部的三个符文槽读取实际符文类型。
/// 不依赖卡牌计算：炉石允许手动调整符文组合，编辑器顶部显示的才是当前选择。
public enum RuneSlotDetector {
    /// 输入 RGBA（第一行是图片顶部），返回按屏幕从左到右排列的符文。
    /// 找不到可靠图标时返回 nil，由调用方回退到卡牌需求计算。
    public static func detect(
        rgba: [UInt8],
        width: Int,
        height: Int,
        bandTop: Double,
        bandBottom: Double
    ) -> [RuneKind]? {
        guard width > 20, height > 20, rgba.count >= width * height * 4 else { return nil }
        let y0 = max(0, min(height - 1, Int(bandTop * Double(height))))
        let y1 = max(y0 + 1, min(height, Int(bandBottom * Double(height))))
        let x0 = max(0, Int(Double(width) * 0.08))
        let x1 = min(width, Int(Double(width) * 0.82))
        guard x1 > x0, y1 > y0 else { return nil }

        let bandHeight = y1 - y0
        let minColumn = max(1, Int(Double(bandHeight) * 0.04))
        var saturated = [Int](repeating: 0, count: width)
        var colorSums = [(r: Int, g: Int, b: Int, n: Int)](repeating: (0, 0, 0, 0), count: width)
        for y in y0..<y1 {
            let row = y * width * 4
            for x in x0..<x1 {
                let i = row + x * 4
                let r = rgba[i], g = rgba[i + 1], b = rgba[i + 2]
                guard isSaturated(r: r, g: g, b: b) else { continue }
                saturated[x] += 1
                colorSums[x].r += Int(r)
                colorSums[x].g += Int(g)
                colorSums[x].b += Int(b)
                colorSums[x].n += 1
            }
        }

        var spans: [(Int, Int)] = []
        var start: Int?
        for x in x0..<x1 {
            if saturated[x] >= minColumn {
                if start == nil { start = x }
            } else if let s = start {
                spans.append((s, x - 1))
                start = nil
            }
        }
        if let s = start { spans.append((s, x1 - 1)) }

        // 合并同一枚图标内部的暗色镂空；金色边框跨度也一起保留，后面再按主色排除。
        let mergeGap = max(2, Int(Double(width) * 0.02))
        var merged: [(Int, Int)] = []
        for span in spans {
            if let last = merged.last, span.0 - last.1 <= mergeGap {
                merged[merged.count - 1] = (last.0, span.1)
            } else {
                merged.append(span)
            }
        }

        let minWidth = max(5, Int(Double(width) * 0.02))
        var slots: [(x: Int, kind: RuneKind)] = []
        for span in merged where span.1 - span.0 >= minWidth {
            var r = 0, g = 0, b = 0, n = 0
            for x in span.0...span.1 {
                r += colorSums[x].r
                g += colorSums[x].g
                b += colorSums[x].b
                n += colorSums[x].n
            }
            guard n > 0,
                  let kind = classify(r: UInt8(min(255, r / n)), g: UInt8(min(255, g / n)),
                                       b: UInt8(min(255, b / n))) else { continue }
            slots.append(((span.0 + span.1) / 2, kind))
        }

        guard slots.count >= 1, slots.count <= 3 else { return nil }
        return slots.sorted { $0.x < $1.x }.map(\.kind)
    }

    /// 读取 CGImage 顶部一个条带中的符文槽。坐标是图片左上原点的归一化值。
    public static func detect(
        image: CGImage,
        bandTop: Double,
        bandBottom: Double
    ) -> [RuneKind]? {
        let width = image.width
        let height = image.height
        guard width > 20, height > 20 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ok: Bool = bytes.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return nil }
        return detect(rgba: bytes, width: width, height: height, bandTop: bandTop, bandBottom: bandBottom)
    }

    private static func classify(r: UInt8, g: UInt8, b: UInt8) -> RuneKind? {
        let rf = Float(r) / 255, gf = Float(g) / 255, bf = Float(b) / 255
        let hi = max(rf, gf, bf), lo = min(rf, gf, bf)
        guard hi > 0.25 else { return nil }
        let sat = (hi - lo) / hi
        guard sat > 0.42 else { return nil }
        let d = hi - lo
        var hue: Float = 0
        if hi == rf {
            hue = ((gf - bf) / d).truncatingRemainder(dividingBy: 6)
        } else if hi == gf {
            hue = ((bf - rf) / d) + 2
        } else {
            hue = ((rf - gf) / d) + 4
        }
        hue /= 6
        if hue < 0 { hue += 1 }
        if hue < 0.05 || hue > 0.93 { return .blood }
        if hue >= 0.25 && hue < 0.48 { return .unholy }
        if hue >= 0.50 && hue < 0.72 { return .frost }
        return nil
    }

    private static func isSaturated(r: UInt8, g: UInt8, b: UInt8) -> Bool {
        let hi = max(r, g, b), lo = min(r, g, b)
        guard hi > 64, hi > 0 else { return false }
        return Double(hi - lo) / Double(hi) > 0.42
    }
}
