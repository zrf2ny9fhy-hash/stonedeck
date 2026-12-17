import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit
import ImageIO
import UniformTypeIdentifiers
import EmberstoneCore

/// 捕获炉石窗口并读取左下角的段位徽章。
/// 只在内存里处理当前帧，不保存截图、不上传。
@MainActor
enum RankMedalCamera {
    static func captureAndRecognize() async -> RankMedalGuess? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let windows = content.windows.filter { w in
                (w.owningApplication?.bundleIdentifier ?? "") == "unity.Blizzard Entertainment.Hearthstone"
                    && w.frame.width > 800 && w.frame.height > 400
            }
            guard let window = windows.max(by: {
                $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
            }) else {
                if ProcessInfo.processInfo.environment["RANK_DEBUG"] == "1" { print("RANK CAPTURE: no window") }
                return nil
            }

            let filter = SCContentFilter(desktopIndependentWindow: window)
            let cfg = SCStreamConfiguration()
            // 与选牌跟随一致：按窗口点尺寸 2x 输出，徽章数字约 30px 高，足够模板匹配。
            cfg.width = Int(window.frame.width) * 2
            cfg.height = Int(window.frame.height) * 2
            cfg.showsCursor = false
            cfg.capturesAudio = false
            if #available(macOS 15.0, *) {
                cfg.captureMicrophone = false
            }
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            let guess = RankMedalRecognizer.recognize(image: image)
            if ProcessInfo.processInfo.environment["RANK_DEBUG"] == "1" {
                print("RANK CAPTURE win=\(window.frame) img=\(image.width)x\(image.height) guess=\(String(describing: guess))")
                let url = URL(fileURLWithPath: "/tmp/rank_capture_debug.png")
                if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, image, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
            return guess
        } catch {
            if ProcessInfo.processInfo.environment["RANK_DEBUG"] == "1" {
                print("RANK CAPTURE ERR:", error)
            }
            return nil
        }
    }
}

/// 天梯对局开始后自动读取左下角段位徽章：识别成功就更新当前段位（悬浮窗徽章 + 之后的历史记录）。
/// 每局最多尝试几次，失败不猜测，保留用户当前设置；控制台「识别屏幕」按钮可随时重试。
@MainActor
final class RankMedalWatcher {
    private let model: AppModel
    private var timer: Timer?
    private var busy = false
    private var currentToken: String?
    private var finishedToken: String?
    private var attempts = 0
    private var lastAttemptAt: Date?
    private var lastNonce = 0
    private var reportedFailureToken: String?
    private var reportedPermission = false

    init(model: AppModel) {
        self.model = model
        let t = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    private func poll() {
        guard !model.isDemoRunning else { return }
        guard HearthstoneApp.isRunning else { return }
        guard let snap = model.snapshot, snap.phase != .ended,
              RankBracket.isRankedLadder(gameTypeRaw: snap.gameTypeRaw, mode: snap.mode) else { return }
        let token = snap.gameCreatedToken
        guard !token.isEmpty else { return }

        if token != currentToken {
            currentToken = token
            attempts = 0
            lastAttemptAt = nil
            finishedToken = nil
            reportedFailureToken = nil
        }
        // 用户点了「识别屏幕」：清空本局失败计数，立即再试
        if model.rankRescanNonce != lastNonce {
            lastNonce = model.rankRescanNonce
            attempts = 0
            lastAttemptAt = nil
            finishedToken = nil
            reportedFailureToken = nil
        }

        guard finishedToken != token else { return }
        // 用户在本局手动改过段位：尊重手动选择，不再自动覆盖
        guard !model.isManualRankLockedForCurrentGame() else { return }
        if attempts >= 8 {
            if reportedFailureToken != token {
                reportedFailureToken = token
                if model.rankDetectionStatus == nil || model.rankDetectionStatus?.hasPrefix("屏幕识别") == true || model.rankDetectionStatus?.contains("正在识别") == true {
                    model.rankDetectionStatus = "未能自动识别段位徽章，请手动选择当前段位"
                }
            }
            return
        }
        if let last = lastAttemptAt, Date().timeIntervalSince(last) < 1.1 { return }
        guard !busy else { return }

        guard CGPreflightScreenCaptureAccess() else {
            if !reportedPermission {
                reportedPermission = true
                if model.rankDetectionStatus == nil {
                    model.rankDetectionStatus = "自动识别段位需要屏幕录制权限，可手动选择当前段位"
                }
            }
            return
        }
        reportedPermission = false
        busy = true
        lastAttemptAt = Date()
        attempts += 1
        Task { @MainActor in
            defer { self.busy = false }
            guard let guess = await RankMedalCamera.captureAndRecognize() else { return }
            // 置信度不够时不覆盖当前段位，等下一次重试
            guard guess.digitConfidence >= 0.60, guess.leagueConfidence >= 0.60 else { return }
            // 等待截图期间可能已经换局或用户手动设置了段位
            guard token == self.currentToken, !model.isManualRankLockedForCurrentGame() else { return }
            finishedToken = token
            model.applyScreenDetectedRank(guess.position, mode: snap.mode)
        }
    }
}
