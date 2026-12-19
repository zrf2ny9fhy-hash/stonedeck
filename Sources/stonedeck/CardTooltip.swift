import SwiftUI
import AppKit
import Combine
import StoneDeckCore

// MARK: - Hover tracking（悬浮面板是非激活面板，用 activeAlways 的 NSTrackingArea 才能收到鼠标进入/离开）

@MainActor
final class HoverTrackingView: NSView {
    var cardID: String?
    var mode: PlayMode = .unknown
    var onHover: ((String, Bool, NSRect, PlayMode) -> Void)?
    var onRowHover: ((Bool) -> Void)?
    let hoverToken = UUID()
    private var hovering = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        guard cardID != nil else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    /// 不拦截任何点击 / 滚轮，只负责悬停检测
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) {
        guard let cardID, !hovering else { return }
        hovering = true
        let rect: NSRect
        if let window { rect = window.convertToScreen(convert(bounds, to: nil)) } else { rect = .zero }
        onHover?(cardID, true, rect, mode)
        onRowHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard let cardID, hovering else { return }
        hovering = false
        onHover?(cardID, false, .zero, mode)
        onRowHover?(false)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, hovering, let cardID {
            hovering = false
            onHover?(cardID, false, .zero, mode)
            onRowHover?(false)
        }
        super.viewWillMove(toWindow: newWindow)
    }
}

/// 行内透明悬浮区：鼠标移入某一行（且该行是已知卡牌）时通知卡牌详情浮窗。
struct CardHoverArea: NSViewRepresentable {
    let cardID: String?
    var mode: PlayMode = .unknown
    var onRowHover: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> HoverTrackingView {
        let v = HoverTrackingView()
        v.cardID = cardID
        v.mode = mode
        v.onRowHover = onRowHover
        v.onHover = { [weak v] id, entering, rect, mode in
            // 离开事件可能来自已经过期的旧视图：只在仍是当前 cardID 时处理
            guard let v, v.cardID == id else { return }
            CardTooltipController.shared.handleHover(cardID: id, entering: entering, rowScreenRect: rect, mode: mode, token: v.hoverToken)
        }
        return v
    }

    func updateNSView(_ nsView: HoverTrackingView, context: Context) {
        nsView.onRowHover = onRowHover
        if nsView.cardID != cardID || nsView.mode != mode {
            nsView.cardID = cardID
            nsView.mode = mode
            nsView.needsLayout = true
            // cardID 从 nil 变成具体卡牌 / 视图被复用时，确保跟踪区域立即建立；
            // 否则鼠标移出时可能收不到 mouseExited，详情浮窗会一直留在屏幕上。
            nsView.updateTrackingAreas()
        }
    }
}

/// 详情浮窗里「衍生牌 / 来源」行的悬停检测。
/// 浮窗是非激活 NSPanel，SwiftUI `.onHover` 在部分情况下收不到事件；
/// 这里沿用 CardHoverArea 的 activeAlways NSTrackingArea 方案。
@MainActor
final class RelatedHoverTrackingView: NSView {
    var cardID: String?
    var mode: PlayMode = .unknown
    var onHover: ((Bool) -> Void)?
    private var hovering = false

    /// 内容切换后 SwiftUI 可能在同一鼠标位置复用/重建行，清掉旧的进入状态。
    func resetHoverState() {
        hovering = false
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        guard cardID != nil else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) {
        guard cardID != nil, !hovering else { return }
        hovering = true
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard hovering else { return }
        hovering = false
        onHover?(false)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, hovering {
            hovering = false
            onHover?(false)
        }
        super.viewWillMove(toWindow: newWindow)
    }
}

struct RelatedHoverArea: NSViewRepresentable {
    let cardID: String
    let mode: PlayMode
    let onHover: (Bool) -> Void

    func makeNSView(context: Context) -> RelatedHoverTrackingView {
        let v = RelatedHoverTrackingView()
        v.cardID = cardID
        v.mode = mode
        v.onHover = onHover
        return v
    }

    func updateNSView(_ nsView: RelatedHoverTrackingView, context: Context) {
        let cardChanged = nsView.cardID != cardID
        nsView.cardID = cardID
        nsView.mode = mode
        nsView.onHover = onHover
        if cardChanged {
            nsView.resetHoverState()
            nsView.updateTrackingAreas()
        }
    }
}

