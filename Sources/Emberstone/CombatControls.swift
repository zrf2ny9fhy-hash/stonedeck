import SwiftUI
import EmberstoneCore

struct CombatNavigation: View {
    @Binding var selection: TrackerFocus
    let secrets: Int
    @State private var hover: TrackerFocus?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TrackerFocus.allCases, id: \.self) { tab in
                let selected = selection == tab
                let label = tab == .log && secrets > 0 ? "奥秘" : tab.rawValue
                Button { selection = selected ? .all : tab } label: {
                    Text(label)
                        .font(.system(size: 10.5, weight: selected ? .bold : .medium))
                        .foregroundStyle(selected || hover == tab || (tab == .log && secrets > 0) ? Palette.gold : TrackerTheme.textDim)
                        .frame(maxWidth: .infinity).frame(height: 25)
                        .background(Palette.gold.opacity(selected ? 0.13 : hover == tab ? 0.07 : 0))
                        .overlay(alignment: .bottom) {
                            if selected { Rectangle().fill(Palette.gold).frame(height: 2) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .onHover { over in
                    if over { hover = tab } else if hover == tab { hover = nil }
                }
                .help(selected && tab != .all ? "再次点击查看全部" : "查看" + label)
            }
        }
        .background(Color(hex: 0x101421))
    }
}

struct CombatRecordSummary: View {
    let stats: DeckWinStats
    @Binding var expanded: Bool
    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "chart.bar.fill").foregroundStyle(Palette.gold)
                Text("套牌胜率")
                Text(stats.winRateText).foregroundStyle(Palette.gold)
                Spacer(minLength: 2)
                Text("\(stats.wins)胜  \(stats.losses)负")
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 8))
            }
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(TrackerTheme.textDim)
            .padding(.horizontal, 8).frame(height: 21)
            .background(Color(hex: 0x151927)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(expanded ? "收起战绩" : "查看套牌战绩与本局对阵胜率")
    }
}

struct ManaFilter: View {
    let counts: [Int:Int]
    @Binding var selection: Int?
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0...7, id: \.self) { cost in
                let count = counts[cost] ?? 0
                let active = selection == cost
                let color = active ? Palette.gold : Color(hex: 0x79BBFF)
                Button { selection = active ? nil : cost } label: {
                    VStack(spacing: 1) {
                        Text(count == 0 ? " " : String(count)).foregroundStyle(TrackerTheme.text)
                        ZStack(alignment: .bottom) {
                            Rectangle().fill(Color.white.opacity(0.04))
                            Rectangle().fill(color).frame(height: 13 * CGFloat(count) / CGFloat(max(1, counts.values.max() ?? 1)))
                        }.frame(height: 13)
                        Text(cost == 7 ? "7+" : String(cost)).foregroundStyle(color)
                    }
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity).padding(.vertical, 2)
                    .background(color.opacity(active ? 0.2 : 0.04))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(count == 0 && !active)
                .help(active ? "清除费用筛选" : "已知牌中有 \(count) 张\(cost == 7 ? "7 费及以上" : "\(cost) 费")卡牌")
            }
        }.padding(.horizontal, 5).padding(.vertical, 3)
    }
}
