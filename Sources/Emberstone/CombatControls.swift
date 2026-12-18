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

struct OpponentHandStrip: View {
    let slots: [HandSlot]
    let turn: Int
    @State private var pinned: Int?
    @State private var hovered: Int?

    private func description(_ slot: HandSlot) -> String {
        let name = slot.knownName ?? "未公开"
        guard let t = slot.entered else { return name + " · 入手时间未知" }
        return name + " · " + (t == 0 ? "起手保留" : TrackerFocus.roundLabel(t) + "入手")
    }

    var body: some View {
        let ordered = slots.map(\.position) == Array(1...max(1, slots.count))
        let selected = slots.first { $0.id == (hovered ?? pinned) }
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack.fill").foregroundStyle(Palette.blue)
                Text(selected.map(description) ?? (ordered ? "入手回合" : "入手回合 · 位置未确认"))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 1)
                if selected == nil { Text("起 · 起手").foregroundStyle(TrackerTheme.textFaint) }
            }.font(.system(size: 10, weight: .medium)).foregroundStyle(TrackerTheme.textDim)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 8), spacing: 2), count: min(10, max(1, slots.count))), spacing: 3) {
                ForEach(slots) { slot in
                    let color = slot.knownName != nil ? Palette.gold : slot.entered == turn && turn > 0 ? Palette.green : Color(hex: 0x93B9F2)
                    let active = slot.id == selected?.id
                    Button { pinned = pinned == slot.id ? nil : slot.id } label: {
                        Text(slot.label)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.65).lineLimit(1)
                            .foregroundStyle(active ? Color.black : color)
                            .frame(maxWidth: .infinity).frame(height: 21)
                            .background(RoundedRectangle(cornerRadius: 4).fill(color.opacity(active ? 1 : 0.12)))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.46), lineWidth: 0.7))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(description(slot))
                    .help(description(slot) + " · 点击固定或取消")
                    .onHover { inside in
                        if inside { hovered = slot.id } else if hovered == slot.id { hovered = nil }
                    }
                }
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 6)
        .background(Color(hex: 0x101828))
    }
}

struct CombatClockDetails: View {
    let snapshot: GameSnapshot
    let date: Date

    private func duration(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        return String(format: "%d:%02d", n / 60, n % 60)
    }

    var body: some View {
        let clock = snapshot.actionClock
        let now = date.timeIntervalSince(Calendar.current.startOfDay(for: date))
        let ours = clock.seconds(for: snapshot.local.id, now: now)
        let theirs = clock.seconds(for: snapshot.opponent.id, now: now)
        let share = ours + theirs > 0 ? ours / (ours + theirs) : 0.5
        VStack(spacing: 8) {
            HStack {
                Text("累计行动时间")
                Spacer()
                if let start = snapshot.gameStartedAt, (0..<86400).contains(date.timeIntervalSince(start)) {
                    Text("全局 " + duration(date.timeIntervalSince(start))).foregroundStyle(TrackerTheme.textDim)
                }
            }
            HStack {
                Text("我方 " + duration(ours)).foregroundStyle(Palette.green)
                Spacer()
                Text(duration(theirs) + " 对手").foregroundStyle(Color(hex: 0xFFA08C))
            }.font(.system(size: 12, weight: .bold, design: .rounded))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Color(hex: 0xFFA08C)
                    Palette.green.frame(width: proxy.size.width * share)
                }
            }.frame(height: 4).clipShape(Capsule())
        }
        .font(.system(size: 10, weight: .medium)).monospacedDigit()
        .foregroundStyle(TrackerTheme.text)
        .padding(10).frame(width: 202).background(Color(hex: 0x101828))
    }
}