// MARK: - Content model

struct CardTooltipContent: Equatable {
    let cardID: String
    let mode: PlayMode
    let card: CardInfo
    let derived: [CardInfo]
    let relatedPool: [CardInfo]
    let generators: [CardInfo]
    let hiddenDerived: Int
    let hiddenRelatedPool: Int
    let hiddenGenerators: Int
    let standardOnly: Bool
    let arenaOnly: Bool
    let wildOnly: Bool
    let poolSeason: String?

    static func build(cardID: String, mode: PlayMode) -> CardTooltipContent? {
        let db = CardDB.shared
        guard let card = db.card(id: cardID) else { return nil }
        let standardOnly = mode.filtersDerivedByStandard
        let arenaOnly = mode == .arena
        let wildOnly = mode == .wild
        let format: CardFormat? = standardOnly ? .standard : (arenaOnly ? .arena : (wildOnly ? .wild : nil))
        let poolSeason: String? = format.flatMap { db.info().formatPools.pool(for: $0).season }
        let related = db.relatedPool(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly)
        return CardTooltipContent(
            cardID: cardID,
            mode: mode,
            card: card,
            derived: db.derivedCards(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly),
            relatedPool: related.cards,
            generators: db.generatorCards(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly),
            hiddenDerived: db.hiddenDerivedCount(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly),
            hiddenRelatedPool: related.hidden,
            hiddenGenerators: db.hiddenGeneratorCount(of: cardID, standardOnly: standardOnly, arenaOnly: arenaOnly, wildOnly: wildOnly),
            standardOnly: standardOnly,
            arenaOnly: arenaOnly,
            wildOnly: wildOnly,
            poolSeason: poolSeason
        )
    }
}

@MainActor
final class CardTooltipModel: ObservableObject {
    @Published var content: CardTooltipContent?
    /// 从「衍生牌」下钻到另一张牌时，显示可返回的原卡名称。
    @Published var backTitle: String?
    var onBack: (() -> Void)?
}

// MARK: - Controller（非激活、忽略鼠标事件的悬浮 NSPanel）

@MainActor
final class CardTooltipController {
    static let shared = CardTooltipController()

    static let panelWidth: CGFloat = 276

    private let model = CardTooltipModel()
    private let panel: NSPanel
    private let host: NSHostingView<CardTooltipView>

    private var pendingShow: DispatchWorkItem?
    private var pendingHide: DispatchWorkItem?
    private var pendingRelated: DispatchWorkItem?
    private var watchdog: Timer?
    private var lastAnchor: NSRect = .zero
    private var lastMode: PlayMode = .unknown
    /// 鼠标是否已经进入详情浮窗本身（浮窗现在可交互，用来悬停/点击「衍生牌」并返回原卡）。
    private var isMouseInsideTooltip = false
    private var tooltipOutsideTicks = 0
    /// 内容刚切换时鼠标仍停在同一位置：等鼠标真正移动后再接受「衍生牌」悬停，
    /// 否则新内容里同一位置的行会立刻再次触发切换，造成多张衍生牌来回跳。
    private var relatedHoverSuppressedMouse: NSPoint?
    /// 从原卡下钻到衍生牌时的返回栈（栈顶是上一张牌）。
    private var cardStack: [(cardID: String, mode: PlayMode)] = []

