# stonedeck 对齐 Firestone 功能开发文档

> **历史方案（v0.1，2026-12-16）**：本文件是早期任务拆分稿，已被 [Firestone对齐开发文档-v0.2.md](Firestone对齐开发文档-v0.2.md) 取代；当前实现、版本与验收状态以 v0.2 文档、README 和 GitHub Release 为准。

> 版本：v0.1 · 2026-12-16
> 适用代码：当前工作区（`Sources/EmberstoneCore` + `Sources/Emberstone`，Swift 6 语言模式 v5，macOS 14，SwiftPM）
> 用途：把上一轮「功能差距清单」的每一项落成可执行的开发任务，包含数据模型、解析入口、UI 落点、验收标准与风险。
>
> 本文只描述「怎么做」，不代表这些功能已经实现。

---

## 0. 状态校准（重要）

上一轮清单在两轮之间代码已经更新，以下项目**现在已完成或大部分完成**，不要再重复立项：

| 原编号 | 功能 | 当前状态 | 现有实现 |
| --- | --- | --- | --- |
| A7 | 套牌协同高亮 | ✅ 已完成（超出原计划） | `CardEffectSemantics.swift`：单向费用光环、共享词条双向组；`CardHoverWatcher.swift` + `TrackerLinkSource.swift` 联动 |
| A11 | 生成池 / 发现候选池 | ✅ 候选池已完成，概率未做 | `CardEffectSemantics.CardDiscoveryQuery` + `CardDB.relatedCards(...)`，相关卡牌列表已上 UI；**只差概率数字，且不建议做假概率** |
| A12 | 游戏内手牌悬停联动 | ✅ 已完成 | `CardHoverWatcher.swift`，屏幕 OCR 大卡预览，与选牌跟随共用屏幕录制授权 |
| A4（部分） | 疲劳计数 | ✅ 已显示 | 全局效果面板显示疲劳值（`FATIGUE` 标签 > 0 才显示） |
| 其他 | 牌库底、竞技场菜单跟随、抽牌渐显、完整回合计数、日志截断恢复 | ✅ 已完成 | 见 README「功能」章节 |

因此本文只给出**真正的缺口**的细则。编号沿用原清单，方便对照。

> **实施进度（2026-12-17）**：P0 阶段已完成 —— A1 对手原型推测、A2 对手手牌元数据、A3 奥秘候选助手、A4 计数器条、A5 最大法力/生命峰值、A6 随从入场顺序均已实现并在自测 / 演示冒烟 / 离屏截图中验证。相关代码：`OpponentArchetypes.swift`、`SecretHelper.swift`、`GameSnapshot.swift`、`OverlayTabs.swift`、`OverlayViews.swift`、`DashboardView.swift`，原型数据见 `Resources/archetypes_zhCN.json`。下一阶段：P1（A8–A10）。

---

## 1. 架构速览（改动前必读）

### 1.1 分层与数据流

```
Hearthstone Logs/
  Power.log ──► LogMonitor（增量轮询/文件切换/截断处理）
  Decks.log ──► DecksLogParser（收藏卡组 / 本次使用的卡组）
        │
        ▼
PowerLogParser ──► GameLogState（实体表、标签、区域变化、玩家身份、模式、特效块…）
        │
        ▼
GameSnapshotBuilder.build(state:) ──► GameSnapshot（UI 唯一数据源）
        │
        ▼
AppModel.handle(snapshot:) ──► applyDisplaySnapshot() ──► OverlayViews / OverlayTabs / OverlayStats / EffectsPanelView
        │
        └──► recordMatch() ──► history.json ──► DeckStats ──► 战绩表 / 卡组详情
```

**核心原则**：Core 层不依赖 AppKit/SwiftUI，所有新统计字段先进 `GameSnapshot`，再由 App 层消费。不要在 View 里重新解析日志。

### 1.2 关键扩展点与职责

