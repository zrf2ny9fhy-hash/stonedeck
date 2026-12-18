import SwiftUI
import AppKit
import EmberstoneCore

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}

enum Palette {
    // Firestone app-window 配色：深茄紫底、紫红描边、金色主强调。
    static let bgTop = Color(hex: 0x1E1024)
    static let bgBottom = Color(hex: 0x0C0710)
    static let card = Color(hex: 0x241629, opacity: 0.94)
    static let cardStroke = Color(hex: 0x3A2440, opacity: 0.9)
    static let strokeStrong = Color(hex: 0x55305A, opacity: 0.9)
    static let accent = Color(hex: 0xD9A441)
    static let accentDeep = Color(hex: 0x9C5A28)
    static let accentSoft = Color(hex: 0xF0CB79)
    static let textPrimary = Color(hex: 0xEFE3EF)
    static let textSecondary = Color(hex: 0xA892AB)
    static let textTertiary = Color(hex: 0x7D6A82)
    static let gold = Color(hex: 0xE8B552)
    static let green = Color(hex: 0x55C18D)
    static let red = Color(hex: 0xFF6B6B)
    static let blue = Color(hex: 0x56A9FF)
    static let purple = Color(hex: 0xC08DE0)
    static let panelTop = Color(hex: 0x27182B, opacity: 0.96)
    static let panelBottom = Color(hex: 0x150B19, opacity: 0.96)
}

/// 悬浮记牌器配色与尺寸：逐项对齐 Firestone 官方 `decktracker-theme`（MOD-1）。
/// 来源（Zero-to-Heroes/firestone，固定提交 0a30f06）：
/// - 颜色 token：`libs/shared/styles/src/lib/styles/decktracker-theme.scss`（--color-1…--color-9、--default-text-color、--on-control-button-background-color、--on-close-button-*）
/// - 尺寸：`decktracker-overlay.component.scss`（:host width 256px）、`decktracker-control-bar.component.scss`（30px、按钮 30×30、hover #303352）、
///   `decktracker-deck-name.component.scss`（30px、1px #9fb6d7 边框）、`decktracker-cards-recap.component.scss`（60×30 格、24×24 计数格）、
///   `deck-zone.component.scss`（分区标题 30px、列表项间距 2px）、`deck-card.component.scss`（行高 26px、费用块 30px、徽章 23×23）。
/// 文档手册把行高/费用块宽度标反（30/26），这里以源码 26px / 30px 为准。
enum TrackerTheme {
    // MARK: Firestone decktracker-theme 颜色 token
    static let color1 = Color(hex: 0x9FB6D7)   // --color-1 主文字 / 边框 / 图标
    static let color2 = Color(hex: 0x767FAF)   // --color-2
    static let color3 = Color(hex: 0x5A5F87)   // --color-3
    static let color4 = Color(hex: 0x303352)   // --color-4 控件 hover 背景
    static let color5 = Color(hex: 0x1F2142)   // --color-5 顶部统计格背景
    static let color6 = Color(hex: 0x101530)   // --color-6
    static let color7 = Color(hex: 0x07081F)   // --color-7 面板 / 条带背景
    static let color9 = Color(hex: 0x12121F)   // --color-9
    static let defaultText = Color(hex: 0xD9C3AB) // --default-text-color 卡名 / 默认正文（暖沙色）
    static let outline = Color(hex: 0x303352)  // --window-outline-color
    static let tooltipBackground = Color(hex: 0x9FB6D7)
    static let tooltipInk = Color(hex: 0x101530)
    static let winGreen = Color(hex: 0x61FF47) // winrate-recap .wins
    static let lossRed = Color(hex: 0xFF4747)  // winrate-recap .losses
    static let rareBlue = Color(hex: 0x357EE3)

    // MARK: 费用方块（deck-card.component.scss .color-mana-cost）
    static let manaTileCommon = Color(hex: 0xBFC1C4)
    static let manaTileRare = Color(hex: 0x357EE3)
    static let manaTileEpic = Color(hex: 0x6D3E92)
    static let manaTileLegendary = Color(hex: 0xAE7014)
    static let manaTileFallback = Color(hex: 0x303352)
    static let badgeBackground = Color(hex: 0x131010)
    static let highlightGold = Color(hex: 0xFFB948).opacity(0.4) // --card-highlight-color-1

