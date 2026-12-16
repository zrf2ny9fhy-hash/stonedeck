import Foundation

/// 标准模式系列白名单：用于在**标准模式**下筛选衍生牌 / 生成来源（隐藏狂野专属牌）。
///
/// 炉石每年 4 月左右轮换标准系列，所以这里不是写死在代码里的唯一来源：
/// - 默认值随 App 版本更新（`defaultSets`）；
/// - 也可在 `~/Library/Application Support/Emberstone/cards/standard_sets.json` 里覆盖：
///   ```json
///   { "sets": ["CORE", "EVENT", "EMERALD_DREAM", "…"] }
///   ```
///   卡牌库更新 / 重新载入时会一并重新读取该文件，不需要重新编译。
public enum StandardRotation {
    /// 2026 年 12 月赛季的标准系列（核心系列 + 活动牌 + 2025 标准年扩展/迷你系列 + 2026 年新扩展）
    public static let defaultSets: Set<String> = [
        "CORE", "EVENT",
        "EMERALD_DREAM", "THE_LOST_CITY", "WONDERS",
        "TIME_TRAVEL", "CATACLYSM",
        "ESCAPEFROM_VIOLET_HOLD", "BE",
    ]

    public static var overrideFileURL: URL { CardDB.overrideDirectory.appendingPathComponent("standard_sets.json") }

    /// 读取标准系列白名单：存在且合法的覆盖文件优先生效，否则用内置默认值。
    public static func loadSets(from url: URL? = nil) -> Set<String> {
        let target = url ?? overrideFileURL
        guard let data = try? Data(contentsOf: target),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = obj["sets"] as? [String] else { return defaultSets }
        let sets = Set(raw.map { $0.uppercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        return sets.isEmpty ? defaultSets : sets
    }

    public static func isStandard(set: String?, in sets: Set<String>) -> Bool {
        guard let set, !set.isEmpty else { return false }
        return sets.contains(set.uppercased())
    }
}
