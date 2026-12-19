import Vision
import StoneDeckCore

/// 多个轮询器共享串行识别队列。只处理截图，不跨线程访问窗口或 AppModel。
actor ScreenAnalysis {
    static let shared = ScreenAnalysis()

    func read(_ image: CGImage, editor: Bool = false) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = !editor
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        if editor { request.minimumTextHeight = 0.012 }
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return request.results ?? []
    }

    func lines(_ image: CGImage) throws -> [String] {
        try read(image).compactMap { $0.topCandidates(1).first?.string }
    }

    func lobby(_ image: CGImage) -> RankMedalRecognizer.Result? {
        RankMedalRecognizer.recognizeLobby(image: image)
    }

    func medal(_ image: CGImage) -> RankMedalGuess? {
        RankMedalRecognizer.recognize(image: image)
    }

    func settlement(_ image: CGImage) -> PostGameRankOCR.Result? {
        PostGameRankOCR.recognize(image: image)
    }
}
