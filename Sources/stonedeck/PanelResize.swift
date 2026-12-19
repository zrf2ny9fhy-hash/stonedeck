import AppKit
import QuartzCore

/// 无标题面板共享的八向缩放。命中测试与指针共用一套边缘定义。
final class PanelResizeHandleView: NSView {
    enum Edge: CaseIterable {
        case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight
        var cursor: NSCursor {
            if #available(macOS 15, *) {
                let p: NSCursor.FrameResizePosition
                switch self {
                case .left: p = .left
                case .right: p = .right
                case .top: p = .top
                case .bottom: p = .bottom
                case .topLeft: p = .topLeft
                case .topRight: p = .topRight
                case .bottomLeft: p = .bottomLeft
                case .bottomRight: p = .bottomRight
                }
                return .frameResize(position: p, directions: .all)
            }
            switch self {
            case .left, .right: return .resizeLeftRight
            case .top, .bottom: return .resizeUpDown
            case .topLeft, .bottomRight: return Self.descending
            case .topRight, .bottomLeft: return Self.ascending
            }
        }

        private static let descending = diagonal(-45)
        private static let ascending = diagonal(45)
        private static func diagonal(_ angle: CGFloat) -> NSCursor {
            let image = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { _ in
                var t = AffineTransform()
                t.translate(x: 12, y: 12)
                t.rotate(byDegrees: angle)
                let path = NSBezierPath()
                for x in [-9.0, 9.0] {
                    path.move(to: .zero)
                    path.line(to: CGPoint(x: x, y: 0))
                    path.relativeLine(to: CGPoint(x: -x/2, y: 4))
                    path.move(to: CGPoint(x: x, y: 0))
                    path.relativeLine(to: CGPoint(x: -x/2, y: -4))
                }
                path.transform(using: t)
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                NSColor.white.setStroke()
                path.lineWidth = 4
                path.stroke()
                NSColor.black.setStroke()
                path.lineWidth = 2
                path.stroke()
                return true
            }
            return NSCursor(image: image, hotSpot: CGPoint(x: 12, y: 12))
        }

