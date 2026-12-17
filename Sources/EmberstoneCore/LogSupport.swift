import Foundation
import AppKit

/// 负责在炉石安装目录的 Logs 下寻找最新的 Power.log（每次启动游戏会生成新的会话目录）。
public enum LogLocator {
    public static var defaultLogsDirectory: URL {
        URL(fileURLWithPath: "/Applications/Hearthstone/Logs", isDirectory: true)
    }

    public static var defaultPowerLogURL: URL {
        defaultLogsDirectory.appendingPathComponent("Power.log")
    }

    public static var defaultDecksLogURL: URL {
        defaultLogsDirectory.appendingPathComponent("Decks.log")
    }

    /// 当前会话的 Power.log。
    /// 炉石每次启动都会在 Logs 下新建会话目录（`Hearthstone_yyyy_MM_dd_HH_mm_ss`，按名字排序即按时间排序）：
    /// - 只认**最新会话目录**里的 `Power.log`；该会话还没写出 `Power.log`（刚启动 / 尚未进入对局 / 本次启动没读到 log.config）
    ///   时返回 nil 等待新开局，而不是沿用上一个会话残留的旧对局；
    /// - 没有会话目录结构（例如手动指定的自定义目录把 `Power.log` 直接放在顶层）时，退回到递归查找最新修改的 `Power.log`。
    public static func findNewestPowerLog(in logsDirectory: URL = defaultLogsDirectory) -> URL? {
        findNewestLog(named: "Power.log", in: logsDirectory)
    }

    /// 当前会话的 Decks.log（炉石自身的收藏卡组 / 开始匹配时使用的卡组）。
    public static func findNewestDecksLog(in logsDirectory: URL = defaultLogsDirectory) -> URL? {
        findNewestLog(named: "Decks.log", in: logsDirectory)
    }

    /// 查找最新会话目录下的指定日志。只认最新会话目录；该会话没有这个日志时返回 nil。
    public static func findNewestLog(named fileName: String, in logsDirectory: URL = defaultLogsDirectory) -> URL? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: logsDirectory.path, isDirectory: &isDir), isDir.boolValue else { return nil }

        let sessions = sessionDirectories(in: logsDirectory).filter { $0.lastPathComponent.lowercased().hasPrefix("hearthstone_") }
        if let newest = sessions.first {
            let candidate = newest.appendingPathComponent(fileName)
            var fileIsDir: ObjCBool = false
            if fm.fileExists(atPath: candidate.path, isDirectory: &fileIsDir), !fileIsDir.boolValue {
                return candidate
            }
            return nil
        }

        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .nameKey]
        guard let enumerator = fm.enumerator(at: logsDirectory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles], errorHandler: { _, _ in true }) else {
            return nil
        }
        var best: (url: URL, date: Date)?
        for case let url as URL in enumerator {
            guard url.lastPathComponent.lowercased() == fileName.lowercased() else { continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile == true else { continue }
            let date = values?.contentModificationDate ?? Date.distantPast
            if best == nil || date > best!.date {
                best = (url, date)
            }
        }
        return best?.url
    }

    /// 直接子目录（会话目录）列表，按名称倒序。
    public static func sessionDirectories(in logsDirectory: URL = defaultLogsDirectory) -> [URL] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: logsDirectory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// 从 `Hearthstone_yyyy_MM_dd_HH_mm_ss` 会话目录读取会话开始时间（本地时区）。
    public static func sessionStartDate(for logURL: URL) -> Date? {
        let name = logURL.deletingLastPathComponent().lastPathComponent
        let prefix = "hearthstone_"
        guard name.lowercased().hasPrefix(prefix) else { return nil }
        let stamp = String(name.dropFirst(prefix.count))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy_MM_dd_HH_mm_ss"
        return formatter.date(from: stamp)
    }
}

