import SwiftUI
import ScreenCaptureKit
import UniformTypeIdentifiers
import Carbon.HIToolbox
import EmberstoneCore

@MainActor
final class Diagnostics: ObservableObject {
    static let shared = Diagnostics()
    @Published var logs = true { didSet { save("logs", logs); rotate() } }
    @Published var errors = true { didSet { save("errors", errors) } }
    @Published var states = true { didSet { save("states", states) } }
    @Published var images = false { didSet { save("images", images); generation += 1 } }
    @Published var days = 7 { didSet { save("days", days); refresh() } }
    @Published var limit = 500 { didSet { save("limit", limit); refresh() } }
    @Published var message = "仅保存在本机"
    @Published var used = 0
    @Published var busy = false
    @Published var shortcut = "⌘⇧D"
    private let store = TraceStore(root: AppPaths.supportDir.appendingPathComponent("Diagnostics-v1"))
    private let queue = DispatchQueue(label: "stonedeck.diagnostics", qos: .utility)
    private var generation = 0
    private var hotKey: EventHotKeyRef?
    var onMarked: (() -> Void)?
    weak var model: AppModel?

    private init() {
        let d = UserDefaults.standard
        logs = d.object(forKey: "trace.logs") as? Bool ?? true
        errors = d.object(forKey: "trace.errors") as? Bool ?? true
        states = d.object(forKey: "trace.states") as? Bool ?? true
        images = d.bool(forKey: "trace.images")
        days = max(1, d.object(forKey: "trace.days") as? Int ?? 7)
        limit = max(50, d.object(forKey: "trace.limit") as? Int ?? 500)
    }
    private func save(_ key: String, _ value: Any) { UserDefaults.standard.set(value, forKey: "trace." + key) }
    private func rotate() { queue.async { [store] in store.rotate() } }

    func start(_ app: AppModel) {
        model = app
        refresh()
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                id.signature == 0x53544447, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            Task { @MainActor in Diagnostics.shared.mark() }
            return noErr
        }, 1, &type, nil, nil)
        if installed != noErr || RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(cmdKey | shiftKey),
            EventHotKeyID(signature: 0x53544447, id: 1), GetApplicationEventTarget(), 0, &hotKey) != noErr {
            shortcut = "快捷键不可用"
        }
    }

    func record(_ input: TraceEvent, image: CGImage? = nil, status: String? = nil) {
        var event = input
        if event.source != .marker && event.source != .recognition {
            guard logs || states else { return }
            if !logs { event.lines = nil; event.accountHi = nil; event.accountLo = nil }
            if !states { event.expected = nil }
        }
        if !states { event.display = nil }
        let payload = event
        let shot = images ? image : nil
        let days = days, bytes = limit * 1_000_000
        queue.async { [store] in
            do {
                let png = shot.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
                try store.append(payload, png: png)
                let size = try store.prune(days: days, limit: bytes)
                DispatchQueue.main.async {
                    self.used = size
                    if let status { self.message = status; self.onMarked?() }
                }
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription } }
        }
    }

    func mark() {
        var event = TraceEvent(.marker)
        event.note = "手动标记 " + AppVersion.display
        event.display = model?.diagnosticState()
        let stamp = Date.now.formatted(date: .omitted, time: .standard)
        let token = generation
        guard images else { record(event, status: stamp + " 已标记"); return }
        Task {
            do {
                guard CGPreflightScreenCaptureAccess() else { throw CocoaError(.fileReadNoPermission) }
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let window = content.windows.filter({
                    $0.owningApplication?.bundleIdentifier == "unity.Blizzard Entertainment.Hearthstone"
                }).max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
                else { throw CocoaError(.fileNoSuchFile) }
                let config = SCStreamConfiguration()
                config.width = Int(window.frame.width); config.height = Int(window.frame.height)
                config.showsCursor = false; config.capturesAudio = false
                let shot = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
                guard token == generation else { return }
                record(event, image: shot, status: stamp + " 已标记并保存游戏截图")
            } catch {
                if token == generation { record(event, status: stamp + " 已标记，未取得游戏截图") }
            }
        }
    }

    func refresh() {
        let days = days, bytes = limit * 1_000_000
        queue.async { [store] in
            do {
                let size = try store.prune(days: days, limit: bytes)
                DispatchQueue.main.async { self.used = size }
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription } }
        }
    }
    private func perform(_ work: @escaping (TraceStore) throws -> String) {
        guard !busy else { return }
        busy = true
        message = "处理中…"
        queue.async { [store] in
            let result: String
            do { result = try work(store) } catch { result = error.localizedDescription }
            DispatchQueue.main.async { self.message = result; self.busy = false; self.refresh() }
        }
    }
    func clear() {
        generation += 1
        perform { store in try store.clear(); return "本版诊断记录已清空" }
    }
    func replay() {
        perform { store in
            let r = try store.run()
            let summary = r.checked == 0 ? "无可比对样本，请开启日志与状态后从开局记录" :
                "比对 \(r.checked) 批 · 差异 \(r.differences) 批"
            return summary + " · 跳过 \(r.skipped) 批 · 标记 \(r.markers) 次" +
                (r.firstDifference.map { "\n" + String($0.prefix(240)) } ?? "")
        }
    }
    func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "stonedeck-诊断-\(Int(Date().timeIntervalSince1970)).zip"
        panel.message = "包含当前保留的所有诊断数据，可能含玩家名、账号标识、套牌和已保存的截图。请保存在本机，分享前先检查。"
        guard panel.runModal() == .OK, let target = panel.url else { return }
        guard !target.standardizedFileURL.path.hasPrefix(store.root.path + "/") else { message = "请选择诊断目录以外的位置"; return }
        perform { store in
            try store.export(to: target)
            return "已导出 " + target.lastPathComponent
        }
    }
}