| 文件 | 职责 | 何时需要改 |
| --- | --- | --- |
| `EmberstoneCore/PowerLog.swift` | `Entity`（id + tags + 内部状态）、`GameLogState`（全局解析状态）、`PowerLogParser.process(_:)` 与 `handleTagChange` / `handleZoneTransition` / `handleBlockStart` / `handleChoiceLine` | 新增任何日志字段、事件、时序 |
| `EmberstoneCore/GameSnapshot.swift` | `GameSnapshot`、`PlayerSnapshot`、`MinionInfo`、`HandCardItem`、`PlayedCardInfo`、`SecretInfo` 等展示模型 | 新字段要显示到面板上 |
| `EmberstoneCore/DeckDetector.swift` | 卡组自动检测（多重集打分 + 中文名归一化） | 对手卡组推测复用打分逻辑 |
| `EmberstoneCore/CardDB.swift` / `CardRelations.swift` | 卡牌查询、衍生/来源/相关池、标准合法性 | 新筛选维度、新卡牌语义 |
| `EmberstoneCore/CardEffectSemantics.swift` | 卡牌文本语义：发现池、牌库底、整局效果、单向光环 | 新语义规则（协同、概率池） |
| `EmberstoneCore/DeckStats.swift` | 战绩汇总，`DeckWinStats.focusing(on:)` | 新统计维度（先后手、时间窗） |
| `Emberstone/AppModel.swift` | 状态中枢、日志管线、持久化、演示、战绩记录 | 新增开关、持久化、上传队列 |
| `Emberstone/OverlayViews.swift` | 面板头部、标题栏、法力水晶、结算条、统计表挂载 | 新头部 widget / 计时器 |
| `Emberstone/OverlayTabs.swift` | 分节与行（`TrackerRowModel` / `TrackerSectionData`） | 新分节或行内徽章 |
| `Emberstone/OverlayStats.swift` | 战绩表 + 走势柱图 | 新统计行 |
| `Emberstone/DashboardView.swift` | 控制台各卡片 | 新设置项、环境页、统计页 |
| `Emberstone/WindowControllers.swift` | NSPanel 创建、置顶、拖动、缩放 | 新面板 |
| `Tests/EmberstoneSelfTest/CoreChecks.swift` | 自测断言（无 XCTest） | 每个新功能都要加 |

### 1.3 通用开发约定

1. **新字段三段式**：`GameLogState` 存原始时序 → `GameSnapshot` 存展示快照 → View 只读 snapshot。
2. **日志兼容**：同一行要同时兼容现代 `GameState.DebugPrintPower` 与旧 `PowerTaskList` 输出；双 logger 时只采信实时 `GameState`。
3. **玩家身份**：本地玩家判定逻辑脆弱（现代日志双方都有 `GameAccountId`），不要用 `PlayerID=1` 硬编码；复用 `GameLogState.localPlayerEntity()` / `isLocalPlayerAmbiguous`。
4. **测试命令**：
   ```bash
   swift run --disable-sandbox EmberstoneSelfTest
   swift run --disable-sandbox stonedeck --demo-smoke 20
   swift run --disable-sandbox stonedeck --snapshot /tmp/stonedeck-shots
   ```
5. **隐私红线**：当前 README 承诺「不联网上传、无遥测」。B 组任何上传功能必须是**默认关闭 + 明确 opt-in**，且要在 README 隐私章节同步改写；不能偷偷开启。
6. **演示一致性**：任何新 UI 都要在 `DemoScript` 里加演示数据，否则 `--snapshot` 截图和自测会覆盖不到。

---

## 2. A 组：局内追踪细节（纯本地实现）

### A1 · 对手卡组 archetype 推测（✅ 已实现）

- **目标**：对手已打出的牌足够多时，在对手面板显示「疑似卡组」，而非只显示职业。
- **日志依据**：`opponentPlayed`（已有）、`opponentKnownHand`、`opponentKnownDeck` 中的卡牌 ID；`snapshot.opponent.heroClass`。
- **Core 改动**：
  - 新建 archetype 卡表资源 `archetypes_zhCN.json`：`[{id, name, heroClass, mode, cards: [{cardID, count}]}]`，随卡库更新一起下载。
  - 新增 `OpponentDeckGuess { archetypeID, name, confidence: Double, evidenceCount, matchedCount, excessCount }`，挂到 `GameSnapshot.opponentDeckGuess: OpponentDeckGuess?`。
  - 新增纯函数 `OpponentDeckDetector.detect(opponentEvidence: [String: Int], heroClass:, mode:, archetypes:) -> DeckDetection`，**复用** `DeckDetector.canonicalKey` 与打分思路（`matched - excess * 2`），候选集换成内置 archetype 列表。