    private init() {
        let host = NSHostingView(rootView: CardTooltipView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: Self.panelWidth, height: 200)
        self.host = host

        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 200),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isFloatingPanel = true
        // 比悬浮记牌器面板（.statusBar）再高一层，保证压在面板与炉石窗口之上
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        // 现在需要接收鼠标事件：鼠标移到「衍生牌」行上时继续显示该衍生牌的详情。
        p.ignoresMouseEvents = false
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.isRestorable = false
        p.animationBehavior = .utilityWindow
        p.contentView = host
        self.panel = p
    }

    // MARK: Hover handling

    private var currentRowToken: UUID?
    func handleHover(cardID: String, entering: Bool, rowScreenRect: NSRect, mode: PlayMode, token: UUID) {
        if entering {
            currentRowToken = token
            pendingShow?.cancel()
            pendingShow = nil
            lastAnchor = rowScreenRect
            lastMode = mode
            pendingHide?.cancel()
            pendingHide = nil
            pendingRelated?.cancel()
            pendingRelated = nil
            resetNavigation()
            if panel.isVisible, model.content?.cardID == cardID, model.content?.mode == mode { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.currentRowToken == token else { return }
                self.present(cardID: cardID, mode: mode, anchor: rowScreenRect)
            }
            pendingShow = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        } else {
            guard currentRowToken == token else { return }
            currentRowToken = nil
            pendingShow?.cancel()
            pendingShow = nil
            pendingHide?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingHide = nil
                // 如果已经安排了新的显示（鼠标移到了另一行），就不要收起
                guard self.pendingShow == nil else { return }
                // 鼠标正在进入 / 已经在详情浮窗里：不要收起（详情里的衍生牌现在可悬停）。
                let mouse = NSEvent.mouseLocation
                if self.panel.isVisible, self.panel.frame.contains(mouse) { return }
                if self.isMouseInsideTooltip { return }
                self.hide()
            }
            pendingHide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
        }
    }

    /// 进入 / 离开详情浮窗本身。
    func setMouseInsideTooltip(_ inside: Bool) {
        isMouseInsideTooltip = inside
        tooltipOutsideTicks = 0
        if inside {
            pendingHide?.cancel()
            pendingHide = nil
        }
    }

    /// 悬停「衍生牌」行：改变内容前稍作等待，鼠标只是扫过时不会误切换。
    func scheduleRelated(cardID: String, mode: PlayMode) {
        if let suppressed = relatedHoverSuppressedMouse {
            let current = NSEvent.mouseLocation
            if hypot(current.x - suppressed.x, current.y - suppressed.y) < 3 {
                return
            }
            relatedHoverSuppressedMouse = nil
        }
        pendingRelated?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pendingRelated = nil
            self?.showRelated(cardID: cardID, mode: mode)
        }
        pendingRelated = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    func cancelRelated() {
        pendingRelated?.cancel()
        pendingRelated = nil
    }

    /// 把当前浮窗内容下钻到一张衍生牌（保留原卡返回栈，面板尺寸保持不变，内容自己滚动）。
    fileprivate func showRelated(cardID: String, mode: PlayMode) {
        guard let current = model.content, current.cardID != cardID else { return }
        cancelRelated()
        pendingShow?.cancel()
        pendingShow = nil
        pendingHide?.cancel()
        pendingHide = nil
        cardStack.append((current.cardID, current.mode))
        model.backTitle = CardDB.shared.displayName(for: current.cardID)
        model.onBack = { [weak self] in self?.goBack() }
        present(cardID: cardID, mode: mode, anchor: lastAnchor, resize: false)
    }

    private func goBack() {
        guard let previous = cardStack.popLast() else {
            model.backTitle = nil
            model.onBack = nil
            return
        }
        if let top = cardStack.last {
            model.backTitle = CardDB.shared.displayName(for: top.cardID)
            model.onBack = { [weak self] in self?.goBack() }
        } else {
            model.backTitle = nil
            model.onBack = nil
        }
        present(cardID: previous.cardID, mode: previous.mode, anchor: lastAnchor, resize: false)
    }

    private func resetNavigation() {
        cardStack.removeAll()
        model.backTitle = nil
        model.onBack = nil
    }

    /// 面板被隐藏 / 切换对局时强制收起
    func dismissAll() {
        currentRowToken = nil
        pendingShow?.cancel()
        pendingShow = nil
        pendingHide?.cancel()
        pendingHide = nil
        pendingRelated?.cancel()
        pendingRelated = nil
        hide()
    }

    /// 卡牌库或模式云变化后，如果浮窗正显示着，刷新内容（例如点击了“更新卡牌库”）
    func refreshIfVisible() {
        guard panel.isVisible, let c = model.content else { return }
        present(cardID: c.cardID, mode: c.mode, anchor: lastAnchor)
    }

    private func hide() {
        stopWatchdog()
        pendingRelated?.cancel()
        pendingRelated = nil
        isMouseInsideTooltip = false
        resetNavigation()
        if model.content != nil {
            // 让内容淡出：先缩成不可见再清理
            panel.alphaValue = 0
            panel.orderOut(nil)
            panel.alphaValue = 1
            model.content = nil
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func present(cardID: String, mode: PlayMode, anchor: NSRect, resize: Bool = true) {
        pendingShow = nil
        guard let content = CardTooltipContent.build(cardID: cardID, mode: mode) else {
            hide()
            return
        }
        if content != model.content {
            model.content = content
            // 内容切换后要求鼠标先移动，避免同一位置的新列表行自动连续切换。
            relatedHoverSuppressedMouse = NSEvent.mouseLocation
        }
        // 拉取完整卡牌大图（512×776）
        CardArtStore.shared.requestRender(cardID)
        if resize || !panel.isVisible {
            layout(anchor: anchor, mode: mode)
        }
        startWatchdog()
    }

    // MARK: 悬停看门狗
    //
    // 面板是非激活的 NSPanel，鼠标离开时偶尔收不到 mouseExited（尤其是快速移走、
    // 行视图被 SwiftUI 复用、或指针直接移出 App 窗口时）。这里用屏幕鼠标位置做兜底：
    // 只要指针已经不在当前行范围内，就自动收起详情，避免浮窗一直挂在屏幕上。

    private func startWatchdog() {
        guard watchdog == nil else { return }
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.watchdogTick() }
        }
        RunLoop.main.add(t, forMode: .common)
        watchdog = t
    }

    private func stopWatchdog() {
        watchdog?.invalidate()
        watchdog = nil
    }

    private func watchdogTick() {
        guard panel.isVisible, model.content != nil else {
            stopWatchdog()
            return
        }
        // 正在切换到另一行：等新的 pendingShow 生效，不要抢着隐藏。
        guard pendingShow == nil else { return }
        guard pendingHide == nil else { return }
        let mouse = NSEvent.mouseLocation
        // 鼠标在详情浮窗里（可能正在看衍生牌）：保持显示。
        if panel.frame.contains(mouse) {
            isMouseInsideTooltip = true
            tooltipOutsideTicks = 0
            return
        }
        // 从行上移到浮窗有一个极短的过渡；给几帧宽限，避免刚移进浮窗就被收起。
        if isMouseInsideTooltip {
            tooltipOutsideTicks += 1
            if tooltipOutsideTicks < 3 { return }
            isMouseInsideTooltip = false
        }
        tooltipOutsideTicks = 0
        let rect = lastAnchor.insetBy(dx: -2, dy: -2)
        guard !rect.contains(mouse) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingHide = nil
            guard self.panel.isVisible, self.model.content != nil else { return }
            guard self.pendingShow == nil else { return }
            let now = NSEvent.mouseLocation
            if self.panel.isVisible, self.panel.frame.contains(now) { return }
            if self.isMouseInsideTooltip { return }
            if !self.lastAnchor.insetBy(dx: -2, dy: -2).contains(now) {
                self.hide()
            }
        }
        pendingHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func layout(anchor: NSRect, mode: PlayMode) {
        host.layoutSubtreeIfNeeded()
        let fit = host.fittingSize
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = Self.panelWidth
        let maxHeight = max(200, vf.height - 36)
        let height = min(max(fit.height, 120), maxHeight)

        let margin: CGFloat = 10
        let gap: CGFloat = 8
        var x: CGFloat
        if anchor.midX > vf.midX {
            // 我方（右侧）面板：浮窗放在行左侧
            x = anchor.minX - width - margin
            if x < vf.minX + gap { x = anchor.maxX + margin }
        } else {
            x = anchor.maxX + margin
            if x + width > vf.maxX - gap { x = anchor.minX - width - margin }
        }
        x = min(max(x, vf.minX + gap), vf.maxX - width - gap)
        var y = anchor.midY - height / 2
        y = min(max(y, vf.minY + gap), vf.maxY - height - gap)

        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: width, height: height), display: true)
        if !panel.isVisible {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
    }
}