struct DiagnosticsCard: View {
    @ObservedObject private var diag = Diagnostics.shared
    @State private var confirm = false
    private func setting(_ title: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: binding).labelsHidden().tint(Palette.gold)
        }
    }

    var body: some View {
        CardShell("开发者诊断", icon: "waveform.path.ecg") {
            VStack(alignment: .leading, spacing: 10) {
                setting("记录对局、套牌与竞技场日志", $diag.logs)
                setting("保存识别异常", $diag.errors)
                setting("保存记牌器状态", $diag.states)
                setting("异常或标记时保存游戏截图", $diag.images)
                    .onChange(of: diag.images) { _, enabled in
                        if enabled && !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
                    }
                Text("仅保存在本机。原始日志可能含玩家名和账号。截图需录屏权限。关闭开关不会删除已有记录。")
                    .foregroundStyle(Palette.textSecondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Picker("保留", selection: $diag.days) {
                        ForEach([1,3,7,14,30], id: \.self) { Text("\($0) 天").tag($0) }
                    }
                    Picker("上限", selection: $diag.limit) {
                        ForEach([100,250,500,1000], id: \.self) { Text("\($0) MB").tag($0) }
                    }
                }
                HStack {
                    Button("标记当前错误 · " + diag.shortcut) { diag.mark() }.tint(Palette.gold)
                    Spacer()
                    Text(diag.used == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: Int64(diag.used), countStyle: .file))
                }
                HStack {
                    Button("运行回归测试") { diag.replay() }
                    Button("导出诊断包") { diag.export() }
                    Button("清空记录", role: .destructive) { confirm = true }
                }
                .disabled(diag.busy || diag.used == 0)
                Text(diag.message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Palette.gold)
            }
            .toggleStyle(.switch).controlSize(.small).font(.system(size: 11))
            .foregroundStyle(Palette.textPrimary)
            .alert("清空本版诊断记录？", isPresented: $confirm) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { diag.clear() }
            } message: { Text("将删除本版采集的日志副本、标记与截图。保留原始游戏日志、战绩、回放及已导出的文件。") }
        }
    }
}
