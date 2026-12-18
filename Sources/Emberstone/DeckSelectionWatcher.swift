import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit
import Vision
import EmberstoneCore

/// 炉石在「选择套牌」页面点选卡组时不会写任何日志，只能通过屏幕识别右侧当前套牌名称。
/// 每 ~1 秒在无对局且炉石在前台时捕获炉石窗口，OCR 右下区域；确认有「开始」按钮并匹配到
/// 收藏卡组后，同步客户端与悬浮窗。只读当前套牌名称，不保存截图、不上传。
@MainActor
final class DeckSelectionWatcher {
    private let model: AppModel
    private var timer: Timer?
    private var busy = false
    private var ratingGate = LobbyRatingGate()
    private var stableRuneSlots: [RuneKind]?
    private var pendingRuneSlots: [RuneKind]?
    private var pendingRuneSlotsCount = 0
    private var runeSlotsMisses = 0
    private var editorMissCount = 0
    init(model: AppModel) {
        self.model = model
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    private func poll() {
        guard model.followSelectedDeck, !busy else { return }
        guard !model.isDemoRunning else { return }
        // 即使日志还停在一局未结束的画面，只要屏幕已经回到选牌页，也要允许恢复套牌预览。
        // 这样 Power.log 达到 10MB 被截断、没读到终局时，"对局结束没退回卡组" 也能自愈。
        guard HearthstoneApp.isRunning else { return }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        guard HearthstoneApp.isFrontmost || ourOwnFront else { return }

        if !CGPreflightScreenCaptureAccess() {
            if model.deckFollowNotice != ScreenAccessCopy.permissionNotice {
                model.deckFollowNotice = ScreenAccessCopy.permissionNotice
            }
            return
        }
        busy = true
        Task { @MainActor in
            defer { self.busy = false }
            await self.captureAndFollow()
        }
    }

    private func captureAndFollow() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let windows = content.windows.filter { w in
                (w.owningApplication?.bundleIdentifier ?? "") == "unity.Blizzard Entertainment.Hearthstone"
                    && w.frame.width > 800 && w.frame.height > 400
            }
            guard let window = windows.max(by: {
                $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
            }) else { return }

            let filter = SCContentFilter(desktopIndependentWindow: window)
            let cfg = SCStreamConfiguration()
            // 2x 输出让右侧套牌列表的卡名 OCR 更稳定（不使用显示器截屏权限以外的能力）。
            cfg.width = Int(window.frame.width) * 2
            cfg.height = Int(window.frame.height) * 2
            cfg.showsCursor = false
            // 只截取窗口画面；明确关闭系统音频/麦克风采集，避免弹出“录屏和录音”权限。
            cfg.capturesAudio = false
            if #available(macOS 15.0, *) {
                cfg.captureMicrophone = false
            }
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            // 截图成功说明屏幕权限已真正生效；只在成功时清除提示，避免每次轮询清空又失败重设导致页面跳动。
            if model.deckFollowNotice != nil { model.deckFollowNotice = nil }

