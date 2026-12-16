import AppKit
import Foundation
import EmberstoneCore

@main
struct EmberstoneMain {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments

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
