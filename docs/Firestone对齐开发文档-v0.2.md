# stonedeck 对齐 Firestone 功能开发文档（v0.2）

> 版本：v0.2 · 2026-12-17（进度更新）
> 适用基线：stonedeck **v1.12.0**（2026-12-17 自测 **62 组 / 4209 条断言通过**）
> 代码范围：`Sources/EmberstoneCore`（解析与快照）+ `Sources/Emberstone`（App/UI）+ `Tests/EmberstoneSelfTest` + `scripts/` + `docs/`
> 定位：面向 Firestone 功能对齐的可执行开发文档；已实现项在 §0.0、§0.3、§1.2 和各节标题中标注，未标注的 P1 及之后项目默认尚未实现。

## 0. v0.1 审阅结论

### 0.0 当前对齐到哪里（v1.12.0，2026-12-17）

**一句话结论**：目前对齐到 **Firestone 的 Constructed（标准/狂野/乱斗等）局内记牌器基础盘**，**P0 与 P0.1 已收尾**，P1 的核心项 **A9、F1 绝对时间、F2、F3、A8、A10** 均已落地；另部分实现 **C19.1 竞技场轮次战绩**、**A14「上一张…牌」动态关联** 和 **D1 本地打法画像 MVP**。**尚未开始** B 组社区后端、D 组段位/导出，以及 C 组酒馆战棋、决斗、回放、成就/收藏等模块；P1 剩余主要是 C21 回放二期和动态效果扩展；C21 逐回合回放 MVP 已落地，A8 关键牌资源在线更新已补齐手动通道。

这不是“已对齐 Firestone 全部功能”的进度。当前版本可以替代 Firestone 的**局内基础记牌体验**，但不能替代它的环境统计、换牌/卡牌统计、竞技场/战棋、个人 profile、回放和成就收藏。

**环境数据（v1.12.0）**：标准 / 狂野 / 竞技场各有独立系列池资源，进入 `CardDB.Info.formatPools`；启动时与每 6 小时自动检查，也可从控制台分别下载、校验并热替换三个文件，用户也可分别覆盖。衍生牌、相关牌、生成来源与奥秘候选都使用当前环境池；竞技场 37.2.2 禁选/职业例外/降频已建模。随机释放的永久全局法术也会记录 CREATOR 来源（如混乱触须 → 弃明投暗）。

#### 已交付里程碑

| 里程碑 | 版本/日期 | 内容 | 对齐意义 |
| --- | --- | --- | --- |
| M0 | v1.0 · 2026-12-16 | 双面板、牌库/手牌/场面/其他、卡组自动识别与导入、历史战绩、模式筛选、卡牌库和衍生/相关牌、悬停联动、演示对局 | Constructed 局内 tracker 基础可用 |
| M1 | v1.1 · 2026-12-17 | P0 细节：对手原型推测、手牌元数据、奥秘候选、紧凑计数器、法力/生命峰值、随从入场顺序（仅手牌打出）；P0 资源/打包修正 | 构造局内高级追踪的第一批 |
| M2 | v1.2 · 2026-12-17 | **A9 回合计时器**；F1 部分时间戳基础（`turnStartedAtSeconds`，回合开始事件时间） | P1 第一项可验证功能 |
| M2.1 | v1.2.1 · 2026-12-17 | 新版克苏恩相关系列关联修正：奥术封印等 BE 牌 →「克苏恩，帝国之眼」BE_013，不再连旧版 C'Thun | 卡牌关联数据正确性修复 |
| M3 | v1.3 · 2026-12-17 | **P0.1 完成**：A1.1 证据列表 + 原型表可下载更新；A3.1 奥秘候选手动排除；A4.1 场攻/法术派系/任务进度计数器；A6.1 全体入场事件 + 手牌/召唤区分 | P0 收尾，准备进入 P1 |
| M3.1 | v1.3.1 · 2026-12-17 | 竞技场相关牌按 **37.0 赛季系列池**筛选；发现奥秘按来源职业收窄 | 修复竞技场关联牌混入其他系列/职业 |
| M3.2 | v1.4 · 2026-12-17 | **标准 / 狂野 / 竞技场三套环境数据**分别存入 CardDB；各自支持覆盖与在线热更新 | 环境数据从代码常量升级为独立可更新资源 |
| M3.3 | v1.4.1 · 2026-12-17 | **衍生牌 / 生成来源也接入三套环境池**；环境更新后相关牌、衍生牌、来源与奥秘候选自动重算 | 消除“只有相关牌按环境筛”的不一致 |
| M3.4 | v1.5 · 2026-12-17 | **环境数据启动时/每 6 小时自动检查**；37.2.2 竞技场禁选 36 张、职业例外 16 条、降频 2 张入库并对相关牌/奥秘候选过滤 | 补齐后台更新和单卡平衡数据 |
| M3.5 | v1.5.1 · 2026-12-17 | 环境更新 URL 改用 `refs/heads/main` 的 raw 路径，避开旧缓存 | 自动更新能及时拿到新平衡名单 |
| M3.6 | v1.5.2 · 2026-12-17 | 随机释放的永久全局法术进入全局影响；识别弃明投暗式牌池替换并记录 CREATOR 来源 | 修复混乱触须释放的弃明投暗漏记 |
| M4 | v1.6.0 · 2026-12-17 | **F1 绝对时间**（会话日期 + 行时间、跨午夜、开局/结束/回合开始/最近事件）；**F2 MatchContext 历史 v2**（可选字段、信封、旧数组备份迁移、历史展示） | 完成时序与历史持久化基础，准备 F3/A8/A10 |
| M4.1 | v1.7.0 · 2026-12-17 | **F3 ChoiceRecord** 解析/本地快照、**A10 discoverRecords**；**C19.1 竞技场轮次**（5-3/胜率）；**A14 动态「上一张…牌」关联**（宠物鹦鹉等） | 选择/结算数据基础 + Arena 轮次 + 动态悬停联动 |
| M4.2 | v1.8.0 · 2026-12-17 | **A8 关键牌回顾**（资源 + 全局/开局自动补充、双方、同牌合并）；**F3 choices 落盘**；**A10 本局发现展示** | P1 核心项基本完成 |
| M4.3 | v1.9.0 · 2026-12-17 | **D1 本地打法画像 MVP**：职业/先后手胜率、平均回合/时长、换牌保留率与最常保留牌；AppModel 读取 choices 归档 | 从记牌器走向个人分析 |
| M4.4 | v1.10.0 · 2026-12-17 | **竞技场选牌实时跟随**（`Arena.log` 的 Client chooses/牌库重建）、**标准/狂野套牌编辑器 OCR 跟随**、**死亡骑士符文需求**（每色最大值与超限提示） | 补齐组牌/选牌场景 |
| M4.4.1 | v1.10.1 · 2026-12-17 | **炉石官方符文图标**：替换文字胶囊；读取编辑器顶部三枚实际符文槽（含手动调整的符文组合），读不到时回退卡牌需求 | 符文显示与炉石一致 |
| M4.4.2 | v1.10.2 · 2026-12-17 | **主动申请屏幕录制权限**：启动/开启跟随/悬停且未授权时调用 `CGRequestScreenCaptureAccess()`，macOS 自动加入系统设置列表 | 屏幕跟随首次使用更顺手 |
| M4.4.3 | v1.10.3 · 2026-12-17 | **编辑器跟随防抖**：OCR 标题空格统一（自定义 死亡骑士）；固定符文扫描带 + 两帧确认、单帧失败保留、三帧后退出 | 消除符文行和标题空格闪动 |
| M4.4.4 | v1.10.4 · 2026-12-17 | **观战全局效果修复**：牌库已空但 FATIGUE 标签未出现时也提示疲劳；伊莉达·寻罪 / 虚空 的持续抽牌效果进入全局效果并追溯来源 | 观战全局效果完整 |
| M4.4.5 | v1.10.5 · 2026-12-17 | **客户端默认显示记牌器页面**：启动/主菜单等待时只显示右侧我方，对局开始后才显示左侧对手 | 初始界面更干净 |
| M4.5 | v1.11.0 · 2026-12-17 | **A8 关键牌资源在线更新**：控制台「更新关键牌」从项目仓库下载 `key_cards_zhCN.json`，校验后原子安装；优先级用户覆盖 > 下载 > 内置，失败保留旧表 | P1 A8 收尾 |
| M4.6 | v1.11.1 · 2026-12-17 | **F1 逐事件时间戳（第一阶段）**：PlayEvent / SummonEvent / CardRemovalEvent / StartOfGameEvent 带绝对 at；关键牌回顾与本局发现行显示 HH:mm:ss | 为 C21 回放准备 |
| M4.7 | v1.12.0 · 2026-12-17 | **C21 逐回合回放 MVP**：自动录制每玩家回合精简快照到本地 `replays/*.jsonl`；控制台回放列表 + 时间轴查看器（上一/下一节点、上一/下一回合、自动播放速度）；只含可见字段，清空历史同步清空回放 | 本地回放第一版 |
| M4.8（下一） | 待定 | 对局特征/建议引擎（D1 二期）、C21 回放二期、A14 动态生成池扩展 | 走向建议和资源化 |
| M5（后续） | 待定 | A13 对手牌表导入、D1 个人分析、D3 卡组版本合并 | 对齐 Firestone App 的个人与手动牌表能力 |
| M6（后续） | 待定 | F5 rank 数据源 + B 组 opt-in 后端 + B14/B15/B19 + B13/B16（rank 可用时） | 对齐社区环境/换牌/卡牌统计 |
| M7（后续） | 待定 | C19 Arena、C18 BG、C20 Duels、C21 回放、C23 构建器、C25 通知/直播模式 | 模式扩展和 App 工具 |

#### 已对齐 / 部分对齐 / 未对齐（按能力组）

| 能力组 | 状态 | 已对齐 | 主要未对齐 |
| --- | --- | --- | --- |
| Constructed 局内记牌器基础 | ✅/◐ | 我方/对手牌库、手牌、场面、其他；对手已知手牌、已打出、奥秘；自动识别卡组；模式筛选；**所有随从/地标入场顺序及来源** | 部分关系修正、动态效果/未知生成牌（A14） |
| 对手手牌元数据 / 奥秘助手 | ✅/◐ | 抽牌回合、buff、锻造；按职业/模式/派系收窄的奥秘候选；**候选行点击手动排除/恢复（本局 UI）**；**原型证据徽章可点击展开完整列表** | 更多卡牌特例约束；原型数据授权待确认 |
| 计数器、峰值、计时 | ✅/◐ | 疲劳/尸体/法强/挖宝/墓地 + 法力/生命峰值；**场攻、法术派系、任务进度**；A9 回合计时器；F1 绝对日期与跨午夜 | 战棋金币（C18）、前台暂停/仅我方开关、更多 Firestone 细分计数器 |
| 对局上下文与历史 | ✅/◐ | F2：历史 v2 信封、真实开局/结束时间、先后手、build/gameType/format；旧记录兼容与 `history.json.bak`；F3 `choices/<gameID>.json` 本地落盘 | rank/段位（F5）；B14/B15 社区统计 |
| 关联牌 / 协同 / 悬停 | ✅/◐ | 相关池、衍生牌、悬停联动、语义费用光环/共享词条；新版 C'Thun 关联修正；A14「上一张…牌」动态关联（宠物鹦鹉等） | 其余动态效果/未知生成牌（A14）、更多卡牌规则 |
| 结算与发现 | ✅/◐ | A8 关键牌回顾（资源+自动补充+合并）；F3 ChoiceRecord 解析/落盘；A10 discoverRecords 与结算展示 | B17/B19 社区统计；更多关键牌资源运营 |
| App 个人统计与牌组管理 | ◐ | 最近对局筛选、卡组累计胜率/详情/导入跟随；**D1 打法画像 MVP**（职业/先后手/节奏/换牌习惯） | D1 二期建议/特征落盘、D2 rank/赛季曲线、D3 组版本合并、C23 构建器 |
| 社区 meta / 换牌 / 卡牌统计 | ❌ | — | B13–B19、F5 rank 数据源、后端/opt-in |
| Arena / Battlegrounds / Duels / Brawl | ◐/❌ | 模式识别（Brawl/BG 等）；竞技场菜单跟随；**C19.1 本地竞技场轮次战绩（胜/负/胜率）** | C19.0 选牌/奖励数据源、C19.2+ 选牌 overlay、B17 统计；C18/C20/B18 |
| 回放 / 成就 / 收藏 / 通知 / Twitch | ❌ | — | C21/C22/C24/C25 |

#### 下一步顺序（严格按依赖）

1. **P1 收尾**：F1 逐事件时间戳/回放；A8 资源在线更新已接入（手动，统一 manifest 仍待 F4）。
2. **P1.5**：A13 对手牌表导入、D3 卡组版本合并；D1 个人分析已有 v1.9.0 打法画像 MVP，剩余完整筛选/趋势/建议。
3. **P2**：先做 F5 rank 数据源 spike；再做 B 组 opt-in 后端、B14/B15/B19；rank 可用后再 B13/B16。
4. **P3/P4**：C19、C18 MVP、C20、C21、C23、C25；C18 战斗模拟器、C22 原生成就/完整收藏、C24 Twitch 单独立项。

