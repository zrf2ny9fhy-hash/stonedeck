import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit
import Vision
import StoneDeckCore

/// 对局中检测鼠标悬停的手牌/场面卡牌：捕获炉石窗口并 OCR 找当前悬停的大卡牌预览。
/// 由于炉石不把鼠标悬停写进日志，只能用屏幕识别；只匹配记牌器当前我方手牌/场面里已有的卡名，
/// 大字号预览才视为悬停，避免把底部手牌的小字误当成悬停。
@MainActor
final class CardHoverWatcher {
    private struct Candidate {
        let cardID: String
        let name: String
        let normalizedName: String
    }

    private let model: AppModel
    private var timer: Timer?
    private var busy = false
    private var misses = 0

    init(model: AppModel) {
        self.model = model
        let t = Timer(timeInterval: 0.65, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    private func poll() {
        guard !PanelResizeHandleView.interactionActive, model.highlightHoveredCard, !busy else { return }
        guard !model.isDemoRunning, HearthstoneApp.isFrontmost else {
            model.clearHoveredGameCard()
            return
        }
        guard let snap = model.snapshot, snap.phase == .playing else {
            model.clearHoveredGameCard()
            return
        }
        let candidates = makeCandidates(from: snap)
        guard !candidates.isEmpty else {
            model.clearHoveredGameCard()
            return
        }
        if !CGPreflightScreenCaptureAccess() {
            if model.deckFollowNotice != ScreenAccessCopy.permissionNotice {
                model.deckFollowNotice = ScreenAccessCopy.permissionNotice
            }
            return
        }
        busy = true
        Task { @MainActor in
            defer { self.busy = false }
            await self.captureAndDetect(candidates: candidates)
        }
    }

    private func makeCandidates(from snap: GameSnapshot) -> [Candidate] {
        var out: [Candidate] = []
        var seen = Set<String>()
        func add(_ cardID: String, _ name: String) {
            let normalized = DeckSelectionMatch.normalize(name)
            guard normalized.count >= 2, seen.insert(normalized).inserted else { return }
            out.append(Candidate(cardID: cardID, name: name, normalizedName: normalized))
        }
        for item in snap.hand { add(item.cardID, item.name) }
        for minion in snap.localBoard { add(minion.cardID, minion.name) }
        return out
    }

    private func captureAndDetect(candidates: [Candidate]) async {
        let token = model.snapshot?.gameCreatedToken
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let windows = content.windows.filter { w in
                (w.owningApplication?.bundleIdentifier ?? "") == "unity.Blizzard Entertainment.Hearthstone"
                    && w.frame.width > 300 && w.frame.height > 250
            }.sorted { $0.frame.width * $0.frame.height > $1.frame.width * $1.frame.height }
            guard !windows.isEmpty else { clearIfNeeded(); return }

            // 通常是主窗口；如果悬停预览是单独的 500x500 浮窗，主窗口找不到时再试其它炉石窗口。
            for window in windows {
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(window.frame.width)
                cfg.height = Int(window.frame.height)
                cfg.showsCursor = false
                cfg.capturesAudio = false
                if #available(macOS 15.0, *) { cfg.captureMicrophone = false }
                guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) else { continue }
                if model.deckFollowNotice == ScreenAccessCopy.permissionNotice {
                    model.deckFollowNotice = nil
                }
                guard !PanelResizeHandleView.interactionActive else { return }
                let results = try await ScreenAnalysis.shared.read(image)
                guard !PanelResizeHandleView.interactionActive, model.highlightHoveredCard,
                      model.snapshot?.gameCreatedToken == token, model.snapshot?.phase == .playing else { return }
                if let detected = detect(in: image, results: results, candidates: candidates) {
                    model.setHoveredGameCard(cardID: detected.cardID, name: detected.name)
                    misses = 0
                    return
                }
            }
            clearIfNeeded()
        } catch {
            clearIfNeeded()
        }
    }

    private func detect(in image: CGImage, results: [VNRecognizedTextObservation], candidates: [Candidate]) -> Candidate? {
        let H = CGFloat(image.height)
        let minHeight = max(10, H * 0.018)
        var best: (candidate: Candidate, height: CGFloat)?

        for observation in results {
            guard let text = observation.topCandidates(1).first else { continue }
            let height = CGFloat(observation.boundingBox.height) * H
            guard height >= minHeight else { continue }
            guard let candidate = match(text: text.string, candidates: candidates) else { continue }
            if best == nil || height > best!.height {
                best = (candidate, height)
            }
        }
        return best?.candidate
    }

    private func match(text: String, candidates: [Candidate]) -> Candidate? {
        let normalized = DeckSelectionMatch.normalize(text)
        guard normalized.count >= 2 else { return nil }
        if let exact = candidates.first(where: { $0.normalizedName == normalized }) {
            return exact
        }
        // 预览卡名的 OCR 行偶尔会带少量杂字；优先取最长的完整包含匹配。
        let contained = candidates.filter {
            $0.normalizedName.count >= 3 && normalized.contains($0.normalizedName)
        }.max { $0.normalizedName.count < $1.normalizedName.count }
        if let contained { return contained }
        // 大字号卡名通常能 OCR 正确，最后再用编辑距离容忍一个字的误识别。
        let names = candidates.map(\.name)
        if let index = DeckSelectionMatch.bestCandidateIndex(ocrLines: [text], candidates: names),
           index < candidates.count {
            return candidates[index]
        }
        return nil
    }

    private func clearIfNeeded() {
        misses += 1
        if misses >= 2 {
            model.clearHoveredGameCard()
        }
    }
}
