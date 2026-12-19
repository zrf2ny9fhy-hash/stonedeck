import SwiftUI
import AppKit
import EmberstoneCore

// MARK: - Dashboard root

struct DashboardView: View {
    @ObservedObject var model: AppModel
    @State private var importText: String = ""
    @State private var importName: String = ""
    @State private var feedback: ImportFeedback?
    @State private var handledToolRequestID: Int = 0
    @State private var activeSection: DashboardSection = .constructed
    @State private var constructedTab: ConstructedTab = .myDecks
    @State private var arenaTab: ArenaTab = .runs
    @State private var visitedSections: Set<DashboardSection> = [.constructed]
    @State private var visitedConstructedTabs: Set<ConstructedTab> = [.myDecks]
    @State private var visitedArenaTabs: Set<ArenaTab> = [.runs]
    private let initialBattlegroundsTab: BattlegroundsTab

    init(
        model: AppModel,
        initialSection: DashboardSection = .constructed,
        initialConstructedTab: ConstructedTab = .myDecks,
        initialArenaTab: ArenaTab = .runs,
        initialBattlegroundsTab: BattlegroundsTab = .overview
    ) {
        _model = ObservedObject(wrappedValue: model)
        _activeSection = State(initialValue: initialSection)
        _constructedTab = State(initialValue: initialConstructedTab)
        _arenaTab = State(initialValue: initialArenaTab)
        _visitedSections = State(initialValue: [initialSection])
        _visitedConstructedTabs = State(initialValue: [initialConstructedTab])
        _visitedArenaTabs = State(initialValue: [initialArenaTab])
        self.initialBattlegroundsTab = initialBattlegroundsTab
    }

    var body: some View {
        ZStack {
            DashboardBackground()
            HStack(spacing: 0) {
                DashboardSideRail(
                    selectedID: activeSection.rawValue,
                    onSelect: { raw in
                        guard let section = DashboardSection(rawValue: raw) else { return }
                        activeSection = section
                        visitedSections.insert(section)
                    }
                )
                Rectangle()
                    .fill(Palette.cardStroke)
                    .frame(width: 1)
                VStack(spacing: 12) {
                    DashboardHeader(model: model)
                        .padding(.horizontal, 18)
                    Rectangle()
                        .fill(Palette.cardStroke)
                        .frame(height: 1)
                        .padding(.horizontal, 18)
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 12) {
                                sectionTabs
                                sectionContent
                            }
                            .id("dashboardTop")
                            .frame(maxWidth: 980)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.horizontal, 18)
                            .padding(.bottom, 14)
                        }
                        .onChange(of: activeSection) { _, _ in
                            proxy.scrollTo("dashboardTop", anchor: .top)
                        }
                        .onChange(of: constructedTab) { _, _ in
                            proxy.scrollTo("dashboardTop", anchor: .top)
                        }
                        .onChange(of: arenaTab) { _, _ in
                            proxy.scrollTo("dashboardTop", anchor: .top)
                        }
                        .onChange(of: model.dashboardToolRequest) { _, request in
                            consumeToolRequest(request, proxy: proxy)
                        }
                        .onAppear {
                            consumeToolRequest(model.dashboardToolRequest, proxy: proxy)
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
        .frame(minWidth: 860, minHeight: 620)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }

    /// 记牌器控制栏请求：切到「工具」页并把对应卡片滚到顶部（Firestone：bug → 设置里的问题反馈页；齿轮 → 设置窗口）。
    private func consumeToolRequest(_ request: DashboardToolRequest?, proxy: ScrollViewProxy) {
        guard let request, request.id != handledToolRequestID else { return }
        handledToolRequestID = request.id
        activeSection = .tools
        visitedSections.insert(.tools)
        let target = request.focus == .diagnostics ? "tools-diagnostics" : "tools-overlay"
        // 等工具页完成一次布局后再滚动；窗口刚显示时再多等一拍。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(target, anchor: .top)
            }
        }
    }

    @ViewBuilder
    private var sectionTabs: some View {
        switch activeSection {
        case .constructed:
            DashboardTabStrip(
                options: ConstructedTab.allCases.map {
                    DashboardTabOption(id: $0.rawValue, title: $0.title, symbol: $0.symbol)
                },
                selectedID: constructedTab.rawValue,
                onSelect: { raw in
                    if let tab = ConstructedTab(rawValue: raw) {
                        constructedTab = tab
                        visitedConstructedTabs.insert(tab)
                    }
                }
            )
        case .arena:
            DashboardTabStrip(
                options: ArenaTab.allCases.map {
                    DashboardTabOption(id: $0.rawValue, title: $0.title, symbol: $0.symbol)
                },
                selectedID: arenaTab.rawValue,
                onSelect: { raw in
                    if let tab = ArenaTab(rawValue: raw) {
                        arenaTab = tab
                        visitedArenaTabs.insert(tab)
                    }
                }
            )
        case .battlegrounds, .collection, .history, .replays, .achievements, .profile, .tools:
            EmptyView()
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        // Keep visited pages in the tree: switching back restores search text, deck draft,
        // filters and card selections (Firestone tabs behave this way). Inactive pages are
        // zero-height/clipped rather than removed, so SwiftUI preserves their @State.
        ZStack(alignment: .topLeading) {
            ForEach(DashboardSection.allCases.filter { visitedSections.contains($0) }) { section in
                let active = section == activeSection
                sectionPage(section)
                    .frame(height: active ? nil : 0, alignment: .topLeading)
                    .clipped()
                    .opacity(active ? 1 : 0)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .zIndex(active ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func sectionPage(_ section: DashboardSection) -> some View {
        switch section {
        case .constructed:
            constructedContent
        case .arena:
            arenaContent
        case .battlegrounds:
            BattlegroundsPage(model: model, initialTab: initialBattlegroundsTab)
        case .collection:
            CollectionPage()
        case .history:
            HistoryCard(model: model)
        case .replays:
            ReplaysPage(model: model)
        case .achievements:
            AchievementsPage()
        case .profile:
            ProfilePage(model: model)
        case .tools:
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 14) {
                    DiagnosticsCard().id("tools-diagnostics")
                    LogCard(model: model)
                    OpponentPlanCard(model: model)
                    CardDatabaseCard(model: model)
                }
                .frame(maxWidth: .infinity)
                OverlayControlCard(model: model)
                    .id("tools-overlay")
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private var constructedContent: some View {
        ZStack(alignment: .topLeading) {
            ForEach(ConstructedTab.allCases.filter { visitedConstructedTabs.contains($0) }) { tab in
                let active = tab == constructedTab
                constructedPage(tab)
                    .frame(height: active ? nil : 0, alignment: .topLeading)
                    .clipped()
                    .opacity(active ? 1 : 0)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .zIndex(active ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func constructedPage(_ tab: ConstructedTab) -> some View {
        switch tab {
        case .myDecks:
            VStack(spacing: 14) {
                MyDecksPage(model: model, openDeckDetail: { openDeckDetail(.collection($0)) })
                LearnedDecksCard(model: model)
            }
        case .metaDecks:
            MetaDecksPage(openDeckDetail: { openDeckDetail($0) })
        case .metaArchetypes:
            MetaArchetypesPage(openDeckDetail: { openDeckDetail($0) })
        case .stats:
            VStack(spacing: 14) {
                ConstructedStatsPage(model: model)
                HStack(alignment: .top, spacing: 14) {
                    RankBracketCard(model: model, openDeckDetail: { target in
                        openDeckDetail(target, statsLadder: model.activeRankLadder)
                    })
                    .frame(maxWidth: .infinity)
                    PlaystyleProfileCard(model: model)
                        .frame(maxWidth: .infinity)
                }
            }
        case .ranking:
            RankingHistoryCard(model: model)
                .frame(maxWidth: 760)
        case .deckbuilder:
            VStack(spacing: 14) {
                DeckBuilderPage(model: model)
                ImportCard(
                    model: model,
                    importText: $importText,
                    importName: $importName,
                    feedback: $feedback,
                    openDeckDetail: { openDeckDetail(.imported($0)) }
                )
            }
        }
    }

    @ViewBuilder
    private var arenaContent: some View {
        ZStack(alignment: .topLeading) {
            ForEach(ArenaTab.allCases.filter { visitedArenaTabs.contains($0) }) { tab in
                let active = tab == arenaTab
                arenaPage(tab)
                    .frame(height: active ? nil : 0, alignment: .topLeading)
                    .clipped()
                    .opacity(active ? 1 : 0)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .zIndex(active ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func arenaPage(_ tab: ArenaTab) -> some View {
        switch tab {
        case .archive:
            ArenaArchive(model: model) { openDeckDetail($0) }
        case .runs:
            ArenaRunsCard(model: model, openDeckDetail: { openDeckDetail($0) })
        case .stats:
            ArenaStatsOverviewCard(model: model)
                .frame(maxWidth: 620)
        case .classTier:
            ArenaClassTierPage()
        case .cardStats:
            ArenaCardStatsPage()
        case .highWins:
            ArenaHighWinsCard(model: model, openDeckDetail: { openDeckDetail($0) })
        }
    }

    /// 卡组详情以独立 macOS 窗口打开（与主控制台同一套窗口外观和左上角红黄绿按钮）。
    private func openDeckDetail(_ target: DeckDetailTarget, statsLadder: RankedLadder? = nil) {
        DeckDetailWindowManager.shared.show(model: model, target: target, statsLadder: statsLadder)
    }
}

struct DashboardBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1E0E20), Color(hex: 0x0D060E)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Palette.accent.opacity(0.13), Color.clear], center: UnitPoint(x: 0.04, y: -0.04), startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Color(hex: 0x6B2B78).opacity(0.13), Color.clear], center: UnitPoint(x: 1.0, y: 1.0), startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

struct DashboardHeader: View {
    @ObservedObject var model: AppModel

    private var status: (text: String, color: Color) {
        dashboardStatus(model)
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.accentSoft, Palette.accent, Palette.accentDeep], startPoint: .top, endPoint: .bottom))
                    .frame(width: 38, height: 38)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                    .shadow(color: Palette.accent.opacity(0.35), radius: 10, x: 0, y: 4)
                Image(systemName: "flame.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("stonedeck")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(Palette.textPrimary)
                    Text(AppVersion.display)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.14)))
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.8))
                }
            }
            Spacer(minLength: 10)
            HStack(spacing: 6) {
                Circle().fill(status.color).frame(width: 7, height: 7)
                Text(status.text)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(status.color)
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(status.color.opacity(0.13)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(status.color.opacity(0.32), lineWidth: 1))
        }
    }
}

@MainActor
func dashboardStatus(_ model: AppModel) -> (text: String, color: Color) {
    if model.isDemoRunning { return ("演示对局进行中", Palette.accent) }
    if model.logStatus == .tracking { return ("实时追踪中", Palette.green) }
    if !model.logConfigEnabled { return ("炉石日志未开启", Palette.gold) }
    // 配置已写入，但正在运行的炉石是配置写入前启动的：必须重启炉石才会写 Power.log
    if model.hearthstoneNeedsRestart && model.logStatus != .tracking { return ("重启炉石后生效", Palette.gold) }
    switch model.logStatus {
    case .waitingForGame: return ("日志已连接 · 等待开局", Palette.blue)
    case .waitingForLog:
        // 刚启动炉石、还没进入第一局时 Power.log 尚未创建；只要日志配置已启用且炉石已运行，
        // 点击「开始」后就会生成，不应让用户误以为日志没开。
        if model.logConfigEnabled, model.hearthstoneRunning {
            return ("日志已启用 · 等待开局", Palette.blue)
        }
        return ("等待炉石写入日志", Palette.gold)
    case .demo: return ("演示对局进行中", Palette.accent)
    case .idle: return ("未启动", Palette.textSecondary)
    case .tracking: return ("实时追踪中", Palette.green)
    }
}

// MARK: - Card shell

struct CardShell<Content: View, Trailing: View>: View {
    let title: String
    let icon: String
    let content: Content
    let trailing: Trailing

    init(_ title: String, icon: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.trailing = trailing()
        self.content = content()
    }

    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) where Trailing == EmptyView {
        self.init(title, icon: icon, trailing: { EmptyView() }, content: content)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 22, height: 22)
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Palette.accentSoft)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(Palette.textPrimary)
                Spacer(minLength: 6)
                trailing
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(colors: [Color(hex: 0x361F38), Color(hex: 0x2C182E)], startPoint: .top, endPoint: .bottom)
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x130814).opacity(0.85)).frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x29142B), Color(hex: 0x1E0E20)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Palette.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
    }
}