> 每次发版后更新本节和 §0.3 的覆盖矩阵；不要把“已规划”写成“已实现”。

### 0.1 总体判断

v0.1 的分层和 A/B/C 拆分基本正确，A1–A12 的 80% 设计可以继续使用。但它写于 P0 实现之前，存在三类需要先校正的问题：

1. **状态漂移**：A1–A6 标成“已实现”，但部分验收项实际未做（如 A4 的“关闭开关后不再计算”、A6 的“召唤物顺序/兜底 ~”、A1 的证据列表）；A3 的“按模式限制尚未做”注释已过时。
2. **数据可行性没有验证**：文档假设有排名、换牌/发现记录、卡牌级数据、竞技场/战棋日志，但没有说明这些数据从哪来、能否可靠采集；其中 **rank 当前根本无法从 Power.log 获得**，这直接阻塞 B13/B16 和“段位曲线”。
3. **范围不完整**：Firestone 已有而 v0.1 未列的功能包括对手牌表手动导入、动态效果追踪（Tess/Fizzle/Mixtape）、个人分析/卡组版本合并、乱斗、酒馆战棋的完整阶段、竞技场/决斗的 run 数据、成就/收藏的独立数据源等。

**建议的路线调整**：不要直接进入 B 组后端。先把 **F1–F4（时间戳、对局上下文、抉择记录、资源更新通道）** 做成 Core 基础能力，再在本地完成 A8–A10、A13、D1、D3；社区数据等 F3 + 后端契约成熟后再做。

### 0.2 v0.1 主要缺漏与原文修正

| # | v0.1 的问题 | 具体证据/影响 | v0.2 处理 |
| --- | --- | --- | --- |
| 1 | P0 完成度写得太满 | A4 “关闭后不再计算”实际只是 `showCounters` 隐藏 UI，Core 仍在算；A6 只统计从手牌打出的牌，`playOrder` 对召唤物为 nil，文档中的 `~` 兜底未实现 | 增加 §1.2 P0 审计；残留项改列 P0.1 |
| 2 | A1 资源更新假设错误 | 当前 archetype 表是随包静态 JSON，只支持用户手工放覆盖文件；没有“随卡库下载一起更新” | F4 资源更新通道；A1.1 残留 |
| 3 | A3 注释与实现矛盾 | v0.1 写“奥秘列表按模式限制尚未做”，实际 `SecretHelper` 已有标准模式过滤、法术派系收窄、已触发排除；但“手动标记已触发”未做 | 更新状态；A3.1 残留 |
| 4 | A6 验收不准确 | 当前“入场顺序”只覆盖 `hand → play` 的 `playEvent`；召唤/衍生/开局随从无顺序 | A6.1：独立 summon 事件，统一入场序号 |
| 5 | B 数据契约缺关键字段 | 没有 `deck.cards`（只有 deck_hash）、rank、先后手/硬币、build/patch、对局起止时间、mulligan/draw/choice 明细 | §4.2 契约 v2；F1–F3 前置 |
| 6 | B15 公式不可直接使用 | v0.1 的 `drawnWinrate = (两个条件分子相加)/(两个条件分母相加)` 混用了不同条件概率；且未定义“抽到/起手/换后”口径 | §4.3 冻结指标定义；缺失数据不猜 |
| 7 | B13/B16 依赖 rank，但没有采集方案 | Power.log 当前样本中没有 rank/season；Firestone 依赖 Overwolf GEP，实现路径不可照搬 | F5 数据源矩阵；D2 单独设计 rank OCR/手工/API 等来源 |
| 8 | 选择/发现记录没有落地 | `DebugPrintEntityChoices` 目前只用于本地玩家身份；`ChoiceType` 实测只有 `MULLIGAN` / `GENERAL`，发现需要额外分类 | F3 统一 ChoiceRecord；A10 只展示有把握的结果 |
| 9 | 时间戳只被用于对局去重 | `Power.log` 每行有时间戳，但 `GameLogState` 没有存 `turnStartedAt` 等事件时间；A8/A9/回放都会被卡住 | F1 逐行时间戳 + 会话日期；A8/A9/A10/C21 共用 |
| 10 | 历史数据模型偏薄 | `MatchRecord` 没有 `startedAt/endedAt/localIsFirst/build/rank`；当前 `date` 是写入时间，不是开局时间 | F2 MatchContext + 历史 schema 迁移 |
| 11 | 缺少 Firestone App 功能 | 对手牌表导入、个人分析/筛选、卡组版本合并、段位曲线、卡组构建器、通知/直播模式 | A13、D1–D3、C23–C25 |
| 12 | 缺少模式扩展的完整范围 | 酒馆战棋只写了一个 MVP；竞技场、决斗、佣兵、成就/收藏的主数据源未验证 | C18–C24 拆阶段；先做数据源 spike |
| 13 | 后端只给了选型和骨架 | 没有校验/防滥用/限流/重放、raw 数据保留期限、删除入口、schema 版本、样本偏差、实验/回滚 | §4.4 后端规格；§4.12 数据质量与合规 |
| 14 | 工程验收不足 | 没有历史迁移、资源校验、真实日志回归语料、性能预算、隐私测试、发布前版本一致性检查 | §8–§10 质量与发布门禁 |
| 15 | 法律/数据授权没有提 | archetype 快照来源、HearthstoneJSON、Firestone 商标/代码/数据不可直接复制 | §8 数据与合规；风险 R1 |
| 16 | 当前测试命令/基线已变化 | v1.9.0 为 55 组 / 4136 条断言；`swift run --disable-sandbox EmberstoneSelfTest` 仍可用 | §1.3 更新命令和基线 |

### 0.3 Firestone 功能覆盖矩阵

> 参考：Firestone Features wiki（<https://github.com/Zero-to-Heroes/firestone/wiki/Firestone-features>，读取日期 2026-12-17）。只做功能对齐，不复制 Firestone 代码、数据或 UI 资产。
> 状态：✅ 已完成；◐ 部分完成；❌ 未实现；⏳ 已规划但依赖前置 spike/后端。

| Firestone 能力 | 当前状态 | 缺口/对应条目 |
| --- | --- | --- |
| 我方牌库/手牌/场面/其他 | ✅ | 现有双面板 |
| 对手已打出/已知手牌/已知牌库 | ✅ | 现有 |
| 对手已知手牌：抽牌回合、buff、锻造 | ✅ | A2 |
| 对手手牌未知牌/混合药剂/生成来源 | ◐ | A14（未知混合药剂、生成牌来源） |
| 对手牌表手动导入 | ❌ | **A13** |
| 奥秘候选、模式/派系收窄 | ✅/◐ | A3.1 已补候选手动排除/恢复；v1.3.1 起竞技场候选按 37.0 赛季系列池；更细的卡牌特例约束仍可追加 |
| 计数器（场攻、法术派系、任务等） | ✅ | A4.1 已补场攻、法术派系和任务进度；更多细分项按需追加 |
| 最大法力/生命、战棋金币 | ◐ | A5；战棋金币在 C18 |
| 随从入场顺序 | ✅ | A6.1：全体入场事件，区分手牌打出/召唤衍生 |
| 协同高亮/相关牌/悬停手牌联动 | ✅ | A7/A11/A12；v1.3.1 起竞技场相关牌按 37.0 赛季系列池 |
| 关键牌回顾 | ❌ | **A8** |
| 回合计时器 | ✅ | A9；以日志时间显示，异常旧日志/回放不显示 |
| 发现/抽到统计 | ❌ | **A10 + B19** |
| 换牌统计/建议 | ❌ | **B14**（依赖 F3） |
| 天梯环境/卡组胜率、段位筛选 | ❌ | **B13**（rank 阻塞） |
| 卡牌级换牌/抽到/发现胜率 | ❌ | **B15 + B19** |
| 个人统计、对局筛选、卡组版本合并 | ◐/❌ | 现有仅历史列表；**D1/D3** |
| 段位/赛季曲线 | ❌ | **D2**（rank 来源阻塞） |
| 卡组构建器 | ❌ | **C23** |
| 酒馆战棋、英雄选择/对手/战斗赔率 | ❌ | **C18**（分阶段；模拟器单独立项） |
| 竞技场 run、选牌、卡牌统计 | ❌ | **C19 + B17** |
| 决斗、佣兵 | ❌ | **C20** |
| 乱斗 | ❌ | **B18** |
| 回放/逐回合复盘 | ❌ | **C21** |
| 成就、收藏、开包/保底 | ❌ | **C22a/C22b**（数据源先 spike） |
| 通知（轮到我）、直播模式/隐藏名字 | ❌ | **C25** |
| Twitch/Discord/游戏内贴屏 | ❌ | **C24/C25**（低优先级） |

### 0.4 本版新增/修改一览

- 新增 **F1–F6**：时间戳、MatchContext、ChoiceRecord、资源更新、日志数据源矩阵、事件/数据版本与迁移。
- 修正 P0 审计，新增 **A6.1/A3.1/A1.1/A4.1** 等残留项。
- 新增 **A13** 对手牌表导入、**A14** 动态效果/未知生成牌、**A15** 单机 AI 对手牌表自动导入（低优先级）。
- 新增 **B18** 乱斗、**B19** 发现/抽到统计；补全 B13–B17 的实现依赖。
- 新增 **D1–D3**：个人分析、rank/赛季曲线、卡组版本合并。
- 扩展 C18–C24，新增 **C25** 通知/直播模式/可定制化。
- 增加后端 v2 契约、指标定义、合规、测试、CI、性能、风险登记和开放问题。
- v1.2.1 修复：BE 系列涉及新版克苏恩的牌（含德鲁伊「奥术封印」）关联到「克苏恩，帝国之眼」BE_013，而不是旧版克苏恩令牌。
- **v1.3 P0.1 收尾**：A1.1 证据列表与原型表下载更新；A3.1 奥秘候选手动排除；A4.1 场攻/法术派系/任务进度计数器；A6.1 全体入场事件与来源区分。自测 45 组 / 3987 条断言。
- **v1.3.1 竞技场关联修复**：相关牌按 37.0 赛季系列池筛选（不含 CORE_HIDDEN），发现奥秘按来源职业收窄；自测 46 组 / 3997 条断言。
- **v1.4 三套环境数据**：标准、狂野、竞技场独立系列池进入 `CardDB.Info.formatPools`，支持三个用户覆盖文件与分别在线更新；自测 47 组 / 4020 条断言。
- **v1.4.1 衍生/来源环境化**：`derivedCards` / `generatorCards` / 隐藏数量也按当前环境筛选；环境热更新后自动重算，无需手工改关系图；自测 47 组 / 4031 条断言。
- **v1.5 自动检查 + 37.2.2 平衡**：环境数据启动时与每 6 小时自动检查；`ArenaBalance` 记录全局禁选 36 张、职业例外 16 条、降频 2 张，并过滤相关牌/奥秘候选；自测 47 组 / 4041 条断言。
- **v1.5.1 自动更新源修复**：`raw.githubusercontent.com/.../refs/heads/main/...` 替代不带 refs 的 main 路径，避免 GitHub raw 缓存继续返回旧环境文件。
- **v1.5.2 随机全局法术**：全局影响不再只看手牌 `playEvents`，改看全部入场事件；弃明投暗式牌池替换被识别，CREATOR 来源显示为「由混乱触须释放」。自测 48 组 / 4048 条断言。
- **v1.5.2 签名/权限持久化**：打包脚本固定 Apple Development 证书指纹并拒绝静默 ad-hoc；`install_local_app.sh` 固定安装路径，旧 ad-hoc 授权可用显式 reset 迁移；requirement 实测前后一致。
- **v1.6.0 F1/F2 基础**：会话日期 + 行时间的绝对时间戳、跨午夜、开局/结束/回合开始/最近事件；历史 v2 信封、旧数组迁移备份、真实时间和先后手上下文。自测 50 组 / 4065 条断言。
- **v1.7.0 F3/A10/C19.1/A14**：选择日志解析与分类、`discoverRecords`；竞技场轮次战绩；通用「上一张…牌」动态关联。自测 53 组 / 4107 条断言。
- **v1.8.0 A8/F3/A10**：关键牌资源与回顾；本地 choices 归档；结算后的本局发现展示。自测 54 组 / 4122 条断言。
- **v1.9.0 D1 MVP**：本地打法画像（职业/先后手/平均回合与时长/换牌保留率/最常保留牌）。自测 55 组 / 4136 条断言。
- **v1.10.0 竞技场选牌/套牌编辑器/符文**：`Arena.log` 实时解析选牌，套牌编辑器右侧 OCR 实时读取卡牌，死亡骑士符文需求按每色最大需求计算并显示。自测 58 组 / 4173 条断言。
- **v1.10.1 官方符文图标**：用鲜血菱形、冰霜圆形、邪恶方形官方图标显示符文槽；优先读取游戏顶部实际符文，回退卡牌需求。自测 59 组 / 4178 条断言。
- **v1.10.2 自动申请屏幕权限**：启动或用户开启自动跟随时调用系统申请，不再只靠手动从列表 + 添加；未授权仍显示按钮。自测仍为 59 组 / 4178 条断言。
- **v1.10.3 编辑器防闪**：OCR 缺失空格统一为「自定义 死亡骑士」；符文槽固定扫描区域 + 两帧确认、三帧后才退出编辑器状态。自测 59 组 / 4179 条断言。
- **v1.10.4 观战全局效果**：观战牌库空/FATIGUE 标签未出现时提前显示疲劳，并记录伊莉达·寻罪（4/7/7）的虚空抽牌效果与来源。自测 59 组 / 4183 条断言。
- **v1.10.5 默认记牌器页面**：客户端启动即显示记牌器「等待对局」页面；没有对局时只显示右侧我方，不再显示空的左侧对手面板。自测 59 组 / 4183 条断言。
- **v1.11.0 A8 关键牌在线更新**：控制台「更新关键牌」下载并校验 `key_cards_zhCN.json`，原子替换；用户覆盖优先；失败保留旧表。自测 60 组 / 4190 条断言。
- **v1.11.1 F1 事件时间戳**：PlayEvent / SummonEvent / CardRemovalEvent / StartOfGameEvent 记录绝对 `at`；关键牌回顾与发现行显示 `HH:mm:ss`。自测 61 组 / 4195 条断言。
- **v1.12.0 C21 逐回合回放 MVP**：自动录制可见快照、`replays/*.jsonl`、控制台列表与时间轴查看器（上一/下一节点、上一/下一回合、0.5/1/2× 播放）；只保存日志可见字段。自测 62 组 / 4209 条断言。