        func resize(_ start: CGRect, delta: CGPoint, screen: CGRect, minimum: CGSize) -> CGRect {
            var f = start
            let maxW = max(minimum.width, screen.width - 8)
            let maxH = max(minimum.height, screen.height - 8)
            switch self {
            case .left, .topLeft, .bottomLeft:
                f.size.width = max(minimum.width, min(start.width - delta.x, maxW, start.maxX - screen.minX))
                f.origin.x = start.maxX - f.width
            case .right, .topRight, .bottomRight:
                f.size.width = max(minimum.width, min(start.width + delta.x, maxW, screen.maxX - start.minX))
            default: break
            }
            switch self {
            case .bottom, .bottomLeft, .bottomRight:
                f.size.height = max(minimum.height, min(start.height - delta.y, maxH, start.maxY - screen.minY))
                f.origin.y = start.maxY - f.height
            case .top, .topLeft, .topRight:
                f.size.height = max(minimum.height, min(start.height + delta.y, maxH, screen.maxY - start.minY))
            default: break
            }
            return f
        }
    }

    // 辅助面板收起后只保留标题拖动与两个按钮。
    private static weak var interacting: PanelResizeHandleView?
    static var interactionActive: Bool { interacting != nil }
    var auxiliary = false
    var resizeEnabled = true
    var onMoveEnd: (() -> Void)?
    private var moving = false
    private var pendingOrigin: CGPoint?
    private var moveLink: CADisplayLink?

    @objc private func displayMove(_ link: CADisplayLink) {
        guard link === moveLink else { return }
        flushMove()
    }

    private func flushMove() {
        guard let origin = pendingOrigin, let window else { return }
        pendingOrigin = nil
        if window.frame.origin != origin { window.setFrameOrigin(origin) }
    }

    private func stopTracking() {
        moveLink?.invalidate()
        moveLink = nil
        pendingOrigin = nil
        if Self.interacting === self { Self.interacting = nil }
        moving = false
        active = nil
        dragging = false
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopTracking() }
        super.viewWillMove(toWindow: newWindow)
    }

    private var overTitle = false
    private func title(at point: CGPoint) -> Bool {
        onMoveEnd != nil && !isHidden && bounds.contains(point)
            && point.y >= bounds.maxY - (auxiliary ? 28 : 30)
            && point.x < bounds.maxX - (auxiliary ? 54 : 120)
            && edge(at: point) == nil
    }

    var onUserResizeStart: (() -> Void)?
    var onUserResizeEnd: (() -> Void)?
    private var tracking: NSTrackingArea?
    private var hover: Edge?
    private var active: Edge?
    private var start = CGRect.zero
    private var mouse = CGPoint.zero
    private var screen = CGRect.zero
    private(set) var dragging = false
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func edge(at p: CGPoint) -> Edge? {
        guard resizeEnabled, !isHidden, bounds.contains(p) else { return nil }
        let dx = min(p.x, bounds.width - p.x)
        let dy = min(p.y, bounds.height - p.y)
        let left = p.x < bounds.midX, top = p.y > bounds.midY
        // 角区呈 L 形，标题按钮和滚动条留在内侧。
        if dx < 16 && dy < 16 && min(dx, dy) < 6 {
            return top ? (left ? .topLeft : .topRight) : (left ? .bottomLeft : .bottomRight)
        }
        if dy < (top ? 5 : 8) { return top ? .top : .bottom }
        if dx < (p.y > bounds.height - 32 ? 5 : 7) { return left ? .left : .right }
        return nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return edge(at: local) != nil || title(at: local) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved,
            .mouseEnteredAndExited, .cursorUpdate, .enabledDuringMouseDrag], owner: self)
        tracking = area
        addTrackingArea(area)
    }

    func pointCursor(_ event: NSEvent) {
        if moving { NSCursor.closedHand.set(); return }
        let local = convert(event.locationInWindow, from: nil)
        let next = active ?? edge(at: local)
        let inTitle = next == nil && title(at: local)
        if let next { next.cursor.set() }
        else if inTitle { NSCursor.openHand.set() }
        else if hover != nil || overTitle { NSCursor.arrow.set() }
        overTitle = inTitle
        hover = next
    }
    override func cursorUpdate(with event: NSEvent) { pointCursor(event) }
    override func mouseEntered(with event: NSEvent) { pointCursor(event) }
    override func mouseMoved(with event: NSEvent) { pointCursor(event) }
    override func mouseExited(with event: NSEvent) {
        if active == nil && !moving && (hover != nil || overTitle) {
            hover = nil
            overTitle = false
            NSCursor.arrow.set()
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        stopTracking()
        let local = convert(event.locationInWindow, from: nil)
        moving = title(at: local)
        active = edge(at: local)
        guard moving || active != nil else { return }
        Self.interacting = self
        start = window.frame
        screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? start
        mouse = window.convertPoint(toScreen: event.locationInWindow)
        pointCursor(event)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let now = window.convertPoint(toScreen: event.locationInWindow)
        let scale = window.backingScaleFactor
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let delta = CGPoint(x: snap(now.x - mouse.x), y: snap(now.y - mouse.y))
        if moving {
            let origin = CGPoint(x: start.minX + delta.x, y: start.minY + delta.y)
            // 首次立即响应，之后每次刷新只提交最后一个坐标。
            pendingOrigin = origin
            if moveLink == nil {
                dragging = true
                let link = displayLink(target: self, selector: #selector(displayMove(_:)))
                moveLink = link
                link.add(to: .main, forMode: .common)
                flushMove()
            }
            return
        }
        guard let active else { return }
        active.cursor.set()
        let next = active.resize(start, delta: delta, screen: screen, minimum: window.minSize)
        guard window.frame != next else { return }
        if !dragging { dragging = true; onUserResizeStart?() }
        window.setFrame(next, display: false)
        window.contentView?.needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        let complete = dragging ? (moving ? onMoveEnd : onUserResizeEnd) : nil
        if moving && dragging {
            mouseDragged(with: event)
            flushMove()
        }
        stopTracking()
        complete?()
        pointCursor(event)
    }
}

extension PanelResizeHandleView {
    /// 在隔离的 AppKit 面板中回放鼠标事件，不移动用户指针或写入偏好。
    static func smokeTest() {
        _ = NSApplication.shared
        let panel = TrackerPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 400),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.center()
        panel.minSize = NSSize(width: 200, height: 240)
        let start = panel.frame
        let view = PanelResizeHandleView()
        let holder = PanelContentView(hostingView: NSView(), resizeHandle: view)
        holder.frame = CGRect(origin: .zero, size: start.size)
        panel.contentView = holder
        var began = 0, ended = 0
        view.onUserResizeStart = { began += 1 }
        view.onUserResizeEnd = { ended += 1 }
        let cases: [(CGFloat, CGFloat, Edge, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (2,200,.left,12,0,-12,0),(298,200,.right,0,0,12,0),
            (150,398,.top,0,0,0,16),(150,2,.bottom,0,16,0,-16),
            (2,398,.topLeft,12,0,-12,16),(298,398,.topRight,0,0,12,16),
            (2,2,.bottomLeft,12,16,-12,-16),(298,2,.bottomRight,0,16,12,-16)
        ]
        for (x,y,side,dx,dy,dw,dh) in cases {
            panel.setFrame(start, display: false)
            holder.layoutSubtreeIfNeeded()
            let point = CGPoint(x: x, y: y)
            precondition(view.edge(at: point) == side && holder.hitTest(point) === view)
            func event(_ type: NSEvent.EventType, _ amount: CGFloat) -> NSEvent {
                let screenPoint = CGPoint(x: start.minX + x + 12 * amount, y: start.minY + y + 16 * amount)
                return NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: screenPoint),
                    modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            view.mouseMoved(with: event(.mouseMoved, 0))
            view.mouseDown(with: event(.leftMouseDown, 0))
            view.mouseDragged(with: event(.leftMouseDragged, 0.5))
            view.mouseDragged(with: event(.leftMouseDragged, 1))
            view.mouseUp(with: event(.leftMouseUp, 1))
            precondition(panel.frame == CGRect(x: start.minX + dx, y: start.minY + dy, width: 300 + dw, height: 400 + dh))
        }
        precondition(began == 8 && ended == 8)
        precondition(view.edge(at: CGPoint(x: 100, y: 100)) == nil)
        let limit = CGRect(x: -1400, y: -200, width: 1200, height: 850)
        let f = CGRect(x: -800, y: 0, width: 300, height: 400)
        let large = CGPoint(x: 5000, y: 5000)
        precondition(Edge.topRight.resize(f, delta: large, screen: limit, minimum: panel.minSize).maxX == limit.maxX)
        precondition(Edge.bottomLeft.resize(f, delta: large, screen: limit, minimum: panel.minSize).size == panel.minSize)
        var moves = 0
        view.onMoveEnd = { moves += 1 }
        for width: CGFloat in [232, 260] {
            let frame = CGRect(origin: start.origin, size: CGSize(width: width, height: 400))
            panel.setFrame(frame, display: false)
            holder.layoutSubtreeIfNeeded()
            precondition(holder.hitTest(CGPoint(x: 42, y: 385)) === view)
            precondition(holder.hitTest(CGPoint(x: width - 105, y: 385)) !== view)
            precondition(holder.hitTest(CGPoint(x: 42, y: 325)) !== view)
            func moveEvent(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
                let point = CGPoint(x: frame.minX + 42 + dx, y: frame.minY + 385)
                return NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: point),
                    modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            view.mouseDown(with: moveEvent(.leftMouseDown, 0))
            for dx: CGFloat in [-60, -84, 32, 64] {
                view.mouseDragged(with: moveEvent(.leftMouseDragged, dx))
                view.flushMove()
                precondition(panel.frame == frame.offsetBy(dx: dx, dy: 0))
            }
            for dx in 0..<100 { view.mouseDragged(with: moveEvent(.leftMouseDragged, CGFloat(dx))) }
            precondition(panel.frame == frame.offsetBy(dx: 64, dy: 0))
            view.mouseUp(with: moveEvent(.leftMouseUp, 43))
            precondition(panel.frame == frame.offsetBy(dx: 43, dy: 0) && !interactionActive)
            precondition(!view.dragging)
        }
        precondition(moves == 2 && began == 8 && ended == 8)
        print("MOVE PASS left/right, both widths, button exclusion, completion")
        print("RESIZE PASS 8 directions, 2 steps, bounds")
    }
}