            // 右侧当前套牌名称 + 开始按钮区域（OCR 坐标原点在左上角）
            let W = CGFloat(image.width), H = CGFloat(image.height)
            let rect = CGRect(x: W * 0.58, y: H * 0.45, width: W * 0.38, height: H * 0.50)
            guard let cropped = image.cropping(to: rect) else { return }

            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            try VNImageRequestHandler(cgImage: cropped, options: [:]).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }

            // 顶部标题区：看到「竞技场 / 地下竞技场 / Arena」说明在竞技场菜单，而不是普通选牌页。
            let topRect = CGRect(x: W * 0.25, y: H * 0.02, width: W * 0.50, height: H * 0.16)
            guard let topCropped = image.cropping(to: topRect) else { return }
            let topRequest = VNRecognizeTextRequest()
            topRequest.recognitionLevel = .accurate
            topRequest.usesLanguageCorrection = true
            topRequest.recognitionLanguages = ["zh-Hans", "en-US"]
            try VNImageRequestHandler(cgImage: topCropped, options: [:]).perform([topRequest])
            let topLines = (topRequest.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            let normalizedRight = lines.map { DeckSelectionMatch.normalize($0).lowercased() }
            var normalizedTop = topLines.map { DeckSelectionMatch.normalize($0).lowercased() }
            var lobbyArenaMode = normalizedTop.contains(where: { $0.contains("竞技场") || $0.contains("arena") })
                || normalizedRight.contains(where: { $0.contains("通票") || $0.contains("最佳奖励") || $0.contains("查看套牌") })
                || normalizedTop.contains(where: { $0.contains("draft") || $0.contains("选牌") || $0.contains("新卡牌") })
            var lobbyBattlegroundsMode = normalizedTop.contains(where: {
                $0.contains("酒馆战棋") || $0.contains("战棋") || $0.contains("battleground")
            }) || normalizedRight.contains(where: {
                $0.contains("酒馆战棋") || $0.contains("战棋") || $0.contains("battleground")
            })
            let lobbyHasStart = normalizedRight.contains(where: { $0.contains("开始") })
            if lobbyHasStart, !lobbyArenaMode, !lobbyBattlegroundsMode,
               !RankedLadder.allCases.contains(where: { ladder in normalizedTop.contains { $0.contains(ladder.title) } }),
               let title = image.cropping(to: CGRect(x: W * 0.30, y: H * 0.03, width: W * 0.15, height: H * 0.06)),
               (try? VNImageRequestHandler(cgImage: title, options: [:]).perform([topRequest])) != nil {
                normalizedTop += (topRequest.results ?? []).compactMap { $0.topCandidates(1).first?.string }.map { DeckSelectionMatch.normalize($0) }
            }
            var page = LobbyPage.resolve(titles: normalizedTop, arena: lobbyArenaMode, battlegrounds: lobbyBattlegroundsMode)
            var ratingObserved = false
            // 中部 OCR：竞技场「你的等级 996」以及天梯选牌页的段位数字（星数锚点）。
            // 高度覆盖到 0.70H：竞技场界面的「996」正好在「你的等级」下方，0.58H 会把它裁掉，
            // 只剩标题时正则可能抓到下一行的其它数字。
            // 宽度到 0.85W：酒馆战棋页面的「等级 1028」在右栏 x≈0.73–0.78，0.50W（止于 .75）会把它裁掉。
            let lobbyRect = CGRect(x: W * 0.25, y: H * 0.02, width: W * 0.60, height: H * 0.70)
            if let lobbyImage = image.cropping(to: lobbyRect) {
                let lobbyRequest = VNRecognizeTextRequest()
                lobbyRequest.recognitionLevel = .accurate
                lobbyRequest.usesLanguageCorrection = true
                lobbyRequest.recognitionLanguages = ["zh-Hans", "en-US"]
                if (try? VNImageRequestHandler(cgImage: lobbyImage, options: [:]).perform([lobbyRequest])) != nil {
                    let observations = lobbyRequest.results ?? []
                    let lobbyLines = observations.compactMap { $0.topCandidates(1).first?.string }
                    // 实测宽屏的顶部小裁剪只读到窗口标题「Hearthstone」，读不到页面标题「酒馆战棋」；
                    // 中央 0.70H 裁剪里能读到，因此必须把这里的结果也并入模式判定（否则会误当竞技场）。
                    let lobbyText = lobbyLines.joined(separator: " ").lowercased()
                    if lobbyText.contains("酒馆战棋") || lobbyText.contains("战棋") || lobbyText.contains("battleground") {
                        lobbyBattlegroundsMode = true
                    }
                    if lobbyText.contains("竞技场") || lobbyText.contains("arena") {
                        lobbyArenaMode = true
                    }
                    // 竞技场与酒馆战棋页面都有「你的等级」，数值各自独立；用顶部页面标题区分，
                    // 酒馆战棋不能写进竞技场等级，竞技场也不能丢进酒馆战棋字段。
                    page = LobbyPage.resolve(titles: normalizedTop, arena: lobbyArenaMode, battlegrounds: lobbyBattlegroundsMode)
                    ratingObserved = true
                    let rating = ArenaRatingTextParser.extractNearby(observations.compactMap { observation in
                        guard let text = observation.topCandidates(1).first else { return nil }
                        return .init(text: text.string, box: observation.boundingBox)
                    })
                    let mode = ratingGate.observe(arena: page == .arena, battlegrounds: page == .battlegrounds,
                                                  rating: rating, at: ProcessInfo.processInfo.systemUptime)
                    if let mode, let rating {
                        switch mode {
                        case .arena: model.applyScreenDetectedArenaRating(rating)
                        case .battlegrounds: model.applyScreenDetectedBattlegroundsRating(rating)
                        }
                    } else if (lobbyBattlegroundsMode || lobbyArenaMode) && (rating == nil || lobbyArenaMode == lobbyBattlegroundsMode) {
                        OCRDiagnostics.recordFailure(
                            kind: lobbyBattlegroundsMode ? "battlegrounds_rating" : "arena_rating",
                            image: lobbyImage, ocrLines: lobbyLines,
                            detail: lobbyArenaMode && lobbyBattlegroundsMode ? "模式冲突，跳过写入" : "未读到等级数字"
                        )
                    }
                }
            }
            // 标题必须真的出现「标准/狂野/经典/幻变」：否则对局里的卡牌文字里碰巧有「开始」等
            // 词时，下半屏的牌面数字会被误识别成段位（实测会把铂金5覆盖成青铜5）。
            if !ratingObserved { ratingGate = LobbyRatingGate() }
            model.updateLobbyPage(page)
            if page == .conflict {
                OCRDiagnostics.recordFailure(kind: "mode_conflict", image: topCropped, ocrLines: topLines,
                                             detail: "模式证据冲突，保留各模式原值")
                return
            }
            if page == .battlegrounds {
                model.leaveDeckEditorScreen()
                return
            }
            if lobbyHasStart, case let .ranked(lobbyLadder) = page {
                // 段位徽章在有宽窄两套布局中位置差很多（标准选牌页实测在画面右上区域）；
                // 用较窄的 OCR 裁剪区单独读数字，避开中间大量文字导致 Vision 漏掉单个数字。
                // 0.70H 的中央大裁剪用于读竞技场等级，太大会让段位数字 OCR 漏识别。
                let rankRect = CGRect(x: W * 0.35, y: H * 0.02, width: W * 0.50, height: H * 0.48)
                if let badge = RankMedalRecognizer.recognizeLobby(image: image),
                   badge.digitConfidence >= 0.55, badge.leagueConfidence >= 0.55, let stars = badge.stars {
                    model.submitScreenRankObservation(
                        ladder: lobbyLadder, position: RankPosition(league: badge.league, tier: badge.number),
                        stars: stars, source: .lobby, confidence: min(badge.digitConfidence, badge.leagueConfidence)
                    )
                } else if let rankImage = image.cropping(to: rankRect) {
                    let rankRequest = VNRecognizeTextRequest()
                    rankRequest.recognitionLevel = .accurate
                    rankRequest.usesLanguageCorrection = true
                    rankRequest.recognitionLanguages = ["zh-Hans", "en-US"]
                    if (try? VNImageRequestHandler(cgImage: rankImage, options: [:]).perform([rankRequest])) != nil {
                        let rankObservations = rankRequest.results ?? []
                        let rankLines = rankObservations.compactMap { $0.topCandidates(1).first?.string }
                        var rankCandidateFound = false
                        for observation in rankObservations {
                            guard let text = observation.topCandidates(1).first?.string else { continue }
                            let compact = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard let tier = Int(compact), (1...10).contains(tier),
                                  // 段位数字在裁剪后的 OCR 框里约 0.03～0.10 高；牌表上的法力值/其它小数字约 0.02。
                                  // 放宽到 0.022 并用局部裁剪做亮星/颜色判定，避免大厅徽章偏小时整条被跳过。
                                  observation.boundingBox.height >= 0.022 else { continue }
                            let imgW = CGFloat(rankImage.width), imgH = CGFloat(rankImage.height)
                            let box = observation.boundingBox
                            let bx = box.minX * imgW
                            let byTop = (1 - box.maxY) * imgH
                            let bw = box.width * imgW
                            let bh = box.height * imgH
                            guard bh >= 12, bw >= 5 else { continue }
                            // 只在数字框周围裁一小块（上扩 5.4 个数字高、左右各 3 个、下扩 1.4 个）：
                            // 让亮星搜索 / 联赛颜色采样以数字为尺度，并把大厅金色边框、标题文字排除在外。
                            let lx0 = max(0, floor(bx - bh * 3.0))
                            let lx1 = min(imgW, ceil(bx + bw + bh * 3.0))
                            let ly0 = max(0, floor(byTop - bh * 5.4))
                            let ly1 = min(imgH, ceil(byTop + bh * 1.4))
                            guard lx1 - lx0 > 16, ly1 - ly0 > 16 else { continue }
                            let localRect = CGRect(x: lx0, y: ly0, width: lx1 - lx0, height: ly1 - ly0)
                            guard let localImage = rankImage.cropping(to: localRect) else { continue }
                            let localBox = CGRect(
                                x: (bx - lx0) / localRect.width,
                                y: 1 - ((byTop - ly0) + bh) / localRect.height,
                                width: bw / localRect.width,
                                height: bh / localRect.height
                            )
                            guard let stars = RankStarRecognizer.countFilledStars(
                                image: localImage, digitBox: localBox
                            ) else { continue }
                            // 选牌页的徽章比方角小徽章大很多；数字由 Vision OCR，颜色用同一套联赛分类器。
                            let color = RankMedalRecognizer.leagueForLobby(
                                image: localImage, digitBox: localBox
                            )
                            let colorConfidence = color?.confidence ?? 0
                            let league = colorConfidence >= 0.55
                                ? color?.league
                                : model.rankPositionsByLadder[lobbyLadder.rawValue]?.league
                            guard let league, league != .legend else { continue }
                            let ladder = lobbyLadder
                            let ocrConfidence = Double(observation.topCandidates(1).first?.confidence ?? 0)
                            let confidence = min(ocrConfidence, max(0.55, colorConfidence))
                            guard confidence >= 0.55 else { continue }
                            rankCandidateFound = true
                            let position = RankPosition(league: league, tier: tier)
                            // 统一经过两帧确认 + 置信度门，避免单帧 OCR 抽风直接覆盖段位。
                            model.submitScreenRankObservation(
                                ladder: ladder, position: position, stars: stars,
                                source: .lobby, confidence: confidence
                            )
                            break
                        }
                        if !rankCandidateFound {
                            OCRDiagnostics.recordFailure(
                                kind: "ladder_rank", image: rankImage, ocrLines: rankLines,
                                detail: "选牌页 \(lobbyLadder.title) 未形成段位候选"
                            )
                        }
                    }
                }
            }
            // 套牌编辑器：右侧整套牌列表 + 底部「5/30 卡牌」「完成」。
            let panelRect = CGRect(x: W * 0.66, y: H * 0.04, width: W * 0.27, height: H * 0.92)
            guard let panelImage = image.cropping(to: panelRect) else { return }
            let panelTokens = recognizePanelTokens(image: panelImage)
            if model.isArenaRedraftAwaitingFinalDeck {
                // 竞技场重选完成后要先弃 5 张。此刻 Arena.log 仍是旧牌表，编辑器只可见半截列表；
                // 以 Decks.log 的 Finished Editing Deck 为权威源，期间不让 OCR 覆盖。
                return
            }
            if let editor = DeckEditorOCRParser.parse(tokens: panelTokens) {
                editorMissCount = 0
                model.leaveArenaScreen()
                let deck = Deck(name: editor.name, heroClass: editor.heroClass, cards: editor.cards)
                // 右侧面板裁剪后，标题下的符文槽位置固定；不用 OCR 文本框定位，避免边界抖动造成符文槽忽隐忽现。
                let detected = RuneSlotDetector.detect(
                    image: panelImage, bandTop: 0.075, bandBottom: 0.16
                )
                let runeSlots = stabilizedRuneSlots(detected)
                model.followDeckEditorFromScreen(deck, runeSlots: runeSlots)
                return
            }
            // 单帧 OCR 失败不立刻退出编辑器状态，连续 3 帧后再退出，避免「编辑中」和符文行闪动。
            editorMissCount += 1
            if editorMissCount >= 3 {
                model.leaveDeckEditorScreen()
                clearRuneSlotsStabilizer()
            }
            let arenaMode = lobbyArenaMode
            let hasStart = lobbyHasStart
            if arenaMode {
                // 有开始按钮（套牌已选好）显示最近一次竞技场套牌；选英雄/选牌中或没有套牌就隐藏。
                model.followArenaFromScreen(active: hasStart)
                return
            }
            model.leaveArenaScreen()
            guard !model.collectionDecks.isEmpty else { return }

            // 必须看到「开始」按钮，避免把收藏/编辑界面或其他菜单误认为选牌页。
            guard hasStart else { return }
            let candidates = model.collectionDecks.map(\.name)
            guard let index = DeckSelectionMatch.bestCandidateIndex(ocrLines: lines, candidates: candidates),
                  index < model.collectionDecks.count else { return }
            model.followSelectedDeckFromScreen(model.collectionDecks[index], allowWhileGameActive: true)
        } catch {
            // 权限尚未生效或窗口切换时下一次轮询重试，不刷屏。
            if CGPreflightScreenCaptureAccess(),
               model.deckFollowNotice != ScreenAccessCopy.captureFailedNotice {
                model.deckFollowNotice = ScreenAccessCopy.captureFailedNotice
            }
        }
    }

    /// 符文图标的颜色检测偶尔会因动画/高亮掉 1 枚；只有连续两帧一致才切换，
    /// 单帧识别失败先保留上一次结果，避免图标行来回闪。
    private func stabilizedRuneSlots(_ detected: [RuneKind]?) -> [RuneKind]? {
        if let detected {
            runeSlotsMisses = 0
            if detected == stableRuneSlots { return stableRuneSlots }
            if stableRuneSlots == nil {
                stableRuneSlots = detected
                pendingRuneSlots = nil
                pendingRuneSlotsCount = 0
                return stableRuneSlots
            }
            if detected == pendingRuneSlots {
                pendingRuneSlotsCount += 1
            } else {
                pendingRuneSlots = detected
                pendingRuneSlotsCount = 1
            }
            if pendingRuneSlotsCount >= 2 {
                stableRuneSlots = detected
                pendingRuneSlots = nil
                pendingRuneSlotsCount = 0
            }
            return stableRuneSlots
        }
        runeSlotsMisses += 1
        if runeSlotsMisses >= 3 {
            stableRuneSlots = nil
            pendingRuneSlots = nil
            pendingRuneSlotsCount = 0
        }
        return stableRuneSlots
    }

    private func clearRuneSlotsStabilizer() {
        stableRuneSlots = nil
        pendingRuneSlots = nil
        pendingRuneSlotsCount = 0
        runeSlotsMisses = 0
        editorMissCount = 0
    }

    /// 右侧套牌列表 OCR。坐标转成左上原点、相对裁剪区域的 0...1，用于牌名/张数解析。
    private func recognizePanelTokens(image cropped: CGImage) -> [DeckEditorOCRToken] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.minimumTextHeight = 0.012
        do {
            try VNImageRequestHandler(cgImage: cropped, options: [:]).perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { observation -> DeckEditorOCRToken? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox
            return DeckEditorOCRToken(
                text: candidate.string,
                x: Double(box.origin.x),
                y: Double(1 - box.origin.y - box.height),
                width: Double(box.width),
                height: Double(box.height)
            )
        }
    }
}
