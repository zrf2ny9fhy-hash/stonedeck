import AppKit
import CoreGraphics
import Foundation
import ImageIO
import EmberstoneCore

@main
struct EmberstoneMain {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--resize-smoke") { PanelResizeHandleView.smokeTest(); exit(0) }

        if arguments.contains("--rune-smoke") {
            for kind in RuneKind.allCases {
                guard let url = RuneIconArtwork.url(for: kind),
                      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else {
                    print("Missing rune: \(kind.rawValue)")
                    exit(2)
                }
            }
            print("RUNE SMOKE PASS")
            exit(0)
        }
        if arguments.contains("--arena-debug") {
            let model = AppModel(preview: true)
            let runs = ArenaRunBuilder.build(from: model.history)
            print("ARENA DEBUG: runs=\(runs.count) decksSaved=\(model.arenaDecks.keys.sorted())")
            for run in runs {
                let matches = model.arenaRunMatches(run)
                let stats = model.arenaRunStats(run)
                let deck = model.arenaRunDeck(run)
                print("RUN \(run.heroClassRaw) \(run.recordText) id=\(run.id) deckKey=\(run.deckKey ?? "nil") matches=\(matches.count) deckCards=\(deck?.cards.reduce(0) { $0 + $1.count } ?? 0) winRate=\(stats.winRateText) matchups=\(stats.matchups.map { "\($0.heroClass.rawValue):\($0.wins)-\($0.losses)" })")
            }
            exit(0)
        }
        if arguments.contains("--rank-debug") {
            let model = AppModel(preview: true)
            print("RANK DEBUG: records=\(model.history.count) modeFilter=\(model.historyModeFilter) bracket=\(String(describing: model.currentRankBracket)) pos=\(String(describing: model.currentRankPosition))")
            for bracket in RankBracket.ordered {
                let stats = model.rankClassStats(in: bracket)
                guard !stats.isEmpty else { continue }
                print("BRACKET \(bracket.rawValue): classes=\(stats.map { "\($0.heroClass.rawValue):\($0.games)" })")
                for c in stats {
                    let r = model.rankClassDeckStats(heroClass: c.heroClass, bracket: bracket)
                    print("  CLASS \(c.heroClass.rawValue) total=\(r.total) decks=\(r.decks.map { "\($0.deckName)[\($0.id):\($0.games)]" })")
                }
            }
            exit(0)
        }
        if arguments.contains("--rank-capture") {
            // 调试：直接走应用内的 ScreenCaptureKit 抓炉石窗口并识别段位。
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                let guess = await RankMedalCamera.captureAndRecognize()
                if let g = guess {
                    print("RANK CAPTURE: \(g.position.title) (\(g.position.bracket.title)) digitConf=\(String(format: "%.3f", g.digitConfidence)) leagueConf=\(String(format: "%.2f", g.leagueConfidence))")
                } else {
                    print("RANK CAPTURE: nil")
                }
                exit(0)
            }
            RunLoop.main.run()
        }
        if let index = arguments.firstIndex(of: "--rank-probe"), index + 1 < arguments.count {
            // 调试：对一张炉石窗口截图（PNG）运行屏幕段位识别，打印结果。
            let path = arguments[index + 1]
            if let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
               let image = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                let w = image.width, h = image.height
                var buf = [UInt8](repeating: 0, count: w * h * 4)
                let cs = CGColorSpaceCreateDeviceRGB()
                if let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                    print("RANK PROBE \(w)x\(h): " + RankMedalRecognizer.describe(rgba: buf, width: w, height: h))
                }
            } else {
                print("RANK PROBE: 无法读取图片 \(path)")
            }
            exit(0)
        }
        if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
            SnapshotRenderer.run(outputDir: arguments[index + 1])
            exit(0)
        }
        if let index = arguments.firstIndex(of: "--render-icon"), index + 1 < arguments.count {
            SnapshotRenderer.renderAppIcon(to: arguments[index + 1])
            exit(0)
        }

        if let index = arguments.firstIndex(of: "--demo-smoke"), index + 1 < arguments.count, let seconds = Double(arguments[index + 1]) {
            let ok = runDemoSmoke(seconds: seconds)
            exit(ok ? 0 : 2)
        }
        if arguments.contains("--update-cards-smoke") {
            // 无界面验证「更新卡牌库」全链路：下载 HearthstoneJSON 最新 zhCN cards.json → 校验 → 写入覆盖文件 → 热替换
            let model = AppModel(preview: true)
            let before = CardDB.shared.info()
            print("UPDATE CARDS SMOKE: before=\(before.cardCount) [\(before.sourceText)]")
            model.updateCardDatabase()
            let deadline = Date().addingTimeInterval(150)
            while Date() < deadline {
                if !model.cardDBUpdating, let msg = model.cardDBMessage, msg.hasPrefix("已更新") || msg.hasPrefix("更新失败") {
                    print("UPDATE CARDS SMOKE: \(msg)")
                    break
                }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.1))
            }
            let after = CardDB.shared.info()
            print("UPDATE CARDS SMOKE: after=\(after.cardCount) [\(after.sourceText)] relations=\(after.relationCount) sets=\(after.standardSets.count)")
            let ok = model.cardDBMessage?.hasPrefix("已更新") == true && after.source == .downloaded && after.cardCount > 20_000
            exit(ok ? 0 : 3)
        }

        let application = NSApplication.shared
        let appDelegate = AppDelegate()
        application.delegate = appDelegate
        application.run()
    }
}
