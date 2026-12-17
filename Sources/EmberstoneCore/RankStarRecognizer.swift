import Foundation
import CoreGraphics

/// 天梯选牌页（以及天梯徽章上）的实时星数。
///
/// 炉石的天梯徽章上方有 3 个星位：已获得的星是亮金色，未获得的是暗色空星。
/// 日志里没有星数字段，因此用段位数字的 OCR 框做锚点，在其上方找亮金色星形连通域。
public enum RankStarRecognizer {
    /// `digitBox` 是 Vision 的归一化坐标（左下原点）。截图来自 CGImage。
    public static func countFilledStars(image: CGImage, digitBox: CGRect) -> Int? {
        guard let (rgba, width, height) = rgba(from: image) else { return nil }
        return countFilledStars(rgba: rgba, width: width, height: height, digitBox: digitBox)
    }

    public static func countFilledStars(
        rgba: [UInt8], width: Int, height: Int, digitBox: CGRect
    ) -> Int? {
        guard width > 64, height > 64, rgba.count >= width * height * 4,
              digitBox.width > 0, digitBox.height > 0,
              digitBox.minX >= 0, digitBox.maxX <= 1,
              digitBox.minY >= 0, digitBox.maxY <= 1 else { return nil }

        let digitW = max(1, Int((Double(width) * digitBox.width).rounded()))
        let digitH = max(1, Int((Double(height) * digitBox.height).rounded()))
        guard digitW >= 4, digitH >= 6 else { return nil }
        let centerX = Int((Double(width) * digitBox.midX).rounded())
        let topY = Int((Double(height) * (1.0 - digitBox.maxY)).rounded())

        // 星行在数字上方约 2.5～4.8 个数字高度处；横向只覆盖徽章周围的星位。
        let halfWidth = max(2 * digitW, Int(Double(digitH) * 2.0))
        let x0 = max(0, centerX - halfWidth), x1 = min(width - 1, centerX + halfWidth)
        let y0 = max(0, topY - Int(Double(digitH) * 4.8))
        let y1 = min(height - 1, topY - Int(Double(digitH) * 2.4))
        guard x1 > x0 + 4, y1 > y0 + 4 else { return nil }

        let rw = x1 - x0 + 1, rh = y1 - y0 + 1
        var gold = [Bool](repeating: false, count: rw * rh)
        for y in 0..<rh {
            for x in 0..<rw {
                let i = ((y0 + y) * width + (x0 + x)) * 4
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                // 亮金星：高红/高绿、低蓝。暗色空星、红色底板和金属边框都过不了。
                if r > 160, g > 120, b < 200, r + g + b > 380 {
                    gold[y * rw + x] = true
                }
            }
        }

        var visited = [Bool](repeating: false, count: rw * rh)
        var stack: [Int] = []
        var accepted = 0
        for start in 0..<(rw * rh) where gold[start] && !visited[start] {
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            visited[start] = true
            var area = 0
            var minX = rw, minY = rh, maxX = 0, maxY = 0
            while let idx = stack.popLast() {
                let y = idx / rw, x = idx % rw
                area += 1
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, nx < rw, ny >= 0, ny < rh else { continue }
                    let ni = ny * rw + nx
                    if gold[ni], !visited[ni] {
                        visited[ni] = true
                        stack.append(ni)
                    }
                }
            }
            let bw = maxX - minX + 1, bh = maxY - minY + 1
            let h2 = Double(digitH * digitH)
            let aspect = Double(bw) / Double(max(1, bh))
            // 单独一个亮星的大小相对数字高度是稳定的；大块金色装饰/边框会因为面积过大被排除。
            guard Double(area) >= h2 * 0.035, Double(area) <= h2 * 0.55,
                  Double(bh) >= Double(digitH) * 0.35, Double(bh) <= Double(digitH) * 1.15,
                  Double(bw) >= Double(digitH) * 0.25, Double(bw) <= Double(digitH) * 1.15,
                  aspect >= 0.35, aspect <= 1.9 else { continue }
            accepted += 1
        }
        guard accepted <= 3 else { return nil }
        return accepted
    }

    static func rgba(from image: CGImage) -> ([UInt8], Int, Int)? {
        let width = image.width, height = image.height
        guard width > 0, height > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: width * height * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (buf, width, height)
    }
}