    // MARK: 尺寸（Firestone CSS px → macOS pt）
    static let width: CGFloat = 256
    static let controlBarHeight: CGFloat = 30
    static let titleRowHeight: CGFloat = 30
    static let rowHeight: CGFloat = 26
    static let rowGap: CGFloat = 2            // deck-zone .card-list li margin-bottom 2px
    static let rowUnit: CGFloat = 28          // 行高 + 间距
    static let sectionHeight: CGFloat = 30
    static let costTileWidth: CGFloat = 30
    static let badgeSize: CGFloat = 23
    static let panelOpacity: CGFloat = 0.72

    // MARK: 兼容旧引用（全部映射到 Firestone token，不再使用渐变/圆角）
    static let gold = Color(hex: 0xFFB948)
    static let panelTop = color7
    static let panelBottom = color7
    static let titleBarTop = color7
    static let titleBarBottom = color7
    static let sectionTop = color7
    static let sectionBottom = color7
    static let heroBar = color6.opacity(0.88)
    static let statBar = color7.opacity(0.90)
    static let rowBase = color7
    static let rowBaseAlt = color7
    static let rowUnknown = color7
    static let rowLine = color7
    static let border = color1
    static let text = defaultText
    static let textDim = color1
    static let textFaint = color2
    static let badgeFill = badgeBackground
    static let pillFill = color7
}

extension HeroClass {
    var color: Color {
        switch self {
        case .warrior: return Color(hex: 0xC0564A)
        case .shaman: return Color(hex: 0x3D7EDB)
        case .rogue: return Color(hex: 0x7C8698)
        case .paladin: return Color(hex: 0xE8B54D)
        case .hunter: return Color(hex: 0x62A84E)
        case .druid: return Color(hex: 0xD07B3A)
        case .warlock: return Color(hex: 0x9B63D6)
        case .mage: return Color(hex: 0x54A8F2)
        case .priest: return Color(hex: 0xD9DCEA)
        case .demonHunter: return Color(hex: 0x2FB3A8)
        case .deathKnight: return Color(hex: 0x5CAEC4)
        case .neutral: return Color(hex: 0x8E96A8)
        }
    }

    /// 职业徽记使用的单字
    var glyph: String {
        switch self {
        case .warrior: return "战"
        case .shaman: return "萨"
        case .rogue: return "潜"
        case .paladin: return "圣"
        case .hunter: return "猎"
        case .druid: return "德"
        case .warlock: return "术"
        case .mage: return "法"
        case .priest: return "牧"
        case .demonHunter: return "恶"
        case .deathKnight: return "死"
        case .neutral: return "中"
        }
    }
}

func rarityColor(_ rarity: String?) -> Color {
    switch (rarity ?? "").uppercased() {
    case "RARE": return Color(hex: 0x4FA9FF)
    case "EPIC": return Color(hex: 0xB47CFF)
    case "LEGENDARY": return Color(hex: 0xFFA23A)
    case "COMMON", "FREE": return Color(hex: 0xC9D1E0)
    default: return Color(hex: 0x7E8798)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 10) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Color(hex: 0x18202F).opacity(0.96), Color(hex: 0x101623).opacity(0.96)], startPoint: .top, endPoint: .bottom)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Palette.cardStroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
    }
}

/// 主按钮样式：橙红渐变 + 深色文字
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(Color(hex: 0x1B0F04))
            .padding(.horizontal, 13)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Palette.accentSoft, Palette.accent, Palette.accentDeep], startPoint: .top, endPoint: .bottom)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    var prominent: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(prominent ? Palette.textPrimary : Palette.textSecondary)
            .padding(.horizontal, 11)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(prominent ? Color(hex: 0x2A3549) : Color(hex: 0x1C2434))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color(hex: 0x344159).opacity(0.8), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

func formatDateTime(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "MM-dd HH:mm"
    return f.string(from: date)
}

/// 局内事件时间：只显示时分秒，和回合号一起用于回放/回顾定位。
func formatClock(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "HH:mm:ss"
    return f.string(from: date)
}
