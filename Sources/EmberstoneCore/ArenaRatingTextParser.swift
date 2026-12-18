import Foundation

/// 竞技场选牌/主界面屏幕上的「你的等级 996」。日志没有这个值，只能从屏幕 OCR 文本读。
public enum ArenaRatingTextParser {
    /// 纯文本调用仅接受相邻行。实际屏幕识别使用包含位置的 extractNearby。
    public static func extract(from lines: [String]) -> Int? {
        extractNearby(lines.enumerated().map { index, text in
            Line(text: text, box: CGRect(x: 0, y: 1 - Double(index) * 0.06, width: 0.1, height: 0.025))
        })
    }

    public struct Line {
        let text: String
        let box: CGRect  // Vision 归一化坐标，原点在左下
        public init(text: String, box: CGRect) { self.text = text; self.box = box }
    }

    /// 限制到同一行、紧邻右侧或正下方。遇到多个不同分数时等待下一帧。
    public static func extractNearby(_ lines: [Line]) -> Int? {
        let label = #"^(?:你的)?(?:等[级級]|[评評]分|[积積]分|rating)$"#
        let number = #"^(?:[0-9]{1,5}|[0-9]{1,2}[,，][0-9]{3})$"#
        func parse(_ raw: String) -> Int? {
            guard raw.range(of: number, options: .regularExpression) != nil else { return nil }
            return Int(raw.filter { $0.isNumber })
        }
        var values = Set<Int>()
        for line in lines {
            guard line.text.range(of: #"[0-9０-９]\s+[0-9０-９]"#, options: .regularExpression) == nil else { continue }
            let text = normalize(line.text).lowercased().filter { !$0.isWhitespace && $0 != "：" && $0 != ":" }
            let prefix = text.prefix { !$0.isNumber }
            guard String(prefix).range(of: label, options: .regularExpression) != nil else { continue }
            if prefix.count < text.count {
                if let value = parse(String(text.dropFirst(prefix.count))) { values.insert(value) }
                continue
            }
            let a = line.box
            for other in lines {
                let b = other.box
                let right = abs(a.midY - b.midY) <= a.height * 0.65 &&
                    b.minX >= a.maxX - 0.01 && b.minX - a.maxX <= 0.08
                let below = abs(a.midX - b.midX) <= max(a.width, b.width) * 0.65 &&
                    b.midY < a.minY && a.minY - b.maxY <= min(0.09, a.height * 3)
                guard right || below else { continue }
                if let value = parse(normalize(other.text).trimmingCharacters(in: .whitespacesAndNewlines)) {
                    values.insert(value)
                }
            }
        }
        return values.count == 1 ? values.first : nil
    }

    private static func normalize(_ s: String) -> String {
        var out = ""
        for ch in s {
            if let ascii = ch.asciiValue, ch.isNumber {
                out.unicodeScalars.append(UnicodeScalar(ascii))
            } else if let v = ch.unicodeScalars.first?.value,
                      (0xFF10...0xFF19).contains(v),
                      let scalar = UnicodeScalar(v - 0xFF10 + 0x30) {
                out.unicodeScalars.append(scalar)
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

/// 只有互斥的模式证据和连续两帧相同读数才能写入本地记录。
public struct LobbyRatingGate {
    public enum Mode { case arena, battlegrounds }
    private var pending: (Mode, Int, TimeInterval)?
    public init() {}

    public mutating func observe(arena: Bool, battlegrounds: Bool, rating: Int?,
                                 at time: TimeInterval) -> Mode? {
        guard arena != battlegrounds, let rating, (1...99999).contains(rating) else {
            pending = nil
            return nil
        }
        let mode: Mode = arena ? .arena : .battlegrounds
        defer { pending = (mode, rating, time) }
        guard let previous = pending, previous.0 == mode, previous.1 == rating,
              time > previous.2, time - previous.2 <= 4 else { return nil }
        return mode
    }
}