- **证据构造**：只用 `opponentPlayed` + `opponentKnownHand` + `opponentKnownDeck` 中被日志确认为来自卡组的牌；衍生物、幸运币、复制牌不计入证据。证据数 `< 4` 不输出推测。
- **展示**：`OverlayViews` 对手英雄头下方一行小字：`疑似：补水骑（8 张证据）`；用「推测」样式（虚线边框 / 次要色），绝不显示成确定值；点击可展开证据列表。
- **置信度门槛**：`matched - excess * 2 >= 5` 且领先第二名 ≥ 2 分；否则不显示。
- **验收**：演示对局里给对手已知牌序列，断言输出正确 archetype；证据不足时断言为 nil；展开/收起状态不随每帧快照重置。
- **风险**：内置 archetype 表需要随版本更新（沿用卡牌库更新卡片下载同一通道）；误判代价高，宁可不显示。

### A2 · 对手手牌抽牌回合 / 增益 / 锻造（✅ 已实现）

- **目标**：对手已知手牌上显示「T3 入手」「+2/+1」「已锻造」等元数据。
- **日志依据**：`Entity.drawnAtTurn` 已在 `FULL_ENTITY` / `ZONE` 变化时记录；增益来自 `TAG_CHANGE` 的 `ATK` / `HEALTH`；锻造看 `FORGED` 或锻造相关标签（以真实日志为准，先抓样本再定标签名）。
- **数据模型**：`HandCardItem` 增加 `drawnTurn: Int?`、`buffAttack: Int`、`buffHealth: Int`、`isForged: Bool`。同时给 `HandCardItem` 加 `ownerIsLocal` 或复用现有 `opponentKnownHand` 路径。
- **解析**：在 `handleTagChange` 中，当 `ZONE` → HAND 时写 `drawnAtTurn = currentTurn`；`ATK`/`HEALTH` 变化累计到对应 entity 的 buff 字段（与卡牌基础值比较，避免把受伤误判为 buff）。
- **UI**：`OverlayTabs.TrackerRowView` 行尾加小徽章（`T3` / `+2/+1` / `锻造`），用 `MiniChip`（`OverlayViews.swift` 已有）。
- **验收**：`CoreChecks` 里构造合成日志，断言抽牌回合随区域变化正确、buff 只计实际变化、锻造标记不误伤普通牌。
- **风险**：`TAG_CHANGE` 的 tag 名随版本变化，必须用真实日志样本确认；日志没给的信息（缺失的起始值）宁可留空。

### A3. 奥秘助手（候选 + 排除）（✅ 已实现）

> 注意：项目 README 已明确「奥秘列表按模式限制」尚未做，当前只有「奥秘及触发状态」的展示。

- **目标**：对手挂奥秘时列出该职业在该模式下的候选奥秘，随已打出的牌/已触发结果排除。
- **数据依据**：`CardDB` 的 `isSecret`（mechanics 含 SECRET）+ `cardClass` + `set`；`GameSnapshot.opponentSecrets` 的 `isActive` / `turn`；`opponentPlayed` 的卡牌文本。
- **Core 改动**：新增 `SecretCandidate`（cardID、name、reason、isExcluded），`GameSnapshot.secretCandidates: [SecretCandidate]`。
- **计算**：候选集 = 该模式合法 set（`StandardRotation` 的标准系列表）∩ 奥秘牌 ∩ 对手职业可拥有；排除条件 = 已触发的奥秘从候选移除、已打出牌文本显式排除（例如「菲拉克生成的奥秘一定是火焰」这类规则需从卡牌文本静态映射）。
- **UI**：对手面板「其他」分节里，奥秘行可展开一个子列表，候选名以淡色显示，被排除项划线；点击候选可手动标记「已触发」。
- **验收**：标准模式法师候选不为空、狂野候选 ⊇ 标准候选；已触发后候选减少；`StandardRotation` 更新后候选随之变化。
- **风险**：候选≠确定，UI 必须标注「候选，非确切」。

### A4. 自定义计数器 widget（疲劳以外的项）（✅ 已实现）