struct StatusChip: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .frame(height: 19)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(tint.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }
}

// MARK: - Log card

struct LogCard: View {
    @ObservedObject var model: AppModel

    /// 已经写好 log.config，但正在运行的炉石是配置写入之前启动的 → 本次启动不会写出 Power.log，必须重启炉石
    private var needsRestart: Bool {
        model.hearthstoneNeedsRestart
    }

    private var logChipText: String {
        if needsRestart { return "重启炉石后生效" }
        return model.logConfigEnabled ? "日志已开启" : "日志未开启"
    }

    private var logChipTint: Color {
        if needsRestart { return Palette.gold }
        return model.logConfigEnabled ? Palette.green : Palette.gold
    }

    private var pathText: String {
        if needsRestart {
            return "本次炉石启动还没有读取新的日志配置；请完全退出并重启炉石"
        }
        if let path = model.currentLogPath {
            return path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        }
        return "尚未找到 Power.log（启动炉石并进入对局后生成）"
    }

    var body: some View {
        CardShell(
            "炉石日志",
            icon: "waveform.path.ecg",
            trailing: {
                StatusChip(text: logChipText, tint: logChipTint)
            }
        ) {
            VStack(alignment: .leading, spacing: 11) {
                if !model.logConfigEnabled {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.gold)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("还差一步：开启炉石的 Power + Decks + Arena 日志")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                            Text("记牌器只读取炉石写出的日志文件（Power.log 记录牌局，Decks.log 记录收藏与本次使用的卡组，Arena.log 记录竞技场选牌）。点右侧按钮写入配置后，完全退出并重启炉石即可。")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 6)
                        Button("一键开启") { model.enableLogging() }
                            .buttonStyle(PrimaryButtonStyle(height: 32))
                    }
                    .padding(11)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.gold.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.gold.opacity(0.24), lineWidth: 1))
                } else if needsRestart {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.gold)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("炉石正在运行，但本次启动还没有读取新的日志配置")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                            Text("炉石只在启动时读取 log.config。请完全退出炉石（菜单栏「炉石传说 → 退出」或 ⌘Q）后重新打开；重启后会同时写 Power + Decks + Arena 日志，进入对局、点击开始匹配和竞技场选牌都会自动识别。")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 6)
                    }
                    .padding(11)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.gold.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.gold.opacity(0.24), lineWidth: 1))
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.green)
                        Text("Power + Decks + Arena 日志已开启：重启炉石后，对局会实时写入日志；点击「开始」时自动读取整套卡组，竞技场选牌实时跟随。")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.green.opacity(0.07)))
                }

                if model.logConfigEnabled {
                    HStack(spacing: 7) {
                        Image(systemName: model.clientLogLimitEnabled ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(model.clientLogLimitEnabled ? Palette.green : Palette.gold)
                        Text(model.clientLogLimitEnabled
                             ? "已解除炉石 10MB 日志上限（client.config）：长对局不会在 10MB 处停止写入"
                             : "未解除炉石 10MB 日志上限：长对局可能在中途停止写入。请确认炉石安装目录可写并重启炉石")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(model.clientLogLimitEnabled ? Palette.textSecondary : Palette.gold)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }

                if let notice = model.logNotice {
                    Text(notice)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.accentSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("当前日志文件")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                        Spacer()
                        Button("选择日志目录…") { chooseLogsDirectory(model) }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Palette.accentSoft)
                        if model.logsDirectory != nil {
                            Text("·").foregroundStyle(Palette.textTertiary)
                            Button("恢复默认") { model.setLogsDirectory(nil) }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                    Text(pathText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(model.currentLogPath ?? "")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x180A19)))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))

                HStack(spacing: 8) {
                    Button {
                        model.toggleDemo()
                    } label: {
                        Label(model.isDemoRunning ? "停止演示" : "开始演示对局", systemImage: model.isDemoRunning ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 34))

                    Button("重新检测") { model.rescanLogs() }
                        .buttonStyle(SecondaryButtonStyle(height: 34))

                    Spacer(minLength: 0)

                    Text("演示模式按真实日志格式播放一整局，不依赖炉石运行")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }

                if model.isDemoRunning {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.accent)
                        Text("演示进行中：悬浮窗会实时更新；对局结束后自动重播，演示结果不会写入战绩。")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.accent.opacity(0.09)))
                }
            }
        }
    }
}

