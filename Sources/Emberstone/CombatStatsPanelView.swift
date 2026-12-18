import SwiftUI
import EmberstoneCore

enum CombatStatsPanelMetrics {
    static let width: CGFloat = 300
    static let height: CGFloat = 380
    /// 最小化时只保留标题栏的高度。
    static let collapsedHeight: CGFloat = 28
}

/// T08 战斗统计独立小部件：独立计时 + 双方计数器并列 + 对手奥秘候选。
/// 与全局效果面板同属「可选独立小浮窗」，可拖动、可最小化、可单独开关。
struct CombatStatsPanelView: View {
    @ObservedObject var model: AppModel
    @State private var closeHovering = false
    @State private var minimizeHovering = false
    @State private var tick = Date()

    private var snapshot: GameSnapshot? { model.snapshot }

    var body: some View {
        VStack(spacing: 0) {
            header
            if !model.combatStatsPanelMinimized {
                if let snap = snapshot {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            clockSection(snap)
                            counterSection(snap)
                            secretSection(snap)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                    }
                } else {
                    emptyState(title: "等待对局开始…", detail: "开始对局后，这里会并列显示双方计时、法力/生命峰值、疲劳/尸体/法强等计数器，以及对手未揭晓的奥秘候选。")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(TrackerPanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), Color.white.opacity(0.05), Color.white.opacity(0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .environment(\.colorScheme, .dark)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            tick = Date()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
            Text("战斗统计")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(TrackerTheme.text)
            Spacer()
            Button {
                model.combatStatsPanelMinimized.toggle()
            } label: {
                Image(systemName: model.combatStatsPanelMinimized ? "plus" : "minus")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(minimizeHovering ? Palette.accentSoft : TrackerTheme.textDim)
                    .frame(width: 18, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.06)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { minimizeHovering = $0 }
            .help(model.combatStatsPanelMinimized ? "展开战斗统计" : "最小化战斗统计")
            Button {
                model.showCombatStatsPanel = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(closeHovering ? Palette.red : TrackerTheme.textDim)
                    .frame(width: 18, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.06)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { closeHovering = $0 }
            .help("隐藏战斗统计")
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
            LinearGradient(
                colors: [TrackerTheme.titleBarTop, TrackerTheme.titleBarBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    // MARK: - 计时

    private func clockSection(_ snap: GameSnapshot) -> some View {
        let clock = snap.actionClock
        let now = tick.timeIntervalSince(Calendar.current.startOfDay(for: tick))
        let ours = clock.seconds(for: snap.local.id, now: now)
        let theirs = clock.seconds(for: snap.opponent.id, now: now)
        let share = ours + theirs > 0 ? ours / (ours + theirs) : 0.5
        return VStack(alignment: .leading, spacing: 5) {
            sectionTitle("计时", icon: "timer")
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("我方").font(.system(size: 9, weight: .semibold)).foregroundStyle(TrackerTheme.textFaint)
                    Text(duration(ours))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(TrackerTheme.winGreen)
                }
                Spacer()
                if let start = snap.gameStartedAt, (0..<86400).contains(tick.timeIntervalSince(start)) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("全局").font(.system(size: 9, weight: .semibold)).foregroundStyle(TrackerTheme.textFaint)
                        Text(duration(tick.timeIntervalSince(start)))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(TrackerTheme.textDim)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("对手").font(.system(size: 9, weight: .semibold)).foregroundStyle(TrackerTheme.textFaint)
                    Text(duration(theirs))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(hex: 0xFFA08C))
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Color(hex: 0xFFA08C)
                    TrackerTheme.winGreen.frame(width: proxy.size.width * share)
                }
            }
            .frame(height: 4)
            .clipShape(Capsule())
        }
    }

    // MARK: - 双方计数器

    private func counterSection(_ snap: GameSnapshot) -> some View {
        let localRows = counterRows(for: snap.localCounters, peaks: snap.localPeaks)
        let oppRows = counterRows(for: snap.opponentCounters, peaks: snap.opponentPeaks)
        let hasAny = !localRows.isEmpty || !oppRows.isEmpty
        return VStack(alignment: .leading, spacing: 5) {
            sectionTitle("计数器", icon: "gauge.with.dots.needle.50percent", count: localRows.count + oppRows.count)
            if !hasAny {
                Text("本局暂无双方计数器")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(TrackerTheme.textFaint)
                    .padding(.vertical, 2)
            } else {
                // 并列表头
                HStack {
                    Text("我方").frame(maxWidth: .infinity, alignment: .leading)
                    Text("对手").frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(TrackerTheme.textFaint)
                .padding(.horizontal, 4)
                let maxRows = max(localRows.count, oppRows.count)
                VStack(spacing: 3) {
                    ForEach(0..<maxRows, id: \.self) { i in
                        HStack(spacing: 6) {
                            counterCell(localRows[safe: i])
                            counterCell(oppRows[safe: i])
                        }
                    }
                }
            }
        }
    }

    /// 计数器行的显示项：法力峰/生命峰 + 各计数项。空则显示占位「—」。
    private func counterRows(for counters: [CounterInfo], peaks: PlayerPeaks) -> [(id: String, text: String, tint: Color)] {
        var out: [(String, String, Color)] = []
        if peaks.peakMana > 0 {
            out.append(("peakMana", "法力峰 \(peaks.peakMana)", Color(hex: 0x62B8FF)))
        }
        if peaks.peakHealth > 0 {
            out.append(("peakHealth", "生命峰 \(peaks.peakHealth)", TrackerTheme.winGreen))
        }
        for counter in counters where counter.id != "boardAttack" {
            out.append((counter.id, counter.text, tint(for: counter.id)))
        }
        return out
    }

    private func counterCell(_ row: (id: String, text: String, tint: Color)?) -> some View {
        Group {
            if let row {
                Text(row.text)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(row.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("—")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(TrackerTheme.textFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: row == nil ? .leading : .leading)
        .padding(.horizontal, 6)
        .frame(height: 19)
        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private func tint(for id: String) -> Color {
        switch id {
        case "fatigue": return Color(hex: 0xFF8B7A)
        case "corpses": return Color(hex: 0xB99CFF)
        case "spellpower": return Color(hex: 0x62B8FF)
        case "excavate": return TrackerTheme.gold
        case "boardAttack": return Color(hex: 0xE8B356)
        case let id where id.hasPrefix("school-"): return Color(hex: 0xB99CFF)
        case let id where id.hasPrefix("quest-"): return TrackerTheme.gold
        default: return TrackerTheme.textDim
        }
    }

    // MARK: - 奥秘候选

    private func secretSection(_ snap: GameSnapshot) -> some View {
        let manual = SecretHelper.manuallyExcluding(snap.secretCandidates, cardIDs: model.manuallyExcludedSecretCardIDs)
        let activeSecrets = snap.opponentSecrets.filter(\.isActive)
        let possible = manual.filter { !$0.isExcluded }
        let excluded = manual.filter(\.isExcluded)
        return VStack(alignment: .leading, spacing: 5) {
            sectionTitle("奥秘候选", icon: "questionmark.circle", count: possible.count)
            if snap.secretCandidates.isEmpty {
                Text(activeSecrets.isEmpty ? "对手暂无未揭晓的奥秘" : "对手已揭晓 \(activeSecrets.count) 个奥秘")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(TrackerTheme.textFaint)
                    .padding(.vertical, 2)
            } else {
                if possible.isEmpty {
                    Text("候选已全部排除")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(TrackerTheme.textFaint)
                        .padding(.vertical, 2)
                } else {
                    VStack(spacing: 3) {
                        ForEach(possible) { c in
                            secretRow(c, excluded: false)
                        }
                    }
                }
                if !excluded.isEmpty {
                    Text("已排除 \(excluded.count)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(TrackerTheme.textFaint)
                        .padding(.top, 2)
                    VStack(spacing: 3) {
                        ForEach(excluded) { c in
                            secretRow(c, excluded: true)
                        }
                    }
                }
            }
        }
    }

    private func secretRow(_ c: SecretCandidate, excluded: Bool) -> some View {
        Button {
            let id = c.cardID
            if model.manuallyExcludedSecretCardIDs.contains(id) {
                model.manuallyExcludedSecretCardIDs.remove(id)
            } else {
                model.manuallyExcludedSecretCardIDs.insert(id)
            }
        } label: {
            HStack(spacing: 5) {
                Text("\(c.cost)")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(TrackerTheme.gold)
                    .frame(width: 14, height: 14)
                    .background(Circle().fill(TrackerTheme.gold.opacity(0.16)))
                Text(c.name)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(excluded ? TrackerTheme.textFaint : TrackerTheme.text)
                    .strikethrough(excluded)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if let reason = c.reason {
                    Text(reason)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(TrackerTheme.textFaint)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 21)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(excluded ? Color.white.opacity(0.02) : TrackerTheme.gold.opacity(0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(excluded ? "点击恢复此候选" : "点击标记为已排除（只是候选，不是确定答案）")
    }

    // MARK: - 通用

    private func duration(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        return String(format: "%d:%02d", n / 60, n % 60)
    }

    private func sectionTitle(_ title: String, icon: String, count: Int = -1) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.accentSoft)
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(TrackerTheme.text)
            if count >= 0 {
                Text("(\(count))")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(TrackerTheme.textFaint)
            }
            Spacer(minLength: 0)
        }
    }

    private func emptyState(title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 40)
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(TrackerTheme.textFaint)
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(TrackerTheme.text)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(TrackerTheme.textDim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