// MARK: - Tooltip view

struct CardTooltipView: View {
    @ObservedObject var model: CardTooltipModel

    var body: some View {
        VStack(spacing: 0) {
            if let backTitle = model.backTitle {
                HStack(spacing: 5) {
                    Button {
                        model.onBack?()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 9, weight: .heavy))
                            Text("返回 \(backTitle)")
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .foregroundStyle(TooltipTheme.text)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                    Text("衍生牌")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(TooltipTheme.faint)
                }
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(TooltipTheme.bar)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(TooltipTheme.line).frame(height: 1)
                }
            }
            if let content = model.content {
                CardTooltipBody(content: content)
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .frame(width: CardTooltipController.panelWidth)
        .environment(\.colorScheme, .dark)
        .onHover { hovering in
            CardTooltipController.shared.setMouseInsideTooltip(hovering)
        }
    }
}

private enum TooltipTheme {
    static let top = Color(hex: 0x16203A)
    static let bottom = Color(hex: 0x0A0F1B)
    static let bar = Color(hex: 0x1B2740)
    static let row = Color(hex: 0x111A2C)
    static let line = Color(hex: 0x2E3D58)
    static let accent = Color(hex: 0xF7C55A)
    static let text = Color(hex: 0xF2F5FB)
    static let dim = Color(hex: 0x9AA7BE)
    static let faint = Color(hex: 0x6E7B93)
}