@MainActor
private func chooseLogsDirectory(_ model: AppModel) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.prompt = "选择"
    panel.message = "选择炉石的 Logs 目录（或炉石安装目录）"
    panel.directoryURL = model.logsDirectory ?? LogLocator.defaultLogsDirectory
    if panel.runModal() == .OK, let url = panel.url {
        model.setLogsDirectory(url)
    }
}

// MARK: - Import card

struct ImportCard: View {
    @ObservedObject var model: AppModel
    @Binding var importText: String
    @Binding var importName: String
    @Binding var feedback: ImportFeedback?
    let openDeckDetail: (Deck) -> Void

    var body: some View {
        CardShell("卡组导入", icon: "square.and.arrow.down", trailing: {
            Text("卡组代码 / 卡组文本")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Palette.textTertiary)
        }) {
            VStack(alignment: .leading, spacing: 9) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color(hex: 0x180A19))
                    if importText.isEmpty {
                        Text("粘贴卡组代码（如 AAECAZ8F...），或炉石格式卡组文本（如 2x (1) 银色侍从）")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Palette.textTertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $importText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .frame(height: 68)
                }
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))

                HStack(spacing: 8) {
                    TextField("卡组名称（可选）", text: $importName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x180A19)))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))
                    Button("导入卡组") {
                        let result = model.importDeck(text: importText, name: importName)
                        feedback = result
                        if result.ok {
                            importText = ""
                            importName = ""
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 32))
                }

                if let feedback {
                    Text(feedback.message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(feedback.ok ? (feedback.isWarning ? Palette.gold : Palette.green) : Palette.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(Color.white.opacity(0.06))

                HStack(spacing: 6) {
                    Text("我的卡组")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.textSecondary)
                    Text("\(model.decks.count)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.textTertiary)
                    Spacer()
                    Text(model.historyModeFilter == .all
                         ? "每行显示累计胜率；点击卡组或「详情」查看卡表、代码与对局详情"
                         : "每行显示「\(model.historyModeFilter.title)」累计胜率；点击卡组或「详情」查看卡表、代码")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                }

                if let detected = model.autoDetectedDeck {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.green)
                        Text("本局自动识别：\(detected.name) · 已匹配 \(model.autoDetectedMatchedCount) 张")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.green)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.green.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.green.opacity(0.24), lineWidth: 1))
                }

                if model.decks.isEmpty {
                    Text("暂无保存的卡组。导入后会保存在本机，并在匹配到对应牌库时显示卡组名、归档历史战绩。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 6)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(model.decks) { deck in
                                SavedDeckRow(
                                    deck: deck,
                                    winStats: model.winStats(forDeck: deck),
                                    isActive: deck.id == model.activeDeckID,
                                    isDetected: deck.id == model.autoDetectedDeckID,
                                    detail: { openDeckDetail(deck) },
                                    use: { model.setActiveDeck(deck.id) },
                                    delete: { model.deleteDeck(deck.id) }
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 132)
                }
            }
        }
    }
}

/// A13：对手牌表手动导入。牌表只保存在本机，只在对手职业匹配时套用到对手面板。
struct OpponentPlanCard: View {
    @ObservedObject var model: AppModel
    @State private var planText: String = ""
    @State private var planName: String = ""
    @State private var feedback: ImportFeedback?

    var body: some View {
        CardShell("对手牌表", icon: "person.crop.rectangle.stack", trailing: {
            Text("手动导入 · 仅本机")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Palette.textTertiary)
        }) {
            VStack(alignment: .leading, spacing: 9) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color(hex: 0x180A19))
                    if planText.isEmpty {
                        Text("粘贴对手卡组代码或卡组文本（如 2x (1) 银色侍从）；对手为对应职业时，左侧面板按牌表显示剩余牌")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Palette.textTertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $planText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                        .frame(height: 50)
                }
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))

                HStack(spacing: 8) {
                    TextField("牌表名称（可选）", text: $planName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x180A19)))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))
                    Button("导入对手牌表") {
                        let result = model.importOpponentPlan(text: planText, name: planName)
                        feedback = result
                        if result.ok {
                            planText = ""
                            planName = ""
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 32))
                }

                if let feedback {
                    Text(feedback.message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(feedback.ok ? (feedback.isWarning ? Palette.gold : Palette.green) : Palette.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let active = model.activeOpponentPlan {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.blue)
                        if let progress = model.activeOpponentPlanProgress {
                            Text("生效中：\(progress.planName) · 剩余 \(progress.remainingCount)/\(progress.totalCards)（已扣除打出/揭示 \(progress.seenCount) 张）")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.blue)
                                .lineLimit(1)
                        } else if let hc = active.heroClass, model.snapshot != nil {
                            Text("已保存「\(active.name)」· 仅在对手为\(hc.displayName)时套用")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.gold)
                                .lineLimit(1)
                        } else {
                            Text("已保存「\(active.name)」· 开局后套用到对手面板")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.blue)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Button("停止套用") { model.clearActiveOpponentPlan() }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.blue.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.blue.opacity(0.24), lineWidth: 1))
                }

                if model.opponentPlans.isEmpty {
                    Text("暂无对手牌表。牌表只是你的预期清单：对手面板会标注「牌表」，并扣除对手已打出/揭示的牌；未知手牌和未知牌库仍保持未知，不会假装已确认。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 4)
                } else {
                    Text("最近对手牌表")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.textSecondary)
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(model.opponentPlans) { plan in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 5) {
                                            Text(plan.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(Palette.textPrimary)
                                                .lineLimit(1)
                                            if let hc = plan.heroClass {
                                                Text(hc.displayName)
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(Palette.textTertiary)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.white.opacity(0.05)))
                                            }
                                            if plan.id == model.activeOpponentPlanID {
                                                Text("使用中")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(Palette.blue)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Palette.blue.opacity(0.14)))
                                            }
                                        }
                                        Text("\(plan.totalCards) 张" + (plan.unknownCount > 0 ? " · 未识别 \(plan.unknownCount) 项" : ""))
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Palette.textTertiary)
                                    }
                                    Spacer(minLength: 0)
                                    if plan.id != model.activeOpponentPlanID {
                                        Button("套用") { model.useOpponentPlan(plan.id) }
                                            .buttonStyle(.plain)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(Palette.blue)
                                    }
                                    Button("删除") { model.deleteOpponentPlan(plan.id) }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Palette.textTertiary)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1E0E20)))
                                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x3A1E3D), lineWidth: 1))
                            }
                        }
                    }
                    .frame(maxHeight: 112)
                }
            }
        }
    }
}

