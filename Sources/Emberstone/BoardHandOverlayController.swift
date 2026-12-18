import AppKit
import SwiftUI
import Combine
import EmberstoneCore

// MARK: - 炉石窗口覆盖层（T06 对手手牌 / T07 棋盘入场顺序）
//
// 一块透明、`ignoresMouseEvents`、铺满整个炉石窗口的无边框面板，把对手手牌入手回合号与
// 随从入场顺序叠加到游戏画面上（对齐 Firestone 的 opponent-hand-overlay / minion-on-board-overlay）。
// 不拦截炉石的任何鼠标操作；前台不是炉石（或本应用）时自动隐藏。

@MainActor
final class BoardHandOverlayController {
    private let model: AppModel
    private let panel: NSPanel
    private let host: NSHostingView<BoardHandOverlayView>

    private var cancellables = Set<AnyCancellable>()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var geometryTimer: Timer?

    private var lastWindowFrame: CGRect?
    private var isShown = false

    init(model: AppModel) {
        self.model = model
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        // 覆盖层要刚好浮在炉石窗口内容之上、但低于记牌器侧栏面板（侧栏是 .statusBar）。
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        // 关键：完全透传鼠标，不拦截炉石的拖拽 / 点选 / 悬停。
        panel.ignoresMouseEvents = true
        panel.title = "stonedeck 棋盘覆盖层"

        let host = NSHostingView(rootView: BoardHandOverlayView(model: model))
        host.frame = panel.contentView?.bounds ?? .zero
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        self.panel = panel
        self.host = host

        // 快照变化：刷新标记内容与显隐。
        model.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            }
            .store(in: &cancellables)
        model.$showingDeckPreview
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            }
            .store(in: &cancellables)
        // 两个开关各自切换时刷新（内容由 SwiftUI 自动响应 @ObservedObject，这里只负责窗口显隐）。
        model.$showOpponentHandOverlay
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            }
            .store(in: &cancellables)
        model.$showBoardOrderOverlay
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            }
            .store(in: &cancellables)

        let wc = NSWorkspace.shared.notificationCenter
        let events: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in events {
            workspaceObservers.append(wc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            })
        }

        // 炉石窗口可能被拖动 / 缩放 / 全屏切换，周期性重新贴合。
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.trackGeometry() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.geometryTimer = timer

        trackGeometry()
        refreshVisibility()
    }

    deinit {
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        geometryTimer?.invalidate()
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

    /// 是否应该显示：有实时对局内容，且前台是炉石（或本应用 / 直播模式）。
    private var shouldBeVisible: Bool {
        guard model.showOpponentHandOverlay || model.showBoardOrderOverlay else { return false }
        guard let snap = model.snapshot, !model.isShowingDeckPreview, snap.phase != .ended else { return false }
        if model.isDemoRunning || model.streamMode { return true }
        guard HearthstoneApp.isRunning else { return false }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        return HearthstoneApp.isFrontmost || ourOwnFront
    }

    private func trackGeometry() {
        guard let frame = hearthstoneWindowFrame() else {
            lastWindowFrame = nil
            if isShown { panel.orderOut(nil); isShown = false }
            return
        }
        lastWindowFrame = frame
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
        }
    }

    private func refreshVisibility() {
        guard shouldBeVisible else {
            if isShown { panel.orderOut(nil); isShown = false }
            return
        }
        trackGeometry()
        guard lastWindowFrame != nil else {
            if isShown { panel.orderOut(nil); isShown = false }
            return
        }
        if !isShown {
            panel.orderFrontRegardless()
            isShown = true
        }
    }
}