---

## 1. 当前基线（v1.12.0）

### 1.1 现有架构

```
Hearthstone Logs/
  Power.log ──► LogMonitor（增量读取/切换/截断保护）
  Decks.log ──► DecksLogParser（收藏卡组、本次选中/竞技场套牌）
        │
        ▼
PowerLogParser ──► GameLogState（实体表、标签、区域变化、玩家身份、模式、全局效果）
        │                  └─（待补）逐行时间戳、选择记录、对局上下文
        ▼
GameSnapshotBuilder.build(state:) ──► GameSnapshot（UI 唯一数据源）
        │
        ▼
AppModel ──► OverlayViews / OverlayTabs / EffectsPanel / Dashboard
        │
        ├──► recordMatch() ──► history.json ──► DeckWinStats / 卡组详情
        └──►（待补）ChoiceStore / ReplayStore / MatchContext / CommunityUpload
```

核心原则仍然是：**Core 层不依赖 AppKit/SwiftUI；UI 只读 GameSnapshot；不能为了 UI 在 View 中重新解析日志。**

### 1.2 P0 实现审计（截至 v1.12.0）

| 项 | 当前状态 | 现有实现 | 残留/需修正 |
| --- | --- | --- | --- |
| A1 对手原型 | ✅ | `OpponentArchetypes.swift`；内置 `archetypes_zhCN.json`；用户覆盖文件；`OpponentDeckGuess`，阈值为证据 ≥4、score ≥5、领先 ≥2；证据徽章可点击展开吻合/超出卡牌列表；控制台可从项目仓库下载更新原型表（覆盖文件仍优先） | 数据授权待确认；key card 资源随 A8 建立后接入同一更新通道 |
| A2 手牌元数据 | ✅ | `HandCardItem`：`drawnTurn`、`buffAttack`、`buffHealth`、`isForged`；对手手牌行展示 | 未知生成牌/混合药剂、部分特殊状态后续由 A14 补 |
| A3 奥秘助手 | ✅ | `SecretHelper`；标准模式候选、派系收窄、已触发排除；候选行点击可手动排除/恢复（只影响本局 UI，不写日志） | v0.1 的“尚未按模式限制”已过时；更细的卡牌特例约束仍可补数据表 |
| A4 计数器 | ✅ | `CounterInfo`；疲劳、尸体、法强、挖宝、墓地、**场攻、法术派系、任务进度**；`showCounters` 仅控制显示 | **已决定**：关闭开关时 Core 仍计算，只为后续 A8/A10 复用与逻辑一致，不宣称省 CPU；战棋金币在 C18 |
| A5 峰值 | ✅ | `PlayerPeaks`（最大法力/生命）；Counter strip 展示 | 战棋金币（C18）；文档应说明这是最大生命而非当前生命 |
| A6 入场顺序 | ✅ | `SummonEvent` 记录所有进入 PLAY 的随从/地标；`MinionInfo.playOrder` 按玩家连续编号，`entryFromHand` 区分手牌打出/召唤衍生；含回手再入场 | 无（A6.1 已完成）；更细的“来源牌/效果名”可后续扩展 |
| A7 协同高亮 | ✅ | `CardEffectSemantics` + `CardHoverWatcher` | 新语义规则持续补充 |
| A8 关键牌 | ❌ | 无 | 见 §3.2 |
| A9 回合计时 | ✅ 基础版 | `GameLogState.turnStartedAtSeconds` 由 GameEntity `STEP=MAIN_READY` 记录；标题栏 TimelineView 显示当前回合已用时间 | F1 完整绝对日期/跨会话时间仍待做；A9 计时器本身已交付 |
| A10 发现记录 | ❌ | 读取了 choices 行但未保存；未区分发现 | F3 + A10 |
| A11 生成/发现池 | ◐ | 候选池 UI 已做；无概率 | 概率只显示已知计数，不伪造 |
| A12 手牌悬停联动 | ✅ | 屏幕 OCR + CardHoverWatcher | 权限、性能继续回归 |

**定义**：P0 的“完成”指 A1–A6 的核心竖直切片完成；P0.1 已完成上表的局部残留收尾。现在进入 P1 余项（F1 剩余、F2、F3、A8、A10）。

### 1.3 开发命令、基线与约定

已验证的命令（2026-12-17，v1.12.0）：

```bash
swift build --disable-sandbox
script -q /dev/null .build/debug/EmberstoneSelfTest
# 或
swift run --disable-sandbox EmberstoneSelfTest
swift run --disable-sandbox stonedeck --demo-smoke 20
swift run --disable-sandbox stonedeck --snapshot /tmp/stonedeck-shots
```

约定：

1. **新字段三段式**：`GameLogState`（原始事件）→ `GameSnapshot`（展示快照）→ View。
2. **事件追加**：新功能不要只改最终状态；A8/A9/A10/回放需要事件序列和发生时间。
3. **日志兼容**：现代 `GameState.DebugPrintPower` 优先于 `PowerTaskList` 的重放；旧格式继续兼容。
4. **身份识别**：不要硬编码 `PlayerID=1`；复用 `resolvedLocalPlayerEntityID()` 与歧义保护。
5. **无数据就不显示**：不编造概率、不把推断写成确定值、不把未知牌当成已知牌。
6. **本地优先**：除已声明的卡牌库/卡图下载外，任何联网收集都必须是默认关闭的 opt-in；见 §8。
7. **演示与测试一致**：新 UI 加进 `DemoScript`/`SnapshotRenderer`；新 Core 字段加 `CoreChecks` 断言。
8. **文档与版本一致**：README、App 的版本号、`scripts/package_app.sh` 的 `VERSION`、Release notes 要同步。v1.1 曾出现界面仍显示 v1.0 的问题，纳入发布门禁。

---

## 2. 基础能力 F1–F6（所有后续功能的前置）

> 这一节是本版最重要的增补。没有 F1–F3，A8/A9/A10/B14/B15/B19/C21 都无法交付。

### F1 逐行时间戳与对局时钟

**现状（v1.6.0 绝对时间基础已落地）**：`PowerLogParser.feed` 解析每行当日秒数并记录 `turnStartedAtSeconds`；`LogMonitor` 传入 `Hearthstone_yyyy_MM_dd_HH_mm_ss` 会话日期，`PowerLogParser.setSessionStartDate` 把行时间组合为绝对时间，跨午夜按超过 12 小时回退自增一天。`GameLogState` / `GameSnapshot` 已暴露 `gameStartedAt`、`gameEndedAt`、`turnStartedAt`、`lastEventAt`，以及 `gameTypeRaw` / `formatTypeRaw` / `buildNumberRaw`。v1.11.1 起 PlayEvent / SummonEvent / CardRemovalEvent / StartOfGameEvent 已带可选 `at` 绝对时间（会话日期 + 行时间）；ChoiceRecord 原有 `startedAt` / `resolvedAt`；关键牌回顾和本局发现行显示 `HH:mm:ss`。C21 回放与回放时长仍待。

**实现方案**：

1. 在 `PowerLog` 解析层新增：
   ```swift
   public struct LogClock: Sendable, Hashable {
       public let absolute: Date?   // 会话日期 + 行时间；无法确定日期时为 nil
       public let secondsSinceMidnight: Double
   }
   ```
2. 从会话目录 `Hearthstone_YYYY_MM_DD_HH_MM_SS` 取得日期，从每行前缀 `D HH:mm:ss.fffffff` 取得当日时间；组合为 `absolute`。跨越午夜时，如果时间回退超过 12 小时，日期 +1。
3. `GameLogState` 增加：`gameStartedAt`、`gameEndedAt`、`turnStartedAt`、`lastEventAt`；`GameSnapshot` 暴露 `turnStartedAt`/`gameStartedAt`，可供 UI 与记录层使用。
4. `LogMonitor` 把「会话日期」和行传给解析器；不要在 View 解析时间字符串。
5. App 层计时器由纯函数驱动：
   - 只在 `phase == .playing` 且能确定当前回合起始时间时显示；
   - `TURN`/`CURRENT_PLAYER` 变化立即清零；
   - 若 App 在对局中途启动，当前回合起始时间未知，显示 `—`，等下一次换手再计时；
   - 演示/回放使用演示时钟，不混入真实时间；
   - 离开前台时可暂停刷新，回到前台按墙上时间重算。
6. 需要确认一个语义：计时器显示「当前行动方本回合已用时间」，还是只显示「我方回合」；先按 Firestone 目标显示当前行动方，并提供「仅我方回合」开关候选（F2 决策）。

**验收**：合成日志含 2 次换手，计时在换手处归零；中途启动不显示假 0；跨午夜时间正确；演示和回放不产生真实计时器副作用。

**风险**：Power.log 的时间戳只有时分秒、毫秒精度来自日志行；系统休眠/时钟回拨会导致墙上时间异常。应优先用日志事件时间计算，UI 刷新只负责显示，不在 UI 层修正业务时间。

### F2 MatchContext、历史 schema 与数据迁移

**现状（v1.6.0 已落地）**：`MatchRecord` 已移到 `Sources/EmberstoneCore/MatchHistory.swift`，并增加可选 `startedAt`、`endedAt`、`localIsFirst`、`gameBuild`、`gameTypeRaw`、`formatRaw`。`MatchHistoryCodec` 写入 `{ schemaVersion: 2, matches: [...] }`，读取兼容旧的裸数组；首次从旧数组升级时 `AppModel` 保留 `history.json.bak`。记录层使用 F1 的开局/结束时间而不是写入时的 `Date()`，`localIsFirst` 只有在能够确定一方先手时才记录，否则为 nil。历史行现在展示先手/后手、开局、结束时间。`rank` 仍留空（当前日志没有段位来源，见 F5）；v1.7.0 解析并保存 F3 选择记录，v1.8.0 落盘 `choices/<gameID>.json`；`replays` 仍待 C21。

**建议数据模型**（先 Core 后 App）：

```swift
public struct MatchContext: Sendable, Hashable {
    public let gameID: String
    public let startedAt: Date?
    public let endedAt: Date?
    public let build: String?
    public let gameType: String?       // GT_RANKED / GT_ARENA / GT_BATTLEGROUNDS ...
    public let format: String?         // FT_STANDARD / FT_WILD ...
    public let localIsFirst: Bool?
    public let localDeckKey: String?
    public let localHero: HeroClass
    public let opponentHero: HeroClass
    public let result: MatchResult
    public let turns: Int
    public let rank: RankSnapshot?     // 可选；来源未知时 nil
}
```

- 在 `MatchRecord` 增加**可选**字段以兼容旧 JSON：`startedAt`、`endedAt`、`localIsFirst`、`gameBuild`、`gameTypeRaw`、`formatRaw`、`rank`。旧记录缺字段时保持 `nil`，不伪造。
- 新版本历史文件建议使用带版本信封的格式：
  ```json
  { "schemaVersion": 2, "matches": [ ... ] }
  ```
  读取时同时支持旧的裸数组；首次写入升级前自动备份 `history.json.bak`（或版本化备份），写入失败保留旧文件。
- 相关数据分开存储，避免 `history.json` 成为万能文件：
  - `choices/<gameID>.json`（默认只存本地，见 F3）
  - `replays/<gameID>.jsonl`（C21）
  - `decks.json` 保持现有结构，必要时加版本字段。