struct SavedDeckRow: View {
    let deck: Deck
    let winStats: DeckWinStats
    let isActive: Bool
    var isDetected: Bool = false
    let detail: () -> Void
    let use: () -> Void
    let delete: () -> Void

    private var subtitle: String {
        var parts = ["\(deck.totalCards) 张"]
        if let fmt = deck.format, !fmt.isEmpty { parts.append(fmt) }
        if winStats.isEmpty {
            parts.append("胜率 —")
        } else {
            parts.append("胜率 \(winStats.winRateText)")
            parts.append("\(winStats.wins)胜\(winStats.losses)负")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 9) {
            Button(action: detail) {
                HStack(spacing: 9) {
                    ClassBadge(heroClass: deck.heroClass ?? .neutral, size: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(deck.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            if isDetected {
                MiniChip(text: "本局识别", tint: Palette.green)
            }
            if isActive {
                MiniChip(text: "使用中", tint: Palette.accent)
            } else {
                Button("使用", action: use)
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 8)
                    .frame(height: 21)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x3F2342)))
            }
            Button("详情", action: detail)
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textTertiary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("删除卡组")
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isActive ? Color(hex: 0x391E3C) : Color(hex: 0x2B162D)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(isActive ? Palette.accent.opacity(0.42) : Color(hex: 0x462649), lineWidth: 1))
    }
}

// MARK: - Overlay control card

struct AccentSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? AnyShapeStyle(LinearGradient(colors: [Palette.accentSoft, Palette.accentDeep], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.white.opacity(0.14)))
                    .frame(width: 42, height: 24)
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .padding(.horizontal, 3)
                    .shadow(color: Color.black.opacity(0.28), radius: 2, x: 0, y: 1)
            }
            .frame(width: 42, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct OverlayControlCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        CardShell("记牌器悬浮窗", icon: "macwindow.on.rectangle") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动显示悬浮窗")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.overlayEnabled)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("直播模式")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.streamMode)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显示计数器条")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.showCounters)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显示全局效果面板")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.showGlobalEffectsPanel)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("战斗统计面板")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text("独立计时、双方计数器并列、对手奥秘候选")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.showCombatStatsPanel)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("对手手牌入手回合标记")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text("在对手卡背上叠加起手/回合号（叠加于炉石窗口）")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.showOpponentHandOverlay)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("棋盘随从入场顺序")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                        Text("在随从上方叠加第几个入场（叠加于炉石窗口）")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.showBoardOrderOverlay)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动跟随炉石选牌 / 组牌")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.followSelectedDeck)
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("鼠标悬停卡牌联动")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    Spacer(minLength: 4)
                    AccentSwitch(isOn: $model.highlightHoveredCard)
                }
                if let notice = model.deckFollowNotice {
                    HStack(alignment: .top, spacing: 8) {
                        Text(notice)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.gold)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("授权屏幕录制") { model.requestScreenCaptureAuthorization() }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Palette.accentSoft)
                            .padding(.horizontal, 6)
                            .frame(height: 20)
                            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.14)))
                            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.8))
                            .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 10) {
                    Button(model.overlayShouldShow ? "隐藏记牌器页面" : "显示记牌器页面") {
                        model.toggleOverlayPage()
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 32))
                }
            }
        }
    }
}

// MARK: - Rank bracket card（D2 手动段位分段）

struct RankBracketCard: View {
    @ObservedObject var model: AppModel
    let openDeckDetail: (DeckDetailTarget) -> Void

    @State private var selectedClassRaw: String?
    @State private var showLegendInput = false
    @State private var legendText = ""
    /// 截图预览用：强制选中某个职业（普通使用保持 nil，默认选该段位场次最多的职业）。
    var previewClass: HeroClass? = nil

    private var bracket: RankBracket { model.currentRankBracket ?? .belowDiamond5 }
    private var classStats: [ClassWinStat] { model.rankClassStats(in: bracket) }

    private var selectedClass: HeroClass {
        if let previewClass { return previewClass }
        // 用户点选的职业永远生效（即使该职业在当前段位没有对局，也会显示 0 场与空状态提示）；
        // 只有切换段位时才清空手动选择、默认回到该段位场次最多的职业（见 body 的 onChange）。
        if let raw = selectedClassRaw, let cls = HeroClass(rawValue: raw), cls != .neutral { return cls }
        return classStats.first?.heroClass ?? .warrior
    }

    private var statsForClass: (total: (wins: Int, losses: Int, ties: Int), decks: [DeckClassWinStat]) {
        model.rankClassDeckStats(heroClass: selectedClass, bracket: bracket)
    }

    private var classes: [HeroClass] {
        HeroClass.allCases.filter { $0 != .neutral }
    }

    private var unrankedCount: Int { model.unrankedRecordCount() }

    private var rankHeaderText: String {
        if model.awaitingGameRank { return "\(model.activeRankLadder.title) · 本局段位待确认" }
        if let pos = model.currentRankPosition {
            if let stars = model.currentGameRankPosition == pos ? model.currentGameRankStars : model.currentRankStars, pos.league != .legend {
                return "\(model.activeRankLadder.title) · \(pos.title) · \(stars)★"
            }
            return "\(model.activeRankLadder.title) · \(pos.title)"
        }
        return "\(model.activeRankLadder.title) · \(bracket.title)"
    }

    private func pct(wins: Int, losses: Int) -> String {
        DeckWinStats.percentText(wins + losses > 0 ? Double(wins) / Double(wins + losses) : nil)
    }

