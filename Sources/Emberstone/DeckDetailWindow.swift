import AppKit
import SwiftUI
import EmberstoneCore

/// 卡组详情改为独立 macOS 窗口（与主控制台同一套窗口外观：隐藏标题栏、左上角标准
/// 关闭 / 最小化 / 缩放按钮、可拖动、可缩放，内容跟随窗口边缘铺满）。
@MainActor
final class DeckDetailWindowManager: NSObject, NSWindowDelegate {
    static let shared = DeckDetailWindowManager()

    private var window: NSWindow?
    private var host: NSHostingView<DeckDetailView>?
    private weak var model: AppModel?
    private let frameKey = "deckDetailFrameRect"

    private let defaultSize = NSSize(width: 960, height: 700)
    private let minSize = NSSize(width: 840, height: 600)

    private override init() {
        super.init()
    }

    func show(model: AppModel, target: DeckDetailTarget, statsLadder: RankedLadder? = nil) {
        self.model = model
        let view = DeckDetailView(model: model, target: target, statsLadder: statsLadder)
        if let window, let host {
            // 已经开着：换内容，保持当前窗口位置/大小
            host.rootView = view
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "卡组详情 · \(AppVersion.short)"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.backgroundColor = NSColor(srgbRed: 0.05, green: 0.06, blue: 0.09, alpha: 1)
        w.minSize = minSize
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.collectionBehavior = [.fullScreenPrimary]
        w.delegate = self

        let hosting = NSHostingView(rootView: view)
        hosting.frame = w.contentView?.bounds ?? NSRect(origin: .zero, size: defaultSize)
        hosting.autoresizingMask = [.width, .height]
        w.contentView = hosting

        self.window = w
        self.host = hosting

        if let saved = UserDefaults.standard.string(forKey: frameKey).map(NSRectFromString),
           let valid = validatedFrame(saved) {
            w.setFrame(valid, display: false)
        } else {
            w.setFrame(Self.defaultFrame(for: defaultSize, minSize: minSize), display: false)
        }

        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func closeAll() {
        window?.close()
    }

    // MARK: - Frame

    private static func defaultFrame(for size: NSSize, minSize: NSSize) -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return NSRect(origin: .zero, size: size) }
        let width = min(max(size.width, minSize.width), vf.width)
        let height = min(max(size.height, minSize.height), vf.height)
        return NSRect(x: vf.midX - width / 2, y: vf.midY - height / 2, width: width, height: height)
    }

    private func validatedFrame(_ frame: NSRect) -> NSRect? {
        guard frame.width >= minSize.width, frame.height >= minSize.height else { return nil }
        for screen in NSScreen.screens {
            let vf = screen.visibleFrame
            let inter = frame.intersection(vf)
            if inter.width >= 460 && inter.height >= 200 {
                var fixed = frame
                if fixed.maxY > vf.maxY { fixed.origin.y = vf.maxY - fixed.height }
                if fixed.minY < vf.minY { fixed.origin.y = vf.minY }
                if fixed.minX < vf.minX { fixed.origin.x = vf.minX }
                if fixed.maxX > vf.maxX { fixed.origin.x = vf.maxX - fixed.width }
                return fixed
            }
        }
        return nil
    }

    private func saveFrame() {
        guard let window, window.isVisible else { return }
        guard let valid = validatedFrame(window.frame) else { return }
        UserDefaults.standard.set(NSStringFromRect(valid), forKey: frameKey)
    }

    func windowWillClose(_ notification: Notification) { saveFrame() }
    func windowDidEndLiveResize(_ notification: Notification) { saveFrame() }
    func windowDidMove(_ notification: Notification) { saveFrame() }
}
