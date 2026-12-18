import SwiftUI
import EmberstoneCore

/// Firestone「Replays」的前端：搜索、结果、职业与时间筛选 + 本机回放列表。
/// 回放数据完全来自现有 model.replays（本地日志记录）；点击打开现有回放窗口。
struct ReplaysPage: View {
    @ObservedObject var model: AppModel
    @State private var query = ""
    @State private var resultFilter = "全部结果"
    @State private var heroClassRaw = "ALL"
    @State private var modeFilter = "全部模式"
    @State private var showIcons = true
    @State private var hovered: String?
    @State private var period: ArenaRunPeriod = .all

    private func date(of replay: ReplayDocument) -> Date {
        replay.endedAt ?? replay.startedAt ?? replay.savedAt
    }

    private func heroClass(of replay: ReplayDocument) -> HeroClass {
        HeroClass(rawValue: replay.localHeroClassRaw.uppercased()) ?? .neutral
    }

    private var presentClasses: [HeroClass] {
        Array(Set(model.replays.map(heroClass(of:)))).sorted { $0.rawValue < $1.rawValue }
    }

    private var classTitle: String {
        heroClassRaw == "ALL" ? "全部职业" : (HeroClass(rawValue: heroClassRaw)?.displayName ?? "全部职业")
    }

    private var filtered: [ReplayDocument] {
        model.replays.filter { replay in
            let matchesQuery = query.isEmpty || replay.deckName.localizedCaseInsensitiveContains(query)
            let matchesResult = resultFilter == "全部结果" || replay.resultText == resultFilter
            let matchesClass = heroClassRaw == "ALL" || heroClass(of: replay).rawValue == heroClassRaw
            let matchesMode = modeFilter == "全部模式" || (replay.modeRaw.map(modeLabel) ?? "模式未知") == modeFilter
            return matchesMode && matchesQuery && matchesResult && matchesClass && period.matches(date(of: replay))
        }.sorted { date(of: $0) > date(of: $1) }
    }

    var body: some View {
        let rows = filtered
        let groups = Dictionary(grouping: rows) { Calendar.current.startOfDay(for: date(of: $0)) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                Text("回放")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text("\(rows.count) / \(model.replays.count) 局 · 仅本机")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textTertiary)
            }
            HStack(spacing: 8) {
                TextField("搜索套牌名…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
                Toggle("职业图标", isOn: $showIcons).toggleStyle(.switch).controlSize(.small).tint(Palette.gold)
                Button("重置") {
                    modeFilter = "全部模式"; heroClassRaw = "ALL"; resultFilter = "全部结果"
                    period = .all; query = ""
                }.controlSize(.small)
            }
            HStack(spacing: 8) {
                filterMenu(modeFilter, options: ["全部模式"] + model.replays.map { $0.modeRaw.map(modeLabel) ?? "模式未知" }) { modeFilter = $0 }
                filterMenu(resultFilter, options: ["全部结果", "胜", "负", "平"]) { resultFilter = $0 }
                filterMenu(classTitle, options: ["全部职业"] + presentClasses.map(\.displayName)) { name in
                    heroClassRaw = name == "全部职业" ? "ALL"
                        : (presentClasses.first { $0.displayName == name }?.rawValue ?? "ALL")
                }
                Picker("", selection: $period) {
                    ForEach(ArenaRunPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 232)
                .controlSize(.small)
            }
            if model.replays.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "play.rectangle")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Palette.textTertiary)
                    Text("还没有本机回放")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.textSecondary)
                    Text("完成一局对战后会自动保存逐回合回放。")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x150B19)))
            } else if rows.isEmpty {
                Text("没有符合筛选条件的回放。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 24)
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                        Text(day, format: .dateTime.year().month().day())
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.gold)
                            .padding(.top, 7)
                        ForEach(groups[day] ?? []) { replay in replayRow(replay) }
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func replayRow(_ replay: ReplayDocument) -> some View {
        let opponent = HeroClass(rawValue: replay.opponentHeroClassRaw.uppercased()) ?? .neutral
        let color = replay.resultText == "胜" ? Palette.green : (replay.resultText == "负" ? Palette.red : Palette.textSecondary)
        let active = hovered == replay.id
        return Button {
            ReplayDetailWindowManager.shared.show(replay: replay)
        } label: {
            HStack(spacing: 10) {
                Rectangle().fill(color).frame(width: 3)
                Text(replay.resultText).bold().foregroundStyle(color)
                if showIcons {
                    ClassBadge(heroClass: heroClass(of: replay), size: 23)
                    Text("VS").font(.caption2)
                    ClassBadge(heroClass: opponent, size: 23)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(replay.deckName).bold().foregroundStyle(Palette.textPrimary)
                    Text("\(heroClass(of: replay).displayName) 对阵 \(opponent.displayName) · \(replay.modeRaw.map(modeLabel) ?? "模式未知")")
                        .font(.system(size: 10))
                }.lineLimit(1)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(replay.durationLabel).monospacedDigit()
                    Text("\(replay.frames.count) 个节点").font(.system(size: 10))
                }
                Label("观看", systemImage: "play.rectangle")
                    .foregroundStyle(active ? Palette.gold : Palette.textPrimary)
            }
            .padding(.trailing, 12).frame(height: 46)
            .font(.system(size: 11)).foregroundStyle(Palette.textSecondary)
            .background(active ? Palette.gold.opacity(0.13) : color.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = replay.id } else if hovered == replay.id { hovered = nil }
        }
        .help(formatDateTime(date(of: replay)) + " · 打开逐回合回放")
    }

    private func filterMenu(_ text: String, options: [String], onSelect: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(Array(Set(options)).sorted(), id: \.self) { option in
                Button(option) { onSelect(option) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(text)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x150B19)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.cardStroke, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .fixedSize()
    }

    private func modeLabel(_ raw: String) -> String {
        PlayMode(rawValue: raw)?.shortName ?? raw
    }
}