    var body: some View {
        CardShell(
            "记录胜率",
            icon: "chart.bar.doc.horizontal",
            trailing: {
                Text(rankHeaderText)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                // 记录胜率的模式：标准/狂野独立统计，不随「最近对局」的“全部”混合。
                HStack(spacing: 5) {
                    Text("记录模式")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.textSecondary)
                    ForEach([RankedLadder.standard, .wild], id: \.self) { ladder in
                        Button {
                            model.selectRankLadder(ladder)
                        } label: {
                            Text(ladder.title)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(model.activeRankLadder == ladder ? Palette.textPrimary : Palette.textSecondary)
                                .padding(.horizontal, 9)
                                .frame(height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(model.activeRankLadder == ladder ? Palette.accent.opacity(0.20) : Color(hex: 0x2B142D))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(
                                            model.activeRankLadder == ladder ? Palette.accent.opacity(0.55) : Color(hex: 0x442447),
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }

                // 当前精确段位（开机屏识别 / 手动选择）+ 重新识别按钮
                currentRankRow

                // 第一行：全部炉石职业
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 3) {
                    ForEach(classes, id: \.self) { cls in
                        classChip(cls)
                    }
                }

                // 第二行：段位下拉（由低到高 6 个选项）
                HStack(spacing: 6) {
                    Text("段位")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize()
                    Menu {
                        ForEach(RankBracket.ordered) { option in
                            Button {
                                model.selectRankBracket(option)
                            } label: {
                                if option == bracket {
                                    Label(option.title, systemImage: "checkmark")
                                } else {
                                    Text(option.title)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(bracket.title)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x200E22)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Palette.accent.opacity(0.34), lineWidth: 1)
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(Color.white.opacity(0.06))

                // 所选职业在当前段位的总胜率 + 该职业下各卡组（每副卡组都带「卡组详情」入口）
                let stats = statsForClass
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        ClassBadge(heroClass: selectedClass, size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(selectedClass.displayName) · \(bracket.title)")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                            Text("\(stats.total.wins + stats.total.losses + stats.total.ties) 场 · \(stats.total.wins) 胜 \(stats.total.losses) 负\(stats.total.ties > 0 ? " \(stats.total.ties) 平" : "")")
                                .font(.system(size: 9.5, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.textTertiary)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(pct(wins: stats.total.wins, losses: stats.total.losses))
                                .font(.system(size: 17, weight: .heavy, design: .rounded))
                                .foregroundStyle(winTint(wins: stats.total.wins, losses: stats.total.losses))
                            Text("该职业总胜率")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 7)
                    .padding(.bottom, 6)

                    Divider().overlay(Color.white.opacity(0.06)).padding(.horizontal, 8)

                    HStack(spacing: 4) {
                        Text("卡组")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                        Text("\(stats.decks.count)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.accentSoft)
                        Spacer(minLength: 0)
                        Text("场次")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 24, alignment: .trailing)
                        Text("胜率")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 48, alignment: .trailing)
                        Text("胜 / 负")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 36, alignment: .trailing)
                        Text("卡组详情")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(width: 60, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                    .padding(.bottom, 4)

                    if stats.decks.isEmpty {
                        Text("\(selectedClass.displayName)在「\(bracket.title)」还没有已记录的对局；可在上方切换职业或段位查看其它卡组。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.textTertiary)
                            .lineSpacing(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    } else if stats.decks.count <= 5 {
                        // 常见情况（≤5 副）直接铺开，不用 ScrollView：
                        // 真实窗口里 ScrollView 只给 maxHeight 时可能塌成 0 高度，导致卡组行不显示。
                        VStack(spacing: 3) {
                            ForEach(stats.decks) { deck in
                                deckRow(deck)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 7)
                    } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(spacing: 3) {
                                ForEach(stats.decks) { deck in
                                    deckRow(deck)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.bottom, 7)
                        }
                        .frame(height: 180)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0x200E22)))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(hex: 0x442447), lineWidth: 1)
                )

                if unrankedCount > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.gold)
                        Text("另有 \(unrankedCount) 场旧对局未记录段位")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                        Spacer(minLength: 0)
                        Button("归入\(bracket.shortTitle)") {
                            _ = model.assignUnrankedRecords(to: bracket)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                    }
                }
            }
        }
        .onChange(of: bracket) { _, _ in
            // 切段位时清掉上一次手动点选的职业，默认展示该段位有对局、场次最多的职业。
            selectedClassRaw = nil
        }
    }

    /// 当前精确段位行：显示「铂金 9」这类具体段位，可手动选择或立即识别屏幕。
    private var currentRankRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("当前\(model.activeRankLadder.title)段位")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize()
                Menu {
                    ForEach(RankLeague.ordered.filter { $0.hasTiers }) { league in
                        // 一级菜单直接列完所有级数：macOS 的二级子菜单在鼠标移向具体级数时
                        // 会因为没有进入子菜单的横向路径而自动关闭，用户根本点不到。
                        Section(league.title) {
                            ForEach(Array((1...10).reversed()), id: \.self) { tier in
                                Button {
                                    model.selectRankPosition(RankPosition(league: league, tier: tier), source: .manual)
                                } label: {
                                    if model.currentRankPosition == RankPosition(league: league, tier: tier) {
                                        Label("\(league.title) \(tier)", systemImage: "checkmark")
                                    } else {
                                        Text("\(league.title) \(tier)")
                                    }
                                }
                            }
                        }
                    }
                    Divider()
                    Button("传说名次…") {
                        legendText = "\(model.currentRankPosition?.legendRank ?? 1000)"
                        showLegendInput = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        if !model.awaitingGameRank, let pos = model.currentRankPosition {
                            RankEmblemView(position: pos, size: 18, showsStars: false)
                        } else {
                            Image(systemName: "medal.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Palette.gold)
                        }
                        Text(model.awaitingGameRank ? "本局段位待确认" : model.currentRankPosition?.title ?? "未设置（仅按 \(bracket.title) 分组）")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x200E22)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Palette.gold.opacity(0.38), lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: false, vertical: true)
                Button {
                    model.requestRankRescan()
                } label: {
                    Label("识别屏幕", systemImage: "viewfinder")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.accentSoft)
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.accent.opacity(0.16)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Palette.accent.opacity(0.34), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("读取炉石窗口左下角的段位徽章（需要屏幕录制权限）")
            }
            if let status = model.rankDetectionStatus {
                Text(status)
                    .font(.system(size: 9))
                    .foregroundStyle(status.contains("未能") || status.contains("需要") ? Palette.gold : Palette.textTertiary)
                    .lineSpacing(1)
            }
        }
        .alert("输入传说名次", isPresented: $showLegendInput) {
            TextField("名次（如 1234）", text: $legendText)
            Button("确定") {
                let trimmed = legendText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let n = Int(trimmed), n >= 1 {
                    model.selectRankPosition(RankPosition(legendRank: n), source: .manual)
                }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("传说名次决定所属胜率分段：500 名以内 / 500–5000 / 5000–10000 / 10000 开外。")
        }
    }

    private func winTint(wins: Int, losses: Int) -> Color {
        guard wins + losses > 0 else { return Palette.textTertiary }
        return Double(wins) / Double(wins + losses) >= 0.5 ? Palette.green : Palette.gold
    }

    private func classChip(_ cls: HeroClass) -> some View {
        let selected = cls == selectedClass
        let stat = classStats.first { $0.heroClass == cls }
        return Button {
            selectedClassRaw = cls.rawValue
        } label: {
            VStack(spacing: 2) {
                ClassBadge(heroClass: cls, size: 18)
                Text(cls.displayName)
                    .font(.system(size: 8.5, weight: selected ? .bold : .semibold))
                    .foregroundStyle(selected ? Palette.textPrimary : Palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(stat.map { "\($0.games) 场" } ?? "—")
                    .font(.system(size: 7.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(selected ? Palette.accent.opacity(0.20) : Color(hex: 0x2B142D))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(selected ? Palette.accent.opacity(0.55) : Color(hex: 0x442447), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func deckRow(_ deck: DeckClassWinStat) -> some View {
        Button {
            openDeckDetail(model.deckDetailTarget(for: deck))
        } label: {
            HStack(spacing: 4) {
                Text(deck.deckName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help("\(deck.deckName)：\(deck.games) 场 \(deck.recordText)，点击打开卡组详情")
                Spacer(minLength: 2)
                Text("\(deck.games)")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textTertiary)
                    .frame(width: 24, alignment: .trailing)
                Text(deck.winRateText)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(winTint(wins: deck.wins, losses: deck.losses))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .frame(width: 48, alignment: .trailing)
                Text(deck.recordText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 36, alignment: .trailing)
                HStack(spacing: 2) {
                    Text("卡组详情")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
                .padding(.horizontal, 4)
                .frame(height: 18)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.7)
                )
                .frame(width: 60, alignment: .trailing)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x301732)))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color(hex: 0x47254A), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Playstyle profile card（D1）

struct PlaystyleProfileCard: View {
    @ObservedObject var model: AppModel

    private var profile: PlaystyleProfile {
        PlaystyleProfileBuilder.build(history: model.history, choiceArchives: model.choiceArchives)
    }

    private func pct(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.0f%%", value * 100)
    }

    private func durationText(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "—" }
        let total = Int(seconds.rounded())
        return "\(total / 60)分\(String(format: "%02d", total % 60))秒"
    }

    var body: some View {
        CardShell(
            "打法画像",
            icon: "brain.head.profile",
            trailing: {
                Text("本机 \(profile.totalGames) 场")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.textTertiary)
            }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if profile.decidedGames == 0 {
                    Text("还没有已分胜负的对局；完成几局后这里会出现你的打法画像。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 6)
                } else {
                    HStack(spacing: 6) {
                        SummaryStat(value: pct(profile.winRate), title: "总胜率", tint: Palette.green)
                        SummaryStat(value: "\(profile.decidedGames)", title: "已分胜负", tint: Palette.gold)
                        SummaryStat(value: "\(profile.wins)-\(profile.losses)", title: "胜-负", tint: Palette.blue)
                    }
                    HStack(spacing: 6) {
                        SummaryStat(
                            value: pct(profile.firstSide.winRate),
                            title: "先手 · \(profile.firstSide.games) 场",
                            tint: Palette.gold
                        )
                        SummaryStat(
                            value: pct(profile.secondSide.winRate),
                            title: "后手 · \(profile.secondSide.games) 场",
                            tint: Palette.blue
                        )
                    }
                    if let favorite = profile.favoriteClass {
                        HStack(spacing: 5) {
                            ClassBadge(heroClass: favorite.heroClass, size: 18)
                            Text("最常玩 \(favorite.heroClass.displayName)（\(favorite.games) 场）")
                            Spacer(minLength: 0)
                            if let best = profile.bestClass, best.id != favorite.id {
                                Text("较擅长 \(best.heroClass.displayName) \(best.wins)-\(best.losses)")
                            }
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    }
                    if let averageRounds = profile.averageRounds {
                        Text("节奏：平均 \(String(format: "%.1f", averageRounds)) 个完整回合 · 时长 \(durationText(profile.averageDurationSeconds))")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                    }
                    if let keepRate = profile.mulliganKeepRate {
                        Text("换牌习惯：保留率 \(pct(keepRate))（\(profile.mulliganGames) 局 / \(profile.mulliganRecords) 次；样本小仅参考）")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                        if !profile.topKeptCards.isEmpty {
                            Text("最常保留：\(profile.topKeptCards.map { "\($0.name)×\($0.kept)" }.joined(separator: "、"))")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.textTertiary)
                                .lineLimit(2)
                        }
                    } else {
                        Text("换牌习惯：尚无 choices 归档（v1.8 后完成一局即可开始学习）")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                    }
                }
            }
        }
    }
}

// MARK: - Arena runs card（C19.1）

struct ArenaRunsCard: View {
    @ObservedObject var model: AppModel
    let openDeckDetail: (DeckDetailTarget) -> Void
    @State private var period: ArenaRunPeriod = .all
    @State private var heroClassRaw = "ALL"
    @State private var sort: ArenaRunSort = .newest
    @State var expandedRun: String? = nil

    private struct RunDayGroup: Identifiable {
        let day: Date
        let runs: [ArenaRun]
        var id: Date { day }
    }

    private var allRuns: [ArenaRun] {
        ArenaRunBuilder.build(from: model.history)
    }

    private var runs: [ArenaRun] {
        allRuns.filter { run in
            period.matches(run.endedAt) &&
                (heroClassRaw == "ALL" || run.heroClass.rawValue == heroClassRaw)
        }
    }

    private var presentClasses: [HeroClass] {
        Array(Set(allRuns.map(\.heroClass))).sorted { $0.rawValue < $1.rawValue }
    }

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    private var sortedRuns: [ArenaRun] {
        switch sort {
        case .newest:
            return runs.sorted { $0.endedAt > $1.endedAt }
        case .highestWins:
            return runs.sorted {
                if $0.wins != $1.wins { return $0.wins > $1.wins }
                return $0.endedAt > $1.endedAt
            }
        }
    }

    private var dayGroups: [RunDayGroup] {
        let calendar = Calendar.current
        if sort == .highestWins { return [RunDayGroup(day: .distantPast, runs: sortedRuns)] }
        let grouped = Dictionary(grouping: sortedRuns) { calendar.startOfDay(for: $0.endedAt) }
        return grouped.map { RunDayGroup(day: $0.key, runs: $0.value) }
            .sorted { $0.day > $1.day }
    }

    private func dayLabel(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 0)月\(c.day ?? 0)日"
    }

    var body: some View {
        CardShell(
            "竞技场战绩",
            icon: "trophy.fill",
            trailing: {
                HStack(spacing: 6) {
                    if let rating = model.arenaRating {
                        HStack(spacing: 3) {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 8, weight: .semibold))
                            Text("竞技场等级 \(rating)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(Palette.gold)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.gold.opacity(0.13)))
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.gold.opacity(0.32), lineWidth: 1))
                        .help("从炉石竞技场界面实时识别的等级（仅主控制台显示）")
                    }
                    Text(runs.count == allRuns.count ? "\(runs.count) 轮" : "\(runs.count)/\(allRuns.count) 轮")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.textTertiary)
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(ArenaRunPeriod.allCases) { value in
                            Button(value.rawValue) { period = value }
                        }
                    } label: {
                        arenaFilterLabel(period.rawValue)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Menu {
                        Button("全部职业") { heroClassRaw = "ALL" }
                        Divider()
                        ForEach(presentClasses, id: \.rawValue) { value in
                            Button(value.displayName) { heroClassRaw = value.rawValue }
                        }
                    } label: {
                        arenaFilterLabel(classTitle)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Menu {
                        ForEach(ArenaRunSort.allCases) { value in
                            Button(value.rawValue) { sort = value }
                        }
                    } label: {
                        arenaFilterLabel(sort.rawValue)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Spacer()
                }
                if runs.isEmpty {
                    Text(allRuns.isEmpty ? "还没有竞技场轮次。" : "没有符合筛选条件的轮次。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.vertical, 10)
                } else {
                    ForEach(dayGroups) { group in
                        Text(sort == .highestWins ? "按胜场排序" : dayLabel(group.day))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.gold)
                            .padding(.top, 2)
                        ForEach(group.runs) { run in
                            VStack(spacing: 0) {
                                HStack(spacing: 5) {
                                    arenaRunRow(run)
                                    Button {
                                        expandedRun = expandedRun == run.id ? nil : run.id
                                    } label: {
                                        Label(expandedRun == run.id ? "收起" : "展开",
                                              systemImage: expandedRun == run.id ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(Palette.gold)
                                            .padding(7).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                                if expandedRun == run.id {
                                    ForEach(ArenaRunBuilder.records(in: run, from: model.history)) { match in
                                        arenaMatchRow(match)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func arenaFilterLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1A0F1E)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func arenaMatchRow(_ match: MatchRecord) -> some View {
        let result = [MatchResult.win: "胜", .loss: "负", .tie: "平"][match.result] ?? "—"
        let replay = model.replays.first { $0.id == match.gameID }
        return HStack(spacing: 10) {
            Text(result).bold().foregroundStyle(match.result == .win ? Palette.green : Palette.textPrimary)
            ClassBadge(heroClass: match.opponentClass, size: 18)
            Text(match.opponentName ?? match.opponentClass.displayName).lineLimit(1)
            Spacer()
            Text("\(match.roundCount) 回合")
            Text(match.date, format: .dateTime.month().day().hour().minute())
            if let replay {
                Button { ReplayDetailWindowManager.shared.show(replay: replay) } label: {
                    Label("回放", systemImage: "play.rectangle").foregroundStyle(Palette.gold)
                }.buttonStyle(.plain)
            } else {
                Text("无回放").foregroundStyle(Palette.textTertiary)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.textSecondary)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Palette.gold.opacity(0.045))
        .overlay(alignment: .leading) { Rectangle().fill(Palette.gold).frame(width: 2) }
        .padding(.leading, 9)
    }

    private func arenaRunRow(_ run: ArenaRun) -> some View {
        let matches = ArenaRunBuilder.records(in: run, from: model.history)
        let stats = DeckWinStats.summarize(records: matches, deckName: run.deckName)
        let hasDeck = model.arenaDeckRecord(for: run) != nil
        let matchupText: String = {
            let parts = stats.matchups.map { "\($0.heroClass.displayName) \($0.wins)-\($0.losses)" }
            return parts.isEmpty ? "本轮暂无对阵记录" : "对阵：" + parts.joined(separator: " · ")
        }()
        return Button {
            openDeckDetail(model.deckDetailTarget(for: run))
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ClassBadge(heroClass: run.heroClass, size: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text("\(run.heroClass.displayName)（\(run.recordText)）")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Palette.textPrimary)
                            ArenaCompactScoreBadge(wins: run.wins, losses: run.losses)
                            Text(run.isClosed ? "已结束" : "当前")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(run.isClosed ? Palette.textTertiary : Palette.green)
                                .padding(.horizontal, 4)
                                .frame(height: 15)
                                .background(RoundedRectangle(cornerRadius: 3).fill((run.isClosed ? Palette.textTertiary : Palette.green).opacity(0.12)))
                            Spacer(minLength: 0)
                        }
                        Text("\(run.deckName) · 胜率 \(run.winRateText) · \(formatDateTime(run.endedAt))")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        Text("套牌详情")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 7.5, weight: .bold))
                    }
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Palette.accent.opacity(0.30), lineWidth: 0.7)
                    )
                    .fixedSize()
                }
                HStack(spacing: 4) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                    Text(matchupText)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.70)
                    Spacer(minLength: 0)
                }
                Text(hasDeck
                     ? "已记录牌表 \(model.arenaDeckRecord(for: run)?.cards.reduce(0) { $0 + $1.count } ?? 0) 张 · 本轮 \(matches.count) 场对局记录"
                     : "未记录牌表 · 本轮 \(matches.count) 场对局记录（点开可看对阵胜率与逐场明细）")
                    .font(.system(size: 9))
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x2C162E)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x432446), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help("打开本轮竞技场详情：套牌牌表、对阵全职业胜率、逐场对局记录")
    }
}

// MARK: - History card

struct HistoryCard: View {
    @ObservedObject var model: AppModel

    private var filteredHistory: [MatchRecord] {
        model.history.filter { record in
            guard model.historyModeFilter.matches(record) else { return false }
            if let rank = model.historyRankFilter { return record.rankBracket == rank }
            return true
        }
    }
    private var wins: Int { filteredHistory.filter { $0.result == .win }.count }
    private var losses: Int { filteredHistory.filter { $0.result == .loss }.count }
    private var winRateText: String {
        let decided = wins + losses
        guard decided > 0 else { return "—" }
        return String(format: "%.0f%%", Double(wins) / Double(decided) * 100)
    }

    var body: some View {
        CardShell(
            "最近对局",
            icon: "clock.arrow.circlepath",
            trailing: {
                if !model.history.isEmpty {
                    Button("清空全部") { model.clearHistory() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    EmptyView()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 9) {
                if model.history.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                        Text("还没有对局记录")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Palette.textSecondary)
                        Text("完成一局对战后，胜负、卡组和对手职业会记录在这里。演示模式不会写入历史。")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textTertiary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .padding(.horizontal, 10)
                } else {
                    modeFilterRow
                    rankFilterRow
                    if filteredHistory.isEmpty {
                        Text("「\(model.historyModeFilter.title)\(model.historyRankFilter.map { " · \($0.title)" } ?? "")」暂时没有对局记录，切换上方模式或段位查看其它对局。")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 10)
                    } else {
                    HStack(spacing: 6) {
                        SummaryStat(value: "\(wins)", title: "胜", tint: Palette.gold)
                        SummaryStat(value: "\(losses)", title: "负", tint: Palette.blue)
                        SummaryStat(value: winRateText, title: "胜率", tint: Palette.green)
                    }
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(filteredHistory.prefix(30)) { record in
                                HistoryRow(record: record)
                            }
                        }
                    }
                    .frame(maxHeight: 300)
                    }
                }
            }
        }
    }

    private var modeFilterRow: some View {
        HStack(spacing: 4) {
            ForEach(HistoryModeFilter.allCases) { filter in
                let count = model.history.filter { filter.matches($0) }.count
                Button {
                    model.historyModeFilter = filter
                } label: {
                    Text(count > 0 ? "\(filter.title) \(count)" : filter.title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(model.historyModeFilter == filter ? Palette.textPrimary : Palette.textSecondary)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(model.historyModeFilter == filter ? Palette.accent.opacity(0.20) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(
                                    model.historyModeFilter == filter ? Palette.accent.opacity(0.34) : Color(hex: 0x462649),
                                    lineWidth: 0.8
                                )
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    /// 段位筛选（只列当前模式下有记录的段位 + 「全部」；未记段位不混入任何段位）。
    private var rankFilterRow: some View {
        let counts = model.rankFilterCounts()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                rankChip(title: "全部段位", selected: model.historyRankFilter == nil, count: nil) {
                    model.historyRankFilter = nil
                }
                ForEach(RankBracket.ordered) { bracket in
                    let count = counts[bracket] ?? 0
                    if count > 0 || model.historyRankFilter == bracket {
                        rankChip(title: bracket.shortTitle, selected: model.historyRankFilter == bracket, count: count) {
                            model.historyRankFilter = bracket
                        }
                    }
                }
            }
        }
    }

    private func rankChip(title: String, selected: Bool, count: Int?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(count.map { $0 > 0 ? "\(title) \($0)" : title } ?? title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(selected ? Palette.textPrimary : Palette.textSecondary)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(selected ? Palette.gold.opacity(0.18) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(selected ? Palette.gold.opacity(0.34) : Color(hex: 0x462649), lineWidth: 0.8)
                )
        }
        .buttonStyle(.plain)
    }
}

struct SummaryStat: View {
    let value: String
    let title: String
    let tint: Color

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x2D182F)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x462649), lineWidth: 1))
    }
}

struct HistoryRow: View {
    let record: MatchRecord