- 记录层必须**在游戏结束时**使用对局开始时间与结束时间，而不是 `recordMatch` 的当前时间。
- `localIsFirst` 来自 `PlayerSnapshot.isFirst`；若开始阶段无法确定，记录为 nil。构造/狂野可根据硬币推断，但必须标为推断。
- `GameSnapshot` 可以新增 `matchContext` 或在 AppModel 组装 `MatchContext`；推荐 Core 提供纯函数，App 负责持久化与 UI。

**数据迁移影响**：`AppModel.loadHistory`、`deduplicateHistory`、`DeckStats.summarize`、所有历史筛选、上传契约；需要迁移测试：旧数组 → 新信封、旧无 rank 记录 → 缺省、重复清理后保留最早记录、编码回读一致。

### F3 ChoiceRecord：换牌、发现与其他选择

**现状（v1.8.0 解析/快照/落盘）**：新增独立的 `handleChoiceLog` 路径，解析 `GameState.DebugPrintEntityChoices`、`SendChoices`、`DebugPrintEntitiesChosen`；`GameLogState.choiceRecords` 保存选项、来源、玩家、选择及时刻，`GameSnapshot.choiceRecords` 用当前实体/卡库补齐隐藏卡牌与分类。`MULLIGAN` → mulligan；`GENERAL` 只有在来源卡文本含「发现/Discover」时才升级为 discover，其余保持 general；隐藏选项保持 `cardID = nil`，未知不猜。实测日志确认 3 选 1、5 选多张和隐藏选项均能解析，`discoverRecords` 只含本地且已作出的可信发现。对局结束时 `AppModel` 仅保存本地玩家的 `choices/<gameID>.json`（schemaVersion 1，安全文件名）。

**事件模型**：

```swift
public enum ChoiceKind: String, Codable, Sendable {
    case mulligan
    case discover
    case chooseOne
    case general
    case unknown
}

public struct ChoiceOption: Codable, Hashable, Sendable {
    public let entityID: Int
    public let cardID: String?      // 解析时可能未知；最终快照/落盘时再解析
    public let name: String?
}

public struct ChoiceRecord: Codable, Hashable, Sendable {
    public let gameID: String
    public let choiceID: Int
    public let playerEntityID: Int?
    public let playerIsLocal: Bool?
    public let rawType: String?     // 日志的 ChoiceType
    public let kind: ChoiceKind
    public let sourceEntityID: Int?
    public let sourceCardID: String?
    public let options: [ChoiceOption]
    public let chosenEntityIDs: [Int]
    public let chosenCardIDs: [String]
    public let turn: Int
    public let startedAt: Date?
    public let resolvedAt: Date?
}
```

**解析**：

- 新增独立处理路径，不要继续复用 `handleChoiceLine` 的“身份推断”逻辑：
  - `DebugPrintEntityChoices()`：解析 `id`、`Player`、`ChoiceType`、`CountMin/Max`、`Source`；记住当前 choice。
  - 随后的 `Entities[i]=[...]`：追加 option；保留 entityID，不强行解析隐藏卡牌。
  - `SendChoices()`：解析同 `id` 的 `m_chosenEntities[i]`，结束 choice；也处理 `DebugPrintEntitiesChosen` 作为补充。
- `ChoiceKind` 分类必须先于 UI：
  - `MULLIGAN` → `.mulligan`。
  - `GENERAL` 不能直接当“发现”；结合 Source 卡牌文本中的「发现/Discover」、选项数量、卡牌机制等分类；不够可信时 `.general`，不要假装是发现。
  - 至少保留原始 `rawType`，未来修正分类不需重放？
- 解析时未知 `cardID` 的实体要延后解析：在发送选择时、对局快照刷新时、甚至对局结束时尝试用 `state.effectiveCardID(for:)` 补齐；始终未知就保留 `cardID = nil`，并在统计里排除，而不是猜。
- 换牌的选择：`m_chosenEntities` 是“保留”的牌（具体语义用真实日志样本二次确认）；要同时记录初始手牌和最终保留，不能只记 kept。
- 存储：
  - A10 的展示可先用 `GameSnapshot.choiceRecords`（只暴露本地玩家、可信分类）。
  - B14/B15 需要落盘到 `choices/<gameID>.json` 或直接归入对局记录；上传时只传聚合/必要字段。
  - 对手的选择默认只保留供局内识别；上传统计默认只用本地玩家数据。
- 测试：构造 3 选 1、换牌、无选择/超时、隐藏 entity、`GENERAL` 但非发现、跨 logger 重复；验证不会污染本地玩家身份。

**验收门槛**：F3 未完成前，不实施 B14/B15/B19（否则只能做出没有数据来源的假功能）。

### F4 资源更新通道（卡库、原型、关键牌表、元数据）

**现状**：卡牌库更新是手动按钮（HearthstoneJSON）；archetype 表只有内置 + 用户覆盖；`Meta`/社区 JSON 尚无。v0.1 错误地说 archetype 会随卡库一起下载。

**方案**：

- 定义资源目录：`cards_zhCN.json`、`archetypes_zhCN.json`、`key_cards_zhCN.json`、`standard_sets.json`；每个文件独立版本。
- 远端清单 `manifest.json`：
  ```json
  {
    "schema": 1,
    "generatedAt": "2026-12-17T00:00:00Z",
    "minimumAppVersion": "1.2",
    "files": [
      {"name": "archetypes_zhCN.json", "sha256": "…", "url": "https://…", "required": false}
    ]
  }
  ```
- 下载到临时目录 → 校验大小/JSON 结构/哈希 → 原子替换 → 失败保留旧版本；记录来源与 `updatedAt`。
- 更新触发：
  - 卡牌库：保留现有手动按钮；
  - archetype/key cards：可在“更新卡牌库”时一起拉取；也可提供单独的“更新参考数据”；
  - 社区 meta：由 B 组单独 CDN，不与本地卡库耦合。
- 数据版本在 UI/诊断中可见；离线永远回退内置资源。
- 真实来源/授权见 §8；不要未经许可直接把 Firestone 的 JSON 作为官方自动更新源。

### F5 数据源可行性矩阵（必须先做 spike）

| 数据 | 当前来源 | 现状结论 | 可能方案 | 影响的条目 |
| --- | --- | --- | --- | --- |
| 对局事件、区域、标签、选择 | Power.log | 可用；但 choices/时间戳未入库 | F1/F3 解析 | A8/A9/A10/B14/B15/C21 |
| 模式、build、先后手 | Power.log（`GameType`/`FormatType`/`BuildNumber`、`FIRST_PLAYER`） | 可用；先后手需记录 | F2 | B13/B16/D1 |
| 换牌初始手牌/保留 | Power.log choices | 需要 F3；部分实体可能隐藏 | F3 + 样本验证；未知不统计 | B14/B15 |
| 玩家段位/赛季/传说 | **当前日志未发现** | **不可假设** | ① 大厅 OCR（需用户授权）② 手动录入/赛季选择 ③ Blizzard API/OAuth（评估中）④ 未来日志字段 | B13/B16/D2 |
| 卡组列表 | Decks.log | 收藏卡组/选中/竞技场开始可用 | 现有；对手牌表需 A13 | A13/D3 |
| 竞技场选牌/run | Power.log / 其他 logger 未验证 | 需真实样本 | 先抓 `Arena` 相关日志；再做 parser | C19/B17 |
| 酒馆战棋 | Power.log（GameType 可识别） | 结构与 constructed 不同，未验证 | 独立 `BattlegroundsLogParser`；先抓样本 | C18 |
| 决斗/佣兵 | Power.log / 其他 logger | 未验证 | 独立 parser/样本 | C20 |
| 成就、收藏、开包 | 不在当前 Power.log | 不可从当前日志直接获得；`Achievements.log` 可能记录开包/获得新卡（需 spike） | 先做数据源 spike；Mac 无 Overwolf GEP | C22a/C22b |
| AI 对手卡组 | 单人模式日志未验证 | 高风险 | 先找日志线索；否则不做 | A15 |

**结论**：rank、collection、achievements 和部分模式数据不能“默认有”。在做 UI 和后端之前，先用真实日志证明数据可得；否则将这些功能标记为不可用/手工导入，而不是凑数据。

### F6 数据版本、日志与迁移

- 所有新文件/接口带 `schemaVersion`；写入原子，失败回滚；读取时兼容旧版本。
- 日志/错误报告：默认不上传；若未来增加崩溃/解析错误上报，必须 opt-in、去标识、仅含足够定位的上下文。
- 资源、卡库、历史、回放、上传队列、缓存各有独立版本；发布前检查它们与 App 版本兼容。
- 迁移测试纳入 `CoreChecks`：旧历史、旧 decks、旧 settings、旧资源缺字段。

---

## 3. A 组：局内追踪（本地优先）

### 3.1 P0.1 收尾项

| 项 | 工作 | 验收 |
| --- | --- | --- |
| A1.1 | ✅ **v1.3 完成**：archetype 资源可从项目仓库下载并热替换；证据徽章可点击展开完整吻合/超出卡牌列表；测试覆盖证据数量与下载资源优先级。key card 资源待 A8 建立后接入 | 资源更新失败回退；证据≥4 阈值不变；用户覆盖仍优先 |
| A3.1 | ✅ **v1.3 完成**：候选行点击手动排除/恢复（只影响本局 UI，不改日志事实、不写上传）；派系收窄沿用现有 `X奥秘` 文本规则 | 手动标记不清空真实候选集合；新一局清空 |
| A4.1 | ✅ **v1.3 完成**：`showCounters=false` 仍继续在 Core 计算（只在 UI 隐藏，便于 A8/A10 复用）；新增场攻、法术派系、任务进度计数器 | 关闭开关不崩溃；场攻/法术派系/任务测试通过 |
| A6.1 | ✅ **v1.3 完成**：新增 `SummonEvent`（所有进入 PLAY 的随从/地标）；统一入场序号并区分 `entryFromHand`；回手再入场计新序号 | 召唤物、token、开局随从有顺序；来源区分测试通过 |

> P0.1 于 v1.3 收尾；自测 45 组 / 3987 条断言。v1.8.0 已建立 key_cards 资源并落地 A8；v1.11.0 已接入关键牌表手动在线更新（下载→校验→原子安装）；统一 manifest/哈希清单仍待 F4。

> A1–A6 的详细原始设计仍见 v0.1；本版只给出需要修正的残留。

### 3.2 A8 关键牌回顾

- **现状（v1.8.0 已落地）**：新增 `Resources/key_cards_zhCN.json`（13 条中文关键牌，带 reason/mode/priority）与 `KeyCardReviewBuilder`；支持 `cards/key_cards_zhCN.json` 用户覆盖。对局结束后的我方面板在结算结果下方显示可折叠「关键牌」节（无条目时不占高度），覆盖双方、显示回合/来源/理由，同一侧同牌合并次数；资源外由 `globalEffects`/`startOfGameEffects` 自动补充并标「全局/开局」。演示局已覆盖 `CORE_EX1_383`/`CORE_OG_229`/`CORE_CS2_032`；测试 `keyCardRecapFromDemoAndMerge`。v1.11.0 已加入「更新关键牌」在线更新（用户覆盖 > 下载 > 内置，失败保留旧表）。
- **目标**：对局结束/结算条列出本局关键牌与回合，类似 Firestone “game-changing cards”。
- **数据**：`GameLogState.playEvents` 已有所有 `hand → play`（对双方）；`GameSnapshot` 需要新增 `localPlayed` 或统一 `playedEvents`（除非 UI 只展示对手的现有 `opponentPlayed`）。
- **关键牌定义**：
  - `Resources/key_cards_zhCN.json`：`{cardID, reason, mode, priority}`；只收录对局面有全局/节奏影响且值得回顾的牌；
  - 首批人工列表（如露娜的口袋银河、雷诺、任务线完成、全局效果牌）；不要用“所有传说牌”冒充关键牌；
  - 纯局部/生成牌如果没有资源条目，可通过 `globalEffects`/`startOfGameEffects` 自动补充；但必须说明来源。
- **事件**：使用 F1 时间、`PlayEvent.turn`；若一张牌由发现获得再打出，记录的是打出时刻；如需要追踪变化，记录该实体首次揭示/打出。
- **UI**：`TrackerResultStrip` 下方可折叠区「关键牌」；无关键牌不占高度；25 秒后切回套牌详情的既有行为不变；切换时不重置。
- **验收**：演示局至少一张关键牌；对局只出现一次的同牌合并；无关键牌不破高度；真实日志覆盖对手/我方。
- **风险**：主观名单和版本更新；资源数据授权；F1 未完成时回合/时间不准。

### 3.3 A9 回合计时器（✅ 基础版已实现）

- 当前实现：GameEntity `STEP=MAIN_READY` 记录当日秒数；标题栏 `TimelineView` 显示当前行动方本回合已用时间；异常超过 1 小时的旧日志/回放自动隐藏，演示不显示。Core 测试覆盖 `MAIN_READY` 重置。
- 剩余：F1 的绝对日期/逐事件时间；离开前台暂停刷新；计时显式开关（若需要）。计时语义“日志时间”，不保证与服务器毫秒一致。

