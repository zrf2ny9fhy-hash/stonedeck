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
    private var permissionRequested = false

    private static let permissionNotice = "自动跟随选牌需要屏幕录制权限：请在 系统设置 → 隐私与安全性 → 屏幕录制 中允许 stonedeck，然后重新打开 App。"
    private static let captureFailedNotice = "屏幕录制权限尚未生效：请重新打开 stonedeck，或先在系统设置里授权。"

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
        guard model.snapshot == nil || model.snapshot?.phase == .ended else { return }
        guard HearthstoneApp.isRunning else { return }
        let front = NSWorkspace.shared.frontmostApplication
        let ourOwnFront = NSApp.isActive || front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        guard HearthstoneApp.isFrontmost || ourOwnFront else { return }
        guard !model.collectionDecks.isEmpty else { return }

        if !CGPreflightScreenCaptureAccess() {
            if !permissionRequested {
                permissionRequested = true
                _ = CGRequestScreenCaptureAccess()
                model.deckFollowNotice = Self.permissionNotice
            }
            return
        }
        if model.deckFollowNotice?.hasPrefix("自动跟随选牌") == true
            || model.deckFollowNotice?.hasPrefix("屏幕录制") == true {
            model.deckFollowNotice = nil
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
            cfg.width = Int(window.frame.width)
            cfg.height = Int(window.frame.height)
            cfg.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)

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
            // 必须看到「开始」按钮，避免把收藏/编辑界面或其他菜单误认为选牌页。
            guard lines.contains(where: { DeckSelectionMatch.normalize($0).contains("开始") }) else { return }
            let candidates = model.collectionDecks.map(\.name)
            guard let index = DeckSelectionMatch.bestCandidateIndex(ocrLines: lines, candidates: candidates),
                  index < model.collectionDecks.count else { return }
            model.followSelectedDeckFromScreen(model.collectionDecks[index])
        } catch {
            // 权限尚未生效或窗口切换时下一次轮询重试，不刷屏。
            if CGPreflightScreenCaptureAccess() {
                model.deckFollowNotice = Self.captureFailedNotice
            }
        }
    }
}
