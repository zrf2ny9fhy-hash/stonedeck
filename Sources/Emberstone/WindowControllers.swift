import AppKit
import SwiftUI
import Combine
import EmberstoneCore

// MARK: - Hearthstone process helpers

enum HearthstoneApp {
    /// 炉石本体的 bundle id 是 "unity.Blizzard Entertainment.Hearthstone"。
    static func isHearthstone(_ app: NSRunningApplication?) -> Bool {
        guard let app else { return false }
        let bundle = (app.bundleIdentifier ?? "").lowercased()
        if bundle.contains("hearthstone") { return true }
        return (app.localizedName ?? "").lowercased() == "hearthstone"
    }

    static var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { isHearthstone($0) && !$0.isTerminated }
    }

    static var isFrontmost: Bool {
        isHearthstone(NSWorkspace.shared.frontmostApplication)
    }
}

// MARK: - Overlay panels

final class TrackerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// 容器：SwiftUI 内容 + 边缘缩放热区。
final class PanelContentView: NSView {
    let hostingView: NSView
    let resizeHandle: PanelResizeHandleView

    init(hostingView: NSView, resizeHandle: PanelResizeHandleView) {
        self.hostingView = hostingView
        self.resizeHandle = resizeHandle
        super.init(frame: .zero)
        hostingView.autoresizingMask = [.width, .height]
        resizeHandle.autoresizingMask = [.width, .height]
        addSubview(hostingView)
        addSubview(resizeHandle, positioned: .above, relativeTo: hostingView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let b = bounds
        if hostingView.frame != b { hostingView.frame = b }
        if resizeHandle.frame != b { resizeHandle.frame = b }
    }
}

/// 拖动面板边缘调整宽高（borderless 窗口的 `.resizable` 在 macOS 上不提供边缘热区，这里自己实现）。
final class PanelResizeHandleView: NSView {
    struct EdgeMask: OptionSet {
        let rawValue: Int
        static let left = EdgeMask(rawValue: 1 << 0)
        static let right = EdgeMask(rawValue: 1 << 1)
        static let top = EdgeMask(rawValue: 1 << 2)
        static let bottom = EdgeMask(rawValue: 1 << 3)
    }

    /// 拖动开始（mouseDown）时调用一次：用来把面板标记为用户手动缩放，并让 SwiftUI 内容切换到
    /// 「填满窗口」布局。拖动过程中**不再**回调发布尺寸，避免每帧重排导致的面板抖动/闪动。
    var onUserResizeStart: (() -> Void)?
    var onUserResizeEnd: (() -> Void)?
    /// 左上角由关闭键占用时保留；默认保留（左右记牌器），全局效果面板可关闭。
    var reservedTopLeft: Bool = true
    /// 右上角由 SwiftUI 按钮（如全局效果面板的最小化/关闭键）占用时保留，不当作缩放热区。
    var reservedTopRight: Bool = false
    /// 右上角保留宽度；全局效果面板有最小化和关闭两个按钮，需要比默认 34 更宽。
    var reservedTopRightWidth: CGFloat = 34

    private let zone: CGFloat = 6
    private let closeCorner: CGFloat = 34
    private var activeMask: EdgeMask = []
    private var startFrame: NSRect = .zero
    private var startMouse: NSPoint = .zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview else { return nil }
        let p = convert(point, from: superview)
        guard bounds.contains(p), !edgeMask(at: p).isEmpty else { return nil }
        return self
    }

    private func edgeMask(at p: NSPoint) -> EdgeMask {
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return [] }
        // 左上角留给关闭键 / 拖动窗口
        if reservedTopLeft, p.x < closeCorner, p.y > h - closeCorner { return [] }
        if reservedTopRight, p.x > w - reservedTopRightWidth, p.y > h - closeCorner { return [] }
        var mask: EdgeMask = []
        if p.x <= zone { mask.insert(.left) }
        if p.x >= w - zone { mask.insert(.right) }
        if p.y <= zone { mask.insert(.bottom) }
        if p.y >= h - zone { mask.insert(.top) }
        return mask
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let p = convert(event.locationInWindow, from: nil)
        let mask = edgeMask(at: p)
        guard !mask.isEmpty else { return }
        activeMask = mask
        startFrame = window.frame
        startMouse = NSEvent.mouseLocation
        onUserResizeStart?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, !activeMask.isEmpty else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - startMouse.x
        let dy = mouse.y - startMouse.y
        let minW: CGFloat = 200, minH: CGFloat = 240
        let vf = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxW = max(minW, vf.width - 8)
        let maxH = max(minH, vf.height - 8)
        var frame = startFrame

        if activeMask.contains(.left) {
            let newWidth = min(max(startFrame.width - dx, minW), maxW)
            frame.size.width = newWidth
            frame.origin.x = startFrame.maxX - newWidth
        }
        if activeMask.contains(.right) {
            frame.size.width = min(max(startFrame.width + dx, minW), maxW)
        }
        if activeMask.contains(.bottom) {
            let newHeight = min(max(startFrame.height - dy, minH), maxH)
            frame.size.height = newHeight
            frame.origin.y = startFrame.maxY - newHeight
        }
        if activeMask.contains(.top) {
            frame.size.height = min(max(startFrame.height + dy, minH), maxH)
        }

