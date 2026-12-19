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

    /// 返回 0…3 颗亮星；`nil` 表示「有金色元素但无法确认是不是星行」，此时调用方应保留旧值。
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
        let centerX = Double(width) * Double(digitBox.midX)
        let topY = Double(height) * (1.0 - Double(digitBox.maxY))
        let dH = Double(digitH)

        // 星行在段位数字上方：内置徽章原图里星心约在数字顶边上 3.4 个数字高度处。
        // 放宽到 1.4～5.2 个数字高度，兼容大厅大徽章 / 结算界面等不同缩放，
        // 再按「尺寸相对数字高度 + 同一水平行 + 行中心对齐数字」聚类，排除周边金色边框/文字。
        let halfWidth = Int((dH * 3.2).rounded(.up))
        let x0 = max(0, Int(centerX.rounded(.down)) - halfWidth)
        let x1 = min(width - 1, Int(centerX.rounded(.up)) + halfWidth)
        let y0 = max(0, Int((topY - dH * 5.2).rounded(.down)))
        let y1 = min(height - 1, Int((topY - dH * 1.4).rounded(.up)))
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

        struct Blob {
            let area: Int
            let minX: Int, minY: Int, maxX: Int, maxY: Int
        }
        var visited = [Bool](repeating: false, count: rw * rh)
        var stack: [Int] = []
        var blobs: [Blob] = []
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
            blobs.append(Blob(area: area, minX: minX, minY: minY, maxX: maxX, maxY: maxY))
        }
        // 搜索区里完全没有金色元素：确定是 0 颗亮星。
        guard !blobs.isEmpty else { return 0 }

        struct Star {
            let cx: Double
            let cy: Double
            let area: Int
        }
        let h2 = dH * dH
        var stars: [Star] = []
        for b in blobs {
            // 贴着搜索窗口边缘的亮块被裁断（常见于顶部金色边框），尺寸/形状不可信。
            // 真实截图里它会被当作 1 颗星，所以必须先排除。
            guard b.minX > 0, b.minY > 0, b.maxX < rw - 1, b.maxY < rh - 1 else { continue }
            let bw = Double(b.maxX - b.minX + 1), bh = Double(b.maxY - b.minY + 1)
            let aspect = bw / max(1, bh)
            guard Double(b.area) >= h2 * 0.045, Double(b.area) <= h2 * 0.65,
                  bh >= dH * 0.42, bh <= dH * 1.25,
                  bw >= dH * 0.30, bw <= dH * 1.25,
                  aspect >= 0.4, aspect <= 1.9 else { continue }
            let cx = Double(x0) + Double(b.minX + b.maxX) / 2
            let cy = Double(y0) + Double(b.minY + b.maxY) / 2
            // 必须位于数字上方（星行）；低于数字顶边的金色块属于徽章主体/边框。
            guard cy <= topY - dH * 1.1 else { continue }
            stars.append(Star(cx: cx, cy: cy, area: b.area))
        }
        // 没有亮星候选时，只有还能看到暗色的空星槽位才确认是 0 星；
        // 只有金色装饰、噪音（大块边框、小噪点）时仍然返回 nil，不覆盖旧值。
        if stars.isEmpty {
            return hasEmptyStarSlots(rgba: rgba, width: width, height: height,
                                     x0: x0, y0: y0, rw: rw, rh: rh,
                                     digitH: dH, centerX: centerX, topY: topY) ? 0 : nil
        }

        // 同一水平行的星归为一簇（允许 0.38 个数字高度的基线抖动）。
        var groups: [[Star]] = []
        for star in stars.sorted(by: { $0.cy < $1.cy }) {
            if let idx = groups.firstIndex(where: { group in
                let meanY = group.map(\.cy).reduce(0, +) / Double(group.count)
                return abs(meanY - star.cy) <= dH * 0.38
            }) {
                groups[idx].append(star)
            } else {
                groups.append([star])
            }
        }

        // 选牌页为浅弧形，中星比左右两星高约半个数字。限制槽位、落差与面积，
        // 防止把背景金属边框或其他行并进来。保留原来的水平行用于结算页。
        for mid in stars where abs(mid.cx - centerX) <= dH * 0.32 {
            let wings = stars.filter {
                let dx = abs($0.cx - mid.cx) / dH
                let dy = ($0.cy - mid.cy) / dH
                let ratio = Double($0.area) / Double(mid.area)
                return (0.76...1.46).contains(dx) && (0.30...0.78).contains(dy)
                    && (0.44...2.25).contains(ratio)
            }
            guard !wings.isEmpty, wings.count <= 2 else { continue }
            if wings.count == 2 {
                guard (wings[0].cx - mid.cx) * (wings[1].cx - mid.cx) < 0,
                      abs(wings[0].cy - wings[1].cy) < dH * 0.24 else { continue }
            }
            groups.append([mid] + wings)
        }

        // 每个同行簇只取靠近数字中心的 1～3 颗；行整体必须大致居中，多颗时相邻间距合理。
        var best: (count: Int, score: Double)?
        for group in groups {
            let near = group.filter { abs($0.cx - centerX) <= dH * 2.2 }.sorted { $0.cx < $1.cx }
            guard (1...3).contains(near.count) else { continue }
            let meanX = near.map(\.cx).reduce(0, +) / Double(near.count)
            let meanY = near.map(\.cy).reduce(0, +) / Double(near.count)
            // 单颗亮星可能位于 3 个星位中的左侧/中间/右侧，允许整体重心偏离中心约 1.6 个数字高度。
            guard abs(meanX - centerX) <= dH * 1.6 else { continue }
            let span = near.last!.cx - near.first!.cx
            guard span <= dH * 3.0 else { continue }
            if near.count > 1 {
                let gaps = zip(near, near.dropFirst()).map { $1.cx - $0.cx }
                guard gaps.allSatisfy({ $0 >= dH * 0.35 }) else { continue }
            }
            let expectedY = topY - dH * 3.25
            let yScore = abs(meanY - expectedY) / dH
            let spanPenalty: Double = {
                switch near.count {
                case 1: return 0
                case 2: return abs(span - dH * 1.1) * 0.35
                default: return abs(span - dH * 2.2) * 0.35
                }
            }()
            let score = yScore + abs(meanX - centerX) / dH + spanPenalty - Double(near.count - 1) * 0.9
            if best == nil || score < best!.score { best = (near.count, score) }
        }
        guard let best else { return nil }
        return best.count
    }

    /// 0 星时三个槽位是暗色空星（深褐/灰，饱和度低于红色底板）。
    /// 在星行里找「星形大小的暗色连通域」，找不到就返回 false（交给调用方保留旧值）。
    private static func hasEmptyStarSlots(
        rgba: [UInt8], width: Int, height: Int,
        x0: Int, y0: Int, rw: Int, rh: Int,
        digitH dH: Double, centerX: Double, topY: Double
    ) -> Bool {
        var dark = [Bool](repeating: false, count: rw * rh)
        for y in 0..<rh {
            for x in 0..<rw {
                let i = ((y0 + y) * width + (x0 + x)) * 4
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                let mx = max(r, g, b), mn = min(r, g, b)
                let sat = mx > 0 ? Double(mx - mn) / Double(mx) : 0
                // 空星比红色底板更暗、更灰。阈值刻意保守，宁可漏判也不误写 0。
                if mx < 110, sat < 0.72 { dark[y * rw + x] = true }
            }
        }
        var visited = [Bool](repeating: false, count: rw * rh)
        var stack: [Int] = []
        let h2 = dH * dH
        for start in 0..<(rw * rh) where dark[start] && !visited[start] {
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
                    if dark[ni], !visited[ni] {
                        visited[ni] = true
                        stack.append(ni)
                    }
                }
            }
            // 被窗口边缘裁断的暗块不可信。
            guard minX > 0, minY > 0, maxX < rw - 1, maxY < rh - 1 else { continue }
            let bw = Double(maxX - minX + 1), bh = Double(maxY - minY + 1)
            let aspect = bw / max(1, bh)
            guard Double(area) >= h2 * 0.045, Double(area) <= h2 * 0.65,
                  bh >= dH * 0.42, bh <= dH * 1.25,
                  bw >= dH * 0.30, bw <= dH * 1.25,
                  aspect >= 0.4, aspect <= 1.9 else { continue }
            let cx = Double(x0) + Double(minX + maxX) / 2
            let cy = Double(y0) + Double(minY + maxY) / 2
            guard abs(cx - centerX) <= dH * 2.2, cy <= topY - dH * 1.1 else { continue }
            return true
        }
        return false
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
