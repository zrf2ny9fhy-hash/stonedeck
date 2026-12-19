import Foundation

/// 屏幕识别相关提示的统一文案（选牌跟随与鼠标悬停联动共用同一个屏幕录制权限）。
enum ScreenAccessCopy {
    static let permissionNotice = "屏幕识别（选牌/组牌跟随 / 鼠标悬停卡牌联动 / 对局段位徽章）需要「屏幕录制」权限（macOS 26 在 系统设置 → 隐私与安全性 → 屏幕与系统音频录制 中显示）。点击下方「授权屏幕录制」或到该页面允许 stonedeck，然后重新打开 App。首次授权后，使用相同签名的更新会保留权限；本 App 不采集麦克风/系统音频。"
    static let captureFailedNotice = "屏幕录制权限尚未生效：请点击下方「授权屏幕录制」或重新打开 stonedeck。如果系统设置里已显示开启但仍提示未授权，请删除旧版 App 后重新安装一次并授权（旧版 ad-hoc 授权会失效）。"
}