        if window.frame != frame {
            // display: true 每次同步绘制；SwiftUI 内容在拖动期间已改为填满窗口，
            // 由窗口尺寸驱动布局，不再等模型发布（否则会慢一拍 → 抖动）。
            window.setFrame(frame, display: true)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard !activeMask.isEmpty else { return }
        activeMask = []
        onUserResizeEnd?()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return }
        addCursorRect(NSRect(x: 0, y: 0, width: zone, height: h), cursor: .resizeLeftRight)
        addCursorRect(NSRect(x: max(0, w - zone), y: 0, width: zone, height: h), cursor: .resizeLeftRight)
        addCursorRect(NSRect(x: 0, y: 0, width: w, height: zone), cursor: .resizeUpDown)
        addCursorRect(NSRect(x: 0, y: max(0, h - zone), width: w, height: zone), cursor: .resizeUpDown)
        // 左上角关闭键区域显示普通箭头，不提示缩放。
        if reservedTopLeft {
            addCursorRect(NSRect(x: 0, y: max(0, h - closeCorner), width: closeCorner, height: closeCorner), cursor: .arrow)
        }
        if reservedTopRight {
            addCursorRect(NSRect(x: max(0, w - closeCorner), y: max(0, h - closeCorner), width: closeCorner, height: closeCorner), cursor: .arrow)
        }
    }
}

/// 炉石对局悬浮记牌器（仿 Firestone：左侧对手、右侧我方两块独立窄面板）。
/// 关键点（在 macOS 上要浮在炉石窗口之上）：
/// - `.statusBar` 窗口层级，高于炉石自己的普通/无边框全屏窗口；
/// - `.canJoinAllSpaces + .fullScreenAuxiliary`，炉石切到全屏 Space 时也跟着显示；
/// - `.nonactivatingPanel + hidesOnDeactivate = false`，不抢炉石的焦点、也不随本应用失活而消失；
/// - 前台是炉石（或本应用自己的窗口）时才显示并周期性重新置顶；切到别的应用时自动收起，不遮挡其他内容；
/// - 两块面板各自可拖动、各自记住位置，高度随内容自适应（牌库 / 手牌 / 其他分节可折叠、超长可滚动）。
@MainActor
final class OverlayWindowController {
    private let model: AppModel
    private let opponentPanel: TrackerPanel
    private let localPanel: TrackerPanel
    private let opponentHost: NSHostingView<TrackerPanelView>
    private let localHost: NSHostingView<TrackerPanelView>
    private let opponentHandle: PanelResizeHandleView
    private let localHandle: PanelResizeHandleView

    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var visibilityTimer: Timer?
    private var isShown = false
    private var isPositioned = false
    private var userSizedPanels: Set<TrackerSide> = []

    init(model: AppModel) {
        self.model = model
        let initialRect = NSRect(x: 0, y: 0, width: TrackerTheme.width, height: 260)
        let oppHost = NSHostingView(rootView: TrackerPanelView(model: model, side: .opponent))
        oppHost.frame = initialRect
        oppHost.autoresizingMask = [.width, .height]
        let locHost = NSHostingView(rootView: TrackerPanelView(model: model, side: .local))
        locHost.frame = initialRect
        locHost.autoresizingMask = [.width, .height]
        self.opponentHost = oppHost
        self.localHost = locHost
        let oppHandle = PanelResizeHandleView()
        let locHandle = PanelResizeHandleView()
        self.opponentHandle = oppHandle
        self.localHandle = locHandle
        self.opponentPanel = Self.makePanel(host: oppHost, handle: oppHandle, rect: initialRect)
        self.localPanel = Self.makePanel(host: locHost, handle: locHandle, rect: initialRect)
        // 给无边框悬浮窗一个可被直播软件窗口列表识别的标题（不显示标题栏）。
        opponentPanel.title = "stonedeck 对手"
        localPanel.title = "stonedeck 我方"
        configureResizeHandles()

        loadSavedSizes()
        updatePanelSizes()
        applySavedPositions()
        isPositioned = true

        observers.append(NotificationCenter.default.addObserver(forName: .trackerContentChanged, object: nil, queue: .main) { [weak self] note in
            guard let source = note.object as? AppModel else { return }
            Task { @MainActor in
                guard let self, source === self.model else { return }
                self.updatePanelSizes()
            }
        })
        model.$overlayShouldShow
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$streamMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)

