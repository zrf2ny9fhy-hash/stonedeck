import SwiftUI
import EmberstoneCore

/// Firestone「Replays」的前端：搜索、结果、职业与时间筛选 + 本机回放列表。
/// 回放数据完全来自现有 model.replays（本地日志记录）；点击打开现有回放窗口。
struct ReplaysPage: View {
    @ObservedObject var model: AppModel
    @State private var query = ""
    @State private var resultFilter = "全部结果"
    @State private var heroClassRaw = "ALL"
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
            return matchesQuery && matchesResult && matchesClass && period.matches(date(of: replay))
        }.sorted { date(of: $0) > date(of: $1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.gold)
                Text("回放")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.gold)
                Spacer()
                Text("\(filtered.count) / \(model.replays.count) 局 · 仅本机")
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
            } else if filtered.isEmpty {
                Text("没有符合筛选条件的回放。")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 24)
            } else {
                VStack(spacing: 5) {
                    ForEach(filtered) { replay in
                        replayRow(replay)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 1))
    }

    private func replayRow(_ replay: ReplayDocument) -> some View {
        Button {
            ReplayDetailWindowManager.shared.show(replay: replay)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.accentSoft)
                ClassBadge(heroClass: heroClass(of: replay), size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(replay.deckName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.textPrimary)
                            .lineLimit(1)
                        Text(replay.resultText)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(replay.resultText == "胜" ? Palette.green : (replay.resultText == "负" ? Palette.red : Palette.textSecondary))
                    }
                    Text("\(heroClass(of: replay).displayName) vs \(HeroClass(rawValue: replay.opponentHeroClassRaw.uppercased())?.displayName ?? "未知") · \(replay.modeRaw.map(modeLabel) ?? "模式未知")")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(formatDateTime(date(of: replay)))
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textTertiary)
                    Text("\(replay.frames.count) 个回合节点")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textTertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, 9)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: 0x1A0F1E)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.cardStroke, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .help("打开逐回合回放")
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
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func modeLabel(_ raw: String) -> String {
        PlayMode(rawValue: raw)?.shortName ?? raw
    }
}
