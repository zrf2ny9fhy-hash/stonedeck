import Foundation
import Combine
import AppKit
import CoreGraphics
import StoneDeckCore

/// 历史战绩/统计的模式分组：标准、狂野、竞技场分开记录和筛选。
enum HistoryModeFilter: String, CaseIterable, Identifiable {
    case all
    case standard
    case wild
    case arena

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .standard: return "标准"
        case .wild: return "狂野"
        case .arena: return "竞技场"
        }
    }

    /// 实时面板按当前对局模式强制筛选（标准/狂野/竞技场）；其它模式退回全部。
    init(playMode: PlayMode?) {
        switch playMode {
        case .standard: self = .standard
        case .wild: self = .wild
        case .arena: self = .arena
        default: self = .all
        }
    }

    func matches(_ record: MatchRecord) -> Bool {
        switch self {
        case .all: return true
        case .standard: return record.playMode == .standard
        case .wild: return record.playMode == .wild
        case .arena: return record.playMode == .arena
        }
    }
}

extension HistoryModeFilter {
    /// 标准/狂野筛选项对应各自独立的天梯簿；全部/竞技场不把自己的过滤当成一个段位。
    var rankedLadder: RankedLadder? {
        switch self {
        case .standard: return .standard
        case .wild: return .wild
        default: return nil
        }
    }
}

/// D3：可合并的卡组条目。
struct DeckVariantCandidate: Identifiable, Hashable {
    let key: String
    let name: String
    let source: String
    var id: String { key }

    var sourceLabel: String {
        switch source {
        case "炉石": return "炉石"
        case "学习": return "学习"
        default: return "导入"
        }
    }
}

struct ImportFeedback: Equatable {
    let ok: Bool
    let isWarning: Bool
    let message: String
}

enum AppPaths {
    static let supportDir = StoneDeckStorage.directory

