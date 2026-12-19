import AppKit
import SwiftUI
import Combine

@MainActor
final class BattlegroundsPoolController {
    private let panel: TrackerPanel
    private var observers = Set<AnyCancellable>()

    init(model: AppModel) {
        let frameName = "BattlegroundsPoolV1"
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let p = TrackerPanel(contentRect: NSRect(x: screen.maxX - 322, y: screen.maxY - 590,
                                                  width: 310, height: 575),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel = p
        p.title = "战棋卡池"
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.isRestorable = false
        p.acceptsMouseMovedEvents = true
        p.minSize = NSSize(width: 280, height: 320)
        _ = p.setFrameUsingName(frameName)
        if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: p.frame.midX, y: p.frame.maxY - 14)) }) {
            p.center()
        }

        let handle = PanelResizeHandleView(frame: .zero)
        handle.auxiliary = true
        handle.onMoveEnd = { [weak p] in p?.saveFrame(usingName: frameName) }
        handle.onUserResizeEnd = handle.onMoveEnd
        let close: () -> Void = { [weak model] in model?.poolPanelOpen = false }
        // 用户首次打开时再读取卡池、请求卡图。
        let host = NSHostingView<BattlegroundsPoolView?>(rootView: nil)
        host.sizingOptions = []
        let container = PanelContentView(hostingView: host, resizeHandle: handle)
        container.frame = NSRect(origin: .zero, size: p.frame.size)
        p.contentView = container

        model.$cardDBInfo.map(\.updatedAt).removeDuplicates().dropFirst()
            .sink { [weak host] revision in
                guard let host, host.rootView != nil else { return }
                host.rootView = BattlegroundsPoolView(revision: revision, onClose: close)
            }.store(in: &observers)
        let activated = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .map { _ in false }
        let changed = model.$streamMode.dropFirst().map { _ in false }
        model.$poolPanelOpen.removeDuplicates().merge(with: activated, changed)
            .receive(on: RunLoop.main)
            .sink { [weak model, weak p, weak host] opened in
                guard let model, let p else { return }
                let visible = model.poolPanelOpen && (model.streamMode || NSApp.isActive ||
                    HearthstoneApp.isFrontmost || (opened && !model.battlegroundsActive))
                if visible && !p.isVisible {
                    if let host, host.rootView == nil {
                        host.rootView = BattlegroundsPoolView(revision: model.cardDBInfo.updatedAt, onClose: close)
                    }
                    p.orderFrontRegardless()
                }
                if !visible && p.isVisible { p.orderOut(nil) }
            }.store(in: &observers)
    }
}