        // 快照变化 → 面板高度随内容自适应 + 必要时刷新显隐
        model.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updatePanelSizes()
                self.refreshVisibility()
            }
            .store(in: &cancellables)

        // 开局前的整副卡组预览：只显示右侧「我方」面板，隐藏左侧对手面板。
        model.$showingDeckPreview
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updatePanelSizes()
                self.refreshVisibility()
            }
            .store(in: &cancellables)

        // 最小化 / 恢复（收起为 80×80 火焰小图标）：窗口随之收缩或恢复原尺寸。
        model.$minimizedPanels
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // 等 SwiftUI 先把根视图在「小图标 / 完整面板」之间切换完，再按新内容尺寸重排窗口。
                DispatchQueue.main.async {
                    self.updatePanelSizes()
                    self.refreshVisibility()
                }
            }
            .store(in: &cancellables)

        for panel in [opponentPanel, localPanel] {
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] note in
                Task { @MainActor in
                    guard let self, self.isPositioned, let moved = note.object as? NSWindow else { return }
                    self.savePosition(of: moved)
                }
            })
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] note in
                Task { @MainActor in
                    guard let self, let panel = note.object as? TrackerPanel else { return }
                    self.panelDidResize(panel)
                }
            })
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didEndLiveResizeNotification, object: panel, queue: .main) { [weak self] note in
                Task { @MainActor in
                    guard let self, let panel = note.object as? TrackerPanel else { return }
                    self.panelDidEndResize(panel)
                }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.updatePanelSizes()
                self.ensureOnScreen()
                self.refreshVisibility()
            }
        })

        let wc = NSWorkspace.shared.notificationCenter
        let workspaceEvents: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in workspaceEvents {
            workspaceObservers.append(wc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            })
        }

        // 只刷新显隐，不重复置顶；避免与其它悬浮面板重叠时反复抢层级闪烁。
        let visibilityTimer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshVisibility() }
        }
        RunLoop.main.add(visibilityTimer, forMode: .common)
        self.visibilityTimer = visibilityTimer

        refreshVisibility()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        visibilityTimer?.invalidate()
    }

    private static func makePanel(host: NSView, handle: PanelResizeHandleView, rect: NSRect) -> TrackerPanel {
        let p = TrackerPanel(contentRect: rect, styleMask: [.borderless, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .utilityWindow
        p.isReleasedWhenClosed = false
        p.isRestorable = false
        p.ignoresMouseEvents = false
        p.minSize = NSSize(width: 200, height: 240)
        let container = PanelContentView(hostingView: host, resizeHandle: handle)
        container.frame = NSRect(origin: .zero, size: rect.size)
        p.contentView = container
        return p
    }

    // MARK: - Visibility

    /// 是否应该把悬浮窗显示在屏幕上：
    /// - 演示模式：只要悬浮窗开关打开就显示（不需要炉石在前台）；
    /// - 真实对局：炉石必须正在运行，并且前台是炉石或本应用自己的窗口；
    ///   用户切去浏览器/微信等其它应用时自动收起，回来时自动浮到炉石之上。
    private var shouldBeVisible: Bool {
        guard model.overlayShouldShow else { return false }
        if model.isDemoRunning { return true }
        if model.streamMode { return true }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        // 「显示记牌器页面」用于查看/调整：只在本应用或炉石位于前台时保留。
        // 切到 Finder/聊天/桌面概览时自动收起，不再用手动模式把面板钉在别的窗口上。
        if model.manualOverlayVisible { return ourOwnFront || HearthstoneApp.isFrontmost }
        // 客户端启动时默认显示记牌器页面（右侧“等待对局”）；炉石没开时也只在本应用前台显示。
        guard HearthstoneApp.isRunning else { return ourOwnFront }
        return HearthstoneApp.isFrontmost || ourOwnFront
    }

    private var panels: [TrackerPanel] { [opponentPanel, localPanel] }
    private var visiblePanels: [TrackerPanel] {
        if model.isShowingDeckPreview { return [localPanel] }
        // 还没有对局（客户端初始 / 主菜单等待）只显示右侧我方，不显示空的左侧对手面板。
        if model.snapshot == nil && !model.isDemoRunning { return [localPanel] }
        return panels
    }

    private func refreshVisibility() {
        if shouldBeVisible {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        updatePanelSizes()
        ensureOnScreen()
        for panel in panels {
            if visiblePanels.contains(panel) {
                if !isShown || !panel.isVisible {
                    panel.orderFrontRegardless()
                }
            } else if panel.isVisible {
                panel.orderOut(nil)
            }
        }
        isShown = true
    }

    private func hide() {
        CardTooltipController.shared.dismissAll()
        for panel in panels where panel.isVisible { panel.orderOut(nil) }
        isShown = false
    }

    // MARK: - Content-sized layout

    private func updatePanelSizes() {
        resize(panel: opponentPanel, host: opponentHost)
        resize(panel: localPanel, host: localHost)
    }

    private func resize(panel: TrackerPanel, host: NSHostingView<TrackerPanelView>) {
        let side: TrackerSide = panel === localPanel ? .local : .opponent
        let minimized = model.minimizedPanels.contains(side.key)
        (side == .local ? localHandle : opponentHandle).isHidden = minimized
        // 小图标状态固定 80×80：我方贴右上角（Firestone `.root .icon { right:0 }`），对手贴左上角（`.opponent .icon { left:0 }`）。
        if minimized {
            let widget = NSSize(width: 80, height: 80)
            if panel.minSize != widget { panel.minSize = widget }
            let frame = panel.frame
            guard abs(frame.size.width - widget.width) > 0.5 || abs(frame.size.height - widget.height) > 0.5 else { return }
            var next = frame
            next.size = widget
            next.origin.x = side == .local ? frame.maxX - widget.width : frame.minX
            next.origin.y = frame.maxY - widget.height
            let vf = visibleFrame(for: panel)
            next.origin.x = min(max(next.origin.x, vf.minX), max(vf.minX, vf.maxX - next.width))
            next.origin.y = min(max(next.origin.y, vf.minY), max(vf.minY, vf.maxY - next.height))
            if panel.frame != next { panel.setFrame(next, display: true) }
            return
        }
        let normalMin = NSSize(width: 200, height: 240)
        if panel.minSize != normalMin { panel.minSize = normalMin }
        let size: NSSize
        if userSizedPanels.contains(side) {
            // 用户手动拖动过边缘：保持用户尺寸；从最小化恢复时按记住的用户尺寸展开。
            guard let saved = model.overlayPanelSizes[side.key],
                  saved.width >= normalMin.width, saved.height >= normalMin.height else { return }
            size = saved
        } else {
            host.layoutSubtreeIfNeeded()
            let fit = host.fittingSize
            guard fit.height > 40 else { return }
            let maxHeight = max(240, visibleFrame(for: panel).height - 56)
            let height = min(max(fit.height.rounded(.up), 80), maxHeight)
            size = NSSize(width: TrackerTheme.width, height: height)
        }
        let frame = panel.frame
        guard abs(frame.size.height - size.height) > 0.5 || abs(frame.size.width - size.width) > 0.5 else { return }
        var next = frame
        next.size = size
        // 保持面板顶边不动（高度增长向下延伸）；从最小化恢复时保持原侧贴边（我方贴右、对手贴左）。
        next.origin.x = side == .local ? frame.maxX - size.width : frame.minX
        next.origin.y = frame.maxY - size.height
        let vf = visibleFrame(for: panel)
        next.origin.x = min(max(next.origin.x, vf.minX), max(vf.minX, vf.maxX - next.width))
        if next.minY < vf.minY { next.origin.y = vf.minY }
        if next.maxY > vf.maxY { next.origin.y = vf.maxY - size.height }
        if panel.frame != next { panel.setFrame(next, display: true) }
    }

    // MARK: - User resizing（拖动面板边缘调整宽高）

    private func side(for panel: TrackerPanel) -> TrackerSide {
        panel === localPanel ? .local : .opponent
    }

    private func configureResizeHandles() {
        configureResizeHandle(opponentHandle, panel: opponentPanel)
        configureResizeHandle(localHandle, panel: localPanel)
    }

    private func configureResizeHandle(_ handle: PanelResizeHandleView, panel: TrackerPanel) {
        handle.onUserResizeStart = { [weak self, weak panel] in
            guard let self, let panel else { return }
            let side = self.side(for: panel)
            if !self.userSizedPanels.contains(side) {
                self.userSizedPanels.insert(side)
            }
            // 只在这里发布一次当前尺寸：让 SwiftUI 根视图切到「填满窗口」模式。
            // 拖动过程中的窗口尺寸由 AppKit 直接改窗口 + 内容自适应，不再写 @Published。
            self.updateUserSize(of: panel)
        }
        handle.onUserResizeEnd = { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.panelDidEndResize(panel)
        }
    }

    private func loadSavedSizes() {
        let defaults = UserDefaults.standard
        for side in [TrackerSide.local, TrackerSide.opponent] {
            let cap = side == .local ? "Local" : "Opponent"
            guard defaults.bool(forKey: "tracker\(cap)UserSized") else { continue }
            let w = defaults.double(forKey: "tracker\(cap)Width")
            let h = defaults.double(forKey: "tracker\(cap)Height")
            guard w > 0, h > 0 else { continue }
            let panel = side == .local ? localPanel : opponentPanel
            let size = NSSize(width: max(200, w), height: max(240, h))
            var frame = panel.frame
            frame.size = size
            panel.setFrame(frame, display: false)
            userSizedPanels.insert(side)
            model.overlayPanelSizes[side.key] = size
        }
    }

    private func saveUserSize(of panel: TrackerPanel) {
        let side = side(for: panel)
        let cap = side == .local ? "Local" : "Opponent"
        let defaults = UserDefaults.standard
        defaults.set(Double(panel.frame.width), forKey: "tracker\(cap)Width")
        defaults.set(Double(panel.frame.height), forKey: "tracker\(cap)Height")
        defaults.set(true, forKey: "tracker\(cap)UserSized")
    }

    private func updateUserSize(of panel: TrackerPanel) {
        let side = side(for: panel)
        let size = panel.frame.size
        if model.overlayPanelSizes[side.key] != size {
            model.overlayPanelSizes[side.key] = size
        }
    }

    private func panelDidResize(_ panel: TrackerPanel) {
        // 系统 live resize 时（如果触发）也只标记用户缩放，不逐帧发布尺寸；
        // 逐帧发布 @Published 会让 SwiftUI 以固定尺寸重排，与窗口尺寸差一拍造成抖动。
        guard panel.inLiveResize else { return }
        let side = side(for: panel)
        if !userSizedPanels.contains(side) {
            userSizedPanels.insert(side)
            // 仅首次标记时发布一次，让 SwiftUI 切到填满窗口；之后等拖动结束再统一同步尺寸。
            updateUserSize(of: panel)
        }
    }

    private func panelDidEndResize(_ panel: TrackerPanel) {
        let side = side(for: panel)
        guard !model.minimizedPanels.contains(side.key) else { return }
        guard userSizedPanels.contains(side) else { return }
        // 拖到屏幕外或过小：收进可见区域并限制最小尺寸
        let vf = visibleFrame(for: panel)
        let minSize = NSSize(width: 200, height: 240)
        let maxSize = NSSize(width: max(minSize.width, vf.width - 8), height: max(minSize.height, vf.height - 8))
        var frame = panel.frame
        frame.size.width = min(max(frame.width, minSize.width), maxSize.width)
        frame.size.height = min(max(frame.height, minSize.height), maxSize.height)
        frame.origin.x = min(max(frame.minX, vf.minX), vf.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, vf.minY), vf.maxY - frame.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        updateUserSize(of: panel)
        saveUserSize(of: panel)
    }

    private func visibleFrame(for panel: NSWindow) -> NSRect {
        let frame = panel.frame
        return visibleFrame(containing: frame)
    }

    /// 选取与给定矩形重叠最多的屏幕的可见区域；完全不重叠时回退主屏。
    private func visibleFrame(containing frame: NSRect) -> NSRect {
        var best: (area: CGFloat, vf: NSRect)?
        for screen in NSScreen.screens {
            let vf = screen.visibleFrame
            let inter = frame.intersection(vf)
            let area = inter.isNull ? 0 : inter.width * inter.height
            if area > 0 && (best == nil || area > best!.area) { best = (area, vf) }
        }
        if let best { return best.vf }
        let fallback = NSScreen.main ?? NSScreen.screens.first
        return fallback?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// 把面板完整收进可见区域（不遮住菜单栏/Dock，也不让任何一边悬在屏幕外）。
    /// 若面板完全不在任何屏幕上且 `fallbackToDefault` 为真，则改放到该边的默认位置。
    private func snapIntoVisible(panel: TrackerPanel, fallbackToDefault: Bool) {
        var frame = panel.frame
        let vf = visibleFrame(containing: frame)
        if fallbackToDefault, !isMostlyOnSomeScreen(frame) {
            let origin = defaultOrigin(for: panel, side: panel === localPanel ? .local : .opponent)
            frame.origin = origin
        }
        let size = NSSize(width: min(frame.width, vf.width), height: min(frame.height, vf.height))
        frame.size = size
        frame.origin.x = min(max(frame.minX, vf.minX), vf.maxX - size.width)
        frame.origin.y = min(max(frame.minY, vf.minY), vf.maxY - size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let side = side(for: panel)
        if userSizedPanels.contains(side), !model.minimizedPanels.contains(side.key) {
            updateUserSize(of: panel)
        }
    }

    // MARK: - Position persistence

    private func applySavedPositions() {
        position(panel: localPanel, side: .local, keyPrefix: "trackerLocal")
        position(panel: opponentPanel, side: .opponent, keyPrefix: "trackerOpponent")
    }

    private func position(panel: TrackerPanel, side: TrackerSide, keyPrefix: String) {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "\(keyPrefix)X") != nil, defaults.object(forKey: "\(keyPrefix)Y") != nil {
            let origin = NSPoint(x: defaults.double(forKey: "\(keyPrefix)X"), y: defaults.double(forKey: "\(keyPrefix)Y"))
            let frame = NSRect(origin: origin, size: panel.frame.size)
            if isMostlyOnSomeScreen(frame) {
                panel.setFrameOrigin(origin)
                // 旧位置可能来自更大的屏幕或更早的面板高度：把整块面板收回可见区域
                snapIntoVisible(panel: panel, fallbackToDefault: false)
                return
            }
        }
        panel.setFrameOrigin(defaultOrigin(for: panel, side: side))
        snapIntoVisible(panel: panel, fallbackToDefault: false)
    }

    /// 默认位置：左侧面板贴左边缘，右侧面板贴右边缘，顶部留出约 96px（避开炉石顶部栏）。
    private func defaultOrigin(for panel: TrackerPanel, side: TrackerSide) -> NSPoint {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return NSPoint(x: 80, y: 120) }
        let size = panel.frame.size
        let y = max(vf.minY + 12, vf.maxY - size.height - 96)
        if side == .opponent {
            return NSPoint(x: vf.minX + 12, y: y)
        }
        return NSPoint(x: vf.maxX - size.width - 12, y: y)
    }

    private func savePosition(of panel: NSWindow) {
        guard panel.isVisible else { return }
        let prefix = panel === localPanel ? "trackerLocal" : "trackerOpponent"
        let side: TrackerSide = panel === localPanel ? .local : .opponent
        let origin = panel.frame.origin
        let defaults = UserDefaults.standard
        // 最小化小图标位置单独记住，不覆盖展开面板的位置。
        if model.minimizedPanels.contains(side.key) {
            defaults.set(Double(origin.x), forKey: "\(prefix)WidgetX")
            defaults.set(Double(origin.y), forKey: "\(prefix)WidgetY")
            return
        }
        defaults.set(Double(origin.x), forKey: "\(prefix)X")
        defaults.set(Double(origin.y), forKey: "\(prefix)Y")
    }

    private func ensureOnScreen() {
        for panel in panels {
            snapIntoVisible(panel: panel, fallbackToDefault: true)
        }
    }

    private func isMostlyOnSomeScreen(_ frame: NSRect) -> Bool {
        for screen in NSScreen.screens {
            let visible = screen.visibleFrame
            let intersection = frame.intersection(visible)
            if intersection.width >= 100 && intersection.height >= 80 { return true }
        }
        return false
    }
}

// MARK: - Dashboard window

@MainActor
final class DashboardWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow

    private static let frameKey = "dashboardFrameRect"
    private static let defaultSize = NSSize(width: 960, height: 700)
    private static let minWindowSize = NSSize(width: 880, height: 640)

    init(model: AppModel) {
        let size = Self.defaultSize
        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = AppVersion.title
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.backgroundColor = NSColor(srgbRed: 0.05, green: 0.06, blue: 0.09, alpha: 1)
        w.minSize = Self.minWindowSize
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.collectionBehavior = [.fullScreenPrimary]
        w.contentView = NSHostingView(rootView: DashboardView(model: model))
        self.window = w
        super.init()
        w.delegate = self

        if let savedString = UserDefaults.standard.string(forKey: Self.frameKey) {
            let saved = NSRectFromString(savedString)
            if let valid = Self.validatedFrame(saved) {
                w.setFrame(valid, display: false)
                return
            }
        }
        w.setFrame(Self.defaultFrame(for: size), display: false)
    }

    func show() {
        ensureOnScreen()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Frame persistence & validation

    /// 默认位置：主屏可见区域居中。
    private static func defaultFrame(for size: NSSize) -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return NSRect(origin: .zero, size: size) }
        let width = min(max(size.width, minWindowSize.width), vf.width)
        let height = min(max(size.height, minWindowSize.height), vf.height)
        return NSRect(x: vf.midX - width / 2, y: vf.midY - height / 2, width: width, height: height)
    }

    /// 保存的位置必须大部分落在某块屏幕的可见区域里，否则回退到主屏居中。
    private static func validatedFrame(_ frame: NSRect) -> NSRect? {
        guard frame.width >= minWindowSize.width, frame.height >= minWindowSize.height else { return nil }
        for screen in NSScreen.screens {
            let vf = screen.visibleFrame
            let inter = frame.intersection(vf)
            if inter.width >= 480 && inter.height >= 200 {
                var fixed = frame
                // 若底部超出可见区域（Dock/菜单栏），上移/下移回可见范围
                if fixed.maxY > vf.maxY { fixed.origin.y = vf.maxY - fixed.height }
                if fixed.minY < vf.minY { fixed.origin.y = vf.minY }
                if fixed.minX < vf.minX { fixed.origin.x = vf.minX }
                if fixed.maxX > vf.maxX { fixed.origin.x = vf.maxX - fixed.width }
                return fixed
            }
        }
        return nil
    }

    private func ensureOnScreen() {
        // 当前窗口如果明显不在任何屏幕上（例如显示器拔掉、恢复的位置异常），挪回主屏中央
        if Self.validatedFrame(window.frame) == nil {
            window.setFrame(Self.defaultFrame(for: window.frame.size), display: true)
        } else if let fixed = Self.validatedFrame(window.frame), fixed != window.frame {
            window.setFrame(fixed, display: true)
        }
    }

    private func saveFrame() {
        guard window.isVisible else { return }
        guard let valid = Self.validatedFrame(window.frame) else { return }
        UserDefaults.standard.set(NSStringFromRect(valid), forKey: Self.frameKey)
    }

    func windowWillClose(_ notification: Notification) {
        saveFrame()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        saveFrame()
    }

    func windowDidMove(_ notification: Notification) {
        saveFrame()
    }
}

