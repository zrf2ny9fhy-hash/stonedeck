import Foundation

/// 卡组版本组（D3 卡组版本合并）。
///
/// Firestone 允许把「同一副牌的不同版本」（例如改了一张牌）合并统计。
/// 这里不修改任何历史记录：历史 `MatchRecord.deckKey` 仍保留原始卡组身份，
/// 查询时把组内所有成员的 `key` 一并纳入统计；拆分后自动恢复各自独立统计。
public struct DeckVariantMember: Codable, Hashable, Sendable {
    /// 原始卡组身份：`blizzard:<deckID>` / `deck:<uuid>` / `learned:<...>` 等。
    public let key: String
    /// 记录时的卡组名，用于旧历史（没有 `deckKey`）按名称兜底匹配。
    public let name: String

    public init(key: String, name: String) {
        self.key = key
        self.name = name
    }
}

public struct DeckVariantGroup: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var members: [DeckVariantMember]
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, members: [DeckVariantMember], createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.members = members
        self.createdAt = createdAt
    }

    public var keys: [String] { members.map(\.key) }
    public var names: [String] { Array(Set(members.map(\.name))).sorted() }
    public func contains(key: String) -> Bool { members.contains { $0.key == key } }
}

/// 针对某个卡组的合并解析结果。
public struct DeckVariantResolution: Equatable, Sendable {
    /// 参与统计的卡组身份（未分组时只有自己）。
    public let keys: Set<String>
    /// 旧历史（`deckKey == nil`）按名字兜底时允许匹配的卡组名。
    public let legacyNames: Set<String>
    /// 所在版本组；未分组为 nil。
    public let group: DeckVariantGroup?
}

public enum DeckVariantResolver {
    /// 找到包含该 key 的版本组。
    public static func group(containing key: String, in groups: [DeckVariantGroup]) -> DeckVariantGroup? {
        groups.first { $0.contains(key: key) }
    }

    /// 查询用：把某个卡组解析为「可能包含多个版本」的 key / 旧名称集合。
    public static func resolution(forKey key: String, name: String, groups: [DeckVariantGroup]) -> DeckVariantResolution {
        if let group = group(containing: key, in: groups) {
            return DeckVariantResolution(
                keys: Set(group.keys),
                legacyNames: Set(group.names),
                group: group
            )
        }
        return DeckVariantResolution(keys: [key], legacyNames: [name], group: nil)
    }
}

/// 版本组的增删改（纯函数，便于测试与撤销）。
public enum DeckVariantGroups {
    /// 合并若干版本为一个组：新组包含这些 key；若某个 key 原本属于别的组，
    /// 会从旧组移出（旧组不足 2 个版本时自动解散），保证同一 key 不同时属于多个组。
    /// 返回更新后的组列表与新组。
    @discardableResult
    public static func merge(
        members: [DeckVariantMember],
        groupName: String,
        into groups: [DeckVariantGroup],
        now: Date = Date()
    ) -> (groups: [DeckVariantGroup], group: DeckVariantGroup?) {
        // 按 key 去重，保留先出现的名字
        var seen = Set<String>()
        var unique: [DeckVariantMember] = []
        for m in members where !seen.contains(m.key) {
            seen.insert(m.key)
            unique.append(m)
        }
        guard unique.count >= 2 else { return (groups, nil) }
        let mergedKeys = Set(unique.map(\.key))
        var updated: [DeckVariantGroup] = []
        for var g in groups {
            g.members.removeAll { mergedKeys.contains($0.key) }
            if g.members.count >= 2 { updated.append(g) }
        }
        let trimmed = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = unique.map(\.name).first ?? "合并卡组"
        let group = DeckVariantGroup(name: trimmed.isEmpty ? fallbackName : trimmed, members: unique, createdAt: now)
        updated.append(group)
        return (updated, group)
    }

    /// 拆分整个版本组：所有成员恢复独立统计。
    public static func split(groupID: UUID, from groups: [DeckVariantGroup]) -> [DeckVariantGroup] {
        groups.filter { $0.id != groupID }
    }

    /// 把单个版本从组里移除；组里不足 2 个版本时自动解散。
    public static func remove(key: String, from groups: [DeckVariantGroup]) -> [DeckVariantGroup] {
        var out: [DeckVariantGroup] = []
        for var g in groups {
            if !g.contains(key: key) { out.append(g); continue }
            g.members.removeAll { $0.key == key }
            if g.members.count >= 2 { out.append(g) }
        }
        return out
    }

    /// 重命名版本组。
    public static func rename(groupID: UUID, to name: String, in groups: [DeckVariantGroup]) -> [DeckVariantGroup] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return groups }
        return groups.map { g in
            guard g.id == groupID else { return g }
            var copy = g
            copy.name = trimmed
            return copy
        }
    }
}

/// 版本组的本地持久化（带 schemaVersion 信封）。
public enum DeckVariantGroupStore {
    public struct Envelope: Codable {
        public let schemaVersion: Int
        public let groups: [DeckVariantGroup]
        public init(schemaVersion: Int = 1, groups: [DeckVariantGroup]) {
            self.schemaVersion = schemaVersion
            self.groups = groups
        }
    }

    public static func load(from url: URL) -> [DeckVariantGroup] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let env = try? decoder.decode(Envelope.self, from: data) {
            return sanitize(env.groups)
        }
        if let groups = try? decoder.decode([DeckVariantGroup].self, from: data) {
            return sanitize(groups)
        }
        return []
    }

    public static func save(_ groups: [DeckVariantGroup], to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(Envelope(groups: sanitize(groups)))
        try data.write(to: url, options: .atomic)
    }

    /// 读入时做防呆：同一 key 只能在一个组里、组至少 2 个成员、空名修正。
    public static func sanitize(_ groups: [DeckVariantGroup]) -> [DeckVariantGroup] {
        var claimed = Set<String>()
        var out: [DeckVariantGroup] = []
        for g in groups {
            var g = g
            if g.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                g.name = g.members.first?.name ?? "合并卡组"
            }
            g.members = g.members.filter { m in
                guard !claimed.contains(m.key) else { return false }
                claimed.insert(m.key)
                return true
            }
            if g.members.count >= 2 { out.append(g) }
        }
        return out
    }
}
