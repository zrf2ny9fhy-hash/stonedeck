import AppKit
import CoreGraphics
import Foundation
import EmberstoneCore

/// 复用诊断设置，只有用户启用截图时才写入图片。
@MainActor
enum OCRDiagnostics {
    private static var lastRecorded: [String: Date] = [:]
    static func recordFailure(kind: String, image: CGImage, ocrLines: [String], detail: String = "") {
        let diag = Diagnostics.shared
        guard diag.errors else { return }
        let now = Date()
        if let last = lastRecorded[kind], now.timeIntervalSince(last) < 20 { return }
        lastRecorded[kind] = now
        var event = TraceEvent(.recognition, lines: ocrLines)
        event.note = kind + " · " + detail
        event.display = diag.model?.diagnosticState()
        diag.record(event, image: image)
    }
}