### 3.3.1 相关牌按模式环境筛选（v1.3.1）

- **问题**：竞技场被当成“显示全部相关牌”，`泰坦锻造陷阱` 会列出旧系列的狂野猎人奥秘；同时“发现一个奥秘”没有按来源职业收窄，混入了法师奥秘。
- **当前修复**：
  - 新增 `ArenaRotation`（`Sources/EmberstoneCore/StandardRotation.swift`）：37.0 赛季（2026-10-13 起）系列池为 `BE`、`TIME_TRAVEL`、`TITANS`、`WILD_WEST`、`ISLAND_VACATION`、`CORE`、`EVENT`；`CORE_HIDDEN` 是核心系列储备，不属于当前 Core Set。支持 `~/Library/Application Support/Emberstone/cards/arena_sets.json` 覆盖。
  - `CardDB.relatedPool(of:standardOnly:arenaOnly:)`、`CardDB.secretCards(for:standardOnly:arenaOnly:)` 和 `SecretHelper.candidates(arenaOnly:)` 使用同一竞技场环境；`GameSnapshotBuilder` 按 `PlayMode.arena` 传入。
  - 卡牌文本“发现一张奥秘”未写职业且未写“任意职业/另一职业”时，按来源职业收窄；因此猎人的泰坦锻造陷阱只出猎人奥秘。`CardEffectSemantics` 新增 `anyClass` 以保留“任意职业”文本的宽池语义。
  - 详情浮窗在竞技场显示“相关牌按竞技场当前环境筛选”，并显示隐藏的系列外数量。
  - 回归测试：竞技场 `TTN_302` 的相关牌与奥秘候选恰为 6 张猎人奥秘（4 张 `CORE`、1 张 `TIME_TRAVEL`、1 张 `TITANS`）；旧版/核心储备/法师奥秘被排除；`arenaRotationCardPool` 组 46/46、3997 条断言通过。