- **目标**：场攻已有；补齐尸体、法术强度、挖宝等，做成可折叠紧凑条。
- **数据依据**：`Entity.tags` 中的 `CORPSES`、`SPELLPOWER`、`EXCAVATE`（tag 名以真实日志确认）；疲劳复用 `PlayerSnapshot.fatigue`。
- **Core 改动**：新增 `CounterInfo`（key、label、value、side），`GameSnapshot.counters: [CounterInfo]`；在 `GameLogState` 里记录累计值（这些 tag 多为当前值而非增量）。
- **App 改动**：`AppModel` 增加开关 `showCounters`（UserDefaults 持久化，仿 `overlayEnabled` 写法）；`OverlayViews` 在统计表下方挂 `TrackerCountersStrip`。
- **验收**：不同模式切换时 widget 不越界；数值随 `TAG_CHANGE` 实时更新；关闭开关后不再计算（省 CPU）。
- **风险**：字段缺失时不要显示 0，显示 `—`。

### A5 · 最大法力 / 生命 widget（✅ 已实现）

- **目标**：显示对局中双方曾达到的最大法力 / 生命（Firestone 的 max resources）。
- **数据**：`PlayerSnapshot.mana/maxMana/health/maxHealth` 已有当前值；在 `GameLogState` 增加峰值字典 `peakManaByPlayer`、`peakHealthByPlayer`，在 `handleTagChange` 里比较更新。
- **Core 改动**：`PlayerSnapshot` 加 `peakMana: Int`、`peakHealth: Int`。
- **UI**：复用 A4 的 `TrackerCountersStrip`，同一 widget 内分组显示，避免再开新面板。
- **验收**：法力被回调（如「过载/返还法力」）后峰值不下降；回合结束快照与实时一致。

### A6 · 随从入场顺序（✅ 已实现）

- **目标**：场面随从左下角显示入场序号，便于判断亡语触发顺序。
- **数据**：`PlayEvent`（entityID、playerEntityID、turn）已记录；`MinionInfo` 加 `playOrder: Int?`。
- **Core 改动**：在 `GameSnapshotBuilder` 里按 `playEvents` 顺序给同玩家随从分配序号；未在 `playEvents` 中出现的（开局随从/召唤）按 `zonePosition` 兜底并标注 `~`。
- **UI**：`TrackerRowView` 场面分支的攻击方块下加极小序号徽章；`~` 表示推断。
- **验收**：已知顺序的演示局断言序号正确；重新洗牌/回手再下场后序号更新而非累加。

### A8 · 关键牌回顾

- **目标**：结算时列出本局出现的关键牌（如「露娜的口袋银河」）及其回合。
- **数据**：`GameLogState.playEvents` + `firstRevealedCardID`；关键牌表静态资源 `key_cards.json`（cardID + 展示理由）。
- **Core 改动**：`GameSnapshot.keyCardPlays: [PlayedCardInfo]`；`PlayedCardInfo` 已有 turn。
- **UI**：`TrackerResultStrip` 结算条下方折叠区「关键牌」，每行 `T{round} · 卡名`；不改变 25 秒后自动切回套牌详情的行为。
- **验收**：演示局包含关键牌时结算页可见；无关键牌时整个区块不占高度（面板高度公式同步）。

### A9 · 回合计时器

- **目标**：标题栏显示当前玩家回合已用时间。
- **数据**：`TURN` 标签变化时间点；`GameSnapshot.round` 已有完整回合换算。
- **实现**：Core 层只输出 `turnChangedAt: Date?`（由 `handleTagChange` 记录）；App 层用 `Timer` 每秒重算 `elapsed`，避免 Core 依赖时间。
- **改动**：`AppModel` 增加 `@Published var turnElapsed: TimeInterval` 与定时器；`TrackerTitleBar` 在回合数旁显示 `mm:ss`。
- **验收**：换手（TURN 变化）即清零；切出前台/演示时暂停或隐藏；不因快照每帧刷新而重置。
- **风险**：中途启动 App 时起始时间不可靠，显示 `—` 比显示错误值好。

### A10 · Discover 抽牌 / 发现统计

- **目标**：结算时查看本局「发现/随机获取」的选项与选择次数。
- **数据依据**：`DebugPrintEntityChoices` / `SendChoices` / `m_chosenEntities`（`handleChoiceLine` 已解析但**未保存**选项内容）。
- **Core 改动**：
  ```swift
  public struct ChoiceRecord: Sendable {
      public let turn: Int
      public let playerEntityID: Int
      public let optionCardIDs: [String]
      public let chosenCardID: String?   // 未选择时 nil
      public let choiceType: String?     // MULLIGAN / DISCOVER / … (若日志给出)
  }
  ```
  `GameLogState.choiceRecords: [ChoiceRecord]`；`GameSnapshot.discoverRecords` 只暴露本地玩家的 DISCOVER 类记录。