struct CardTooltipBody: View {
    let content: CardTooltipContent
    /// 悬停「衍生牌 / 生成来源」行时是否继续下钻到该卡详情（局内详情浮窗开启；卡组详情侧栏可关闭）。
    var interactiveRelated: Bool = true
    @State var grid = true

    private var card: CardInfo { content.card }

    private static let rarities: Set<String> = ["普通", "稀有", "史诗", "传说"]

    private var rarityText: String? {
        guard let r = card.rarity else { return nil }
        let label = rarityLabel(r)
        return Self.rarities.contains(label) ? label : nil
    }

    private var metaLine: String {
        var parts: [String] = []
        let type = CardText.typeName(card.type)
        if !type.isEmpty { parts.append(type) }
        if let label = rarityText { parts.append(label) }
        if let set = card.set, !set.isEmpty { parts.append(CardText.setDisplayName(set)) }
        if content.mode != .battlegrounds {
            let cls = card.classNames.compactMap { HeroClass(rawValue: $0) }.filter { $0 != .neutral }
            if let first = cls.first { parts.append(first.displayName) }
        }
        return parts.joined(separator: " · ")
    }

    private var statLine: String? {
        var parts: [String] = []
        if content.mode == .battlegrounds {
            // 战棋牌的法费力来自卡库 0（酒馆费用是动态的）；改显示星级，别写成「费用 0」。
            if let tier = card.techLevel, tier > 0 { parts.append("\(tier) 星") }
            if let atk = card.attack, let hp = card.health { parts.append("\(atk) 攻 / \(hp) 血") }
            if let dur = card.durability { parts.append("耐久 \(dur)") }
            if let armor = card.armor, armor > 0 { parts.append("护甲 \(armor)") }
            return parts.isEmpty ? nil : parts.joined(separator: "   ")
        }
        if let cost = card.cost { parts.append("费用 \(cost)") }
        if let atk = card.attack, let hp = card.health { parts.append("\(atk) 攻 / \(hp) 血") }
        if let dur = card.durability { parts.append("耐久 \(dur)") }
        if let armor = card.armor, armor > 0 { parts.append("护甲 \(armor)") }
        return parts.isEmpty ? nil : parts.joined(separator: "   ")
    }

