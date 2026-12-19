import AppKit
import SwiftUI
import StoneDeckCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = AppModel()
    private var statusItem: NSStatusItem?
    private var overlayController: OverlayWindowController?
    private var effectsController: GlobalEffectsPanelController?
    private var poolController: BattlegroundsPoolController?
    private var battlegroundsHoverController: BattlegroundsHoverController?
    private var combatStatsController: CombatStatsPanelController?
    private var boardHandOverlayController: BoardHandOverlayController?
    private var deckSelectionWatcher: DeckSelectionWatcher?
    private var cardHoverWatcher: CardHoverWatcher?
    private var rankMedalWatcher: RankMedalWatcher?
    private var dashboardController: DashboardWindowController?
    private var quitKeyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 常规 App 策略：在 Dock 显示 stonedeck 图标，菜单栏状态项仍保留。
        NSApp.setActivationPolicy(.regular)
        // 单实例保护：用户可能复制了多个 stonedeck.app（例如「stonedeck 2.app」）。
        // 多个副本会各自创建悬浮窗，看起来像是「进入新局不停弹出好几个插件」。
        // 新启动的实例接管：结束其它同 bundle id 的旧实例，再由当前实例独占日志与悬浮窗。
        terminateOtherInstances()
        overlayController = OverlayWindowController(model: model)
        effectsController = GlobalEffectsPanelController(model: model)
        combatStatsController = CombatStatsPanelController(model: model)
        poolController = BattlegroundsPoolController(model: model)
        battlegroundsHoverController = BattlegroundsHoverController(model: model)
        boardHandOverlayController = BoardHandOverlayController(model: model)
        dashboardController = DashboardWindowController(model: model)
        setupStatusItem()
        setupMainMenu()
        installQuitKeyMonitor()
        Diagnostics.shared.onMarked = { [weak self] in
            guard let button = self?.statusItem?.button else { return }
            let icon = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "已标记")
            icon?.isTemplate = true
            button.image = icon
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                guard button.image === icon else { return }
                button.image = NSImage(systemSymbolName: "flame.fill", accessibilityDescription: "stonedeck")
                button.image?.isTemplate = true
            }
        }
        Diagnostics.shared.start(model)

        // 记牌器顶部控制栏（映射对齐 Firestone control-bug / control-settings）：
        // bug → 主界面 › 工具 › 开发者诊断；齿轮 → 主界面 › 工具 › 记牌器悬浮窗设置。
        NotificationCenter.default.addObserver(forName: .openTrackerDiagnostics, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.model.requestDashboardTool(.diagnostics)
                self?.dashboardController?.show()
            }
        }
        NotificationCenter.default.addObserver(forName: .openTrackerSettings, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.model.requestDashboardTool(.overlaySettings)
                self?.dashboardController?.show()
            }
        }

        let args = CommandLine.arguments
        let env = ProcessInfo.processInfo.environment
        let wantsDemo = args.contains("--demo") || env["STONEDECK_DEMO"] == "1"
        let hideDashboard = args.contains("--no-dashboard") || env["STONEDECK_NO_DASHBOARD"] == "1"
        if wantsDemo {
            model.startDemo()
        }
        if !hideDashboard {
            dashboardController?.show()
        }
        showFirstRunRestartPromptIfNeeded()
        // 首次提示结束后再启动屏幕跟随，避免首次提示与屏幕录制授权弹窗叠在一起。
        deckSelectionWatcher = DeckSelectionWatcher(model: model)
        cardHoverWatcher = CardHoverWatcher(model: model)
        rankMedalWatcher = RankMedalWatcher(model: model)
        // 由启动参数主动请求一次屏幕录制（正常使用仍只走控制台按钮，不自动弹）。
        if args.contains("--request-screen") {
            model.requestScreenCaptureAuthorization()
        }
    }

    /// 第一次使用：只有在炉石已经先于我们启动时才提示重启（log.config 只会在炉石启动时读取）。
    /// 如果先打开 stonedeck 再打开炉石，炉石启动时会自然读取配置，不需要任何提醒。
    private func showFirstRunRestartPromptIfNeeded() {
        guard !isPreviewMode else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "didShowFirstRunRestartPrompt") else { return }
        defaults.set(true, forKey: "didShowFirstRunRestartPrompt")
        model.refreshLogConfig()
        guard model.hearthstoneRunning else { return }

        if !model.logConfigEnabled {
            let alert = NSAlert()
            alert.messageText = "首次使用 stonedeck"
            alert.informativeText = """
            需要让炉石写出日志才能读取对局和套牌。当前炉石已经打开；写入配置后请完全退出并重新启动炉石。

            如果你先打开 stonedeck、再打开炉石，则炉石启动时会自动读取配置，不需要重启。
            """
            alert.addButton(withTitle: "写入日志配置")
            alert.addButton(withTitle: "稍后")
            if alert.runModal() == .alertFirstButtonReturn {
                model.enableLogging()
                if model.hearthstoneNeedsRestart { showRestartHearthstoneAlert() }
            }
        } else if model.hearthstoneNeedsRestart {
            showRestartHearthstoneAlert()
        }
    }

    private func showRestartHearthstoneAlert() {
        let alert = NSAlert()
        alert.messageText = "请完全退出并重新启动炉石"
        alert.informativeText = "日志配置已经写入，但当前运行的炉石是在配置写入前启动的，不会补写日志。请按 ⌘Q 完全退出炉石后重新打开；重新进入选牌页即可自动读取套牌。"
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    private var isPreviewMode: Bool {
        CommandLine.arguments.contains("--snapshot") || CommandLine.arguments.contains("--render-icon")
    }
    /// 退出其它正在运行的 stonedeck 副本。旧副本没有单实例保护，必须先由新实例把它们关掉。
    private func terminateOtherInstances() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != myPID }
        guard !others.isEmpty else { return }
        for app in others { app.terminate() }
        let deadline = Date().addingTimeInterval(1.2)
        while Date() < deadline, others.contains(where: { !$0.isTerminated }) {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        for app in others where !app.isTerminated {
            app.forceTerminate()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let quitKeyMonitor {
            NSEvent.removeMonitor(quitKeyMonitor)
        }
        model.stopDemoForTermination()
    }

    /// 右键 Dock 图标的菜单：退出动作统一合并成一个「强制退出」。
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let open = NSMenuItem(title: "打开主界面", action: #selector(openDashboard), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        let force = NSMenuItem(title: "强制退出", action: #selector(forceQuitApp), keyEquivalent: "")
        force.target = self
        menu.addItem(force)
        return menu
    }

    /// 用户关闭图控制台后，App 仍作为菜单栏工具常驻；再次点击 Finder/Dock 里的图标时，
    /// 必须把主界面重新叫出来，否则看起来像“打不开”。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        dashboardController?.show()
        return true
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "flame.fill", accessibilityDescription: "stonedeck")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "\(AppVersion.title) · 炉石记牌器"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// 菜单栏 accessory App 没有系统默认的“应用”菜单时，Cmd+Q 不会退出。
    /// 补上应用菜单并加本地键盘监听，主界面或弹窗有焦点时按 Cmd+Q 会直接退出 stonedeck。
    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        let quit = NSMenuItem(title: "强制退出", action: #selector(forceQuitApp), keyEquivalent: "q")
        quit.target = self
        appMenu.addItem(quit)
        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    private func installQuitKeyMonitor() {
        quitKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.command),
               !flags.contains(.option), !flags.contains(.control), !flags.contains(.shift),
               event.charactersIgnoringModifiers?.lowercased() == "q" {
                self?.forceQuitApp()
                return nil
            }
            return event
        }
    }

    @objc private func markDiagnostic() { Diagnostics.shared.mark() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let open = NSMenuItem(title: "打开主界面", action: #selector(openDashboard), keyEquivalent: "o")
        open.target = self
        menu.addItem(open)

        menu.addItem(.separator())

        let hasContent = model.snapshot != nil || model.isDemoRunning || model.isShowingDeckPreview || model.manualOverlayVisible
        let overlayOn = model.overlayEnabled && !model.overlayDismissedThisGame
        let overlayTitle: String
        if overlayOn && hasContent {
            overlayTitle = "隐藏记牌器悬浮窗"
        } else if hasContent {
            overlayTitle = "显示记牌器悬浮窗"
        } else {
            overlayTitle = "记牌器悬浮窗（等待对局）"
        }
        let toggleOverlay = NSMenuItem(title: overlayTitle, action: #selector(toggleOverlay), keyEquivalent: "h")
        toggleOverlay.target = self
        toggleOverlay.isEnabled = hasContent
        menu.addItem(toggleOverlay)

        let toggleEffects = NSMenuItem(
            title: model.showGlobalEffectsPanel ? "隐藏全局效果面板" : "显示全局效果面板",
            action: #selector(toggleEffectsPanel),
            keyEquivalent: ""
        )
        toggleEffects.target = self
        menu.addItem(toggleEffects)

        let toggleCombatStats = NSMenuItem(
            title: model.showCombatStatsPanel ? "隐藏战斗统计" : "显示战斗统计（计时/计数器/奥秘）",
            action: #selector(toggleCombatStatsPanel),
            keyEquivalent: ""
        )
        toggleCombatStats.target = self
        menu.addItem(toggleCombatStats)
        let pool = NSMenuItem(title: model.poolPanelOpen ? "收起战棋卡池" : "打开战棋卡池",
                              action: #selector(togglePool), keyEquivalent: "")
        pool.target = self
        menu.addItem(pool)

        // 记录段位快捷切换：只影响之后开始的天梯对局，非天梯对局不记段位。
        let rankTitle = model.currentRankPosition?.titledWithBracket ?? model.currentRankBracket?.title ?? "未设置"
        let rankRoot = NSMenuItem(title: "记录段位：\(rankTitle)", action: nil, keyEquivalent: "")
        let rankMenu = NSMenu()
        if let pos = model.currentRankPosition {
            let info = NSMenuItem(title: "当前精确段位：\(pos.title)", action: nil, keyEquivalent: "")
            info.isEnabled = false
            rankMenu.addItem(info)
            rankMenu.addItem(.separator())
        }
        for bracket in RankBracket.ordered {
            let item = NSMenuItem(title: bracket.title, action: #selector(selectRankBracket(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = bracket.rawValue
            item.state = (model.currentRankPosition?.bracket ?? model.currentRankBracket) == bracket ? .on : .off
            rankMenu.addItem(item)
        }
        rankRoot.submenu = rankMenu
        menu.addItem(rankRoot)

        let stream = NSMenuItem(
            title: model.streamMode ? "关闭直播模式" : "开启直播模式（切到直播软件也显示悬浮窗）",
            action: #selector(toggleStreamMode),
            keyEquivalent: ""
        )
        stream.state = model.streamMode ? .on : .off
        stream.target = self
        menu.addItem(stream)

        let demoTitle = model.isDemoRunning ? "停止演示对局" : "开始演示对局"
        let demo = NSMenuItem(title: demoTitle, action: #selector(toggleDemo), keyEquivalent: "d")
        demo.target = self
        menu.addItem(demo)
        let mark = NSMenuItem(title: "标记当前错误 · " + Diagnostics.shared.shortcut,
                              action: #selector(markDiagnostic), keyEquivalent: "")
        mark.target = self
        menu.addItem(mark)

        menu.addItem(.separator())

        let status = NSMenuItem(title: "状态：\(dashboardStatus(model).text)", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        if !model.logConfigEnabled {
            let enable = NSMenuItem(title: "开启炉石日志（写入 log.config）", action: #selector(enableLogging), keyEquivalent: "")
            enable.target = self
            menu.addItem(enable)
        }

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "强制退出", action: #selector(forceQuitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func openDashboard() {
        dashboardController?.show()
    }

    @objc private func toggleOverlay() {
        model.toggleOverlayFromMenu()
    }

    @objc private func togglePool() { model.poolPanelOpen.toggle() }

    @objc private func toggleEffectsPanel() {
        model.showGlobalEffectsPanel.toggle()
    }

    @objc private func toggleCombatStatsPanel() {
        model.showCombatStatsPanel.toggle()
    }

    @objc private func selectRankBracket(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let bracket = RankBracket(rawValue: raw) else { return }
        model.selectRankBracket(bracket)
    }

    @objc private func toggleStreamMode() {
        model.streamMode.toggle()
    }

    @objc private func toggleDemo() {
        model.toggleDemo()
    }

    @objc private func enableLogging() {
        model.enableLogging()
        dashboardController?.show()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    @objc private func forceQuitApp() {
        model.stopDemoForTermination()
        exit(0)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
