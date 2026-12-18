import Foundation
import CoreGraphics
import CoreText
import ImageIO

/// 一次屏幕段位识别的结果。
public struct RankMedalGuess: Equatable, Sendable {
    public let position: RankPosition
    /// 数字部分的模板匹配置信度（top-1 分数与领先幅度综合）。
    public let digitConfidence: Double
    /// 联赛颜色的判定置信度。
    public let leagueConfidence: Double

    public init(position: RankPosition, digitConfidence: Double, leagueConfidence: Double) {
        self.position = position
        self.digitConfidence = digitConfidence
        self.leagueConfidence = leagueConfidence
    }
}

/// 从炉石窗口截图里读取对局左下角的段位徽章（青铜…钻石的级数数字 + 徽章金属颜色）。
///
/// 炉石日志里没有段位字段，只能在开局时看屏幕左下角的小徽章：
/// - 级数数字是「白色实心字形」，用连通域找到后与系统字体渲染的 0–9 模板做归一化 IoU 匹配；
/// - 联赛由徽章翼片的金属主色（色相/饱和度/明度）判断（青铜偏棕、黄金高饱和黄、钻石紫、
///   传说橙红、铂金暖白、白银冷灰）。
/// 只处理青铜 10…1 到钻石 10…1 的单/双位数字；传说段位（多位数字在橙色宝石上）返回 nil，
/// 由用户手动填写名次。识别失败返回 nil，不猜测。
public enum RankMedalRecognizer {
    public struct Result: Equatable, Sendable {
        public let league: RankLeague
        public let number: Int
        public let digitConfidence: Double
        public let leagueConfidence: Double
        public let stars: Int?
    }

    private struct Comp: Equatable {
        var area: Int
        var minX: Int
        var minY: Int
        var maxX: Int
        var maxY: Int
    }

    // MARK: - Public

    public static func recognizeLobby(image: CGImage) -> Result? {
        guard let (buf, w, h) = RankStarRecognizer.rgba(from: image) else { return nil }
        return recognize(rgba: buf, width: w, height: h, lobby: true)
    }

