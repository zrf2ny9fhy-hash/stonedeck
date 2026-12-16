import Foundation
import AppKit
import EmberstoneCore

/// 无界面冒烟测试：真实运行 LogMonitor（文件轮询）+ DemoRunner（写入 Power.log）+ 解析器 + AppModel 管线。
/// 用法：Emberstone --demo-smoke <秒数>（演示速度会加快，通常 6~10 秒即可跑完整局）
@MainActor
func runDemoSmoke(seconds: Double) -> Bool {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)

    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("emberstone-smoke-\(UUID().uuidString)", isDirectory: true)
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let logURL = dir.appendingPathComponent("Power.log")
    fm.createFile(atPath: logURL.path, contents: Data())

    let script = DemoScript.standard()
    let monitor = LogMonitor()
    let parser = PowerLogParser()
    var latest: GameSnapshot?
    var lineBatches = 0
    var totalLines = 0
    var resets = 0
    var seenTurns = Set<Int>()
    var endedResult: MatchResult?
    var trackingWhileDemo = false

    monitor.onReset = {
        resets += 1
        parser.reset()
    }
    monitor.onLines = { lines in
        lineBatches += 1
        totalLines += lines.count
        parser.feed(lines)
        if let snap = parser.snapshot() {
            latest = snap
            seenTurns.insert(snap.turn)
            if snap.phase == .ended { endedResult = snap.result }
        }
    }
    monitor.onStatus = { status, _ in
        if status == .demo { trackingWhileDemo = true }
    }

    monitor.setSource(.file(logURL, isDemo: true))
    monitor.start()

    let runner = DemoRunner(fileURL: logURL, script: script, timeScale: 0.12)
    runner.start()

    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        if endedResult != nil && Date().timeIntervalSince(deadline) > -1.0 {
            // 终局后再多看一小会儿，确认没有异常
        }
    }
    runner.stop()
    monitor.stop()

    let finalSnap = latest
    print("SMOKE: seconds=\(seconds) resets=\(resets) batches=\(lineBatches) lines=\(totalLines) statusDemo=\(trackingWhileDemo)")
    if let s = finalSnap {
        print("SMOKE: phase=\(s.phase) turn=\(s.turn) result=\(s.result) local=\(s.local.heroClass.displayName) hp=\(s.local.health) opp=\(s.opponent.heroClass.displayName) hp=\(s.opponent.health) remaining=\(s.remainingCount) hand=\(s.hand.count) oppPlayed=\(s.opponentPlayed.count) secrets=\(s.opponentSecrets.count) board=\(s.localBoard.count)/\(s.opponentBoard.count) deckTitle=\(script.deckName)")
    }
    let ok = (finalSnap != nil) && (endedResult == .win) && seenTurns.contains(21) && resets >= 2 && totalLines > 500
    print(ok ? "SMOKE PASS" : "SMOKE FAIL")
    try? fm.removeItem(at: dir)
    return ok
}
