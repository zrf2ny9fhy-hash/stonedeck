import AppKit
import SwiftUI
import Combine
import StoneDeckCore

/// 卡牌配图（Firestone 风格的宽幅卡图条）：
/// 按 CardID 从 HearthstoneJSON 的卡图服务下载 256×59 的 tile 缩略图（约 5KB/张），
/// 内存 + 磁盘（`~/Library/Application Support/stonedeck/art/<CardID>.jpg`）两级缓存；
/// 离线或下载失败时静默降级为无图（行内仅显示原有的色条与文字，不报错、不重试）。
@MainActor
final class CardArtStore: ObservableObject {
    static let shared = CardArtStore()

    /// 每载入一张新图自增，行内缩略图据此刷新
    @Published private(set) var revision = 0

    private var memory: [String: NSImage] = [:]
    private var failed: Set<String> = []
    private var inFlight: Set<String> = []
    private var queue: [String] = []
    private var activeLoads = 0
    private let maxConcurrent = 4
    private let artDir: URL
    private let renderDir: URL
    private let session: URLSession

    // 悬停详情用的大图（512×776 PNG）单独一套缓存与队列
    @Published private(set) var renderRevision = 0
    private var renderMemory: [String: NSImage] = [:]
    private var renderFailed: Set<String> = []
    private var renderInFlight: Set<String> = []
    private var renderQueue: [String] = []
    private var renderActive = 0
    private let maxRenderConcurrent = 2

    private init() {
        let dir = AppPaths.supportDir.appendingPathComponent("art", isDirectory: true)
        let rdir = dir.appendingPathComponent("render", isDirectory: true)
        try? FileManager.default.createDirectory(at: rdir, withIntermediateDirectories: true)
        artDir = dir
        renderDir = rdir
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 12
        cfg.timeoutIntervalForResource = 20
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.urlCache = nil
        session = URLSession(configuration: cfg)
    }

    // MARK: - Public API

    func image(for cardID: String) -> NSImage? { memory[cardID] }

    /// 请求一张卡图：内存命中直接返回；否则尝试磁盘缓存，再不行排队下载。
    func request(_ cardID: String) {
        guard Self.isValidID(cardID), memory[cardID] == nil, !failed.contains(cardID), !inFlight.contains(cardID) else { return }
        if let cached = loadFromDisk(cardID) {
            memory[cardID] = cached
            revision &+= 1
            return
        }
        inFlight.insert(cardID)
        queue.append(cardID)
        pump()
    }

    /// 预取一批卡图（去重；已缓存/已失败/下载中的自动跳过）。
    func prefetch(_ cardIDs: [String]) {
        var seen = Set<String>()
        for id in cardIDs where seen.insert(id).inserted {
            request(id)
        }
    }

    /// 预取并同步等待全部落定（成功或失败），供离屏渲染等同步场景使用；超时保护避免离线时卡住。
    func prefetchAndWait(_ cardIDs: [String], timeout: TimeInterval = 25) {
        prefetch(cardIDs)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cardIDs.allSatisfy({ Self.isValidID($0) ? (memory[$0] != nil || failed.contains($0)) : true }) { break }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
    }

    // MARK: - IDs / cache paths

    /// 快照里所有会出现在悬浮窗行里的卡牌 ID（牌库/生成/已抽到/手牌/对手已知手牌/对手已打出/奥秘/双方场面）。
    nonisolated static func cardIDs(in snap: GameSnapshot) -> [String] {
        var ids: [String] = []
        ids.append(contentsOf: snap.remainingDeck.map(\.cardID))
        ids.append(contentsOf: snap.generatedInDeck.map(\.cardID))
        ids.append(contentsOf: snap.drawnCards.map(\.cardID))
        ids.append(contentsOf: snap.hand.map(\.cardID))
        ids.append(contentsOf: snap.opponentKnownHand.map(\.cardID))
        ids.append(contentsOf: snap.opponentPlayed.map(\.cardID))
        ids.append(contentsOf: snap.opponentSecrets.map(\.cardID))
        ids.append(contentsOf: snap.localBoard.map(\.cardID))
        ids.append(contentsOf: snap.opponentBoard.map(\.cardID))
        ids.append(contentsOf: snap.opponentKnownDeck.map(\.cardID))
        ids.append(contentsOf: (snap.opponentPlanProgress?.remainingStacks ?? []).map(\.cardID))
        ids.append(contentsOf: snap.startOfGameEffects.compactMap(\.cardID))
        ids.append(contentsOf: snap.globalEffects.map(\.cardID))
        ids.append(contentsOf: snap.copyEvents.map(\.cardID))
        ids.append(contentsOf: snap.copyEvents.compactMap(\.creatorCardID))
        return ids
    }

