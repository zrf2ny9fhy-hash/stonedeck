import AppKit
import SwiftUI
import StoneDeckCore

/// 048 · 鼠标悬停游戏内排行榜头像时，在窗口顶部显示「上次交手阵容」横向对手条。
///
/// 炉石客户端不暴露可访问性控件，Firestone 用内存读取知道悬停了谁；这里改用
/// 「炉石窗口矩形 + 鼠标位置」的左侧竖排命中检测（比例与 Firestone 局内覆盖层对齐）。
/// 完全鼠标穿透，不影响游戏点击；战斗中排行榜隐藏时收起。
@MainActor
final class BattlegroundsHoverController {
    private let model: AppModel
    private let panel: NSPanel
    private var timer: Timer?
    private var shown = false
    private var geometryTimer = 0

    private static let panelSize = NSSize(width: 664, height: 112)

    init(model: AppModel) {
        self.model = model
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.ignoresMouseEvents = true
        panel.title = "stonedeck 战棋对手阵容"

        let host = NSHostingView(rootView: BattlegroundsOpponentTooltipView(model: model))
        host.frame = panel.contentView?.bounds ?? .zero
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        self.panel = panel

        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit { timer?.invalidate() }

    private func tick() {
        guard model.showBGHoverTooltip,
              model.battlegroundsActive,
              let session = model.battlegroundsSession,
              session.lobbyReady, !session.inCombat, !session.ended,
              HearthstoneApp.isFrontmost,
              let frame = hearthstoneWindowFrame() else {
            hide()
            if model.battlegroundsHoverPlace != nil { model.battlegroundsHoverPlace = nil }
            return
        }
        let point = NSEvent.mouseLocation
        let cgPoint = Self.cgPoint(fromCocoa: point)
        let place = BattlegroundsLeaderboardHitTest.place(point: cgPoint, frame: frame)
        if let place, session.player(atPlace: place) != nil {
            if model.battlegroundsHoverPlace != place { model.battlegroundsHoverPlace = place }
            show(frame: frame)
        } else {
            if model.battlegroundsHoverPlace != nil { model.battlegroundsHoverPlace = nil }
            hide()
        }
    }

    private func show(frame: CGRect) {
        geometryTimer += 1
        if geometryTimer % 6 == 0 {   // ~0.3s 内跟随窗口移动/缩放
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            let width = Self.panelSize.width
            let height = Self.panelSize.height
            let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: frame.midX, y: primaryHeight - frame.midY)) })
                ?? NSScreen.main
            let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            var x = frame.midX - width / 2
            x = min(max(x, visible.minX + 4), visible.maxX - width - 4)
            let topCG = frame.minY + frame.height * 0.045
            var y = primaryHeight - topCG - height
            y = min(max(y, visible.minY + 4), visible.maxY - height - 4)
            let origin = NSPoint(x: x, y: y)
            if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        }
        if !shown {
            panel.orderFrontRegardless()
            shown = true
        }
    }

    private func hide() {
        if shown { panel.orderOut(nil); shown = false }
    }

    // MARK: - 炉石窗口几何

    private func hearthstoneWindowFrame() -> CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var best: CGRect?
        var bestArea: CGFloat = 0
        for w in list {
            guard let owner = w[kCGWindowOwnerName as String] as? String,
                  owner.lowercased().contains("hearthstone"),
                  let bounds = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let ww = bounds["Width"], let hh = bounds["Height"] else { continue }
            guard ww > 600, hh > 350 else { continue }
            let area = ww * hh
            if area > bestArea {
                bestArea = area
                best = CGRect(x: x, y: y, width: ww, height: hh)
            }
        }
        return best
    }

    /// NSEvent.mouseLocation（左下原点）→ CGEvent / CGWindow 使用的左上原点。
    private static func cgPoint(fromCocoa point: NSPoint) -> CGPoint {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}