- **来源（2026-12-17 核对）**：官方 [37.0 Patch Notes](https://hearthstone.blizzard.com/en-us/news/24301454) 的 Arena Updates 列出该赛季系列；[37.2.2 Patch Notes](https://hearthstone.blizzard.com/en-us/news/24323167/3722-patch-notes) 只有单卡调整，没有系列轮换。下一次赛季轮换需更新 `ArenaRotation.defaultSets` 或让用户覆盖 `arena_sets.json`。
- **边界**：37.2.2 的单卡禁选/职业例外/降频详见 §3.3.3；v1.4.1 已将衍生牌/来源也接入三套环境池。

### 3.3.2 标准 / 狂野 / 竞技场三套环境数据（v1.4 / v1.4.1 / v1.5 / v1.5.1）

- **数据模型**：新增 `Sources/EmberstoneCore/FormatPools.swift` 的 `CardFormat`、`FormatPool`、`FormatPools`、`FormatPoolStore`。每份记录包含 `format`、`season`、`updatedAt`、`sets`；三个环境不再共用 `standardOnly` 一个布尔值。
- **进入 CardDB**：`CardDB.Storage` 与 `CardDB.Info` 保存 `formatPools` / `standardSets` / `wildSets` / `arenaSets`。`CardDB.relatedPool(of:standardOnly:arenaOnly:wildOnly:)`、`secretCards`、`derivedCards(of:standardOnly:arenaOnly:wildOnly:)`、`generatorCards(...)`、`hiddenDerivedCount`、`hiddenGeneratorCount` 与 `SecretHelper.candidates` 使用当前存储中的对应池；`PlayMode.wild` 现在按狂野池筛选，标准/竞技场仍按各自池。
- **随包资源**：`Resources/format_standard.json`、`format_wild.json`、`format_arena.json` 分别记录；用户覆盖文件为 `cards/standard_sets.json`、`wild_sets.json`、`arena_sets.json`。优先级：用户覆盖 > 随包资源 > 代码内置回退。
- **默认内容**：标准 = 当前 2026 标准年系列；竞技场 = 37.0 赛季（2026-10-13 起）7 系列；狂野 = 当前卡牌库中的可构筑系列（不含 `CORE_HIDDEN` 核心储备和 `HERO_SKINS` 英雄皮肤，共 47 个系列）。狂野列表是客户端可用卡池，不代表官方每个补丁的禁卡表。
- **实时更新**：控制台「卡牌数据库」卡片有「更新环境数据」；`AppModel.updateFormatPools()` 可手动触发，`refreshFormatPools(manual:)` 在 App 启动时与每 6 小时自动检查一次。每次依次下载项目仓库 `refs/heads/main` 的 `format_standard.json` / `format_wild.json` / `format_arena.json`，每个文件独立校验（格式标签、非空 sets），分别写入用户覆盖文件；数据有变化时调用 `CardDB.reloadFromDisk()` 热替换，当前界面与相关牌/衍生牌/生成来源/奥秘候选立即重算，失败文件保留旧数据。
- **测试**：`formatPoolsAreIndependent` 覆盖三套池互不相同、标准/竞技场均为狂野子集、`CardDB.Info.formatPools` 与集合一致、狂野相关牌/奥秘候选、临时用户文件覆盖与拒绝错误格式；新增自定义 CardDB 测试验证衍生牌/生成来源/隐藏数按环境筛选、父卡令牌继承；`arenaRotationCardPool` 继续覆盖竞技场 6 张猎人奥秘。48 组 / 4048 条断言通过。
- **边界**：下载源是 stonedeck 仓库的资源快照，不是 Blizzard 官方 API；标准/狂野/竞技场赛季变化时需要更新仓库 JSON（或用户手工覆盖）。自动检查依赖网络，离线时保留旧数据；没有逐分钟轮询。

### 3.3.3 37.2.2 竞技场单卡平衡（v1.5）

- **数据**：`FormatPool.arena.balance`（`ArenaBalance`）随 `format_arena.json` 下载；`source=37.2.2`、`updatedAt=2026-12-10`。当前记录全局禁选 36 张、职业例外 16 条、降频 2 张（`VAC_514`、`BE_285`）。
- **规则**：`ArenaBalance.isAllowed(cardID:sourceClasses:)` 先应用全局禁选，再应用职业例外（例如 `WW_435` 只允许猎人，`WW_025` 允许法师/萨满）。“非武器职业”按当前竞技场池中拥有武器的职业解析为 8 个职业（PALADIN、PRIEST、SHAMAN、HUNTER、WARRIOR、DEMONHUNTER、ROGUE、DEATHKNIGHT）。来源是中立/未知时只应用全局禁选，不用职业例外推断。
- **应用**：`CardDB.relatedPool(...arenaOnly:true)` 与 `secretCards(...arenaOnly:true)` 使用该平衡数据（并作用于竞技场奥秘候选）；禁选或职业不允许的牌不进入候选，降频只记录、不改变是否出现。降频数量在控制台卡牌数据库卡片显示。
- **测试**：`formatPoolsAreIndependent` 验证实际数据数量、职业例外判定，以及自定义竞技场来源按职业过滤禁选/受限随从。自测 47 组 / 4041 条断言通过。
- **边界**：模型记录的是 37.2.2 公布的静态名单；新补丁改变禁选/降频时需更新 `format_arena.json`。本版本未实现按降频权重模拟抽牌概率（那属于竞技场选牌模拟），仅保存并展示该名单。

### 3.3.4 本地更新时的签名与屏幕录制权限（v1.5.2）

- **结论**：TCC 的屏幕录制授权绑定代码签名身份（designated requirement），不是 UserDefaults，也不能由 App 自动绕过。只要更新前后使用同一 bundle ID 与同一张 Apple Development 证书，macOS 视为同一 App，授权可跨版本保留。
- **本次加固**：`scripts/package_app.sh` 固定优先使用 SHA-1 `F7B9BFAC3501A8DF1DD06219B3A92FCE99ECF128` 的 Apple Development 证书，并显式 `--identifier app.emberstone.mac`；找不到证书时默认拒绝 ad-hoc 构建（仅 `ALLOW_ADHOC=1` 可临时构建）。这样不会再因 cdhash 变化被当成新 App；签名后会打印 designated requirement 供核对。
- **安装路径**：新增 `scripts/install_local_app.sh`，默认安装/覆盖到 `/Applications/stonedeck.app`（不可写则 `~/Applications`），支持传 App/zip；`--reset-screen-permission` 仅供从旧 ad-hoc 授权迁移时手动清理一次。以后更新用同一脚本覆盖同一路径。
- **旧授权迁移**：如果早期 ad-hoc 版本的 TCC 记录把 cdhash 固定，系统设置里可能显示开启但新版本仍提示未授权；需要一次性执行上述 reset 后重新授权，这是旧记录的迁移，之后稳定签名版本之间更新不再需要。此次没有自动运行 `tccutil reset`。
- **音频**：屏幕捕获配置为 `capturesAudio = false`；App 没有麦克风/系统音频授权请求。macOS 26 的权限页面名称是「屏幕与系统音频录制」，界面文案已同步说明；录音开关误显的是系统合并命名。
- **验证**：通过代码签名 requirement 对比（同一 bundle ID + 同一 Apple Development 证书）确认更新前后 requirement 一致；实际 TCC 授权仍需在 macOS 首次安装时由用户点选。没有把“重新安装后一定不会弹”当成已完成的人工 TCC 测试。

### 3.4 A10 发现/选择记录（本地）

- **现状（v1.8.0 已落地）**：`GameSnapshot.discoverRecords` 过滤本地玩家、可信 discover、确实选中（超时/未选不计）；`ChoiceRecord` 保留选项 ID 与可解析的卡牌 ID。`AppModel` 落盘本地 `choices/<gameID>.json`；结算后的我方面板有「本局发现」节，显示已选牌、来源和回合，隐藏牌显示「未知发现」。社区统计/胜率展示仍需 B17/B19。
- 依赖 F3。`ChoiceRecord.kind == .discover` 的记录进入 `discoverRecords`；`MULLIGAN` 单独留存给 B14；`.chooseOne`/`.general` 不混入发现统计，除非以后有明确分类。
- Core 提供 `GameSnapshot.discoverRecords`（只含本地玩家、已分类）；选择选项在最终解析时可补齐。
- 局内展示（Firestone 风格“发现时查看统计”）需要 B19 的社区数据；A10 先做**本地历史/结算**，不要在没有数据时显示“胜率”。
- 数据落盘：本地 `choices` 与 MatchRecord 关联；默认不进入上传，除非 opt-in。
- 验收：3 选 1 样例、MULLIGAN 排除、隐藏选项不误显示、超时不产生选中记录。

### 3.5 A13 对手牌表手动导入（新增，直接对齐 Firestone）

- **目标**：对手已知/疑似牌表可由用户手动导入，显示其牌库组成；不改变“从日志确认”的语义。
- **数据模型**：
  - `OpponentDeckPlan { deckKey/archetypeID?, name, cards: [String:Int], source: .manual/.archetype/.log, importedAt }`
  - `GameSnapshot` 增加 `opponentDeckPlan` 或复用 `opponentKnownDeck` 但标注来源/完整度。建议新增字段，避免把推断与导入混在一起。
- **交互**：
  - 控制台/对手面板菜单「导入对手牌表」：粘贴卡组代码/文本；
  - 当前对手牌表要显示「手动导入」徽章；可清除；
  - 跨局保留最近对手牌表（按卡组识别或用户选择），新对局默认不自动猜测；
  - 与 A1 原型推测并存：手动导入优先，显示“已导入牌表”；A1 推断仍可显示但降级。
- **剩余牌库算法**：已确认抽到/打出/进入手牌的牌从对手牌表扣除；未知牌位置仍按未知处理；不要把导入牌表的所有牌直接当成“已抽到”。
- **验收**：导入 30 张牌表→牌库列表显示 30 张；对手已打出 3 张→对应剩余减少；未知牌不因导入而被误当作已确认；新对局清理/更新。
- **风险**：用户导错牌表；对手牌表版权/隐私（本地，不上传）；不要将该数据作为上传字段。

### 3.6 A14 动态效果与未知生成牌

- **现状（v1.7.0 部分）**：新增 `DynamicCardLink`，通用解析「你/你对手使用的上一张…牌」文本，按打出顺序、费用、随从/法术/武器/地标、亡语、另一职业、对手来源和「紧邻上一张」条件找出关联牌；`PlayEvent` 已记录打出时的 `cost`/`cardID`。悬停命中时行高亮并显示「关联」徽章，缺失时补「关联牌」节。实机日志验证「宠物鹦鹉 → 追踪术」；覆盖 11 张现有同类卡牌。这只是 A14 的确定性引用子集，其余生成池/未知牌规则仍待做。
- **目标**：Firestone 会对 Tess、Fizzle、Mixtape 等牌给出“打出后会出现什么/当前生成池”；并标记未知混合药剂等。
- **问题**：这类效果多为**牌面特例**，没有通用日志字段；不能靠一个“随机”文本规则全推断。
- **方案**：
  - 先做 `DynamicEffectRule`：`sourceCardID -> closure/描述`，使用 CardDB 文本、当前模式、战场/手牌/牌库状态计算候选池；规则以 Swift 代码 + 静态数据维护（不适合放进不可执行的 JSON）。
  - 首批只做 5–10 张高价值牌；明确记录 `known`（日志确认）与 `possible`（推演）。
  - 手牌/牌库生成牌带 provenance：创建来源、生成池版本；未知混合药剂标记为“未知生成牌”。
  - 没有确定的池大小时只显示候选卡列表/数量，不显示百分比。
  - 规则必须带测试样本；Firestone 功能只作目标，不复制其内部规则代码。
- **验收**：至少 5 张效果在演示/合成日志中可展示；未知牌不显示确定名称；模式（标准/狂野）影响池；目标牌退环境后规则可降级。
- **优先级**：P2；比 A8/A9/A10 更依赖持续维护。A11 的静态候选池已有基础，可复用。

### 3.7 A15 单机 AI 对手牌表自动导入（低优先级/先 spike）

- Firestone 可在 Dungeon Run/Book of Heroes 等 PvE 模式自动导入对手牌表。
- 先找日志线索（实体/HIDDEN 卡、Decks.log 是否含 PvE 牌表）；没有证据就不立项，别假装能自动读取。
- 若可行：新增 `AiOpponentDeckSource`，导入后走 A13 的显示；与 PvP 的对手牌表隔离。

---

## 4. B 组：社区数据（后端）

### 4.1 原则

- 个人统计、回放、发现/换牌明细继续本地；社区聚合只在 opt-in 后上传。
- 上传内容必须是最小必要数据：**无 BattleTag、无 GameAccountId、无对手名、无原始日志、无截图、无 IP 持久化**。
- 默认关闭；首次说明；可随时关闭；本地队列可清空；服务端可删除（按匿名 submission token 或保留期自动删除）。
- 任何社区数字必须显示样本量与时间范围；样本不足显示 `—`；不能显示“伪概率”。
- 先验证数据源，再做 UI；先有数据契约，再做后端。

### 4.2 上传契约 v2（建议）

```json
{
  "schema_version": 2,
  "match_id": "uuid-v4",
  "client": {
    "app": "stonedeck-macos",
    "app_version": "1.2",
    "game_build": "258741",
    "game_type": "GT_RANKED",
    "format": "FT_STANDARD"
  },
  "started_at": "2026-12-17T10:00:00Z",
  "ended_at": "2026-12-17T10:14:02Z",
  "duration_seconds": 842,
  "mode": "ranked_standard",
  "local": {
    "hero": "DEMONHUNTER",
    "is_first": false,
    "deck": {
      "hash": "sha256:...",
      "cards": [{"card_id": "CORE_...", "count": 2}],
      "size": 30
    }
  },
  "opponent": { "hero": "PRIEST" },
  "result": "win",
  "turns": 16,
  "rank": {
    "season": null,
    "tier": null,
    "stars": null,
    "legend_rank": null,
    "source": "unknown"
  },
  "mulligan": {
    "initial_hand": ["..."],
    "kept": ["..."],
    "returned": ["..."]
  },
  "draws": [
    {"card_id": "...", "turn": 3, "source": "draw"}
  ],
  "choices": [
    {"choice_id": 3, "kind": "discover", "turn": 3, "source_card_id": "...",
     "options": ["..."], "chosen": ["..."]}
  ]
}
```

关键点：

- **必须上传完整可还原的 `deck.cards`**（或先单独上传 deck 定义，再由服务端按 hash 复用）；只有 `deck_hash` 无法做 B13 的 meta 卡组展示和 B15 的卡牌级统计。这是 v0.1 最大的契约缺口。
- `rank` 允许全 null/unknown；不伪造；服务端不得把 null 归入具体段位。
- `mulligan`、`draws`、`choices` 只有 F3 后才可能完整；缺失时整体排除对应统计，而不是当成空数组参与分母。
- 不上传 `opponent.name`、`opponent.account_id`、`local.account`、原始 `Power.log`。`game_build` 用于按补丁切数据。
- `schema_version` 必须递增；服务端保留 v1 解析一段时间，未知字段忽略但校验必填字段。
- 上传以 batch 请求（最多 N 场）发送，压缩；服务端按 `match_id` 幂等。

### 4.3 指标定义（先冻结，再实现）

v0.1 的 B15 公式把“抽到后获胜”和“换牌后在手获胜”两个不同条件相加，不能直接当指标。必须先与 Firestone/HSGuru 的口径确认，并在代码/测试中冻结版本：

| 指标 | 建议定义（针对**牌组中包含该牌**的场次） | 备注 |
| --- | --- | --- |
| `keep_rate` | 保留该牌的场次 / 起手持有该牌的场次 | 只统计有 choice 记录的场次 |
| `mulligan_winrate` | 换牌后手中有该牌并获胜的场次 / 换牌后手中有该牌的场次 | 是否包含换入牌要统一；v0.1 的“kept/returned”必须明确 |
| `mulligan_impact` | `mulligan_winrate - deck_winrate` | 相关非因果；以 tooltip 说明 |
| `drawn_winrate` | 对局中后来抽到该牌并获胜的场次 / 对局中后来抽到该牌的场次 | “后来抽到”是否排除起手必须冻结；不能与 mulligan 混算 |
| `drawn_impact` | `drawn_winrate - deck_winrate` | 口径需与 Firestone 对齐 |
| `discover_winrate` | 该牌作为发现选项（或选中）后的胜率 | 要分别定义 option 与 chosen，不合并 |
| `deck_winrate` | 胜 /（胜 + 负） | 平局不计入分母 |
| 展示样本 | 每项显示 `N`、时间窗、补丁、模式、段位范围（若有） | 少于阈值显示 `—`；建议同时给 Wilson 95% 区间 |

**规则**：未确认的指标不上线；如果用本地数据计算，UI 明确“本机样本”；社区样本标明“社区样本，N 局”。阈值不临时调整；阈值/公式要有单元测试。

### 4.4 后端推荐架构与边界

**推荐先把客户端和后端解耦：**

```
客户端（opt-in）
  ├─ UploadQueue（本地 JSONL，失败重试）──► POST /v1/matches (batch)
  ├─ 本地个人统计（不联网）
  └─ 定期 GET stats manifest / latest JSON（CDN，离线缓存）
后端
  ├─ 校验/限流 → 原始对象存储
  ├─ Queue/定时任务 → 聚合（按全局/模式/补丁/段位/时间窗）
  ├─ 物化聚合 → 静态 JSON（CDN 长缓存）
  └─ 删除/保留期任务
```

- **选型建议**：
  - 海外/低运维 MVP：Cloudflare Workers + R2 + Queues + D1（或 Supabase Postgres 做聚合）；静态 JSON 放 R2 + CDN。
  - 中国大陆优先：腾讯云 SCF + COS + CDN + 托管 PostgreSQL；需要单独测跨区延迟与备案/合规。
  - 先做本地 mock 与契约测试，等样本/用户量再决定，不在 P1 阶段搭生产后端。
- **接口**：
  - `POST /v1/matches`：校验 schema、大小、批次；按 match_id 幂等；限流；
  - `GET /v1/stats/manifest.json`：数据版本、生成时间、支持的维度；
  - `GET /v1/stats/{dataset}.json`：静态聚合；CDN + ETag；
  - `DELETE /v1/submissions/{token}`：如果启用匿名 token，允许删除；无 token 则依赖保留期。
- **防滥用**：每批上限、请求体上限、客户端频率/并发限制、IP 限流、异常值/批量重复检测、上传前本地校验、服务端 schema 严校验；不信任客户端提供的“胜率/聚合值”。
- **数据生命周期**：原始记录建议 30–90 天（用于校正/重算），聚合长期；保留删除/到期清理任务；隐私政策中明确。
- **可观测性**：聚合任务失败告警、数据量/样本异常、schema 拒绝率；不把用户可识别信息写入日志。
- **不要**做“自动更新卡组环境”或遥测开关偷偷打开；下载 meta JSON 不是收集个人数据，但也要列在隐私说明。

### 4.5 B13 天梯环境/卡组胜率

- 依赖：F2、F4、B 后端、`deck.cards`、rank 来源（D2）、卡组哈希规范化。
- 规范化哈希：按「英雄 + 格式 + 排序后的 canonical card key × count」计算；`CORE_`/`VAN_`/原版同一功能卡必须统一，否则同一卡组被拆成多个 hash。
- 聚合维度：mode/format、build/patch、rank bracket、time window、deck hash；输出 meta 卡组列表、胜率、场次、占比、可选卡组名/职业、卡组费用（卡牌数据可算）。
- UI：Dashboard「环境」页；显示样本/时间窗/补丁；无 rank 数据时不提供假段位筛选，或明确“未知段位”；离线读缓存。
- 卡组展示可复用 C23/卡组详情；只展示数据、不自动抄牌。

### 4.6 B14 换牌统计与建议

- 依赖 F3 的 MULLIGAN 记录；B15 指标定义；样本阈值（建议 ≥20，具体以数据验证）。
- 数据字段：初始手牌、保留/换走、换入、换牌后手牌、最后结果、先后手、对手职业、模式/补丁/段位。
- 统计按“卡组/原型 × 对手职业 × 先后手（可选） × 段位”聚合；同一张牌在起手/换后的条件要分开。
- UI：换牌阶段临时区；`保留率`、`换牌胜率`、`影响`（如 confirmed）；样本不足显示 `—`；tooltip 说明相关非因果；关闭上传时不显示社区数字，只可显示本地样本（若用户开启本地记录）。
- 验收：换牌记录不完整时不能参与；对手数据不上传；MULLIGAN 与发现不会混。

### 4.7 B15 卡牌级统计

- 需要：完整卡组 + 抽牌事件 + 换牌/发现记录；不能用 v0.1 的混合公式。
- 输出：每张牌的出现场次、换牌/抽到/发现的条件胜率、样本、影响；按卡组/原型/段位筛选。
- UI：卡组详情卡表列可排序；列头 tooltip 解释；样本不足隐藏数字。
- 风险：**幸存者偏差/选牌偏差/样本选择偏差**（玩家主动上传、段位集中、卡组版本变化）；必须标注，不能宣称因果。

### 4.8 B16 对阵/分段/排名曲线

- 依赖 rank 来源（F5/D2）；没有 rank 时只能做对手职业/先后手/模式的对阵，不做“分段/排名曲线”。
- 个人曲线与社区曲线分开：个人曲线由本地历史（F2）生成；社区曲线由 opt-in 上传聚合。
- 按 season + mode + format + patch；曲线展示 legend rank 与 league 分段两种，不混淆。
- 验收：缺失段位显示“未记录”；不把未知 rank 归入最低段；跨赛季标签正确。

### 4.9 B17 竞技场/决斗 meta（依赖数据源）

- 先完成 C19/C20 的 run/draft 数据模型与日志样本；没有数据前不启动 UI。
- 上传额外字段（仅 opt-in）：arena run ID（客户端生成）、hero、wins/losses、draft picks/options、deck、rewards（有日志时）；Duels 的 hero power/signature/treasures。
- 聚合：英雄/职业、选牌胜率、牌张统计、卡组分数；样本阈值；不伪造“平均胜率”。
- UI：环境页的 Arena/Duels 标签；不抓取 Blizzard 私有接口。

### 4.10 B18 乱斗（新增）

- 乱斗每周规则不同，不能用固定 archetype 卡组；需要 `brawl_week`/游戏类型、英雄/卡组、结果、可选上传。
- 数据源：Power.log 的 `GT_TAVERN_BRAWL` 已有模式识别；需要每周规则标识/奖励；先 spike。
- MVP：每周职业胜率、玩家自己的乱斗战绩、可复制卡组代码（如能从日志/Decks.log 获得）；不做自动卡组推荐。
- 上传字段需带 `brawl_week` 或开始时间，防止跨周混算；样本不足隐藏。

### 4.11 B19 发现/抽到统计（新增，Firestone 对齐）

- 依赖 F3 + 社区数据；A10 本地记录先行。
- 统计口径单独定义（`option_winrate`、`chosen_winrate`、`drawn_winrate`），不和 B15 的 mulligan 数字混在一起。
- UI：发现时显示卡牌历史表现/抽到影响；卡组详情「发现」页；样本 N 和时间窗必须显示。
- 限制：只统计本地玩家且分类可信的发现；未知选项/非发现 choice 不进入；不允许把缺失卡 ID 的选项当 Known。

### 4.12 数据质量与合规

- 上传前本地校验：schema、必填、字段类型、大小；拒绝含 `opponent_name` 等禁止字段。
- 去重：match_id；重复上报只计一次。
- 异常值：异常短/长对局、非法卡组张数、未知模式标记为异常，不参与展示但保留审计。
- 删除：匿名 token/保留期；如无法定位到个人，至少在隐私政策中说明。
- 明文协议仅 HTTPS；证书校验；请求/服务端日志脱敏；限制请求体。
- 法务见 §8。

---

## 5. D 组：个人分析与数据资产（新增）

> Firestone App 窗口的个人统计/段位/卡组合并能力在 v0.1 中没有对应章节。D 组主要本地实现，不要求后端。

### D1 个人战绩分析页

- **现状（v1.9.0 MVP 已落地）**：新增 `PlaystyleProfileBuilder`（Core 纯函数）；从历史与本地 `choices` 归档计算总胜率、职业分布、先后手胜率、平均完整回合、平均时长、换牌保留率与最常保留牌。Dashboard 新增「打法画像」卡片；样本不足时显示 `—`，不生成结论。`AppModel` 启动时加载 `choices` 归档并在新归档写入后刷新。测试 `playstyleProfileLearnsHistoryAndMulligan` 覆盖筛选统计与空数据。尚未做 D1 的完整筛选/时间趋势/对局列表，也尚未做基于特征的自动建议（见下方二期）。
- 目标：按卡组/模式/格式/对手职业/先后手/时间窗/段位（若可用）筛选；查看总胜率、对阵矩阵、近期趋势、单卡/对局列表；数据来自本机历史。
- Core：扩展现有 `DeckWinStats` 或新增 `PersonalStatsQuery`（纯函数，可测试），不要把筛选逻辑散落在 SwiftUI。
- 需要的记录字段：F2（startedAt、localIsFirst、rank 可选）、deckKey、mode、opponentClass、result；旧记录缺失字段在筛选中按“未知”处理，不丢数据。
- UI：Dashboard 新「统计」页；表格 + 时间趋势；支持按时间范围；显示样本计数；rank 不可用时隐藏 rank 筛选且不伪造。
- 验收：筛选组合与手工汇总一致；旧历史可读；无记录时显示空态；不因排名缺失而显示 0% 误导。

### D2 Rank / 赛季采集与曲线

- **前置**：F5 rank 数据源验证。当前日志不提供，不得假设。
- 方案 A（推荐先做）：用户手动录入当前段位/赛季；每次变化或赛季切换更新；跟随后续对局归属到该段位。
- 方案 B：大厅 OCR（复用屏幕录制权限；新增专门的用户授权说明；不保存截图；按地区语言校验）；失败/识别不清不写入。
- 方案 C：官方 API/OAuth（需评估 Battle.net 授权、可用 endpoint、隐私与运维成本）。
- 模型：
  ```swift
  struct RankSnapshot { season: String?; tier: String?; stars: Int?; legendRank: Int?; source: RankSource; confidence: Double? }
  ```
- UI：段位曲线（league/legend 分开）、赛季筛选；不把未知段位画成 0；OCR 来源标注。
- 风险：手动数据可能漏记；OCR 影响权限/隐私；API 不稳定。没有明确数据源时停止在 UI 设计阶段。

### D3 卡组版本合并

- 对齐 Firestone：同一副牌的不同版本（改一张牌）可合并统计。
- 模型：`DeckVariantGroup { id, name, members: [deckKey] }`；历史记录仍保留原始 deckKey；查询时汇总成员；UI 可合并/拆分、改名；不删除原始历史。
- 处理冲突：同一 deckKey 不能同时属于多个组；删除/改名卡组不破坏组；合并后续统计回溯；可撤销。
- 验收：合并后胜率等于成员合计；拆分后恢复；重命名/新对局归属正确；旧记录 deckKey 缺失时按名称兜底并明确标注。

### D4 对局导出/导入（可选）

- 本地历史/回放导出为 JSON/JSONL（用户主动），用于备份/排障；不默认上传。
- 跨平台/移动端历史无法从本机日志恢复；不要承诺“全平台 profile”。

---

## 6. C 组：模式与大模块（分阶段，别一口吃下）

### C18 酒馆战棋（分阶段）

Firestone 的战棋能力远不止“解析英雄/对手”，应拆开；**战斗模拟器不是最初 MVP**。

| 阶段 | 范围 | 数据 | 验收/风险 |
| --- | --- | --- | --- |
| C18.0 样本/spike | 验证 `BattlegroundsLogParser` 的实体、阶段、英雄/等级/金币/血量/随从/战斗、对手信息 | 真实 BG Power.log（需样本） | 能稳定区分 recruit/combat/game-over；不污染 constructed parser |
| C18.1 本地 overlay MVP | 我方酒馆等级/金币/生命、当前随从、回合数、英雄；可折叠 | 独立 GameSnapshot 子类型 | 与对战面板不冲突；错误数据不显示 |
| C18.2 对手/回顾 | 上一位对手最后阵容、当前 session 战绩、英雄统计（本地） | 对局历史 | 数据缺失显示占位；不把上一场当当前场 |
| C18.3 社区 meta | 英雄/任务/奖励/流派统计（若数据源/后端成立） | B 组后端 | rank/MMR 数据源是硬前置 |
| C18.4 战斗赔率/模拟器 | 单独引擎、独立里程碑 | 完整随从/机制规则 | 评估正确性；未达到可证明准确度不发布“赔率” |

- 数据源：`GameType=GT_BATTLEGROUNDS` 可识别模式，但当前 parser 没有 BG 状态机；需要真实日志。 
- 数据上传契约需增加 `bgs` 分支；不要让 B 组 constructed 聚合混入 BG。
- 不复制 Firestone 模拟器；如果做，需独立测试集和免责声明。

### C19 竞技场（run + draft）

| 阶段 | 范围 | 数据/依赖 | 验收 |
| --- | --- | --- | --- |
| C19.0 数据源 | 验证竞技场 run/选牌/奖励在 Power.log 或其他 logger 的格式 | 真实日志样本；Decks.log 的 `Starting Arena Game With Deck` 已有 | 能稳定关联 run；不跨越两局 |
| C19.1 本地模型 | ✅ v1.7.0 部分：`ArenaRun` / `ArenaRunBuilder`，Dashboard「竞技场战绩」列表；尚未做 `ArenaDraftChoice`/rewards | F2/F3；本地历史 | 旧数据迁移；无 run 时显示空态 |
| C19.2 选牌 overlay | 三选一选项 + 来源；展示本地记录/（若有）社区统计 | B17；无数据不显示百分比 | 选牌后正确记录 pick；未确认选项不猜 |
| C19.3 红raft/传奇随从/移除卡牌 | 复用 A7 联动；统计/提示 | A7、B17 | 与 Firestone 对应功能对齐；先做本地 |
| C19.4 个人竞技场统计 | 历史 run、胜率、职业/牌张统计 | D1 | 样本/时间窗显示 |

> v1.7.0 C19.1 备注：炉石日志没有可见的竞技场 run ID 或 wins/losses 字段。当前按历史里的 `deckKey`（竞技场套牌 ID）+ 英雄分组，并在 3 负或 12 胜后切分下一轮；同一轮显示 5-3 记录与该轮 `wins/(wins+losses)` 胜率。界面明确标注「本地推断」，不冒充官方 run。未实现选牌 overlay/C19.2、奖励 C19.1 剩余字段和 C19.4 社区统计；同一 deckKey 下提前主动放弃（少于 3 负）时轮次边界可能不准确。

### C20 决斗 / 佣兵

- **Duels**：需要 `hero / hero power / signature treasure / loot / passive/active treasures / starting/final deck` 的日志模型；镜像 run、宝藏协同、对手/历史统计。先做本地 run 与当前局信息；社区 meta 依赖 B17；没有样本不做。
- **Mercenaries**：Firestone 有队伍、技能、装备、任务、宝藏等；当前 `Power.log` 覆盖不确定、Mac 无 Overwolf GEP。建议单独 spike，未验证则明确延后，不纳入 1.x 承诺。
- 验收：模式专用快照与 constructed 隔离；不能因为模式识别为 GT_DUELS 就套用 constructed parser 的结果。

### C21 逐回合回放

- **现状（v1.12.0 MVP）**：`Replay.swift` 新增 `ReplayRecorder` / `ReplayFrame` / `ReplayDocument` / `ReplayStore`；每玩家回合同一阶段只保留最后快照，结束写入本机 `replays/<hash>.jsonl`。控制台「对局回放」卡片可打开 `ReplayViewerView`（时间轴、上一/下一节点、上一/下一回合、0.5/1/2× 自动播放）。回放只保存 GameSnapshot 中可见的双方生命/护甲/法力/手牌数/牌库数/疲劳/场面/已知手牌，不写未知对手手牌；清空历史同步删除。当前为逐回合精简快照，尚非完整逐事件回放；未做筛选、压缩与导出。

- 依赖 F1/F2/F3 + 事件/快照记录。
- 格式：本地 `replays/<gameID>.jsonl`，每行一条带版本的事件/精简快照（包含双方可见字段、手牌数、牌库数、场面、选择、结果）；用 JSONL 方便追加/部分恢复；压缩后存储。
- 采集：事件型记录优先生成（比存每帧大快照更省）；渲染时按时间轴重建；必须正确处理隐藏信息（对手未知手牌不能因回放泄露）。
- UI：回放列表筛选（模式/英雄/卡组/对手搜索——对手名仅本地）；时间轴、上/下一回合、速度；与现有 `TrackerRowsListView` 复用。
- 体积目标：单局压缩后 < 200KB（先量真实数据）；保留策略由用户设置；清除历史时同步删除回放。
- 在线回放/浏览器分享：二期，需上传 opt-in 与隐私设计；默认只本地。
- 验收：回放与录制时快照逐字段一致；未知/隐藏信息不泄露；版本升级后旧回放可标注降级/不读。

### C22 成就与收藏（数据源先行）

- **C22a 原生成就**：当前不在 Power.log；Mac 无 Overwolf GEP。先验证是否存在可用的官方 API/日志；不足时只做自定义本地成就（例如连续对局、关键牌、全职业胜利），不宣称“同步炉石成就”。
- **C22b 收藏/开包/保底**：
  - 收藏无法从当前 `Power.log` 完整获得；`Decks.log` 只能推导已拥有卡牌的下界。
  - 可尝试启用 `Achievements` logger 记录“获得新卡/开包”（需真实日志验证）；这只能记录运行期间的增量，不能补全历史/移动端。
  - MVP 明确标注“仅基于已知卡组/已记录开包”；没有数据则显示“未采集”。
  - 包保底需要按扩展包记录连续未出传说的开包序列；错误/缺失会给出错误保底，所以宁可不显示。
- 隐私：收藏/卡牌数据本地；默认不上传；美术/卡牌数据来源与授权需审查。

### C23 应用内套牌构建器

- 现有 `DecklistImporter`/`DecklistExporter`/`CardDB` 已具备基础；新增 `DeckBuilderView`：卡池筛选（职业/费用/类型/系列/标准合法性）、右侧卡表/张数校验、费用曲线、搜索、保存/导出。
- 复用 A7 的协同高亮与 A11 的相关卡牌，不重复实现 CardDB 查询。
- 无需后端；验收：构建→导出代码→重新导入完全一致；标准/狂野/40 张规则正确；无卡/重名变体处理一致。
- 风险：UI 工作量、新卡数据库更新后的兼容；先做 MVP 而非模仿 Firestone 全部交互。

### C24 Twitch / Discord / 贴屏原位 UI

- **C24a 本地通知**：「轮到我」macOS 通知/提示音、可关闭；需要检测本地玩家回合、避免动画/重复触发；不要求注入游戏。
- **C24b Streamer mode**：隐藏对手名/自己名字、隐藏聊天、隐藏历史身份；用于直播/截图；需在 UI 明确状态。
- **C24c Discord Rich Presence / Twitch Extension / 游戏内贴屏**：
  - 需要外部 SDK/服务、账号授权、屏幕坐标映射；与当前「不注入游戏、只读日志」路线有边界差。
  - 贴屏把随从攻防贴在游戏内需要 OCR/坐标映射和版本适配；建议作为独立项目，不进入 1.x。
  - Twitch extension 需要服务器和扩展托管；高维护成本；先做本地直播友好（C24a/b），再评估。
- 验收：通知不刷屏；直播模式隐藏字段可验证；不默认收集身份。

### C25 应用一般功能（新增）

- 版本/更新提示、退出行为、可定制的面板透明度/缩放/主题（Firestone 可配置项）、快捷键/菜单项；离线更新检查；无障碍（VoiceOver 标签、对比度）。
- 本地化：当前卡牌数据 zhCN；Firestone 支持多语言。若拓展其他语言，需保证卡牌文本/卡组解析/搜索；先不做完整国际化，至少所有 UI 字符串可定位。
- 优先级：低；但无障碍/主题会影响直播用户；在 P4 安排。

---

## 7. 路线图、依赖与工作量

> 估算使用相对规模 S/M/L/XL，不是交付日期；每个阶段先做 spike，再定实现。

| 阶段 | 内容 | 规模 | 退出条件 |
| --- | --- | --- | --- |
| P0.1 | ✅ v1.3 已完成：A1.1/A3.1/A4.1/A6.1 收尾；文档/测试校准 | S/M | 自测全绿，45 组 / 3987 条断言 |
| P1 | F1/F2/F3 基础；F4 资源清单（先本地）；F5 rank/模式数据 spike；A9 已完成；P0.1 已完成；继续 A10、A8 | L | 45+ 组；时间/choice 有合成测试；真实日志验证 |
| P1.5 | A13 对手牌表导入；D1 个人分析；D3 卡组版本合并；A14 首批 5 张动态效果（可选） | M/L | 本地功能可用；旧历史迁移通过；无假概率 |
| P2 | B 后端 mock → opt-in 上传；B14/B15/B19；rank 来源实现（若 F5 通过）；B13/B16 只在 rank 可用时做 | L/XL | 契约测试、隐私评审、离线回退、样本阈值 |
| P3 | C19 Arena；C18 BG 本地 MVP；C20 Duels 本地/样本 | L/XL | 数据源 spike 通过；模式隔离；演示/日志测试 |
| P4 | C21 回放、C23 构建器、C25 通知/直播模式；C22/C24 研究/按需 | M–XL | 独立验收；不阻塞主线 |

**不要在 P1/P2 之前开工**：C18 战斗模拟器、C22 原生成就/完整收藏、C20 Mercenaries、C24 Twitch Extension。它们的来源/维护成本远大于收益。

---

## 8. 安全、隐私、授权与合规

### 8.1 本地边界（必须保持）

- 只读炉石写出的日志；不读进程内存、不注入、不抓包、不模拟操作。
- 屏幕捕获（选牌跟随、悬停 OCR、可能的 rank OCR）必须由用户授权；截图只在内存处理，不保存/不上传；不请求麦克风/系统音频。
- 本机历史保存对手名/账号 ID 是为了个人对局体验；任何上传前必须剔除这些字段。

### 8.2 社区数据 opt-in 细则

- 默认关闭；首次开启需要明确说明：上传哪些字段、用途、保留期限、如何关闭/删除、是否含匿名 token；不能用“继续即同意”默认勾选。
- 上传字段白名单在客户端与服务端双端校验；对 `opponent_name`、`account_id`、原始日志、截图等禁止字段直接拒绝/告警。
- 最小化 IP：服务端不为分析持久化 IP；如需限流，临时存储/哈希并短周期；隐私政策说明 CDN/云厂商可能处理传输数据。
- 保留期：raw 记录、聚合数据、日志/备份分别定义；提供删除入口或明确的不可识别说明；保留期到达自动删除。
- 不要上传能反推出对手身份的信息；连胜/对局时间等元数据也会构成风险。
- 数据出境/地区：如果主要用户在境内且后端在境外，需评估 PIPL/数据出境要求；优先考虑境内云或先在隐私政策中说明。此项属于决策门，不是技术细节。

### 8.3 指标/数值诚信

- “社区统计”与“个人样本”分开展示；样本量、时间窗、补丁、段位范围必须可见。
- 不展示低于阈值的百分比；不把推测/原型当确定卡组；不伪造概率；候选池只展示数量/清单。
- 采集偏差：上传用户主动开启、段位集中、卡组变化、平衡补丁；在 UI/文档中写明“相关非因果”。

### 8.4 第三方数据/知识产权

- Firestone：只把功能列表作为产品目标；**不得未经授权复制其代码、资源 JSON、图片、UI 资产或商标**。当前 archetype 快照需要核对来源/许可；若许可不允许，改用自有数据或 HearthstoneJSON 生成。
- HearthstoneJSON 卡牌/卡图：遵守其许可/服务条款；缓存/下载路径与隐私说明一致。
- Blizzard 第三方应用政策：不注入、不自动操作、不绕过游戏限制；Mac 端只使用公开日志与用户授权 OCR。
- 引用 Firestone wiki 只作参考，不作为数据自动同步源（除非书面许可/许可明确）。

---

## 9. 测试、性能、发布与可观测性

### 9.1 当前测试基线

- 2026-12-17：**47/47 组，4041 条断言通过**。
- 测试入口：
  ```bash
  swift build --disable-sandbox
  script -q /dev/null .build/debug/EmberstoneSelfTest
  # 或 swift run --disable-sandbox EmberstoneSelfTest
  ```
- 真实日志：`EMBER_REAL_LOG=/path/to/Power.log` 运行 `CoreChecks.realLogSmoke`；真实日志含 BattleTag，不可提交到仓库。

### 9.2 新增测试层

1. **解析单测**：F1 时间戳/兼容时间、F3 选择、A8 关键牌、A9 计时。
2. **真实日志语料**：每补丁至少一份 sanitized Power.log/Decks.log（或本地环境变量），覆盖标准/狂野/竞技场/乱斗/BG；不提交 PII。
3. **Golden 快照**：构建 `GameSnapshot` 后对比 JSON/UI 截图；新字段必须有断言。
4. **迁移测试**：旧 `history.json`（裸数组/无 rank/无 first）→ 新信封；旧 decks；资源回退。
5. **契约/后端**：mock server + JSON schema 验证；聚合固定样例（胜率/样本/Wilson/阈值）；重复上传幂等；禁止字段测试。
6. **隐私测试**：序列化上传 payload 时断言不含禁止字段；删除/清空队列；下载缓存无个人数据。
7. **UI/截图**：`--snapshot` 各模式；面板最小高度/滚动/文字截断；暗/浅色；最小化/展开。
8. **性能**：大日志（>100MB，因 10MB 限制已解除）解析吞吐、内存峰值、UI 帧率；启动/更新资源。
9. **手工验收**：真实对局中每项数字与游戏内一致；错误/缺失字段显示 `—`。

### 9.3 发布门禁（v1.1 的教训）

- README 标题/下载链接/版本声明与 App 版本一致；
- App 窗口标题、控制台版本、工具提示与 Info.plist 一致（已引入 `AppVersion` 从 Info.plist 读取，继续保持）；
- 资产文件名/Release 标签/commit 一致；测试数量与 Release notes 一致；
- `dist` 制品干净（无整包 `._*` 元数据；旧版本 zip 不混入）；
- 若社区功能开启：隐私政策/说明更新，默认关闭，后端回退/限流验证；
- 确认没有把本地历史中的 BattleTag/账号 ID 带入上传。

### 9.4 可观测性

- 默认无遥测。若未来增加解析失败/崩溃上报：opt-in、单独开关、脱敏、不含卡组/账号/日志原文，说明保留期。
- 本地诊断导出（用户主动）：可包含版本、解析错误计数、资源版本，不含对手名/账号/原始日志；用于排障。

---

## 10. 风险登记（扩充）

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| Rank 无来源/OCR 误识别 | B13/B16/D2 无法交付或误导 | F5 先验证；没有可靠来源就用“未知/手动”；不伪造段位 |
| Choice 卡名未揭示/分类不准 | A10/B14/B15/B19 统计偏差 | entityID 延迟解析；分类需来源文本；未知不统计；样本阈值 |
| `deck_hash` 无 deck 定义 | B13/B15 不可计算 | 契约强制 deck.cards；hash 规范化；服务端保留 deck 字典 |
| 数据上传隐私/合规 | 用户流失/法律风险 | opt-in、字段白名单、保留期、删除、境内/境外决策 |
| 社区统计偏差 | 错误建议 | 样本量/时间窗/补丁/段位显示；相关非因果；阈值；不展示小样本 |
| 日志格式随补丁变化 | 解析错误 | 真实语料回归；新旧 tags 兼容；缺失显示 `—`；解析错误本地诊断 |
| 资源来源/授权（Firestone/HSJ/Blizzard） | 法律风险 | 审核许可；自有数据；归因；不复制受保护资产 |
| 后端成本/滥用/故障 | 服务不可用或账单 | MVP mock；限流/批次/对象存储/静态缓存；成本告警；离线回退 |
| 新功能破坏面板高度/性能 | 悬浮窗不可用 | 每个 widget 同步高度公式；截图测试；性能预算；滚动 |
| 范围膨胀（BG 模拟器/成就/佣兵） | 核心质量下降 | C 组独立立项；P4 前不开工；数据源/许可不通过直接降级 |
| 旧历史迁移失败 | 用户丢数据 | 双格式读取、备份、迁移测试、写入原子 |
| 自动更新/资源被污染 | 安全/崩溃 | HTTPS、哈希/结构校验、最小权限、回滚、离线回退 |
| 发布标签/文档漂移 | 用户下错版本 | 发布门禁、单测/脚本校验版本与链接 |

---

## 11. 开放问题（需要产品决策）

1. **rank 来源**：手动录入/大厅 OCR/官方 API/放弃？没有决定前，B13/B16/D2 不做假数据。
2. **后端部署区域**：中国大陆优先（腾讯云等）还是全球（Cloudflare/Supabase）？影响技术选型与合规。
3. **社区上传默认**：默认关闭是底线；首次是否必须在设置里二次确认？匿名 token/删除机制是否启用？
4. **archetype 数据的合法来源**：现有快照能否继续使用？是否需要替换为自有/公开授权数据？
5. **C22 成就/收藏**：是否接受“仅本机增量/手动导入”，还是不做原生同步？
6. **Mercenaries/BG 模拟器**：是否明确列为非目标，避免资源分散？
7. **免费/付费/配额**：stonedeck 当前无账号/付费；是否仍保持全免费、无遥测？
8. **跨平台历史**：是否接受仅本机历史，不承诺移动端/其他平台 profile？
9. **界面语言**：先中英文，还是继续中文优先？卡牌库/社区数据需对应语言。
10. **隐私联系人/政策**：启用社区上传前必须确定对外联系渠道、隐私政策与删除流程。

---

## 12. 验收清单（每个功能）

- [ ] Core 字段有 `CoreChecks` 断言，`swift run --disable-sandbox EmberstoneSelfTest` 全绿；组数/断言计数更新
- [ ] `DemoScript`/`SnapshotRenderer` 含对应样例（或明确不适用）
- [ ] 真实 Power.log 手测，数字与游戏内一致；缺失字段显示 `—`
- [ ] 旧日志/旧版本历史/旧资源兼容；有迁移测试
- [ ] 选择/时间/rank 等前置数据真实存在；没有数据不显示假值
- [ ] 人数/样本/时间窗/段位（若用）可见；统计口径与定义一致；无因果声称
- [ ] 隐私：上传字段不含 BattleTag/账号/对手名/原始日志/截图；默认 opt-in 关闭
- [ ] 资源更新有哈希/校验/回退；离线可用
- [ ] 新 widget/面板不改坏固定高度计算、滚动、截图
- [ ] 性能预算通过；无每帧重解析/计时器导致 CPU 飙升
- [ ] README（功能/差距/隐私/已知限制）、版本号、Release notes 同步
- [ ] 演示冒烟、截图、版本一致性检查通过

---

## 13. 代码落点与参考

| 新工作 | 预计文件 |
| --- | --- |
| F1 时间 | `EmberstoneCore/PowerLog.swift`、`LogMonitor.swift`、`GameSnapshot.swift`、`AppModel.swift`、`OverlayViews.swift` |
| F2 历史 | `AppModel.swift`（load/save/record）、`DeckStats.swift`、`GameSnapshot.swift`、新 `MatchContext.swift` |
| F3 Choice | `PowerLog.swift`、新 `ChoiceRecord.swift`、`GameSnapshot.swift`、新 `ChoiceStore.swift` |
| F4 资源更新 | `LogSupport.swift`/`ResourceLocator.swift`、新 `ResourceUpdater.swift`、`CardDB.swift`、`DashboardView.swift` |
| A8/A9/A10 | `GameSnapshot.swift`、`OverlayViews.swift`、`OverlayTabs.swift`、`AppModel.swift`、`EffectsPanelView.swift` |
| A13/A14 | `GameSnapshot.swift`、`DecklistImporter.swift`、`CardEffectSemantics.swift`、`OverlayViews.swift`、`DashboardView.swift` |
| B 后端 | 新 `CommunityClient.swift`/`UploadQueue.swift`、`AppModel.swift`、`DashboardView.swift`、服务端独立目录 |
| D1–D3 | 新 `PersonalStats.swift`、`DeckStats.swift`、`AppModel.swift`、`DashboardView.swift` |
| C 模块 | 各自 parser/store/view；不要塞进 `PowerLogParser` |

参考：

- Firestone Features wiki：<https://github.com/Zero-to-Heroes/firestone/wiki/Firestone-features>
- v0.1 文档：`docs/Firestone对齐开发文档.md`
- Hearthstone 日志开启：<https://github.com/jleclanche/fireplace/wiki/How-to-enable-logging>

---

## 附：v0.2 交付范围说明

- 本文是**开发计划**，不是已实现清单；P0 审计中标注 ◐/❌ 的项仍需代码实现。
- 本版没有改动应用代码；只增加/整理开发文档。后续每进入一个阶段，先更新对应状态与验收证据，再开工。
- 对于 v0.1 中已正确的 A/B/C 详细设计（A1–A7、A11–A12 的原始细节、B13–B17 的基础验收），本文仍可配合阅读；本版重点补齐数据前置、指标口径、个人分析和缺失模块。