    /// 详情里的卡牌文本：把模板占位符 `{0}` 换成衍生令牌的身材（如「召唤三个1/1的白银之手新兵」），再清理富文本
    private var displayText: String {
        var raw = card.text ?? ""
        if raw.contains("{0}") {
            if let token = content.derived.first(where: { ($0.type ?? "").uppercased() == "MINION" && $0.attack != nil && $0.health != nil }),
               let atk = token.attack, let hp = token.health {
                raw = raw.replacingOccurrences(of: "{0}", with: "\(atk)/\(hp)")
            }
        }
        return CardText.stripMarkup(raw)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    cardImage
                    infoBlock
                    let hasDerived = !content.derived.isEmpty || content.hiddenDerived > 0
                    let hasRelatedPool = !content.relatedPool.isEmpty || content.hiddenRelatedPool > 0
                    if hasDerived || (!hasRelatedPool && content.generators.isEmpty) {
                        relatedSection(
                            title: "衍生牌",
                            count: content.derived.count,
                            cards: content.derived,
                            hidden: content.hiddenDerived,
                            emptyText: "没有收录到这张牌的固定衍生牌或相关卡牌"
                        )
                    }
                    if hasRelatedPool {
                        relatedSection(
                            title: "相关卡牌",
                            count: content.relatedPool.count,
                            cards: content.relatedPool,
                            hidden: content.hiddenRelatedPool,
                            emptyText: "没有匹配到可发现或获取的相关卡牌"
                        )
                    }
                    if !content.generators.isEmpty || content.hiddenGenerators > 0 {
                        relatedSection(
                            title: "生成 / 召唤来源",
                            count: content.generators.count,
                            cards: content.generators,
                            hidden: content.hiddenGenerators,
                            emptyText: "没有收录到能生成它的卡牌"
                        )
                    }
                    modeFootnote
                }
                .padding(.bottom, 8)
            }
            .frame(maxHeight: 760)
        }
        .background(
            ZStack {
                LinearGradient(colors: [TooltipTheme.top, TooltipTheme.bottom], startPoint: .top, endPoint: .bottom)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        )
    }

    // MARK: Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "rectangle.portrait.on.rectangle.portrait.angled")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(TooltipTheme.accent)
            Text("卡牌详情")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(TooltipTheme.text.opacity(0.9))
            Spacer(minLength: 4)
            if !content.derived.isEmpty || !content.relatedPool.isEmpty || !content.generators.isEmpty {
                Button {
                    CardTooltipController.shared.cancelRelated()
                    grid.toggle()
                } label: {
                    Label(grid ? "列表" : "卡图", systemImage: grid ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(TooltipTheme.accent)
                        .padding(.horizontal, 5).frame(height: 18)
                        .background(RoundedRectangle(cornerRadius: 4).fill(TooltipTheme.accent.opacity(0.11)))
                }.buttonStyle(.plain).help("切换关联牌视图")
            }
            if !content.mode.shortName.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: modeIcon)
                        .font(.system(size: 8, weight: .bold))
                    Text(content.mode.shortName).fixedSize().help(content.mode.displayName)
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(content.mode.filtersDerivedByStandard ? Color(hex: 0x7CC4FF) : Color(hex: 0xF7C55A))
                .padding(.horizontal, 5)
                .frame(height: 16)
                .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill((content.mode.filtersDerivedByStandard ? Color(hex: 0x3A86FF) : Color(hex: 0xF7C55A)).opacity(0.16)))
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder((content.mode.filtersDerivedByStandard ? Color(hex: 0x3A86FF) : Color(hex: 0xF7C55A)).opacity(0.35), lineWidth: 0.8))
            }
            Text(content.standardOnly || content.arenaOnly || content.wildOnly ? "当前卡池"
                 : (content.mode == .battlegrounds ? "战棋卡池" : "全部卡牌"))
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(TooltipTheme.faint)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(TooltipTheme.bar)
        .overlay(alignment: .bottom) { Rectangle().fill(TooltipTheme.line).frame(height: 1) }
    }

    private var modeIcon: String {
        switch content.mode {
        case .standard: return "checkmark.seal.fill"
        case .wild: return "flame.fill"
        case .arena: return "trophy.fill"
        case .tavernBrawl: return "sparkles"
        default: return "gamecontroller.fill"
        }
    }

    // MARK: Card image + info

    private var compactArt: Bool {
        grid && content.derived.count + content.relatedPool.count + content.generators.count >= 2
    }

    private var cardImage: some View {
        ZStack {
            TooltipCardRender(cardID: content.cardID)
                .frame(width: compactArt ? 165 : 242, height: compactArt ? 250 : 366)
                .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private var infoBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(card.name)
                    .font(.system(size: 13.5, weight: .heavy))
                    .foregroundStyle(TooltipTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                if let label = rarityText {
                    Text(label)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(rarityColor(card.rarity))
                }
            }
            Text(metaLine)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(TooltipTheme.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let statLine {
                Text(statLine)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(TooltipTheme.faint)
            }
            let text = displayText
            if !text.isEmpty {
                Text(text)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(TooltipTheme.text.opacity(0.92))
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 11)
        .padding(.top, 6)
        .padding(.bottom, 9)
    }

    private func rarityColor(_ rarity: String?) -> Color {
        switch (rarity ?? "").uppercased() {
        case "LEGENDARY": return Color(hex: 0xF7A23B)
        case "EPIC": return Color(hex: 0xB47CFF)
        case "RARE": return Color(hex: 0x56A9FF)
        default: return TooltipTheme.dim
        }
    }

    // MARK: Related cards

    @ViewBuilder
    private func relatedSection(title: String, count: Int, cards: [CardInfo], hidden: Int, emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Rectangle().fill(TooltipTheme.line).frame(height: 1)
                Text("\(title) (\(count))")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(TooltipTheme.accent)
                    .fixedSize()
                if hidden > 0 {
                    Text("环境外 \(hidden) 张")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(TooltipTheme.faint)
                        .fixedSize()
                }
                Rectangle().fill(TooltipTheme.line).frame(height: 1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)

            if cards.isEmpty {
                Text(emptyText)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(TooltipTheme.faint)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                    .fixedSize(horizontal: false, vertical: true)
            } else if grid {
                RelatedCardGrid(cards: cards, mode: content.mode, interactive: interactiveRelated)
                    .id(content.cardID + title)
                    .padding(.horizontal, 8).padding(.bottom, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, c in
                        TooltipRelatedRow(card: c, mode: content.mode, interactive: interactiveRelated)
                        if index < cards.count - 1 {
                            Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1)
                        }
                    }
                }
                .background(TooltipTheme.row)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var modeFootnote: some View {
        if content.standardOnly {
            HStack(alignment: .top, spacing: 4) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0x7CC4FF))
                Text(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators > 0
                     ? "当前是标准模式：已隐藏 \(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators) 张不在标准系列池里的卡牌；切到乱斗等无环境池模式可见全部。"
                     : "当前是标准模式：只显示标准系列合法的衍生牌、相关牌与来源。")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(TooltipTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            .padding(.top, 4)
        } else if content.arenaOnly {
            HStack(alignment: .top, spacing: 4) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xF7C55A))
                Text(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators > 0
                     ? "当前是竞技场：已隐藏 \(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators) 张不在 \(content.poolSeason ?? "当前") 系列池里的卡牌；只显示当前竞技场环境。"
                     : "当前是竞技场：衍生牌、相关牌与来源按 \(content.poolSeason ?? "当前") 的系列池筛选。")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(TooltipTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            .padding(.top, 4)
        } else if content.wildOnly {
            HStack(alignment: .top, spacing: 4) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xF7C55A))
                Text(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators > 0
                     ? "当前是狂野：已隐藏 \(content.hiddenDerived + content.hiddenRelatedPool + content.hiddenGenerators) 张不在狂野环境中的卡牌。"
                     : "当前是狂野：衍生牌、相关牌与来源按狂野环境系列池筛选。")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(TooltipTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            .padding(.top, 4)
        }
    }
}