- **UI**：卡组详情页新增「本局发现」标签页；结算条加入口按钮。复用 `CardTooltip` 显示选项卡图。
- **验收**：合成日志含 3 选 1 抉择，断言选项数 3、chosen 匹配；换牌阶段的抉择不计入发现统计。
- **风险**：`m_chosenEntities` 在正式回合可能选中对手随从（已有修复），必须只在 DISCOVER 类 ChoiceType 下采信。

---

## 3. B 组：社区数据（需要后端）

### 3.1 双轨原则

- 个人胜率、个人统计、回放：**继续本地计算**，保持离线可用，不上传。
- 全用户胜率、环境榜、留牌收益分：**服务器收集 + 定时聚合 + 静态 JSON 下发**，客户端只读静态文件。
- 上传默认关闭；首启弹一次说明，用户明确开启后才发；设置里可随时关闭并删除本地待上传队列。

### 3.2 数据契约（上传）

```json
{
  "schema": 1,
  "match_id": "uuid-v4",
  "app": "stonedeck-macos",
  "app_version": "1.0",
  "started_at": "2026-12-16T12:34:56Z",
  "mode": "standard",
  "hero": "PALADIN",
  "opponent": "MAGE",
  "result": "win",
  "turns": 16,
  "deck_hash": "sha256-of-sorted-cardids",
  "mulligan": { "hand": ["CS2_182", "..."], "kept": ["CS2_182"] },
  "discoveries": [{ "turn": 3, "options": ["..."], "picked": "..." }]
}
```

- **不得包含**：BattleTag、账号 ID、IP 之外的用户标识、原始日志行、截图。
- `deck_hash` 用排序后的 CardID 列表做 SHA-256，避免上传卡组名（可能含个人信息）。
- `match_id` 客户端生成，服务端按对象键幂等去重。
- 上传走 HTTPS；请求体 gzip，单条 < 8KB。

### 3.3 客户端改动

- 新文件 `Sources/Emberstone/CommunityUpload.swift`：`UploadPreferences`（opt-in）、`UploadQueue`（本地 JSONL 队列，放在 `AppPaths.supportDir/uploads.jsonl`）、`UploadService`（指数退避、失败保留、最多 N 次重试）。
- `AppModel.recordMatch(_:)` 里，若 opt-in 开启，把这局按契约序列化入队；不要阻塞 UI。
- 设置卡片加到 `DashboardView`（仿 `CardDatabaseCard` 样式）：开关、已上传数、清除队列按钮。
- 静态 JSON 拉取：`CommunityStatsStore`，启动时取 `latest.json`，按 ETag 缓存到 `AppPaths.supportDir/community/`；失败时用上次缓存，绝不阻断记牌器。

### 3.4 后端服务器选型（详见前文建议）

| 路线 | 免费额度 | 付费起步 | 适用 |
| --- | --- | --- | --- |
| Cloudflare Workers + R2 + Cron | Workers 10 万请求/天，R2 10GB、出网免费（永久） | $5/月（Cron CPU 5 分钟） | 海外/全球，运维最少 |
| 腾讯云 SCF + COS + CDN | SCF 100 万次/月 + 40 万 GB-s；COS 50GB 存储 6 个月 | 按量，1 万 DAU 约几十元/月 | 中国大陆玩家 |
| Supabase | 500MB DB、5GB 出网、50 万 Edge Function/月；闲置 7 天暂停 | $25/月 | 想用 SQL 快速聚合 |

**通用骨架**（三家都适用）：

```
POST /v1/match  ──校验+限流──► raw/yyyy/mm/dd/<hash>/<match_id>.json   (对象存储)
Cron 每小时  ──读新对象──► 按 deck_hash×mode×rank×time_window 聚合 ──► stats/latest.json + stats/archive/yyyyMMdd.json
客户端 GET /stats/latest.json  (CDN 强缓存 + ETag)
```

- 免费档 Cron 只有 10ms CPU（Cloudflare），聚合逻辑要极轻或拆批；超了升付费档。
- 静态 JSON 必须挂 CDN 长缓存；国内 CDN 约 0.21 元/GB，对象存储直出约 0.5 元/GB。

