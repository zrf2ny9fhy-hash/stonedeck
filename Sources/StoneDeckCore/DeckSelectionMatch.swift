import Foundation

/// 从套牌选择页的屏幕 OCR 文本中，匹配玩家收藏里的卡组名。
/// 炉石对「点击套牌」不写日志，只能通过右侧当前套牌名称识别；OCR 偶尔会把
/// 「德鲁伊」识别成「德普伊」，这里用归一化后的编辑距离做容错匹配。
public enum DeckSelectionMatch {
    public static func normalize(_ raw: String) -> String {
        let ignored = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters)
            .union(.symbols)
        let scalars = raw.lowercased().unicodeScalars.filter { !ignored.contains($0) }
        return String(String.UnicodeScalarView(scalars))
    }

    /// 返回与 OCR 文本最匹配的候选卡组下标（无可靠匹配时为 nil）。
    public static func bestCandidateIndex(ocrLines: [String], candidates: [String]) -> Int? {
        let normalizedCandidates = candidates.map(normalize)
        guard !normalizedCandidates.isEmpty else { return nil }

        var best: (index: Int, distance: Int)?
        for rawLine in ocrLines {
            let line = normalize(rawLine)
            guard line.count >= 3 else { continue }
            var scored: [(index: Int, distance: Int)] = []
            for (index, candidate) in normalizedCandidates.enumerated() where !candidate.isEmpty {
                scored.append((index, levenshtein(line, candidate)))
            }
            scored.sort { $0.distance < $1.distance }
            guard let first = scored.first else { continue }
            let allowed = max(1, min(2, normalizedCandidates[first.index].count / 4))
            guard first.distance <= allowed else { continue }
            let second = scored.dropFirst().first?.distance ?? Int.max
            // 只有明显优于第二候选时才认定，避免两个卡组名太接近时误切。
            guard second > first.distance + 1 else { continue }
            if best == nil || first.distance < best!.distance {
                best = (first.index, first.distance)
            }
        }
        return best?.index
    }

    private static func levenshtein(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        var current = Array(repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            current[0] = i
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[y.count]
    }
}
