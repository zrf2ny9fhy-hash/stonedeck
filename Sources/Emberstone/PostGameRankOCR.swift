import Foundation
import CoreGraphics
import Vision
import EmberstoneCore

/// 对战结束后屏幕正中央会短暂出现段位/星数变化。它不属于选牌页也不属于对局中，
/// 所以单独识别：先看中心区域的文字（如「铂金 5」「2 星」），再退回徽章数字+亮星+颜色。
enum PostGameRankOCR {
    struct Result {
        let position: RankPosition
        let stars: Int?
    }

    static func recognize(image: CGImage) -> Result? {
        let w = image.width, h = image.height
        guard w > 200, h > 200 else { return nil }
        let rect = CGRect(x: Double(w) * 0.16, y: Double(h) * 0.10,
                          width: Double(w) * 0.68, height: Double(h) * 0.80)
        guard let crop = image.cropping(to: rect) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        do {
            try VNImageRequestHandler(cgImage: crop, options: [:]).perform([request])
        } catch {
            return nil
        }
        let observations = request.results ?? []
        let texts = observations.compactMap { $0.topCandidates(1).first?.string }
        if let position = parsePosition(texts) {
            return Result(position: position, stars: parseStars(texts))
        }
        // 只凭一个数字 + 金色图案会在竞技场页面上误命中（实测「胜场1」+金色装饰被判成
        // 青铜1 3★，随后用户一进竞技场就把天梯段位覆盖了）。必须有「段位变化」类文字上下文，
        // 才允许走图形化数字 fallback。
        let joined = texts.joined(separator: " ")
        let hasRankChangeContext = ["段位", "排名", "星数", "升星", "降星", "晋级", "晋升"]
            .contains(where: { joined.contains($0) })
        guard hasRankChangeContext else { return nil }
        // 图形化展示：和选牌页一样，用段位数字做锚点，找亮金色已得星 + 徽章颜色。
        for observation in observations {
            guard let text = observation.topCandidates(1).first?.string else { continue }
            let compact = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let tier = Int(compact), (1...10).contains(tier),
                  observation.boundingBox.height >= 0.04,
                  let stars = RankStarRecognizer.countFilledStars(image: crop, digitBox: observation.boundingBox),
                  let color = RankMedalRecognizer.leagueForLobby(image: crop, digitBox: observation.boundingBox),
                  color.confidence >= 0.55,
                  color.league != .legend else { continue }
            return Result(position: RankPosition(league: color.league, tier: tier), stars: stars)
        }
        return nil
    }

    private static func parsePosition(_ lines: [String]) -> RankPosition? {
        let joined = lines.joined(separator: " ")
        var latest: RankPosition?
        var latestLocation = -1
        let leagues: [String: RankLeague] = [
            "青铜": .bronze, "白银": .silver, "黄金": .gold, "铂金": .platinum, "钻石": .diamond,
        ]
        if let re = try? NSRegularExpression(pattern: "(青铜|白银|黄金|铂金|钻石)\\s*[·・:：]?\\s*([0-9]{1,2})") {
            let ns = joined as NSString
            for m in re.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
                guard let league = leagues[ns.substring(with: m.range(at: 1))],
                      let tier = Int(ns.substring(with: m.range(at: 2))),
                      (1...10).contains(tier) else { continue }
                if m.range.location >= latestLocation {
                    latest = RankPosition(league: league, tier: tier)
                    latestLocation = m.range.location
                }
            }
        }
        // 传说：通常是「传说 1234」/「传说 #1234」。
        if let re = try? NSRegularExpression(pattern: "传说\\s*[·・:：#]?\\s*([0-9]{1,6})") {
            let ns = joined as NSString
            for m in re.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
                if m.range.location >= latestLocation,
                   let n = Int(ns.substring(with: m.range(at: 1))) {
                    latest = RankPosition(legendRank: n)
                    latestLocation = m.range.location
                }
            }
        }
        return latest
    }

    private static func parseStars(_ lines: [String]) -> Int? {
        let joined = lines.joined(separator: " ")
        let patterns = [
            "([0-3])\\s*[/／]\\s*3",
            "([0-3])\\s*颗?\\s*星",
            "([0-3])\\s*★",
        ]
        var result: Int?
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            let ns = joined as NSString
            for m in re.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
                if let n = Int(ns.substring(with: m.range(at: 1))) { result = n }
            }
        }
        return result
    }

}