### 3.5 聚合口径（与 Firestone 对齐）

- 胜率 = 胜 /（胜 + 负），平局不计入分母；同口径已有 `DeckStats.ClassMatchup.winRate`。
- 分片维度：`mode`、`rankBracket`、`opponentClass`、`playCoin`、`timeWindow`（all-time / past-7 / last-patch）、`deckHash`。
- 起手留牌三指标（Firestone 口径）：
  - `keepRate = keptInMulligan / drawnBeforeMulligan`
  - `mulliganWinrate = inHandAfterMulliganThenWin / inHandAfterMulligan`
  - `score = 100 × (mulliganWinrate − deckWinrate)`（正数建议留、负数建议换）
- 样本阈值：`inHandAfterMulligan >= 20` 才展示（Firestone 的 `CARD_IN_HAND_AFTER_MULLIGAN_THRESHOLD = 20`），不足显示 `—`。
- **统计展示必须标注「社区统计，样本 N 局」**，并把「相关而非因果」写进 tooltip。

### 3.6 B 组逐项细则

| 编号 | 功能 | 服务端 | 客户端落点 | 验收 |
| --- | --- | --- | --- | --- |
| B13 | 全用户卡组胜率 + 环境榜 | 按 deckHash × mode × rank × timeWindow 聚合；输出 `decks.json`（deckHash、name 可选、games、winRate、popularity） | Dashboard 新增「环境」页，卡片列表 + 筛选器；本地历史与个人数据分区显示 | 离线时用缓存/显示无数据；筛选切换不请求实时 API |
| B14 | 起手留换率 + 收益分 | 按 3.5 公式；每卡输出 keepRate / score / sampleSize | 换牌阶段 `OverlayViews` 临时插入 MulliganStrip，每行两列：`保留 NN%` / `收益 +N.N`；默认按 score 降序 | 样本不足显示 `—`；opt-in 关闭时不显示任何社区数字 |
| B15 | 卡牌级 mulligan / drawn 胜率 | 按 cardID 聚合 mulliganWinrate / kept / drawnWinrate，`drawnWinrate = (drawnThenWin + inHandAfterMulliganThenWin)/(drawn + inHandAfterMulligan)` | 卡组详情页卡表加三列，可排序；复用 `CardTooltip` | 与 B14 口径一致；列头 tooltip 解释公式 |
| B16 | 对阵 / 分段 / 排名曲线 | 按 opponentClass、rankBracket 切片；排名曲线需要额外的段位时序数据（当前上传契约**没有**，需先扩展 `rank`） | Dashboard 环境页加筛选；排名曲线单独立项（先补数据采集） | 筛选组合有空结果时有明确空态 |
| B17 | 竞技场 / 对决 meta | 需上传竞技场选牌与 Duels run 数据，契约要扩展 `draftPicks` / `treasures`；先做竞技场 | 竞技场 overlay 显示三选一卡牌的平均胜率与热度（免费次数限制可先不做） | 数据缺失时回退到本地卡牌胜率 |

---

## 4. C 组：独立大模块（建议单独立项）

> 共同前提：每个模块都要新增自己的 `GameSnapshot` 子类型或独立解析器，不要污染传统对战的 `PowerLogParser`。

### C18 · 酒馆战棋
- 新解析器 `BattlegroundsLogParser`：战棋日志有独立的英雄、酒馆等级、随从、战斗结果标签（`GameType=GT_BATTLEGROUNDS` 已能识别模式）。
- MVP 范围：英雄选择时的个人胜率、对局中对手最后阵容、回合计数、战斗结果；**暂不做模拟器**。
- 数据：`raw` 上传增加 `bgs` 分支，聚合出英雄/任务/奖励的全局统计（Firestone 用静态 gzip JSON 发布）。
- 验收：用一局真实战棋 Power.log 跑通解析，快照截图入库 `docs/screenshots/`。

### C19 · 竞技场选牌助手
- 复用 `handleChoiceLine` 的 `ChoiceRecord`（A10 新增），在选牌页 overlay 显示三选一的卡牌统计。
- 先读本地卡牌胜率（无后端时），B17 完成后自动切换为社区数据。
- 验收：演示脚本增加竞技场选牌片段。