// MARK: - 全局效果小面板（仿 Firestone「显示全局效果」）

/// 独立于左右记牌器的第三块小浮窗：记录对战开始时效果、全局光环、牌库变化与复制。
/// 只有在对局界面显示且开关打开时出现；不会在卡组预览/无对局时占屏。
@MainActor
final class GlobalEffectsPanelController {
    private let model: AppModel
    private let panel: TrackerPanel
    private let host: NSHostingView<GlobalEffectsPanelView>
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private let resizeHandle: PanelResizeHandleView
    private var isShown = false
    private var visibilityTimer: Timer?
    /// 展开状态下的面板高度；最小化只改窗口高度，不丢失用户拖出来的尺寸。
    private var expandedHeight: CGFloat = 0
    private var isMinimized = false

    init(model: AppModel) {
        self.model = model
        let initialSize = Self.initialPanelSize()
        self.expandedHeight = initialSize.height
        let host = NSHostingView(rootView: GlobalEffectsPanelView(model: model))
        host.frame = NSRect(origin: .zero, size: initialSize)
        self.host = host
        let handle = PanelResizeHandleView()
        handle.reservedTopLeft = false
        handle.reservedTopRight = true
        handle.reservedTopRightWidth = 60
        self.resizeHandle = handle

        let p = TrackerPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .utilityWindow
        p.isReleasedWhenClosed = false
        p.isRestorable = false
        p.ignoresMouseEvents = false
        p.minSize = NSSize(width: 200, height: 240)
        let container = PanelContentView(hostingView: host, resizeHandle: handle)
        container.frame = NSRect(origin: .zero, size: initialSize)
        p.contentView = container
        p.title = "stonedeck 全局效果"
        self.panel = p
        handle.onUserResizeEnd = { [weak self] in
            guard let self else { return }
            self.ensureOnScreen()
            self.saveGeometry()
        }
        panel.setFrameOrigin(initialOrigin())
        saveGeometry()
        if model.globalEffectsPanelMinimized {
            applyMinimizedState(animated: false)
        }

        model.$overlayShouldShow
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$streamMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$showGlobalEffectsPanel
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$globalEffectsPanelMinimized
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyMinimizedState(animated: true) }
            .store(in: &cancellables)
        model.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$showingDeckPreview
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)

        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.saveGeometry() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.ensureOnScreen() }
        })

        let workspaceEvents: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in workspaceEvents {
            workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            })
        }

        let visibilityTimer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshVisibility() }
        }
        RunLoop.main.add(visibilityTimer, forMode: .common)
        self.visibilityTimer = visibilityTimer

        refreshVisibility()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        visibilityTimer?.invalidate()
    }

    private var shouldBeVisible: Bool {
        guard model.overlayShouldShow, model.showGlobalEffectsPanel else { return false }
        guard model.snapshot != nil, !model.isShowingDeckPreview else { return false }
        if model.isDemoRunning { return true }
        if model.streamMode { return true }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        if model.manualOverlayVisible { return ourOwnFront || HearthstoneApp.isFrontmost }
        guard HearthstoneApp.isRunning else { return false }
        return HearthstoneApp.isFrontmost || ourOwnFront
    }

    private func applyMinimizedState(animated: Bool) {
        let wantMinimized = model.globalEffectsPanelMinimized
        guard wantMinimized != isMinimized else { return }

        let top = panel.frame.maxY
        let width = panel.frame.width
        if wantMinimized {
            if panel.frame.height > GlobalEffectsPanelMetrics.collapsedHeight + 1 {
                expandedHeight = panel.frame.height
            }
            isMinimized = true
            panel.minSize = NSSize(width: 200, height: GlobalEffectsPanelMetrics.collapsedHeight)
            resizeHandle.isHidden = true
            var frame = panel.frame
            frame.origin.y = top - GlobalEffectsPanelMetrics.collapsedHeight
            frame.size = NSSize(width: width, height: GlobalEffectsPanelMetrics.collapsedHeight)
            panel.setFrame(frame, display: true, animate: animated)
        } else {
            isMinimized = false
            panel.minSize = NSSize(width: 200, height: 240)
            resizeHandle.isHidden = false
            let height = max(240, expandedHeight)
            var frame = panel.frame
            frame.origin.y = top - height
            frame.size = NSSize(width: width, height: height)
            panel.setFrame(frame, display: true, animate: animated)
        }
        ensureOnScreen()
        saveGeometry()
    }

    private func refreshVisibility() {
        if shouldBeVisible {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        ensureOnScreen()
        if !panel.isVisible || !isShown {
            panel.orderFrontRegardless()
        }
        isShown = true
    }

    private func hide() {
        if panel.isVisible { panel.orderOut(nil) }
        isShown = false
    }

    // MARK: - Position

    private static func initialPanelSize() -> NSSize {
        let defaults = UserDefaults.standard
        var w = defaults.double(forKey: "globalEffectsPanelWidth")
        var h = defaults.double(forKey: "globalEffectsPanelHeight")
        if w <= 0 { w = GlobalEffectsPanelMetrics.width }
        if h <= 0 { h = GlobalEffectsPanelMetrics.height }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        w = min(max(w, 200), vf.width)
        h = min(max(h, 240), vf.height)
        return NSSize(width: w, height: h)
    }

    private var visibleFrame: NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func initialOrigin() -> NSPoint {
        let size = panel.frame.size
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "globalEffectsPanelX") != nil,
           defaults.object(forKey: "globalEffectsPanelY") != nil {
            let p = NSPoint(x: defaults.double(forKey: "globalEffectsPanelX"), y: defaults.double(forKey: "globalEffectsPanelY"))
            let frame = NSRect(origin: p, size: size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
                return p
            }
        }
        let vf = visibleFrame
        return NSPoint(x: vf.midX - size.width / 2, y: vf.maxY - size.height - 70)
    }

    private func ensureOnScreen() {
        let vf = visibleFrame
        var frame = panel.frame
        frame.size.width = max(200, min(frame.size.width, vf.width))
        let minHeight = isMinimized ? GlobalEffectsPanelMetrics.collapsedHeight : 240
        frame.size.height = max(minHeight, min(frame.size.height, vf.height))
        let anyVisible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
        if !anyVisible {
            frame.origin = NSPoint(x: vf.midX - frame.width / 2, y: vf.maxY - frame.height - 70)
        } else {
            if frame.origin.x < vf.minX { frame.origin.x = vf.minX }
            if frame.maxX > vf.maxX { frame.origin.x = vf.maxX - frame.width }
            if frame.origin.y < vf.minY { frame.origin.y = vf.minY }
            if frame.maxY > vf.maxY { frame.origin.y = vf.maxY - frame.height }
        }
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
            saveGeometry()
        }
    }

    private func saveGeometry() {
        let frame = panel.frame
        let defaults = UserDefaults.standard
        defaults.set(frame.origin.x, forKey: "globalEffectsPanelX")
        defaults.set(frame.size.width, forKey: "globalEffectsPanelWidth")
        if isMinimized {
            // 最小化时不把 28pt 标题栏高度当成展开高度保存。
            // Y 也按展开后的 frame 保存，保证下次启动时顶部位置不变。
            defaults.set(frame.maxY - expandedHeight, forKey: "globalEffectsPanelY")
            defaults.set(expandedHeight, forKey: "globalEffectsPanelHeight")
        } else {
            defaults.set(frame.origin.y, forKey: "globalEffectsPanelY")
            expandedHeight = frame.size.height
            defaults.set(frame.size.height, forKey: "globalEffectsPanelHeight")
        }
    }
}

