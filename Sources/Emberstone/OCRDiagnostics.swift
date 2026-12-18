import AppKit
import CoreGraphics
import Foundation

/// 屏幕识别失败时把「当时的截图（多为裁剪区，对局内失败为窗口截图）+ OCR 文本 +
/// 候选信息」留在本机，供后续回放、扩充回归样本。不上传；每种类型最多 8 份，
/// 并限制 20 秒内只写一次。
@MainActor
enum OCRDiagnostics {
    static let directoryURL: URL = AppPaths.supportDir
        .appendingPathComponent("ocr_diagnostics", isDirectory: true)
    private static var lastRecorded: [String: Date] = [:]
    private static let retentionPerKind = 8

    static func recordFailure(
        kind: String, image: CGImage, ocrLines: [String], detail: String = ""
    ) {
        let now = Date()
        if let last = lastRecorded[kind], now.timeIntervalSince(last) < 20 { return }
        lastRecorded[kind] = now
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
            let stem = "\(kind)_\(formatter.string(from: now))"
            if let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try data.write(to: directoryURL.appendingPathComponent(stem + ".png"))
            }
            let record: [String: Any] = [
                "kind": kind,
                "timestamp": ISO8601DateFormatter().string(from: now),
                "detail": detail,
                "ocrLines": ocrLines,
            ]
            if JSONSerialization.isValidJSONObject(record),
               let json = try? JSONSerialization.data(withJSONObject: record, options: [.prettyPrinted]) {
                try json.write(to: directoryURL.appendingPathComponent(stem + ".json"))
            }
            prune(kind: kind)
        } catch {
            // 诊断写入失败不能影响识别；下一轮继续正常工作。
        }
    }

    private static func prune(kind: String) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let shots = files.filter { $0.lastPathComponent.hasPrefix(kind + "_") && $0.pathExtension == "png" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
        for old in shots.dropFirst(retentionPerKind) {
            try? fm.removeItem(at: old)
            try? fm.removeItem(at: old.deletingPathExtension().appendingPathExtension("json"))
        }
    }
}