### C20 · 对决 / 佣兵模式
- 模式识别已有 `PlayMode`；缺的是模式专属快照结构（Duels 的 treasure / passive、佣兵的队伍与技能）。
- MVP：只做 Duels 的对局内信息展示（hero / hero power / signature treasure），统计后续接 B17。

### C21 · 逐回合回放
- 把 `GameSnapshot` 序列按回合落盘为 `replays/<match_id>.jsonl`（每回合一条精简快照：双方手牌数、场面、牌库数、血量）。
- 新 `ReplayView`：时间轴 slider + 上/下一回合，复用 `TrackerRowsListView` 渲染。
- 验收：回放与原始快照逐字段对比一致；文件体积可控（单局 < 200KB）。

### C22 · 成就 / 收藏 / 开包 pity
- 不在 `Power.log` 覆盖范围，需要新增采集源：收藏与开包通常来自 `Collection.log` 或内存/网络接口（需重新评估隐私与合规边界）。
- MVP：先做「收藏概览」（从 `Decks.log` 已知卡组推导已拥有卡牌的下限），不做开包动画与 pity。
- 验收：明确标注「仅基于已知卡组推断，非完整收藏」。

### C23 · 应用内套牌构建器
- `DeckExport.swift` 已有 deckstring 导出；`DecklistImporter` 已有解析。
- 新 `DeckBuilderView`：左侧卡牌库筛选（职业/费用/类型/系列）、右侧当前卡表与张数校验、导出按钮复用 `DecklistExporter`。
- 验收：构建 → 导出代码 → 重新导入，卡牌完全一致。

### C24 · Twitch / Discord / 贴屏原位 UI
- 需要外部 SDK 与更多系统权限，优先级最低。
- 贴屏原位 UI（把攻防/奥秘贴在随从头上）需屏幕坐标映射；现有方案是左右面板 +「场面」分节，已在 README 明确说明取舍，除非用户强烈要求，不建议做。

---

## 5. 分阶段路线图

| 阶段 | 范围 | 退出条件 |
| --- | --- | --- |
| P0 | A1、A2、A3、A4、A5、A6（本地可验证的追踪细节） | 全部进 `GameSnapshot`，自测 + demo 截图通过，无回归 |
| P1 | A8、A9、A10（结算与时序类） | 演示局覆盖，面板高度公式不破 |
| P2 | B13、B14、B15 + 后端骨架 + opt-in 上传 | 本地 mock 跑通全链路；README 隐私章节已更新；离线可用 |
| P3 | B16、B17、C18、C19 | 按用户反馈选择，不强求全做 |
| P4 | C20–C24 | 独立立项评估 |

---

## 6. 每个功能的统一验收清单

- [ ] 新增 Core 字段有自测断言（`CoreChecks.swift`），`swift run --disable-sandbox EmberstoneSelfTest` 全绿
- [ ] DemoScript 里加了对应数据，`--demo-smoke` 通过
- [ ] `--snapshot` 生成的 PNG 人工检查：面板不越界、文字不重叠、暗/浅色可读
- [ ] 真实 `Power.log` 跑一局，数字与游戏内一致
- [ ] 旧日志格式（2016 风格）不崩、双 logger 不污染
- [ ] 开关类功能：关闭后不再采集/不再计算，偏好持久化正确
- [ ] 隐私：B 组功能 opt-in 默认关，上传内容无个人标识
- [ ] README「功能 / 与 Firestone 的差距 / 隐私与边界 / 已知限制」四节同步更新

---

## 7. 风险登记

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 日志 tag 名随版本变化 | A2/A3/A4 误判 | 先抓真实日志样本再写解析；字段缺失显示 `—` |
| 玩家身份识别脆弱 | 所有玩家相关统计错位 | 复用现有 `localPlayerEntity()` 与 ambiguity guard，禁止硬编码 PlayerID |
| 社区统计样本偏差 | 留牌建议误导 | 标注样本量与「相关非因果」，阈值 20 以下不显示 |
| 上传引发隐私争议 | 用户流失 | 默认关闭、明确说明、可删除队列、不绑账号 |
| 面板高度公式被新 widget 破坏 | 悬浮窗截断 | 每个新 widget 同步修改 `OverlayViews` 的固定头部高度计算与 `TrackerBodyHeightKey` |
| 大模块吞掉工期 | 核心记牌器质量下降 | C 组一律独立立项，P0–P2 完成前不开工 |