    static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-" }
    }

    /// 服务端对部分系列前缀（如 `CORE_`）不认时，退回不带前缀的原始卡牌 ID 再试一次。
    static func candidateIDs(for cardID: String) -> [String] {
        var out = [cardID]
        let upper = cardID.uppercased()
        for prefix in ["CORE_", "VAN_", "WON_", "WONDERS_", "LEGACY_"] where upper.hasPrefix(prefix) {
            let stripped = String(cardID.dropFirst(prefix.count))
            if !stripped.isEmpty, !out.contains(stripped) { out.append(stripped) }
        }
        return out
    }

    private func diskURL(for cardID: String) -> URL {
        artDir.appendingPathComponent("\(cardID).jpg")
    }

    private func loadFromDisk(_ cardID: String) -> NSImage? {
        let url = diskURL(for: cardID)
        guard let data = try? Data(contentsOf: url), !data.isEmpty, let image = NSImage(data: data), image.isValid else { return nil }
        return image
    }

    // MARK: - Full card renders（卡牌详情大图）

    static let renderSize = NSSize(width: 512, height: 776)

    func renderImage(for cardID: String) -> NSImage? { renderMemory[cardID] }

    /// 请求一张完整卡牌大图（悬停卡牌详情用）：内存 → 磁盘缓存 → 下载。
    func requestRender(_ cardID: String) {
        guard Self.isValidID(cardID), renderMemory[cardID] == nil, !renderFailed.contains(cardID), !renderInFlight.contains(cardID) else { return }
        if let cached = loadRenderFromDisk(cardID) {
            renderMemory[cardID] = cached
            renderRevision &+= 1
            return
        }
        renderInFlight.insert(cardID)
        renderQueue.append(cardID)
        pumpRender()
    }

    /// 预取并等待大图落定（离屏渲染预览用）
    func prefetchRendersAndWait(_ cardIDs: [String], timeout: TimeInterval = 45) {
        for id in cardIDs { requestRender(id) }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cardIDs.allSatisfy({ !Self.isValidID($0) || renderMemory[$0] != nil || renderFailed.contains($0) }) { break }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
    }

    private func renderDiskURL(for cardID: String) -> URL {
        renderDir.appendingPathComponent("\(cardID).png")
    }

    private func loadRenderFromDisk(_ cardID: String) -> NSImage? {
        let url = renderDiskURL(for: cardID)
        guard let data = try? Data(contentsOf: url), !data.isEmpty, let image = NSImage(data: data), image.isValid else { return nil }
        return image
    }

    private func pumpRender() {
        while renderActive < maxRenderConcurrent, !renderQueue.isEmpty {
            let id = renderQueue.removeFirst()
            renderActive += 1
            Task { [weak self] in
                await self?.loadRender(id)
            }
        }
    }

    private func loadRender(_ cardID: String) async {
        defer {
            renderActive -= 1
            renderInFlight.remove(cardID)
            pumpRender()
        }
        // 酒馆战棋卡牌不在 `v1/render/latest` 的卡池里（404），HearthstoneJSON 另有
        // `v1/bgs/latest` 的战棋卡面（普通/金色随从与酒馆法术都有）。
        var urls: [URL] = []
        for candidate in Self.candidateIDs(for: cardID) {
            if let url = URL(string: "https://art.hearthstonejson.com/v1/render/latest/zhCN/512x/\(candidate).png") {
                urls.append(url)
            }
        }
        for candidate in Self.candidateIDs(for: cardID) {
            if let url = URL(string: "https://art.hearthstonejson.com/v1/bgs/latest/zhCN/512x/\(candidate).png") {
                urls.append(url)
            }
        }
        for url in urls {
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty,
                      let image = NSImage(data: data), image.isValid else { continue }
                try? data.write(to: renderDiskURL(for: cardID), options: .atomic)
                renderMemory[cardID] = image
                renderRevision &+= 1
                return
            } catch {
                if error is URLError { break }
            }
        }
        renderFailed.insert(cardID)
    }

    // MARK: - Loading

    private func pump() {
        while activeLoads < maxConcurrent, !queue.isEmpty {
            let id = queue.removeFirst()
            activeLoads += 1
            Task { [weak self] in
                await self?.load(id)
            }
        }
    }

    private func load(_ cardID: String) async {
        defer {
            activeLoads -= 1
            inFlight.remove(cardID)
            pump()
        }
        for candidate in Self.candidateIDs(for: cardID) {
            guard let url = URL(string: "https://art.hearthstonejson.com/v1/tiles/\(candidate).jpg") else { continue }
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty,
                      let image = NSImage(data: data), image.isValid else { continue }
                try? data.write(to: diskURL(for: cardID), options: .atomic)
                memory[cardID] = image
                revision &+= 1
                return
            } catch {
                // 网络不可用 / 超时：所有候选都会失败，直接放弃并记住，后续不再重试
                if error is URLError { break }
            }
        }
        failed.insert(cardID)
    }
}

/// 行内卡图缩略图：图片未就绪时什么都不画（透明），加载完成后淡入。
struct CardArtThumb: View {
    let cardID: String
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.medium)
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .onAppear {
            if image == nil { image = CardArtStore.shared.image(for: cardID) }
            CardArtStore.shared.request(cardID)
        }
        .onReceive(CardArtStore.shared.$revision) { _ in
            if image == nil, let loaded = CardArtStore.shared.image(for: cardID) {
                withAnimation(.easeOut(duration: 0.16)) { image = loaded }
            }
        }
    }
}
