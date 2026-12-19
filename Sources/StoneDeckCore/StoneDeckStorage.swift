import Foundation

/// 升级时继续使用已有目录，避免战绩、回放与卡库分散到两处。
public enum StoneDeckStorage {
    public static let directory: URL = {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let url = resolve(in: base)
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func resolve(in base: URL) -> URL {
        let legacy = base.appendingPathComponent("Emberstone", isDirectory: true)
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: legacy.path, isDirectory: &directory), directory.boolValue {
            return legacy
        }
        return base.appendingPathComponent("stonedeck", isDirectory: true)
    }
}