/// T08 战斗统计独立小部件：独立计时 + 双方计数器并列 + 对手奥秘候选。
/// 复用全局效果面板的窗口模式（可拖动、可最小化、可单独开关、跟随前台状态显示/隐藏）。
@MainActor
final class CombatStatsPanelController {
    private let model: AppModel
    private let panel: TrackerPanel
    private let host: NSHostingView<CombatStatsPanelView>
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private let resizeHandle: PanelResizeHandleView
    private var isShown = false
    private var visibilityTimer: Timer?
    /// 展开状态下的面板高度；最小化只改窗口高度，不丢失用户拖出来的尺寸。
    private var expandedHeight: CGFloat = 0
    private var isMinimized = false

    init(model: AppModel) {
        self.model = model
        let initialSize = Self.initialPanelSize()
        self.expandedHeight = initialSize.height
        let host = NSHostingView(rootView: CombatStatsPanelView(model: model))
        host.frame = NSRect(origin: .zero, size: initialSize)
        self.host = host
        let handle = PanelResizeHandleView()
        handle.reservedTopLeft = false
        handle.reservedTopRight = true
        handle.reservedTopRightWidth = 60
        self.resizeHandle = handle

        let p = TrackerPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .utilityWindow
        p.isReleasedWhenClosed = false
        p.isRestorable = false
        p.ignoresMouseEvents = false
        p.minSize = NSSize(width: 200, height: 240)
        let container = PanelContentView(hostingView: host, resizeHandle: handle)
        container.frame = NSRect(origin: .zero, size: initialSize)
        p.contentView = container
        p.title = "stonedeck 战斗统计"
        self.panel = p
        handle.onUserResizeEnd = { [weak self] in
            guard let self else { return }
            self.ensureOnScreen()
            self.saveGeometry()
        }
        panel.setFrameOrigin(initialOrigin())
        saveGeometry()
        if model.combatStatsPanelMinimized {
            applyMinimizedState(animated: false)
        }

        model.$overlayShouldShow
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$streamMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$showCombatStatsPanel
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$combatStatsPanelMinimized
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyMinimizedState(animated: true) }
            .store(in: &cancellables)
        model.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)
        model.$showingDeckPreview
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshVisibility() }
            .store(in: &cancellables)

        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.saveGeometry() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.ensureOnScreen() }
        })

        let workspaceEvents: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        for name in workspaceEvents {
            workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refreshVisibility() }
            })
        }

        let visibilityTimer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshVisibility() }
        }
        RunLoop.main.add(visibilityTimer, forMode: .common)
        self.visibilityTimer = visibilityTimer

        refreshVisibility()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        visibilityTimer?.invalidate()
    }

    private var shouldBeVisible: Bool {
        guard model.overlayShouldShow, model.showCombatStatsPanel else { return false }
        guard model.snapshot != nil, !model.isShowingDeckPreview else { return false }
        if model.isDemoRunning { return true }
        if model.streamMode { return true }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        if model.manualOverlayVisible { return ourOwnFront || HearthstoneApp.isFrontmost }
        guard HearthstoneApp.isRunning else { return false }
        return HearthstoneApp.isFrontmost || ourOwnFront
    }

    private func applyMinimizedState(animated: Bool) {
        let wantMinimized = model.combatStatsPanelMinimized
        guard wantMinimized != isMinimized else { return }

        let top = panel.frame.maxY
        let width = panel.frame.width
        if wantMinimized {
            if panel.frame.height > CombatStatsPanelMetrics.collapsedHeight + 1 {
                expandedHeight = panel.frame.height
            }
            isMinimized = true
            panel.minSize = NSSize(width: 200, height: CombatStatsPanelMetrics.collapsedHeight)
            resizeHandle.isHidden = true
            var frame = panel.frame
            frame.origin.y = top - CombatStatsPanelMetrics.collapsedHeight
            frame.size = NSSize(width: width, height: CombatStatsPanelMetrics.collapsedHeight)
            panel.setFrame(frame, display: true, animate: animated)
        } else {
            isMinimized = false
            panel.minSize = NSSize(width: 200, height: 240)
            resizeHandle.isHidden = false
            let height = max(240, expandedHeight)
            var frame = panel.frame
            frame.origin.y = top - height
            frame.size = NSSize(width: width, height: height)
            panel.setFrame(frame, display: true, animate: animated)
        }
        ensureOnScreen()
        saveGeometry()
    }

    private func refreshVisibility() {
        if shouldBeVisible {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        ensureOnScreen()
        if !panel.isVisible || !isShown {
            panel.orderFrontRegardless()
        }
        isShown = true
    }

    private func hide() {
        if panel.isVisible { panel.orderOut(nil) }
        isShown = false
    }

    // MARK: - Position

    private static func initialPanelSize() -> NSSize {
        let defaults = UserDefaults.standard
        var w = defaults.double(forKey: "combatStatsPanelWidth")
        var h = defaults.double(forKey: "combatStatsPanelHeight")
        if w <= 0 { w = CombatStatsPanelMetrics.width }
        if h <= 0 { h = CombatStatsPanelMetrics.height }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        w = min(max(w, 200), vf.width)
        h = min(max(h, 240), vf.height)
        return NSSize(width: w, height: h)
    }

    private var visibleFrame: NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func initialOrigin() -> NSPoint {
        let size = panel.frame.size
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "combatStatsPanelX") != nil,
           defaults.object(forKey: "combatStatsPanelY") != nil {
            let p = NSPoint(x: defaults.double(forKey: "combatStatsPanelX"), y: defaults.double(forKey: "combatStatsPanelY"))
            let frame = NSRect(origin: p, size: size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
                return p
            }
        }
        let vf = visibleFrame
        return NSPoint(x: vf.midX - size.width / 2, y: vf.maxY - size.height - 70)
    }

    private func ensureOnScreen() {
        let vf = visibleFrame
        var frame = panel.frame
        frame.size.width = max(200, min(frame.size.width, vf.width))
        let minHeight = isMinimized ? CombatStatsPanelMetrics.collapsedHeight : 240
        frame.size.height = max(minHeight, min(frame.size.height, vf.height))
        let anyVisible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
        if !anyVisible {
            frame.origin = NSPoint(x: vf.midX - frame.width / 2, y: vf.maxY - frame.height - 70)
        } else {
            if frame.origin.x < vf.minX { frame.origin.x = vf.minX }
            if frame.maxX > vf.maxX { frame.origin.x = vf.maxX - frame.width }
            if frame.origin.y < vf.minY { frame.origin.y = vf.minY }
            if frame.maxY > vf.maxY { frame.origin.y = vf.maxY - frame.height }
        }
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
            saveGeometry()
        }
    }

    private func saveGeometry() {
        let frame = panel.frame
        let defaults = UserDefaults.standard
        defaults.set(frame.origin.x, forKey: "combatStatsPanelX")
        defaults.set(frame.size.width, forKey: "combatStatsPanelWidth")
        if isMinimized {
            defaults.set(frame.maxY - expandedHeight, forKey: "combatStatsPanelY")
            defaults.set(expandedHeight, forKey: "combatStatsPanelHeight")
        } else {
            defaults.set(frame.origin.y, forKey: "combatStatsPanelY")
            expandedHeight = frame.size.height
            defaults.set(frame.size.height, forKey: "combatStatsPanelHeight")
        }
    }
}

extension Notification.Name {
    static let trackerContentChanged = Notification.Name("stonedeck.trackerContentChanged")
    /// 记牌器顶部控制栏的齿轮按钮：打开主界面「工具」并定位记牌器悬浮窗设置（对应 Firestone control-settings）。
    static let openTrackerSettings = Notification.Name("stonedeck.openTrackerSettings")
    /// 记牌器顶部控制栏的报告按钮：打开主界面「工具」并定位开发者诊断（对应 Firestone control-bug → 问题反馈页）。
    static let openTrackerDiagnostics = Notification.Name("stonedeck.openTrackerDiagnostics")
}
