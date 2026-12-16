import Foundation

/// 屏幕识别相关提示的统一文案（选牌跟随与鼠标悬停联动共用同一个屏幕录制权限）。
enum ScreenAccessCopy {
    static let permissionNotice = "屏幕识别（选牌跟随 / 鼠标悬停卡牌联动）需要屏幕录制权限：点击下方「授权屏幕录制」，或到 系统设置 → 隐私与安全性 → 屏幕录制 中允许 stonedeck，然后重新打开 App。"
    static let captureFailedNotice = "屏幕录制权限尚未生效：请点击下方「授权屏幕录制」或重新打开 stonedeck。"
}
