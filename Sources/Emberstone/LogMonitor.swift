import Foundation
import EmberstoneCore

enum LogStatus: Equatable {
    case idle
    case waitingForLog
    case waitingForGame
    case tracking
    case demo

    var title: String {
        switch self {
        case .idle: return "未启动"
        case .waitingForLog: return "未找到日志"
        case .waitingForGame: return "等待开局"
        case .tracking: return "实时追踪中"
        case .demo: return "演示对局"
        }
    }
}

/// 轮询并增量读取 Power.log。支持自动发现最新的会话日志、文件截断/重启以及自定义来源（演示文件）。
final class LogMonitor {
    enum Kind {
        case power
        case decks
        case arena

        var fileName: String {
            switch self {
            case .power: return "Power.log"
            case .decks: return "Decks.log"
            case .arena: return "Arena.log"
            }
        }
    }

    enum Source: Equatable {
        case auto(logsDirectory: URL?)
        case file(URL, isDemo: Bool)
    }

    var onLines: (([String]) -> Void)?
    /// 当前监听的日志 URL 发生变化（包括切换到 nil）；用于传入会话日期。
    var onSourceURL: ((URL?) -> Void)?
    var onReset: (() -> Void)?
    var onStatus: ((LogStatus, String?) -> Void)?

    private let queue = DispatchQueue(label: "com.emberstone.logmonitor", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var source: Source = .auto(logsDirectory: nil)
    private var currentURL: URL?
    private var offset: UInt64 = 0
    private var remainder = Data()
    /// 文件开头内容指纹：炉石 Power.log 达到 10MB 会在原路径截断重写，
    /// 只看 size < offset 可能错过，用头部变化兜底识别。
    private var headerFingerprint: Data?
    private var hasGameContent = false
    private var lastReportedStatus: LogStatus?
    private var lastReportedPath: String?
    private let kind: Kind

    init(kind: Kind = .power) {
        self.kind = kind
    }

    func start() {
        queue.async { [weak self] in
            guard let self, self.timer == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: self.queue)
            t.schedule(deadline: .now() + 0.05, repeating: .milliseconds(220), leeway: .milliseconds(40))
            t.setEventHandler { [weak self] in self?.tick() }
            self.timer = t
            t.resume()
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    func setSource(_ newSource: Source) {
        queue.async { [weak self] in
            guard let self else { return }
            self.source = newSource
            self.currentURL = nil          // 强制下一次 tick 重新解析并触发 onReset
            self.offset = 0
            self.remainder = Data()
            self.headerFingerprint = nil
            self.hasGameContent = false
            self.tick()
        }
    }

    func rescan() {
        queue.async { [weak self] in
            guard let self else { return }
            self.currentURL = nil
            self.offset = 0
            self.remainder = Data()
            self.headerFingerprint = nil
            self.hasGameContent = false
            self.tick()
        }
    }

    // MARK: - Polling (runs on `queue`)

    private func tick() {
        let isDemo: Bool
        let url: URL?
        switch source {
        case .auto(let dir):
            isDemo = false
            url = LogLocator.findNewestLog(named: kind.fileName, in: dir ?? LogLocator.defaultLogsDirectory)
        case .file(let u, let demo):
            isDemo = demo
            url = FileManager.default.fileExists(atPath: u.path) ? u : nil
        }

        if url != currentURL {
            currentURL = url
            offset = 0
            remainder = Data()
            headerFingerprint = nil
            hasGameContent = false
            DispatchQueue.main.async { [weak self] in
                self?.onSourceURL?(url)
                self?.onReset?()
            }
        }

        guard let url else {
            report(status: isDemo ? .demo : .waitingForLog, path: nil)
            return
        }

        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let sizeNumber = attrs[.size] as? NSNumber else {
            report(status: isDemo ? .demo : .waitingForGame, path: url.path)
            return
        }
        let size = sizeNumber.uint64Value

        if size < offset {
            // 文件被截断或重写（例如炉石重启、演示重播）
            offset = 0
            remainder = Data()
            headerFingerprint = nil
            hasGameContent = false
            DispatchQueue.main.async { [weak self] in self?.onReset?() }
        }

        // 头部内容变化说明同一个路径被截断后重新写入；即使下次轮询时文件又变大了也要重置。
        if size > 0, let probe = try? FileHandle(forReadingFrom: url) {
            defer { try? probe.close() }
            let header = (try? probe.read(upToCount: 1024)) ?? Data()
            if !header.isEmpty {
                if let previous = headerFingerprint {
                    if header.starts(with: previous) {
                        if header.count > previous.count { headerFingerprint = header }
                    } else {
                        offset = 0
                        remainder = Data()
                        hasGameContent = false
                        headerFingerprint = header
                        DispatchQueue.main.async { [weak self] in self?.onReset?() }
                    }
                } else {
                    headerFingerprint = header
                }
            }
        }

        if size > offset {
            if let handle = try? FileHandle(forReadingFrom: url) {
                defer { try? handle.close() }
                do {
                    try handle.seek(toOffset: offset)
                    // 每次最多读取 2MB，避免一次性占用过多内存
                    let data = try handle.read(upToCount: 2 * 1024 * 1024) ?? Data()
                    if !data.isEmpty {
                        offset += UInt64(data.count)
                        consume(data)
                    }
                } catch {
                    // 文件可能正在被替换，下一轮再试
                }
            }
        }

        let status: LogStatus
        if isDemo {
            status = .demo
        } else if hasGameContent {
            status = .tracking
        } else {
            status = .waitingForGame
        }
        report(status: status, path: url.path)
    }

    private func consume(_ data: Data) {
        remainder.append(data)
        var lines: [String] = []
        var start = remainder.startIndex
        var idx = remainder.startIndex
        while idx < remainder.endIndex {
            if remainder[idx] == 0x0A {
                let slice = remainder[start..<idx]
                if let line = String(data: slice, encoding: .utf8) {
                    lines.append(line)
                } else {
                    lines.append(String(decoding: slice, as: UTF8.self))
                }
                start = remainder.index(after: idx)
            }
            idx = remainder.index(after: idx)
        }
        if start > remainder.startIndex {
            remainder.removeSubrange(remainder.startIndex..<start)
        }
        // 防御极端长行
        if remainder.count > 2_000_000 {
            remainder.removeAll(keepingCapacity: true)
        }
        if !lines.isEmpty {
            let truncated = lines.contains { $0.contains("Truncating log, which has reached the size limit") }
            if !hasGameContent, lines.contains(where: { $0.contains("CREATE_GAME") }) {
                hasGameContent = true
            }
            DispatchQueue.main.async { [weak self] in
                self?.onLines?(lines)
                if truncated { self?.onReset?() }
            }
        }
    }

    private func report(status: LogStatus, path: String?) {
        if status == lastReportedStatus && path == lastReportedPath { return }
        lastReportedStatus = status
        lastReportedPath = path
        DispatchQueue.main.async { [weak self] in self?.onStatus?(status, path) }
    }
}
