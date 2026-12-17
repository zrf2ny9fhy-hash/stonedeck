import Foundation

/// 随包资源（cards_zhCN.json / archetypes_zhCN.json）的查找：
/// 既支持 SwiftPM 的 `swift run`（资源包在可执行文件旁边），也支持打包成 `.app` 后
/// 资源包放在 `Contents/Resources/stonedeck_EmberstoneCore.bundle` 的情况，
/// 避免在别的机器上因为找不到 SwiftPM 生成的 `Bundle.module` 路径而崩溃。
public enum BundledResource {
    private static let bundleNames = [
        "stonedeck_EmberstoneCore.bundle",
        "Emberstone_EmberstoneCore.bundle",
    ]

    public static func url(forResource name: String, withExtension ext: String) -> URL? {
        var searchDirs: [URL] = []
        if let resourceURL = Bundle.main.resourceURL { searchDirs.append(resourceURL) }
        searchDirs.append(Bundle.main.bundleURL)

        let fm = FileManager.default
        for dir in searchDirs {
            for bundleName in bundleNames {
                let bundleDir = dir.appendingPathComponent(bundleName, isDirectory: true)
                let direct = bundleDir.appendingPathComponent("\(name).\(ext)")
                if fm.fileExists(atPath: direct.path) { return direct }
                if let bundle = Bundle(url: bundleDir),
                   let url = bundle.url(forResource: name, withExtension: ext) {
                    return url
                }
            }
            let flat = dir.appendingPathComponent("\(name).\(ext)")
            if fm.fileExists(atPath: flat.path) { return flat }
        }
        if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
        return nil
    }
}