    private var tint: Color {
        switch record.result {
        case .win: return Palette.gold
        case .loss: return Palette.blue
        default: return Palette.textSecondary
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Text(record.resultText)
                .font(.system(size: 12.5, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(tint.opacity(0.16)))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(tint.opacity(0.34), lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(record.heroClass.displayName) 对阵 \(record.opponentClass.displayName) · \(record.roundCount) 回合")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Palette.textPrimary)
                    .lineLimit(1)
                Text("\(record.deckName)\(record.playMode.map { " · \($0.shortName)" } ?? "")\(record.rankDisplayText.map { " · \($0)" } ?? "") · \(formatDateTime(record.date))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                if let opponentID = record.opponentIDText {
                    Text("对手ID \(opponentID)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                let context = [
                    record.localIsFirst.map { $0 ? "先手" : "后手" },
                    record.startedAt.map { "开局 \(formatDateTime($0))" },
                    record.endedAt.map { "结束 \(formatDateTime($0))" },
                ].compactMap { $0 }
                if !context.isEmpty {
                    Text(context.joined(separator: " · "))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            Spacer(minLength: 4)
            ClassBadge(heroClass: record.opponentClass, size: 22)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x2C162E)))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(hex: 0x432446), lineWidth: 1))
    }
}

// MARK: - Collection decks card（自动读取炉石 Decks.log 的收藏卡组）

struct CollectionDecksCard: View {
    @ObservedObject var model: AppModel
    let openDeckDetail: (CollectionDeck) -> Void

