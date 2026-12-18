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

/// 悬浮记牌器配色：参照 Firestone 局内覆盖层——深蓝黑半透明面板、窄行、方形费用宝石、浅灰分节标题条。
enum TrackerTheme {
    static let width: CGFloat = 236
    static let rowHeight: CGFloat = 23
    static let rowUnit: CGFloat = 24          // 行高 + 1px 分隔线
    static let sectionHeight: CGFloat = 23

    static let gold = Color(hex: 0xFFB948)
    static let panelTop = Color(hex: 0x101530).opacity(0.94)
    static let panelBottom = Color(hex: 0x07081F).opacity(0.94)
    static let titleBarTop = Color(hex: 0x232B4A)
    static let titleBarBottom = Color(hex: 0x1A223D)
    static let sectionTop = Color(hex: 0x364159)
    static let sectionBottom = Color(hex: 0x29334A)
    static let heroBar = Color(hex: 0x131931).opacity(0.92)
    static let statBar = Color(hex: 0x0C1027).opacity(0.9)
    static let rowBase = Color(hex: 0x202844)
    static let rowBaseAlt = Color(hex: 0x1A213B)
    static let rowUnknown = Color(hex: 0x242D49)
    static let rowLine = Color(hex: 0x0A0E16).opacity(0.9)
    static let border = Color(hex: 0x44536F).opacity(0.65)
    static let text = Color(hex: 0xF4F6FB)
    static let textDim = Color(hex: 0xBCC6D8)
    static let textFaint = Color(hex: 0xA1ACC4)
    static let badgeFill = Color(hex: 0x3A4459)
    static let pillFill = Color(hex: 0x0E131E).opacity(0.6)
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