/// 详情里的完整卡牌大图：未载入时先用宽幅卡图占位，下载完成后替换。
struct TooltipCardRender: View {
    let cardID: String
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: 0x101828))
                    .overlay(
                        VStack(spacing: 8) {
                            CardArtThumb(cardID: cardID)
                                .frame(width: 190, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.small)
                                Text("正在载入卡图…")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(TooltipTheme.dim)
                            }
                        }
                    )
            }
        }
        .onAppear {
            if image == nil { image = CardArtStore.shared.renderImage(for: cardID) }
            CardArtStore.shared.requestRender(cardID)
        }
        .onReceive(CardArtStore.shared.$renderRevision) { _ in
            if image == nil, let loaded = CardArtStore.shared.renderImage(for: cardID) {
                withAnimation(.easeOut(duration: 0.15)) { image = loaded }
            }
        }
        // 鼠标移到另一张牌：立即换成新卡的大图（没有则先显示占位，等下载完替换）
        .onChange(of: cardID) { _, newID in
            image = CardArtStore.shared.renderImage(for: newID)
            CardArtStore.shared.requestRender(newID)
        }
    }
}

/// 衍生牌 / 来源列表里的一行：费用方块 + 名称 + 随从身材（或法术/武器标注）
struct TooltipRelatedRow: View {
    let card: CardInfo
    var mode: PlayMode = .unknown
    var interactive: Bool = false
    @State private var hovering = false

