import Foundation

public struct TraceEvent: Codable, Sendable {
    public enum Source: String, Codable, Sendable { case power, arena, decks, marker, recognition }
    public let source: Source
    public var recorded = Date()
    public var uptime = ProcessInfo.processInfo.systemUptime
    public var lines: [String]?
    public var reset = false
    public var expected: [String:String]?
    public var display: [String:String]?
    public var note: String?
    public var image: String?
    public var accountHi: Int?
    public var accountLo: Int?

    public init(_ source: Source, lines: [String]? = nil, reset: Bool = false) {
        self.source = source
        self.lines = lines
        self.reset = reset
    }

    public static func summary(_ game: GameSnapshot) -> [String:String] {
        ["阶段": game.phase.rawValue, "模式": game.mode.rawValue, "回合": String(game.turn),
         "结果": game.result.rawValue, "我方牌库": String(game.local.deckCount),
         "对手牌库": String(game.opponent.deckCount), "手牌": String(game.hand.count),
         "剩余牌": game.remainingDeck.map { $0.cardID + "*" + String($0.count) }.sorted().joined(separator: ",")]
    }

    public static func summary(_ arena: ArenaDraftSnapshot) -> [String:String] {
        ["套牌": arena.deckID ?? "", "阶段": arena.phase.rawValue,
         "牌表": arena.cards.sorted().joined(separator: ","), "重选": arena.redraftPicks.sorted().joined(separator: ",")]
    }

    public static func summary(_ decks: DecksLogUpdate) -> [String:String] {
        ["开始": decks.startedDeck?.code ?? "", "编辑": decks.finishedEditingDeck?.code ?? "",
         "收藏数": String(decks.collectionDecks.count)]
    }
}

public struct TraceReport: Sendable {
    public var checked = 0, differences = 0, skipped = 0, markers = 0
    public var firstDifference: String?
    public init() {}

    public mutating func replay(_ file: URL) throws {
        let power = PowerLogParser(), arena = ArenaLogParser(), decks = DecksLogParser()
        var ready = false
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        let decoder = JSONDecoder()
        for (index, line) in data.split(separator: 10).enumerated() {
            let e = try decoder.decode(TraceEvent.self, from: line)
            let lines = e.lines ?? []
            if !e.reset, e.lines == nil, e.source != .marker, e.source != .recognition { skipped += 1; continue }
            var actual: [String:String] = [:]
            switch e.source {
            case .marker: markers += 1; continue
            case .recognition: continue
            case .power:
                if e.reset { power.reset(); ready = false; continue }
                if lines.contains(where: { $0.contains("CREATE_GAME") }) { ready = true }
                guard ready else { skipped += 1; continue }
                power.setPreferredLocalAccount(hi: e.accountHi, lo: e.accountLo)
                power.feed(lines)
                if e.expected != nil, let game = power.snapshot() { actual = TraceEvent.summary(game) }
            case .arena:
                if e.reset { arena.reconnect(); continue }
                arena.feed(lines)
                actual = TraceEvent.summary(arena.finishBatch(at: e.uptime))
            case .decks:
                if e.reset { decks.resetStream(); continue }
                let update = decks.feed(lines)
                if let edit = update.finishedEditingDeck { _ = arena.receiveEdit(edit, at: e.uptime) }
                if update.startedKind == .arena, let deck = update.startedDeck { arena.confirm(deck) }
                actual = TraceEvent.summary(update)
            }
            guard let expected = e.expected else { skipped += 1; continue }
            checked += 1
            if actual != expected {
                differences += 1
                if firstDifference == nil {
                    let key = Set(actual.keys).union(expected.keys).sorted().first { actual[$0] != expected[$0] } ?? "未知"
                    firstDifference = "\(file.lastPathComponent) 第 \(index + 1) 批 \(key) · 原值 \(expected[key] ?? "空") → 当前 \(actual[key] ?? "空")"
                }
            }
        }
    }
}

/// 调用者在独立串行队列访问。每次启动新建会话，按会话整体轮转。
public final class TraceStore: @unchecked Sendable {
    private let lock = NSRecursiveLock()
    public let root: URL
    private let fm = FileManager.default
    private var session = UUID().uuidString
    private var sessionDay = Date()
    public init(root: URL) { self.root = root }
    private func files() throws -> [URL] {
        guard fm.fileExists(atPath: root.path) else { return [] }
        return try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey,.contentModificationDateKey])
            .filter { ["jsonl","png"].contains($0.pathExtension) }
    }
    public func rotate() {
        lock.lock(); defer { lock.unlock() }
        session = UUID().uuidString
        sessionDay = Date()
    }
    public func append(_ event: TraceEvent, png: Data? = nil) throws {
        lock.lock(); defer { lock.unlock() }

        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if !Calendar.current.isDateInToday(sessionDay) { rotate() }
        var copy = event
        let log = root.appendingPathComponent(session + ".jsonl")
        if let png {
            let name = session + "_" + UUID().uuidString + ".png"
            try png.write(to: root.appendingPathComponent(name), options: .atomic)
            copy.image = name
        }
        var bytes = try JSONEncoder().encode(copy)
        bytes.append(10)
        if !fm.fileExists(atPath: log.path) { try bytes.write(to: log, options: .atomic) }
        else {
            let handle = try FileHandle(forWritingTo: log)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: bytes)
        }
    }
    @discardableResult public func prune(days: Int, limit: Int) throws -> Int {
        lock.lock(); defer { lock.unlock() }

        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let groups = Dictionary(grouping: try files()) { $0.deletingPathExtension().lastPathComponent.components(separatedBy: "_")[0] }
        var totals: [(String,Date,Int)] = []
        for (key, paths) in groups {
            var newest = Date.distantPast, size = 0
            for path in paths {
                let values = try path.resourceValues(forKeys: [.contentModificationDateKey,.fileSizeKey])
                newest = max(newest, values.contentModificationDate ?? .distantPast)
                size += values.fileSize ?? 0
            }
            totals.append((key,newest,size))
        }
        var used = 0
        for (key, date, size) in totals.sorted(by: { $0.1 > $1.1 }) {
            if date < cutoff || used + size > limit {
                for path in groups[key] ?? [] { try fm.removeItem(at: path) }
                if key == session { rotate() }
            } else {
                used += size
                if key == session && size >= min(32_000_000, limit / 2) { rotate() }
            }
        }
        return used
    }
    public func export(to target: URL) throws {
        lock.lock(); defer { lock.unlock() }

        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? FileManager.default.removeItem(at: temp) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = ["-c","-k","--norsrc","--keepParent",root.path,temp.path]
        try task.run(); task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        try Data(contentsOf: temp, options: .mappedIfSafe).write(to: target, options: .atomic)
    }
    public func clear() throws {
        lock.lock(); defer { lock.unlock() }

        rotate()
        for file in try files() { try fm.removeItem(at: file) }
    }
    public func run() throws -> TraceReport {
        lock.lock(); defer { lock.unlock() }

        var result = TraceReport()
        for file in try files().filter({ $0.pathExtension == "jsonl" }).sorted(by: { $0.path < $1.path }) {
            try result.replay(file)
        }
        return result
    }
}