    private var selectedDate: Date? {
        model.collectionDecks.map(\.updatedAt).max()
    }

    var body: some View {
        CardShell(
            "炉石卡组",
            icon: "rectangle.stack.fill",
            trailing: {
                if !model.collectionDecks.isEmpty {
                    Text("\(model.collectionDecks.count) 副 · 自动读取")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    EmptyView()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 9) {
                if model.collectionDecks.isEmpty {
                    Text("还没有读到炉石卡组。请先开启日志并完全重启炉石；进入收藏或卡组选择页后这里会自动出现你的卡组。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if let selectedDate {
                        Text("最近同步：\(formatDateTime(selectedDate)) · 与炉石收藏保持同步")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    if model.historyModeFilter != .all {
                        Text("胜率按「\(model.historyModeFilter.title)」筛选")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                    }
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(model.collectionDecks) { deck in
                                CollectionDeckRow(
                                    deck: deck,
                                    winStats: model.winStats(forCollectionDeck: deck),
                                    isSelected: model.selectedCollectionDeck?.id == deck.id,
                                    detail: { openDeckDetail(deck) },
                                    preview: { model.previewCollectionDeck(deck.id) }
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
            }
        }
    }
}

struct CollectionDeckRow: View {
    let deck: CollectionDeck
    let winStats: DeckWinStats
    let isSelected: Bool
    let detail: () -> Void
    let preview: () -> Void

    private var subtitle: String {
        var parts = ["\(deck.totalCards) 张"]
        if let fmt = deck.format, !fmt.isEmpty { parts.append(fmt) }
        if winStats.isEmpty {
            parts.append("胜率 —")
        } else {
            parts.append("胜率 \(winStats.winRateText)")
            parts.append("\(winStats.wins)胜\(winStats.losses)负")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 9) {
            Button(action: detail) {
                HStack(spacing: 9) {
                    ClassBadge(heroClass: deck.heroClass ?? .neutral, size: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(deck.name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Palette.textPrimary)
                                .lineLimit(1)
                            if isSelected { MiniChip(text: "已选", tint: Palette.green) }
                        }
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            Button("详情", action: detail)
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
            Button("悬浮", action: preview)
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: 0x3F2342)))
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isSelected ? Color(hex: 0x391E3C) : Color(hex: 0x2B162D)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(isSelected ? Palette.accent.opacity(0.42) : Color(hex: 0x462649), lineWidth: 1)
        )
    }
}

// MARK: - Learned decks card（未导入卡组的自动学习）

struct LearnedDecksCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        CardShell(
            "自动学习卡组",
            icon: "sparkle.magnifyingglass",
            trailing: {
                if !model.learnedDecks.isEmpty {
                    Text("\(model.learnedDecks.count) 副")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    EmptyView()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 9) {
                if model.learnedDecks.isEmpty {
                    Text("还没有学到卡组：用一副未导入的卡组打一局，这里就会出现识别进度。")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textTertiary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(model.learnedDecks) { deck in
                            LearnedDeckRow(
                                deck: deck,
                                isActive: model.usingLearnedDeckID == deck.id,
                                promote: { model.promoteLearnedDeck(deck.id) },
                                delete: { model.deleteLearnedDeck(deck.id) }
                            )
                        }
                    }
                }
            }
        }
    }
}

struct LearnedDeckRow: View {
    let deck: LearnedDeck
    let isActive: Bool
    let promote: () -> Void
    let delete: () -> Void

    private var progress: CGFloat {
        min(1, CGFloat(deck.totalKnown) / CGFloat(LearnedDeckLearner.maxCards))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                ClassBadge(heroClass: deck.heroClass, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(deck.name)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        if isActive { MiniChip(text: "本局使用中", tint: Palette.green) }
                        if deck.isComplete { MiniChip(text: "已学满", tint: Palette.gold) }
                    }
                    Text("已识别 \(deck.totalKnown)/30 张 · \(deck.modeTitle) · \(deck.gamesSeen) 局 · 更新 \(formatDateTime(deck.updatedAt))")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button(deck.isComplete ? "存为卡组" : "保存") { promote() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.accentSoft)
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.accent.opacity(0.16)))
                Button(action: delete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textTertiary)
                }
                .buttonStyle(.plain)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Color(hex: 0x381C3B))
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.accentSoft, Palette.accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, geo.size.width * progress))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x2C162E)))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(isActive ? Palette.green.opacity(0.45) : Color(hex: 0x432446), lineWidth: 1)
        )
    }
}