    private var isMinion: Bool { (card.type ?? "").uppercased() == "MINION" }

    private var trailing: String {
        if isMinion, let a = card.attack, let h = card.health { return "\(a) / \(h)" }
        if let d = card.durability { return "耐久 \(d)" }
        switch (card.type ?? "").uppercased() {
        case "SPELL": return "法术"
        case "WEAPON": return "武器"
        case "LOCATION": return "地标"
        default: return ""
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            TrackerCostTile(cost: card.cost ?? 0, cardID: card.id)
            Text(card.name)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(TooltipTheme.text)
                .lineLimit(1)
                .padding(.leading, 5)
            Spacer(minLength: 4)
            if !trailing.isEmpty {
                Text(trailing)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(TooltipTheme.dim)
                    .fixedSize()
                    .padding(.trailing, 7)
            }
        }
        .frame(height: 23)
        .help(card.plainText.isEmpty ? card.name : "\(card.name)\n\(card.plainText)")
        .background(hovering && interactive ? Color.white.opacity(0.06) : Color.clear)
        .background(
            RelatedHoverArea(cardID: card.id, mode: mode) { inside in
                hovering = inside
                guard interactive else { return }
                if inside {
                    CardTooltipController.shared.scheduleRelated(cardID: card.id, mode: mode)
                } else {
                    CardTooltipController.shared.cancelRelated()
                }
            }
        )
    }
}


/// 分页仅向已有卡图缓存请求当前四张。点击才下钻，允许光标在多张牌之间来回比较。
private struct RelatedCardGrid: View {
    let cards: [CardInfo]
    let mode: PlayMode
    let interactive: Bool
    @State private var page = 0
    @State private var hover: String?

    var body: some View {
        let pages = (cards.count + 3) / 4
        let current = min(page, max(0, pages - 1))
        VStack(spacing: 5) {
            if pages > 1 {
                HStack {
                    Button { page = current - 1 } label: { Image(systemName: "chevron.left").frame(width: 30, height: 18) }
                        .disabled(current == 0).accessibilityLabel("上一组")
                    Text("\(current + 1) / \(pages)").monospacedDigit()
                    Button { page = current + 1 } label: { Image(systemName: "chevron.right").frame(width: 30, height: 18) }
                        .disabled(current + 1 >= pages).accessibilityLabel("下一组")
                }.font(.system(size: 10, weight: .bold)).buttonStyle(.plain).foregroundStyle(TooltipTheme.dim)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                ForEach(cards.dropFirst(current * 4).prefix(4), id: \.id) { card in
                    Button {
                        CardTooltipController.shared.showRelated(cardID: card.id, mode: mode)
                    } label: {
                        VStack(spacing: 2) {
                            RelatedPreviewArt(card: card)
                                .frame(height: 152)
                            HStack(spacing: 3) {
                                Text(card.cost.map(String.init) ?? "–").foregroundStyle(Palette.blue)
                                Text(card.name).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(TooltipTheme.text)
                            }.font(.system(size: 10, weight: .semibold))
                        }
                        .padding(.vertical, 4).padding(.horizontal, 3)
                        .frame(maxWidth: .infinity)
                        .background(TooltipTheme.row)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(hover == card.id ? TooltipTheme.accent : TooltipTheme.line))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(!interactive)
                    .onHover { inside in hover = inside ? card.id : nil }
                    .help(card.name + "\n" + card.plainText)
                }
            }
        }
    }
}

private struct RelatedPreviewArt: View {
    let card: CardInfo
    @State private var image: NSImage?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                VStack(spacing: 6) {
                    CardArtThumb(cardID: card.id).frame(height: 32).clipped()
                    Text(card.plainText.isEmpty ? card.name : card.plainText)
                        .font(.system(size: 10)).lineLimit(6).foregroundStyle(TooltipTheme.dim)
                }.padding(5)
            }
        }
        .onAppear {
            image = CardArtStore.shared.renderImage(for: card.id)
            if image == nil { CardArtStore.shared.requestRender(card.id) }
        }
        .onReceive(CardArtStore.shared.$renderRevision) { _ in
            if image == nil { image = CardArtStore.shared.renderImage(for: card.id) }
        }
    }
}
