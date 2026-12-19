import AppKit
import QuartzCore
@testable import stonedeck

/// 独立测试进程，只向自身窗口分发事件。耗时是事件处理时间，不包含合成与屏幕刷新。
@main @MainActor
struct PanelInteractionProbe {
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        checkBattlegrounds()
        let model = AppModel(preview: true)
        for collapsed in [false, true] {
            model.globalEffectsPanelMinimized = collapsed
            model.combatStatsPanelMinimized = collapsed
            func controllers() -> [AnyObject] {
                var list: [AnyObject] = [GlobalEffectsPanelController(model: model),
                                         CombatStatsPanelController(model: model)]
                if !collapsed {
                    list.append(OverlayWindowController(model: model))
                    list.append(BattlegroundsPoolController(model: model))
                }
                return list
            }
            let first = controllers()
            let panels = windows(first)
            precondition(panels.count == (collapsed ? 2 : 5))
            for panel in panels { exercise(panel, collapsed: collapsed) }
            let second = controllers()
            let restored = windows(second)
            precondition(restored.count == panels.count)
            for (current, old) in zip(restored, panels) {
                precondition(current.title == old.title && current.frame.origin == old.frame.origin)
            }
            withExtendedLifetime((first, second)) {}
        }
        print("PASS movement, event coalescing, release and restoration")
    }

    static func checkBattlegrounds() {
        let model = AppModel(preview: true)
        model.overlayEnabled = true
        model.autoShowPool = true
        func feed(_ seconds: Int, _ lines: String...) {
            model.process(lines: lines.map { "D 10:00:\(seconds).0000000 GameState.DebugPrintPower() - " + $0 })
        }
        feed(10, "CREATE_GAME", "GameEntity EntityID=1", "GameType=GT_BATTLEGROUNDS")
        precondition(model.battlegroundsActive && model.poolPanelOpen && !model.overlayShouldShow && model.snapshot == nil)
        model.poolPanelOpen = false
        feed(11, "TAG_CHANGE Entity=GameEntity tag=TURN value=1")
        precondition(model.battlegroundsActive && !model.poolPanelOpen)
        feed(12, "CREATE_GAME", "GameEntity EntityID=1", "GameType=GT_BATTLEGROUNDS_DUO")
        precondition(model.poolPanelOpen)
        feed(13, "TAG_CHANGE Entity=GameEntity tag=STATE value=COMPLETE")
        precondition(!model.battlegroundsActive && !model.poolPanelOpen && !model.overlayShouldShow)
        model.autoShowPool = false
        feed(14, "CREATE_GAME", "GameType=GT_BATTLEGROUNDS")
        precondition(model.battlegroundsActive && !model.poolPanelOpen)
        feed(15, "CREATE_GAME", "GameType=GT_RANKED")
        precondition(!model.battlegroundsActive && !model.poolPanelOpen)
        print("PASS battlegrounds start, dismiss, next game, completion, preferences and mode switch")
    }

    static func windows(_ controllers: [AnyObject]) -> [TrackerPanel] {
        controllers.flatMap { controller in
            Mirror(reflecting: controller).children.compactMap { $0.value as? TrackerPanel }
        }
    }

    static func exercise(_ panel: TrackerPanel, collapsed: Bool) {
        panel.center()
        panel.alphaValue = 0.01
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        panel.contentView!.layoutSubtreeIfNeeded()
        let start = panel.frame
        func send(_ type: NSEvent.EventType, _ dx: CGFloat) {
            let point = CGPoint(x: start.minX + 46 + dx, y: start.maxY - 16)
            let event = NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: point),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
        }
        send(.leftMouseDown, 0)
        for dx: CGFloat in [-32, -82, 20, 63] {
            send(.leftMouseDragged, dx)
            let goal = start.offsetBy(dx: dx, dy: 0)
            let deadline = Date().addingTimeInterval(0.5)
            while panel.frame != goal && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(panel.frame == goal)
        }
        var samples: [Double] = []
        for i in 0..<600 {
            let t = CACurrentMediaTime()
            send(.leftMouseDragged, CGFloat(i % 100 - 50))
            samples.append((CACurrentMediaTime() - t) * 1000)
        }
        precondition(panel.frame == start.offsetBy(dx: 63, dy: 0))
        send(.leftMouseUp, 35)
        precondition(!panel.resizing && !PanelResizeHandleView.interactionActive)
        precondition(panel.frame == start.offsetBy(dx: 35, dy: 0))
        samples.sort()
        print(panel.title, collapsed ? "收起" : "展开", "p95/max ms", samples[569], samples[599])
    }
}