    static var decksURL: URL { supportDir.appendingPathComponent("decks.json") }
    static var collectionDecksURL: URL { supportDir.appendingPathComponent("collection_decks.json") }
    static var historyURL: URL { supportDir.appendingPathComponent("history.json") }
    static var choicesDirectory: URL {
        let dir = supportDir.appendingPathComponent("choices", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var learnedDecksURL: URL { supportDir.appendingPathComponent("learned_decks.json") }
    /// A13：手动导入的对手牌表（本机保存，不上传）
    static var opponentPlansURL: URL { supportDir.appendingPathComponent("opponent_plans.json") }
    /// D3：卡组版本合并组（只存组与成员身份，不改历史记录）
    static var deckVariantGroupsURL: URL { supportDir.appendingPathComponent("deck_variant_groups.json") }
    /// 竞技场套牌快照（按竞技场套牌 ID 保存牌表，供竞技场战绩详情使用）
    static var arenaDecksURL: URL { supportDir.appendingPathComponent("arena_decks.json") }
    static var battlegroundsHistoryURL: URL { supportDir.appendingPathComponent("battlegrounds_history_v1.json") }
    static var demoDir: URL { supportDir.appendingPathComponent("Demo", isDirectory: true) }
    static var demoLogURL: URL { demoDir.appendingPathComponent("Power.log") }
}

/// 卡牌库更新失败（数据不完整等）
struct CardDBUpdateError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// 演示模式：把 DemoScript 的日志按时间顺序写入一个临时 Power.log，让整个解析/展示链路按真实方式工作。
@MainActor
final class DemoRunner {
    private let fileURL: URL
    private let script: DemoScript
    private let timeScale: Double
    private var index = 0
    private var timer: Timer?

    init(fileURL: URL, script: DemoScript, timeScale: Double = 1.0) {
        self.fileURL = fileURL
        self.script = script
        self.timeScale = timeScale
    }

    func start() {
        restartLog()
        if script.steps.count > 1 {
            scheduleNext(after: script.steps[1].delay)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func restartLog() {
        index = 0
        let first = script.steps[0].lines.joined(separator: "\n") + "\n"
        try? Data(first.utf8).write(to: fileURL, options: .atomic)
    }

    private func scheduleNext(after delay: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: max(0.03, delay * timeScale), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.advance() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func advance() {
        index += 1
        guard index < script.steps.count else {
            // 一轮播完，稍后从头重播
            restartLog()
            if script.steps.count > 1 { scheduleNext(after: script.steps[1].delay) }
            return
        }
        append(script.steps[index].lines)
        if index + 1 < script.steps.count {
            scheduleNext(after: script.steps[index + 1].delay)
        } else {
            scheduleNext(after: 7.0)
        }
    }

    private func append(_ lines: [String]) {
        guard !lines.isEmpty, let data = (lines.joined(separator: "\n") + "\n").data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}

/// 主界面「工具」页里可被记牌器控制栏直接定位的卡片。
enum DashboardToolFocus: String {
    /// 齿轮：记牌器悬浮窗设置（OverlayControlCard）
    case overlaySettings
    /// 报告按钮：开发者诊断 / 问题反馈（DiagnosticsCard）
    case diagnostics
}

struct DashboardToolRequest: Equatable {
    let id: Int
    let focus: DashboardToolFocus
}

@MainActor
final class AppModel: ObservableObject {

    // MARK: - Published state

    @Published var snapshot: GameSnapshot?
    @Published var poolPanelOpen = false
    @Published private(set) var battlegroundsActive = false
    /// 当前/最近一局酒馆战棋从日志确认的大厅、轮次与上次交手阵容。
    @Published private(set) var battlegroundsSession: BGSessionState?
    @Published private(set) var battlegroundsHistory: [BGBattleHistoryEntry] = []
    private var battlegroundsGameStartRating: Int?
    private var battlegroundsRatingToken: String?
    /// 鼠标悬停的排行榜名次（1…8）；移出为 nil。
    @Published var battlegroundsHoverPlace: Int?
    @Published var showBGHoverTooltip: Bool = (UserDefaults.standard.object(forKey: "showBGHoverTooltip") as? Bool) ?? true {
        didSet {
            guard oldValue != showBGHoverTooltip else { return }
            if !isPreview { UserDefaults.standard.set(showBGHoverTooltip, forKey: "showBGHoverTooltip") }
        }
    }
    private var battlegroundsToken: String?
    private let battlegroundsTracker = BattlegroundsLogTracker()

    // MARK: 手动拔线（BG-2R）第一层：开关 + 就绪判定 + 每轮一次锁
    @Published var manualDisconnectEnabled: Bool = (UserDefaults.standard.object(forKey: "bgManualDisconnectEnabled") as? Bool) ?? false {
        didSet {
            guard oldValue != manualDisconnectEnabled else { return }
            if !isPreview { UserDefaults.standard.set(manualDisconnectEnabled, forKey: "bgManualDisconnectEnabled") }
            if manualDisconnectEnabled {
                manualDisconnectNotice = "手动拔线：可能重连失败或错过招募回合。当前版本只做就绪判定，尚未启用实际断网通道。"
            } else {
                manualDisconnectArmedRound = nil
                manualDisconnectNotice = nil
            }
        }
    }
    @Published private(set) var manualDisconnectArmedRound: Int?
    @Published private(set) var manualDisconnectNotice: String?

    /// 是否可以「拔线」：只在已确认的本人单排战斗阶段、每轮一次。nil 表示可以。
    var manualDisconnectBlockReason: String? {
        guard manualDisconnectEnabled else { return "未开启「手动拔线」开关" }
        guard let session = battlegroundsSession, battlegroundsActive else { return "没有进行中的酒馆战棋对局" }
        if session.ended { return "对局已结束" }
        guard let local = session.players.first(where: { $0.isLocal }), local.health > 0 else { return "已淘汰" }
        guard session.inCombat else { return "等待战斗阶段" }
        guard session.combatCount > 0 else { return "尚未确认战斗" }
        if manualDisconnectArmedRound == session.round { return "本轮已尝试过" }
        return nil
    }

    /// 记录一次手动拔线请求。实际断网操作未启用（需要 macOS 授权与本地受控验证）。
    func requestManualDisconnect() {
        guard manualDisconnectEnabled else { return }
        guard let session = battlegroundsSession else { return }
        guard manualDisconnectBlockReason == nil else {
            manualDisconnectNotice = manualDisconnectBlockReason
            return
        }
        manualDisconnectArmedRound = session.round
        manualDisconnectNotice = "第 \(session.round) 轮拔线请求已记录（每轮最多一次）。实际断网通道尚未启用，未改动网络。"
    }
    @Published var autoShowPool = true {
        didSet {
            if !isPreview { UserDefaults.standard.set(autoShowPool, forKey: "autoShowBGPool") }
            if battlegroundsActive { poolPanelOpen = autoShowPool && overlayEnabled }
        }
    }
    @Published var overlayEnabled: Bool {
        didSet {
            guard oldValue != overlayEnabled else { return }
            if battlegroundsActive { poolPanelOpen = overlayEnabled && autoShowPool }
            if !isPreview { UserDefaults.standard.set(overlayEnabled, forKey: "overlayEnabled") }
            // 主控制台/菜单栏把开关重新打开时，视作用户要求恢复显示
            if overlayEnabled, overlayDismissedThisGame { overlayDismissedThisGame = false }
            recomputeOverlayVisibility()
        }
    }
    /// 直播模式：切到 B站直播姬等直播软件时，对局悬浮窗仍保留，便于显示器捕获一起直播。
    @Published var streamMode: Bool = (UserDefaults.standard.object(forKey: "streamMode") as? Bool) ?? false {
        didSet {
            guard oldValue != streamMode else { return }
            if !isPreview { UserDefaults.standard.set(streamMode, forKey: "streamMode") }
        }
    }
    /// 仿 Firestone 的「显示全局效果」：独立的小浮窗，列出对战开始时效果、光环/本局持续效果、
    /// 牌库变化与跨玩家复制。默认开启。
    @Published var showGlobalEffectsPanel: Bool = (UserDefaults.standard.object(forKey: "showGlobalEffectsPanel") as? Bool) ?? true {
        didSet {
            guard oldValue != showGlobalEffectsPanel else { return }
            if !isPreview { UserDefaults.standard.set(showGlobalEffectsPanel, forKey: "showGlobalEffectsPanel") }
        }
    }
    /// 紧凑计数器条（法力/生命峰值、疲劳、尸体、法强、墓地等）。默认开启。
    @Published var showCounters: Bool = (UserDefaults.standard.object(forKey: "showCounters") as? Bool) ?? true {
        didSet {
            guard oldValue != showCounters else { return }
            if !isPreview { UserDefaults.standard.set(showCounters, forKey: "showCounters") }
        }
    }
    /// T08 战斗统计独立小部件（独立计时 + 双方计数器并列 + 奥秘候选）。默认关闭（与紧凑计数器条二选一）。
    @Published var showCombatStatsPanel: Bool = (UserDefaults.standard.object(forKey: "showCombatStatsPanel") as? Bool) ?? false {
        didSet {
            guard oldValue != showCombatStatsPanel else { return }
            if !isPreview { UserDefaults.standard.set(showCombatStatsPanel, forKey: "showCombatStatsPanel") }
        }
    }
    /// 战斗统计小部件是否折叠到标题栏（最小化）。
    @Published var combatStatsPanelMinimized: Bool = (UserDefaults.standard.object(forKey: "combatStatsPanelMinimized") as? Bool) ?? false {
        didSet {
            guard oldValue != combatStatsPanelMinimized else { return }
            if !isPreview { UserDefaults.standard.set(combatStatsPanelMinimized, forKey: "combatStatsPanelMinimized") }
        }
    }
    /// T06：对手手牌入手回合标记（叠加到炉石窗口上方，显示 M/回合号）。默认开启。
    @Published var showOpponentHandOverlay: Bool = (UserDefaults.standard.object(forKey: "showOpponentHandOverlay") as? Bool) ?? true {
        didSet {
            guard oldValue != showOpponentHandOverlay else { return }
            if !isPreview { UserDefaults.standard.set(showOpponentHandOverlay, forKey: "showOpponentHandOverlay") }
        }
    }
    /// T07：棋盘随从入场顺序标记（叠加到炉石窗口上方，显示第几个入场）。默认开启。
    @Published var showBoardOrderOverlay: Bool = (UserDefaults.standard.object(forKey: "showBoardOrderOverlay") as? Bool) ?? true {
        didSet {
            guard oldValue != showBoardOrderOverlay else { return }
            if !isPreview { UserDefaults.standard.set(showBoardOrderOverlay, forKey: "showBoardOrderOverlay") }
        }
    }
    /// 奥秘候选的手动排除集合（仅本局 UI；新一局清空）。
    @Published var manuallyExcludedSecretCardIDs: Set<String> = []
    /// 全局效果小面板是否折叠到标题栏（最小化）；位置不变，再次点击按钮恢复展开高度。
    @Published var globalEffectsPanelMinimized: Bool = (UserDefaults.standard.object(forKey: "globalEffectsPanelMinimized") as? Bool) ?? false {
        didSet {
            guard oldValue != globalEffectsPanelMinimized else { return }
            if !isPreview { UserDefaults.standard.set(globalEffectsPanelMinimized, forKey: "globalEffectsPanelMinimized") }
        }
    }
    /// 通过屏幕 OCR 跟随炉石选牌页当前选中的卡组（代理日志不记录点选牌，需要屏幕录制权限）。
    @Published var followSelectedDeck: Bool = (UserDefaults.standard.object(forKey: "followSelectedDeck") as? Bool) ?? true {
        didSet {
            guard oldValue != followSelectedDeck else { return }
            if !isPreview { UserDefaults.standard.set(followSelectedDeck, forKey: "followSelectedDeck") }
            if !followSelectedDeck && !highlightHoveredCard { deckFollowNotice = nil }
            if followSelectedDeck, !isPreview, !CGPreflightScreenCaptureAccess() {
                DispatchQueue.main.async { [weak self] in self?.requestScreenCaptureAuthorization() }
            }
        }
    }
    /// 选牌跟随的提示（例如需要屏幕录制权限）。
    @Published var deckFollowNotice: String?
    /// 鼠标指向手牌/场面卡牌时，在记牌器里高亮同一张牌（与选牌跟随共用屏幕录制权限）。
    @Published var highlightHoveredCard: Bool = (UserDefaults.standard.object(forKey: "highlightHoveredCard") as? Bool) ?? true {
        didSet {
            guard oldValue != highlightHoveredCard else { return }
            if !isPreview { UserDefaults.standard.set(highlightHoveredCard, forKey: "highlightHoveredCard") }
            if !highlightHoveredCard { clearHoveredGameCard() }
            if !highlightHoveredCard && !followSelectedDeck { deckFollowNotice = nil }
            if highlightHoveredCard, !isPreview, !CGPreflightScreenCaptureAccess() {
                DispatchQueue.main.async { [weak self] in self?.requestScreenCaptureAuthorization() }
            }
        }
    }
    /// 当前鼠标悬停的炉石手牌/场面卡牌（由屏幕识别联动设置）。
    @Published var hoveredGameCardID: String?
    @Published var hoveredGameCardName: String?
    /// 记牌器某一行被鼠标悬停时的来源（可与游戏内悬停同时存在，优先取这一行）。
    @Published var hoveredTrackerCardID: String?
    @Published var hoveredTrackerCardName: String?
    @Published var hoveredTrackerSide: TrackerSide?
    @Published var hoveredTrackerZone: TrackerZone?
    private var hoveredTrackerKey: String?
    /// 刚抽到/刚进手牌的实体 ID，用于记牌器里的渐显效果。
    @Published var recentlyDrawnHandIDs: Set<Int> = []
    @Published var overlayShouldShow: Bool = false
    /// 桌面客户端里的「显示记牌器页面」按钮：不依赖当前是否有对局，手动把悬浮窗叫出来。
    @Published var manualOverlayVisible: Bool = false
    /// 用户拖动面板边缘手动调整后的尺寸（key: local / opponent）。为空时保持自适应尺寸。
    @Published var compactPanels: Set<String> = [] {
        didSet {
            guard !isPreview else { return }
            UserDefaults.standard.set(compactPanels.sorted(), forKey: "compactPanelsV1")
        }
    }
    @Published var overlayPanelSizes: [String: CGSize] = [:]
    /// 每侧面板是否已最小化为 Firestone 同款 80×80 火焰小图标（不持久化；点图标恢复展开）。
    @Published var minimizedPanels: Set<String> = []
    /// 用户点了悬浮窗左上角的关闭键 → 本局收起两块面板；下一局自动恢复，也可从菜单栏立即重新显示
    @Published private(set) var overlayDismissedThisGame: Bool = false
    @Published var logStatus: LogStatus = .waitingForLog
    @Published var currentLogPath: String?
    @Published var logConfigEnabled: Bool = false
    /// 炉石安装目录的 client.config 是否已解除 10MB 日志上限。
    @Published var clientLogLimitEnabled: Bool = false
    @Published var logNotice: String?
    @Published var isDemoRunning: Bool = false
    @Published var decks: [Deck] = []
    @Published var activeDeckID: UUID? {
        didSet {
            guard oldValue != activeDeckID else { return }
            if !isPreview { UserDefaults.standard.set(activeDeckID?.uuidString, forKey: "activeDeckID") }
            if rawSnapshot != nil { applyDisplaySnapshot() }
        }
    }
    @Published var history: [MatchRecord] = []
    /// C21：本地保存的逐回合回放（最近在前）。
    @Published var replays: [ReplayDocument] = []
    /// F3/A10：本机 choices 归档，供 D1 打法画像使用。
    @Published var choiceArchives: [ChoiceArchive] = []
    /// 控制台历史战绩与卡组胜率当前筛选的模式。
    @Published var historyModeFilter: HistoryModeFilter = .all {
        didSet {
            guard oldValue != historyModeFilter else { return }
            if !isPreview { UserDefaults.standard.set(historyModeFilter.rawValue, forKey: "historyModeFilter") }
            if let ladder = historyModeFilter.rankedLadder { activateRankLadder(ladder) }
        }
    }
    /// 每个天梯模式各自的段位簿：标准/狂野/经典/幻变互不覆盖。
    @Published private var rankBook = RankBook() {
        didSet { saveRankLaddersIfNeeded() }
    }
    var rankPositionsByLadder: [String: RankPosition] { rankBook.positions }
    private var rankCoordinator = RankCoordinator()
    @Published private var lobbyPage: LobbyPage = .unknown
    private(set) var pageRevision = 0
    func updateLobbyPage(_ page: LobbyPage) {
        guard page != lobbyPage else { return }
        lobbyPage = page
        pageRevision += 1
        rankCoordinator.pageChanged(page)
        if case .ranked = page { leaveArenaScreen() }
        if page == .battlegrounds {
            arenaScreenSuppression = true
            if showingDeckPreview { clearDeckPreview() }
            recomputeOverlayVisibility()
        }
    }
    /// 当前「记录胜率」卡片所展示的天梯（跟随 historyModeFilter 的标准/狂野；其他过滤保留上一次）。
    @Published private(set) var activeRankLadder: RankedLadder = .standard {
        didSet { if oldValue != activeRankLadder { saveRankLaddersIfNeeded() } }
    }
    /// D2：当前天梯的段位分段（手动选择；之后结束的对局会记录该段位）。nil = 未设置。
    var currentRankBracket: RankBracket? {
        get { currentRankPosition?.bracket ?? rankBook.brackets[activeRankLadder.rawValue] }
        set {
            let key = activeRankLadder.rawValue
            if let newValue { rankBook.brackets[key] = newValue }
            else { rankBook.brackets.removeValue(forKey: key) }
        }
    }
    /// 当前天梯的精确段位（标准与狂野分别保存；切模式不会继承另一边的段位）。
    var currentRankPosition: RankPosition? {
        get { rankBook.positions[activeRankLadder.rawValue] }
        set {
            let key = activeRankLadder.rawValue
            if let newValue {
                rankBook.positions[key] = newValue
                rankBook.brackets[key] = newValue.bracket
            } else {
                rankBook.positions.removeValue(forKey: key)
            }
        }
    }
    /// 当前记录模式（标准/狂野…）最近一次识别到的星数。
    var currentRankStars: Int? {
        if !rankCoordinator.ended, rankCoordinator.ladder == activeRankLadder {
            return currentGameRankPosition == currentRankPosition ? currentGameRankStars : nil
        }
        return rankBook.stars[activeRankLadder.rawValue]
    }
    @Published private(set) var rankPositionSource: RankPositionSource?
    /// 自动识别段位的状态文案（界面展示，不写盘）。
    @Published var rankDetectionStatus: String?
    /// 竞技场「你的等级」实时分数（屏幕 OCR；仅在主控制台显示，不进记牌器）。
    @Published private(set) var arenaRating: Int?
    /// 酒馆战棋等级积分（屏幕 OCR，与竞技场/天梯分别保存、分别显示）。
    @Published private(set) var battlegroundsRating: Int?
    /// 屏幕识别请求信号：Watcher 监听它做一次立即重试（控制台「识别屏幕」按钮）。
    @Published private(set) var rankRescanNonce: Int = 0
    /// 主控制台历史/胜率统计的段位筛选；nil = 全部段位。
    @Published var historyRankFilter: RankBracket? {
        didSet {
            guard oldValue != historyRankFilter else { return }
            if !isPreview {
                if let raw = historyRankFilter?.rawValue {
                    UserDefaults.standard.set(raw, forKey: "historyRankFilter")
                } else {
                    UserDefaults.standard.removeObject(forKey: "historyRankFilter")
                }
            }
        }
    }
    @Published var deckTitle: String = "等待对局"
    /// 主界面「工具」页的定位请求（记牌器控制栏齿轮 → 记牌器悬浮窗设置卡；bug → 开发者诊断卡）。
    @Published var dashboardToolRequest: DashboardToolRequest?
    private var dashboardToolRequestSeq = 0

    func requestDashboardTool(_ focus: DashboardToolFocus) {
        dashboardToolRequestSeq += 1
        dashboardToolRequest = DashboardToolRequest(id: dashboardToolRequestSeq, focus: focus)
    }
    @Published var logsDirectory: URL?
    /// 本局自动检测到的卡组（按日志里已揭示的牌逐步匹配）
    @Published var autoDetectedDeckID: UUID?
    @Published var autoDetectedMatchedCount: Int = 0
    @Published var autoDetectedEvidenceCount: Int = 0
    /// 炉石是否正在运行（用于提示「log.config 已写入但本次启动没生效，需要重启炉石」）
    @Published var hearthstoneRunning: Bool = false
    /// 当前运行的炉石是在 log.config 写入之前启动的 → 它还没读取日志配置，必须重启炉石才会写 Power.log
    @Published var hearthstoneNeedsRestart: Bool = false
    /// 未导入卡组时自动学习出来的卡组（跨对局累计）
    @Published var learnedDecks: [LearnedDeck] = []
    /// D3：卡组版本组（同一副牌的不同版本合并统计；不修改历史记录）
    @Published var deckVariantGroups: [DeckVariantGroup] = []
    /// 竞技场套牌快照：key 为炉石竞技场套牌 ID（不含 `blizzard:` 前缀）。
    @Published private(set) var arenaDecks: [String: ArenaDeckRecord] = [:]
    /// A13：手动导入的对手牌表（最近导入在前；本机保存，不上传）
    @Published var opponentPlans: [OpponentDeckPlan] = []
    /// A13：当前生效的对手牌表 id；nil = 未导入
    @Published private(set) var activeOpponentPlanID: UUID?
    /// 本局开始时锁定的记录段位（仅天梯对局有值；非天梯为 nil）。换段位不会改写已经在打的这一局。
    @Published private(set) var currentGameRankBracket: RankBracket?
    /// 本局开始时锁定的精确段位（用于悬浮窗显示「铂金9」与历史记录精确段位）。
    @Published private(set) var currentGameRankPosition: RankPosition?
    /// 本局开始时段位簿里保存的实时星数；悬浮窗显示用。
    @Published private(set) var currentGameRankStars: Int?
    private var gameRankBracketToken: String? { rankCoordinator.token }
    var previewRankText: String? {
        guard case let .ranked(ladder) = lobbyPage, let reading = rankCoordinator.lobby,
              ladder == reading.ladder, Date().timeIntervalSince(reading.at) < 60 else { return nil }
        return "\(ladder.title) · \(reading.position.title)" + (reading.stars.map { " · \($0)★" } ?? "")
    }
    var awaitingGameRank: Bool {
        guard let snap = snapshot, snap.phase != .ended, !isDemoRunning,
              gameRankBracketToken == snap.gameCreatedToken,
              RankedLadder(mode: snap.mode) == activeRankLadder else { return false }
        return currentGameRankBracket != nil && currentGameRankPosition == nil
    }
    /// 当前对局正用于补全牌库的自动学习卡组（若用了的话）
    @Published private(set) var usingLearnedDeckID: UUID?
    /// 从炉石 `Decks.log` 自动读取的收藏卡组（无需手动导入卡组代码）
    @Published var collectionDecks: [CollectionDeck] = []
    /// 最近一次点击「开始」时炉石日志写出的卡组（本次要使用的整套卡组）
    @Published private(set) var selectedCollectionDeck: CollectionDeck?
    /// 进入对局前在悬浮窗里展示的整套卡组
    @Published private(set) var previewDeck: Deck?
    @Published private(set) var previewDeckKind: DeckStartKind?
    /// Arena.log 的实时选牌状态。
    @Published private(set) var arenaDraftDeck: Deck?
    @Published private(set) var arenaDraftInProgress: Bool = false
    /// 正在通过屏幕 OCR 跟随标准/狂野套牌编辑器。
    @Published private(set) var deckEditorPreviewActive: Bool = false
    /// 编辑器顶部实际符文槽（从左到右）；nil 时回退到按卡牌需求计算。
    @Published private(set) var deckEditorRuneSlots: [RuneKind]?
    @Published private(set) var showingDeckPreview: Bool = false
    /// 当前对局补全牌库用的卡组来自炉石收藏/开始匹配日志（而不是手动导入）
    @Published private(set) var usingCollectionDeck: Bool = false
    /// 卡牌数据库状态（张数 / 来源 / 更新时间 / 标准系列）
    @Published var cardDBInfo: CardDB.Info = CardDB.shared.info()
    @Published var cardDBUpdating: Bool = false
    @Published var cardDBMessage: String?
    @Published var archetypeUpdating: Bool = false
    @Published var archetypeMessage: String?
    @Published var keyCardsUpdating: Bool = false
    @Published var keyCardsMessage: String?
    @Published var formatPoolsUpdating: Bool = false
    @Published var formatPoolsMessage: String?
    /// 卡牌库/标准系列/衍生关系变化后自增，驱动依赖它的界面刷新
    @Published var cardDBRevision: Int = 0

    /// 悬浮窗标题右侧是否展示「自动识别 / 来自炉石」标记
    var isAutoDetectedDeck: Bool { !isDemoRunning && (autoDetectedDeckID != nil || usingLearnedDeckID != nil || usingCollectionDeck) }
    var autoDetectedDeck: Deck? {
        if let id = autoDetectedDeckID {
            if let d = decks.first(where: { $0.id == id }) { return d }
            if let c = collectionDecks.first(where: { $0.bridgeID == id }) { return c.asDeck() }
            if let s = selectedCollectionDeck, s.bridgeID == id { return s.asDeck() }
        }
        if usingCollectionDeck, let queued = selectedCollectionDeck { return queued.asDeck() }
        return nil
    }
    /// 是否正在显示「已选卡组」预览（对局开始前 / 上一局结束后、刚点击开始匹配）
    var isShowingDeckPreview: Bool {
        guard !isDemoRunning, showingDeckPreview, previewDeck != nil else { return false }
        if let snap = snapshot, snap.phase != .ended { return false }
        return true
    }

    // MARK: - Runtime

    let parser = PowerLogParser()
    /// 日志直接解析出的快照（真实日志里牌库中的牌在抽到前没有 CardID）；
    /// 对外发布前会用已导入/检测到的卡组补全未知牌库，所以 `snapshot` 可能比它更完整。
    private var rawSnapshot: GameSnapshot?
    private var replayRecorder = ReplayRecorder()
    private let monitor = LogMonitor()
    private let decksMonitor = LogMonitor(kind: .decks)
    private let arenaMonitor = LogMonitor(kind: .arena)
    private let arenaLogParser = ArenaLogParser()
    private var lastArenaDraftSnapshot = ArenaDraftSnapshot()
    private let decksParser = DecksLogParser()
    private var demoRunner: DemoRunner?
    private var configTimer: Timer?
    private var formatRefreshTimer: Timer?
    private var recapWorkItem: DispatchWorkItem?
    private var previewWorkItem: DispatchWorkItem?
    private var recentlyDrawnClearWork: DispatchWorkItem?
    /// 当前这一局结束后的 25 秒回落是否已经安排；避免启动回放时旧对局被当成「新结束」反复重置。
    private var postgameTransitionHandled = false
    /// 最近一局实际使用的卡组；对局结束后用来把悬浮窗切回「仅显示自己套牌详情」。
    private var lastGameDeck: Deck?
    /// 最近一次竞技场开局使用的套牌；在竞技场菜单有可用套牌时用来显示。
    private var lastArenaDeck: Deck?
    /// 位于竞技场菜单但还没有可用竞技场套牌时，强制收起悬浮窗。
    private var arenaScreenSuppression = false
    private var lastStartedKind: DeckStartKind?
    private var gameObservedActive = false
    private var didRecordGame = false
    private var recapHidden = false
    private var isPreview: Bool = false
    /// 启动加载段位簿时暂停 didSet 回写：rankPositions 先赋值会触发 save，把尚未加载的 rankStars 写回 {}。
    private var isLoadingPersistedRankState = true
    private var demoDeckName: String?
    private var cancellables = Set<AnyCancellable>()
    /// 自动学习去重：当前这局是否已经计入 gamesSeen
    private var learnedCountedThisGame = false
    /// 已处理的「开始匹配」事件序号
    private var lastHandledStartedSequence = 0
    /// 当前对局/当前标题对应的卡组身份（用于按卡组而非职业统计胜率）
    private var currentDeckKey: String?
    /// 上一局可靠识别出的本地账号（GameAccountId）；用于下一局直接锁定我方
    private var localAccountHi: Int?
    private var localAccountLo: Int?
    /// 上一局可靠识别出的本地 BattleTag（标题栏在无对局预览时显示我方 ID）
    @Published private(set) var localPlayerName: String?

    /// 已持久化的我方身份（标题栏在选牌预览等无快照状态下显示）：BattleTag 优先，其次账号 ID。
    var storedLocalIdentity: String? {
        PlayerSnapshot.trackerIdentity(name: localPlayerName, accountHi: localAccountHi ?? 0, accountLo: localAccountLo ?? 0)
    }

    /// preview = true 时不启动日志监听与定时器，仅用于离屏渲染与测试。
    init(preview: Bool = false) {
        self.isPreview = preview
        if !preview {
            // v2.2.4 起最小化改为收起为小图标；旧版「精简模式」没有独立开关，清掉旧持久化避免卡在精简态。
            compactPanels = []
            UserDefaults.standard.removeObject(forKey: "compactPanelsV1")
        }
        let defaults = UserDefaults.standard
        autoShowPool = defaults.object(forKey: "autoShowBGPool") as? Bool ?? true
        if defaults.object(forKey: "overlayEnabled") != nil {
            overlayEnabled = defaults.bool(forKey: "overlayEnabled")
        } else {
            overlayEnabled = true
        }
        if let path = defaults.string(forKey: "logsDirectoryPath"), !path.isEmpty {
            logsDirectory = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            logsDirectory = nil
        }
        loadDecksAndHistory()
        if let raw = defaults.string(forKey: "historyModeFilter"),
           let filter = HistoryModeFilter(rawValue: raw) {
            historyModeFilter = filter
        }
        let initialLadder = historyModeFilter.rankedLadder ?? .standard
        activeRankLadder = initialLadder
        let rankDecoder = JSONDecoder()
        if let data = defaults.data(forKey: "rankBookV2"),
           let saved = try? rankDecoder.decode(RankBook.self, from: data) {
            rankBook = saved
        } else {
            if let data = defaults.data(forKey: "rankPositionsByLadderV1"),
               let saved = try? rankDecoder.decode([String: RankPosition].self, from: data) {
                rankBook.positions = saved
            }
            if let data = defaults.data(forKey: "rankBracketsByLadderV1"),
               let saved = try? rankDecoder.decode([String: RankBracket].self, from: data) {
                rankBook.brackets = saved
            }
            if let data = defaults.data(forKey: "rankStarsByLadderV1"),
               let saved = try? rankDecoder.decode([String: Int].self, from: data) {
                rankBook.stars = saved
            }
        }
        if let savedRating = defaults.object(forKey: "arenaRating") as? Int, savedRating > 0 {
            arenaRating = savedRating
        } else if defaults.object(forKey: "arenaRating") != nil {
            defaults.removeObject(forKey: "arenaRating")
        }
        if let savedBG = defaults.object(forKey: "battlegroundsRating") as? Int, savedBG > 0 {
            battlegroundsRating = savedBG
        }
        // 精确段位隐含了所属分组；缺失时补齐（例如旧版本只写过 currentRankPosition）。
        for (ladder, position) in rankBook.positions {
            rankBook.brackets[ladder] = position.bracket
        }
        if rankBook.positions.isEmpty && rankBook.brackets.isEmpty {
            // 旧版只有一个当前段位：迁入当前显示的天梯（默认标准），不把它伪装成另一个模式的段位。
            if let raw = defaults.string(forKey: "currentRankPosition"), let pos = RankPosition(encoded: raw) {
                rankBook.positions[initialLadder.rawValue] = pos
                rankBook.brackets[initialLadder.rawValue] = pos.bracket
            } else if let raw = defaults.string(forKey: "currentRankBracket"), let bracket = RankBracket(rawValue: raw) {
                rankBook.brackets[initialLadder.rawValue] = bracket
            }
        }
        if currentRankBracket == nil {
            // 新界面固定显示 6 个段位选项；未选择过时默认从最低段位开始，避免出现「空段位」。
            currentRankBracket = .belowDiamond5
        }
        if let raw = defaults.string(forKey: "historyRankFilter"), let bracket = RankBracket(rawValue: raw) {
            historyRankFilter = bracket
        } else {
            historyRankFilter = currentRankBracket
        }
        isLoadingPersistedRankState = false
        saveRankLaddersIfNeeded()
        // 恢复上一局可靠识别出的本地账号：以后开局直接锁定我方，减少双方读反。
        if defaults.object(forKey: "localAccountHi") != nil, defaults.object(forKey: "localAccountLo") != nil {
            let hi = defaults.integer(forKey: "localAccountHi")
            let lo = defaults.integer(forKey: "localAccountLo")
            localAccountHi = hi
            localAccountLo = lo
            parser.setPreferredLocalAccount(hi: hi, lo: lo)
        }
        if !preview {
            localPlayerName = defaults.string(forKey: "localPlayerName")
        }
        if !preview {
            setupMonitor()
            setupDecksMonitor()
            setupArenaMonitor()
            monitor.start()
            decksMonitor.start()
            arenaMonitor.start()
            refreshLogConfig()
            let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshLogConfig() }
            }
            RunLoop.main.add(t, forMode: .common)
            configTimer = t
            let formatTimer = Timer(timeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshFormatPools(manual: false) }
            }
            RunLoop.main.add(formatTimer, forMode: .common)
            formatRefreshTimer = formatTimer
            Task { @MainActor [weak self] in self?.refreshFormatPools(manual: false) }
        }
        // 启动时确需屏幕识别且未授权时，向系统发起一次真正的屏幕录制申请。
        if !preview, followSelectedDeck || highlightHoveredCard, !CGPreflightScreenCaptureAccess() {
            deckFollowNotice = ScreenAccessCopy.permissionNotice
            Task { @MainActor [weak self] in
                self?.requestScreenCaptureAuthorization()
            }
        }
        if !preview { recomputeOverlayVisibility() }
    }

    deinit {
        configTimer?.invalidate()
        formatRefreshTimer?.invalidate()
        recapWorkItem?.cancel()
        previewWorkItem?.cancel()
        recentlyDrawnClearWork?.cancel()
        monitor.stop()
        decksMonitor.stop()
        arenaMonitor.stop()
    }

    private func setupMonitor() {
        monitor.onReset = { [weak self] in
            self?.trace(TraceEvent(.power, reset: true))
            self?.resetSession()
        }
        monitor.onLines = { [weak self] lines in
            self?.process(lines: lines)
        }
        monitor.onSourceURL = { [weak self] url in
            self?.parser.setSessionStartDate(url.flatMap { LogLocator.sessionStartDate(for: $0) })
        }
        monitor.onStatus = { [weak self] status, path in
            guard let self else { return }
            self.logStatus = status
            self.currentLogPath = path
        }
        monitor.setSource(currentSource())
    }

    private func setupDecksMonitor() {
        decksMonitor.onReset = { [weak self] in
            self?.trace(TraceEvent(.decks, reset: true))
            self?.handleDecksLogReset()
        }
        decksMonitor.onLines = { [weak self] lines in
            self?.processDecksLines(lines)
        }
        decksMonitor.setSource(.auto(logsDirectory: logsDirectory))
    }

    private func setupArenaMonitor() {
        arenaMonitor.onReset = { [weak self] in
            self?.trace(TraceEvent(.arena, reset: true))
            self?.arenaLogParser.reconnect()
            self?.lastArenaDraftSnapshot = ArenaDraftSnapshot()
            self?.arenaDraftDeck = nil
            if self?.arenaDraftInProgress == true { self?.arenaDraftInProgress = false }
        }
        arenaMonitor.onLines = { [weak self] lines in
            guard let self else { return }
            self.arenaLogParser.feed(lines)
            for id in self.arenaLogParser.observedDeckIDs {
                if let prior = self.decksParser.markArena(id) {
                    self.saveArenaDeck(prior.asDeck(), deckKey: "blizzard:" + id, name: prior.name, replaceExisting: true)
                    self.publishCollection()
                }
            }
            let snapshot = self.arenaLogParser.finishBatch(at: ProcessInfo.processInfo.systemUptime)
            var event = TraceEvent(.arena, lines: lines)
            event.expected = TraceEvent.summary(snapshot)
            defer { self.trace(event) }
            guard snapshot != self.lastArenaDraftSnapshot else { return }
            self.lastArenaDraftSnapshot = snapshot
            self.applyArenaDraftSnapshot(snapshot)
        }
        arenaMonitor.setSource(.auto(logsDirectory: logsDirectory))
    }

    /// 把 Arena.log 的选牌/牌库状态变成右侧可显示的 Deck。
    private func applyArenaDraftSnapshot(_ state: ArenaDraftSnapshot) {
        guard !isDemoRunning else { return }
        if state.phase == .rewards {
            arenaDraftDeck = nil
            lastArenaDeck = nil
            arenaDraftInProgress = false
            if previewDeckKind == .arena { clearDeckPreview() }
            if snapshot == nil || snapshot?.phase == .ended {
                cancelRecapTimer()
                arenaScreenSuppression = true
                recomputeOverlayVisibility()
            }
            return
        }
        guard state.phase == .drafting || state.phase == .activeDeck
                || state.phase == .redrafting else {
            if state.phase == .choosingHero {
                arenaDraftDeck = nil
                lastArenaDeck = nil
                if arenaDraftInProgress { arenaDraftInProgress = false }
                if previewDeckKind == .arena, showingDeckPreview { clearDeckPreview() }
            }
            return
        }
        let hero = state.heroCardID.flatMap { CardDB.shared.heroClass(forCardID: $0) }
        var counts: [String: Int] = [:]
        let saved = state.deckID.flatMap { arenaDecks[$0] }
        for card in state.previewCards(saved: saved) { counts[card, default: 0] += 1 }
        let entries = counts.map { DeckCardEntry(cardID: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                let lc = CardDB.shared.cost(for: lhs.cardID), rc = CardDB.shared.cost(for: rhs.cardID)
                if lc != rc { return lc < rc }
                return lhs.cardID < rhs.cardID
            }
        let inProgress = state.isDrafting || !state.redraftPicks.isEmpty
        let deckName: String
        if !state.redraftPicks.isEmpty {
            deckName = "竞技场重选 · 待确认"
        } else if inProgress {
            deckName = "竞技场选牌中"
        } else if let hero {
            deckName = "\(hero.displayName)卡组"
        } else {
            deckName = "竞技场卡组"
        }
        var deck = Deck(
            name: deckName, heroClass: hero ?? state.confirmed?.heroClass, cards: entries,
            format: "竞技场"
        )
        deck.externalID = state.deckID
        if !inProgress, deck.totalCards == 30 { deck.code = state.confirmed?.code ?? saved?.code }
        arenaDraftDeck = deck
        arenaDraftInProgress = inProgress
        if !inProgress, state.redraftPicks.isEmpty, deck.totalCards == 30 {
            lastArenaDeck = deck
        }
        if inProgress || deckEditorPreviewActive {
            // 竞技场不能沿用构筑编辑器的屏幕符文。
            if deckEditorPreviewActive { deckEditorPreviewActive = false }
            if deckEditorRuneSlots != nil { deckEditorRuneSlots = nil }
        }
        if !inProgress, state.redraftPicks.isEmpty,
           let deckID = state.deckID, !deckID.isEmpty, deck.totalCards == 30 {
            saveArenaDeck(deck, deckKey: "blizzard:\(deckID)", name: deckName, replaceExisting: state.confirmed != nil && (saved?.code != deck.code || saved?.cards != deck.cards))
        }
        // 对局进行中不覆盖对局面板；对局结束/空闲时立即显示实时选牌。
        guard snapshot == nil || snapshot?.phase == .ended else { return }
        arenaScreenSuppression = false
        previewDeck = deck
        previewDeckKind = .arena
        showingDeckPreview = true
        overlayDismissedThisGame = false
        recapHidden = false
        deckTitle = deck.name
        cancelRecapTimer()
        cancelPreviewTimer()
        recomputeOverlayVisibility()
    }

    var arenaPreviewPending: Bool {
        previewDeckKind == .arena && (arenaDraftInProgress || (previewDeck?.totalCards ?? 0) != 30)
    }

    var arenaPickNotice: String? {
        guard arenaPreviewPending else { return nil }
        if lastArenaDraftSnapshot.browsingBundle { return "首选组合预览 · 等待确认" }
        if !lastArenaDraftSnapshot.redraftPicks.isEmpty { return "重选暂存 · 等待弃牌确认" }
        let count = String(previewDeck?.totalCards ?? 0)
        if lastArenaDraftSnapshot.openingBundlePending { return "已知 " + count + " 张 · 组合待补全" }
        return "竞技场选牌 · 已知 " + count + " 张"
    }

    /// 竞技场重选选完 5 张、但还没完成弃牌时，预览应以日志推导的临时 35 张为准。
    var isArenaRedraftAwaitingFinalDeck: Bool {
        lastArenaDraftSnapshot.phase == .activeDeck && !lastArenaDraftSnapshot.redraftPicks.isEmpty
    }

    private func currentSource() -> LogMonitor.Source {
        .auto(logsDirectory: logsDirectory)
    }

    private func resetSession(showLastDeckPreview: Bool = true) {
        leaveBattlegrounds()
        battlegroundsTracker.reset()
        if battlegroundsSession != nil { battlegroundsSession = nil }
        if battlegroundsHoverPlace != nil { battlegroundsHoverPlace = nil }
        // 炉石 Power.log 达到 10MB 可能在原路径截断重写，日志监听会触发重置。
        // 这时通常已经回到选牌页/结束画面；保留最后一副卡组，避免停留在上一局结束画面。
        let fallbackDeck = previewDeck ?? lastGameDeck ?? selectedCollectionDeck?.asDeck()
        let fallbackKind = previewDeckKind ?? lastStartedKind
        parser.reset()
        replayRecorder.reset()
        clearHoveredGameCard()
        clearTrackerRowHover()
        clearRecentlyDrawnHandIDs()
        lastGameDeck = nil
        lastStartedKind = nil
        postgameTransitionHandled = false
        rawSnapshot = nil
        cancelRecapTimer()
        gameObservedActive = false
        didRecordGame = false
        if !isDemoRunning { recapHidden = false }
        snapshot = nil
        deckTitle = "等待对局"
        clearDeckDetection()
        learnedCountedThisGame = false
        manuallyExcludedSecretCardIDs.removeAll()
        if usingLearnedDeckID != nil { usingLearnedDeckID = nil }
        if usingCollectionDeck { usingCollectionDeck = false }
        if currentDeckKey != nil { currentDeckKey = nil }
        rankCoordinator = RankCoordinator()
        pageRevision += 1
        if currentGameRankBracket != nil { currentGameRankBracket = nil }
        if currentGameRankPosition != nil { currentGameRankPosition = nil }
        if currentGameRankStars != nil { currentGameRankStars = nil }
        if !isDemoRunning, overlayDismissedThisGame { overlayDismissedThisGame = false }
        if showLastDeckPreview, !isDemoRunning, let fallbackDeck {
            previewDeck = fallbackDeck
            previewDeckKind = fallbackKind
            showingDeckPreview = true
            deckTitle = fallbackDeck.name
        }
        recomputeOverlayVisibility()
    }

    /// 离屏快照预览用：写入战棋状态与悬停名次（仅 preview 实例调用）。
    func setBattlegroundsPreview(_ session: BGSessionState?, hoverPlace: Int?) {
        battlegroundsSession = session
        battlegroundsHoverPlace = hoverPlace
    }

    /// 结算（STATE=COMPLETE）时把本局摘要写入「时段回顾 · 最近对局」，同一局只记一次。
    private func recordBattlegroundsResultIfNeeded(_ state: BGSessionState) {
        guard !isPreview, !state.token.isEmpty, !state.ended else { return }
        guard !battlegroundsHistory.contains(where: { $0.id == state.token }) else { return }
        let local = state.players.first(where: { $0.isLocal })
        let entry = BGBattleHistoryEntry(id: state.token,
                                         heroCardID: local?.heroCardID ?? "",
                                         placement: local?.place,
                                         rounds: state.rounds.count,
                                         endedAt: Date(),
                                         startRating: battlegroundsGameStartRating,
                                         endRating: battlegroundsRating)
        battlegroundsHistory.append(entry)
        if battlegroundsHistory.count > 200 { battlegroundsHistory.removeFirst(battlegroundsHistory.count - 200) }
        saveBattlegroundsHistory()
    }

    private func saveBattlegroundsHistory() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(battlegroundsHistory) {
            try? data.write(to: AppPaths.battlegroundsHistoryURL, options: .atomic)
        }
    }

    func diagnosticState() -> [String:String] {
        var values = snapshot.map(TraceEvent.summary) ?? [:]
        values["浮窗"] = String(overlayShouldShow)
        values["竞技场预览"] = arenaDraftDeck?.cards.map { $0.cardID + "*" + String($0.count) }.sorted().joined(separator: ",")
        values["竞技场分数"] = arenaRating.map(String.init)
        values["战棋分数"] = battlegroundsRating.map(String.init)
        values["段位"] = awaitingGameRank ? "待确认" : currentRankPosition?.title
        values["本局徽章"] = currentGameRankPosition?.title
        values["段位识别状态"] = rankDetectionStatus
        return values
    }

    private func trace(_ input: TraceEvent) {
        guard !isPreview, !isDemoRunning else { return }
        let diag = Diagnostics.shared
        guard diag.logs || diag.states else { return }
        var event = input
        if diag.states && !input.reset { event.display = diagnosticState() }
        diag.record(event)
    }

    private func leaveBattlegrounds() {
        guard battlegroundsToken != nil else { return }
        battlegroundsToken = nil
        if deckTitle == "酒馆战棋" { deckTitle = "等待对局" }
        battlegroundsActive = false
        poolPanelOpen = false
        battlegroundsTracker.reset()
        if battlegroundsSession != nil { battlegroundsSession = nil }
        if battlegroundsHoverPlace != nil { battlegroundsHoverPlace = nil }
        if manualDisconnectArmedRound != nil { manualDisconnectArmedRound = nil }
        if manualDisconnectNotice != nil { manualDisconnectNotice = nil }
        recomputeOverlayVisibility()
    }

    // 战棋玩家数与身份可能不满足双方对战快照的构建条件，先按原始模式分流。
    private func routeBattlegrounds() -> Bool {
        let game = parser.game
        guard PlayMode.resolve(gameType: game.gameTypeRaw, formatType: nil) == .battlegrounds else {
            if game.gameTypeRaw == nil, battlegroundsToken != nil { return true }
            leaveBattlegrounds()
            return false
        }
        let token = game.gameCreatedToken ?? "untimed"
        let ended = game.gameEndedAt != nil || game.gameEntity?.tag("STATE") == "COMPLETE"
        if token != battlegroundsToken {
            battlegroundsToken = token
            if battlegroundsHoverPlace != nil { battlegroundsHoverPlace = nil }
            if manualDisconnectArmedRound != nil { manualDisconnectArmedRound = nil }
            if manualDisconnectNotice != nil { manualDisconnectNotice = nil }
            pageRevision += 1
            cancelRecapTimer()
            cancelPreviewTimer()
            clearDeckDetection()
            clearHoveredGameCard()
            clearTrackerRowHover()
            clearRecentlyDrawnHandIDs()
            lastGameDeck = nil
            lastStartedKind = nil
            currentDeckKey = nil
            currentGameRankPosition = nil
            currentGameRankBracket = nil
            currentGameRankStars = nil
            replayRecorder.reset()
            rawSnapshot = nil
            snapshot = nil
            showingDeckPreview = false
            previewDeck = nil
            previewDeckKind = nil
            gameObservedActive = false
            didRecordGame = false
            recapHidden = true
            deckTitle = ended ? "等待对局" : "酒馆战棋"
            battlegroundsActive = !ended
            poolPanelOpen = !ended && autoShowPool && overlayEnabled
            recomputeOverlayVisibility()
        } else if ended && battlegroundsActive {
            deckTitle = "等待对局"
            battlegroundsActive = false
            poolPanelOpen = false
            recomputeOverlayVisibility()
        }
        return true
    }

    func process(lines: [String]) {
        var event = TraceEvent(.power, lines: lines)
        event.accountHi = localAccountHi
        event.accountLo = localAccountLo
        defer { trace(event) }
        parser.feed(lines)
        if routeBattlegrounds() {
            let trackerState = battlegroundsTracker.feed(lines)
            if battlegroundsSession != trackerState { battlegroundsSession = trackerState }
            if let s = trackerState {
                if battlegroundsRatingToken != s.token {
                    battlegroundsRatingToken = s.token
                    battlegroundsGameStartRating = battlegroundsRating
                }
                if s.ended { recordBattlegroundsResultIfNeeded(s) }
            }
            if let hover = battlegroundsHoverPlace, let s = trackerState,
               s.inCombat || s.ended || s.player(atPlace: hover) == nil {
                battlegroundsHoverPlace = nil
            }
            return
        }
        learnLocalAccountIfReliable()
        guard let raw = parser.snapshot() else { return }
        event.expected = TraceEvent.summary(raw)
        rawSnapshot = raw
        applyDisplaySnapshot()
    }

    /// 只在本地身份来源足够可靠时学习账号：
    /// - 真实 BattleTag 只出现在本地玩家（`.namedPlayer`）；
    /// - 只有一位玩家带 GameAccountId（`.singleAccount`）；
    /// - 已经匹配到已保存的本地账号（`.preferredAccount`）。
    /// 不从未经证实的 PlayerID=1 兜底或可能出错的换牌提示中学习，避免把错误身份固化下来。
    private func learnLocalAccountIfReliable() {
        let source = parser.game.localIdentitySource
        guard source == .namedPlayer || source == .singleAccount || source == .preferredAccount else { return }
        guard let local = parser.game.localPlayerEntity() else { return }
        if let name = PlayerSnapshot.realName(from: parser.game.playerNames[local.id]), localPlayerName != name {
            localPlayerName = name
            UserDefaults.standard.set(name, forKey: "localPlayerName")
        }
        guard local.accountHi != 0 || local.accountLo != 0 else { return }
        if localAccountHi != local.accountHi || localAccountLo != local.accountLo {
            localAccountHi = local.accountHi
            localAccountLo = local.accountLo
            parser.setPreferredLocalAccount(hi: local.accountHi, lo: local.accountLo)
            UserDefaults.standard.set(local.accountHi, forKey: "localAccountHi")
            UserDefaults.standard.set(local.accountLo, forKey: "localAccountLo")
        }
    }

    // MARK: - 炉石 Decks.log（自动读取收藏卡组 / 当前选中的卡组）

    private func handleDecksLogReset() {
        decksParser.resetStream(clearSelection: true)
        lastHandledStartedSequence = decksParser.selectedSequence
        selectedCollectionDeck = nil
        lastGameDeck = nil
        lastStartedKind = nil
        clearDeckPreview()
    }

    private func processDecksLines(_ lines: [String]) {
        let update = decksParser.feed(lines)
        var event = TraceEvent(.decks, lines: lines)
        event.expected = TraceEvent.summary(update)
        defer { trace(event) }
        for edited in update.edits { adoptFinishedArenaDeckIfNeeded(edited) }
        for saved in update.arenaSnapshots {
            saveArenaDeck(saved.asDeck(), deckKey: "blizzard:" + saved.id, name: saved.name, replaceExisting: true)
        }
        if update.collectionChanged { publishCollection() }
        if let deck = update.startedDeck, update.startedSequence > lastHandledStartedSequence {
            lastHandledStartedSequence = update.startedSequence
            handleStartedDeck(deck, kind: update.startedKind)
        }
    }

    /// 竞技场重选会先临时增加到 35 张，弃掉 5 张后由 `Decks.log` 的
    /// `Finished Editing Deck:` 写出最终 30 张。它是权威列表，优先级高于编辑器 OCR 的局部列表。
    private func adoptFinishedArenaDeckIfNeeded(_ edited: CollectionDeck) {
        guard arenaLogParser.receiveEdit(edited, at: ProcessInfo.processInfo.systemUptime) else { return }
        lastArenaDraftSnapshot = arenaLogParser.state
        deckEditorPreviewActive = false
        deckEditorRuneSlots = nil
        applyArenaDraftSnapshot(lastArenaDraftSnapshot)
    }

    /// 点击「开始」进入匹配时炉石会写出本次要使用的整套卡组：
    /// 先把它作为「已选卡组」整副显示出来；进对局后直接用它补全整个牌库。
    private func handleStartedDeck(_ deck: CollectionDeck, kind: DeckStartKind?) {
        if deckEditorPreviewActive { deckEditorPreviewActive = false }
        if deckEditorRuneSlots != nil { deckEditorRuneSlots = nil }
        if kind == .arena {
            if deck.totalCards == 30 {
                lastArenaDeck = deck.asDeck()
                if arenaLogParser.confirm(deck) {
                    lastArenaDraftSnapshot = arenaLogParser.state
                    arenaDraftDeck = lastArenaDeck
                    arenaDraftInProgress = false
                }
            }
            // 牌表已由 processDecksLines 按批次存档。这里仅驱动本次匹配的预览。
        }
        guard !battlegroundsActive else { return }
        arenaScreenSuppression = false
        selectedCollectionDeck = deck
        lastStartedKind = kind
        currentDeckKey = "blizzard:\(deck.id)"
        deckTitle = deck.name
        if isDemoRunning { return }
        // 对局进行中不打断对局界面；等这一局结束后的下一次匹配再显示。
        guard snapshot == nil || snapshot?.phase == .ended else { return }
        previewDeck = deck.asDeck()
        previewDeckKind = kind
        showingDeckPreview = true
        overlayDismissedThisGame = false
        recapHidden = false
        cancelRecapTimer()
        if snapshot?.phase == .ended {
            // 上一局已经结束：这可能是回放到上局的「开始」事件，也可能是在选牌页等待下一局。
            // 保留整套牌详情，不再 3 分钟后自动收起。
            cancelPreviewTimer()
        } else {
            schedulePreviewHide()
        }
        if rawSnapshot != nil { applyDisplaySnapshot() }
        recomputeOverlayVisibility()
    }

    private func schedulePreviewHide() {
        previewWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.showingDeckPreview = false
            self.previewDeck = nil
            self.previewDeckKind = nil
            if self.snapshot == nil || self.snapshot?.phase == .ended { self.recapHidden = true }
            self.recomputeOverlayVisibility()
        }
        previewWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: item)
    }

    private func cancelPreviewTimer() {
        previewWorkItem?.cancel()
        previewWorkItem = nil
    }

    private func clearDeckPreview() {
        cancelPreviewTimer()
        if deckEditorPreviewActive { deckEditorPreviewActive = false }
        if deckEditorRuneSlots != nil { deckEditorRuneSlots = nil }
        if showingDeckPreview { showingDeckPreview = false }
        if previewDeck != nil { previewDeck = nil }
        if previewDeckKind != nil { previewDeckKind = nil }
        recomputeOverlayVisibility()
    }

    /// 控制台里手动预览某个从炉石读到的卡组（悬浮窗右侧显示整套牌）。
    func previewCollectionDeck(_ id: String) {
        guard let deck = collectionDecks.first(where: { $0.id == id }) else { return }
        selectedCollectionDeck = deck
        currentDeckKey = "blizzard:\(deck.id)"
        deckTitle = deck.name
        previewDeck = deck.asDeck()
        previewDeckKind = nil
        showingDeckPreview = true
        overlayDismissedThisGame = false
        recapHidden = false
        cancelRecapTimer()
        schedulePreviewHide()
        recomputeOverlayVisibility()
    }

    /// 当前用于卡牌联动高亮的来源：优先记牌器行悬停，其次游戏内手牌/场面悬停。
    var activeLinkSource: TrackerLinkSource? {
        if let id = hoveredTrackerCardID, let zone = hoveredTrackerZone, let side = hoveredTrackerSide {
            return TrackerLinkSource(cardID: id, name: hoveredTrackerCardName, side: side, zone: zone)
        }
        if let id = hoveredGameCardID {
            // 屏幕识别只覆盖我方手牌/场面，属于生效中的来源。
            return TrackerLinkSource(cardID: id, name: hoveredGameCardName, side: .local, zone: .hand)
        }
        return nil
    }

    /// 记牌器某行进入/离开悬停。用行 key 防止在相邻行之间切换时旧行退出把新行状态清掉。
    func setTrackerRowHover(cardID: String?, name: String?, rowID: String, sectionID: String, inside: Bool) {
        let key = "\(sectionID)|\(rowID)"
        if inside {
            guard let cardID, !cardID.isEmpty else { return }
            guard let location = Self.trackerLocation(sectionID: sectionID) else { return }
            hoveredTrackerKey = key
            if hoveredTrackerCardID != cardID { hoveredTrackerCardID = cardID }
            if hoveredTrackerCardName != name { hoveredTrackerCardName = name }
            if hoveredTrackerSide != location.side { hoveredTrackerSide = location.side }
            if hoveredTrackerZone != location.zone { hoveredTrackerZone = location.zone }
        } else if hoveredTrackerKey == key {
            clearTrackerRowHover()
        }
    }

    /// 手动把某个奥秘候选标记为已排除/恢复可能；只影响本局候选列表显示。
    func toggleSecretCandidateExclusion(_ cardID: String) {
        guard !cardID.isEmpty else { return }
        if manuallyExcludedSecretCardIDs.contains(cardID) {
            manuallyExcludedSecretCardIDs.remove(cardID)
        } else {
            manuallyExcludedSecretCardIDs.insert(cardID)
        }
    }

    func clearTrackerRowHover() {
        hoveredTrackerKey = nil
        if hoveredTrackerCardID != nil { hoveredTrackerCardID = nil }
        if hoveredTrackerCardName != nil { hoveredTrackerCardName = nil }
        if hoveredTrackerSide != nil { hoveredTrackerSide = nil }
        if hoveredTrackerZone != nil { hoveredTrackerZone = nil }
    }

    private static func trackerLocation(sectionID: String) -> (side: TrackerSide, zone: TrackerZone)? {
        switch sectionID {
        case "deck", "deck-bottom", "deck-generated": return (.local, .deck)
        case "opp-deck", "opp-deck-bottom": return (.opponent, .deck)
        case "hand": return (.local, .hand)
        case "opp-hand": return (.opponent, .hand)
        case "board": return (.local, .board)
        case "opp-board": return (.opponent, .board)
        case "other": return (.local, .other)
        case "opp-other": return (.opponent, .other)
        default: return nil
        }
    }

    /// 选牌页 OCR 跟随：在套牌选择页点选任意卡组后，悬浮窗右侧同步显示该套牌，
    /// 控制台「炉石卡组」里的「已选」标记也同步移动。
    func followSelectedDeckFromScreen(_ deck: CollectionDeck, allowWhileGameActive: Bool = false) {
        guard !isDemoRunning else { return }
        guard allowWhileGameActive || snapshot == nil || snapshot?.phase == .ended else { return }
        arenaScreenSuppression = false
        deckEditorPreviewActive = false
        deckEditorRuneSlots = nil
        let unchanged = selectedCollectionDeck?.id == deck.id
            && previewDeck?.name == deck.name
            && showingDeckPreview
        if unchanged { return }
        selectedCollectionDeck = deck
        currentDeckKey = "blizzard:\(deck.id)"
        usingCollectionDeck = true
        previewDeck = deck.asDeck()
        previewDeckKind = nil
        showingDeckPreview = true
        recapHidden = false
        deckTitle = deck.name
        cancelRecapTimer()
        cancelPreviewTimer()
        recomputeOverlayVisibility()
    }

    /// 套牌编辑器 OCR 跟随：右侧套牌列表实时变化时更新预览，
    /// 死亡骑士的符文需求随 DeckRuneStrip 自动更新。
    func followDeckEditorFromScreen(_ deck: Deck, runeSlots: [RuneKind]? = nil) {
        guard !isDemoRunning, !arenaDraftInProgress else { return }
        guard snapshot == nil || snapshot?.phase == .ended else { return }
        arenaScreenSuppression = false
        let previousName = previewDeck?.name.filter { !$0.isWhitespace }
        let incomingName = deck.name.filter { !$0.isWhitespace }
        let unchanged = deckEditorPreviewActive && showingDeckPreview
            && previousName == incomingName
            && previewDeck?.heroClass == deck.heroClass
            && previewDeck?.cards == deck.cards
            && deckEditorRuneSlots == runeSlots
        deckEditorPreviewActive = true
        deckEditorRuneSlots = runeSlots
        if unchanged { return }
        previewDeck = deck
        previewDeckKind = nil
        showingDeckPreview = true
        overlayDismissedThisGame = false
        recapHidden = false
        deckTitle = deck.name
        cancelRecapTimer()
        cancelPreviewTimer()
        recomputeOverlayVisibility()
    }

    /// 离开套牌编辑器/切到别的页面后，仅撤掉「编辑中」状态，保留最后预览。
    func leaveDeckEditorScreen() {
        guard deckEditorPreviewActive else { return }
        guard snapshot == nil || snapshot?.phase == .ended else { return }
        deckEditorPreviewActive = false
        deckEditorRuneSlots = nil
        recomputeOverlayVisibility()
    }

    /// 屏幕悬浮识别回调：只记录当前悬停的卡牌身份，行视图据此做明暗高亮。
    func setHoveredGameCard(cardID: String?, name: String?) {
        guard hoveredGameCardID != cardID || hoveredGameCardName != name else { return }
        hoveredGameCardID = cardID
        hoveredGameCardName = name
    }

    func clearHoveredGameCard() {
        guard hoveredGameCardID != nil || hoveredGameCardName != nil else { return }
        hoveredGameCardID = nil
        hoveredGameCardName = nil
    }

    /// 新抽到 / 新进入手牌的实体 ID：在记牌器里做短时间的渐显高亮。
    private func markRecentlyDrawnHandIDs(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        recentlyDrawnHandIDs.formUnion(ids)
        recentlyDrawnClearWork?.cancel()
        let batch = recentlyDrawnHandIDs
        let work = DispatchWorkItem { [weak self] in
            self?.recentlyDrawnHandIDs.subtract(batch)
        }
        recentlyDrawnClearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
    }

    private func clearRecentlyDrawnHandIDs() {
        recentlyDrawnClearWork?.cancel()
        recentlyDrawnClearWork = nil
        if !recentlyDrawnHandIDs.isEmpty { recentlyDrawnHandIDs.removeAll() }
    }

    /// 控制台按钮和首次需要屏幕识别时都会调用；macOS 负责只在必要时弹出授权窗口/加入系统设置列表。
    func requestScreenCaptureAuthorization() {
        if CGRequestScreenCaptureAccess() {
            deckFollowNotice = nil
        } else {
            deckFollowNotice = ScreenAccessCopy.permissionNotice
        }
    }

    /// 用当前卡组补全「牌库里还没揭示的牌」，并把结果发布给界面。
    /// 优先级：已导入/自动检测到的卡组 → 未导入卡组时用「自动学习」卡组部分/完整补全。
    private func applyDisplaySnapshot() {
        guard let raw = rawSnapshot else { return }
        if isDemoRunning {
            clearDeckDetection()
            if usingLearnedDeckID != nil { usingLearnedDeckID = nil }
            let next = OpponentDeckPlanResolver.applying(plan: activeOpponentPlan, to: raw)
            if next != snapshot { handle(snapshot: next) }
            return
        }
        let known = knownDecksForDetection
        let detection = DeckDetector.detect(snapshot: raw, decks: known, preferredID: activeDeckID)
        let detectedID = detection.deck?.id
        if autoDetectedDeckID != detectedID { autoDetectedDeckID = detectedID }
        if autoDetectedMatchedCount != detection.matchedCount { autoDetectedMatchedCount = detection.matchedCount }
        if autoDetectedEvidenceCount != detection.evidenceCount { autoDetectedEvidenceCount = detection.evidenceCount }

        let importedDeck = completionDeck(for: raw, detection: detection)
        let usedCollectionDeck = importedDeck?.externalID != nil
        if usingCollectionDeck != usedCollectionDeck { usingCollectionDeck = usedCollectionDeck }
        // 用「开始匹配」时炉石写出的卡组时，把检测结果显示为这套牌，保持标题 / 徽标一致。
        if usedCollectionDeck, let importedDeck, autoDetectedDeckID != importedDeck.id {
            autoDetectedDeckID = importedDeck.id
        }
        // 没有可用的导入卡组时，边打边学：把本局初始牌库揭示出的牌累计进「自动学习」卡组
        if importedDeck == nil, raw.phase != .ended {
            learnFromSnapshot(raw)
        }

        var display = raw
        var learnedID: UUID?
        if let deck = importedDeck {
            display = raw.completingUnknownDeck(with: deck)
        } else if let learned = matchingLearnedDeck(for: raw) {
            let filled = raw.completingUnknownDeck(with: learned.asDeck())
            if filled != raw {
                display = filled
                learnedID = learned.id
            }
        }
        if usingLearnedDeckID != learnedID { usingLearnedDeckID = learnedID }
        // A13：用户手动导入的对手牌表（只在对手职业匹配时生效；未知信息不猜）
        display = OpponentDeckPlanResolver.applying(plan: activeOpponentPlan, to: display)
        // 记录这一局实际用的卡组身份：胜率按这副牌统计，而不是按职业或同名合并。
        let newKey: String?
        if let deck = importedDeck {
            newKey = deckKey(for: deck)
        } else if let lid = learnedID {
            newKey = "learned:\(lid.uuidString)"
        } else {
            newKey = nil
        }
        if currentDeckKey != newKey { currentDeckKey = newKey }
        if raw.phase != .ended {
            if let deck = importedDeck {
                lastGameDeck = deck
                // 只有天梯/休闲/竞技场读到的炉石收藏套牌才保留来源；导入/学习卡组不带「已选卡组」标记。
                if deck.externalID == nil { lastStartedKind = nil }
            } else if let lid = learnedID, let learned = learnedDecks.first(where: { $0.id == lid }) {
                lastGameDeck = learned.asDeck()
                lastStartedKind = nil
            } else {
                lastGameDeck = nil
            }
        }
        if display != snapshot { handle(snapshot: display) }
        // 标题：「自动学习」卡组命中时显示它的名字；否则用导入卡组的检测结果
        let title: String
        if learnedID != nil, autoDetectedDeckID == nil, let ld = learnedDecks.first(where: { $0.id == learnedID }) {
            title = ld.name
        } else {
            title = resolveDeckTitle(raw)
        }
        if deckTitle != title { deckTitle = title }
    }

    /// 观察本局初始牌库已经揭示的牌并累计进自动学习卡组（同一局只计一次 gamesSeen）。
    private func learnFromSnapshot(_ raw: GameSnapshot) {
        let revealed = raw.localInitialDeckRevealed
        guard !revealed.isEmpty, raw.local.heroClass != .neutral else { return }
        let before = learnedDecks
        LearnedDeckLearner.observe(
            revealed: revealed,
            heroClass: raw.local.heroClass,
            mode: raw.mode,
            into: &learnedDecks,
            countGame: !learnedCountedThisGame
        )
        if !learnedCountedThisGame { learnedCountedThisGame = true }
        if learnedDecks != before { saveLearnedDecks() }
    }

    /// 当前对局匹配到的自动学习卡组（要求本局已揭示的初始牌都在这副牌里且份数足够）。
    private func matchingLearnedDeck(for raw: GameSnapshot) -> LearnedDeck? {
        guard raw.unknownDeckCount > 0 else { return nil }
        return LearnedDeckLearner.bestMatch(
            revealedInGame: raw.localInitialDeckRevealed,
            heroClass: raw.local.heroClass,
            mode: raw.mode,
            in: learnedDecks
        )
    }

    /// 所有可用于检测/补全的卡组：手动导入 + 从炉石 `Decks.log` 读到的收藏 + 本次已选卡组。
    private var knownDecksForDetection: [Deck] {
        var out = decks
        var seen = Set(out.map(\.id))
        for c in collectionDecks {
            let d = c.asDeck()
            if seen.insert(d.id).inserted { out.append(d) }
        }
        if let s = selectedCollectionDeck {
            let d = s.asDeck()
            if seen.insert(d.id).inserted { out.append(d) }
        }
        return out
    }

    /// 队列里的卡组是否可能属于当前对局：职业一致、张数不超过初始牌库。
    private func isCompatible(_ deck: Deck, with snapshot: GameSnapshot) -> Bool {
        guard deck.totalCards > 0, deck.totalCards <= snapshot.initialDeckCount else { return false }
        if snapshot.local.heroClass != .neutral,
           let dc = deck.heroClass, dc != .neutral, dc != snapshot.local.heroClass {
            return false
        }
        return true
    }

    /// 卡组身份：炉石收藏/竞技场用 Blizzard deck ID；手动导入/学习卡组用工具内 UUID。
    func deckKey(for deck: Deck) -> String {
        if let historyKey = deck.historyKey, !historyKey.isEmpty { return historyKey }
        if let ext = deck.externalID, !ext.isEmpty { return "blizzard:\(ext)" }
        return "deck:\(deck.id.uuidString)"
    }

    /// 炉石收藏卡组的身份（与记录历史时一致）。
    func deckKey(forCollectionDeck deck: CollectionDeck) -> String {
        "blizzard:\(deck.id)"
    }

    /// 选哪套卡组来补全牌库：
    /// 1) 竞技场对局：用竞技场选到的 30 张牌表（`arenaDraftDeck` / `lastArenaDeck`），
    ///    否则交易牌/洗入牌会因牌库卡牌 ID 重新未知而无法补全；
    /// 2) 刚刚点击「开始」时炉石日志里写出的那套牌（精确、开局就能补满）；
    /// 3) 已经自动检测到的卡组；
    /// 4) 还没有任何可用的牌作证据时，若只有一套职业/张数都吻合的卡组（优先当前选中的），直接采用。
    private func completionDeck(for raw: GameSnapshot, detection: DeckDetection) -> Deck? {
        if raw.mode == .arena {
            if let deck = arenaDraftDeck ?? lastArenaDeck, isCompatible(deck, with: raw) {
                return deck
            }
        }
        if let queued = selectedCollectionDeck?.asDeck(), isCompatible(queued, with: raw) {
            return queued
        }
        if let deck = detection.deck { return deck }
        let known = knownDecksForDetection
        guard detection.evidenceCount == 0, !known.isEmpty else { return nil }
        let cls = raw.local.heroClass
        let candidates = known.filter { deck in
            guard deck.totalCards == raw.initialDeckCount else { return false }
            if cls != .neutral, let dc = deck.heroClass, dc != .neutral, dc != cls { return false }
            return true
        }
        if let active = activeDeckID, let hit = candidates.first(where: { $0.id == active }) { return hit }
        return candidates.count == 1 ? candidates[0] : nil
    }

    private func handle(snapshot snap: GameSnapshot) {
        // 预取这一局会在悬浮窗里出现的卡牌配图（后台下载/读缓存，不阻塞解析与界面）
        CardArtStore.shared.prefetch(CardArtStore.cardIDs(in: snap))
        if !isDemoRunning { replayRecorder.observe(snap) }
        // 真正进入对局后，竞技场菜单「没有套牌先隐藏」的抑制必须解除。
        if snap.phase != .ended, arenaScreenSuppression { arenaScreenSuppression = false }
        // 有对局内容后交给正常的对局显隐逻辑（结束后仍按结算条 25 秒后自动收起）。
        if manualOverlayVisible { manualOverlayVisible = false }
        // 真正进入对局后收起「已选卡组」预览，由对局面板接管。
        if snap.phase != .ended, showingDeckPreview {
            clearDeckPreview()
        }
        captureGameRankIfNeeded(for: snap)
        let previous = snapshot
        if let previous, previous.phase != .ended, snap.phase != .ended {
            let oldHand = Set(previous.hand.map(\.id))
            let newHand = Set(snap.hand.map(\.id)).subtracting(oldHand)
            markRecentlyDrawnHandIDs(newHand)
        } else if previous == nil || previous?.phase == .ended || snap.phase == .ended {
            clearRecentlyDrawnHandIDs()
        }
        if snap.phase != .playing {
            clearHoveredGameCard()
        } else if let hovered = hoveredGameCardID,
                  !snap.hand.contains(where: { $0.cardID == hovered }),
                  !snap.localBoard.contains(where: { $0.cardID == hovered }) {
            clearHoveredGameCard()
        }
        if snap.phase != .ended {
            postgameTransitionHandled = false
            if previous == nil || previous?.phase == .ended {
                // 新的一局开始：重置上一局用关闭键收起的状态（演示循环不重置）
                cancelRecapTimer()
                recapHidden = false
                didRecordGame = false
                learnedCountedThisGame = false
                manuallyExcludedSecretCardIDs.removeAll()
                if !isDemoRunning, overlayDismissedThisGame { overlayDismissedThisGame = false }
                // 新增/已有一局天梯开始时，让「记录胜率」/ 客户端统计跟着实际模式走（标准 ↔ 狂野），
                // 避免之前停留在另一模式导致当前卡组的胜率显示为空。
                if !isDemoRunning, let ladder = RankedLadder(mode: snap.mode),
                   historyModeFilter == .standard || historyModeFilter == .wild,
                   HistoryModeFilter(playMode: snap.mode) != historyModeFilter {
                    historyModeFilter = HistoryModeFilter(playMode: snap.mode)
                }
            }
            gameObservedActive = true
            deckTitle = titleForSnapshot(rawSnapshot ?? snap)
        } else {
            if previous == nil {
                // 刚启动时读到的是日志里已经结束的旧对局，不在悬浮窗中打扰用户
                // 但如果收藏卡组/上一局的套牌预览已经恢复（例如重新打开 App 时），保留这份套牌详情。
                recapHidden = !showingDeckPreview
                deckTitle = titleForSnapshot(rawSnapshot ?? snap)
            } else if previous?.phase != .ended {
                if gameObservedActive && !didRecordGame {
                    didRecordGame = true
                    if !isDemoRunning {
                        deckTitle = titleForSnapshot(rawSnapshot ?? snap)
                        recordMatch(snap)
                    }
                }
            }
            if !postgameTransitionHandled {
                postgameTransitionHandled = true
                scheduleRecapHide()
            }
        }
        snapshot = snap
        recomputeOverlayVisibility()
    }

    private func titleForSnapshot(_ snap: GameSnapshot) -> String {
        if isDemoRunning {
            clearDeckDetection()
            return demoDeckName ?? snap.local.heroClass.displayName + "卡组"
        }
        if autoDetectedDeckID == nil, let lid = usingLearnedDeckID, let learned = learnedDecks.first(where: { $0.id == lid }) {
            return learned.name
        }
        return resolveDeckTitle(snap)
    }

    private func clearDeckDetection() {
        if autoDetectedDeckID != nil { autoDetectedDeckID = nil }
        if autoDetectedMatchedCount != 0 { autoDetectedMatchedCount = 0 }
        if autoDetectedEvidenceCount != 0 { autoDetectedEvidenceCount = 0 }
    }

    private func recomputeOverlayVisibility() {
        let show = overlayEnabled && !battlegroundsActive && !overlayDismissedThisGame
            && !recapHidden && !arenaScreenSuppression
        if overlayShouldShow != show { overlayShouldShow = show }
    }

    /// 选牌页屏幕识别发现处于竞技场菜单：
    /// - 有可用套牌且「开始」可见：显示该套牌（Arena.log 的实时选牌优先）；
    /// - 正在三选一且有 Arena.log 选牌状态：显示已选牌；
    /// - 选英雄或没有任何可用数据：隐藏，避免显示上一轮旧套牌。
    func followArenaFromScreen(active: Bool) {
        guard !isDemoRunning, lastArenaDraftSnapshot.phase != .rewards else { return }
        if deckEditorPreviewActive { deckEditorPreviewActive = false }
        if deckEditorRuneSlots != nil { deckEditorRuneSlots = nil }
        if active, let deck = arenaDraftDeck ?? lastArenaDeck {
            arenaScreenSuppression = false
            guard snapshot == nil || snapshot?.phase == .ended else { return }
            if showingDeckPreview, previewDeckKind == .arena, previewDeck?.id == deck.id { return }
            previewDeck = deck
            previewDeckKind = .arena
            showingDeckPreview = true
            overlayDismissedThisGame = false
            recapHidden = false
            deckTitle = deck.name
            cancelRecapTimer()
            cancelPreviewTimer()
            recomputeOverlayVisibility()
        } else if arenaDraftInProgress, let deck = arenaDraftDeck {
            // 三选一/选英雄界面没有“开始”按钮，但 Arena.log 已经在给出实时选牌。
            arenaScreenSuppression = false
            guard snapshot == nil || snapshot?.phase == .ended else { return }
            if showingDeckPreview, previewDeckKind == .arena, previewDeck?.id == deck.id { return }
            previewDeck = deck
            previewDeckKind = .arena
            showingDeckPreview = true
            overlayDismissedThisGame = false
            recapHidden = false
            deckTitle = deck.name
            cancelRecapTimer()
            cancelPreviewTimer()
            recomputeOverlayVisibility()
        } else {
            arenaScreenSuppression = true
            if showingDeckPreview { clearDeckPreview() }
            else { recomputeOverlayVisibility() }
        }
    }

    func leaveArenaScreen() {
        guard arenaScreenSuppression else { return }
        arenaScreenSuppression = false
        recomputeOverlayVisibility()
    }

    /// 桌面客户端按钮：立即显示 / 隐藏记牌器页面（没有对局时显示“等待对局”的面板）。
    func toggleOverlayPage() {
        if overlayShouldShow {
            hideOverlayPage()
        } else {
            showOverlayPage()
        }
    }

    func showOverlayPage() {
        manualOverlayVisible = true
        // 对局已经结束、还没有恢复套牌详情时，手动唤出悬浮窗直接显示自己的卡组，
        // 而不是再次停在上一局的结束画面。
        if snapshot?.phase == .ended, previewDeck == nil, let deck = postgameDeck {
            previewDeck = deck
            previewDeckKind = lastStartedKind
            showingDeckPreview = true
            cancelRecapTimer()
            cancelPreviewTimer()
        }
        if recapHidden { recapHidden = false }
        if overlayDismissedThisGame { overlayDismissedThisGame = false }
        if !overlayEnabled {
            overlayEnabled = true
        }
        recomputeOverlayVisibility()
    }

    func hideOverlayPage() {
        manualOverlayVisible = false
        overlayDismissedThisGame = true
        recomputeOverlayVisibility()
    }

    /// 悬浮窗左上角关闭键：收起本局的两块面板（不写用户偏好，下一局自动恢复）。
    func dismissOverlay() {
        guard !overlayDismissedThisGame else { return }
        if manualOverlayVisible { manualOverlayVisible = false }
        overlayDismissedThisGame = true
        recomputeOverlayVisibility()
    }

    /// 控制栏最小化（Firestone `decktracker-control-bar` 的 minimize → `onDecktrackerToggle(false)`）：
    /// 整块面板收起为 80×80 火焰小图标，点击图标恢复展开。不再切换「精简模式」。
    func minimizePanel(_ side: TrackerSide) {
        guard !minimizedPanels.contains(side.key) else { return }
        minimizedPanels.insert(side.key)
    }

    /// 点击最小化后的火焰小图标：恢复该侧面板展开。
    func restorePanel(_ side: TrackerSide) {
        guard minimizedPanels.contains(side.key) else { return }
        minimizedPanels.remove(side.key)
    }

    /// 菜单栏「显示/隐藏记牌器悬浮窗」：关闭键收起后点一次即可恢复。
    func toggleOverlayFromMenu() {
        if overlayDismissedThisGame {
            overlayDismissedThisGame = false
            if !overlayEnabled { overlayEnabled = true } else { recomputeOverlayVisibility() }
        } else {
            overlayEnabled.toggle()
        }
    }

    private func scheduleRecapHide() {
        cancelRecapTimer()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.recapWorkItem = nil
            guard !self.isDemoRunning else {
                self.recapHidden = true
                self.recomputeOverlayVisibility()
                return
            }
            // 对局结束后不要停在结束画面：回到只显示我方套牌详情的界面。
            // 如果用户已经手动展开了某个套牌预览，则尊重用户的选择。
            if !self.showingDeckPreview, let deck = self.postgameDeck {
                self.previewDeck = deck
                self.previewDeckKind = self.lastStartedKind
                self.showingDeckPreview = true
                self.recapHidden = false
                self.cancelPreviewTimer()
                self.recomputeOverlayVisibility()
                return
            }
            if self.showingDeckPreview {
                self.recapHidden = false
                self.recomputeOverlayVisibility()
                return
            }
            self.recapHidden = true
            self.recomputeOverlayVisibility()
        }
        recapWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: item)
    }

    /// 对局结束后要恢复显示的卡组：优先本局实际用到的卡组，其次当前选中的收藏/导入卡组。
    private var postgameDeck: Deck? {
        if lastStartedKind == .arena || snapshot?.mode == .arena {
            if lastArenaDraftSnapshot.phase == .rewards { return nil }
            return arenaDraftDeck ?? lastArenaDeck ?? lastGameDeck
        }
        if let deck = lastGameDeck { return deck }
        if let selected = selectedCollectionDeck { return selected.asDeck() }
        if let id = autoDetectedDeckID, let deck = decks.first(where: { $0.id == id }) { return deck }
        if let deck = decks.first(where: { $0.id == activeDeckID }) { return deck }
        if let lid = usingLearnedDeckID, let learned = learnedDecks.first(where: { $0.id == lid }) {
            return learned.asDeck()
        }
        return nil
    }

    private func cancelRecapTimer() {
        recapWorkItem?.cancel()
        recapWorkItem = nil
    }

    // MARK: - Logging config

    func refreshLogConfig() {
        // 旧版本只写了 Power/Decks；已开启日志的用户自动补上 Arena，无需再点一键开启。
        if LogConfigManager.isPowerEnabled(), LogConfigManager.isDecksEnabled(),
           !LogConfigManager.isArenaEnabled() {
            _ = try? LogConfigManager.enable()
        }
        let enabled = LogConfigManager.isEnabled()
        if enabled != logConfigEnabled { logConfigEnabled = enabled }

        var clientConfigURL: URL?
        var clientEnabled = false
        if enabled, let result = try? LogConfigManager.ensureClientLogSizeLimit() {
            clientConfigURL = result.url
            clientEnabled = LogConfigManager.isClientLogSizeLimitEnabled(url: result.url)
        }
        if clientEnabled != clientLogLimitEnabled { clientLogLimitEnabled = clientEnabled }

        let runningApps = NSWorkspace.shared.runningApplications.filter { HearthstoneApp.isHearthstone($0) && !$0.isTerminated }
        let running = !runningApps.isEmpty
        if running != hearthstoneRunning { hearthstoneRunning = running }

        // log.config 只在炉石启动时读取：若配置文件比当前炉石进程启动时间还新，说明本次启动没有生效，需要重启炉石。
        var needsRestart = false
        if enabled, let launch = runningApps.compactMap({ $0.launchDate }).min() {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: LogConfigManager.defaultConfigURL.path),
               let configDate = attrs[.modificationDate] as? Date,
               configDate > launch.addingTimeInterval(1) {
                needsRestart = true
            }
            if let clientConfigURL,
               let attrs = try? FileManager.default.attributesOfItem(atPath: clientConfigURL.path),
               let configDate = attrs[.modificationDate] as? Date,
               configDate > launch.addingTimeInterval(1) {
                needsRestart = true
            }
        }
        if needsRestart != hearthstoneNeedsRestart { hearthstoneNeedsRestart = needsRestart }
    }

    func enableLogging() {
        do {
            let changed = try LogConfigManager.enable()
            refreshLogConfig()
            let clientNote = clientLogLimitEnabled
                ? "已同时解除炉石 10MB 日志大小上限（写入 client.config）。"
                : "但未能解除炉石 10MB 日志大小上限（请检查炉石安装目录权限）。"
            logNotice = changed
                ? "已写入炉石日志配置（Power + Decks + Arena）。\(clientNote)请完全退出并重新启动炉石；竞技场选牌和套牌都会自动跟随。"
                : "炉石日志配置已经处于开启状态（Power + Decks + Arena）。\(clientNote)直接重启炉石即可。"
        } catch {
            refreshLogConfig()
            logNotice = "写入日志配置失败：\(error.localizedDescription)"
        }
    }

    func rescanLogs() {
        refreshLogConfig()
        if !isDemoRunning {
            monitor.rescan()
            decksMonitor.rescan()
        }
    }

    func setLogsDirectory(_ url: URL?) {
        if let url {
            // 如果选中的是炉石安装目录，自动下沉到 Logs 子目录
            var target = url
            let logs = url.appendingPathComponent("Logs", isDirectory: true)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: logs.path, isDirectory: &isDir), isDir.boolValue {
                target = logs
            }
            logsDirectory = target
            UserDefaults.standard.set(target.path, forKey: "logsDirectoryPath")
        } else {
            logsDirectory = nil
            UserDefaults.standard.removeObject(forKey: "logsDirectoryPath")
        }
        if !isDemoRunning {
            monitor.setSource(currentSource())
        }
        decksMonitor.setSource(.auto(logsDirectory: logsDirectory))
    }

    // MARK: - Deck title

    private func initialCounts(of snap: GameSnapshot) -> [String: Int] {
        var counts: [String: Int] = [:]
        for s in snap.remainingDeck { counts[s.cardID, default: 0] += s.count }
        for s in snap.generatedInDeck { counts[s.cardID, default: 0] += s.count }
        for d in snap.drawnCards { counts[d.cardID, default: 0] += d.count }
        return counts
    }

    func resolveDeckTitle(_ snap: GameSnapshot) -> String {
        if isDemoRunning {
            clearDeckDetection()
            return demoDeckName ?? "演示卡组"
        }
        // 点击「开始」时炉石已经写明了本次使用的整套卡组：优先用它，开局即可显示牌库全貌。
        if let queued = selectedCollectionDeck?.asDeck(), isCompatible(queued, with: snap) {
            if autoDetectedDeckID != queued.id { autoDetectedDeckID = queued.id }
            if !usingCollectionDeck { usingCollectionDeck = true }
            return queued.name
        }
        // 仿 Firestone / HDT：不要求整副牌库都对上，根据日志里已经揭示的牌逐步匹配卡组。
        let known = knownDecksForDetection
        let detection = DeckDetector.detect(snapshot: snap, decks: known, preferredID: activeDeckID)
        let detectedID = detection.deck?.id
        if autoDetectedDeckID != detectedID { autoDetectedDeckID = detectedID }
        if autoDetectedMatchedCount != detection.matchedCount { autoDetectedMatchedCount = detection.matchedCount }
        if autoDetectedEvidenceCount != detection.evidenceCount { autoDetectedEvidenceCount = detection.evidenceCount }

        if let deck = detection.deck { return deck.name }
        // 还没看到任何可用的牌（例如刚进换牌阶段）：先显示当前选中的卡组名——但只在职业对得上时
        if detection.evidenceCount == 0, let active = known.first(where: { $0.id == activeDeckID }),
           active.heroClass == nil || active.heroClass == .neutral || active.heroClass == snap.local.heroClass {
            return active.name
        }
        let cls = snap.local.heroClass
        return cls == .neutral ? "自动识别卡组" : "\(cls.displayName) · 自动识别"
    }

    /// 当前卡组的战绩汇总：只含「套牌胜率」与「对阵本局对手职业的胜率」两行。
    /// 演示对局用示例战绩；真实对局按当前标题对应的卡组名过滤本地历史战绩。
    /// 局内统计只看本局模式，**不受主控制台「段位筛选」影响**（避免在局内切段位后数字突然变化）。
    func winStats() -> DeckWinStats {
        let name = deckTitle
        let opponent = snapshot?.opponent.heroClass
        if isDemoRunning { return DeckWinStats.demo(deckName: name).focusing(on: opponent) }
        // 局内顶部战绩按当前这一局的模式显示，标准/狂野/竞技场不混在一起。
        let mode = HistoryModeFilter(playMode: snapshot?.mode)
        return winStats(named: name, key: currentDeckKey, filter: mode, rankFilter: nil).focusing(on: opponent)
    }

    private func historyEntries(filter: HistoryModeFilter, rankFilter: RankBracket? = nil) -> [DeckWinStats.Entry] {
        history.filter { record in
            guard filter.matches(record) else { return false }
            if let rankFilter { return record.rankBracket == rankFilter }
            return true
        }.map {
            DeckWinStats.Entry(
                deckName: $0.deckName,
                opponentClass: $0.opponentClass,
                result: $0.result,
                date: $0.date,
                deckKey: $0.deckKey
            )
        }
    }

    private func winStats(named name: String, key: String?, filter: HistoryModeFilter, rankFilter: RankBracket? = nil) -> DeckWinStats {
        let entries = historyEntries(filter: filter, rankFilter: rankFilter)
        if let key {
            let res = DeckVariantResolver.resolution(forKey: key, name: name, groups: deckVariantGroups)
            return DeckWinStats.summarize(entries: entries, deckName: name, deckKeys: res.keys, legacyNames: res.legacyNames)
        }
        return DeckWinStats.summarize(entries: entries, deckName: name, deckKey: nil)
    }

    /// 主页面「我的卡组」用：某一副导入/卡组的历史累计胜率（按卡组身份过滤，并跟随当前模式 + 段位筛选）。
    func winStats(forDeck deck: Deck, ladderScope: RankedLadder? = nil) -> DeckWinStats {
        let filter = ladderScope.map { HistoryModeFilter(playMode: $0.mode) } ?? historyModeFilter
        return winStats(named: deck.name, key: deckKey(for: deck), filter: filter, rankFilter: historyRankFilter)
    }

    /// 主页面「炉石卡组」用：从炉石 Decks.log 读到的某副收藏卡组的累计胜率（同样跟随模式 + 段位筛选）。
    func winStats(forCollectionDeck deck: CollectionDeck, ladderScope: RankedLadder? = nil) -> DeckWinStats {
        let filter = ladderScope.map { HistoryModeFilter(playMode: $0.mode) } ?? historyModeFilter
        return winStats(named: deck.name, key: deckKey(forCollectionDeck: deck), filter: filter, rankFilter: historyRankFilter)
    }

    /// D2：当前模式筛选下的段位分段胜率（全部卡组）。传 `deck` 时按该卡组的身份过滤。
    /// 新增：可按我方职业 `heroClass` 与卡组身份 `deckKey`（`deckName`）继续收窄。
    func rankBracketSummary(forDeck deck: Deck? = nil, heroClass: HeroClass? = nil, deckVariantKey: String? = nil, deckName: String? = nil) -> RankBracketSummary {
        let records = history.filter { historyModeFilter.matches($0) }
        if let deck {
            let key = deckKey(for: deck)
            let res = DeckVariantResolver.resolution(forKey: key, name: deck.name, groups: deckVariantGroups)
            return RankBracketStatsBuilder.buildForClass(records: records, localClass: heroClass, deckName: deck.name, deckKeys: res.keys, legacyNames: res.legacyNames)
        }
        if let deckVariantKey {
            let name = deckName ?? ""
            let res = DeckVariantResolver.resolution(forKey: deckVariantKey, name: name, groups: deckVariantGroups)
            return RankBracketStatsBuilder.buildForClass(records: records, localClass: heroClass, deckName: name, deckKeys: res.keys, legacyNames: res.legacyNames)
        }
        if let deckName {
            // 旧记录没有 deckKey，只能按卡组名过滤
            return RankBracketStatsBuilder.buildForClass(records: records, localClass: heroClass, deckName: deckName, deckKeys: nil, legacyNames: [deckName])
        }
        return RankBracketStatsBuilder.buildForClass(records: records, localClass: heroClass, deckName: nil, deckKeys: nil, legacyNames: nil)
    }

    /// 段位卡片第一行：当前模式/段位筛选下，按我方职业的胜率与场次。
    func rankClassStats() -> [ClassWinStat] {
        let records = history.filter { historyModeFilter.matches($0) }
        return RankBracketStatsBuilder.classBreakdown(records: records)
    }

    /// 记录胜率卡片：某段位下有对局的我方职业（按场次从多到少）。
    func rankClassStats(in bracket: RankBracket) -> [ClassWinStat] {
        let records = history.filter { $0.playMode == activeRankLadder.mode && $0.rankBracket == bracket }
        return RankBracketStatsBuilder.classBreakdown(records: records, rankBracket: bracket)
    }

    /// 段位卡片：某职业下的各卡组胜率（`heroClass == nil` 时列出全部职业的卡组）。
    func rankDeckStats(heroClass: HeroClass?) -> [DeckClassWinStat] {
        let records = history.filter { $0.playMode == activeRankLadder.mode }
        return RankBracketStatsBuilder.deckBreakdown(records: records, localClass: heroClass)
    }

    /// 控制台「记录胜率」的独立模式：标准与狂野不共用段位/胜率。
    /// `最近对局` 的筛选有「全部/竞技场」时，也可以单独查看这两个天梯。
    func selectRankLadder(_ ladder: RankedLadder) {
        if historyModeFilter == .standard || historyModeFilter == .wild {
            historyModeFilter = ladder == .wild ? .wild : .standard
        } else {
            activateRankLadder(ladder)
        }
    }

    /// D2：切换段位。既是之后新对局的记录段位，也是主控制台统计/卡组详情的段位筛选。
    /// 若当前精确段位（如「铂金 9」）不属于所选分段，则清除精确段位，只保留 6 段分组。
    func selectRankBracket(_ bracket: RankBracket) {
        var next = rankBook
        let key = activeRankLadder.rawValue
        next.brackets[key] = bracket
        if let pos = rankBook.positions[key], pos.bracket != bracket {
            rankCoordinator.rescan(activeRankLadder)
            pageRevision += 1
            next.positions[key] = nil
            next.stars[key] = nil
            rankPositionSource = nil
            rankDetectionStatus = nil
        }
        rankBook = next
        historyRankFilter = bracket
    }

    func selectRankPosition(_ position: RankPosition, source: RankPositionSource, ladder: RankedLadder? = nil) {
        let target = ladder ?? activeRankLadder
        guard source == .manual || isPreview else { return }
        correctRank(position, ladder: target, stars: nil)
    }

    private func correctRank(_ position: RankPosition, ladder: RankedLadder, stars: Int?) {
        guard let reading = rankCoordinator.submit(.manual, ladder: ladder, position: position, stars: stars) else { return }
        pageRevision += 1
        publishRank(reading)
    }

    private func publishRank(_ reading: RankReading) {
        let target = reading.ladder
        var next = rankBook
        next.apply(reading)
        let changed = next != rankBook
        if changed { rankBook = next }
        if !rankCoordinator.ended, rankCoordinator.ladder == target {
            currentGameRankPosition = reading.position
            currentGameRankBracket = reading.position.bracket
            currentGameRankStars = reading.stars
        }
        if reading.source == .lobby {
            objectWillChange.send()
            if activeRankLadder != target { selectRankLadder(target) }
            else if !changed && rankPositionSource == .screen { return }
        }
        if target == activeRankLadder {
            rankPositionSource = reading.source == .manual ? .manual : .screen
            historyRankFilter = reading.position.bracket
            rankDetectionStatus = target.title + " · " + reading.source.rawValue + "确认 · " + reading.position.title
                + (reading.stars.map { " · " + String($0) + " 星" } ?? "")
        }
    }

    func acceptsRankCapture(_ ladder: RankedLadder) -> Bool {
        switch lobbyPage {
        case .arena, .battlegrounds, .conflict: return false
        case let .ranked(current): return ladder == current
        case .unknown: return true
        }
    }

    @discardableResult
    func submitScreenRankObservation(ladder: RankedLadder, position: RankPosition, stars: Int?,
                                     source: RankInput, confidence: Double, token: String? = nil) -> Bool {
        guard !isDemoRunning, source != .manual, acceptsRankCapture(ladder),
              let reading = rankCoordinator.submit(source, ladder: ladder, position: position,
                                                   stars: stars, token: token, confidence: confidence) else { return false }
        publishRank(reading)
        return true
    }

    func correctGameStars(_ value: Int, token: String, position: RankPosition) {
        guard let snap = snapshot, !isDemoRunning, snap.phase != .ended,
              !token.isEmpty, gameRankBracketToken == token, snap.gameCreatedToken == token,
              currentGameRankPosition == position, position.league != .legend,
              let ladder = RankedLadder(mode: snap.mode), rankCoordinator.ladder == ladder,
              !rankCoordinator.ended else { return }
        correctRank(position, ladder: ladder, stars: value)
    }

    /// 从竞技场界面的「你的等级 996」写入；只给主控制台展示。
    func applyScreenDetectedArenaRating(_ rating: Int) {
        guard rating > 0 else { return }
        let clamped = min(99_999, rating)
        guard arenaRating != clamped else { return }
        arenaRating = clamped
        if !isPreview { UserDefaults.standard.set(clamped, forKey: "arenaRating") }
    }

    /// 酒馆战棋页面的「你的等级 996」单独保存，不能和竞技场等级混用。
    func applyScreenDetectedBattlegroundsRating(_ rating: Int) {
        guard rating > 0 else { return }
        let clamped = min(99_999, rating)
        guard battlegroundsRating != clamped else { return }
        battlegroundsRating = clamped
        if !isPreview { UserDefaults.standard.set(clamped, forKey: "battlegroundsRating") }
    }

    /// 控制台「识别屏幕」按钮：请求 Watcher 立即重新识别一次。
    func requestRankRescan() {
        rankCoordinator.rescan(activeRankLadder)
        pageRevision += 1
        rankDetectionStatus = "正在识别屏幕上的段位徽章…"
        rankRescanNonce &+= 1
    }

    /// 当前这一局是否已被用户手动改过段位（自动识别不再覆盖）。
    func isManualRankLockedForCurrentGame() -> Bool {
        let token = snapshot?.gameCreatedToken ?? ""
        return !token.isEmpty && rankCoordinator.token == token && rankCoordinator.locked
    }

    /// 切换控制台当前天梯：标准/狂野使用各自的段位和 6 段分组，不继承另一模式。
    private func activateRankLadder(_ ladder: RankedLadder) {
        if activeRankLadder != ladder {
            activeRankLadder = ladder
            rankPositionSource = nil
            rankDetectionStatus = nil
        }
        if currentRankBracket == nil {
            // 新天梯未设置时只用最低分组起点，不继承另一模式的分段/精确段位。
            currentRankBracket = .belowDiamond5
        }
        // 即使回到同一个天梯，也把历史筛选的段位分组同步为这个天梯当前分组。
        historyRankFilter = currentRankBracket
    }

    /// 新版本按天梯字典保存；旧版单值 key 继续写当前天梯，便于回退。
    private func saveRankLaddersIfNeeded() {
        guard !isPreview, !isLoadingPersistedRankState else { return }
        let defaults = UserDefaults.standard
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(rankBook) {
            defaults.set(data, forKey: "rankBookV2")
        }
        // 为旧版保留兼容副本。
        if let data = try? encoder.encode(rankBook.positions) {
            defaults.set(data, forKey: "rankPositionsByLadderV1")
        }
        if let data = try? encoder.encode(rankBook.brackets) {
            defaults.set(data, forKey: "rankBracketsByLadderV1")
        }
        if let data = try? encoder.encode(rankBook.stars) {
            defaults.set(data, forKey: "rankStarsByLadderV1")
        }
        if let pos = currentRankPosition {
            defaults.set(pos.encoded, forKey: "currentRankPosition")
        } else {
            defaults.removeObject(forKey: "currentRankPosition")
        }
        if let bracket = currentRankBracket {
            defaults.set(bracket.rawValue, forKey: "currentRankBracket")
        } else {
            defaults.removeObject(forKey: "currentRankBracket")
        }
    }

    /// 段位卡片：某职业在指定段位下的总胜率与各卡组胜率（只统计当前模式筛选内的对局）。
    func rankClassDeckStats(heroClass: HeroClass, bracket: RankBracket) -> (total: (wins: Int, losses: Int, ties: Int), decks: [DeckClassWinStat]) {
        let records = history.filter { $0.playMode == activeRankLadder.mode && $0.rankBracket == bracket }
        var w = 0, l = 0, t = 0
        for r in records where r.heroClass == heroClass && r.result != .unknown {
            switch r.result {
            case .win: w += 1
            case .loss: l += 1
            case .tie: t += 1
            case .unknown: break
            }
        }
        let decks = RankBracketStatsBuilder.deckBreakdown(records: records, localClass: heroClass, rankBracket: bracket)
        return ((w, l, t), decks)
    }

    /// 当前模式筛选下、尚未记录段位的旧对局数量（结果已分出胜负/平局）。
    func unrankedRecordCount() -> Int {
        history.filter { $0.playMode == activeRankLadder.mode && $0.rankBracket == nil && $0.result != .unknown }.count
    }

    /// 把未记段位的旧对局归入选中的段位（用户主动操作；不自动猜测）。
    @discardableResult
    func assignUnrankedRecords(to bracket: RankBracket) -> Int {
        var count = 0
        for i in history.indices where history[i].playMode == activeRankLadder.mode && history[i].rankBracket == nil && history[i].result != .unknown {
            history[i].rankBracketRaw = bracket.rawValue
            count += 1
        }
        if count > 0 { saveHistory() }
        return count
    }

    // MARK: - Arena（C19.1 / 竞技场单轮详情）

    /// 保存 / 更新一副竞技场套牌牌表（按套牌 ID）。空牌表或非 blizzard 身份不写；
    /// 已有更完整的牌表（张数更多）时不覆盖。
    func saveArenaDeck(_ deck: Deck, deckKey: String?, name: String? = nil, replaceExisting: Bool = false) {
        guard let deckKey, deckKey.hasPrefix("blizzard:") else { return }
        let id = String(deckKey.dropFirst("blizzard:".count)).trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !deck.cards.isEmpty else { return }
        let total = deck.cards.reduce(0) { $0 + $1.count }
        guard total == 30 else { return }
        if let existing = arenaDecks[id] {
            if existing.code == deck.code && existing.name == (name ?? deck.name) &&
                existing.cards.sorted(by: { $0.cardID < $1.cardID }) == deck.cards.sorted(by: { $0.cardID < $1.cardID }) &&
                existing.heroClassRaw == deck.heroClass?.rawValue { return }
            let existingTotal = existing.cards.reduce(0) { $0 + $1.count }
            if !replaceExisting, existingTotal >= total { return }
        }
        let trimmedName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName: String = {
            if !trimmedName.isEmpty { return trimmedName }
            if !deck.name.isEmpty { return deck.name }
            if let hero = deck.heroClass { return "\(hero.displayName)卡组" }
            return "竞技场卡组"
        }()
        var cards = deck.cards
        cards.sort { lhs, rhs in
            let lc = CardDB.shared.cost(for: lhs.cardID), rc = CardDB.shared.cost(for: rhs.cardID)
            if lc != rc { return lc < rc }
            return lhs.cardID < rhs.cardID
        }
        let record = ArenaDeckRecord(
            deckID: id,
            name: resolvedName,
            heroClassRaw: deck.heroClass?.rawValue,
            code: deck.code,
            cards: cards
        )
        arenaDecks[id] = record
        saveArenaDecks()
    }

    private func saveArenaDecks() {
        ArenaDeckStore.save(arenaDecks, to: AppPaths.arenaDecksURL)
    }

    /// 某一轮竞技场对应的套牌快照（找不到时 nil → 详情按历史战绩视图展示，不伪造牌表）。
    func arenaDeckRecord(for run: ArenaRun) -> ArenaDeckRecord? {
        guard let id = ArenaRunBuilder.arenaDeckID(from: run) else { return nil }
        return arenaDecks[id]
    }

    /// 某一轮竞技场的套牌（含牌表）；没有记录到牌表时返回 nil。
    func arenaRunDeck(_ run: ArenaRun) -> Deck? {
        guard let record = arenaDeckRecord(for: run), !record.cards.isEmpty else { return nil }
        let hero: HeroClass? = run.heroClass == .neutral ? record.heroClass : run.heroClass
        return Deck(
            name: run.deckName.isEmpty ? record.name : run.deckName,
            heroClass: hero,
            cards: record.cards,
            format: "竞技场",
            externalID: ArenaRunBuilder.arenaDeckID(from: run),
            code: record.code
        )
    }

    /// 某一轮竞技场包含的对局（从新到旧）。
    func arenaRunMatches(_ run: ArenaRun) -> [MatchRecord] {
        ArenaRunBuilder.records(in: run, from: history)
    }

    /// 某一轮竞技场的胜率与对阵全职业胜率（只统计这一轮的记录）。
    func arenaRunStats(_ run: ArenaRun) -> DeckWinStats {
        DeckWinStats.summarize(records: arenaRunMatches(run), deckName: run.deckName)
    }

    /// 当前竞技场轮次：只认正在使用的竞技场 deckKey。
    /// 新开的一轮还没有结束过任何对局时返回 nil（界面显示 0-0），不能拿上一轮已结束的 5-3 充数。
    /// 没有 deckKey 兜底时也优先取未结束轮次；竞技场对局进行中绝不回退到往轮。
    /// 这是本地历史推断的胜负，不是官方 run ID。
    var currentArenaRun: ArenaRun? {
        let runs = ArenaRunBuilder.build(from: history)
        if let key = currentDeckKey, !key.isEmpty {
            return runs.first(where: { $0.deckKey == key })
        }
        if let open = runs.first(where: { !$0.isClosed }) {
            return open
        }
        return snapshot?.mode == .arena ? nil : runs.first
    }

    /// 记牌器/控制台在竞技场模式显示的胜-负标识（例如 5-2）。
    var currentArenaRecordText: String? {
        if let run = currentArenaRun { return run.recordText }
        return snapshot?.mode == .arena ? "0-0" : nil
    }

    /// 给翅膀胜场徽记拆开的数字（与 `currentArenaRecordText` 同源）。
    var currentArenaWins: Int { currentArenaRun?.wins ?? 0 }
    var currentArenaLosses: Int { currentArenaRun?.losses ?? 0 }

    /// 竞技场战绩卡片 / 详情跳转使用。
    func deckDetailTarget(for run: ArenaRun) -> DeckDetailTarget {
        .arenaRun(run)
    }

    /// 旧版本没有保存竞技场牌表：从炉石历史会话的 `Decks.log`（Starting Arena Game With Deck）里
    /// 把历史记录里出现过的竞技场套牌补回来。只补一次，失败不影响运行。
    private func backfillArenaDecksFromLogsIfNeeded() {
        guard !history.isEmpty else { return }
        var wanted: [String: String] = [:]   // deckID -> 历史记录里的卡组名
        for record in history where record.playMode == .arena {
            guard let key = record.deckKey, key.hasPrefix("blizzard:") else { continue }
            let id = String(key.dropFirst("blizzard:".count)).trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, arenaDecks[id] == nil else { continue }
            if wanted[id] == nil { wanted[id] = record.deckName }
        }
        guard !wanted.isEmpty else { return }
        let root = logsDirectory ?? LogLocator.defaultLogsDirectory
        let fm = FileManager.default
        var didChange = false
        for dir in LogLocator.sessionDirectories(in: root).prefix(40) {
            let file = dir.appendingPathComponent("Decks.log")
            guard let values = try? file.resourceValues(forKeys: [.fileSizeKey]),
                  let size = values.fileSize, size > 0, size <= 2_000_000,
                  let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let parser = DecksLogParser()
            for line in lines.prefix(6000) {
                let update = parser.feed([line])
                guard update.startedKind == .arena, let deck = update.startedDeck,
                      wanted[deck.id] != nil, arenaDecks[deck.id] == nil else { continue }
                let asDeck = deck.asDeck()
                guard !asDeck.cards.isEmpty else { continue }
                saveArenaDeck(asDeck, deckKey: "blizzard:\(deck.id)", name: wanted[deck.id])
                didChange = true
            }
            if wanted.keys.allSatisfy({ arenaDecks[$0] != nil }) { break }
        }
        if didChange { saveArenaDecks() }
    }

    /// 段位卡片点卡组时打开详情：优先使用本机卡组（可看卡表），找不到时按历史记录打开战绩视图。
    func deckDetailTarget(for stat: DeckClassWinStat) -> DeckDetailTarget {
        if let key = stat.deckKey {
            if let deck = decks.first(where: { deckKey(for: $0) == key }) { return .imported(deck) }
            if let deck = collectionDecks.first(where: { deckKey(forCollectionDeck: $0) == key }) { return .collection(deck) }
            if key.hasPrefix("learned:"), let id = UUID(uuidString: String(key.dropFirst("learned:".count))),
               let learned = learnedDecks.first(where: { $0.id == id }) {
                let base = learned.asDeck()
                let historyDeck = Deck(id: base.id, name: base.name, heroClass: base.heroClass, cards: base.cards, format: base.format, createdAt: base.createdAt, historyKey: "learned:\(id.uuidString)")
                return .imported(historyDeck)
            }
        }
        return .history(name: stat.deckName, key: stat.deckKey, heroClass: stat.heroClass)
    }

    /// 历史记录里某副卡组（可能本机没有卡表）的战绩：按当前模式 + 段位筛选 + 我方职业过滤，返回总胜率与对阵各职业。
    func winStatsForHistoryDeck(name: String, key: String?, heroClass: HeroClass, ladderScope: RankedLadder? = nil) -> DeckWinStats {
        let modeFilter = ladderScope.map { HistoryModeFilter(playMode: $0.mode) } ?? historyModeFilter
        let filtered = history.filter { record in
            guard modeFilter.matches(record) else { return false }
            if let rank = historyRankFilter, record.rankBracket != rank { return false }
            return record.heroClass == heroClass
        }.map {
            DeckWinStats.Entry(deckName: $0.deckName, opponentClass: $0.opponentClass, result: $0.result, date: $0.date, deckKey: $0.deckKey)
        }
        if let key {
            let res = DeckVariantResolver.resolution(forKey: key, name: name, groups: deckVariantGroups)
            return DeckWinStats.summarize(entries: filtered, deckName: name, deckKeys: res.keys, legacyNames: res.legacyNames)
        }
        return DeckWinStats.summarize(entries: filtered.filter { $0.deckName == name }, deckName: name, deckKey: nil)
    }

    /// 当前模式下、各段位筛选各自有多少场对局（用于历史筛选项的计数）。
    func rankFilterCounts() -> [RankBracket: Int] {
        var out: [RankBracket: Int] = [:]
        for record in history where historyModeFilter.matches(record) {
            guard let bracket = record.rankBracket, record.result != .unknown else { continue }
            out[bracket, default: 0] += 1
        }
        return out
    }

    // MARK: - D3 Deck variants

    /// 可供合并的卡组条目（我的卡组 + 炉石收藏卡组 + 自动学习卡组，按身份去重）。
    func deckVariantCandidates() -> [DeckVariantCandidate] {
        var out: [DeckVariantCandidate] = []
        var seen = Set<String>()
        for deck in decks {
            let key = deckKey(for: deck)
            let source = (deck.historyKey?.hasPrefix("learned:") == true) ? "学习" : "导入"
            if seen.insert(key).inserted {
                out.append(DeckVariantCandidate(key: key, name: deck.name, source: source))
            }
        }
        for deck in collectionDecks {
            let key = deckKey(forCollectionDeck: deck)
            if seen.insert(key).inserted {
                out.append(DeckVariantCandidate(key: key, name: deck.name, source: "炉石"))
            }
        }
        for learned in learnedDecks {
            let key = "learned:\(learned.id.uuidString)"
            if seen.insert(key).inserted {
                out.append(DeckVariantCandidate(key: key, name: learned.name, source: "学习"))
            }
        }
        return out
    }

    /// 某个卡组身份所在的版本组。
    func deckVariantGroup(forKey key: String) -> DeckVariantGroup? {
        DeckVariantResolver.group(containing: key, in: deckVariantGroups)
    }

    /// 合并若干卡组身份为一个版本组（组名留空时取第一个成员名）。
    @discardableResult
    func mergeDeckVariants(key: String, name: String, otherKeys: [String], groupName: String) -> DeckVariantGroup? {
        var members: [DeckVariantMember] = [DeckVariantMember(key: key, name: name)]
        let byKey = Dictionary(deckVariantCandidates().map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for k in otherKeys where k != key {
            if let cand = byKey[k] {
                members.append(DeckVariantMember(key: k, name: cand.name))
            } else if let existing = DeckVariantResolver.group(containing: k, in: deckVariantGroups)?.members.first(where: { $0.key == k }) {
                members.append(existing)
            } else {
                members.append(DeckVariantMember(key: k, name: k))
            }
        }
        let result = DeckVariantGroups.merge(members: members, groupName: groupName, into: deckVariantGroups)
        deckVariantGroups = result.groups
        saveDeckVariantGroups()
        return result.group
    }

    /// 拆分整个版本组（成员恢复各自独立统计）。
    func splitDeckVariantGroup(_ id: UUID) {
        deckVariantGroups = DeckVariantGroups.split(groupID: id, from: deckVariantGroups)
        saveDeckVariantGroups()
    }

    /// 把单个版本从组里移除。
    func removeDeckVariant(key: String) {
        deckVariantGroups = DeckVariantGroups.remove(key: key, from: deckVariantGroups)
        saveDeckVariantGroups()
    }

    /// 重命名版本组。
    func renameDeckVariantGroup(_ id: UUID, to name: String) {
        deckVariantGroups = DeckVariantGroups.rename(groupID: id, to: name, in: deckVariantGroups)
        saveDeckVariantGroups()
    }

    private func saveDeckVariantGroups() {
        guard !isPreview else { return }
        if let data = try? { () -> Data in
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            return try encoder.encode(DeckVariantGroupStore.Envelope(groups: deckVariantGroups))
        }() {
            try? data.write(to: AppPaths.deckVariantGroupsURL, options: .atomic)
        }
    }

    /// 预览/截图用：直接设置版本组（不写盘）。
    func setPreviewDeckVariantGroups(_ groups: [DeckVariantGroup]) {
        deckVariantGroups = groups
    }

    /// 预览/截图用：直接设置竞技场套牌快照（不写盘）。
    func setPreviewArenaDecks(_ records: [String: ArenaDeckRecord]) {
        arenaDecks = records
    }

    /// 预览/截图用：直接设置悬浮窗显示的当前记录段位。
    func setPreviewGameRankBracket(_ bracket: RankBracket?) {
        currentGameRankBracket = bracket
        if let bracket {
            currentRankBracket = bracket
        }
    }

    /// 预览/截图用：直接设置精密段位（不写盘）。
    func setPreviewGameRankPosition(_ position: RankPosition?) {
        currentGameRankPosition = position
        currentGameRankBracket = position?.bracket
        if let position {
            currentRankPosition = position
            currentRankBracket = position.bracket
        }
    }

    // MARK: - Deck management

    private func loadDecksAndHistory() {
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: AppPaths.decksURL),
           let saved = try? decoder.decode([Deck].self, from: data) {
            decks = saved
        }
        if let data = try? Data(contentsOf: AppPaths.historyURL),
           let loaded = try? MatchHistoryCodec.decode(from: data) {
            history = loaded.matches
            if loaded.wasLegacy {
                backupHistoryFileIfNeeded()
                deduplicateHistory()
                saveHistory()
            } else {
                deduplicateHistory()
            }
        }
        if let data = try? Data(contentsOf: AppPaths.learnedDecksURL),
           let saved = try? decoder.decode([LearnedDeck].self, from: data) {
            learnedDecks = saved
        }
        if let data = try? Data(contentsOf: AppPaths.collectionDecksURL),
           let saved = try? decoder.decode([CollectionDeck].self, from: data) {
            collectionDecks = saved
        }
        loadOpponentPlans()
        deckVariantGroups = DeckVariantGroupStore.load(from: AppPaths.deckVariantGroupsURL)
        arenaDecks = ArenaDeckStore.load(from: AppPaths.arenaDecksURL)
        if let data = try? Data(contentsOf: AppPaths.battlegroundsHistoryURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            battlegroundsHistory = (try? decoder.decode([BGBattleHistoryEntry].self, from: data)) ?? []
        }
        backfillArenaDecksFromLogsIfNeeded()
        let confirmedIDs = Set(arenaDecks.compactMap { id, record in
            record.deckID == id && record.cards.reduce(0, { $0 + $1.count }) == 30 ? id : nil
        })
        decksParser.restoreCollection(collectionDecks, arenaIDs: confirmedIDs)
        publishCollection()
        loadChoiceArchives()
        replays = ReplayStore.loadAll()
        cardDBInfo = CardDB.shared.info()
        if let raw = UserDefaults.standard.string(forKey: "activeDeckID"), let id = UUID(uuidString: raw),
           decks.contains(where: { $0.id == id }) {
            activeDeckID = id
        } else {
            activeDeckID = decks.first?.id
        }
        // 提前下载已导入卡组的配图，开打时行内卡图已经是缓存命中
        CardArtStore.shared.prefetch(decks.flatMap { $0.cards.map(\.cardID) })
        CardArtStore.shared.prefetch(collectionDecks.flatMap { $0.cards.map(\.cardID) })
    }

    private func publishCollection() {
        guard collectionDecks != decksParser.collectionDecks else { return }
        collectionDecks = decksParser.collectionDecks
        saveCollectionDecks()
        CardArtStore.shared.prefetch(collectionDecks.flatMap { $0.cards.map(\.cardID) })
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    private func saveCollectionDecks() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(collectionDecks) {
            try? data.write(to: AppPaths.collectionDecksURL, options: .atomic)
        }
    }

    /// 卡牌库更新后，用最新的卡牌数据重新解码所有收藏卡组（新系列的卡也能正确显示）。
    private func reloadCollectionDecksFromCodes() {
        guard !collectionDecks.isEmpty else { return }
        var changed = false
        for i in collectionDecks.indices {
            let old = collectionDecks[i]
            guard let outcome = try? DecklistImporter.importDeckstring(old.code, fallbackName: old.name) else { continue }
            let decoded = outcome.deck
            let heroRaw = decoded.heroClass?.rawValue
            if decoded.cards != old.cards || heroRaw != old.heroClassRaw || decoded.format != old.format {
                collectionDecks[i].cards = decoded.cards
                collectionDecks[i].heroClassRaw = heroRaw
                collectionDecks[i].format = decoded.format
                changed = true
            }
        }
        if changed {
            saveCollectionDecks()
            if let sel = selectedCollectionDeck, let updated = collectionDecks.first(where: { $0.id == sel.id }) {
                selectedCollectionDeck = updated
                if let preview = previewDeck, preview.id == updated.bridgeID {
                    previewDeck = updated.asDeck()
                }
            }
        }
    }

    private func saveDecks() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(decks) {
            try? data.write(to: AppPaths.decksURL, options: .atomic)
        }
    }

    private func saveHistory() {
        if let data = try? MatchHistoryCodec.encode(history) {
            try? data.write(to: AppPaths.historyURL, options: .atomic)
        }
    }

    /// 旧裸数组第一次升级到 schemaVersion 2 前保留一份原始历史备份。
    private func backupHistoryFileIfNeeded() {
        let fm = FileManager.default
        let backup = AppPaths.historyURL.appendingPathExtension("bak")
        guard fm.fileExists(atPath: AppPaths.historyURL.path),
              !fm.fileExists(atPath: backup.path) else { return }
        try? fm.copyItem(at: AppPaths.historyURL, to: backup)
    }

    @discardableResult
    func importDeck(text: String, name: String) -> ImportFeedback {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let outcome = try DecklistImporter.importDeck(from: text, fallbackName: trimmedName.isEmpty ? nil : trimmedName)
            var deck = outcome.deck
            if let idx = decks.firstIndex(where: { $0.name == deck.name && $0.cardCounts == deck.cardCounts }) {
                let existing = decks[idx]
                deck = Deck(
                    id: existing.id,
                    name: deck.name,
                    heroClass: deck.heroClass,
                    cards: deck.cards,
                    format: deck.format,
                    createdAt: existing.createdAt,
                    externalID: existing.externalID,
                    code: deck.code ?? existing.code,
                    historyKey: existing.historyKey
                )
                decks[idx] = deck
            } else {
                decks.append(deck)
            }
            activeDeckID = deck.id
            saveDecks()
            CardArtStore.shared.prefetch(deck.cards.map(\.cardID))
            if rawSnapshot != nil { applyDisplaySnapshot() }
            var message = "已导入「\(deck.name)」· \(deck.totalCards) 张"
            if let fmt = deck.format, !fmt.isEmpty { message += " · \(fmt)" }
            if !outcome.unknown.isEmpty {
                let sample = outcome.unknown.prefix(3).joined(separator: "、")
                let more = outcome.unknown.count > 3 ? " 等" : ""
                message += "；有 \(outcome.unknown.count) 项未能识别：\(sample)\(more)"
            }
            return ImportFeedback(ok: true, isWarning: !outcome.unknown.isEmpty, message: message)
        } catch {
            let desc = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return ImportFeedback(ok: false, isWarning: false, message: desc)
        }
    }

    func setActiveDeck(_ id: UUID) {
        guard decks.contains(where: { $0.id == id }) else { return }
        activeDeckID = id
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    /// Firestone 式组牌器的保存入口：只有 30 张且命名有效才落盘，沿用现有 decks.json。
    /// 已有编辑目标时更新同一副牌，不产生重复卡组。
    @discardableResult
    func saveBuiltDeck(
        name: String, heroClass: HeroClass, cards: [DeckCardEntry],
        format: String, existingID: UUID? = nil
    ) -> (feedback: ImportFeedback, deckID: UUID?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return (ImportFeedback(ok: false, isWarning: false, message: "请填写卡组名称"), nil)
        }
        let cleaned = cards.filter { $0.count > 0 }
        let total = cleaned.reduce(0) { $0 + $1.count }
        guard total == 30 else {
            return (ImportFeedback(ok: false, isWarning: false, message: "组牌器需要刚好 30 张牌，现在是 \(total) 张"), nil)
        }
        let sorted = cleaned.sorted {
            let ac = CardDB.shared.cost(for: $0.cardID)
            let bc = CardDB.shared.cost(for: $1.cardID)
            if ac != bc { return ac < bc }
            return CardDB.shared.displayName(for: $0.cardID).localizedStandardCompare(
                CardDB.shared.displayName(for: $1.cardID)) == .orderedAscending
        }
        var deck = Deck(name: trimmed, heroClass: heroClass, cards: sorted, format: format)
        if let existingID, let index = decks.firstIndex(where: { $0.id == existingID }) {
            let previous = decks[index]
            deck = Deck(
                id: previous.id, name: trimmed, heroClass: heroClass, cards: sorted,
                format: format, createdAt: previous.createdAt,
                externalID: previous.externalID, code: nil, historyKey: previous.historyKey
            )
            decks[index] = deck
        } else {
            decks.append(deck)
        }
        activeDeckID = deck.id
        saveDecks()
        CardArtStore.shared.prefetch(sorted.map(\.cardID))
        if rawSnapshot != nil { applyDisplaySnapshot() }
        return (ImportFeedback(ok: true, isWarning: false, message: "已保存「\(deck.name)」· 30 张 · \(format)"), deck.id)
    }

    func deleteDeck(_ id: UUID) {
        decks.removeAll { $0.id == id }
        if activeDeckID == id {
            activeDeckID = decks.first?.id
        }
        saveDecks()
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    func activeDeck() -> Deck? {
        decks.first(where: { $0.id == activeDeckID })
    }

    // MARK: - A13 对手牌表（手动导入）

    /// 当前生效的对手牌表；nil = 未导入。
    var activeOpponentPlan: OpponentDeckPlan? {
        guard let id = activeOpponentPlanID else { return nil }
        return opponentPlans.first { $0.id == id }
    }

    /// 当前对局里牌表实际生效的进度（对手职业不匹配时为 nil）。
    var activeOpponentPlanProgress: OpponentPlanProgress? {
        snapshot?.opponentPlanProgress
    }

    private func loadOpponentPlans() {
        guard let data = try? Data(contentsOf: AppPaths.opponentPlansURL),
              let file = OpponentDeckPlanStore.decode(data) else { return }
        opponentPlans = file.plans
        if let id = file.activePlanID, file.plans.contains(where: { $0.id == id }) {
            activeOpponentPlanID = id
        } else {
            activeOpponentPlanID = nil
        }
    }

    private func saveOpponentPlans() {
        guard !isPreview else { return }
        if let data = try? OpponentDeckPlanStore.encode(activePlanID: activeOpponentPlanID, plans: opponentPlans) {
            try? data.write(to: AppPaths.opponentPlansURL, options: .atomic)
        }
    }

    /// 导入对手牌表（卡组代码或卡组文本）。只保存到本机，不上传、不进历史战绩。
    @discardableResult
    func importOpponentPlan(text: String, name: String = "") -> ImportFeedback {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let outcome = try DecklistImporter.importDeck(from: text, fallbackName: trimmedName.isEmpty ? nil : trimmedName)
            let plan = OpponentDeckPlan.make(from: outcome, name: trimmedName.isEmpty ? nil : trimmedName)
            let existingID = opponentPlans.first(where: { $0.name == plan.name && $0.cards == plan.cards })?.id
            opponentPlans = OpponentDeckPlanStore.upserting(plan, into: opponentPlans)
            activeOpponentPlanID = existingID ?? plan.id
            saveOpponentPlans()
            CardArtStore.shared.prefetch(Array(plan.cards.keys))
            if rawSnapshot != nil { applyDisplaySnapshot() }
            var message = "已导入对手牌表「\(plan.name)」· \(plan.totalCards) 张"
            if let hc = plan.heroClass { message += " · 仅在对手为\(hc.displayName)时生效" }
            if !outcome.unknown.isEmpty {
                let sample = outcome.unknown.prefix(3).joined(separator: "、")
                let more = outcome.unknown.count > 3 ? " 等" : ""
                message += "；有 \(outcome.unknown.count) 项未能识别：\(sample)\(more)"
            }
            return ImportFeedback(ok: true, isWarning: !outcome.unknown.isEmpty, message: message)
        } catch {
            let desc = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return ImportFeedback(ok: false, isWarning: false, message: desc)
        }
    }

    /// 切换当前生效的对手牌表。
    func useOpponentPlan(_ id: UUID) {
        guard opponentPlans.contains(where: { $0.id == id }) else { return }
        activeOpponentPlanID = id
        saveOpponentPlans()
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    /// 停止套用对手牌表（保留已保存的牌表，可再次使用）。
    func clearActiveOpponentPlan() {
        guard activeOpponentPlanID != nil else { return }
        activeOpponentPlanID = nil
        saveOpponentPlans()
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    /// 从最近对手牌表列表里删除一份（若正在使用，同时停止套用）。
    func deleteOpponentPlan(_ id: UUID) {
        opponentPlans.removeAll { $0.id == id }
        if activeOpponentPlanID == id { activeOpponentPlanID = nil }
        saveOpponentPlans()
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    // MARK: - History

    /// 每局开始时锁定记录段位：只有天梯对局记段位，其它模式记为未记段位。
    private func captureGameRankIfNeeded(for snap: GameSnapshot) {
        guard !isDemoRunning else { return }
        let ranked = RankBracket.isRankedLadder(gameTypeRaw: snap.gameTypeRaw, mode: snap.mode)
        let ladder = ranked ? RankedLadder(mode: snap.mode) : nil
        let oldToken = rankCoordinator.token
        let changed = rankCoordinator.sync(token: snap.gameCreatedToken, ladder: ladder, ended: snap.phase == .ended)
        guard changed || oldToken != rankCoordinator.token else { return }
        pageRevision += 1
        guard !rankCoordinator.ended else { return }
        if let ladder, activeRankLadder != ladder { activateRankLadder(ladder) }
        let reading = rankCoordinator.game
        currentGameRankPosition = reading?.position
        currentGameRankStars = reading?.stars
        currentGameRankBracket = reading?.position.bracket ?? ladder.map { rankBook.brackets[$0.rawValue] ?? .belowDiamond5 }
        if let ladder {
            rankDetectionStatus = reading.map { ladder.title + " · 本局段位已由" + $0.source.rawValue + "确认" } ?? "正在识别本局段位…"
        }
    }

    /// 结算时写入历史的段位：优先用开局锁定的段位；读不到开局 token 时按天梯判断兜底。
    private func rankBracketForRecord(_ snap: GameSnapshot) -> RankBracket? {
        guard RankBracket.isRankedLadder(gameTypeRaw: snap.gameTypeRaw, mode: snap.mode) else { return nil }
        let token = snap.gameCreatedToken
        if !token.isEmpty, gameRankBracketToken == token {
            if let pos = currentGameRankPosition { return pos.bracket }
            if let locked = currentGameRankBracket { return locked }
        }
        if let ladder = RankedLadder(mode: snap.mode) {
            return rankPositionForRecord(snap)?.bracket ?? rankBook.brackets[ladder.rawValue] ?? .belowDiamond5
        }
        return rankPositionForRecord(snap)?.bracket ?? currentRankBracket
    }

    /// 结算时写入历史的精确段位（旧逻辑 / 未精确设置时为 nil）。
    private func rankPositionForRecord(_ snap: GameSnapshot) -> RankPosition? {
        guard RankBracket.isRankedLadder(gameTypeRaw: snap.gameTypeRaw, mode: snap.mode) else { return nil }
        let token = snap.gameCreatedToken
        if !token.isEmpty, gameRankBracketToken == token { return currentGameRankPosition }
        if let ladder = RankedLadder(mode: snap.mode) {
            return rankBook.positions[ladder.rawValue]
        }
        return currentRankPosition
    }

    private func recordMatch(_ snap: GameSnapshot) {
        let localIsFirst: Bool? = snap.local.isFirst ? true : (snap.opponent.isFirst ? false : nil)
        let endedAt = snap.gameEndedAt ?? (snap.phase == .ended ? snap.lastEventAt : nil)
        var record = MatchRecord(
            date: endedAt ?? snap.gameStartedAt ?? Date(),
            deckName: deckTitle,
            heroClassRaw: snap.local.heroClass.rawValue,
            opponentClassRaw: snap.opponent.heroClass.rawValue,
            resultRaw: snap.result.rawValue,
            turns: snap.turn,
            modeRaw: snap.mode == .unknown ? nil : snap.mode.rawValue,
            deckKey: currentDeckKey,
            opponentName: snap.opponent.realName,
            opponentAccountID: snap.opponent.accountID,
            startedAt: snap.gameStartedAt,
            endedAt: endedAt,
            localIsFirst: localIsFirst,
            gameBuild: snap.buildNumberRaw,
            gameTypeRaw: snap.gameTypeRaw,
            formatRaw: snap.formatTypeRaw,
            rankBracketRaw: rankBracketForRecord(snap)?.rawValue,
            rankPositionRaw: rankPositionForRecord(snap)?.encoded
        )
        if snap.mode == .arena, let key = currentDeckKey, key.hasPrefix("blizzard:") {
            // 兜底：即使开局时 Decks.log 没来得及保存，结算时也把本局使用的竞技场套牌存下来。
            if let deck = lastGameDeck ?? arenaDraftDeck ?? lastArenaDeck {
                saveArenaDeck(deck, deckKey: key, name: deckTitle)
            }
        }
        let fingerprint = record.legacyDedupeKey
        let token = snap.gameCreatedToken
        let gameID = token.isEmpty ? record.timedLegacyKey : "\(token)|\(fingerprint)"
        saveChoiceArchive(snapshot: snap, gameID: gameID)
        saveReplay(snapshot: snap, gameID: gameID)
        if history.contains(where: { $0.gameID == gameID }) { return }
        // 旧版本没有 gameID 的历史记录：如果它就是这一局（日志回放），直接把 gameID 补上，
        // 不再新增一条；之后所有重启/回放都能按同一个 gameID 去重。
        if let legacyIndex = history.firstIndex(where: {
            ($0.gameID == nil || $0.gameID == fingerprint) && $0.timedLegacyKey == record.timedLegacyKey
        }) {
            history[legacyIndex].gameID = gameID
            saveHistory()
            return
        }
        record.gameID = gameID
        history.insert(record, at: 0)
        if history.count > 80 { history = Array(history.prefix(80)) }
        saveHistory()
    }

    /// F3/A10：本地保存 choices/<gameID>.json；只写本地玩家记录，不上传。
    private func saveChoiceArchive(snapshot: GameSnapshot, gameID: String) {
        let records = snapshot.choiceRecords.filter { $0.playerIsLocal == true }
        guard !records.isEmpty,
              let data = try? ChoiceArchiveCodec.encode(gameID: gameID, records: records) else { return }
        let url = AppPaths.choicesDirectory.appendingPathComponent(ChoiceArchiveCodec.fileName(for: gameID))
        try? data.write(to: url, options: .atomic)
        loadChoiceArchives()
    }

    private func loadChoiceArchives() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: AppPaths.choicesDirectory, includingPropertiesForKeys: nil)) ?? []
        choiceArchives = urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url -> ChoiceArchive? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? ChoiceArchiveCodec.decode(from: data)
            }
            .sorted { $0.savedAt > $1.savedAt }
    }

    /// C21：把当前回放录制器中的逐回合快照写到本地 replays/。
    private func saveReplay(snapshot: GameSnapshot, gameID: String) {
        guard !isDemoRunning,
              let document = replayRecorder.document(
                  gameID: gameID, snapshot: snapshot, deckName: deckTitle
              ) else { return }
        do {
            try ReplayStore.save(document)
            replays = ReplayStore.loadAll()
        } catch {
            // 回放是附加能力；磁盘错误不应影响战局记录。
        }
    }

    func deleteReplay(_ id: String) {
        ReplayStore.delete(id: id)
        replays = ReplayStore.loadAll()
    }

    /// 清理旧历史里同一局被日志回放多次写下的重复记录；保留最早一条。
    private func deduplicateHistory() {
        let original = history
        let cleaned = MatchRecord.uniqueGames(original)
        if cleaned != original {
            history = cleaned
            saveHistory()
        }
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
        ReplayStore.deleteAll()
        replays.removeAll()
    }

    // MARK: - Learned decks（未导入卡组的自动学习）

    private func saveLearnedDecks() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(learnedDecks) {
            try? data.write(to: AppPaths.learnedDecksURL, options: .atomic)
        }
    }

    /// 把「自动学习」卡组保存为正式卡组（进入卡组列表，可手动使用/重命名/删除）
    func promoteLearnedDeck(_ id: UUID) {
        guard let idx = learnedDecks.firstIndex(where: { $0.id == id }) else { return }
        let learned = learnedDecks[idx]
        let cards = learned.asDeck().cards
        guard !cards.isEmpty else { return }
        let cls = learned.heroClass
        let baseName = cls == .neutral ? "学习卡组" : "\(cls.displayName)卡组（学习）"
        var name = baseName
        var n = 2
        while decks.contains(where: { $0.name == name }) {
            name = "\(baseName)\(n)"
            n += 1
        }
        var deck = Deck(
            name: name,
            heroClass: cls == .neutral ? nil : cls,
            cards: cards,
            format: nil,
            createdAt: Date(),
            historyKey: "learned:\(learned.id.uuidString)"
        )
        deck.code = DecklistExporter.deckstring(for: deck)
        decks.append(deck)
        activeDeckID = deck.id
        saveDecks()
        learnedDecks.remove(at: idx)
        saveLearnedDecks()
        CardArtStore.shared.prefetch(cards.map(\.cardID))
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    func deleteLearnedDeck(_ id: UUID) {
        learnedDecks.removeAll { $0.id == id }
        saveLearnedDecks()
        if usingLearnedDeckID == id { usingLearnedDeckID = nil }
        if rawSnapshot != nil { applyDisplaySnapshot() }
    }

    // MARK: - Card database update（版本更新后同步新卡 / 平衡改动 / 衍生关系）

    func refreshCardDBInfo() {
        let info = CardDB.shared.info()
        cardDBInfo = info
    }

    /// 从 HearthstoneJSON 拉取最新中文卡牌库（覆盖文件写入 App Support），校验后热替换内存数据库并重建衍生关系。
    func updateCardDatabase() {
        guard !cardDBUpdating else { return }
        cardDBUpdating = true
        cardDBMessage = "正在下载最新卡牌库（约 10MB）…"
        let request: URLRequest = {
            var r = URLRequest(url: URL(string: "https://api.hearthstonejson.com/v1/latest/zhCN/cards.json")!)
            r.timeoutInterval = 90
            r.cachePolicy = .reloadIgnoringLocalCacheData
            return r
        }()
        Task { [weak self] in
            guard let self else { return }
            do {
                var config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 90
                config.timeoutIntervalForResource = 150
                let session = URLSession(configuration: config)
                let (data, response) = try await session.data(for: request)
                defer { session.finishTasksAndInvalidate() }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    throw CardDBUpdateError(message: "服务器返回 \(((response as? HTTPURLResponse)?.statusCode) ?? -1)")
                }
                let cards = try JSONDecoder().decode([CardInfo].self, from: data)
                guard cards.count > 20_000, cards.contains(where: { $0.id == "CS2_029" || $0.id == "CORE_CS2_029" }) else {
                    throw CardDBUpdateError(message: "下载的数据不完整（只有 \(cards.count) 张卡）")
                }
                try FileManager.default.createDirectory(at: CardDB.overrideDirectory, withIntermediateDirectories: true)
                try data.write(to: CardDB.overrideCardsURL, options: .atomic)
                let info = CardDB.shared.reloadFromDisk()
                self.cardDBInfo = info
                self.cardDBRevision &+= 1
                self.cardDBUpdating = false
                let time = info.updatedAt.map { Self.timeFormatter.string(from: $0) } ?? "刚刚"
                self.cardDBMessage = "已更新：\(info.cardCount) 张卡牌 · 衍生关系 \(info.relationCount) 条 · \(time)"
                self.reloadCollectionDecksFromCodes()
                // 卡牌数据变了：按新数据重算当前对局的补全与悬浮窗
                if self.rawSnapshot != nil { self.applyDisplaySnapshot() }
                CardTooltipController.shared.refreshIfVisible()
            } catch {
                self.cardDBUpdating = false
                let desc = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.cardDBMessage = "更新失败：\(desc)（继续使用当前卡牌库）"
            }
        }
    }

    /// 从仓库 main 的 archetypes_zhCN.json 下载对手原型表；用户覆盖文件仍然优先。
    func updateArchetypes() {
        guard !archetypeUpdating else { return }
        archetypeUpdating = true
        archetypeMessage = "正在下载对手原型数据…"
        var request = URLRequest(url: OpponentArchetypeStore.remoteURL)
        request.timeoutInterval = 60
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession(configuration: .ephemeral).dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.archetypeUpdating = false
                if let error {
                    self.archetypeMessage = "更新失败：\(error.localizedDescription)（继续使用当前原型表）"
                    return
                }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let data, !data.isEmpty else {
                    self.archetypeMessage = "更新失败：网络响应异常（继续使用当前原型表）"
                    return
                }
                do {
                    let count = try OpponentArchetypeStore.installDownloaded(data: data)
                    let userOverride = FileManager.default.fileExists(atPath: OpponentArchetypeStore.overrideURL.path)
                    self.archetypeMessage = userOverride
                        ? "已下载 \(count) 套原型；当前仍优先使用用户覆盖文件"
                        : "已更新 \(count) 套对手原型"
                    if self.battlegroundsToken == nil, let raw = self.parser.snapshot() {
                        self.rawSnapshot = raw
                        self.applyDisplaySnapshot()
                    }
                    self.cardDBRevision &+= 1
                    CardTooltipController.shared.refreshIfVisible()
                } catch {
                    self.archetypeMessage = "更新失败：\(error.localizedDescription)（继续使用当前原型表）"
                }
            }
        }.resume()
    }

    /// 从仓库 main 的 key_cards_zhCN.json 下载关键牌回顾表；用户覆盖文件仍然优先。
    func updateKeyCards() {
        guard !keyCardsUpdating else { return }
        keyCardsUpdating = true
        keyCardsMessage = "正在下载关键牌数据…"
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.keyCardsUpdating = false }
            do {
                var request = URLRequest(url: KeyCardCatalog.remoteURL)
                request.timeoutInterval = 60
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let session = URLSession(configuration: .ephemeral)
                defer { session.finishTasksAndInvalidate() }
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode), !data.isEmpty else {
                    self.keyCardsMessage = "更新失败：网络响应异常（继续使用当前关键牌表）"
                    return
                }
                let count = try KeyCardCatalog.installDownloaded(data: data)
                let userOverride = FileManager.default.fileExists(atPath: KeyCardCatalog.overrideURL.path)
                self.keyCardsMessage = userOverride
                    ? "已下载 \(count) 条关键牌；当前仍优先使用用户覆盖文件"
                    : "已更新 \(count) 条关键牌"
                self.cardDBRevision &+= 1
                CardTooltipController.shared.refreshIfVisible()
            } catch {
                let desc = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.keyCardsMessage = "更新失败：\(desc)（继续使用当前关键牌表）"
            }
        }
    }

    /// 手动更新标准 / 狂野 / 竞技场三套环境数据。
    func updateFormatPools() {
        refreshFormatPools(manual: true)
    }

    /// 启动时及每 6 小时自动检查；三份文件独立校验、独立安装，数据未变化时不重建 CardDB。
    private func refreshFormatPools(manual: Bool) {
        guard !formatPoolsUpdating else { return }
        formatPoolsUpdating = true
        if manual { formatPoolsMessage = "正在更新标准 / 狂野 / 竞技场环境…" }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let previousPools = CardDB.shared.info().formatPools
            let session = URLSession(configuration: .ephemeral)
            var success = 0
            var failures: [String] = []
            for format in CardFormat.allCases {
                do {
                    var request = URLRequest(url: FormatPoolStore.remoteURL(for: format))
                    request.timeoutInterval = 30
                    request.cachePolicy = .reloadIgnoringLocalCacheData
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        throw NSError(domain: "FormatPoolUpdate", code: 1, userInfo: [NSLocalizedDescriptionKey: "服务器返回异常"])
                    }
                    _ = try FormatPoolStore.installDownloaded(data: data, for: format)
                    success += 1
                } catch {
                    failures.append("\(format.displayName)：\(error.localizedDescription)")
                }
            }
            session.finishTasksAndInvalidate()

            var changed = false
            if success > 0 {
                let newPools = FormatPoolStore.loadPools()
                changed = newPools != previousPools
                if changed {
                    let info = CardDB.shared.reloadFromDisk()
                    self.cardDBInfo = info
                    self.cardDBRevision &+= 1
                    if self.rawSnapshot != nil { self.applyDisplaySnapshot() }
                    CardTooltipController.shared.refreshIfVisible()
                }
            }
            self.formatPoolsUpdating = false
            if manual {
                if failures.isEmpty {
                    self.formatPoolsMessage = changed ? "已更新标准 / 狂野 / 竞技场三套环境" : "环境数据已是最新"
                } else if success > 0 {
                    self.formatPoolsMessage = "已更新 \(success)/3 套；失败：\(failures.joined(separator: "；"))"
                } else {
                    self.formatPoolsMessage = "更新失败：\(failures.joined(separator: "；"))（保留当前环境数据）"
                }
            } else if changed {
                self.formatPoolsMessage = failures.isEmpty ? "已自动更新标准 / 狂野 / 竞技场环境" : "已自动更新 \(success)/3 套；失败：\(failures.joined(separator: "；"))"
            } else if failures.isEmpty {
                self.formatPoolsMessage = "环境数据已是最新（自动检查）"
            } else if success > 0 {
                self.formatPoolsMessage = "已自动检查；部分失败：\(failures.joined(separator: "；"))"
            } else {
                self.formatPoolsMessage = "自动检查失败：\(failures.joined(separator: "；"))（保留当前环境数据）"
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    // MARK: - Demo

    func toggleDemo() {
        if isDemoRunning { stopDemo() } else { startDemo() }
    }

    func startDemo() {
        guard !isDemoRunning else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: AppPaths.demoDir, withIntermediateDirectories: true)
        try? fm.removeItem(at: AppPaths.demoLogURL)
        fm.createFile(atPath: AppPaths.demoLogURL.path, contents: Data())

        let script = DemoScript.standard()
        // 演示时标题栏只显示短的卡组名（「报告骑」），完整名「报告骑 · 演示卡组」对 236pt 窄面板太长
        demoDeckName = script.deckName.components(separatedBy: " · ").first ?? script.deckName
        leaveBattlegrounds()
        isDemoRunning = true
        parser.reset()
        clearHoveredGameCard()
        clearTrackerRowHover()
        clearRecentlyDrawnHandIDs()
        cancelRecapTimer()
        postgameTransitionHandled = false
        gameObservedActive = false
        didRecordGame = false
        manuallyExcludedSecretCardIDs.removeAll()
        recapHidden = false
        snapshot = nil
        clearDeckDetection()
        cancelPreviewTimer()
        showingDeckPreview = false
        previewDeck = nil
        previewDeckKind = nil
        usingCollectionDeck = false
        lastGameDeck = nil
        lastStartedKind = nil
        currentDeckKey = nil
        manualOverlayVisible = false
        deckTitle = demoDeckName ?? script.deckName
        logsDirectory = logsDirectory // no-op
        monitor.setSource(.file(AppPaths.demoLogURL, isDemo: true))
        let runner = DemoRunner(fileURL: AppPaths.demoLogURL, script: script)
        demoRunner = runner
        runner.start()
        recomputeOverlayVisibility()
    }

    func stopDemo() {
        guard isDemoRunning else { return }
        demoRunner?.stop()
        demoRunner = nil
        demoDeckName = nil
        isDemoRunning = false
        logStatus = .waitingForLog
        resetSession(showLastDeckPreview: false)
        monitor.setSource(currentSource())
        refreshLogConfig()
    }

    func stopDemoForTermination() {
        demoRunner?.stop()
        demoRunner = nil
    }

    // MARK: - Preview support (SnapshotRenderer / tests)

    /// 预览用：直接设置对手牌表列表与当前生效项（不写盘）。
    func setPreviewOpponentPlans(_ plans: [OpponentDeckPlan], activeID: UUID?) {
        opponentPlans = plans
        activeOpponentPlanID = activeID
    }

    /// 预览/快照用：为 My Decks tile 网格提供真实结构的收藏套牌；不写盘。
    func setPreviewCollectionDecks(_ decks: [CollectionDeck]) {
        collectionDecks = decks
    }

    func setPreviewState(snapshot: GameSnapshot?, deckTitle: String, decks: [Deck], history: [MatchRecord], logStatus: LogStatus, logConfigEnabled: Bool, isDemo: Bool, overlayEnabled: Bool = true, opponentPlan: OpponentDeckPlan? = nil) {
        clearHoveredGameCard()
        clearTrackerRowHover()
        clearRecentlyDrawnHandIDs()
        self.rawSnapshot = snapshot
        let planned: GameSnapshot? = snapshot.map { OpponentDeckPlanResolver.applying(plan: opponentPlan, to: $0) }
        self.snapshot = planned
        self.opponentPlans = opponentPlan.map { [$0] } ?? []
        self.activeOpponentPlanID = opponentPlan?.id
        self.deckTitle = deckTitle
        self.decks = decks
        self.history = history
        self.logStatus = logStatus
        self.logConfigEnabled = logConfigEnabled
        self.clientLogLimitEnabled = logConfigEnabled
        self.globalEffectsPanelMinimized = false
        self.isDemoRunning = isDemo
        self.recapHidden = false
        self.overlayDismissedThisGame = false
        self.overlayEnabled = overlayEnabled
        self.overlayShouldShow = snapshot != nil || isDemo
        self.usingLearnedDeckID = nil
        self.collectionDecks = []
        self.selectedCollectionDeck = nil
        self.previewDeck = nil
        self.previewDeckKind = nil
        self.manuallyExcludedSecretCardIDs.removeAll()
        self.showingDeckPreview = false
        self.usingCollectionDeck = false
        self.lastGameDeck = nil
        self.lastStartedKind = nil
        self.currentDeckKey = nil
        self.manualOverlayVisible = false
    }
}