/// 管理 macOS 版炉石的 log.config（~/Library/Preferences/Blizzard/Hearthstone/log.config）。
public enum LogConfigManager {
    public static var defaultConfigURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Preferences/Blizzard/Hearthstone/log.config")
    }

    public static let powerSection: [(key: String, value: String)] = [
        ("LogLevel", "1"),
        ("FilePrinting", "true"),
        ("ConsolePrinting", "false"),
        ("ScreenPrinting", "false"),
        ("Verbose", "true"),
    ]

    public static let decksSection: [(key: String, value: String)] = powerSection
    public static let arenaSection: [(key: String, value: String)] = powerSection

    public static func isEnabled(configURL: URL = defaultConfigURL) -> Bool {
        isPowerEnabled(configURL: configURL) && isDecksEnabled(configURL: configURL)
            && isArenaEnabled(configURL: configURL)
    }

    public static func isPowerEnabled(configURL: URL = defaultConfigURL) -> Bool {
        isSectionEnabled(named: "Power", configURL: configURL)
    }

    public static func isDecksEnabled(configURL: URL = defaultConfigURL) -> Bool {
        isSectionEnabled(named: "Decks", configURL: configURL)
    }

    public static func isArenaEnabled(configURL: URL = defaultConfigURL) -> Bool {
        isSectionEnabled(named: "Arena", configURL: configURL)
    }

    private static func isSectionEnabled(named name: String, configURL: URL) -> Bool {
        guard let content = try? String(contentsOf: configURL, encoding: .utf8) else { return false }
        let sections = parseSections(content)
        guard let section = sections.first(where: { $0.name.lowercased() == name.lowercased() }) else { return false }
        let kvs = keyValues(section)
        let level = Int(kvs["loglevel"] ?? "") ?? 0
        let filePrinting = (kvs["fileprinting"] ?? "").lowercased() == "true" || (kvs["fileprinting"] ?? "") == "1"
        return level >= 1 && filePrinting
    }

    /// 读取现有内容并合并：确保 [Power] 与 [Decks] 段包含所需键值，保留其他段与其他设置不变。
    public static func mergedContent(existing: String?) -> String {
        var sections: [Section] = existing.map { parseSections($0) } ?? []
        mergeSection(name: "Power", managed: powerSection, into: &sections)
        mergeSection(name: "Decks", managed: decksSection, into: &sections)
        mergeSection(name: "Arena", managed: arenaSection, into: &sections)
        return renderSections(sections)
    }

    /// 合并炉石安装目录的 client.config：解除 10MB 日志大小上限。
    public static func clientMergedContent(existing: String?) -> String {
        var sections: [Section] = existing.map { parseSections($0) } ?? []
        mergeSection(name: "Log", managed: [("FileSizeLimit.Int", "-1")], into: &sections)
        return renderSections(sections)
    }

    private static func renderSections(_ sections: [Section]) -> String {
        // 重建文本
        var outParts: [String] = []
        for section in sections {
            // 把段首/段尾的空行剥掉，段与段之间固定用一个空行分隔。
            // 否则反复调用 enable() 会把空行越堆越多（写入后再读回会被判定为“又改了配置”）。
            var lines = section.lines
            while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
            while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            var part = "[\(section.name)]"
            if !lines.isEmpty { part += "\n" + lines.joined(separator: "\n") }
            outParts.append(part)
        }
        var result = outParts.joined(separator: "\n\n")
        if !result.hasSuffix("\n") { result += "\n" }
        return result
    }

    public static var clientConfigCandidates: [URL] {
        var urls: [URL] = []
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "unity.Blizzard Entertainment.Hearthstone") {
            urls.append(appURL.deletingLastPathComponent().appendingPathComponent("client.config"))
        }
        urls.append(URL(fileURLWithPath: "/Applications/Hearthstone/client.config"))
        urls.append(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications/Hearthstone/client.config"))
        var seen = Set<String>()
        return urls.filter { seen.insert($0.path).inserted }
    }

    public static var clientConfigURL: URL? {
        clientConfigCandidates.first { FileManager.default.fileExists(atPath: $0.deletingLastPathComponent().path) }
    }

    public static func isClientLogSizeLimitEnabled(url: URL) -> Bool {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return false }
        let sections = parseSections(content)
        guard let section = sections.first(where: { $0.name.lowercased() == "log" }) else { return false }
        return (keyValues(section)["filesizelimit.int"] ?? "") == "-1"
    }

    /// 在炉石安装目录的 client.config 里写入 [Log] FileSizeLimit.Int=-1；
    /// 保留其它设置和备份。返回 nil 表示没有找到炉石安装目录。
    @discardableResult
    public static func ensureClientLogSizeLimit() throws -> (url: URL, changed: Bool)? {
        guard let url = clientConfigURL else { return nil }
        let fm = FileManager.default
        let existing = try? String(contentsOf: url, encoding: .utf8)
        let merged = clientMergedContent(existing: existing)
        if let existing, existing == merged, fm.fileExists(atPath: url.path) {
            return (url, false)
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let backupURL = url.deletingLastPathComponent().appendingPathComponent("client.config.emberstone-backup")
        if let existing, !fm.fileExists(atPath: backupURL.path) {
            try? existing.write(to: backupURL, atomically: true, encoding: .utf8)
        }
        try merged.write(to: url, atomically: true, encoding: .utf8)
        return (url, true)
    }

    private static func mergeSection(
        name: String,
        managed: [(key: String, value: String)],
        into sections: inout [Section]
    ) {
        if let idx = sections.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
            var section = sections[idx]
            var newLines: [String] = []
            var applied = Set<String>()
            // 保留注释与未知键，覆盖我们管理的键
            for line in section.lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix(";") || trimmed.hasPrefix("#") {
                    newLines.append(line)
                    continue
                }
                let key = trimmed.components(separatedBy: CharacterSet(charactersIn: "=")).first?.trimmingCharacters(in: .whitespaces) ?? ""
                if let item = managed.first(where: { $0.key.lowercased() == key.lowercased() }) {
                    if !applied.contains(item.key.lowercased()) {
                        newLines.append("\(item.key)=\(item.value)")
                        applied.insert(item.key.lowercased())
                    }
                } else {
                    newLines.append(line)
                }
            }
            for item in managed where !applied.contains(item.key.lowercased()) {
                newLines.append("\(item.key)=\(item.value)")
            }
            section.lines = newLines
            sections[idx] = section
        } else {
            sections.append(Section(name: name, lines: managed.map { "\($0.key)=\($0.value)" }))
        }
    }

    /// 写入 log.config。返回是否修改了文件；若已有备份不会覆盖旧备份。
    @discardableResult
    public static func enable(configURL: URL = defaultConfigURL) throws -> Bool {
        let fm = FileManager.default
        let existing = (try? String(contentsOf: configURL, encoding: .utf8))
        let merged = mergedContent(existing: existing)
        if let existing, existing == merged, fm.fileExists(atPath: configURL.path) {
            return false
        }
        try fm.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let backupURL = configURL.deletingLastPathComponent().appendingPathComponent("log.config.emberstone-backup")
        if let existing, !fm.fileExists(atPath: backupURL.path) {
            try? existing.write(to: backupURL, atomically: true, encoding: .utf8)
        }
        try merged.write(to: configURL, atomically: true, encoding: .utf8)
        return true
    }

    // MARK: - INI helpers

    struct Section {
        var name: String
        var lines: [String]
    }

    static func parseSections(_ content: String) -> [Section] {
        var sections: [Section] = []
        var current: Section?
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") && line.hasSuffix("]") && line.count >= 3 {
                if let c = current { sections.append(c) }
                let name = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                current = Section(name: name, lines: [])
            } else {
                if current == nil { current = Section(name: "", lines: []) }
                current?.lines.append(rawLine)
            }
        }
        if let c = current { sections.append(c) }
        // 丢弃完全空的无名段
        return sections.filter { !($0.name.isEmpty && $0.lines.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }) }
    }

    static func keyValues(_ section: Section) -> [String: String] {
        var out: [String: String] = [:]
        for line in section.lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix(";"), !trimmed.hasPrefix("#") else { continue }
            let parts = trimmed.components(separatedBy: CharacterSet(charactersIn: "="))
            guard parts.count >= 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts.dropFirst().joined(separator: "=").trimmingCharacters(in: .whitespaces)
            out[key] = value
        }
        return out
    }
}
