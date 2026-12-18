import Foundation

/// 界面中显示的版本号统一从 App 的 Info.plist 读取，避免升级时各处硬编码不一致。
enum AppVersion {
    static let short: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !value.isEmpty {
            return value
        }
        return "2.0.28"
    }()

    static let display = "v\(short)"
    static let title = "stonedeck v\(short)"
}