// MARK: - Card database card（版本更新：卡牌库 / 衍生关系 / 标准系列）

struct CardDatabaseCard: View {
    @ObservedObject var model: AppModel

    private var info: CardDB.Info { model.cardDBInfo }
    private var updatedText: String { info.updatedAt.map { formatDateTime($0) } ?? "—" }
    private var setsText: String {
        info.standardSets.sorted().map { CardText.setDisplayName($0) }.joined(separator: "、")
    }

    var body: some View {
        CardShell(
            "卡牌数据库",
            icon: "square.stack.3d.up.fill",
            trailing: {
                Text(info.sourceText)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(info.source == .downloaded ? Palette.green : Palette.textTertiary)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill((info.source == .downloaded ? Palette.green : Palette.textTertiary).opacity(0.14)))
            }
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    SummaryStat(value: "\(info.cardCount)", title: "卡牌总数", tint: Palette.textPrimary)
                    SummaryStat(value: "\(info.relationCount)", title: "衍生关系", tint: Palette.accentSoft)
                    SummaryStat(value: "\(info.standardSets.count)", title: "标准系列", tint: Color(hex: 0xD4B5F0))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("全部卡牌（含未收藏令牌与衍生卡）· 数据更新 \(updatedText)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                    Text("标准系列：\(setsText)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("狂野：\(info.wildSets.count) 个系列 · 竞技场：\(info.arenaSets.count) 个系列（\(info.formatPools.arena.season ?? "—")）")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let balance = info.formatPools.arena.balance {
                        let removed = (balance.banned?.count ?? 0) + (balance.classRestricted?.count ?? 0)
                        Text("竞技场平衡 \(balance.source ?? "—")：禁选 \(removed) 张 · 降频 \(balance.reducedOccurrence?.count ?? 0) 张")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    Button(model.cardDBUpdating ? "更新中…" : "更新卡牌库") { model.updateCardDatabase() }
                        .buttonStyle(PrimaryButtonStyle(height: 30))
                        .disabled(model.cardDBUpdating)
                    if let msg = model.cardDBMessage {
                        Text(msg)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(msg.hasPrefix("更新失败") ? Palette.gold : Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    Button(model.archetypeUpdating ? "更新中…" : "更新对手原型") { model.updateArchetypes() }
                        .buttonStyle(SecondaryButtonStyle(height: 30))
                        .disabled(model.archetypeUpdating)
                    if let msg = model.archetypeMessage {
                        Text(msg)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(msg.hasPrefix("更新失败") ? Palette.gold : Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    Button(model.keyCardsUpdating ? "更新中…" : "更新关键牌") { model.updateKeyCards() }
                        .buttonStyle(SecondaryButtonStyle(height: 30))
                        .disabled(model.keyCardsUpdating)
                    if let msg = model.keyCardsMessage {
                        Text(msg)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(msg.hasPrefix("更新失败") ? Palette.gold : Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    Button(model.formatPoolsUpdating ? "更新中…" : "更新环境数据") { model.updateFormatPools() }
                        .buttonStyle(SecondaryButtonStyle(height: 30))
                        .disabled(model.formatPoolsUpdating)
                    if let msg = model.formatPoolsMessage {
                        Text(msg)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(msg.hasPrefix("更新失败") ? Palette.gold : Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                }
            }
        }
    }
}

// MARK: - Battlegrounds score card

/// 酒馆战棋的等级积分单独成卡：与「竞技场战绩」的竞技场等级、天梯的标准/狂野段位互不混用。
struct BattlegroundsScoreCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        CardShell(
            "酒馆战棋",
            icon: "crown.fill",
            trailing: {
                Text("等级积分")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Palette.textTertiary)
            }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: 0x5D2B62), Color(hex: 0x37163A)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 54, height: 54)
                        Image(systemName: "dice.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Palette.blue)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("酒馆战棋分数")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Palette.textSecondary)
                        if let rating = model.battlegroundsRating {
                            Text("\(rating)")
                                .font(.system(size: 27, weight: .heavy, design: .rounded))
                                .foregroundStyle(Palette.blue)
                        } else {
                            Text("等待识别")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.textTertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