    public static func recognize(image: CGImage) -> RankMedalGuess? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let res = recognize(rgba: buf, width: w, height: h)
        guard let res else { return nil }
        let position = res.league == .legend
            ? RankPosition(legendRank: 1)
            : RankPosition(league: res.league, tier: res.number)
        return RankMedalGuess(position: position, digitConfidence: res.digitConfidence, leagueConfidence: res.leagueConfidence)
    }

    /// 天梯「选择套牌」页面：数字来自 Vision OCR，这里只取徽章颜色判定联赛。
    /// 与对局左下角的识别共用同一套色相规则；`digitBox` 为 Vision 归一化坐标（左下原点）。
    public static func leagueForLobby(image: CGImage, digitBox: CGRect) -> (league: RankLeague, confidence: Double)? {
        guard let (rgba, width, height) = RankStarRecognizer.rgba(from: image) else { return nil }
        return leagueForLobby(rgba: rgba, width: width, height: height, digitBox: digitBox)
    }

    public static func leagueForLobby(
        rgba: [UInt8], width: Int, height: Int, digitBox: CGRect
    ) -> (league: RankLeague, confidence: Double)? {
        guard width > 64, height > 64, rgba.count >= width * height * 4,
              digitBox.width > 0, digitBox.height > 0 else { return nil }
        let bx = max(0, Int((Double(width) * digitBox.minX).rounded()))
        let by = max(0, Int((Double(height) * (1.0 - digitBox.maxY)).rounded()))
        let bw = max(1, Int((Double(width) * digitBox.width).rounded()))
        let bh = max(1, Int((Double(height) * digitBox.height).rounded()))
        let lh = bh
        let padX = Int(Double(lh) * 1.15)
        let padY = Int(Double(lh) * 0.25)
        let inner = Int(Double(lh) * 0.20)
        let sx0 = max(0, bx - padX), sx1 = min(width - 1, bx + bw + padX)
        let sy0 = max(0, by - padY)
        let sy1 = min(height - 1, by + bh + Int(Double(lh) * 1.15))
        guard sx1 > sx0, sy1 > sy0 else { return nil }
        var hues: [Double] = [], sats: [Double] = [], vals: [Double] = []
        for y in sy0...sy1 {
            for x in sx0...sx1 {
                if x >= bx - inner, x <= bx + bw + inner, y >= by - inner, y <= by + bh + inner { continue }
                let i = (y * width + x) * 4
                let r = Double(rgba[i]) / 255, g = Double(rgba[i + 1]) / 255, b = Double(rgba[i + 2]) / 255
                let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
                let v = mx
                let s = mx > 0 ? d / mx : 0
                guard v >= 0.28, v <= 0.94, s >= 0.08, s <= 0.75 else { continue }
                var h = 0.0
                if d > 1e-6 {
                    if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
                    else if mx == g { h = (b - r) / d + 2 }
                    else { h = (r - g) / d + 4 }
                    h *= 60
                    if h < 0 { h += 360 }
                }
                hues.append(h); sats.append(s); vals.append(v)
            }
        }
        guard hues.count >= 40 else { return nil }
        let (league, conf) = classifyLeague(hue: median(hues), sat: median(sats), val: median(vals))
        guard league != .legend else { return nil }
        return (league, conf)
    }

    /// 输入 RGBA8（第一行是图片顶部），返回识别到的段位。
    public static func recognize(rgba: [UInt8], width: Int, height: Int, lobby: Bool = false) -> Result? {
        guard width > 120, height > 120, rgba.count >= width * height * 4 else { return nil }
        let W = width, H = height
        // 1) 搜索区域：左下角（对局中的段位徽章固定在英雄头像右下角）
        // 选牌页大厅：竖屏截图（848×1222）徽章在右上中部（x .60–.78 / y .18–.30），
        // 16:9 窗口模式下右侧套牌栏更靠右、徽章也略高；放宽到 x .56–.88 / y .10–.36 同时覆盖两种布局。
        let rx0 = max(0, Int(Double(W) * (lobby ? 0.56 : 0.004)))
        let rx1 = min(W - 1, Int(Double(W) * (lobby ? 0.88 : 0.075)))
        let ry0 = max(0, Int(Double(H) * (lobby ? 0.10 : 0.82)))
        let ry1 = min(H - 1, Int(Double(H) * (lobby ? 0.36 : 0.95)))
        guard rx1 > rx0 + 4, ry1 > ry0 + 4 else { return nil }
        let rw = rx1 - rx0 + 1, rh = ry1 - ry0 + 1

        var white = [Bool](repeating: false, count: rw * rh)
        for y in 0..<rh {
            for x in 0..<rw {
                let i = ((ry0 + y) * W + (rx0 + x)) * 4
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                let lum = (r * 299 + g * 587 + b * 114) / 1000
                if lum >= (lobby ? 226 : 180) && min(r, g, b) >= (lobby ? 215 : 163) {
                    white[y * rw + x] = true
                }
            }
        }

        // 2) 白色连通域（8 邻域）
        var visited = [Bool](repeating: false, count: rw * rh)
        var comps: [Comp] = []
        var stack: [Int] = []
        for start in 0..<(rw * rh) where white[start] && !visited[start] {
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            visited[start] = true
            var c = Comp(area: 0, minX: rw, minY: rh, maxX: 0, maxY: 0)
            while let idx = stack.popLast() {
                let y = idx / rw, x = idx % rw
                c.area += 1
                c.minX = min(c.minX, x); c.maxX = max(c.maxX, x)
                c.minY = min(c.minY, y); c.maxY = max(c.maxY, y)
                for dy in -1...1 {
                    for dx in -1...1 where !(dx == 0 && dy == 0) {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, nx < rw, ny >= 0, ny < rh else { continue }
                        let ni = ny * rw + nx
                        if white[ni] && !visited[ni] {
                            visited[ni] = true
                            stack.append(ni)
                        }
                    }
                }
            }
            comps.append(c)
        }
        guard !comps.isEmpty else { return nil }

        // 3) 过滤出数字字形（字高约为窗口高度的 1.2%–4.0%；窗口模式的大厅徽章比竖屏截图略小）
        let minH = Double(H) * (lobby ? 0.013 : 0.0115)
        let maxH = Double(H) * (lobby ? 0.040 : 0.0300)
        var glyphComps: [Comp] = []
        for c in comps {
            let bw = c.maxX - c.minX + 1, bh = c.maxY - c.minY + 1
            guard Double(bh) >= minH, Double(bh) <= maxH else { continue }
            let fill = Double(c.area) / Double(bw * bh)
            let aspect = Double(bw) / Double(bh)
            guard fill >= 0.28, fill <= 0.86, aspect >= 0.18, aspect <= 1.1 else { continue }
            glyphComps.append(c)
        }
        guard !glyphComps.isEmpty else { return nil }
        glyphComps.sort { $0.area > $1.area }

        // 4) 生成候选：单个数字、或相邻两个数字（10）
        struct Candidate {
            var comps: [Comp]
            var number: Int
            var score: Double
            var margin: Double
            var bbox: Comp
        }
        var candidates: [Candidate] = []
        for c in glyphComps.prefix(12) {
            // 两套模板各有失真：内置徽章图（artwork）对真实衬线字更稳，系统字体模板对圆体字形更稳。
            // 同时计算两者并取置信度更高者，避免放宽 artwork 阈值后把圆体「1」优先匹配成 artwork 的「4」。
            let art = matchArtwork(c, rgba: rgba, width: W, height: H, x: rx0, y: ry0)
            let font = classifyComponent(c, white: white, rw: rw)
            let r: DigitScore? = {
                switch (art, font) {
                case let (a?, f?): return a.score >= f.score ? a : f
                case let (a?, nil): return a
                case let (nil, f?): return f
                case (nil, nil): return nil
                }
            }()
            if let r, (1...9).contains(r.digit) {
                candidates.append(Candidate(comps: [c], number: r.digit, score: r.score, margin: r.margin, bbox: c))
            }
        }
        var paired = [Comp]()
        if glyphComps.count >= 2 {
            for i in 0..<glyphComps.count {
                for j in glyphComps.indices where i < j {
                    let a = glyphComps[i], b = glyphComps[j]
                    let left = a.minX <= b.minX ? a : b
                    let right = a.minX <= b.minX ? b : a
                    let leftH = left.maxY - left.minY + 1
                    let rightH = right.maxY - right.minY + 1
                    let maxH = max(leftH, rightH)
                    let minH2 = min(leftH, rightH)
                    guard maxH - minH2 <= max(2, Int(Double(maxH) * 0.15)) else { continue }
                    let gap = right.minX - left.maxX - 1
                    let hRef = Double(maxH)
                    guard gap >= 0, Double(gap) <= hRef * 0.5 else { continue }
                    let lcy = (left.minY + left.maxY) / 2
                    let rcy = (right.minY + right.maxY) / 2
                    guard abs(lcy - rcy) <= Int(hRef * 0.18) else { continue }
                    paired += [left, right]
                    guard let rl = classifyComponent(left, white: white, rw: rw),
                          let rr = classifyComponent(right, white: white, rw: rw) else { continue }
                    let n = rl.digit * 10 + rr.digit
                    guard n == 10 else { continue }
                    let box = Comp(
                        area: left.area + right.area,
                        minX: left.minX, minY: min(left.minY, right.minY),
                        maxX: right.maxX, maxY: max(left.maxY, right.maxY)
                    )
                    candidates.append(Candidate(
                        comps: [left, right], number: n,
                        score: (rl.score + rr.score) / 2, margin: min(rl.margin, rr.margin), bbox: box
                    ))
                }
            }
        }
        // 相邻同高数字必须整体读取，不能从好友数等多位数中单独截取一位。
        candidates.removeAll { $0.comps.count == 1 && paired.contains($0.bbox) }
        // 候选排序：分数优先；同分时双位数字 10 与面积更大的候选优先。
        candidates.sort { a, b in
            let sa = a.score + (a.number == 10 ? 0.025 : 0)
            let sb = b.score + (b.number == 10 ? 0.025 : 0)
            if abs(sa - sb) > 1e-6 { return sa > sb }
            return a.bbox.area > b.bbox.area
        }
        guard let best = candidates.first else { return nil }
        // 单字候选的边距在 bestDigit / matchArtwork 内已分别要求 >=0.03 / 0.075；
        // 这里的 0.015 主要放行双位「10」——配对时 min(1, 0) 会取衬线「1」的较小边距（实测 0.019～0.043）。
        guard best.score >= 0.58, best.margin >= 0.015 else { return nil }

        // 5) 联赛颜色：取数字框左右翼片主色（避开上方英雄原画）
        let lh = best.bbox.maxY - best.bbox.minY + 1
        let padX = Int(Double(lh) * 0.95)
        let inner = Int(Double(lh) * 0.20)
        let sx0 = max(0, best.bbox.minX - padX)
        let sx1 = min(rw - 1, best.bbox.maxX + padX)
        let sy0 = max(0, best.bbox.minY)
        let sy1 = min(rh - 1, best.bbox.maxY)
        var hues: [Double] = [], sats: [Double] = [], vals: [Double] = []
        for y in sy0...sy1 {
            for x in sx0...sx1 {
                if x >= best.bbox.minX - inner && x <= best.bbox.maxX + inner
                    && y >= best.bbox.minY - inner && y <= best.bbox.maxY + inner { continue }
                let i = ((ry0 + y) * W + (rx0 + x)) * 4
                let r = Double(rgba[i]) / 255, g = Double(rgba[i + 1]) / 255, b = Double(rgba[i + 2]) / 255
                let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
                let v = mx
                let s = mx > 0 ? d / mx : 0
                guard v >= 0.28, v <= 0.94, s >= 0.08, s <= 0.75 else { continue }
                var h = 0.0
                if d > 1e-6 {
                    if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
                    else if mx == g { h = (b - r) / d + 2 }
                    else { h = (r - g) / d + 4 }
                    h *= 60
                    if h < 0 { h += 360 }
                }
                hues.append(h); sats.append(s); vals.append(v)
            }
        }
        guard hues.count >= 40 else { return nil }
        let hue = median(hues), sat = median(sats), val = median(vals)
        let (league, leagueConf) = classifyLeague(hue: hue, sat: sat, val: val)
        guard league != .legend else { return nil }
        var stars: Int?
        if lobby {
            let box = CGRect(x: Double(rx0 + best.bbox.minX) / Double(W),
                             y: 1 - Double(ry0 + best.bbox.maxY + 1) / Double(H),
                             width: Double(best.bbox.maxX - best.bbox.minX + 1) / Double(W),
                             height: Double(lh) / Double(H))
            stars = RankStarRecognizer.countFilledStars(rgba: rgba, width: W, height: H, digitBox: box)
        }
        return Result(league: league, number: best.number, digitConfidence: best.score, leagueConfidence: leagueConf, stars: stars)
    }

    /// 调试用：把识别过程的中间量拼成可读字符串（--rank-probe 使用）。
    public static func describe(rgba: [UInt8], width: Int, height: Int) -> String {
        guard let r = recognize(rgba: rgba, width: width, height: height) else { return "未识别到段位徽章" }
        return "\(r.league.rawValue):\(r.number) digitConf=\(String(format: "%.3f", r.digitConfidence)) leagueConf=\(String(format: "%.2f", r.leagueConfidence))"
    }

    // 从内置无星徽章提取带描边的数字。保留灰度以区分字体相近的 2、3、8、9。
    private static let artwork: [[Double]] = (1...9).compactMap { tier in
        guard let url = RankEmblemArtwork.starlessURL(for: RankPosition(league: .platinum, tier: tier)),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        var pixels = [UInt8](repeating: 0, count: 96 * 96)
        return pixels.withUnsafeMutableBytes { raw -> [Double]? in
            guard let ctx = CGContext(data: raw.baseAddress, width: 96, height: 96, bitsPerComponent: 8,
                                      bytesPerRow: 96, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: 96, height: 96))
            var samples = [Double]()
            for y in 62...79 {
                for x in 38...52 { samples.append(Double(raw[y * 96 + x])) }
            }
            return standardized(samples)
        }
    }

    private static func standardized(_ samples: [Double]) -> [Double]? {
        let mean = samples.reduce(0, +) / Double(samples.count)
        let centered = samples.map { $0 - mean }
        let norm = sqrt(centered.reduce(0) { $0 + $1 * $1 })
        guard norm > 1 else { return nil }
        return centered.map { $0 / norm }
    }

    private static func matchArtwork(_ c: Comp, rgba: [UInt8], width: Int, height: Int, x: Int, y: Int) -> DigitScore? {
        guard artwork.count == 9 else { return nil }
        let cx = Double(x) + Double(c.minX + c.maxX) / 2
        let cy = Double(y) + Double(c.minY + c.maxY) / 2
        let h = Double(c.maxY - c.minY + 1)
        guard cx > h, cx < Double(width) - h, cy > h, cy < Double(height) - h else { return nil }
        var scores = [Double](repeating: 0, count: 9)
        for ref in [13.0, 14.0, 15.0] {
            let scale = h / ref
            for dx in -1...1 {
                for dy in -1...1 {
                    var samples = [Double]()
                    for j in -9...8 {
                        let row = Int((cy + (Double(j + dy) + 0.5) * scale).rounded())
                        for i in -7...7 {
                            let col = Int((cx + Double(i + dx) * scale).rounded())
                            let k = (row * width + col) * 4
                            samples.append(Double(rgba[k + 1]))
                        }
                    }
                    guard let patch = standardized(samples) else { continue }
                    for d in scores.indices {
                        var score = 0.0
                        let template = artwork[d]
                        for i in patch.indices { score += patch[i] * template[i] }
                        scores[d] = max(scores[d], score)
                    }
                }
            }
        }
        let order = scores.indices.sorted { scores[$0] > scores[$1] }
        let top = order[0], gap = scores[top] - scores[order[1]]
        // 真实对局左下角徽章数字较小（数字高约 30px），窄字形「1」的两侧采样区会混入徽章金属背景，
        // 与内置模板的相关度只有约 0.63（top-1 领先约 0.13 仍然明确）。阈值从 0.68 放宽到 0.58，
        // 仍然要求 top-1 明显领先第二名（gap >= 0.075）避免相邻数字混淆。
        guard scores[top] >= 0.58, gap >= 0.075 else { return nil }
        return DigitScore(digit: top + 1, score: scores[top], margin: gap)
    }

    // MARK: - Digit classification

    struct DigitScore {
        var digit: Int
        var score: Double
        var margin: Double
    }

    private static func classifyComponent(_ c: Comp, white: [Bool], rw: Int) -> DigitScore? {
        let bw = c.maxX - c.minX + 1, bh = c.maxY - c.minY + 1
        guard bw > 2, bh > 2 else { return nil }
        var glyph = [Bool](repeating: false, count: bw * bh)
        for y in 0..<bh {
            for x in 0..<bw {
                glyph[y * bw + x] = white[(c.minY + y) * rw + (c.minX + x)]
            }
        }
        let norm = normalize(glyph: glyph, w: bw, h: bh)
        guard let norm else { return nil }
        return bestDigit(for: norm)
    }

    private static let gridW = 28
    private static let gridH = 40

    /// 把任意大小的字形缩放到 28×40 的居中网格（保持长宽比）。
    private static func normalize(glyph: [Bool], w: Int, h: Int) -> [Bool]? {
        guard w > 0, h > 0 else { return nil }
        // 去掉空行空列
        var minX = w, maxX = -1, minY = h, maxY = -1
        for y in 0..<h {
            for x in 0..<w where glyph[y * w + x] {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let tw0 = maxX - minX + 1, th0 = maxY - minY + 1
        let innerH = Double(gridH - 4), innerW = Double(gridW - 4)
        let scale: Double = min(innerH / Double(th0), innerW / Double(tw0))
        let tw: Int = max(1, min(gridW, Int((Double(tw0) * scale).rounded())))
        let th: Int = max(1, min(gridH, Int((Double(th0) * scale).rounded())))
        var out = [Bool](repeating: false, count: gridW * gridH)
        let ox = (gridW - tw) / 2, oy = (gridH - th) / 2
        // 区域平均（盒式滤波）后按 0.45 阈值二值化
        let ratioX: Double = Double(tw0) / Double(tw)
        let ratioY: Double = Double(th0) / Double(th)
        for ty in 0..<th {
            let y0: Double = Double(minY) + Double(ty) * ratioY
            let y1: Double = y0 + ratioY
            let iy0: Int = max(minY, Int(floor(y0)))
            let iy1: Int = min(maxY, Int(floor(y1 - 1e-9)))
            for tx in 0..<tw {
                let x0: Double = Double(minX) + Double(tx) * ratioX
                let x1: Double = x0 + ratioX
                let ix0: Int = max(minX, Int(floor(x0)))
                let ix1: Int = min(maxX, Int(floor(x1 - 1e-9)))
                var sum = 0.0, cnt = 0.0
                for yy in iy0...max(iy0, iy1) {
                    for xx in ix0...max(ix0, ix1) {
                        if glyph[yy * w + xx] { sum += 1 }
                        cnt += 1
                    }
                }
                if cnt > 0, sum / cnt >= 0.45 {
                    let gy = oy + ty, gx = ox + tx
                    if gy >= 0, gy < gridH, gx >= 0, gx < gridW { out[gy * gridW + gx] = true }
                }
            }
        }
        return out
    }

    private static func dilate(_ a: [Bool]) -> [Bool] {
        var out = a
        for y in 0..<gridH {
            for x in 0..<gridW where a[y * gridW + x] {
                for dy in -1...1 {
                    for dx in -1...1 {
                        let ny = y + dy, nx = x + dx
                        if ny >= 0, ny < gridH, nx >= 0, nx < gridW { out[ny * gridW + nx] = true }
                    }
                }
            }
        }
        return out
    }

    private static func iou(_ a: [Bool], _ b: [Bool]) -> Double {
        let da = dilate(a), db = dilate(b)
        var inter = 0, union = 0
        for i in 0..<(gridW * gridH) {
            if da[i] && db[i] { inter += 1 }
            if da[i] || db[i] { union += 1 }
        }
        return union > 0 ? Double(inter) / Double(union) : 0
    }

    /// 不膨胀的原始 IoU。膨胀后的 IoU 对小字号的粗笔画过宽容：
    /// 真实截图里 7 的顶横很宽、底部没有 2 的底横，但膨胀后会与 2 几乎打平。
    /// 原始形状 IoU 让这类结构差异更明显。
    private static func rawIoU(_ a: [Bool], _ b: [Bool]) -> Double {
        var inter = 0, union = 0
        for i in 0..<(gridW * gridH) {
            if a[i] && b[i] { inter += 1 }
            if a[i] || b[i] { union += 1 }
        }
        return union > 0 ? Double(inter) / Double(union) : 0
    }

    /// 模板：系统字体渲染 0–9（多种粗体字体取平均，抵消字体差异）。
    private static let serifTemplates = (0...9).map {
        renderDigit($0, font: CTFontCreateWithName("Cochin-Bold" as CFString, 132, nil), size: 160)
    }
    private static let templates: [[Bool]] = buildTemplates()

    private static func buildTemplates() -> [[Bool]] {
        let fontNames = ["ArialRoundedMTBold", "Arial-Black", "Arial-BoldMT"]
        let size = 160
        var result: [[Bool]] = []
        for d in 0...9 {
            var sum = [Double](repeating: 0, count: gridW * gridH)
            var valid = 0
            for name in fontNames {
                let font = CTFontCreateWithName(name as CFString, 132, nil)
                guard let grid = renderDigit(d, font: font, size: size) else { continue }
                valid += 1
                for i in 0..<(gridW * gridH) where grid[i] { sum[i] += 1 }
            }
            guard valid > 0 else { result.append([Bool](repeating: false, count: gridW * gridH)); continue }
            let avg = sum.map { $0 / Double(valid) >= 0.5 }
            result.append(avg)
        }
        return result
    }

    private static func renderDigit(_ digit: Int, font: CTFont, size: Int) -> [Bool]? {
        var buf = [UInt8](repeating: 0, count: size * size)
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &buf, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
            space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        let attr = NSAttributedString(string: "\(digit)", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let bounds = CTLineGetImageBounds(line, ctx)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        ctx.textPosition = CGPoint(x: (CGFloat(size) - bounds.width) / 2 - bounds.minX,
                                   y: (CGFloat(size) - bounds.height) / 2 - bounds.minY)
        CTLineDraw(line, ctx)
        // CGContext 缓冲第一行是顶部；字形在这里是正向的。
        var mask = [Bool](repeating: false, count: size * size)
        for i in 0..<(size * size) { mask[i] = buf[i] > 110 }
        return normalize(glyph: mask, w: size, h: size)
    }

    static func bestDigit(for norm: [Bool]) -> DigitScore? {
        guard templates.count == 10, serifTemplates.count == 10 else { return nil }
        // 无衬线（Arial 粗体）与衬线（Cochin-Bold，接近炉石数字字体）两套字体模板同时评分，
        // 每个数字取两套里的最高分。真实徽章数字是衬线字；圆体字形也出现过 Arial 模板把 3 判成 8、
        // 而衬线模板能正确分开的情况，合并后两类字形都更稳。
        var best: [(Int, Double)] = []
        for d in 0...9 {
            let raw = rawIoU(norm, templates[d])
            let dilated = iou(norm, templates[d])
            var score = raw * 0.7 + dilated * 0.3
            if let mask = serifTemplates[d] {
                score = max(score, rawIoU(norm, mask) * 0.7 + iou(norm, mask) * 0.3)
            }
            best.append((d, score))
        }
        best.sort { $0.1 > $1.1 }
        guard best.count >= 2 else { return nil }
        return DigitScore(digit: best[0].0, score: best[0].1, margin: best[0].1 - best[1].1)
    }

    // MARK: - League classification

    private static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        return s[s.count / 2]
    }

    private static func classifyLeague(hue: Double, sat: Double, val: Double) -> (RankLeague, Double) {
        if hueln(hue, 235, 326) && sat >= 0.13 { return (.diamond, 0.80) }
        // 游戏内新版钻石徽章是青蓝/天蓝金属（实测 05:42 钻石 10 数字两侧翼片 hue≈206 / sat≈0.50 / val≈0.52），
        // 偏青而非蓝紫；低饱和的青灰仍归白银（见下方 silver 分支）。
        if hueln(hue, 178, 250) && sat >= 0.32 { return (.diamond, 0.80) }
        if (hue < 14 || hue > 335) && sat >= 0.25 { return (.legend, 0.75) }
        if sat >= 0.36, hueln(hue, 40, 64) { return (.gold, 0.75) }
        if sat >= 0.30, hueln(hue, 8, 42) { return (.bronze, 0.70) }
        if hueln(hue, 180, 245), sat < 0.32 { return (.silver, 0.65) }
        // 暖白 / 低饱和金属：铂金（对局里铂金徽章是暖银白色翼片，实测 hue≈39 / sat≈0.21 / val≈0.52）
        if hueln(hue, 20, 78), sat < 0.40 { return (.platinum, 0.78) }
        return (.platinum, 0.45)
    }

    private static func hueln(_ hue: Double, _ lower: Double, _ upper: Double) -> Bool {
        hue >= lower && hue <= upper
    }
}
