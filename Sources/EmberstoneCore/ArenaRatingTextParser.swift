import Foundation

/// 竞技场选牌/主界面屏幕上的「你的等级 996」。日志没有这个值，只能从屏幕 OCR 文本读。
public enum ArenaRatingTextParser {
    public static func extract(from lines: [String]) -> Int? {
        let joined = normalize(lines.joined(separator: " "))
        guard let regex = try? NSRegularExpression(
            pattern: "(?:你的)?等[级級][^0-9]{0,8}([0-9][0-9,， ]{0,6}[0-9]|[0-9])"
        ) else { return nil }
        let ns = joined as NSString
        for match in regex.matches(in: joined, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let raw = ns.substring(with: match.range(at: 1))
                .replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: "，", with: "")
                .replacingOccurrences(of: " ", with: "")
            if let value = Int(raw), (0...99_999).contains(value) { return value }
        }
        return nil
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
