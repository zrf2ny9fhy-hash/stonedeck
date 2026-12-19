# stonedeck 对齐 Firestone 功能开发文档（v1.0）

> 本版并入：《stonedeck「学习我的打法」开发文档（v0.4，经审阅修订）》全文，见篇末「附篇：打法学习 / D5–D6」。附篇保留原 §0–§14 编号，文内 § 引用均指附篇。
> 适用基线：stonedeck **v2.0.38**（2026-12-18 自测 **73 组 / 4606 条断言通过**）
> 代码范围：`Sources/StoneDeckCore`（解析与快照）+ `Sources/stonedeck`（App/UI）+ `Tests/StoneDeckSelfTest` + `scripts/` + `docs/`
> 当前版本 v2.2.16。新工作按 [2.2 开发与验收计划](stonedeck-v2.2.md) 跟踪。
> 定位：面向 Firestone 功能对齐的可执行开发文档；已实现项在 §0.0、§0.3、§1.2 和各节标题中标注，未标注的 P1 及之后项目默认尚未实现。

## 当前开发计划（v2.0.38 之后）

### v2.2.16 · 光环、变形和面板交互

竞技场区分首选组合预览和正式牌表，独立计算死亡骑士符文。共享区域按机制拆分，原始牌表扣减与当前卡面分开。辅助面板支持收起时移动，结算后冻结时钟。四个面板共用拖动回归测试。详见 [2.2 计划第 8.19 节](stonedeck-v2.2.md)。

### v2.2.15 · 记牌器移动与天梯状态

双方标题栏增加独立拖动区域。段位按天梯、对局和来源确认，结算与开局快照分开。模块和测试命令更新，保留旧数据及签名身份。见 [2.2 计划第 8.18 节](stonedeck-v2.2.md)。

### v2.2.14 · 局内交互与识别

四个面板统一八向缩放。任务进度独立展示，星数按本局确认，竞技场与构筑按套牌 ID 隔离。详见 [2.2 计划第 8.17 节](stonedeck-v2.2.md)。

### v2.2.13 · 交易牌/洗入牌导致牌库补全整体失效的修复

- 用户反馈竞技场牌库又显示「未知卡牌」。定位：交易牌（灶头厨师 VAC_337，可交易关键词）回牌库时炉石 `HIDE_ENTITY` 旧 entity 并重建新 entity，加上开局重连快照重建，导致牌库已揭示卡牌的 CardID 丢失、`remainingDeck` 变空。
- 根因：`DeckInference.completingUnknownDeck` 完整卡组要求 `sumExpected == unknownDeckCount`，交易/洗入/重连导致两者出现 ±几张偏差时整体放弃补全。
- 修复：偏差 ≤3 张时降级填充（`fillTotal = min(sumExpected, unknownDeckCount)`，剩余卡位保持未知）；偏差 >3 张（卡组根本不匹配）仍严格拒绝，保留「错配卡组不硬套」保护。记录见 [2.2 计划 §8.16](stonedeck-v2.2.md#816-v2213交易牌洗入牌导致牌库补全整体失效的修复)。

### v2.2.12 · 对手手牌标记恢复 Firestone 偏移表 + 修正垂直单位

- 用户反馈覆盖层标记布局依旧不对。核对 Firestone `opponent-card-info` 源码：`cardPositionLeft = 0.2 * positionLeft`（单位 vw，相对窗口水平中心）、`cardPositionTop = 0.2 * positionTop`（单位 **vh**，相对窗口顶部）；源码注释明确「用 vh 而非 vw，因为游戏区域高度不随窗口缩放，宽度会因两侧黑边被裁而变化」。
- 修复 `BoardHandOverlayView`：恢复 `FirestoneHandAdjustment` 1–12 张扇形偏移表；水平 `0.2×positionLeft×vw + 中心`、垂直 `0.2×positionTop×vh`。此前 v2.2.10 删表并改用水平均分、且垂直误用 vw（窗口宽），是错位主因。记录见 [2.2 计划 §8.15](stonedeck-v2.2.md#815-v2212对手手牌标记恢复-firestone-偏移表--修正垂直单位)。

### v2.2.11 · 竞技场选英雄误算入选牌修复

- 用户反馈竞技场选牌时选择战士职业也算入了选牌。定位 `ArenaLogParser.feed`：
  - 真实日志（2026-12-19 06:39 Arena.log）顺序：`OnBegin`（phase=choosingHero）→ `SetDraftMode - DRAFTING`（原代码立即 phase=drafting）→ `Client chooses: 安海尔德 (HERO_01e)` → `OnChosen(): hero=HERO_01e`。`SetDraftMode - DRAFTING` 在选英雄阶段也会出现，过早切到 drafting 导致把英雄卡当第 1 张选牌。
  - 修复：`SetDraftMode - DRAFTING` 仅在 `state.heroCardID != nil`（已收到 OnChosen）时才切 drafting；`Client chooses` 对 `HERO_` 前缀的英雄卡一律忽略（双保险）。
- 新增回归测试 `arenaLogChoosingHeroNotCounted`；记录见 [2.2 计划 §8.14](stonedeck-v2.2.md#814-v2211竞技场选英雄误算入选牌修复)。

### v2.2.10 · 覆盖层标记位置校准（T06/T07）

- 用户实机反馈覆盖层标记位置偏移。修正 `BoardHandOverlayView` 定位：
  - 对手手牌回合标记：`centerY 0.11 → 0.055`（卡背顶部，而非卡背下方），水平 30%–70% 扇形（中间标记最靠上、两侧略靠下）。
  - 我方随从序号：`y 0.80 → 0.55`（此前误用英雄头像位置）；对手随从 `0.34 → 0.33`。
  - 随从水平：改为居中对称排列（奇数个中间居中、偶数个对称两侧），范围 33%–67%（原 18%–82% 均分导致整体偏左）。
  - 移除 Firestone `buildHandAdjustment` 手写偏移表（针对其测试分辨率手调，跨分辨率移植反而偏移）。
- 记录见 [2.2 计划 §8.13](stonedeck-v2.2.md#813-v2210覆盖层标记位置校准t06t07)。

### v2.2.9 · 战斗统计独立小部件（T08）

- 新增 `CombatStatsPanelController` + `CombatStatsPanelView`，复用「全局效果」小面板的窗口模式（可拖动、可最小化、可单独开关、前台非炉石自动隐藏）。
- **独立计时**：双方累计行动时间（我方绿 / 对手橙红）+ 全局用时，每秒刷新，附双方时间占比条（此前只在标题格点击弹 popover）。
- **双方计数器并列**：我方 / 对手两列并排显示法力峰、生命峰、下抽疲劳、尸体、法强、墓地、挖宝、任务进度（此前只有单条我方横向滚动）。
- **对手奥秘候选**：独立列出对手未揭晓奥秘候选（按职业 / 模式筛选，与主面板「奥秘」标签共用 `manuallyExcludedSecretCardIDs`），点击手动排除/恢复。
- 新增 `showCombatStatsPanel`（默认关）与 `combatStatsPanelMinimized` 开关，菜单栏与「记牌器悬浮窗」设置页均可切换。记录见 [2.2 计划 §8.12](stonedeck-v2.2.md#812-v229战斗统计独立小部件t08)。

### v2.2.8 · 竞技场牌库补全修复 + 对手手牌/棋盘覆盖层

- **竞技场牌库补全**：`completionDeck` 在竞技场模式（`raw.mode == .arena`）优先用 `arenaDraftDeck ?? lastArenaDeck` 补全牌库，修复竞技场对局未抽到的牌全显示「未知卡牌」（交易牌/洗入牌回牌库后同样生效）；天梯卡组检测链路不变。
- **T06 对手手牌入手回合覆盖层**：新增 `BoardHandOverlayController` + `BoardHandOverlayView`，透明 `ignoresMouseEvents` 窗口铺满炉石窗口，按 Firestone `buildHandAdjustment` 手写偏移表（1–12 张的 positionLeft/Top）把对手手牌入手回合号（起手 M / 回合数字）排成弧形。
- **T07 棋盘入场顺序覆盖层**：双方随从上方叠加 `playOrder` 序号，我方下半区、对手上半区，按 `zonePosition` 排序后均分；无入场记录（召唤/衍生）不显示。
- 两块覆盖层前台非炉石（或本应用）时自动隐藏；「记牌器悬浮窗」设置新增两个开关。记录见 [2.2 计划 §8.11](stonedeck-v2.2.md#811-v228竞技场牌库补全修复--对手手牌棋盘覆盖层)。

### v2.2.7 · 段位识别修复与标题格复制 ID

- 段位徽章识别：artwork 阈值 0.68→0.58（gap ≥0.075 不变）；`matchArtwork` 与字体模板同时计算取较高分；双位「10」边距门槛 0.03→0.015；字体匹配合并无衬线 + Cochin-Bold 衬线两套字库逐数字取最高分。
- 联赛颜色：新增青蓝高饱和分支（hue 178–250、sat ≥0.32 → 钻石 0.80），修复真实钻石 10 徽章被回退成铂金；铂金（暖白低饱和 hue≈39 / sat≈0.21）判定保持。
- 选牌页大厅 `recognizeLobby` 搜索区扩到 x 0.56–0.88 / y 0.10–0.36、字高 1.3%–4.0%（兼容竖屏样本与 16:9 窗口）；`RankMedalWatcher` / `DeckSelectionWatcher` 置信度门槛 0.60→0.55。
- 标题格复制按钮：我方 / 对手都复制 `trackerIdentity`（BattleTag → `ID <账号ID>`），不再复制卡组代码。记录见 [2.2 计划 §8.10](stonedeck-v2.2.md#810-v227段位识别修复与标题格复制-id)。

### v2.2.6 · 星数识别 / 洗入牌库计数 / 全局效果回退

- 亮星识别 `RankStarRecognizer` 重写为同行星簇聚类（按数字高度比例过滤 + 行中心对齐），大厅 OCR 回退改为围绕段位数字裁局部图再判亮星与联赛颜色，并放宽数字高度门槛；开局无大厅新星数时沿用段位簿中该天梯最近识别的星数。
- 洗入并仍在牌库的非初始牌（如第三道阿古斯传送门）并入「牌库中」分区与数量，保留「生成」角标，移除单独的「生成与洗入」分区。
- 按用户要求，全局效果面板回退到 v2.2.4 的列表样式（撤销 v2.2.5 的 grouped-counters 重做）。记录见 [2.2 计划 §8.9](stonedeck-v2.2.md#89-v226亮星识别--洗入牌库计数--全局效果回退)。

### v2.2.5 · 全局效果面板照搬 Firestone grouped-counters（已在 v2.2.6 回退）

「全局效果」小面板改为 Firestone `grouped-counters` 紧凑计数器外观：`#07081f` 底圆角 10、30pt 居中标题 + 右侧正方形折叠箭头（hover 反色、折叠旋转 180°）、绿色「我方」/ 红色「对手」两列、40pt 半透明绿/红圆角行 + 40×40 圆形卡图 + 白色居中数值；对战开始时效果、光环/持续、撕牌、爆牌、疲劳、复制与牌库洗入按归属侧摊平为计数器行，完整说明在悬停提示；窗口高度按行数自适应并保持顶边不动。记录见 [2.2 计划 §8.8](stonedeck-v2.2.md#88-v225全局效果面板照搬-firestone-grouped-counters)。

### v2.2.4 · 记牌器细节对齐：身份格 / 单线框 / 小图标最小化 / 待机隐藏 / 衍生传说 / 胜率

- 标题栏身份格显示我方与对手识别到的 ID（BattleTag → 账号 ID → 卡组名），长 ID 自动缩字完整显示；仅在换牌/对局中显示标题行 + 信息行，结束/待机/选牌预览直接省去两行。
- 标题行 + 信息行改成共享 1pt 外框 + 1pt 内部线，删除行动方金色底线。
- 最小化按钮对齐 Firestone：收起为 80×80 火焰小图标再点恢复（不再切精简模式，清理旧持久化）。
- 衍生传说牌按 `elite=true` 识别传说（塞纳留斯之斧显示黄星）；局内/客户端胜率随当前天梯模式自动同步。
- 详见 [2.2 计划 §8.6–§8.7](stonedeck-v2.2.md#86-v224标题栏身份格显示识别到的我方-id)。

### v2.2.4 · 标题栏身份格显示识别到的我方 ID（早期条目）

按要求把标题栏最左格从卡组名改为识别到的我方身份：对局中优先真实 BattleTag，其次 `ID <账号ID>`，都没有才回退卡组名；选牌预览等无快照状态沿用持久化的上一局我方身份。长 BattleTag 在身份格内以 `minimumScaleFactor(0.6)` 缩放优先完整显示；核心新增 `PlayerSnapshot.trackerIdentity` / `realName(from:)`，`AppModel` 持久化 `localPlayerName` 并在身份来源可靠时更新；代码见 [2.2 计划 §8.6](stonedeck-v2.2.md#86-v224标题栏身份格显示识别到的我方-id)。

### v2.2.3 · 标题行缝隙与最小化按钮修正

按 Firestone `decktracker-title-bar` / `decktracker-cards-recap` / `controls` 源码修正 v2.2.2 外观偏差：标题行三框改为紧贴无间距（相邻 1px 边框叠成 2px 接缝）；最小化按钮与复制按钮在任何状态（含选牌预览 / 精简）常显；计数格按 border-box 60×30 还原 54×24 内容区与 24×24 数字格，图标放大到 18pt；牌组名格 padding-right 10、复制按钮 margin-left 7；去掉控制栏非行动状态的底部分隔线，最小化图标改为 12×2.4 短横线，调整火焰标志与应用名字号。记录见 [2.2 计划 §8.5](stonedeck-v2.2.md#85-v223标题行缝隙与最小化按钮修正)。

### v2.2.2 · 修正控制栏 bug / 齿轮映射

对照 `control-bug.component.ts`（打开设置窗口的 `general-bug` 问题反馈页）与 `control-settings.component.ts`（`showSettingsWindow`，传入 decktracker 设置节）：bug 改为打开主界面 › 工具 › 开发者诊断卡（不再直接触发标记错误），齿轮改为打开主界面 › 工具 › 记牌器悬浮窗设置卡。`AppModel.requestDashboardTool` + `DashboardView.consumeToolRequest` 负责切换与定位，通知名改为 `.openTrackerDiagnostics` / `.openTrackerSettings`。记录见 [2.2 计划 §8.4](stonedeck-v2.2.md#84-v222控制栏-bug--齿轮映射修正)。

### v2.2.1 · 记牌器 UI 按 Firestone 源码逐项对齐

`TrackerTheme` 与记牌器顶部控制栏 / 标题行 / 分区标题 / 卡牌行全部按 Firestone 公开源码（固定提交 0a30f06）与实测截图重做：30pt 控制栏（火焰标志 + 衬线应用名；右侧 bug / 齿轮 / 最小化 / 关闭四个 30×30 按钮及对应悬停样式）、牌组名格 + 手牌/牌库 60×30 计数格、30pt 分区标题、26pt 卡行（30pt 稀有度费用块、暖沙色衬线卡名、23×23 双框数量/传说徽章、2pt 行间间隙）、面板 256pt 宽直角 + 72% #07081f 底 + 投影。审查记录与对参考手册的纠偏见 [2.2 计划 §8](stonedeck-v2.2.md#8-v221-记牌器-ui-对齐逐项审查记录)。

### v2.2.0 · 局内布局和稳定更新

双侧精简偏好、分区折叠、牌名与费用联合筛选、生成牌分区、未来三抽概率、关联卡图分页和固定路径更新已接入。后续优先处理手牌与棋盘定位。参考图库、交互原型、设计手册和审计材料的证据范围见[资料核验](stonedeck-v2.2.md#6-资料核验)。

### v2.1.6 · 狂野选牌与双栏操作

1. 崩溃回归。发行版符文路径改用 BundledResource，避免 SwiftPM 开发目录失效时触发断言。签名后运行 `--rune-smoke`，检查三种 PNG 解码，失败时中止打包。界面仍保留缺图色点。验收时切换标准与狂野，轮换死亡骑士和其他职业。
2. 对手手牌。参照图库 007、008，在左栏按日志位置排列。金色表示已知，绿色表示本次行动中新入手，蓝色表示其余。悬停看详情，点击按实体固定。位置不连续时标明位置未确认。只显示已有公开信息，未知身份保持隐藏。入手时间按进入 HAND 事件更新，回手与抽牌均可记录。
3. 双方计时。参照图库 017，点击标题栏计时器展开双方累计与占比。有绝对开始时间时显示全局时长。按 CURRENT_PLAYER 变化分段，支持跨午夜，忽略重复标记、倒序和一小时以上异常区间。缺失日志的时间不补算。
4. 后续优先对照图库 005、006 增加关联牌预览，再评估 013 的棋盘顺序标记。当前手牌标记位于面板内，尚未对齐到棋盘上的卡背。

### v2.1.5 · 选牌页确认与本局段位

- 选牌页识别依赖选牌跟随和系统屏幕录制权限。标题区域未读出模式时复查小范围标题，处理 Vision 把“标准对战”读成“标淮对战”的情况。存在多个模式时不写入。
- 在开始按钮和天梯模式确认后，优先从右上徽章定位数字，按数字位置读取星位。选牌预览展示已确认读数。局内与大厅分别二值化，并将描边灰度与内置 1 至 9 级徽章比较，10 级仍走双位匹配。
- 新对局只继承最近 60 秒内同一天梯确认的大厅段位和星数。其他情况保留统计分组，精确段位待确认。局内只读出级数时不显示旧星数，未确认时不填入该局精确段位。
- 测试可分别设置 `STONEDECK_LOBBY_IMAGE`（标准选牌页铂金 3 一星）与 `STONEDECK_RANK_IMAGE`（局内铂金 2）。不提交私人截图。内置图合成测试覆盖铂金 1 至 9，其他联赛、不同分辨率和星位仍需实机样本。

### v2.1.4 · 段位和评分识别

以对局日志确定对局类型和时间范围。当前本机日志样本缺少可稳定提取的精确评分，读数由游戏窗口提供。大厅页面使用标题和控件判定模式。

| 场景 | 本版行为 | 下一步验收 |
| --- | --- | --- |
| 标准、狂野 | 按天梯隔离缓存。局内排除相邻多位数中的单字，字形模糊时补用衬线字体，按数字左右翼片取色。已有星数时同联赛可更新级数，跨联赛等大厅确认 | 补充跨联赛、传说、不同宽高比和单个好友数字的负例。级数变动后星数应为空，直到大厅或结算确认 |
| 竞技场 | 仅匹配标签同行、右侧或正下方的独立分数，拒绝斜线进度。分数与本轮战绩分别处理 | 对照真实选牌页和结算页，验证胜负、门票、奖励数字不影响评分 |
| 酒馆战棋 | 与竞技场分别保存。模式互斥且两帧一致才接受，多个冲突数值不更新 | 采集单排、双排各自的大厅与结算样本，再按队列分开保存。当前仍共用一个战棋评分 |

开局连续八次失败后每隔约 20 秒再尝试两次，手动修正仍锁定本局。可用环境变量 `STONEDECK_RANK_IMAGE` 指向本地铂金 2 样本运行 StoneDeckSelfTest，截图不入库。实图回归包含原图、窗口裁剪和半尺寸窗口，三者来自同一张截图。评分测试使用模拟 OCR 文本与位置，尚待实机验证。

后续优先记录读数来源、模式、确认时间和对局标识。切换模式或结算后未读到新值时显示“上次确认”，不推算星数或评分。结算有总分与变化量时核对前后差值，只有变化量时等大厅复核。异常跳变保留为待确认，按模式分别统计漏读和误写。

### v2.1.3 · 对战悬浮窗 UI 与交互

| 操作 | 预期结果 |
| --- | --- |
| 左侧选记录、右侧选牌库 | 独立切换，重置本侧滚动位置，清除旧卡牌悬停。进入下一局恢复全部 |
| 右侧点击 2 费 | 已知牌按张数汇总，重复牌计入份数，牌库底单列。面板顶部始终显示完整牌库总数 |
| 点击已选费用或清除 | 还原列表。未知牌不归入零费。导入的牌表仅供推算 |
| 换牌和出牌 | 换牌时优先显示手牌；刚抽入的牌突出标记。普通出牌按最近使用排序，行动 11、12 同属第 6 回合 |
| 展开套牌胜率 | 显示本局对阵和套牌统计，保持窗口顶边与手动尺寸 |
| 快速跨行悬停、折叠、切换分区 | 仅当前行能够取消对应待显示的详情，切换分区收起详情 |

实现位于 TrackerFocus、CombatControls、OverlayViews、OverlayTabs、CardTooltip 和 WindowControllers。此轮仅改变展示与交互，未改动对局日志解析。自测 80 组、4703 条断言通过，历史日志比对 103 批无差异、2 批跳过。离屏预览覆盖 200×300 窄窗、费用筛选、战绩展开和各分区。实机焦点、全屏多显示器、快速滚轮与衍生牌悬停仍需实战验收。

### v2.1.2 · 四项增量

| 模块 | 本轮完成 | 待实战验证 |
| --- | --- | --- |
| A2/A3 竞技场 | 日志监视器重置时暂存同一套牌状态。带时间戳的重复选择去重，保留同名不同时间选择。奖励页清除重选和浮窗预览 | 同进程断线与完整日志重放、连续两轮重选、结算后换职业。进程退出不保留未确认选择 |
| B1/B2 模式 | 四模式证据冲突停止写入，切页清除天梯候选，区分选牌、局内与结算来源，异步徽章回调核对页面与对局 | 单帧只有错误模式标题、等级数字缺失、窗口尺寸变化。未读到分数时保留上次结果 |
| C2 全局效果 | 保留入场时卡牌 ID，沉默移除光环。莫格莱尼直接召唤不计战吼，二次打出累计，离场或变形后保留 | 反制、额外触发战吼、复制与控制权变化。显示为日志推断次数 |
| UX 回放 | 参考 Replays 090，日期分组、模式过滤、双色结果条、双方职业、时长、观看与重置。缺失起止时间显示未知 | 长卡组名、不同窗口宽度与历史文件兼容性 |

调试构建 79 组、4673 条断言通过。真实历史日志离线回归 103 批一致、2 批跳过（含注入的缺失开局片段）。新增场景由合成事件覆盖。预览数据由 SnapshotRenderer 生成。下轮优先核对重连时跨文件乱序、战棋分数区域和临时费用效果到期。

### v2.1.1 · A1 本机诊断与离线回归

- [x] 订阅 Power、Decks、Arena 三个监视器的重置和行批次。串行写入 JSONL，保留相对顺序与时间、解析摘要和界面摘要。演示和预览不写对局记录。
- [x] 工具页开关、菜单与全局 ⌘⇧D 标记。识别异常按类型限频 20 秒，截图默认关闭。详见 [使用说明](../README.md)。
- [x] 按本地会话重放并比对解析摘要，报告首个差异批次。手工标记、截图与界面摘要仅供人工复核。导出全部留存会话为 ZIP，无联网提交。
- [x] 默认 7 天、500 MB。按文件组最后更新时间清理，启动、跨日、切换日志采集、达到轮转大小时拆分会话。切分后缺少 CREATE_GAME 的 Power 批次跳过，Arena 和 Decks 如缺少前文可能出现差异。
- [x] 测试 [DiagnosticsChecks.swift](../Tests/StoneDeckSelfTest/DiagnosticsChecks.swift) 包括故意注入差异、标记、导出、容量和到期清理。执行 `swift run StoneDeckSelfTest`，可设置 `STONEDECK_TRACE_FIXTURE` 指向含三份日志的本地目录。真实样本按各文件离线分批，不还原历史跨文件到达顺序。
- 2026-12-18 调试构建自测 77 组、4646 条断言通过。本机已有样本复测 103 批无差异，跳过 2 批（含测试注入的残缺片段）。原始样本不进仓库。
- [ ] 实战验证全局快捷键、截图授权、开局及重连，补充经人工标注的真实牌表。后续增加按标记筛选导出和脱敏预览。

### v2.1.0 第一轮开发记录

- **本地交付**。Apple Silicon 测试包，Release 模拟对局通过（2927 行），签名和 ZIP 完整性校验通过。SHA-256 `6fed0c16b9d4ffe3481f36a83c1785609e4c1d9cd839837c819afb964439e86c`。

- **A1/A2 部分完成**。在旧解析器回放合成事件，同 ID 的 28 张刷新会清空重选列表。现在按 ID 隔离预览，保留重选状态，完整编辑结果优先于缓存。编辑事件先于竞技场批次时，最多等待 5 秒匹配同 ID 的重选。新一轮开始匹配时可替换等长旧牌表。
- **A3 部分完成**。旧记录缺少游戏 ID 时加入时间信息，减少同职业、同胜负、同回合数的连续对局被合并。仍需实测结算后浮窗复位及连续开局。
- **B1 部分完成**。竞技场与战棋文字冲突时不写分数。两个相同模式、相同分数的有效读数间隔不得超过 4 秒。尚未做页面代次校验和真实截图误识别统计。
- **界面**。参考图库 Arena App window 第 1 张。竞技场战绩按日期展开单轮，回放按 gameID 查找。最高胜场使用跨日期排序。用模拟数据渲染 dashboard_arena_expanded，检查有回放和无回放两种状态。
- **验证**。Swift 调试构建成功，StoneDeckSelfTest 76 组、4639 条断言通过。新增用例见 [ArenaRegression.swift](../Tests/StoneDeckSelfTest/ArenaRegression.swift)。本轮使用合成样本，未指定 STONEDECK_REAL_LOG。未做真实游戏实测。
- **下轮优先**。补充脱敏真实多路日志，覆盖断线重连、超过 5 秒的日志延迟、连续两轮重选、结算浮窗复位；再推进 B2/B3。以下复选框按完整验收标准保留。

版本号用于规划。§0、§7 和附篇保留历史记录。构筑与竞技场优先，不做对决模式。

| 目标版本 | 优先级 | 工作范围 | 验收条件 |
| --- | --- | --- | --- |
| v2.1 | P0 | 日志回放、竞技场重选、对局去重 | 通过下方 A1–A3，保存和重新加载后的牌表逐卡一致 |
| v2.2 | P0 | 标准、狂野、竞技场、酒馆战棋的识别与写入 | 通过 B1–B3，冲突帧和过期结果均不改写记录 |
| v2.3 | P0 | 交易、洗入、衍生、牌库底、全局效果 | 通过 C1–C2，能追查每次变化对应的事件 |
| v2.4 | P1 | 分拆 AppModel，改善切页和悬浮窗性能 | 相同样本下客户端与浮窗数据一致，比较同机切页耗时和内存峰值，连续开局无重复浮窗 |
| v2.5 | P1 | 复盘、按套牌版本统计、竞技场轮次和日期分组 | 从统计可追溯到对局，按模式、日期筛选后胜负总数与去重记录一致 |
| v2.6 | P1 | 构筑与竞技场 UI、交互及空态 | 核验导航、悬停、拖拽、筛选和状态恢复，区分无数据与尚未接入 |
| v2.7 | P2 | 酒馆战棋独立模块 | 对局和评分独立存取，重启后不影响构筑或竞技场 |
| v2.8 | P2 | 本地打法分析与赛后复盘 | 先核实动作流和决策前快照，展示样本量与对局来源。模型按打法学习附篇评估，云端默认关闭 |
| v3.0 | P3 | 在线环境统计 | 先确认来源、授权和样本口径，标明覆盖范围与更新时间。上传须用户主动开启 |

### A · v2.1 首批任务

- [ ] **A1 建立离线回放。** 在 `Tests/StoneDeckSelfTest` 增加按时间和批次输入多路日志的用例。每例包含脱敏后的 Power.log、Decks.log、Arena.log 相关片段、事件顺序和人工核对的预期快照。重复运行应得到同一结果，失败时输出首个差异事件、卡牌 ID、预期数量和实际数量。原始截图、账号、玩家 ID 和本机路径不进入公开仓库。
- [ ] **A2 验证最终牌表。** 检查 [AppModel 的缓存选择](../Sources/stonedeck/AppModel.swift#L669)与[编辑完成处理](../Sources/stonedeck/AppModel.swift#L843)。当前接收编辑结果后会清空重选列表，随后可能重新选中同 ID 的旧 30 张缓存。另查 [ArenaLog](../Sources/StoneDeckCore/ArenaLog.swift#L77) 提前清空重选列表时，最终编辑事件是否被跳过。
- [ ] **A3 覆盖对局边界。** 同一局重复读取只产生一条战绩，连续两局使用相同套牌仍保留两条。结算后清除对方信息、临时效果和旧浮窗，恢复当前套牌预览。

**A2 回放示例**　起始牌表中甲有两张、乙为零张。重选加入一张乙和另外四张牌，再弃掉一张甲及另外四张新牌。其余牌保持不变。

| 输入阶段 | 预期结果 |
| --- | --- |
| 原始 30 张 → 选入 5 张 | 预览 35 张，保留上次确认的正式牌表 |
| 同 ID 的 Finished Editing Deck 到达 | 正式牌表为 30 张，甲、乙各一张。按卡牌 ID 比较全部数量，忽略排列顺序 |
| 迟到的 28 张片段、旧缓存或局部 OCR 到达 | 已确认的牌表保持不变，记录拒绝原因 |
| 调换两路日志到达顺序，再重启读取 | 结果一致。缺少最终确认时标记待同步，不把临时牌表当作最终结果 |

按模式、套牌 ID、当前轮次和编辑阶段核对来源。将牌表选择逻辑提取为可离线测试的函数。确认后由同一份结果更新预览、浮窗和缓存。对局中的抽取、交易和洗入只改变当局状态。

### B · v2.2 模式和分数

- [ ] **B1 先判页面再读数。** [DeckSelectionWatcher](../Sources/stonedeck/DeckSelectionWatcher.swift#L146) 在两种模式同时命中时优先写战棋。改为模式唯一、页面有效才读取对应区域。回放竞技场 996 → 战棋 1028 → 竞技场，两个值始终独立。
- [ ] **B2 防止迟到和误判。** 每次切页更新页面标识，丢弃旧标识的异步结果。分别保存标准与狂野段位、星数。用铂金 7 夹杂单帧铂金 9、对局中误判青铜及切换模式的样本验证，低置信结果不得覆盖可信值。
- [ ] **B3 验证识别策略。** 比较连续帧、页面锚点和历史值，记录接受与拒绝原因。用独立标注样本按模式报告正确、误写、未识别次数及更新耗时。纳入用户纠正的误识别样本，依据结果再决定是否训练模型。

### C · v2.3 卡牌事件与效果

- [ ] **C1 按实体核对区域变化。** 交易锈烂蝰蛇时分别验证返回和抽取。洗入两张同名牌时计两张，重复读取同一事件不得再增加。双方分别验证，未知卡保留未知状态。
- [ ] **C2 统一效果规则。** 记录来源实体、所属方、目标区域、起止条件和可见性。日志确认实体变化，文本规则用于解释与高亮。覆盖衍生牌来源、牌库底顺序失效、临时费用变化到期、莫格莱尼持续效果跨回合保留及结算清除。

### 每次交付需要的证据

1. 先用基线运行新增样本，记录复现结果。无法复现的风险保留为待验证项。
2. 执行 `swift build` 和 `swift run StoneDeckSelfTest`，记录实际组数、断言数与失败列表。现有自测只依赖 StoneDeckCore，涉及 AppModel、窗口和 OCR 的改动还需应用层验证。
3. 用同一套样本核对修复前后差异，再实测受影响模式。记录构建提交、窗口尺寸、预期、实测、未测项与遗留问题。仅在有证据时勾选任务。

## 历史版本记录

> 版本：v2.0.22 · 2026-12-17（进度更新：**v2.0.22 三模式独立**：新增 `battlegroundsRating`（持久化 key 同名），`DeckSelectionWatcher` 用 `lobbyBattlegroundsMode`（顶部/右栏「酒馆战棋/战棋/Battlegrounds」）识别，在竞技场页面才写 `arenaRating`，在酒馆战棋页面写 `battlegroundsRating`；主控制台新增独立 `BattlegroundsScoreCard`「酒馆战棋」卡片（CardShell）显示「酒馆战棋分数 996」，与 `ArenaRunsCard` 的「竞技场等级」、记牌器中的标准/狂野段位/实时星数分开。**v2.0.22 段位来源优先级**：`RankMedalWatcher` 实测会在金棕棋盘背景把铂金5的底部徽章判成 bronze 0.70（hue 38.42/sat .57/val .53），从而覆盖 `DeckSelectionWatcher` 刚从选牌页读到的 platinum5+星数。新规则：某天梯 `rankStarsByLadder` 有值时（已有联赛+tier+星数的完整截图结果）不再用对局内低置信颜色分类覆盖，等选牌页重新校准。**v2.0.22 竞技场等级来源**：`DeckSelectionWatcher` 的中心 OCR 高度从 0.58H 扩到 0.70H（此前「你的等级」被识别但下方的 996 被裁掉，join 行可能抓到下一个数字）；且只有 `lobbyArenaMode`（顶部「地下竞技场」/右侧通票等）为真时才 `applyScreenDetectedArenaRating`，酒馆战棋的「你的等级」不再写入竞技场字段，而是写入独立的 `battlegroundsRating`。旧版残留的 0 值在启动时清除。**v2.0.22 竞技场牌表 30 张**：弃牌完成后 `Finished Editing Deck` 的 30 张 deck code 已存入 `arenaDecks`；但事后 `Arena.log` 的 `OnChoicesAndContents` 仍会给出 28 张错误列表（与 final code 对比：少 DEEP_019/BE_561/BE_572/TIME_034，多 END_020/TIME_715），下一轮 apply 会把它盖回 28。现在 `applyArenaDraftSnapshot` 在 active/redrafting（无 pending picks）时优先用 `arenaDecks[deckID]` 的 30 张完整记录作为权威，并在 30 张时同步 `lastArenaDeck`；重启新日志也保持 30。**v2.0.22 天梯选牌页段位识别**：`DeckSelectionWatcher` 对中部 OCR 的段位数字做 1…10 候选，配合 `RankStarRecognizer` 亮星 + `RankMedalRecognizer.leagueForLobby` 徽章颜色得到联赛；不再要求「当前段位级数 == 屏幕数字」，所以能从你提供的 848×1222 截图中识别出 铂金5 的 1 颗亮星并写回标准/狂野各自段位簿。**v2.0.22 排位星数与竞技场等级**：客户端段位徽记改用无星版 `rank_emblems_starless`，不再显示资源图烘死的三颗星；`RankStarRecognizer` 在 848×1222 的天梯选牌页段位数字上方按亮金色连通域读取 0–3 颗星，标准/狂野各自保存并由 `DeckSelectionWatcher` 的 2x 屏幕 OCR 更新；记牌器在我方段位徽章旁显示 `1★` 实时星数。`ArenaRatingTextParser` 读取竞技场「你的等级 996」，`ArenaRunsCard`「竞技场战绩」标题后（v2.0.22）显示 `竞技场等级 996`，记牌器不显示。手动段位菜单去掉 macOS 二级子菜单，改为一级 `Section` 直接列 1–10 级，避免鼠标移过去前子菜单消失。**v2.0.22 竞技场重选与变形身份修复**：借鉴 Firestone 的实时 currentDeck 权威源，Arena.log 记录重选 5 张、暂态 35 张，弃牌期间禁止编辑器 OCR 覆盖，`Finished Editing Deck` 的最终 30 张立即接管；修复 CHANGE_ENTITY 后 TAG_CHANGE 括号旧 cardId 把新卡身份覆盖回去导致牌库补全失败（未知卡牌不消失）；**v2.0.11 竞技场胜场底图去 0**：`arena_wins_wings.png` 里原本烘死的 0 已清理并补成金色盾牌底纹，胜场数字只由 `ArenaOutlinedNumber` 动态绘制；**v2.0.10 标准/狂野实时段位移位放大**：记牌器的标准/狂野段位徽章从顶端标题栏移到「来自炉石」后，与竞技场实时成绩同一位置；段位徽章 22pt→28pt；**v2.0.9 客户端竞技场战绩图标统一**：控制台 `英雄（胜-负）` 后改为与记牌器相同的 `ArenaCompactScoreBadge`（翅膀胜场数字 + 3 个失败方格、黑边白心）；**v2.0.8 竞技场实时成绩**：新开轮次无已完成记录时显示 0-0，不再回退上一轮已结束的 5-3；实时翅膀成绩移到记牌器我方标题「来自炉石」之后并留间距；胜场数字改为炉石同款黑色描边、白色字心；**v2.0.7 竞技场显示范围**：实时胜场/失败翅膀徽记只保留在记牌器实时区域，控制台移除顶部胜场面板，改为每条「英雄（胜-负）」后只显示该轮胜场徽记；**v2.0.6 段位标识对齐炉石**：新增 51 张炉石段位真实徽记（青铜→钻石各 10 阶 + 传说，用户提供 BoostRoyal 图示）；标准/狂野/经典/幻变各自独立段位簿（`RankedLadder` + `rankPositionsByLadderV1`）；屏幕识别按当前对局模式写入；记录胜率新增标准/狂野「记录模式」切换（`rankClassStats(in:)`/`rankClassDeckStats`/`assignUnrankedRecords` 只统计当前天梯，记录卡下钻的卡组详情用 `ladderScope` 沿用同一口径）；`captureGameRankIfNeeded` 在天梯开局按 `snap.mode` 自动切到标准/狂野；记牌器段位徽章放大到 22pt（v2.0.10 起 28pt 并移到「来自炉石」后）；竞技场按参考游戏画面新增金色翅膀胜场徽记 + 3 个失败方格（v2.0.7 移除控制台顶部面板、v2.0.8 记牌器实时版移到「来自炉石」后、v2.0.9 控制台每条战绩后也用同一紧凑徽记）；**v2.0.5 段位数字 OCR 修复**：原始形状 IoU + 膨胀 IoU 混合模板匹配（修复铂金 7 被识别为 2/9）、置信度阈值 0.60/边距 0.03、真实 7 字形回归测试；**v2.0.4 洗入牌库追踪**：非初始实体进入牌库的事件按来源聚合（`DISPLAYED_CREATOR/CREATOR`、张数、未知/已揭示）；宇宙具象及类似卡牌在记牌器「牌库中」显示未知洗入牌，全局效果面板新增「牌库洗入」节，双方均记录；**v2.0.3 职业徽记图标**：ClassBadge 不再显示「战 / 萨 / 恶」单字，改为炉石官方 12 个职业徽记（含中立），控制台 / 记牌器 / 卡组详情 / 段位职业筛选等所有 ClassBadge 处统一使用并加入悬停职业名与无障碍标签；**v2.0.2 卡牌详情统一单点显示（悬停预览 / 点击固定）；v2.0.1 修复详情页点击/悬停卡牌；v2.0.0 原 v1.20.0 重命名发布（竞技场单轮详情、对局回放独立窗口）；v1.19.0 精确段位屏幕识别（铂金 9）；v1.18.0 记牌器按局记录当前段位；v1.17.0 卡组详情独立窗口；v1.16.0 记录胜率卡片重做；v1.15.0 D3 卡组版本合并；v1.14.0 D2 手动段位；v1.13.0 A13 对手牌表导入**；并入《学习我的打法》v0.4；文件名沿用 v0.2 以保持已有链接；本轮补充 §0.0.1 未实现清单的**分组速览**与**本地优先的下一步建议**）

## 0. v0.1 审阅结论

### 0.0 当前对齐到哪里（v2.0.38，2026-12-18）

**一句话结论**：目前对齐到 **Firestone 的 Constructed（标准/狂野/乱斗等）局内记牌器基础盘**，**P0 与 P0.1 已收尾**，P1 的核心项 **A9、F1 绝对时间、F2、F3、A8、A10（本地）** 均已落地；P1.5 中 **A13 对手牌表手动导入、D1 打法画像 MVP、D2 段位分段统计（手动 + 屏幕识别精确段位）、D3 卡组版本合并** 已完成；C 组中 **C19 竞技场轮次/套牌详情/选牌跟随（本地）** 与 **C21 逐回合回放 MVP（含独立回放窗口）** 已部分落地，**A14 动态「上一张…牌」关联** 覆盖 11 张确定性引用子集。**尚未开始**：**B 组社区数据后端**（B13–B19 全部）、**D4 对局导出/导入**、**D5 打法学习 L0–L4** 与附篇服务器化、**C18 酒馆战棋**、**C20 决斗/佣兵**、**C22 成就/收藏**、**C23 应用内套牌构建器**、**C24 Twitch/Discord/贴屏**，以及 C25 的通知/隐藏身份等大部分一般功能。未实现项的完整清单见下方 §0.0.1。

这不是“已对齐 Firestone 全部功能”的进度。当前版本可以替代 Firestone 的**局内基础记牌体验**，并在**个人本机统计、段位分段、卡组版本合并、竞技场单轮详情、逐回合回放**上给出了本地实现；但仍不能替代它的社区环境统计（天梯/竞技场大数据、换牌与卡牌级胜率、发现/抽到统计）、酒馆战棋/决斗/佣兵、成就收藏与直播通知工具。

**环境数据**：标准 / 狂野 / 竞技场各有独立系列资源（`FormatPool`），启动时与每 6 小时自动检查，也可手动更新；衍生牌、相关牌、生成来源与奥秘候选使用当前环境池；竞技场 37.2.2 禁选/职业例外/降频已建模。资源更新目前是**分项独立通道**（卡牌库、环境数据、原型表、关键牌表），统一 manifest/哈希校验（F4）尚未做。

**段位数据**：日志没有 rank 字段。现状是可手动选择 6 段分组或精确段位（青铜 10…钻石 1 / 传说名次），天梯开局还会屏幕识别对局左下角段位徽章（青铜–钻石 1–10 数字 + 金属主色；传说名次需手动）；开局锁定、结算写入 `rankBracketRaw` / `rankPositionRaw`。**赛季字段、段位曲线、传说多位名次 OCR、官方 API 采集与自动升降仍未做**。

**打法学习专篇（v0.4 审阅修订）**：设计见篇末附篇；核心前提 L0 动作流（动作目标、攻击、英雄技能、决策时局面）**尚未开工**。已有可复用的是 D1 画像 MVP、F1 事件时间戳与 F3 选择记录（换牌/发现）。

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
| M4.9 | v1.13.0 · 2026-12-17 | **A13 对手牌表手动导入**（Core `OpponentDeckPlan` / `OpponentDeckPlanResolver` / `OpponentDeckPlanStore`）；控制台「对手牌表」卡片 + 对手面板「已导入牌表」徽章与「牌表」行；**修复拖动缩放悬浮面板时的抖动**（拖动期间不再逐帧回写 @Published 尺寸，内容改为填满窗口） | 对齐 Firestone 手动牌表能力；面板缩放顺滑 |
| M4.10 | v1.14.0 · 2026-12-17 | **D2 段位分段胜率（手动段位）**：`RankBracket` / `RankBracketStats` / `RankBracketStatsBuilder`；`MatchRecord.rankBracketRaw`（可选，旧记录为 nil）；控制台「段位分段」卡片（当前段位选择 + 六段胜率表 + 未记段位行）、「最近对局」段位筛选与行内段位标签；卡组累计胜率跟随模式 + 段位筛选；**局内悬浮窗仍只显示两行（套牌胜率 + 对阵本局对手职业胜率）**。**解析器修复**：对手名字只以 `Entity=名字#xxxx` / 选择行 `Player=名字#xxxx` 出现时按排除法尽早绑定到对手玩家实体，避免对手 `MULLIGAN_STATE` 等标签滞留在 pending 导致阶段卡在换牌、对手名显示「对手」 | 个人战绩分析向前一步；修复真实日志对手身份显示 |
| M4.11 | v1.15.0 · 2026-12-17 | **D3 卡组版本合并**：`DeckVariantGroup` / `DeckVariantMember` / `DeckVariantResolver` / `DeckVariantGroups` / `DeckVariantGroupStore`；`DeckWinStats.summarize` 与 `RankBracketStatsBuilder.buildForClass` 支持卡组身份集合 + 旧记录按名称兜底；`DeckDetailView` 版本条（合并其他版本…、管理、拆分）+ 弹层（组名、多选成员、已在其它组提示）；版本组存 `deck_variant_groups.json`，不改历史记录。**D2 段位卡片升级**：一行职业（全部 + 我方各职业场次）→ 所选职业的各段位胜率 → 该职业下各卡组胜率（最高段位、场次、胜率），点选卡组可进一步只看该副牌的段位统计 | Firestone 个人统计能力对齐；段位/职业/卡组三层下钻 |
| M4.12 | v1.16.0 · 2026-12-17 | **记录胜率卡片重做**：第一行全部职业（11 个含死亡骑士，带该段位场次），第二行段位下拉（6 个选项由低到高）；点职业显示该职业在当前段位总胜率 + 该职业下各卡组胜率；点卡组打开卡组详情（`DeckDetailTarget.history` 支持无卡表的历史卡组，展示对战总胜率 + 对阵全职业 11 职业）；未记段位旧对局提供手动「归入当前段位」；默认同步当前段位与段位筛选；去掉误导性的「当前段位自动检测」表述 | 对齐用户指定的统计下钻流程 |
| M4.13 | v1.17.0 · 2026-12-17 | **卡组详情独立窗口**：新增 `DeckDetailWindowManager`（`NSWindow` + `.fullSizeContentView` 隐藏标题栏，标准关闭/最小化/缩放按钮，可拖动/缩放并记住 `deckDetailFrameRect`）；移除 Dashboard 的 `.sheet` 与详情页自定义关闭栏，内边距对齐主控制台（18 / 30 / 14） | 窗口外观与主控制台一致，边缘对齐 |
| M4.14 | v1.18.0 · 2026-12-17 | **记牌器按局记录当前段位**：新增 `RankBracket.isRankedLadder(gameTypeRaw:mode:)`（仅 `GT_RANKED`；无 GameType 时标准/狂野/经典/幻变兜底，竞技场/乱斗/休闲/好友/练习不记）；`AppModel` 开局按 `gameCreatedToken` 锁定 `currentGameRankBracket`，结算 `rankBracketForRecord` 写入历史并归类；悬浮窗我方标题栏显示段位徽章（`tinyTitle`），菜单栏新增「记录段位」子菜单快捷切换，与「记录胜率」卡片同步；客户端职业/卡组/段位胜率与卡组详情自动同步 | 记牌器自动记录并归类段位 |
| M4.15 | v1.19.0 · 2026-12-17 | **精确段位识别**：Core 新增 `RankPosition`（联赛 + 级数 / 传说名次 → `RankBracket` 映射、编码持久化）、`RankMedalRecognizer`（2x 窗口截图左下角徽章：白色字形连通域 + 系统字体模板归一化 IoU 读 1–10，徽章金属主色判别青铜/白银/黄金/铂金/钻石）；App 新增 `RankMedalCamera` / `RankMedalWatcher`（天梯开局自动读徽章、最多 8 次重试、手动改段位后不覆盖）；`MatchRecord.rankPositionRaw`（可选）；悬浮窗徽章显示「铂金9」；「记录胜率」卡片新增当前精确段位行（青铜 10…钻石 1 / 传说名次手动选择 + 「识别屏幕」重试）；`--rank-probe` / `--rank-capture` 调试命令 | 段位来源落地：日志无 rank，改为屏幕读徽章；自动识别失败可手动精确选择 |
| M4.16 | v1.19.1 · 2026-12-17 | **记录胜率卡片：职业下直接展示卡组 + 卡组详情**：选中职业后的职业总胜率框内直接嵌卡组列表（卡组数、场次、胜率、胜/负），每行显著「卡组详情 ›」按钮进入详情（总胜率 + 对阵全职业）；切换段位后原选中职业在新段位无对局时自动改选有对局的职业，避免 0 场空面板；无卡组时提示切换职业/段位。**修复**：卡组列表的 `ScrollView` 只设 `maxHeight` 时在真实窗口塌成 0 高度（快照里正常、实机不显示卡组行）→ ≤5 副卡组直接 `VStack` 铺开，>5 副才用固定高度 180 的滚动区 | 用户反馈「这里应有卡组和卡组详情而不是只有卡组胜率」；实机复现并修复卡组行不渲染 |
| M4.17 | v1.19.2 · 2026-12-17 | **修复无法点击其他职业**：`selectedClass` 恢复为「用户点选的职业始终生效」，即使该职业在当前段位 0 场也切换并显示 0 场空状态；自动改选有对局职业改为仅在切换段位时触发（`onChange(of: bracket)` 清空 `selectedClassRaw`） | 修复 v1.19.1 中选择 0 场职业被自动弹回的问题 |
| M4.18 | v1.20.0 · 2026-12-17 | **竞技场战绩：套牌详情 + 对阵胜率 + 详细对局**：Core 新增 `ArenaDeckRecord` / `ArenaDeckStore`（`arena_decks.json`，按竞技场套牌 ID 保存 30 张牌表与卡组代码）；`ArenaRun` 增加 `deckKey` / `matchIDs`，`ArenaRunBuilder.records(in:from:)` / `arenaDeckID(from:)`；`DeckWinStats.summarize(records:deckName:)` 直接汇总限定记录集。AppModel 在竞技场开局（`handleStartedDeck`）、选牌完成（`applyArenaDraftSnapshot`）与结算兜底保存牌表，并从历史会话 `Decks.log` 自动补齐旧记录牌表。`DeckDetailTarget.arenaRun` 详情窗口：套牌牌表 + 本轮对阵全职业胜率（紧凑两列）+ 本轮详细对局记录（胜负 / 对手 / 回合 / 先后手 / 时长 / 时间 / 对手 ID；有回放的可点「回放」）；无牌表的旧轮次也给对阵胜率与对局记录并提示。`ArenaRunsCard` 每轮显示对阵摘要与「套牌详情 ›」入口 | 竞技场也具备套牌详情、对阵胜率与逐场记录 |
| M4.19 | v1.20.0 · 2026-12-17 | **对局回放独立窗口**：新增 `ReplayDetailWindowManager`（`NSWindow` + `.fullSizeContentView` 隐藏标题栏，标准关闭/最小化/缩放按钮，可拖动可缩放，`replayDetailFrameRect` 记忆位置）；`ReplayViewerView` 去掉固定 860×640 与「关闭」按钮，改为铺满 + padding 18/30/14；`ReplaySessionsCard` 与竞技场单轮详情的「回放」按钮统一调用窗口管理器 | 回放详情外框与卡组详情一致 |
| M4.19.1 | v2.0.0 · 2026-12-17 | **版本重命名发布**：原 v1.20.0 整体重命名为 v2.0.0 并重新打包上传（功能不变）；删除旧 v1.20.0 Release/tag，README / 开发文档 / 版本号同步 | 版本语义升级 |
| M4.20 | v2.0.1 · 2026-12-17 | **卡组 / 竞技场详情点击或悬停卡牌查看详情**：根因 ① `TrackerRowView` 自身 `.onTapGesture` 吞掉了外层 `Button` 点击，导致所有详情页点卡牌无反应 → 去掉 Button 包装，改用 `onRowTap` 设置 `selectedCardID`；② 竞技场单轮详情的 `arenaSidePanel` 没有消费 `selectedCardID` → 右侧栏在选中卡牌时切换为标题 + `CardTooltipBody` 卡图/完整卡牌详情，带「返回对阵」按钮；③ 开启 `enableHover: true`，鼠标停在卡牌行上弹出卡牌详情浮窗；新增离屏截图 `deck_detail_arena_card.png` | 用户反馈「详情页点击卡牌并不能看到卡组详情」「鼠标移到卡牌上或者点击都不能看到详情」 |
| M4.21.42 | v2.0.38 · 2026-12-18 | **导航 hover + 快捷键**：`DashboardSideRail` / `DashboardTabStrip` hoveredID 金色浅底；侧栏 Cmd+1…9 一级切换 + help；UI/UX 第十七轮。自测 73/4606 | 用户：做完下一版先暂停 |
| M4.21.41 | v2.0.37 · 2026-12-18 | **独立 Replays 页**：新增 `DashboardReplaysPage.swift`、左侧 rail「回放」；搜索/结果/职业/时间筛选 + 回放行，点击开现有窗口；History 只留 HistoryCard；Snapshot 预览；UI/UX 第十六轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.40 | v2.0.36 · 2026-12-18 | **My Decks 排序 + hover**：`MyDeckSort` 最近更新/名称/胜率；`hoveredDeckID` tile 金色边；count 用 visibleDecks；文档第十五轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.39 | v2.0.35 · 2026-12-18 | **组牌器拖到牌组**：卡池行 `.onDrag`，牌组面板 `.dropDestination` 接收 ID + 金色描边 + addCardID 当前卡池校验；保留点击/详情；文档第十四轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.38 | v2.0.34 · 2026-12-18 | **Collection 卡图 + 详情**：`CardArtThumb` 进卡牌 tile；整张 tile 点击打开 `CardTooltipBody` sheet；Snapshot 预取 collection 首屏卡图；文档第十三轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.37 | v2.0.33 · 2026-12-18 | **Ranking 完善**：`RankingWindow` all/30天/90天；Canvas + GeometryReader + onContinuousHover 最近点 tooltip（日期+段位）与辅助线/放大点；切换筛选中清理 hover。UI/UX 第十二轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.36 | v2.0.32 · 2026-12-18 | **Battlegrounds 页面拆分**：新增 `DashboardBattlegroundsPage.swift`，总览/英雄/任务/奖励/我的统计/评分/完美对局/模拟器 8 子 tab；英雄等为筛选+表头+空态前端（不造假）；我的统计读 .battlegrounds 历史；评分仅实时分；Snapshot 8 张预览；UI/UX 第十一轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.35 | v2.0.31 · 2026-12-18 | **Achievements / Profile 前端**：新增 `DashboardProfileAchievementsPages.swift`，左侧 rail 加 Achievements/Profile；Achievements 分类/状态/搜索空态；Profile 本机四格 + Arena/BG 分数 + PlaystyleProfileCard + 云端占位；Snapshot 2 张预览；UI/UX 第十轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.34 | v2.0.30 · 2026-12-18 | **Arena 列表/统计补齐**：ArenaRunsCard 加排序（最新/最高胜场）+ 按天分组并移除最多8条；ArenaStatsOverviewCard 加职业筛选 + 胜场分布；ArenaHighWinsCard 加职业筛选；UI/UX 第九轮。自测 73/4606 | 用户：继续自动迭代 |
| M4.21.33 | v2.0.29 · 2026-12-18 | **切页状态保持**：visitedSections/visitedConstructedTabs/visitedArenaTabs；ZStack 保留 visited 页、隐藏页零高度裁剪；切 tab 自动 scrollTo 顶部；Snapshot 初始化 visited sets。保留 v2.0.28 卡池后台加载。自测 73/4606 | 用户：继续自动迭代（从暂停恢复） |
| M4.21.32 | v2.0.28 · 2026-12-18 | **修复界面切换卡顿**：`CardDB.collectibleCards` 去重改 Set 并加有界缓存；`DeckBuilderPage`/`CollectionPage` 卡池改为 `@State` + `.task(id:)` + `Task.detached` 后台过滤，搜索去抖 80ms，避免每次 body/模型更新同步扫 38k 卡；新增缓存一致性断言（73/4606） | 用户：先修复界面切换卡顿，解决后先交付，先不自动迭代 |
| M4.21.31 | v2.0.27 · 2026-12-18 | **组牌卡图 + 卡牌详情 + 收藏前端（版本停在此）**：DeckBuilder 卡池/已选牌表接 `CardArtThumb`（SnapshotRenderer 预取默认法师前28张用于截图验证），ⓘ/已选卡名打开 `CardTooltipBody` sheet；左侧 rail 增「收藏」，新增 `DashboardCollectionPage.swift`（CardDB 搜索/标准狂野/职业/类型与拥有状态待接入提示）；文档第六轮；**用户要求 v2.0.27 后暂停发版**。自测 73/4605 | 用户：组牌器所有卡牌配图、可查看卡牌详情，完成2.0.27，版本先停止并上传汇报 |
| M4.21.30 | v2.0.26 · 2026-12-18 | **Firestone 左 rail + 竞技场筛选**：`DashboardSideRail` 替换 top-level tab；`DashboardView` 改为 HStack rail+内容；`ArenaRunsCard` 加时间/职业筛选；`ArenaStatsOverviewCard`、`ArenaHighWinsCard` 加时间筛选；`ArenaRunPeriod` 共享。UI/UX 清单第五轮。自测 73/4605 | 用户：继续按 Firestone 做全 UI/UX；后端暂无的先做前端 |
| M4.21.29 | v2.0.25 · 2026-12-18 | **统计 + 数据未接入前端**：新增 `DashboardConstructedStatsPage.swift`（总场次/胜率/先手/后手/胜负/平均回合/平均时长 + 我方/对手职业分布 + 模式/最近30天筛选），接入 Constructed 统计 tab；新增 `DashboardArenaPendingPages.swift`：`ArenaClassTierPage`（职业表+时间筛选，值—）与 `ArenaCardStatsPage`（搜索/职业/费用/时间筛选+表头+空态）。按用户要求后端暂不可做部分先完成前端。文档第四轮；自测 73/4605 | 用户：后端暂时无法做的部分先完成相关前端，之后再补齐 |
| M4.21.28 | v2.0.24 · 2026-12-18 | **Deckbuilder 简版 + CardDB 卡池**：新增 `DashboardDeckBuilderPage.swift`（职业/标准狂野、搜索、费用筛选、加减牌、30 张计数、曲线、保存/更新、复制代码、载入已有、清空），卡牌上限传说1其他2；`CardDB.collectibleCards` 按职业/环境/搜索过滤并同名去重；`AppModel.saveBuiltDeck` 复用 decks.json 不重复；保留 ImportCard；自测 73组/4605 | 用户：继续做全 Firestone UI/UX，逐一实现并记录未完成 |
| M4.21.27 | v2.0.23 · 2026-12-18 | **My Decks tile 网格 + 筛选**：新增 `DashboardMyDecksPage.swift` 的 `MyDecksPage`（搜索/格式/职业筛选、职业色 tile、胜率 badge、详情/悬浮/右键菜单），替换原 HStack 列表；`AppModel.setPreviewCollectionDecks` 与 SnapshotRenderer 预览种子；UI/UX 清单第二轮记录。自测 73/4599 过 | 用户：继续参照 Firestone UI/UX 一点点做全；ui/ux 开发文件并入旧文档 |
| M4.21.26 | v2.0.22 · 2026-12-18 | **Firestone 导航/交互第一轮**：`DashboardView` 改为顶栏一级导航（构筑/竞技场/酒馆战棋/对局记录/工具）+ 模式内二级 tab；Constructed 6 tab，Arena 5 tab。新增 `DashboardFirestonePages.swift`（tab 条、MetaDecksPage、MetaArchetypesPage、ArenaStatsOverviewCard、占位卡）和 `DashboardFirestoneRanking.swift`（RankingHistoryCard 简版 Canvas 折线；ArenaHighWinsCard wins≥10）。`OpponentArchetypeStore.shared` 的真实标准/狂野原型接入环境卡组/原型；点卡组开现有 DeckDetailView。新增 `DashboardView` 可指定初始 tab 的 init，SnapshotRenderer 渲染每个 tab 的预览。保留 Duels 排除。UI/UX 全清单并入 `docs/Firestone对齐开发文档-v0.2.md` 附篇（UX.0–UX.2）。自测 73/4599 过 | 用户：做全 UI/UX，参照 firestone_ui_gallery 一点点做全，指出未完成项；写 UI/UX 开发文件并入旧文档；不做对决 |
| M4.21.25 | v2.0.22 · 2026-12-18 | **Firestone 紫金主题**：`Theme.Palette` 全面换到图库 CSS 的配色基准（bgTop #1E1024/bgBottom #0C0710、card #241629、stroke #3A2440/#55305A、accent #D9A441、text #EFE3EF/#A892AB/#7D6A82、gold #E8B552）；DashboardView 与 DeckDetailView 的蓝灰色硬编码改为同明度紫色（HSL hue→295°），`0x2F5BC9`→`0x6B2B78` 光晕、`0x62B8FF`→`0xD4B5F0` 蓝系点缀；`Palette` 全局引用同步，覆盖层 TrackerTheme 的深蓝面板不改。按钮/选中态/文字层级、职业色与绿红语义色保留。更新 docs/screenshots/rank_brackets/arena_runs/dashboard 预览（v2.0.22）。不涉及对决模式 | 用户：参考 firestone_ui_gallery 网页对齐 Firestone UI（优先构筑/竞技场，不做对决） |
| M4.21.24 | v2.0.22 · 2026-12-18 | **UI 精简 step1（参照 firestone_ui_gallery）**：仅删除/隐藏非功能说明文字，不改任何识别/统计/筛选/按钮逻辑。处理范围：DashboardHeader 副标题；RankBracketCard 长 intro/outro/「标准/狂野胜率分开统计」/「由低到高」/未识别时的长引导；ArenaRunsCard 长说明；BattlegroundsScoreCard 长说明；PlaystyleProfileCard 副题；CollectionDecksCard、LearnedDecksCard、CardDatabaseCard 说明段；OverlayControlCard 六个开关的二级描述、按钮旁说明及底部 info 两段（保留权限/状态提示）。离屏 `--snapshot` 验证 rank_brackets 高度 1174→962、arena_runs 去掉顶部说明，功能自测 73/4599 全过。用户明确：不做对决模式 | 用户反馈：隐藏客户端不必要说明文字，UI 逐渐对齐 Firestone，优先构筑/竞技场；不考虑对决模式 |
| M4.21.23 | v2.0.22 · 2026-12-18 | **识别置信度门 + 失败样本**：新增 `RankObservationGate`（requiredHits=2, minimumConfidence=.55, timeout=6s）；`AppModel.submitScreenRankObservation(ladder:position:stars:source:confidence:)` 统一接入选牌页 `DeckSelectionWatcher`、对局内 `RankMedalWatcher`（digit/league 置信度）、对局结束 `PostGameRankOCR`（0.80）三条线；同一「ladder|position|stars」键连续两帧才写入，低置信/键变/超时重置；已有值相同直接短路，避免单帧覆盖。新增 `OCRDiagnostics`：ladder_rank/ladder_ingame/arena_rating/battlegrounds_rating 失败时本机写 PNG+JSON 到 `~/Library/Application Support/stonedeck/ocr_diagnostics`，每种保留 8 份、20s 限一次，不上传，供自动回放/扩充样本。新增 gate 单测（73组/4599断言） | 用户确认希望自动做「扩充失败样本、增加置信度确认和多来源校验」 |
| M4.21.22 | v2.0.22 · 2026-12-17 | **修复切到竞技场把标准段位改成青铜1**：对局结束后的 `RankMedalWatcher.pollPostGame` 按上一局 `snap.gameTypeRaw/mode`（standard）在 25 秒内持续扫屏幕中央；用户切到竞技场页后，`PostGameRankOCR` 的数字 fallback 在 `after_v2014.png` 上确实返回 `DIGIT 1 STARS 3 LEAGUE bronze`（来自「胜场1」+金色装饰），于是 `selectRankPosition(bronze1,ladder:.standard)` 覆盖了铂金4。修复：数字 fallback 之前要求中心 OCR 文本含「段位/排名/星数/升星/降星/晋级/晋升」上下文；竞技场页无这些文本 → 返回 nil。`parsePosition` 的「青铜/铂金+数字」文字识别路径若有真实段位变化仍可用。另把 `lobbyLines` 并入 `lobbyArenaMode`（v2.0.17）仍保留，避免普通选牌页扫描在竞技场页触发 | 用户反馈：切到竞技场之后天梯模式分数变成青铜（截图：标准·青铜1·3★） |
| M4.21.21 | v2.0.22 · 2026-12-17 | **修复酒馆战棋→竞技场误分流**：实测 BG 页面 23:07 截图：`top` 裁剪 (x.25-.75,y.02-.16) 只识别到窗口标题「Hearthstone」，没有「酒馆战棋」；`lobby_old` 中央 .58H 里读到「酒馆战棋」，但没有「等级 1028」（x≈.74-.79 被 .75 裁掉）；`lobby_wide` (x.25-.85) 同时读到「酒馆战棋」「等级」「1028」。因此 `DeckSelectionWatcher` 将 `lobbyLines` 归一化文本加入 `lobbyArenaMode/lobbyBattlegroundsMode` 判定，`lobbyRect.width = 0.60W`（右到 .85W）。同一「你的等级」：lobbyBattlegroundsMode→battlegroundsRating，lobbyArenaMode→arenaRating；恢复 `AppModel` 加载 arenaRating 及竞技场页面写入（v2.0.16 曾误删导致竞技场实时分数不见了）。BG 卡片/竞技场卡片分别独立显示 | 用户反馈：竞技场实时分数不见了；随后：酒馆战棋分数又识别成了竞技场分数 |
| M4.21.20 | v2.0.22 · 2026-12-17 | **客户端段位标题补实时星数**：`RankBracketCard.rankHeaderText` 在 `activeRankLadder.title · pos.title` 后，当 `currentRankStars` 存在且非传说时追加 ` · N★`（如 `标准 · 铂金 4 · 1★`），与记牌器徽章旁同源；传说不显示。`rankStarsByLadderV1` 已由 v2.0.15 的启动加载保护持久化 | 用户反馈：这个位置要记录星数（截图：记录胜率标题 `标准 · 铂金 4`） |
| M4.21.19 | v2.0.22 · 2026-12-17 | **纠正 996 归属：酒馆战棋独立卡**：用户确认「你的等级 996」是酒馆战棋积分而不是竞技场等级。`DeckSelectionWatcher` 不再在 `lobbyArenaMode` 下调用 `applyScreenDetectedArenaRating`；启动时删除旧 `arenaRating` key（`ArenaRunsCard` 不再显示 996）。`battlegroundsRating` 仍由 `lobbyBattlegroundsMode` 写入并持久化。`DashboardHeader` 的 BG 徽章移除，改在右列加 `BattlegroundsScoreCard`（CardShell：icon crown + 「酒馆战棋」标题 + 「等级积分」尾标 + 54pt 图标块 +「酒馆战棋分数」大号数字 + 说明），和 Arena 的 CardShell 同风格但独立；无值时显示「等待识别」。记牌器不显示 Arena/BG 分数。`ArenaRunsCard` 的标题后竞技场等级不再被填充 | 用户反馈：酒馆战棋分数识别成了竞技模式；客户端也要单做类似竞技模式的框框 |
| M4.21.18 | v2.0.22 · 2026-12-17 | **选牌页段位 OCR 专用裁剪**：实测 3024×1964 全屏截图上 0.70H 的大中央裁剪 Vision 漏掉数字5；改为 `x .35–.85, y .02–.50` 的 0.48H 裁剪后，`rankcrop_a/b/c/d` 均读出 `5`，`RankStarRecognizer` 得 `Optional(2)`（2 亮星，1 暗星），`leagueForLobby` 得 `platinum 0.78`。同一裁剪里另有 7 个 `2`（牌表法力/小数字，h≈.02），因此候选要求 `observation.boundingBox.height >= 0.04`（段位数字 h≈.06–.08）。`lobbyLadder` 由顶部标题「标准/狂野/经典/幻变」读取并写对应段位簿。大 0.70H 裁剪仅留给竞技场等级/战棋「你的等级」 | 用户反馈：客户端依旧识别不到；进入相关页面自动检索 |
| M4.21.17 | v2.0.22 · 2026-12-17 | **酒馆战棋分数独立成第三种模式**：`AppModel.battlegroundsRating`（`@Published`，`UserDefaults` key `battlegroundsRating`，`applyScreenDetectedBattlegroundsRating` 要求 >0 且值变化才写）；`DeckSelectionWatcher.lobbyBattlegroundsMode` 由 OCR 标题/右栏包含「酒馆战棋」「战棋」「battleground」判断；同一个「你的等级 996」解析结果：`lobbyBattlegroundsMode → battlegroundsRating`，`lobbyArenaMode → arenaRating`，两者不再混。`BattlegroundsScoreCard`（`DashboardView` 右列）显示独立蓝色「酒馆战棋分数 996」；`DashboardHeader` 不显示 arena/BG 徽章；`ArenaRunsCard` 标题后仍是「竞技场等级」，记牌器不显示 arena/BG 分数。天梯模式 OCR 用 `lobbyLadder`（顶部「标准/狂野/经典/幻变」标题）选择各自段位簿并在不同时 `selectRankLadder`；所有值每次页面可见都重扫，`!=` 才改 | 用户反馈：额外单做酒馆战棋分数检索逻辑，和另外两个模式一致，软件要区分不同模式 |
| M4.21.16 | v2.0.22 · 2026-12-17 | **对局内误判不覆盖选牌页段位**：实测 `after_v2015_final.png` 下底部徽章被 `RankMedalRecognizer.recognize` 判为 bronze5 (l=0.70)（同截图此前选牌页已识别 platinum5 + 2★；`rank_capture_debug.png` 则 platinum7 0.78），`rankPositions` 被覆盖为青铜、`rankStars` 清空。`RankMedalReader` 在校验置信度后，如果 `rankStarsByLadder[ladder] != nil` 且已有 position 就 return（不再 applyScreenDetectedRank）；选牌页的颜色分类仍可更新。保证刚读到的铂金5和实时星数不被金棕背景的小徽章误判盖掉 | 用户反馈：客户端依旧识别不到实时段位 |
| M4.21.15 | v2.0.22 · 2026-12-17 | **竞技场等级仅来自竞技场页面**：`ArenaRatingTextParser` 仍从「你的等级」读数字；`DeckSelectionWatcher` 将 lobbyRect 高度 `.58H → .70H`（实战全屏 Arena 截图 Vision 只返回「你的等级」、没有 996，扩高后同时返回 996），并把写入包在 `lobbyArenaMode` 条件内，酒馆战棋页面的「你的等级」不再当竞技场等级；`AppModel` 启动时清除旧版本存的 0/无效 arenaRating，`applyScreenDetectedArenaRating` 要求 >0 | 用户反馈：竞技场分数识别成了酒馆战棋的分数 |
| M4.21.14 | v2.0.22 · 2026-12-17 | **竞技场张数仍 28 的根因修复**：检查 `Decks.log`：`Finished Editing Deck` final code 30 张，`Arena.log` 弃牌后 `OnChoicesAndContents` 两次均 28 张（与 final 对比少 4、多 2），且无红选阶段的 `REDRAFTING`/`Finished Editing`（重启新会话 22:37 后仅剩 28 张列表）。先前 `applyArenaDraftSnapshot` 用 `state.cards` 28 覆盖了已采纳的 30。现在 active/redrafting 且 `redraftPicks` 为空时，若 `arenaDecks[state.deckID]` 有 30 张则以它为准；有 `redraftPicks` 时以 `lastArenaDeck`（30）为底 + picks=35。保存 30 张 `arenaDecks` 供重启后新日志仍保持 30。玩家截图显示覆盖层仍 28 → 修复后显示 30 | 用户反馈：检查是否选牌弃牌时已记录错误 |
| M4.21.13 | v2.0.22 · 2026-12-17 | **选牌页完整段位实时识别**：`RankMedalRecognizer.leagueForLobby(image:digitBox:)` 放大徽章色块按 hue/sat/val 判联赛（截图样本返回 platinum 0.78，与 922-row 现有颜色规则相同）；`DeckSelectionWatcher` 的中央 2x OCR 对任一 1…10 数字调用 `RankStarRecognizer`（`Optional(1)`）和 `leagueForLobby`，取 league+tier+stars 构造 `RankPosition` 并 `selectRankPosition`（清旧星/旧段位），再 `applyScreenDetectedRankStars`。因此无需预先手动设置正确级数，也不再把标准铂金10误认后不更新。子菜单改一级 Section、客户端无星版徽章、记牌器实时 `1★`、主界面「竞技场战绩」标题后等级 996（v2.0.14）一并保留 | 用户反馈：客户端依旧识别不到实时段位（截图：铂金5 一颗亮星，界面停在铂金10） |
| M4.21.12 | v2.0.22 · 2026-12-17 | **竞技场等级位置调整**：`arenaRating` 从 `DashboardHeader` 顶部状态栏移到 `ArenaRunsCard` 的「竞技场战绩」标题 trailing 中（`竞技场等级 996` 金色小徽章，紧跟标题后面）；「N 轮 · 按套牌 ID 推断」的轮数挪入卡片说明文案，不改变识别与持久化逻辑，仍不进入记牌器 | 用户反馈：竞技场等级应放在客户端「竞技场战绩」后面 |
| M4.21.11 | v2.0.22 · 2026-12-17 | **排位星数 / 竞技场等级 / 手动菜单**：新增 `Resources/rank_emblems_starless`（50 张，去除烘死的 3 星并居中缩放 96×96），`RankEmblemArtwork.starlessURL` / `RankEmblemImageCache` 支持星数开关；客户端 `currentRankRow` 用无星版，记牌器用无星版 + `currentGameRankStars` 的 `★` 实时数字（`rankStarsByLadderV1` 持久化，按标准/狂野/经典/幻变分开）；`RankStarRecognizer`（OCR 的 5 号 bbox 上方 2.0–4.8 个数字高度内，按亮金色连通域、面积/长宽过滤后 0–3 颗）由 `DeckSelectionWatcher` 的 2x 中央 OCR 调用，只在非竞技场、已看到「开始」且数字等于当前段位级数时写入，防止误识别。`ArenaRatingTextParser` 从 OCR 行（「你的等级」「996」）解析 0–5 位等级，`ArenaRating` 持久化，v2.0.22 起改放在 `ArenaRunsCard`「竞技场战绩」标题后的 trailing 中显示，`OverlayViews` 不输出。`currentRankRow` 的 `Menu` 嵌套 `Menu` 改为 `Section` 一级列出 1–10 级，解决点击铂金后子菜单在手移动到具体级数前自动消失。新增 `RankStarRecognizer` 合成像素测试、竞技场等级文字解析测试 | 用户反馈：客户端段位不需三颗星、记牌器显示实时星数、竞技场显示 996 级但记牌器不显示；识别图中星位；手动点铂金后子菜单消失 |
| M4.21.10 | v2.0.22 · 2026-12-17 | **竞技场重选同步 + 变形身份修复**：`ArenaLogParser.redraftPicks` 记录重选 5 张；`DecksLogUpdate.finishedEditingDeck` / `adoptEditedDeck(cards:)` 在 `Finished Editing Deck` 后立即用 30 张最终 deckstring 覆盖暂态牌表并更新 `arenaDecks`；`isArenaRedraftAwaitingFinalDeck` 阻止 `DeckSelectionWatcher` 用只含可见行的编辑者 OCR 覆盖；暂态 35 张 = 上一份完整 30 张 + picks。另修 `handleRevealEntity` / `handleTagChange`：`CHANGE_ENTITY` 的显式 `CardID=` 优先于括号中滞后的旧 `cardId`（曾在 历战无面者→星辰的学生 + 亡语洗入后让牌库补全校验失败、实际牌库 12 显示约 9 张未知牌）。Firestone 参考：`ArenaDraftManagerService.currentDeck$$` 以实时 `DeckInfoFromMemory.DeckList` 为权威源，红选期间随 memory currentDeck 更新；日志版无内存读取，故以 `Decks.log Finished Editing Deck` 作为等价权威快照 | 用户反馈：锈烂蝰蛇交易后牌库识别不了；竞技场失败重选 5 张/弃 5 张期间识别错误；参考 Firestone 解法 |
| M4.21.9 | v2.0.11 · 2026-12-17 | **竞技场胜场底图去 0**：`arena_wins_wings.png` 原先带截图里烘死的白色 0；用边界扩散补齐中央金色盾牌底纹，彻底移除旧 0 / 黑描边。翅膀/失败方格布局与 `ArenaOutlinedNumber`（黑边白心）动态胜场数字不变 | 用户反馈：竞技场胜场图标抠图有问题，底图像有个 0 |
| M4.21.8 | v2.0.10 · 2026-12-17 | **标准/狂野实时段位移位放大**：`TrackerTitleBar` 移除段位徽章/文字胶囊，`TrackerHeroHeader` 在「来自炉石」后新增同一位置的段位徽章（`RankEmblemView` 22pt→28pt，高度 28，保留 `pos.tinyTitle` 与记录分组 help）；与 `ArenaCompactScoreBadge` 的 hero 标题位置一致 | 用户反馈：标准狂野实时段位的位置也改为和竞技场战绩图标一致，图标改大一点 |
| M4.21.7 | v2.0.9 · 2026-12-17 | **客户端竞技场战绩图标统一**：`ArenaRunsCard` 每条 `英雄（胜-负）` 后不再只放单张胜场翅膀图，改为与记牌器同一个 `ArenaCompactScoreBadge`（金色翅膀胜场数字 + 3 个失败方格；黑边白心数字、`ArenaLossPips`）；记牌器的实时位置与 0-0 新轮次修正保持不变 | 用户反馈：客户端竞技场战绩图标也修改和记牌器一致 |
| M4.21.6 | v2.0.8 · 2026-12-17 | **竞技场实时成绩修正**：`currentArenaRun` 在当前 `currentDeckKey` 有值时必须匹配该套牌；新轮次尚无已完成对局返回 nil 并按 0-0 显示，不再回退上一轮已关闭的 5-3；实时成绩从记牌器顶端标题栏移到我方英雄标题的「来自炉石」徽章之后，并留 6pt 间距；胜场数字改为黑色描边、白色字心（`ArenaOutlinedNumber`）；控制台 `英雄（胜-负）` 后的胜场徽记不变 | 用户反馈：记牌器和目前成绩并不对应；实时成绩放在来自炉石后面，与前面略空一点距离 |
| M4.21.5 | v2.0.7 · 2026-12-17 | **竞技场显示范围调整**：实时胜场/失败翅膀徽记只保留在记牌器实时区域（`ArenaCompactScoreBadge`，含胜场数字与 3 个失败方格）；控制台移除顶部 `ArenaScorePanel`，改为每条竞技场战绩的「英雄（胜-负）」后只显示该轮胜场徽记 `ArenaWinEmblemView`；沿用 v2.0.6 的标准/狂野自动识别、独立段位与记录胜率分区 | 用户反馈：竞技场实时显示仅记牌器，客户端（5-3）后只需要 5 胜配图 |
| M4.21.4 | v2.0.6 · 2026-12-17 | **段位标识对齐炉石**：`RankedLadder` 将标准/狂野/经典/幻变分开；`rankPositionsByLadder`/`rankBracketsByLadder` 持久化并迁移旧单一段位；屏幕识别按对局模式落账；`RankEmblemView`（青铜→钻石各 10 阶 + 传说共 51 张原版徽记 PNG，来自 BoostRoyal）；记牌器我方标题显示徽章，`ArenaWinEmblemView`/`ArenaLossPips` 在竞技场显示当前轮次胜场与失败方格，控制台竞技场战绩卡顶部当时为翅膀面板（v2.0.7 移除）；控制台标准/狂野段位标题随筛选切换；记录胜率卡新增标准/狂野「记录模式」，职业/卡组/段位胜率及下钻卡组详情按当前天梯统计、不混合；新天梯开局按日志模式自动切换标准/狂野；记牌器段位徽章放大到 22pt（v2.0.10 改为 28pt）；竞技场筛选时改显示竞技场战绩卡 | 用户反馈：客户端和记牌器段位标识要对齐炉石，区分标准/狂野，并识别竞技场 |
| M4.21.3 | v2.0.5 · 2026-12-17 | **段位数字 OCR 修复**：`RankMedalRecognizer` 的 0–9 模板匹配加入原始形状 IoU（0.7 权重）+ 膨胀 IoU（0.3 权重），解决真实「铂金7」7 与 2 模板几乎打平的问题；识别门槛 `score >= 0.60 / margin >= 0.03`，自动识别门槛降至 0.60；新增真实截图规范化字形回归测试（7 必须命中，9 仍正常） | 用户反馈：铂金7显示铂金9 |
| M4.21.2 | v2.0.4 · 2026-12-17 | **洗入牌库追踪**：`Entity` 记录首次进牌库的回合/时间；`GameSnapshotBuilder` 新增 `DeckInsertionEventInfo` / `deckInsertionEvents`（按来源聚合 `DISPLAYED_CREATOR`/`CREATOR`，分我方/对手）；`OverlayTabs` 在双方「牌库中」添加「未知洗入牌」行，`EffectsPanelView` 新增「牌库洗入」节；排除初始牌与对战开始牌；`DeckInference` 保留事件 | 用户反馈：宇宙具象及类似洗入牌库效果未在记牌器与全局影响中记录 |
| M4.21.1 | v2.0.3 · 2026-12-17 | **职业徽记图标**：`ClassBadge` 从单字（战/萨/潜/圣/猎/德/术/法/牧/恶/死/中）改为 Hearthstone Wiki 来源的 12 个官方职业徽记 PNG（含中立）；支持离线资源、NSCache、悬停职业全名与 VoiceOver 标签；统一覆盖控制台、记牌器、卡组详情、段位职业筛选等所有 ClassBadge 位置 | 用户反馈：用图中职业图标替换文字简称 |
| M4.21 | v2.0.2 · 2026-12-17 | **卡牌详情统一单点显示（悬停预览 / 点击固定）**：`DeckDetailView` 新增 `hoveredCardID` + `selectedCardID` 合并为 `activeCardID = hovered ?? pinned`，右侧详情位统一消费；卡牌行不再启用全局 `CardHoverArea` 悬浮窗（避免同一张牌两处详情），改为 `.onHover` 写入 `hoveredCardID`（移走即消失，已固定时回落到固定牌）；`onRowTap` 点击固定，点另一张切换；外层容器 `.onTapGesture` 取消固定（详情面板自身消费点击避免误消失）；「关闭 / 返回对阵」同时清空两者；固定 / 悬停状态有文字提示；卡片描边区分固定（实线）与悬停（浅色） | 用户反馈「卡牌详情重复显示了，用一个位置，点击和悬停同一位置，点击可停留，点别处消失，移走消失」 |
| M4.22（下一） | 待定 | D1 个人分析二期（完整筛选 / 时间趋势 / 对局列表 / 特征建议）、C21 回放二期（逐事件 / 筛选 / 导出）、A14 动态生成池扩展 | 剩余 P1.5 收尾 |
| M5（后续） | 待定 | F4 统一资源 manifest/哈希、F5 赛季字段与段位曲线、D4 对局导出/导入、C23 应用内套牌构建器、C25 轮到我的通知 / 隐藏身份 | 本地进阶能力 |
| M6（后续） | 待定 | F5/B 组社区后端：上传契约 v2 + opt-in、B14/B15/B19，随后 B13/B16/B17/B18 | 社区统计与环境数据 |
| M7（后续） | 待定 | C18 酒馆战棋、C20 决斗/佣兵、C19.2 选牌助手、C22 成就/收藏、C24 Twitch/Discord/贴屏 | 模式扩展与大模块 |
| 附篇 | 待定 | D5 打法学习 L0 动作流 → L1 画像二期 → L2 习惯检索 → L3 候选打分 MLP → L4 LLM 教练 | 见篇末附篇 §11 |

#### 已对齐 / 部分对齐 / 未对齐（按能力组）

| 能力组 | 状态 | 已对齐 | 主要未对齐 |
| --- | --- | --- | --- |
| Constructed 局内记牌器基础 | ✅ | 我方/对手牌库、手牌、场面、其他；对手已知手牌、已打出、奥秘；自动识别卡组；模式筛选；所有随从/地标入场顺序及来源；三套环境池 | 部分关系修正、动态效果/未知生成牌（A14 仅 11 张引用子集） |
| 对手手牌元数据 / 奥秘助手 / 牌表 | ✅/◐ | 抽牌回合、buff、锻造；按职业/模式/派系收窄的奥秘候选 + 手动排除/恢复；原型证据列表；**A13 手动导入对手牌表（v1.13.0）** | 更多卡牌特例约束；A15 PvE 自动导入；按对手名绑定多份牌表 |
| 计数器、峰值、计时 | ✅/◐ | 疲劳/尸体/法强/挖宝/墓地 + 法力/生命峰值；场攻、法术派系、任务进度；A9 回合计时器；F1 绝对日期与跨午夜 | 离开前台暂停/计时开关；战棋金币（C18）；更多细分计数器 |
| 对局上下文与历史 | ✅/◐ | F2 历史 v2 信封、真实开局/结束时间、先后手、build/gameType/format；旧记录兼容与 `history.json.bak`；F3 `choices/<gameID>.json` 落盘；段位分段 / 精确段位字段（可选） | 赛季字段与维度；D4 导出/导入；B 组社区统计 |
| 关联牌 / 协同 / 悬停 | ✅/◐ | 相关池、衍生牌、悬停联动、语义费用光环/共享词条；新版 C'Thun 关联修正；A14「上一张…牌」动态关联 | 其余动态效果/未知生成牌（A14 扩展）、更多卡牌规则 |
| 结算与发现 | ✅/◐ | A8 关键牌回顾（资源 + 自动补充 + 合并 + 手动在线更新）；F3 ChoiceRecord 解析/落盘；A10 本地发现记录与结算展示 | B17/B19 社区统计；更多关键牌资源运营；F4 统一 manifest |
| 个人统计与牌组管理 | ✅/◐ | 历史/模式/段位筛选；**D2 记录胜率卡片**（11 职业 → 6 段位 → 职业总胜率 → 卡组列表 → 卡组详情对阵全职业）；**D3 卡组版本合并**；**D1 打法画像 MVP**；精准段位屏幕识别；卡组详情独立窗口 | D1 二期（完整筛选/时间趋势/建议）；赛季/段位曲线；C23 应用内套牌构建器；D4 导出 |
| 竞技场（C19） | ◐ | **C19.1 本地轮次战绩**（3 负/12 胜切分）；套牌 30 张牌表自动保存与旧日志补齐；单轮详情（牌表 + 本轮对阵全职业 + 逐场记录 + 回放）；`Arena.log` 选牌跟随；选牌页 OCR 跟随；37.x 环境与禁选 | C19.2 三选一助手/选项统计、奖励数据、C19.3 传奇/移除卡建议、C19.4 职业/牌张统计、B17 社区 meta；主动放弃轮次的边界推断 |
| 回放 / 成就 / 收藏 / 通知 / Twitch | ◐/❌ | **C21 逐回合回放 MVP**（仅双方可见字段）；**独立回放窗口**（v1.20.0，与卡组详情外框一致）；直播模式仅“切到直播软件仍保留悬浮窗” | C21 二期（逐事件/筛选/压缩/导出/分享）；C22 成就/收藏；C24 Twitch/Discord/贴屏；C25 轮到我的通知、隐藏身份、主题/无障碍 |
| 打法学习（D5/D6） | ⏳ | D1 画像 MVP、F1 事件时间戳、F3 选择记录可复用 | L0 动作流（P-A，全部后续前置）、L1 画像二期、L2 习惯检索、L3 自训 MLP、L4 LLM 教练、S2/S3 服务器化 |
| 社区 meta / 换牌 / 卡牌统计（B 组） | ❌ | — | B13–B19 全部、F5 赛季/段位 API、opt-in 上传后端与隐私链路 |
| 酒馆战棋 / 决斗 / 佣兵 / 乱斗 | ❌ | 模式识别；乱斗/战棋只识别 `GameType`，无专用解析 | C18（C18.0–C18.4 全部）、C20、B18 |

#### 0.0.1 尚未实现的功能清单（截至 v2.0.38，按优先级）

> 口径：这里只列**尚未实现**或**只做了本地 MVP/部分子集**的功能；已实现细节见各章节与 §0.3。规模 S/M/L/XL 为相对工作量。

| 优先级 | 条目 | 状态 | 尚未实现的部分 | 依赖 / 备注 |
| --- | --- | --- | --- | --- |
| P1 收尾 | F4 统一资源更新通道 | ◐ | 统一 manifest、文件哈希/签名校验、版本与回滚清单；目前卡牌库/环境/原型/关键牌各自独立下载 | 需先定资源清单格式；不阻塞现有更新 |
| P1 收尾 | A9 回合计时器剩余 | ◐ | 离开前台暂停刷新、显式开关（语义明确为日志时间） | 可选；不影响使用 |
| P1 收尾 | A14 动态效果与未知生成牌 | ◐ | 目前仅「上一张…牌」确定性引用子集（11 张）；其余牌面特例（Tess/Fizzle/Mixtape 等生成池、未知混合药剂来源、provenance） | 按牌面规则逐张维护 + 测试样本 |
| P1.5 | D1 个人分析二期 | ◐ | 完整多维筛选（卡组/模式/对手/先后手/时间窗/段位联动）、时间趋势图、单卡/对局列表下钻、基于特征的自动建议 | 特征落盘；见附篇 L0/L1 |
| P1.5 | A15 PvE 对手牌表自动导入 | ❌ | 先做日志 spike（Dungeon Run/Book of Heroes 是否有 PvE 牌表线索）；未验证不立项 | 低优先级 |
| P2 | B 组社区数据（B13–B19） | ❌ | 上传契约 v2 + 后端/存储/限流/幂等、opt-in 与撤回删除、k-匿名聚合、客户端上传开关；B14 换牌统计、B15 卡牌级、B19 发现/抽到、B13 环境/卡组胜率、B16 对阵/分段/曲线、B17 竞技场 meta、B18 乱斗 | 用户明确产品决策 + 服务器部署；隐私合规评审 |
| P2 | F5 赛季/段位数据源深化 | ◐ | 赛季字段与切换、段位曲线（联赛/传说分开）、传说多位名次 OCR/手工历史的赛季归属、官方 API/OAuth 评估 | 段位现为屏幕识别（青铜–钻石 1–10）+ 手动精确选择 |
| P2 | D4 对局导出 / 导入 | ❌ | 历史/回放导出 JSON/JSONL、导入合并、备份/排障 | 用户主动触发，本地文件 |
| P3 | C18 酒馆战棋 | ❌ | C18.0 日志 spike、C18.1 本地 overlay（英雄/等级/金币/生命/随从/回合）、C18.2 对手与回顾、C18.3 社区 meta、C18.4 战斗赔率模拟器 | 需真实 BG Power.log；独立模式解析，不能污染 constructed |
| P3 | C19 竞技场剩余 | ◐ | C19.2 三选一 overlay（当前选牌页只跟随已选牌/牌表 + OCR，不显示三选项与来源/社区统计）、C19.3 传奇/移除卡建议、C19.4 职业/牌张统计、奖励字段；B17 社区数据；主动放弃时的轮次切分校正 | 选牌三选项日志源需再验证；B17 依赖后端 |
| P3 | C20 决斗 / 佣兵 | ❌ | Duels run/英雄/宝藏/牌组模型；Mercenaries 队伍/技能/装备/任务 | 先 spike 日志覆盖；未验证前不承诺 |
| P3 | C22 成就 / 收藏 / 开包 | ❌ | 原生成就（无数据源，先验证）、本地自定义成就、收藏/开包增量采集、包保底记录 | 数据源先行；不宣称同步炉石成就 |
| P4 | C21 回放二期 | ◐ | 逐事件回放（当前为逐回合精简快照）、回放列表筛选（模式/英雄/卡组/对手搜索）、压缩与体积预算、导出/分享、在线回放 | 依赖 F1/F3 事件流；本地默认 |
| P4 | C23 应用内套牌构建器 | ❌ | 卡池筛选/搜索、费用曲线、张数合法性校验、保存/导出（现有导入/导出与 OCR 跟随不是构建器） | 复用 CardDB/DecklistExporter；无需后端 |
| P4 | C24 Twitch / Discord / 贴屏原位 UI | ❌ | Discord Rich Presence、Twitch Extension、游戏内贴屏（坐标映射）；当前均未开始 | 独立项目；Twitch 需服务器 |
| P4 | C25 一般功能剩余 | ◐ | 「轮到我」macOS 通知/提示音、直播隐藏身份/对手名、面板透明度/主题定制、快捷键与无障碍（VoiceOver/对比度）、多语言 | 现有仅“直播模式保留悬浮窗可见” |
| 可选 | D5 打法学习 L0–L3 + 服务器化（附篇 P-A…P-I） | ❌ | L0 动作流（`ActionEvent`、`actions/`、攻击/技能/目标/决策前局面）、L1 画像二期、L2 习惯检索、L3 候选打分 MLP（导出/训练/评估/Core ML/接入）、S2 本机训练闭环、S3 服务器化、P-H 个性化微调、P-I 联邦 | **P-A 动作流是全部后续前置**，尚未开工；L3/L4 必须过评估门禁 |
| 可选 | D6 LLM 教练 / 复盘（附篇 L4） | ❌ | 赛后复盘/周报的自然语言摘要、默认关闭 + 白名单脱敏 + 失败回退 | 需产品决策是否允许云端调用；不做局内实时建议 |

##### 分组速览（与上表一一对应）

- **P1 收尾（部分完成）**
  - F4 统一资源更新通道：卡牌库 / 环境 / 原型 / 关键牌目前各自独立下载，缺统一 manifest、哈希/签名校验与回滚清单。
  - A9 回合计时器剩余：离开前台暂停刷新、显式开关。
  - A14 动态效果：只覆盖 11 张「上一张…牌」确定性引用；其余生成池（Tess / Fizzle / Mixtape 等）、未知混合药剂来源未做。
- **P1.5**
  - D1 个人分析二期：完整多维筛选、时间趋势、对局列表下钻、基于特征的自动建议。
  - A15 PvE 对手牌表自动导入：未做，需先验证日志是否有 PvE 牌表线索。
- **P2（当前最大缺口）**
  - **B 组社区数据 B13–B19 全部未开始**：天梯环境/卡组胜率、换牌统计与建议、卡牌级胜率、发现/抽到统计、对阵与分段曲线、竞技场 meta、乱斗；含上传后端、opt-in 与撤回删除、k-匿名聚合。
  - F5 赛季/段位深化：赛季字段与切换、段位曲线、传说多位名次识别、官方 API（现状为屏幕识别青铜–钻石 1–10 + 手动精确选择）。
  - D4 对局导出 / 导入。
- **P3**
  - C18 酒馆战棋（全部）、C20 决斗/佣兵（全部）、C22 成就/收藏/开包保底（全部）。
  - C19 竞技场剩余：C19.2 三选一助手、C19.3 传奇/移除卡建议、C19.4 职业与牌张统计、奖励数据、主动放弃时的轮次边界校正。
- **P4**
  - C21 回放二期：逐事件回放（现状为逐回合精简快照）、列表筛选、压缩、导出/分享。
  - C23 应用内套牌构建器（现有导入/导出与选牌页 OCR 跟随不算构建器）。
  - C24 Twitch / Discord / 游戏内贴屏。
  - C25 一般功能：「轮到我」通知/提示音、直播隐藏身份、面板透明度/主题、无障碍与多语言（现状直播模式只保证悬浮窗可见）。
- **可选**
  - D5 打法学习 L0–L4 全部未开工，其中 **L0 动作流是所有后续层级的前置**；D6 LLM 教练/复盘同样未开始。

##### 建议的下一步（本地优先）

> 若要继续推进，优先做 **D1 个人分析二期** 或 **F4 统一资源清单**：两者都是**纯本地实现，不依赖后端与隐私合规评审**，能直接补齐现有体验短板；B 组社区后端、F5 官方数据源、C18/C20/C22 等需要产品决策、服务器或真实日志 spike，应排在本地收尾之后。

#### 下一步顺序（严格按依赖）

1. **P1/P1.5 本地收尾**：D1 二期（完整筛选 / 趋势 / 建议）、A14 动态生成池扩展、F4 统一资源清单、C21 二期（逐事件/筛选/导出）、D4 对局导出（可选）。
2. **P2 后端**：先定 B 组上传契约 v2 与 opt-in/隐私链路，搭后端聚合与 B14/B15/B19；F5 赛季/段位扩展与曲线；rank/赛季可用后再做 B13/B16/B17/B18。
3. **P3/P4 模式与工具**：C19.2 选牌助手与 C19.4 统计、C18 酒馆战棋本地 MVP → 进阶、C20、C22、C23、C24/C25。
4. **D5 打法学习（附篇）**：先做 L0 动作流（P-A，真实日志核对），再做 L1 画像二期、L2 习惯检索；L3 本机模型在换牌场景先行且须过评估门禁；L4 默认关闭，S2/S3 仅在 P-A→P-F 通过后启动。详见附篇 §11 与 §14.13。

> 每次发版后更新本节、§0.0.1 与 §0.3 的覆盖矩阵；不要把“已规划”写成“已实现”。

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
| 7 | B13/B16 依赖 rank，但没有采集方案 | Power.log 当前样本中没有 rank/season；Firestone 通过 MindVision 内存读取插件获取 `LeagueId/RankValue/LegendRank`（macOS 无法照搬），已改用屏幕识别徽章 + 手动精确选择（v2.0.2） | F5 数据源矩阵；D2 单独设计 rank OCR/手工/API 等来源 |
| 8 | 选择/发现记录没有落地 | `DebugPrintEntityChoices` 目前只用于本地玩家身份；`ChoiceType` 实测只有 `MULLIGAN` / `GENERAL`，发现需要额外分类 | F3 统一 ChoiceRecord；A10 只展示有把握的结果 |
| 9 | 时间戳只被用于对局去重 | `Power.log` 每行有时间戳，但 `GameLogState` 没有存 `turnStartedAt` 等事件时间；A8/A9/回放都会被卡住 | F1 逐行时间戳 + 会话日期；A8/A9/A10/C21 共用 |
| 10 | 历史数据模型偏薄 | `MatchRecord` 没有 `startedAt/endedAt/localIsFirst/build/rank`；当前 `date` 是写入时间，不是开局时间 | F2 MatchContext + 历史 schema 迁移 |
| 11 | 缺少 Firestone App 功能 | 对手牌表导入、个人分析/筛选、卡组版本合并、段位曲线、卡组构建器、通知/直播模式 | A13、D1–D3、C23–C25 |
| 12 | 缺少模式扩展的完整范围 | 酒馆战棋只写了一个 MVP；竞技场、决斗、佣兵、成就/收藏的主数据源未验证 | C18–C24 拆阶段；先做数据源 spike |
| 13 | 后端只给了选型和骨架 | 没有校验/防滥用/限流/重放、raw 数据保留期限、删除入口、schema 版本、样本偏差、实验/回滚 | §4.4 后端规格；§4.12 数据质量与合规 |
| 14 | 工程验收不足 | 没有历史迁移、资源校验、真实日志回归语料、性能预算、隐私测试、发布前版本一致性检查 | §8–§10 质量与发布门禁 |
| 15 | 法律/数据授权没有提 | archetype 快照来源、HearthstoneJSON、Firestone 商标/代码/数据不可直接复制 | §8 数据与合规；风险 R1 |
| 16 | 当前测试命令/基线已变化 | v1.9.0 为 55 组 / 4136 条断言；`swift run --disable-sandbox StoneDeckSelfTest` 仍可用 | §1.3 更新命令和基线 |

### 0.3 Firestone 功能覆盖矩阵

> 参考：Firestone Features wiki（<https://github.com/Zero-to-Heroes/firestone/wiki/Firestone-features>，读取日期 2026-12-17）。只做功能对齐，不复制 Firestone 代码、数据或 UI 资产。
> 状态：✅ 已完成；◐ 部分完成；❌ 未实现；⏳ 已规划但依赖前置 spike/后端。

| Firestone 能力 | 当前状态 | 缺口/对应条目 |
| --- | --- | --- |
| 我方牌库/手牌/场面/其他 | ✅ | 现有双面板 |
| 对手已打出/已知手牌/已知牌库 | ✅ | 现有 |
| 对手已知手牌：抽牌回合、buff、锻造 | ✅ | A2 |
| 对手手牌未知牌/混合药剂/生成来源 | ◐ | A14（未知混合药剂、生成牌来源） |
| 对手牌表手动导入 | ✅/◐ | **A13 手动导入 v1.13.0**；缺 A15 自动导入与按对手名绑定多份 |
| 奥秘候选、模式/派系收窄 | ✅/◐ | A3.1 已补候选手动排除/恢复；v1.3.1 起竞技场候选按 37.0 赛季系列池；更细的卡牌特例约束仍可追加 |
| 计数器（场攻、法术派系、任务等） | ✅ | A4.1 已补场攻、法术派系和任务进度；更多细分项按需追加 |
| 最大法力/生命、战棋金币 | ◐ | A5；战棋金币在 C18 |
| 随从入场顺序 | ✅ | A6.1：全体入场事件，区分手牌打出/召唤衍生 |
| 协同高亮/相关牌/悬停手牌联动 | ✅ | A7/A11/A12；v1.3.1 起竞技场相关牌按 37.0 赛季系列池 |
| 关键牌回顾 | ✅ | **A8 v1.8.0** + 在线更新 v1.11.0；统一 manifest 待 F4 |
| 回合计时器 | ✅ | A9；以日志时间显示，异常旧日志/回放不显示 |
| 发现/抽到统计 | ◐ | **A10 本地发现记录/展示 v1.8.0**；社区 B19 未做 |
| 换牌统计/建议 | ◐/❌ | F3 选择记录与 D1 换牌保留率本地 MVP 已有；**B14 社区换牌统计/建议未做** |
| 天梯环境/卡组胜率、段位筛选 | ◐ | **本地段位分段统计 v1.14.0 + 精确段位识别 v1.19.0**；社区 B13 未做 |
| 卡牌级换牌/抽到/发现胜率 | ❌ | **B15 + B19 未做**（本地已存选择/事件数据） |
| 个人统计、对局筛选、卡组版本合并 | ✅/◐ | 历史列表 + 模式/段位筛选 + 记录胜率职业/卡组下钻 + 卡组详情对阵全职业；**D1 画像 MVP**；**D3 版本合并 v1.15.0**；**D2 精确段位屏幕识别 v1.19.0**；缺 D1 二期筛选/趋势/建议 |
| 段位/赛季曲线 | ◐ | 6 段分组 + 精确段位（手动 / 屏幕识别）已做；**赛季字段、曲线、传说名次历史未做** |
| 卡组构建器 | ❌ | **C23**（现有导入/导出与 OCR 跟随不是构建器） |
| 酒馆战棋、英雄选择/对手/战斗赔率 | ❌ | **C18**（分阶段；模拟器单独立项） |
| 竞技场 run、选牌、卡牌统计 | ◐ | **C19.1 本地轮次 + 套牌牌表 + 单轮详情 + 选牌跟随 v1.10/v1.20**；缺 C19.2 三选一助手、C19.3、C19.4 统计、B17 |
| 决斗、佣兵 | ❌ | **C20** |
| 乱斗 | ❌ | **B18** |
| 回放/逐回合复盘 | ◐ | **C21 逐回合回放 MVP v1.12.0 + 独立回放窗口 v1.20.0**；缺逐事件/筛选/压缩/导出/分享 |
| 成就、收藏、开包/保底 | ❌ | **C22a/C22b**（数据源先 spike） |
| 通知（轮到我）、直播模式/隐藏名字 | ◐ | 仅「直播模式保留悬浮窗」；**通知、隐藏名字、主题/无障碍未做** |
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
script -q /dev/null .build/debug/StoneDeckSelfTest
# 或
swift run --disable-sandbox StoneDeckSelfTest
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

**现状（v1.6.0 已落地）**：`MatchRecord` 已移到 `Sources/StoneDeckCore/MatchHistory.swift`，并增加可选 `startedAt`、`endedAt`、`localIsFirst`、`gameBuild`、`gameTypeRaw`、`formatRaw`。`MatchHistoryCodec` 写入 `{ schemaVersion: 2, matches: [...] }`，读取兼容旧的裸数组；首次从旧数组升级时 `AppModel` 保留 `history.json.bak`。记录层使用 F1 的开局/结束时间而不是写入时的 `Date()`，`localIsFirst` 只有在能够确定一方先手时才记录，否则为 nil。历史行现在展示先手/后手、开局、结束时间。`rank` 当前日志没有字段，v2.0.2 起由屏幕识别段位徽章写入可选 `rankPositionRaw`（映射到 `rankBracketRaw`），读不到时保留 6 段分组（见 F5）；v1.7.0 解析并保存 F3 选择记录，v1.8.0 落盘 `choices/<gameID>.json`；`replays` 仍待 C21。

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
| 玩家段位/赛季/传说 | **日志无字段；屏幕徽章可读** | 段位徽章 → `RankPosition`（v2.0.2，屏幕识别 + 手动精确选择） | ① 对局左下角段位徽章 OCR（已实现，2x 截图 + 字形模板 + 金属主色）② 手动精确录入 ③ Blizzard API/OAuth（评估中）④ 未来日志字段 | D2/B13/B16 |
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
  - 新增 `ArenaRotation`（`Sources/StoneDeckCore/StandardRotation.swift`）：37.0 赛季（2026-10-13 起）系列池为 `BE`、`TIME_TRAVEL`、`TITANS`、`WILD_WEST`、`ISLAND_VACATION`、`CORE`、`EVENT`；`CORE_HIDDEN` 是核心系列储备，不属于当前 Core Set。支持 `~/Library/Application Support/stonedeck/cards/arena_sets.json` 覆盖。
  - `CardDB.relatedPool(of:standardOnly:arenaOnly:)`、`CardDB.secretCards(for:standardOnly:arenaOnly:)` 和 `SecretHelper.candidates(arenaOnly:)` 使用同一竞技场环境；`GameSnapshotBuilder` 按 `PlayMode.arena` 传入。
  - 卡牌文本“发现一张奥秘”未写职业且未写“任意职业/另一职业”时，按来源职业收窄；因此猎人的泰坦锻造陷阱只出猎人奥秘。`CardEffectSemantics` 新增 `anyClass` 以保留“任意职业”文本的宽池语义。
  - 详情浮窗在竞技场显示“相关牌按竞技场当前环境筛选”，并显示隐藏的系列外数量。
  - 回归测试：竞技场 `TTN_302` 的相关牌与奥秘候选恰为 6 张猎人奥秘（4 张 `CORE`、1 张 `TIME_TRAVEL`、1 张 `TITANS`）；旧版/核心储备/法师奥秘被排除；`arenaRotationCardPool` 组 46/46、3997 条断言通过。
- **来源（2026-12-17 核对）**：官方 [37.0 Patch Notes](https://hearthstone.blizzard.com/en-us/news/24301454) 的 Arena Updates 列出该赛季系列；[37.2.2 Patch Notes](https://hearthstone.blizzard.com/en-us/news/24323167/3722-patch-notes) 只有单卡调整，没有系列轮换。下一次赛季轮换需更新 `ArenaRotation.defaultSets` 或让用户覆盖 `arena_sets.json`。
- **边界**：37.2.2 的单卡禁选/职业例外/降频详见 §3.3.3；v1.4.1 已将衍生牌/来源也接入三套环境池。

### 3.3.2 标准 / 狂野 / 竞技场三套环境数据（v1.4 / v1.4.1 / v1.5 / v1.5.1）

- **数据模型**：新增 `Sources/StoneDeckCore/FormatPools.swift` 的 `CardFormat`、`FormatPool`、`FormatPools`、`FormatPoolStore`。每份记录包含 `format`、`season`、`updatedAt`、`sets`；三个环境不再共用 `standardOnly` 一个布尔值。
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

### 3.5 A13 对手牌表手动导入（✅ v1.13.0 已实现）

- **现状（v1.13.0）**：Core 新增 `OpponentDeckPlan.swift`（`OpponentDeckPlan` / `OpponentPlanProgress` / `OpponentDeckPlanResolver` / `OpponentDeckPlanStore`），`GameSnapshot` 新增可选字段 `opponentDeckPlan` 与 `opponentPlanProgress`（默认 nil，不影响旧构造点）；`AppModel` 新增 `opponentPlans` / `activeOpponentPlanID` 与 `importOpponentPlan` / `useOpponentPlan` / `clearActiveOpponentPlan` / `deleteOpponentPlan`，持久化到 `~/Library/Application Support/stonedeck/opponent_plans.json`（信封带 schemaVersion，最多保留 8 份，同名同牌更新原条目）；控制台新增「对手牌表」卡片（粘贴代码/文本、可选名称、导入反馈、生效状态、最近牌表列表）；对手面板标题旁蓝色「已导入牌表」徽章（原型「疑似」徽章降级淡化），「牌库中」按牌表剩余显示、每行「牌表」标记。扣除范围：对手已打出（含奥秘）、已揭示在手的牌、从对手牌库被爆/被撕的牌；牌表带职业时只在对手职业一致且已知时套用，否则不套用；未知手牌/未知牌库保持未知。测试 `opponentDeckPlanImport`（解析/扣除/职业门槛/清除/持久化往返/去重/上限裁剪）。**未做**：A15 自动导入、按对手名字区分多份牌表、跨设备同步（不做）、导出/分享。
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

- **现状（v2.0.2 累计）**：
  - **6 段分段统计（v1.14.0）**：控制台「记录胜率」卡片可选 6 个段位分组（钻五以下 / 钻五到传说 / 传说 10000 开外 / 传说 10000–5000 / 传说 5000–500 / 传说 500 以内），新结束的对局写入 `MatchRecord.rankBracketRaw`；「最近对局」可按段位筛选并与模式筛选叠加；旧记录与未选段位的对局进入「未记段位」。
  - **记录胜率卡片（v1.16.0–v1.19.2）**：第一行 11 个职业（带该段位场次），第二行段位下拉；点职业显示该职业在当前段位总胜率 + 卡组列表（场次/胜率/胜负）；点卡组或「卡组详情 ›」打开独立窗口查看该卡组总胜率与对阵全职业胜率；切换段位自动选中该段位有对局的职业；任意职业可点（0 场显示空态）。
  - **按局锁定与同步（v1.18.0）**：`RankBracket.isRankedLadder` 仅对天梯 `GT_RANKED` 记录段位（无 GameType 时标准/狂野/经典/幻变兜底）；开局按 `gameCreatedToken` 锁定本局段位，中途改段位不改写正在进行的对局；悬浮窗我方标题栏显示段位小徽章，菜单栏「记录段位」可切换；结算后自动同步进段位/职业/卡组胜率与卡组详情。
  - **精确段位（v1.19.0）**：日志无 rank 字段，改为**屏幕识别对局左下角段位徽章**——`RankPosition`（青铜/白银/黄金/铂金/钻石 1–10、传说名次 → `RankBracket` 映射与编码持久化）、`RankMedalRecognizer`（2x 窗口截图、白色数字字形模板匹配 1–10、徽章金属主色判别联赛）、`RankMedalCamera` / `RankMedalWatcher`（天梯开局自动重试最多 8 次，手动改段位后不覆盖）；悬浮窗显示「铂金9」等；「记录胜率」卡片可手动选择精确段位（青铜 10…钻石 1 / 传说名次）或点「识别屏幕」重试；历史新增可选 `rankPositionRaw`，旧记录仍显示 6 段简称。
  - **未做**：赛季字段与赛季切换、段位曲线（联赛/传说分开）、传说多位名次 OCR、官方 API/OAuth 采集（方案 C）、段位随对局自动升降、旧对局批量补精确段位。**段位来源仍是“屏幕识别 + 手动”，没有假装自动检测。**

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

- **现状（v1.15.0 已实现）**：Core 新增 `DeckVariantGroup.swift`（模型、解析、合并/拆分/移除/重命名、本地存储 Envelope）；`DeckStats.summarize(deckKeys:legacyNames:)` 与 `RankBracketStatsBuilder.buildForClass` 支持多身份汇总与旧记录按名称兜底；`AppModel` 新增 `deckVariantGroups`（`deck_variant_groups.json`）、`deckVariantCandidates` 与合并/拆分/移除/改名/预览接口，卡组胜率与段位统计自动按版本组解析；`DeckDetailView` 顶部版本条显示版本组并支持合并其他版本（弹层勾选 + 组名）、管理与拆分。历史 `MatchRecord.deckKey` 不修改，拆分后自动恢复独立统计；同一 key 不能同时属于多个组（合并时从旧组移出，旧组不足 2 个版本自动解散）。测试 `deckVariantGroups`、`rankClassBreakdown` 覆盖。
- 对齐 Firestone：同一副牌的不同版本（改一张牌）可合并统计。
- 模型：`DeckVariantGroup { id, name, members: [deckKey] }`；历史记录仍保留原始 deckKey；查询时汇总成员；UI 可合并/拆分、改名；不删除原始历史。
- 处理冲突：同一 deckKey 不能同时属于多个组；删除/改名卡组不破坏组；合并后续统计回溯；可撤销。
- 验收：合并后胜率等于成员合计；拆分后恢复；重命名/新对局归属正确；旧记录 deckKey 缺失时按名称兜底并明确标注。

### D4 对局导出/导入（可选）

- 本地历史/回放导出为 JSON/JSONL（用户主动），用于备份/排障；不默认上传。
- 跨平台/移动端历史无法从本机日志恢复；不要承诺“全平台 profile”。

### D5 打法学习（L0–L3）

完整设计已并入篇末附篇：L0 动作流（动作目标/攻击/英雄技能/决策时局面）、L1 画像二期、L2 习惯检索、L3 本机候选打分 MLP（可选，换牌场景先行）。**先补 L0，再谈学习；无显著优于最强基线的证据不上线。**

### D6 教练 / 复盘（L4，可选，默认关闭）

赛事后复盘、周报、把统计讲成人话的 LLM 教练方案（默认关闭、仅赛后、只传脱敏摘要）见附篇 §8 与 §14。**不做局内实时最优出牌建议**（附篇 §9）。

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
| C19.1 本地模型 | ◐ **v1.7.0 轮次 + v1.10.0 选牌跟随 + v1.20.0 套牌牌表与单轮详情**：`ArenaRun` / `ArenaRunBuilder`（`deckKey` / `matchIDs`）、`ArenaDeckRecord` / `ArenaDeckStore`（`arena_decks.json` 保存 30 张牌表并从历史 `Decks.log` 补齐）；单轮详情 = 牌表 + 本轮对阵全职业 + 逐场对局记录 + 回放；`Arena.log` 实时选牌跟随、选牌页 OCR 跟随；尚未做 `ArenaDraftChoice`（三选一选项与统计）/ rewards | F2/F3；本地历史 | 旧数据迁移；无 run 时显示空态 |
| C19.2 选牌 overlay | 三选一选项 + 来源；展示本地记录/（若有）社区统计 | B17；无数据不显示百分比 | 选牌后正确记录 pick；未确认选项不猜 |
| C19.3 红raft/传奇随从/移除卡牌 | 复用 A7 联动；统计/提示 | A7、B17 | 与 Firestone 对应功能对齐；先做本地 |
| C19.4 个人竞技场统计 | 历史 run、胜率、职业/牌张统计 | D1 | 样本/时间窗显示 |

> **C19 现状备注（v2.0.2）**：炉石日志没有可见的竞技场 run ID 或 wins/losses 字段。当前按历史里的 `deckKey`（竞技场套牌 ID）+ 英雄分组，并在 3 负或 12 胜后切分下一轮；同一轮显示 5-3 记录与该轮 `wins/(wins+losses)` 胜率。界面明确标注「本地推断」，不冒充官方 run。**v1.10.0 起**可从 `Arena.log` 实时跟随已选牌并在选牌页 OCR 识别当前卡组；**v1.20.0 起**竞技场开局/选牌完成/结算自动保存 30 张牌表（并从历史会话 `Decks.log` 自动补齐旧轮次），「竞技场战绩」每轮带「套牌详情 ›」，详情窗口展示套牌牌表、本轮对阵全职业胜率、本轮详细对局记录（胜负、对手职业/ID、回合、先后手、时长、时间、可打开本地回放）。**仍未实现**：C19.2 三选一助手（显示三个选项及来源/统计）、奖励数据、C19.3 传奇/移除卡建议、C19.4 职业/牌张统计与时间窗、B17 社区 meta；同一 deckKey 下提前主动放弃（少于 3 负）时轮次边界可能不准确。

### C20 决斗 / 佣兵

- **Duels**：需要 `hero / hero power / signature treasure / loot / passive/active treasures / starting/final deck` 的日志模型；镜像 run、宝藏协同、对手/历史统计。先做本地 run 与当前局信息；社区 meta 依赖 B17；没有样本不做。
- **Mercenaries**：Firestone 有队伍、技能、装备、任务、宝藏等；当前 `Power.log` 覆盖不确定、Mac 无 Overwolf GEP。建议单独 spike，未验证则明确延后，不纳入 1.x 承诺。
- 验收：模式专用快照与 constructed 隔离；不能因为模式识别为 GT_DUELS 就套用 constructed parser 的结果。

### C21 逐回合回放

- **现状（v1.12.0 MVP；v1.20.0 独立窗口）**：`Replay.swift` 新增 `ReplayRecorder` / `ReplayFrame` / `ReplayDocument` / `ReplayStore`；每玩家回合同一阶段只保留最后快照，结束写入本机 `replays/<hash>.jsonl`。控制台「对局回放」卡片与竞技场单轮详情的「回放」按钮统一通过 `ReplayDetailWindowManager` 打开**独立回放窗口**（外框与卡组详情一致：隐藏标题栏、标准关闭/最小化/缩放按钮、可拖动/缩放、记住位置；时间轴、上一/下一节点、上一/下一回合、0.5/1/2× 自动播放）。回放只保存 GameSnapshot 中可见的双方生命/护甲/法力/手牌数/牌库数/疲劳/场面/已知手牌，不写未知对手手牌；清空历史同步删除。**未做**：逐事件回放（当前为逐回合精简快照）、回放列表筛选（模式/英雄/卡组/对手搜索）、压缩与体积预算、导出/分享、在线回放。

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

## 7. 历史路线图、依赖与工作量

> 当前排期见文首「当前开发计划」。

> 估算使用相对规模 S/M/L/XL，不是交付日期；每个阶段先做 spike，再定实现。

| 阶段 | 内容 | 规模 | 退出条件 |
| --- | --- | --- | --- |
| P0.1 | ✅ v1.3 已完成：A1.1/A3.1/A4.1/A6.1 收尾；文档/测试校准 | S/M | 自测全绿，45 组 / 3987 条断言 |
| P1 | F1/F2/F3 基础；F4 资源清单（先本地）；F5 rank/模式数据 spike；**A9、A10（本地）、A8 均已完成**；F4 统一 manifest 未做 | L | 45+ 组；时间/choice 有合成测试；真实日志验证 |
| P1.5 | **✅ 已交付**：A13 对手牌表导入（v1.13.0）、D2 段位分段 + 精确段位识别（v1.14.0–v1.19.0）、D3 卡组版本合并（v1.15.0）、D1 个人分析 MVP（v1.9.0）；**剩余**：D1 二期（筛选/趋势/建议）、A14 动态生成池扩展 | M/L | 本地功能可用；旧历史迁移通过；无假概率 |
| P2 | **未开始**：B 后端 mock → opt-in 上传；B14/B15/B19；rank 赛季/API 深化（F5）；B13/B16/B17/B18 按数据源推进 | L/XL | 契约测试、隐私评审、离线回退、样本阈值 |
| P3 | **C19 已部分交付**（轮次/牌表/单轮详情/选牌跟随）；剩余 C19.2–C19.4、C18 BG 本地 MVP、C20 Duels 本地/样本 | L/XL | 数据源 spike 通过；模式隔离；演示/日志测试 |
| P4 | **C21 回放 MVP 已交付**（v1.12.0 + v1.20.0 独立窗口），剩余二期（逐事件/筛选/导出）；C23 构建器、C25 通知/隐藏身份未做；直播模式仅保留悬浮窗；C22/C24 研究/按需 | M–XL | 独立验收；不阻塞主线 |

**不要在 P1/P2 之前开工**：C18 战斗模拟器、C22 原生成就/完整收藏、C20 Mercenaries、C24 Twitch Extension。它们的来源/维护成本远大于收益。

> D5/D6 打法学习的分阶段路线（P-A 动作流 → P-B L1 → P-C L2 → P-D L3 → P-E L4 → P-F/P-G/P-H/P-I）见附篇 §11 与 §14。L0 是全部后续阶段的前提；L3/L4 为可选项，须先通过评估门禁。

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
  script -q /dev/null .build/debug/StoneDeckSelfTest
  # 或 swift run --disable-sandbox StoneDeckSelfTest
  ```
- 真实日志：`STONEDECK_REAL_LOG=/path/to/Power.log` 运行 `CoreChecks.realLogSmoke`；真实日志含 BattleTag，不可提交到仓库。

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

- [ ] Core 字段有 `CoreChecks` 断言，`swift run --disable-sandbox StoneDeckSelfTest` 全绿；组数/断言计数更新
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
| F1 时间 | `StoneDeckCore/PowerLog.swift`、`LogMonitor.swift`、`GameSnapshot.swift`、`AppModel.swift`、`OverlayViews.swift` |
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

---

# 附篇：stonedeck「学习我的打法」开发文档（v0.4）

> 本篇已并入本文件（原《docs/打法学习开发文档.md》v0.3 全文，v0.4 经审阅修订）；独立编号，文内 § 引用均指本篇。

> 版本：v0.4 · 2026-12-17（v0.1 基础方案；v0.2 新增 **§7 自训候选打分 MLP**；v0.3 新增 §14 训练与部署演进；v0.4 审阅修订：标识符隐私、决策前采样、候选/多标签、分组评估、模型定位与服务器化门禁）
> 原写基线：stonedeck **v1.10.0**；并入时主文档基线：**v1.12.0**（2026-12-17，62 组 / 4209 条断言通过）
> 代码范围：`Sources/StoneDeckCore`（解析/统计/建模）+ `Sources/stonedeck`（App/UI）+ `Tests/StoneDeckSelfTest` + `docs/` + `scripts/`（本机训练脚本）
> 定位：回答「让软件学习我的打法，要不要调用模型、怎么做」，并给出可执行的分层实现方案。
> 关系：本文是 v0.2 文档 **D1（个人战绩分析）的延伸**，新增编号 **D5（打法学习）** 与 **D6（教练/复盘）**；L0 数据层依赖 v0.2 的 **F1（逐事件时间戳）** 与 **F3（ChoiceRecord）**。
> 状态约定：✅ 已实现 · ◐ 部分实现 · ❌ 未实现 · ⏳ 规划中（依赖前置 spike/决策）

---

> 并入说明（2026-12-17）：本附篇全文并入主文档，保留原《学习我的打法》专篇的独立编号（§0–§14）；本篇内的 `§N` 均指本附篇，不是上半篇的同名节。原文写于 v1.10.0 之后已落地 v1.11.0 A8 关键牌在线更新（手动）、v1.11.1 F1 事件级 `at`、v1.12.0 C21 逐回合回放 MVP。§3.2 的「无逐动作时间戳」因此部分收窄为「已有事件级 at；仍无动作目标、攻击/技能与决策时局面特征」，L0 仍需先补这些数据。
>
> **截至 v2.0.38 进度**：附篇各层**均未开工**——L0 动作流（P-A）、L1 画像二期、L2 习惯检索、L3 候选打分 MLP、L4 LLM 教练、S2 本机训练闭环、S3 服务器化、P-H/P-I 全部未开始；已存在可复用的只有 L1 的画像 MVP（D1，v1.9.0）、F1 事件级时间戳与 F3 选择记录。v1.18–v2.0 的功能（段位记录/屏幕识别、记录胜率卡片、竞技场单轮详情、对局回放独立窗口、卡牌详情统一）与本篇无关。

## 0. 结论先说

1. **绝大部分「学习打法」不需要调用大模型。** 个人画像、习惯统计、相似局面检索都是**确定性统计 + 检索**，在本机用纯 Swift 就能做完，也最安全。
2. **只有两类事情需要模型：**
   - 「预测你下一步会怎么打」这类**个性化预测** → 用**本机轻量模型**，不联网、不上传。**可以自己训**：PyTorch 训练 → coremltools 导出 → App 内 Core ML 离线推理，详见 **§7**。
   - 「把统计结果讲成人话 / 赛后复盘 / 周报」→ 用 **LLM**，且**只在赛后、默认关闭、只传脱敏摘要**。
3. **自己训神经网络是可行的，但只有「模仿你的选择」这一类目标适合，而且 MLP 不是默认起点。** 先用每卡保留率 / 逻辑回归 / GBDT 等简单基线；MLP 只是候选之一（2~3 层、约 2 万参数即可），过了评估门禁才能上线。「评估局面胜率」只能当辅助，「真正思考/最优解」需要模拟器 + 搜索，MLP 单独做不到（§7.1）。
4. **不建议做「局内实时最优出牌建议」（网易盒子的 AI 推荐打法路线）。** 它需要规则引擎/模拟器 + 搜索 + 大量对局数据 + 后端算力，本项目不具备；同时存在合规与公平性风险。Firestone 的公开定位也是「不直接干预游戏操作」。
5. **真正的瓶颈不是模型，是数据。** 当前解析器**没有记录动作目标、攻击、英雄技能与决策时局面**；v1.11.1 起有 Play/Summon/Removal/StartOfGame 的事件级 `at`，但仍未形成统一动作流。**先补 L0 动作流，再谈学习。** 唯一例外是**换牌场景**——`ChoiceRecord` 已经落盘候选与选择，第一版模型可以先行（§7.4）。
6. **网易炉石盒子的「AI 推荐」与 Firestone 的「个人统计」在公开信息里都**不是**「训练一个模仿玩家的大模型」，而是**记录 → 统计 → 分片基准 → 检索/规则**。本项目应走同一条路，模型只作为 L2 检索覆盖不足时的补充。
7. **「本机自训 → 持续优化 → 未来放服务器」这条路可行，且顺序正确**（详见 **§14**）。推荐形态是**服务器训练 + 客户端本地推理**：服务器只负责训练与下发模型，推理仍在本机离线完成，**不突破 §9 的产品边界**；**不做服务器在线推理**（延迟、隐私、合规、可用性全是负收益）。算力不是瓶颈——MLP 用单机 CPU 就能训；难点在**特征一致性**（优先把 Swift 特征代码做成可上服务器的 CLI）、**隐私契约**（opt-in + 字段白名单 + 可撤回）与**发布门禁**（影子模式 + 灰度 + 回滚）。**

### 0.1 v0.4 审阅结论（先读）

**总体判断：分层方向合理——先补可重放的动作流（L0），再做确定性画像与习惯检索（L1/L2），最后才评估可选模型（L3/L4）；默认本地、模型不用于在线推理。** 但 v0.3 有几处会直接影响隐私、训练有效性和可执行性的设计问题，v0.4 已修正：

1. **标识符隐私**：现有 `MatchRecord.gameID = CREATE_GAME token + legacyDedupeKey`，其中 `legacyDedupeKey` 含 `opponentName` / `opponentAccountID`（见 `MatchHistory.swift`）。不能把原始 `gameID` 写进导出、训练分组，也不能用 `sha256(gameID + seq)` 生成 `sampleId`（可被字典攻击，且同一对局可跨用户关联）。改用随机/加盐的 `exportGameID`、随机 `sampleId` 与随机安装 ID；上传时间默认只到日级 `dateBucket`。
2. **决策因果与动作语义**：`...Before` 必须在应用该动作**之前**采样，不能从动作后的 `GameSnapshot` 回填；必须区分玩家发起的决策与由它触发的结算事件（否则行动数、空过率等会被触发效果污染），并用 `decisionID` 关联 `ActionEvent` 与 `DecisionSample`。新增 `origin` / `parentSeq` / `stateBefore` 约定。
3. **L3 候选集与输出头**：固定 `K=12` 且「候选 > K 就丢」不适用于出牌/攻击；候选集需要按 context 定义并保留 mask。换牌是多标签（留/换若干张），必须用 per-card sigmoid head，不能用单标签 masked softmax；发现/抉择才用单标签候选 softmax。合法候选动作集无法可靠还原时，**停 L2，不做出牌模型**。
4. **评估**：v0.3 训练骨架写「按 gameID 分组」但代码实际按行随机切分，会把同局泄漏到验证集；v0.4 改为按 `exportGameID` 分组 + 前向时间 holdout。用小样本必须报告按局 bootstrap 置信区间，不能只报单点；原门槛「+8 个百分点且相对 +20%」在 44%→52% 时互相矛盾（52/44≈+18%），改为以绝对百分点为主门槛。
5. **模型定位**：MLP 只是候选之一，不是默认起点。先做「每卡保留率 / 逻辑回归 / GBDT」等简单基线，MLP 显著且稳定超过最强基线才上线；不达标就停在 L2。概率只是你过去选择的平滑估计，不能写成「推荐/最优/应该」。
6. **工程与安全**：模型目录应为实际使用的 `~/Library/Application Support/stonedeck/models/`（不是 `stonedeck`）；`sha256` 只保完整性，不保来源，模型 manifest 需要签名校验；k-匿名是服务端发布统计的门槛，不是逐条上传样本的匿名保证；**S3 服务器化当前未启动**，前置是 L0 验证、S2 本机闭环与真实用户需求。

**v0.4 后真正下一步**：先做 P-A（L0 spike + `ActionEvent` + 决策前快照）；L3 最早只考虑换牌，且先过基线/样本/评估门禁。**不要先写 MLP，更不要先搭服务器。**

---

---

## 1. 网易炉石盒子与 Firestone 的做法（公开信息）

> 说明：盒子为闭源商业产品，以下为其**公开功能与更新公告**可见的行为，**内部算法不可考**，不能当作实现依据；Firestone 客户端开源（`Zero-to-Heroes/firestone`），但后端聚合与数据管线未开源。

### 1.1 网易炉石盒子（PC 4.x，2026）

| 能力 | 公开描述 | 对「学习打法」的启示 |
| --- | --- | --- |
| 记牌器 | 剩余卡牌、手牌/疲劳推算、抽牌概率、奥秘记录、**按回合回溯双方出牌序列** | 「出牌序列回溯」= 动作流的雏形，本项目需要更结构化 |
| 胜率与战绩复盘 | 自动记录胜负、卡组、对阵职业，生成胜率趋势图 | 与本项目 D1 同类，属**纯统计** |
| 环境大数据 | 按**流派 / 时段 / 段位**查胜率、对局数、上分速度；职业对抗、优劣对抗、**换卡建议**、类似卡组 | 「个人样本 vs 社区基准」分开展示；建议来自**分片统计**，不是模型 |
| 竞技场助手 | 英雄选择推荐、卡牌 **AI 评分**、选牌与弃牌 AI 推荐；早期说明写「**根据玩家历史选择情况推荐最佳卡牌**」 | 「根据历史选择习惯推荐」= 本项目 L2 习惯检索可直接对标 |
| 起手留牌 | 起手留牌大数据 / AI 起手推荐（公告曾预告传统模式上线） | 与 Firestone mulligan guide 同类：分片统计 + 基准差值 |
| 酒馆战棋 | 随从池追踪、阵容胜率、升本节奏建议、**AI 打法推荐 + 站位参考**、胜率预测 | 实时策略建议需要**模拟/搜索 + 规则引擎**，成本极高 |
| 战斗回放 | 图文记录对局过程，可回看复盘 | 复盘是「学习」的前提；本项目对应 C21 |
| 对手战绩 | 对手赛季战绩、你与他的对局胜率、场次、最近 3 场 | 依赖**账号级历史**，本项目只能做本机 |
| 关联卡牌 | 固定展示与当前卡牌关联的卡牌 | 本项目 A7/A11 已有 |

**判断**：盒子的「AI」在公开信息里表现为**评分 / 推荐 / 站位参考**，本质是**规则 + 统计 + 搜索/评估**；没有证据表明它在局内用大模型做决策。它能做实时建议，是因为有**国服大数据 + 后端 + 专门团队维护规则**。

### 1.2 Firestone

| 能力 | 公开描述 | 启示 |
| --- | --- | --- |
| 个人统计 | 按卡组、对阵职业、先/后手、时间段（last patch / current season）、模式、段位筛选 | D1 二期的目标形态；全部**本地** |
| 回放 | 全模式对局回放 | C21；也是动作流的消费者 |
| Mulligan guide / Discover overlay | 社区数据，免费用户每日有限次数 | 依赖 **B 组后端**；口径见 v0.2 §4.3 |
| 卡牌级 / archetype 分析 | 社区聚合 | 同上 |
| 战棋战斗模拟 | 本地模拟 + 可选远程模拟 | 模拟器是独立大工程（C18.4） |
| 定位 | 「提供信息提示，但不直接干预游戏操作」 | 本项目应保持同样边界 |

**判断**：Firestone 的「学习」是**把你的对局变成可筛选的统计 + 回放**，再叠加**社区基准**；它**不做**局内出牌建议。

### 1.3 三方对照结论

| 维度 | 盒子 | Firestone | 本项目建议 |
| --- | --- | --- | --- |
| 个人战绩/画像 | 有 | 有（更细的筛选） | ✅ 已有 D1 MVP，继续做深 |
| 动作级记录 | 出牌序列回溯 | 回放 | ❌ 需新建 **L0 动作流** |
| 习惯/个性化推荐 | 竞技场按历史选择推荐 | 无 | ⏳ **L2 习惯检索**（差异化） |
| 社区基准 | 环境大数据、换卡建议 | mulligan/discover/卡牌级 | ⏳ 依赖 B 组后端 |
| 局内实时出牌建议 | 有（AI 推荐打法） | 无 | ❌ **不做** |
| 自然语言复盘 | 未见公开 | 未见公开 | ⏳ **L4 LLM 教练**（可选） |

---

## 2. 「学习我的打法」的能力分层

| 层 | 名称 | 做什么 | 需要模型吗 | 联网 | 优先级 |
| --- | --- | --- | --- | --- | --- |
| L0 | 动作流记录 | 把每一步动作、目标、时间、决策时局面写成结构化事件 | 否 | 否 | **P0，必做** |
| L1 | 打法画像 | 节奏、交换/打脸、留牌、抉择、风险偏好等统计与趋势 | 否 | 否 | P1 |
| L2 | 习惯检索 | 相似局面下「你过去怎么打、胜率如何」 | 否（检索 + 统计） | 否 | P2 |
| L3 | 个性化预测 | 用本机小模型预测你的下一步选择（行为克隆）；**自训候选打分 MLP**，见 §7 | **是（本机 Core ML，PyTorch 训练）** | 否 | P3，可选 |
| L4 | 教练/复盘 | 把统计与分歧点写成自然语言建议、周报 | **是（LLM）** | 云端需 opt-in / 本地可离线 | P4，可选 |
| — | 实时最优出牌建议 | 局内告诉你「该怎么打」 | 需要模拟器 + 搜索 + 算力 | 通常需要 | **不做** |

**原则**：上层全部依赖 L0 的数据质量；没有 L0，L1 只能是历史胜负层面的粗统计，L2/L3 无从谈起。

---

## 3. 现状盘点（并入时 v1.12.0；原按 v1.10.0 编写）

### 3.1 已有

| 能力 | 位置 | 说明 |
| --- | --- | --- |
| 出牌事件 | `PowerLog.swift` `PlayEvent` | 手牌 → 战场/奥秘；含 `entityID / playerEntityID / turn / cost / cardID / at`（v1.11.1 起有绝对时间） |
| 入场事件 | `SummonEvent` | 所有进入 PLAY 的随从/地标，区分 `fromHand` |
| 抉择记录 | `ChoiceRecord` / `ChoiceArchive` | 换牌/发现/choose one/general；含 `options / chosen / turn / startedAt / resolvedAt`；落盘 `choices/<gameID>.json`（仅本地玩家） |
| 对局上下文 | `MatchRecord` | 真实开局/结束时间、先后手、build、模式、deckKey、对手职业 |
| 回合开始时间 | `GameLogState.turnStartedAtSeconds` | A9 计时器使用 |
| 打法画像 MVP | `PlaystyleProfile.swift` + `PlaystyleProfileCard` | 总胜率、职业分布、先后手胜率、平均回合/时长、换牌保留率、最常保留牌 |
| 关键牌回顾 | `KeyCardReview.swift` | A8 |
| 竞技场选牌（v1.10.0 新增） | `ArenaLog.swift` / `ArenaRun.swift` | 只记录**已选中的牌**（`Client chooses:`）与牌组列表，**没有记录当次三选一的候选集** → 目前不能直接当候选打分模型的样本，需先补候选解析 |

### 3.2 缺口（按对「学习打法」的影响排序）

| # | 缺口 | 影响 |
| --- | --- | --- |
| 1 | **无动作目标**：解析器不处理区块行（`BLOCK_START BlockType=PLAY/ATTACK … Target=[…]` / `BLOCK_END`）。项目里只有 `SnapshotRenderer` 的演示脚本会生成 `BLOCK_START` / `BLOCK_END` 样例，且**不含 `Target=`** | 无法知道「打给了谁 / 谁打了谁」，交换 vs 打脸、解场习惯全部无法统计 |
| 2 | **无攻击事件 / 英雄技能使用 / 武器攻击** | 节奏与资源使用画像缺失 |
| 3 | **无统一动作流时间戳**：v1.11.1 已有 Play/Summon/Removal/StartOfGame 事件级 `at`，但攻击/技能/回合结束/触发效果尚无统一 `ActionEvent`；日志时间含动画/排队延迟 | 无法可靠算出牌决策的完整时序、思考时长或「犹豫点」；只能用日志时间间隔做粗指标（见 §5） |
| 4 | **无「决策时局面特征」** | 无法做相似局面检索，也无法构造训练样本 |
| 5 | 无回合结束事件（可由 STEP/回合开始推断，需 spike） | 空过率、法力浪费率无法直接算 |
| 6 | 隐藏信息规则未成文 | 对手未知手牌若被记录进特征，会造成「用对手看不到的信息训练」，必须明确只记**本地可见信息** |

> **并入后补注**：v1.11.0 已做 A8 关键牌在线更新（手动），v1.11.1 已做 F1 事件级 `at`，v1.12.0 已做 C21 逐回合回放 MVP。回放是逐回合**精简快照**，可用于复盘，但**不能替代 L0 动作流**（没有动作目标/攻击/技能等决策语义）。

---

## 4. L0：动作流（必做前置）

### 4.1 目标

把一局对局变成**可重放、可统计、可检索**的事件序列，落盘到本地，供 L1–L4 消费。与 `choices/` 平行，**默认只本地、不上传**。

### 4.2 必须先做的 spike（不要跳过）

用真实 `Power.log` 验证以下内容，并保留一份脱敏样本做回归：

1. 现代 `GameState.DebugPrintPower()` 的区块行格式：`BLOCK_START` / `BLOCK_END`（项目 `SnapshotRenderer` 的演示脚本已用这套写法，但**没有 `Target=` 样例**）、`BlockType`（PLAY / ATTACK / POWER / TRIGGER / DEATHS / FATIGUE …）、`Entity=[...]`、`Target=[...]`、`EffectCardId`、`EffectIndex`。**`Target` 的真实写法必须用真实日志确认。**
2. 旧 `PowerTaskList` 重放路径下同类信息是否存在、格式差异。
3. 英雄技能使用、武器攻击、回合结束（`STEP` / `NEXT_STEP` 变化）在日志中的可靠信号。
4. 目标实体在**目标死亡/变形**时的 ID 稳定性；`Target` 缺省（无目标法术）如何表示。
5. 隐藏信息边界：对手未知手牌、未知牌库牌是否会出现可读 `cardId`（若出现，**不得**写入本地玩家视角的特征）。

**退出条件**：能写出一份「动作行 → 结构化事件」的映射表，并明确哪些动作**无法**可靠识别（这些一律不猜）。

### 4.3 数据模型（Core，纯值类型）

```swift
public enum ActionOrigin: String, Codable, Sendable {
    case localDecision     // 本地玩家主动做出的选择
    case opponentDecision  // 对手主动动作（用于统计对照，不作为本地样本）
    case triggeredEffect   // 由其他动作触发的连锁/被动效果，不是一次玩家决策
    case unknown
}

public enum ActionKind: String, Codable, Sendable {
    case playCard        // 从手牌打出（含奥秘）
    case attack          // 随从/武器/英雄攻击
    case heroPower       // 英雄技能
    case choice          // 换牌 / 发现 / choose one（与 ChoiceRecord 互链）
    case turnEnd         // 结束回合
    case other
}

public struct ActionEvent: Codable, Sendable {
    public var schemaVersion: Int
    public var gameID: String
    public var seq: Int                 // 局内递增序号
    public var turn: Int
    public var at: Date?                // 绝对时间（F1）；缺失为 nil
    public var kind: ActionKind
    public var origin: ActionOrigin    // 决策 / 触发效果必须分开，否则会污染行动计数
    public var parentSeq: Int?         // triggeredEffect 指向导致它的 ActionEvent.seq
    public var decisionID: String?     // 仅本地玩家决策：随机 UUID，关联 DecisionSample
    public var actorIsLocal: Bool
    public var sourceEntityID: Int?
    public var sourceCardID: String?
    public var targetEntityIDs: [Int]
    public var targetKinds: [String]    // hero / minion / weapon / location / none / unknown
    public var cost: Int?
    // 决策时局面（仅本地可见信息；无法确定就留 nil）
    public var manaBefore: Int?
    public var handCountBefore: Int?
    public var boardCountBefore: Int?
    public var localHeroHealthBefore: Int?
    public var opponentHeroHealthBefore: Int?
    public var deckCountBefore: Int?
    public var note: String?            // 解析不确定时的说明
}

// 必须遵守：所有 ...Before 字段在应用该动作「之前」从当时的 GameSnapshot 采样；
// 不得在动作发生后回填。`at` 是日志行绝对时间，含动画/排队延迟，不是精确思考时长。
```

```swift
/// 供 L2/L3 使用的决策样本：一次「可选动作」+ 实际选择 + 后续结果。
public struct DecisionSample: Codable, Sendable {
    public var exportGameID: String     // 随机/加盐导出组 ID；不得使用 history 的 gameID
    public var decisionID: String       // 随机 UUID，与 ActionEvent.decisionID / ChoiceRecord 关联
    public var seq: Int
    public var context: String          // mulligan / discover / chooseOne / turnPlay
    public var features: [String: Double]   // 归一化后的数值特征，键名固定
    public var candidateCardIDs: [String]
    public var chosenCardIDs: [String]
    public var result: String?          // win / loss / unknown（本局最终）
    public var deckKey: String?
    public var mode: String?
    public var opponentClass: String?
    public var localIsFirst: Bool?
    public var build: String?
}
```

**约定**：
- 新字段三段式：`GameLogState`（原始事件）→ `GameSnapshot`（展示）→ 落盘/统计。
- 事件**追加**写入，不改写历史；解析不确定时 `note` 写明原因，统计时按「未知」处理，**不猜**。
- **隐藏信息**：特征只允许包含本地玩家**在游戏里看得到**的信息；对手未知手牌一律不写 cardID。
- **决策前采样（v0.4 必须落实）**：所有 `...Before` / 候选分数用的局面特征，都在应用该动作之前取；动作后再取的状态只能用于结果分析。否则模型会看到未来信息。
- **决策 ≠ 结算效果（v0.4 必须落实）**：`origin == .localDecision` 的事件才进入 `DecisionSample`/行动率；`triggeredEffect` 通过 `parentSeq` 追到根动作，不重复计为一次选择。

### 4.4 落盘与体积

- 路径：`actions/<hash(gameID)>.jsonl`（沿用 ReplayStore 的 SHA-256 文件名做法；JSONL，便于追加与部分恢复），与 `choices/`、`history.json` 同级。**不要把原始 `gameID` 当路径——它可能含对手名/账号 ID。**
- 信封首行写 `schemaVersion / gameID / build / mode / deckKey / localIsFirst / opponentClass`。
- 体积预算：先量真实数据；目标单局 < 100KB（未压缩），必要时 gzip。
- 保留策略：与历史条数联动（当前历史上限 80 局）；用户可清空；清空历史时同步删除动作流。
- 迁移：旧版本没有 `actions/` 时画像降级为「仅历史 + choices」，UI 显示「部分指标不可用」，不显示 0。

### 4.5 验收

- 同一局重放两次，事件序列完全一致（幂等、去重）。
- 真实对局中抽 3 局人工核对：出牌、目标、攻击、英雄技能、回合结束与游戏内一致。
- 无法识别的动作在统计里显示 `—`，不产生数字。
- 性能：>100MB 日志下解析吞吐与内存峰值不退化。
- 决策前快照：验证 `...Before` 取的是动作之前的状态；把同一动作的 `origin`、`parentSeq` 和 `decisionID` 人工核对一次。

### 4.6 标识符与导出匿名化（v0.4 新增）

- **当前风险**：`MatchRecord.gameID` 由 `CREATE_GAME` token + `legacyDedupeKey` 组成；后者包含 `opponentName`、`opponentAccountID`，还可能包含 `deckKey`。它是本地去重键，**不是匿名 ID**。
- `actions/`、`choices/`、`replays/` 的本地文件名继续使用哈希（`ReplayStore` 的做法），不要把原始 `gameID` 用作文件名或上传字段。
- 导出时由 App 生成 **`exportGameID`**：每次导出用随机 UUID（或每次导出生成随机 salt 再 HMAC），同一局在同一导出内共享；禁止取原始 `gameID`、`sha256(gameID)` 或 `sha256(gameID+seq)`。
- 上传时 **`sampleId` = 随机 UUID**（可按需去重，但不能由 PII 哈希得到）；`deviceID` 是安装时随机生成的 UUID，**不得**来自硬件序列号、MAC、账号或 BattleTag。更换/重置安装时可轮换。
- 上传的 `dateBucket` 默认只到**日级**；精确 `date`、原始 `gameID`、对手名、账号 ID、原始日志与截图禁止上传（§14.6）。
- 本地导出若含 `date` 用于按时间切分，上传前必须改写为 `dateBucket`；不得以「哈希过」为由上传 PII。
- 验收：导出的 JSONL 与上传 payload 中，用自动断言扫不到账号标识、对手名、raw `gameID`；`sampleId` 对同一决策重试保持幂等，但对不同决策不可关联到账号。

---

## 5. L1：打法画像二期（无模型）

在现有 `PlaystyleProfile` 上扩展，**全部是确定性统计**。所有指标必须显示样本量，低于阈值显示 `—`。

| 分组 | 指标 | 口径（先冻结再实现） | 样本阈值 |
| --- | --- | --- | --- |
| 节奏 | 平均行动间隔、中位间隔、最长间隔 | 日志时间戳差值；含动画/排队延迟，**不能称为「思考时间」**；仅本机真实对局 | ≥10 局 |
| 节奏 | 空过率 / 未用尽法力率 | 仅当 `turnEnd` 可靠时，回合结束时未用完的法力占比；不可靠时显示 `—` | ≥10 局 |
| 资源 | 平均手牌数、手牌上限时的处理 | 回合结束时的手牌数 | ≥10 局 |
| 交换 | 打脸 / 解场 / 武器攻击占比 | `ActionEvent.kind == .attack` 的目标类型分布 | ≥30 次攻击 |
| 交换 | 优势交换率 | 攻击后是否击杀、自身是否存活（需攻击前后状态） | ≥30 次攻击 |
| 资源 | 英雄技能使用率、硬币使用时机 | 每回合是否使用；硬币在第几费用掉 | ≥10 局 |
| 留牌 | 按对手职业 / 先后手的保留率 | `kept ÷ 发到起手`（分母只算起手） | 每分片 ≥10 局 |
| 留牌 | 留牌后胜率（个人） | 「调度后仍在手」的局 → 胜负 | 每分片 ≥15 局 |
| 抉择 | 发现/choose one 的选择分布 | `ChoiceRecord` 按来源卡分组 | 每来源 ≥5 次 |
| 风险 | 平均卖血量、低血不下怪比例 | 回合结束时的英雄血量变化 | ≥10 局 |
| 关键牌 | 打出回合分布 | A8 关键牌 + `playEvents` | 每牌 ≥5 次 |

**UI**：Dashboard「打法画像」卡片扩展为「统计」页（分组的指标 + 趋势 + 样本量 + 时间窗筛选）。**不要**在悬浮面板堆指标；局内只保留已有计数器。所有指标必须显示分母（局/回合/动作数）；阈值是最低显示门槛，不是「有代表性」的证明。

**v0.4 口径提醒**：日志时间只记录解析到的行时间，包含动画与排队延迟，不能当作真实思考时长；「空过率」和「未用尽法力率」必须在 `turnEnd` 信号经过真实日志验证后才计算；把“没有记录”与“0”分开显示。

**风险**：补丁/卡组变化会让历史统计失真 → 所有指标支持时间窗与 `deckKey` 筛选，跨 `build` 的样本默认降权或分开展示。

---

## 6. L2：习惯检索（无模型，差异化能力）

### 6.1 做什么

在**相似局面**下告诉你：「你过去 N 次里有 X 次这么选；这些对局的最终胜率是 Y%」。这是**描述你的习惯与历史结果**，不是给最优解，也不是在说「这么选会提高胜率」。

| 场景 | 检索键 | 数据源 | 展示位置 |
| --- | --- | --- | --- |
| 换牌阶段 | 卡牌 ID + 对手职业 + 先后手 + 模式 | `choices/`（已有） | 我方面板换牌阶段行内提示 |
| 发现 / choose one | 来源卡 + 候选卡 + 对手职业 + 回合 | `choices/`（已有） | 结算/发现展示区，赛后为主 |
| 相似回合决策 | 回合、费用、手牌数、场面数、双方血量、牌库数、对手职业、模式、先后手 | `actions/`（L0） | 赛后复盘「关键分歧点」 |

### 6.2 做法

1. 特征归一化（费用/手牌/场面/血量按固定量纲缩放），按 `模式 + 我方职业 + 对手职业 + 先后手` 分片。
2. 相似度：加权欧氏距离或余弦相似度；权重表写进代码常量并写测试，不在 UI 里调。
3. 取 Top-K（K=10~20），统计各候选动作的**选择次数**与**这些对局的最终胜率**；只作为并列描述，不按胜率给动作排名，不把低样本的胜率差写成因果。
   - 检索只使用**动作前**的状态（§4.3）；不能用动作后的局面或结果反推相似度。
4. 阈值：命中样本 < 5 不显示；显示「N 次 / 时间窗 / build 范围」。
5. 漂移处理：跨 `build` 或跨卡组版本的样本降权；超过 N 个补丁直接丢弃。
6. 文案必须写「**相关非因果**」「样本量」，不得写成「你应该 X」。

### 6.3 验收

- 人工构造 3 组相似局面，检索结果与历史一致。
- 样本不足时不出数字；不同 `deckKey` 不串样本；检索只用决策前状态，不能检索到同一局的未来状态。
- 检索耗时 < 50ms（本地、纯内存索引）。

---

## 7. L3：本机轻量模型 —— 自己训一个「候选打分 MLP」（可选）

> 本章回答一个具体问题：**能不能自己用深度学习（MLP 这类神经网络）训一个模型，用在「学习我的打法」上？**
> 结论（v0.4 修订）：能做，但 **MLP 不是默认起点**。对规模有限的 tabular 样本，先用每卡保留率 / 逻辑回归 / GBDT 等简单基线；只有 MLP 显著且稳定优于最强基线才上线。「模仿你的选择」适合作为研究目标，另外两类不适合（见 §7.1）。

### 7.1 先分清三种目标（只有一种适合自己训 MLP）

| 目标 | 做法 | MLP 够不够 | 结论 |
| --- | --- | --- | --- |
| **A. 模仿你的选择**（行为克隆） | 输入「局面 + 候选动作」→ 预测你会选哪个 | MLP 是候选之一；小样本下简单基线可能更稳 | ✅ 可评估，但必须证明显著优于简单基线；不是必然上线 |
| B. 评估局面好坏 / 预测胜率 | 局面 → 胜率标量 | 能做但很粗：胜负受大量非本步因素影响，标签噪声大 | ⚠️ 只能当辅助参考，容易误导；**不要用它替代统计胜率** |
| C. 真正「思考」（搜索、规划、最优解） | 需要规则引擎/模拟器 + 搜索 + 海量自博弈 | **MLP 单独做不到** | ❌ 不做（与 §9 一致） |

**基线与模型顺序（v0.4）**：先用「总是保留 / 每卡历史保留率（按卡组+对手职业）」「正则化逻辑回归」「梯度提升树（GBDT）」作为 baseline，再考虑 MLP。对这些低维 tabular 特征，简单模型常常与 MLP 相当，且更易校准和解释；MLP 只有在通过 §7.11 显著性门槛后才值得维护。

AlphaGo / AlphaStar 那类路线的前提是**有完整可用的模拟器 + 无限自博弈数据**。炉石的开源模拟器（fireplace / HearthSim 一类）存在，但卡牌规则与效果的持续维护成本极高，还需核实其当前维护状态——那已经不是「训个模型」，而是「做一个游戏引擎」（对应 v0.2 的 C18）。

### 7.2 为什么「候选打分 + softmax」是正确的结构

- 决策的本质是**在当时的合法候选里挑一个**，天然是「候选打分 + 候选集内 softmax」：只对真正可选的动作打分，**永远不会产生非法动作**。
- 与数据量匹配（修正）：模型容量受样本量约束。只有几百到几千局时，先跑正则逻辑回归 / GBDT；达到 §7.8 门槛后才试 2~3 层 MLP，并始终与这些基线比较。更大的网络只会过拟合。
- 输出可解释：概率可以读成「**你过去在类似局面下这么打的频率的平滑估计**」，而不是玄学评分。
- 与 L2 检索互补：检索要求「有相似局面」，模型可能泛化到没见过的组合；反过来检索可解释、模型不可解释，所以两者要并列存在、互相兜底。模型只有在 L2 覆盖不了的子集上更好，才有存在理由。
- **候选必须是当时的合法候选**：模型只会在候选集内打分；候选集不完整或不可信时，不预测。

### 7.3 前置条件（什么时候才值得做）

1. **L2 覆盖率已量化**：先统计「相似局面命中率 / 覆盖率」，确认检索不够用再上模型。不要为了用模型而用模型。
2. **候选集可还原**：训练样本必须有「当时的候选集合 + 你的实际选择」，且候选集与游戏内真实可选一致。**还原不确定的样本一律丢弃，不要硬标。**
3. **样本量达标**（见 §7.8 门槛）：不够就停在 L2。
4. **特征代码单一来源**：特征必须由 Swift 侧同一份代码导出（训练）与计算（推理），**不允许 Python 侧复刻一份**——否则训练/推理特征漂移，模型静默失效。

### 7.4 分场景落地顺序（关键：换牌模型可以先行）

| 场景 | 候选集来源 | 决策时局面 | 现在能不能做 |
| --- | --- | --- | --- |
| **换牌 mulligan** | `ChoiceRecord(kind: .mulligan).options` + `chosenEntityIDs`（已落盘 `choices/<gameID>.json`） | 极少（对手职业、先后手、卡组、模式） | ✅ **最先可验证**：先确认候选/选中能配对；还需归档或回填 `opponentClass / localIsFirst / deckKey / build`，取不到就记 unknown，不猜 |
| **发现 discover / choose one** | `ChoiceRecord.options` | 需要**决策时局面快照**（当前未归档） | ◐ 需先加「抉择时局面」归档（属 L0 的 `DecisionSample`） |
| **出牌 / 攻击 / 技能（turnPlay）** | 需 L0 `ActionEvent` + 合法动作集还原 | 需要完整局面 | ❌ 最后做；没有可验证的合法候选集还原就**永久停 L2**，不硬上模型 |
| 竞技场选牌（三选一） | `ArenaLog` 目前只记**已选牌**，未记候选三张 | 需当前牌组 + 职业 | ❌ 需先补「候选集」解析（与盒子竞技场 AI 选牌同类场景） |

**建议**：第一版模型只做 **换牌**（样本最干净、标签最明确、候选集最可靠），验证整条「导出 → 训练 → 评估 → Core ML → 上线」链路；跑通后再扩到发现，最后才是出牌。**先确认「换牌时对手职业/先后手」是否在同一存档里，否则只能退回更粗的分片；不要用未来的信息补特征。**

### 7.5 网络结构（逐层规格）

**结构**：共享权重的候选打分器（pointwise scorer）+ 候选集内 masked softmax（listwise 目标）。

```
输入：ctx（局面，F_ctx 维） ┐
      cand_i（候选 i，F_cand 维） ├─► 拼接 x_i（维度 D）─► MLP f(x_i) ─► score_i
      inter_i（交互，F_inter 维）┘
输出：scores[1..K] ─► mask 掉非法/填充位 ─► softmax ─► P(你选第 i 个)
```

| 层 | 规格 | 说明 |
| --- | --- | --- |
| 输入 | D ≈ 96（`F_ctx ≈ 40` + `F_cand ≈ 32` + `F_inter ≈ 10` + 可选 embedding） | 每个候选一条 D 维向量，共 K 个槽位。**K 按 context 定义并写进 manifest**（换牌/发现可用 K=8~12 的 mask 槽位；turnPlay 尚未确定）。候选数 > K 不得默认丢弃：按 context 分桶、用可变长度 mask，或明确不支持；不静默丢样本 |
| 隐层 1 | `Linear(D → 128)` + ReLU + Dropout 0.2 | 可选 LayerNorm 提升稳定性 |
| 隐层 2 | `Linear(128 → 64)` + ReLU + Dropout 0.1 | |
| 输出 | `Linear(64 → 1)` | 每个候选一个标量分 |
| 归一化 | masked softmax over K | 训练用 `CrossEntropyLoss(logits, label)`，**天然只在合法候选内归一化** |

- 参数量约 **2 万**（`96×128+128 + 128×64+64 + 64+1 ≈ 20.7k`），Core ML 模型体积 < 1 MB，推理 < 5 ms。
- **任务头（v0.4 必须分开）**：换牌是**多标签**（留/换若干张），必须用 per-card 二分类 head + `BCEWithLogitsLoss`；发现 / choose one 才用 **候选 softmax head** + `CrossEntropyLoss`。两个 head 共享主干，但**不能把换牌塞进单标签 softmax**。
- **可选增强（不急）**：① `ctx` 先过一个小 MLP 得到 32 维 embedding，再与候选特征拼接（等价于让网络先「读局面」）；② cardID embedding（8~16 维）——**必须处理未见卡**（映射到 `<UNK>`，并保证属性特征仍在，否则新卡直接失效）。
- **不要**一开始就上 Transformer / 序列模型：样本量不支撑，收益不确定，Core ML 转换与调试成本更高。

### 7.6 特征工程

**原则**：用**卡牌属性**而不是纯 cardID one-hot，新卡和冷门卡才能泛化。

**① 局面特征 `ctx`（约 40 维）**

| 组 | 特征 |
| --- | --- |
| 回合/资源 | `turn/30`、`mana/10`、`manaLeft/10`、`handCount/10`、`deckCount/30`、`hasCoin` |
| 英雄 | `localHeroHP/30`、`localArmor/10`、`oppHeroHP/30`、`oppArmor/10`、`fatigueSelf`、`fatigueOpp` |
| 场面 | `boardCountSelf/7`、`boardCountOpp/7`、`boardAtkSumSelf/30`、`boardAtkSumOpp/30`、`boardHpSumSelf/30`、`boardHpSumOpp/30`、`oppTauntCount`、`selfWeaponDurability` |
| 对手 | `oppHandCount/10`、`oppSecretsCount`、`oppHeroPowerUsed` |
| 上下文 one-hot | `context`（mulligan / discover / chooseOne / turnPlay）、`mode`（标准/狂野/竞技场/乱斗）、`opponentClass`（11 类）、`localIsFirst` |
| 派生 | `manaLeftAfterPlay`（每个候选不同，放 `inter`）、`isLateGame`（turn>10）、`isTopdeck`（handCount==0） |

**② 候选特征 `cand_i`（约 32 维）**

- 数值：`cost/10`、`attack/10`、`health/10`、`durability/10`、`textLength/100`
- 类型 one-hot：随从 / 法术 / 武器 / 地标 / 英雄技能
- 稀有度 one-hot：普通 / 稀有 / 史诗 / 传说
- 种族 one-hot（常用 ~10 类，其余归 `other`）、法术派系 one-hot（~6 类）
- 关键词多热（~20 个）：嘲讽、突袭、冲锋、圣盾、吸血、剧毒、风怒、战吼、亡语、沉默、冰冻、奥秘、发现、抽牌、护甲、治疗、AOE、增益、召唤、抉择
- 标记：`isClassCard`、`isCoin`、`isForged`、`isElite`、`isToken`（衍生牌）

**③ 交互特征 `inter_i`（约 10 维）**

- `manaLeft - cost`（能否打出 / 剩余多少）、`cost <= mana`（全额打出）、`cost == mana`（正好用完）
- `cost == oppMinionCost`（能否免费交换）、`candidateAtk >= oppMinionHP`（能否单吃）
- `dupInHand`（手牌已有同名牌）、`copiesLeftInDeck`（**仅本地可见**的剩余张数）
- `hasRelationWithPlayed`（与本局已打出牌有衍生/协同关系，来自 `CardRelations`）
- `deckInclusionRate`（该牌在本卡组的携带率）

**④ 标签泄漏红线（最容易踩的坑）**

任何**由历史选择聚合出来的特征**（例如「这张牌的历史保留率」「L1 画像里的 keepRate」）必须在**训练集内部**用按局 K-fold / 留一法计算，**绝不能用全量统计**——否则模型会退化成查表，验证指标虚高，上线后崩掉。

**结果与未来事件绝不能进特征（v0.4 红线）**：`result`（最终胜负）、`gameEndedAt`、`lastEventAt`、动作后的状态、未来抽牌结果、对手未知信息等都只能用于评估/报告，不能作为 `ctx`/`cand`/`inter` 特征。特征构造必须是「动作前可见信息」的纯函数；每个特征要标注采集时点。

**⑤ 禁止特征（必须有单测断言）**

对手未知手牌 / 未知牌库的 cardID、对手未揭示的奥秘、日志中的对手真实牌序、任何账号标识（BattleTag / GameAccountId / 对手名）。特征白名单以代码常量落盘，新增特征必须过审。

### 7.7 样本构造

- 统一走 `DecisionSample`（§4.3）：`context` + `features` + `candidateCardIDs` + `chosenCardIDs` + 对局上下文。
- **换牌**是多选（留/换若干张）→ **必须**拆成 **per-card 二分类**：`label = 该候选是否被留下`；训练时对每个候选独立 sigmoid + `BCEWithLogitsLoss`，**不要使用下面的单标签 softmax 骨架**。
- **发现 / choose one** → **候选 softmax**，`label = 被选中的下标`。
- **出牌（后期）**：只在**还原出的合法候选集**内 softmax；「空过 / 结束回合」只有在它确实是当时的一个选项时才作为候选。
- **样本权重**：① 按局归一化（每局决策数差异大，避免长局主导）；② 时间衰减 `w = exp(-λ·Δdays)`（λ 取使 180 天权重 ≈ 0.5）。权重只用于训练损失，评估报告必须同时给未加权指标。
- **不确定样本丢弃**：`note != nil`、候选集缺 cardID、选项数超过该 context 容量且无合法分桶的样本不用，并在报告里统计丢弃率（丢弃率 > 20% 说明 L0 解析质量不达标，先回去修解析）。**不要静默截断候选后当完整候选集训练。**

### 7.8 样本量与数据划分

- **样本量心里有数（v0.4 修正）**：不要把「决策点」和「候选行」混算。100 局 ≈ 100 个换牌多标签决策（约 300~400 个候选行）+ 约 1500~3000 个行动决策点；若按单标签候选 softmax 训练，一行是「一个决策 + 全部候选」，不能只数候选行。
- **门槛（起点，不是保证）**：单标签候选决策模型至少约 **1~2 万个决策点**；换牌 per-card 二分类至少约 **1~2 万候选行**（而不是 1~2 万局）；单分片（对手职业 × 先后手）< 50 个决策点不单独出结论。样本不足→停在 L2；先报告实际可用 `decisionCount`、`candidateRowCount`。
- **划分按「局」不按样本**：`GroupKFold(groups = exportGameID)`；绝不能用原始 history `gameID` 或任何账号字段当分组键。
- **小样本评估**：用按局 bootstrap 给置信区间；报告每个 context 的 N 与 CI；不以单次随机切分的点估计做上线决策。
- **必须做一次前向时间验证**：用旧数据训练、新数据验证（补丁、环境、你自己的水平都在变，随机切分会高估）。
- **冷启动**：样本不足时用「全局模型 + 卡组 embedding」而不是每个卡组一个模型；或直接只显示 L2 检索结果。

### 7.9 数据集导出（App 侧，Swift）

新增显式入口，**默认关闭、不联网、需用户主动调用**：

```
stonedeck --export-decisions <out.jsonl> [--deck <deckKey>] [--since <date>]
```

- 每行一个**扁平训练行**（由 `DecisionSample` + `PlaystyleFeatures` 生成，不是原始日志）：

```json
{
  "schemaVersion": 1, "featureVersion": 1, "build": "…",
  "exportGameID": "g_7f3a…", "dateBucket": "2026-12-17",
  "context": "discover", "mode": "standard", "deckKey": "…", "opponentClass": "MAGE", "localIsFirst": true,
  "candidateCardIDs": ["CARD_A", "CARD_B", "CARD_C"],
  "candidateFeatures": [[0.1, 0.0, "…共 D 维"], [ … ], [ … ]],
  "labelMode": "singleIndex",
  "label": 1,
  "weight": 0.82,
  "note": null
}
```

- `labelMode` 必须显式写出，训练脚本按它分派，不能混用：`singleIndex`（发现/抉择）时 `label` 是**被选中候选的下标**；`multiLabel`（换牌）时同一行写 `candidateLabels: [1, 0, 1]`，每个候选一个 0/1，**不要拆成互不相关的独立二分类行**（会丢掉同一次换牌内的相关性）。训练 / 评估必须按 `context` 分开做。
- **禁止字段**：原始 `gameID`、精确 `date`、`opponentName`、`opponentAccountID`、`BattleTag`、账号 ID、原始日志。`exportGameID` 使用随机 UUID（或每次导出随机 salt + HMAC）；`dateBucket` 只到日级。`result` 只用于评估，不能进入特征。
- `weight`：按局归一化 × 时间衰减后的样本权重（§7.7）。
- `candidateFeatures` 的顺序与维度必须与 `PlaystyleFeatures.swift` 中的常量完全一致，**顺序即契约**；调整顺序必须提升 `featureVersion`。每行应有 `featureVersion`，`context` 对应的候选容量 K 也随 manifest 一起版本化。
- 特征计算放在 Core 新文件 `PlaystyleFeatures.swift`，**训练与推理共用同一函数**。
- 导出前自检：丢弃禁止字段、丢弃 `note != nil` 的样本；候选数超出该 context 容量时按 §7.5 分桶或标为不支持，不静默截断。打印**丢弃率**、各 context 的决策点数与候选行数、`decisionCount` 与 `candidateRowCount`。
- **mulligan 行**示例（字段同上）：`"context":"mulligan", "labelMode":"multiLabel", "candidateLabels":[1,0,1]`；它不是 `label: 0/1` 的单标签任务。
- 落盘位置与 `choices/`、`actions/` 同级；清理历史时一并删除。

### 7.10 训练（PyTorch + MPS，本机）

环境：`python3 -m venv .venv && pip install torch coremltools scikit-learn`（Mac 用 MPS 加速，几万条样本几分钟内可训完）。

```python
# scripts/train_playstyle.py（骨架）
import json, math, random, torch, torch.nn as nn
from torch.utils.data import Dataset, DataLoader

K, D = 12, 96          # 固定候选数与特征维度（与 PlaystyleFeatures.swift 对齐）
FEATURE_VERSION = 1    # 与导出一致，不一致直接报错退出

class DecisionDataset(Dataset):
    def __init__(self, path):
        self.rows = [json.loads(l) for l in open(path, encoding="utf-8")]
    def __len__(self):
        return len(self.rows)
    def __getitem__(self, i):
        r = self.rows[i]
        cand = torch.zeros(K, D)
        mask = torch.zeros(K, dtype=torch.bool)
        for j, f in enumerate(r["candidateFeatures"][:K]):   # 每个候选 D 维
            cand[j] = torch.tensor(f, dtype=torch.float32)
            mask[j] = True
        return cand, mask, int(r["label"]), float(r.get("weight", 1.0))

class CandidateScorer(nn.Module):
    def __init__(self, d=D, h1=128, h2=64):
        super().__init__()
        self.net = nn.Sequential(
            nn.Linear(d, h1), nn.ReLU(), nn.Dropout(0.2),
            nn.Linear(h1, h2), nn.ReLU(), nn.Dropout(0.1),
            nn.Linear(h2, 1),
        )
    def forward(self, cand, mask):
        s = self.net(cand).squeeze(-1)                # [B, K]
        return s.masked_fill(~mask, -1e9)             # 非法/填充位不参与 softmax

def main():
    ds = DecisionDataset("decisions.jsonl")
    groups = [r["exportGameID"] for r in ds.rows]    # 按局划分，禁止同局泄漏
    # v0.4 修正：必须按「局」切分，不能按行随机切；正式版用 GroupKFold + 前向时间 holdout
    games = sorted(set(groups))
    random.Random(0).shuffle(games)
    val_games = set(games[:max(1, int(len(games) * 0.15))])
    train_idx = [i for i, g in enumerate(groups) if g not in val_games]
    val_idx = [i for i, g in enumerate(groups) if g in val_games]
    train = torch.utils.data.Subset(ds, train_idx)
    val = torch.utils.data.Subset(ds, val_idx)

    dev = "mps" if torch.backends.mps.is_available() else "cpu"
    model = CandidateScorer().to(dev)
    opt = torch.optim.AdamW(model.parameters(), lr=1e-3, weight_decay=1e-4)
    lossf = nn.CrossEntropyLoss(reduction="none")

    for epoch in range(30):
        model.train()
        for cand, mask, y, w in DataLoader(train, batch_size=64, shuffle=True):
            cand, mask, y, w = cand.to(dev), mask.to(dev), y.to(dev), w.to(dev)
            logits = model(cand, mask)
            loss = (lossf(logits, y) * w).sum() / w.sum()
            opt.zero_grad(); loss.backward(); opt.step()
        # 验证：top-1 / top-3 / NLL，早停
        ...
    torch.save({"state_dict": model.state_dict(), "featureVersion": FEATURE_VERSION},
               "playstyle.pt")
```

- **本骨架只适用于单标签候选 softmax（discover / chooseOne）**。换牌的 `multiLabel` 必须用 `BCEWithLogitsLoss` + 逐候选 sigmoid，不能直接运行这段代码。
- 训练脚本**只读数值特征**，不碰卡牌语义；任何特征口径调整都改 Swift 侧并**提升 `featureVersion`**。
- 训练产物（`.pt` / `.jsonl`）**不进 git**，加入 `.gitignore`。

### 7.11 评估标准（不达标不上线）

| 项 | 口径 |
| --- | --- |
| 划分 | 以 `exportGameID` 分组的 `GroupKFold` + 一次**前向时间 holdout**（按 endedAt 旧→新）；两种切分都做，不能按行随机拆 |
| 指标 | 单标签：top-1 / top-3、候选集内平均排名、NLL、ECE；**换牌多标签另用** per-card AUROC / AUPRC、各卡 top-k recall、macro-F1、校准，不经单标签 top-1 评判 |
| 分场景 | 换牌 / 发现 / 抉择 / 出牌**分别**看，不混总体平均；各场景报告 N（决策点数与候选行数） |
| 基线 | ① 均匀随机 / 每卡先验 ② 总是保留 / 多数类 ③ 每卡历史保留率（按卡组/对手职业）④ **L2 检索** ⑤ 正则逻辑回归 / GBDT ⑥ 「费用最高」启发式 |
| 门槛 | 单标签：top-1 至少比最强基线高 **8 个百分点**（如 44%→52%），且按局 bootstrap 的 95% CI 下限 > 0；换牌按 per-card 指标逐项设门槛。**不要再并列「相对提升 ≥20%」**：44%→52% 相对仅 +18%，会与绝对门槛打架。ECE ≤ 0.08（或按 context 校准后报告） |
| 报告 | Top 混淆对、置信度分布、N 随时间曲线、丢弃率、按局 bootstrap CI、各 context 的 n 与不达标的样本原因 |

**必须显式回答**：模型比 L2 检索好多少？好在哪里（覆盖稀疏局面？还是只是更平滑）？如果只是「差不多」，**不上线**，保持 L2。**样本不足或置信区间跨 0 就不上线；不能为“有 ML”而降低门槛。** 评估参数（K、featureVersion、阈值、训练窗口）写进评估报告和模型 registry，否则不可复现。

### 7.12 导出 Core ML

```python
# scripts/export_coreml.py（骨架）
import torch, coremltools as ct
from train_playstyle import CandidateScorer, K, D, FEATURE_VERSION

model = CandidateScorer().eval()
model.load_state_dict(torch.load("playstyle.pt")["state_dict"])

class Wrapper(torch.nn.Module):
    def __init__(self, m): super().__init__(); self.m = m
    def forward(self, cand, mask): return self.m(cand, mask)

example = (torch.zeros(1, K, D), torch.ones(1, K, dtype=torch.bool))
traced = torch.jit.trace(Wrapper(model), example)
mlmodel = ct.convert(
    traced,
    inputs=[ct.TensorType(name="cand", shape=(1, K, D)),
            ct.TensorType(name="mask", shape=(1, K))],
    outputs=[ct.TensorType(name="scores")],
    convert_to="mlprogram",
)
mlmodel.short_description = f"stonedeck playstyle scorer v{FEATURE_VERSION}"
mlmodel.save("PlaystyleScorer.mlmodel")
```

- 转换后**必须做数值一致性校验**：同一批样本对比 PyTorch 与 Core ML 输出，`max |Δ| < 1e-3`，否则不发布。
- fp16 量化即可（模型 < 1 MB），无需 GPU。

### 7.13 App 内接入（Swift / Core ML）

新增 `Sources/StoneDeckCore/PlaystyleModel.swift`（或 App 侧薄封装）：

```swift
public struct PlaystylePrediction: Sendable {
    public let cardID: String
    public let probability: Double     // 「你过去这么打的频率」的平滑估计
}

public final class PlaystyleModel {
    public let featureVersion: Int
    private let model: MLModel

    public init?(url: URL, expectedFeatureVersion: Int) { /* 版本不符返回 nil */ }

    /// 候选集内 masked softmax；候选数超过 K 时返回 nil（不猜）。
    public func predict(candidates: [[Double]], context: PlaystyleContext) -> [PlaystylePrediction]? { … }
}
```

**接入规则**

- 加载顺序：模型 → 校验 `featureVersion` 与 `schemaVersion` → 校验特征维度 D → 任一不符即**返回 nil 并回退 L2**。
- **置信度门槛**：按 context 在验证集上校准阈值并写入 manifest，不能用一个全局 `0.35` 拍脑袋；低于该 context 阈值或 top1−top2 的 margin 太小 → 不显示。分片样本量低于阈值不显示；宁可空态也不给弱结论。
- 性能：推理 < 5 ms，放 `Task.detached`，不阻塞主线程；不预加载大模型，按需加载。
- UI 文案：**只说「你通常会留/选这张（78%）」**；**禁止**出现「最优 / 推荐 / 应该」等措辞；必须同时显示样本量。
- 模型文件位置：`~/Library/Application Support/stonedeck/models/playstyle-<featureVersion>-<yyyyMMdd>.mlmodelc`，**不进 git、不随包分发**（默认本机训练）。路径按实际 `AppPaths.supportDir`（`stonedeck`）而不是产品名 `stonedeck`。
- `PlaystyleModel` 必须校验 manifest 的签名（Ed25519/公钥固定）及 sha256、featureVersion、schemaVersion、D、context 容量 K；任一不符返回 nil 并回退 L2。**sha256 只保证完整性，不保证来源。**

### 7.14 重训与生命周期

| 触发 | 条件 |
| --- | --- |
| 定期 | 累计新增 ≥ 300 局，或距上次训练 > 30 天 |
| 事件 | 补丁更新（`build` 变化）、卡组大幅调整、特征版本升级 |
| 手动 | 设置页「重新训练」 |

- 保留**最近两个模型版本**，可一键回滚；旧模型在 `featureVersion` 变化时自动失效。
- **衰减监控**：滚动统计最近 100 局的 top-1 命中率，低于「基线 + 3 个百分点」时自动停用并提示重训。
- 每次训练产出一份评估报告（JSON + 简要 Markdown），与模型同目录，便于回溯。

### 7.15 炉石特有的坑

| 坑 | 说明 | 对策 |
| --- | --- | --- |
| 非平稳 | 补丁、环境、你的水平都在变 | 定期重训 + 时间窗加权 + 模型版本与 `build` 绑定 |
| 部分可观测 | 特征只能用**你在游戏里看得到**的信息 | 特征白名单 + 单测断言；对手未知信息一律不进特征 |
| 标签别用胜负 | 用胜负当动作标签是目标 B，不是 A | 只用「你实际选了什么」作标签 |
| 空过占比高 | 不操作/结束回合很常见 | 只在合法候选集内 softmax；不把「不操作」硬塞成候选 |
| 候选集还原误差 | 日志未必能完整还原可选动作 | 不确定样本**丢弃**，不硬标；丢弃率进报告 |
| 新卡 / 冷门卡 | cardID one-hot 无法泛化 | 以属性特征为主；embedding 必须有 `<UNK>` |
| 标签泄漏 | 用全量历史保留率当特征 | 训练集内 out-of-fold 计算 |
| 隐式反馈偏差 | 你只在特定局面才留某张牌 | 概率只描述「你过去怎么做」，**不解释因果**；UI 写明「相关非因果」 |
| 动作后状态当特征 | 模型看到未来信息，离线好上线崩 | 所有 `...Before` 必须在动作前采样；特征白名单必须带采集时点；单测断言不含 `result` / 未来事件 |
| 把日志间隔当思考时间 | 误称用户「思考很久」 | 日志时间含动画/排队延迟；只称「日志行动间隔」，不展示为思考时长 |
| 触发效果当玩家决策 | 行动数、空过率、习惯统计被污染 | `origin == .localDecision` 才计入决策；`triggeredEffect` 通过 `parentSeq` 关联，不重复计 |
| 固定 K 静默截断 | 选择偏差，评估虚高 | K 按 context 与 manifest 定义；超容量分桶或标不支持，不静默丢/截断样本 |
| PII 哈希当匿名 ID | 对手名/账号可从哈希字典反推、跨设备关联 | 使用随机 `exportGameID` / `sampleId` / 安装 ID；不出原始 `gameID`（§4.6、§14.6） |

### 7.16 明确不做

- 深度强化学习 / 自博弈 / 战棋战斗模拟器 / 规则引擎。
- 把模型输出包装成「最优解」「推荐打法」——**只描述你的习惯，不评判好坏**。
- 在线推理（§14 也不做）；**默认禁止上传训练**。仅当 §14.6 的 opt-in、字段白名单、匿名化、撤回/删除与发布门禁全部通过后，才允许上传脱敏决策样本做服务器训练（S3，当前未启动）。
- 用模型替代 L1 统计（胜率等仍以确定性统计为准）。

### 7.17 落地四步与退出条件

| 步 | 内容 | 退出条件 |
| --- | --- | --- |
| ① | L0 补齐（换牌归档上下文 / `DecisionSample` / `PlaystyleFeatures.swift`） | 导出样本可用；禁止字段单测通过；丢弃率 < 20% |
| ② | `--export-decisions` + 训练/评估脚本 | 能跑通端到端；报告含基线对比 |
| ③ | 评估达标 → coremltools 导出 + 数值一致性校验 | `max |Δ| < 1e-3`；top-1 达标 |
| ④ | App 内接入 + 降级链 + 文案规范 | 模型缺失/版本不符时静默回退 L2；空态可见；不阻塞 UI |

**任何一步不达标就停在 L2**，不要为了上线而放宽门槛。

---

## 8. L4：LLM 教练 / 复盘（可选，默认关闭）

### 8.1 适用场景

- 赛后复盘摘要：把「关键分歧点 + 统计指标」写成 3~5 条可执行建议。
- 周期报告：周报 / 版本报告（胜率变化、常见败因、卡组调整方向）。
- 解释已有数字：把统计口径翻译成自然语言。
- 卡组调整想法（基于个人数据 + 环境数据，若 B 组已上线）。

### 8.2 不适用场景

- 局内任何实时提示（延迟、成本、幻觉、密钥泄露、合规）。
- 生成没有采集依据的数字或结论。
- 代替统计（LLM 只负责表述，不负责计算）。

### 8.3 调用方式

| 方式 | 优点 | 代价/前提 |
| --- | --- | --- |
| 云端 API | 效果最好、免维护 | 需 API Key、联网、**必须 opt-in**、隐私与出境合规 |
| 本地模型（Ollama / llama.cpp / 系统内置模型） | 完全离线 | 体积、算力、系统版本要求；效果较弱 |

**默认**：关闭；用户显式开启并阅读上传字段说明后才可调用。

### 8.4 输入契约（白名单）

只允许传结构化摘要：

```json
{
  "schemaVersion": 1,
  "mode": "standard", "deckName": "报告骑", "deckKey": "…", "build": "…",
  "opponentClass": "MAGE", "localIsFirst": true,
  "turns": 9, "result": "loss",
  "stats": { "manaWasteRate": 0.31, "faceAttackShare": 0.42, "mulliganKeep": [["CARD_ID", 0.8]] },
  "divergences": [ { "turn": 4, "context": "discover", "chosen": "CARD_A", "usual": "CARD_B", "usualShare": 0.72, "samples": 18 } ]
}
```

**禁止字段**（客户端发送前断言 + 服务端二次校验）：BattleTag、账号 ID、对手名、原始日志、截图、完整对局时间序列。

### 8.5 输出约束

- 必须引用输入中的数字；不得编造未采集字段。
- 明确「建议仅供参考」「样本量 N」「相关非因果」。
- 失败/超时不影响主功能；结果缓存到本地，可一键删除。

---

## 9. 明确不做：局内实时最优出牌建议

| 原因 | 说明 |
| --- | --- |
| 技术 | 需要完整规则引擎/模拟器 + 搜索 + 评估函数 + 大量对局数据；盒子依靠网易后端与国服数据，本项目没有 |
| 合规 | Blizzard 第三方应用政策边界；实时最优解接近「代打」，社区观感差 |
| 产品 | Firestone 明确「不干预操作」；本项目应保持「只读日志 + 辅助分析」 |
| 范围 | 会把核心记牌器拖成规则引擎项目（与 v0.2「C18 模拟器单独立项」一致） |

**替代方案**：L2 习惯提示（描述你过去的习惯）+ L4 赛后复盘（解释分歧点）。**不做「最优解」表述。**

---

## 10. 架构与代码落点

```
Power.log ──► PowerLogParser ──► GameLogState（+ ActionEvent 追加、逐动作时间）
                                   │
                                   ▼
                        GameSnapshotBuilder ──► GameSnapshot（UI 唯一数据源）
                                   │
                    ┌──────────────┼───────────────┐
                    ▼              ▼               ▼
             actions/<id>.jsonl  choices/       history.json
                    │              │               │
                    └──────► PlaystyleStore ◄──────┘
                                   │
                 ┌─────────────────┼──────────────────┐
                 ▼                 ▼                  ▼
        L1 PlaystyleProfile  L2 HabitRetriever  L3 CoreMLModel（可选）
                                   │
                                   ▼
                        L4 CoachService（可选，opt-in）
                                   │
                                   ▼
                     DashboardView（统计页 / 复盘页）
```

| 新工作 | 预计文件 |
| --- | --- |
| L0 动作流 | `StoneDeckCore/PowerLog.swift`（BlockType/Target/攻击/英雄技能/回合结束）、新 `ActionEvent.swift`、新 `ActionStreamStore.swift`、`GameSnapshot.swift`、`AppModel.swift`（落盘/清理） |
| L1 画像二期 | `StoneDeckCore/PlaystyleProfile.swift`（或新 `PlaystyleMetrics.swift`）、`DashboardView.swift` |
| L2 习惯检索 | 新 `StoneDeckCore/HabitRetriever.swift`、新 `StoneDeckCore/DecisionSample.swift`、`OverlayViews.swift`（换牌提示）、`DashboardView.swift` |
| L3 本机模型 | 新 `StoneDeckCore/PlaystyleFeatures.swift`（特征，**训练与推理共用**）、新 `StoneDeckCore/DecisionSample.swift`、新 `StoneDeckCore/PlaystyleModel.swift`（Core ML 封装 + 降级链）、`Entry.swift`（`--export-decisions`）、本机脚本 `scripts/train_playstyle.py` / `scripts/eval_playstyle.py` / `scripts/export_coreml.py`（**不进 git 产物**）、模型目录 `~/Library/Application Support/stonedeck/models/` |
| L4 教练 | 新 `stonedeck/CoachService.swift`（或 Core）、`DashboardView.swift`、设置项与隐私说明 |
| 测试 | `Tests/StoneDeckSelfTest/CoreChecks.swift` + `main.swift` 注册；`DemoScript`/`SnapshotRenderer` 样例 |

**约束**（沿用 v0.2 §1.3）：Core 不依赖 AppKit/SwiftUI；UI 只读快照；不硬编码 `PlayerID=1`；无数据就不显示；本地优先，联网必须 opt-in。

---

## 11. 分阶段路线

| 阶段 | 内容 | 规模 | 退出条件 |
| --- | --- | --- | --- |
| **P-A** | L0 spike + `ActionEvent` + `actions/` 落盘 + 测试 | M | 真实日志 3 局人工核对一致；重放幂等；`...Before` 为动作前、`origin/parentSeq` 语义正确；无法识别项显示 `—`；自测新增断言全绿 |
| **P-B** | L1 画像二期（节奏/交换/资源/留牌/抉择/风险）+ 统计页 | M | 指标口径与手工汇总一致；样本阈值与时间窗可见；跨 build 处理明确 |
| **P-C** | L2 习惯检索（换牌 / 发现 / 相似回合） | M | 检索结果与历史一致；样本不足不显示；耗时 < 50ms |
| **P-D**（可选） | L3 本机模型（行为克隆）：换牌先行 → 发现 → 出牌；先简单基线（保留率/逻辑回归/GBDT）再试候选打分 MLP（§7） | M/L | 按 context 显著优于**最强基线（含 L2 检索）**且 bootstrap CI 支持；离线推理；PyTorch↔Core ML 数值一致；特征/模型版本对齐；不达标则停在 L2 |
| **P-E**（可选） | L4 LLM 教练（赛后复盘 / 周报） | M | 默认关闭；字段白名单测试通过；失败不影响主功能；隐私说明更新 |
| **P-F**（可选） | S2 本机训练闭环：`retrain.sh` + 模型注册表 + 回归门禁 + 滚动监控（§14.3） | S/M | 一键重训可跑通；指标下降不替换；可回滚 |
| **P-G**（可选） | S3 服务器化：上传 API + 样本桶 + 定时训练 + manifest/CDN 下发 + 影子模式（§14.4–14.8） | M/L | **仅 P-A→P-F 与隐私/法律评审通过后启动**；白名单与幂等测试通过；端到端可训练可下发；断网不影响主功能；灰度、签名校验与回滚可用 |
| **P-H**（可选） | 全局 base + 本机 head 微调 + α 融合（§14.9） | M | 个人 holdout 上优于纯全局模型；无灾难性遗忘 |
| **P-I**（可选） | 联邦学习（§14.10） | L | 隐私评估通过；聚合后不劣于集中训练 |

**顺序不可颠倒**：P-A 是所有后续的前提；P-D 只在 P-C 覆盖率不足时启动；P-E 需要产品决策（是否允许云端调用）；**P-F 先于 P-G**（没有本机闭环，服务器化只会把问题放大到线上）。

---

## 12. 测试与验收清单

- [ ] `swift run --disable-sandbox StoneDeckSelfTest` 全绿，组数/断言数更新并写入 README
- [ ] 动作流：解析单测（PLAY/ATTACK/POWER/回合结束/无目标）+ 真实日志语料回归（脱敏，不提交 PII）
- [ ] 幂等：同一局重放两次，`actions/<hash(gameID)>.jsonl` 内容一致，不重复写入
- [ ] 隐藏信息：断言特征中不含对手未知手牌/未知牌库的 cardID
- [ ] 指标口径：每个指标有手工可验证的构造用例；阈值不足时显示 `—`
- [ ] 检索：相似局面构造用例；不同 `deckKey`/模式不串样本
- [ ] 模型（§7）：评估脚本含**简单统计基线 + 逻辑回归/GBDT + L2 检索**；按 `exportGameID` 分组划分 + 一次前向时间 holdout；分 context 出指标与 bootstrap CI；`featureVersion` 变化时模型自动失效
- [ ] 因果：`...Before` 是动作前状态；`origin == localDecision` 才计入决策；`result` / 未来事件不在特征中
- [ ] 标识符：导出的 `exportGameID`、`sampleId`、`installID` 均随机；JSONL/payload 不含原始 gameID、对手名/账号、精确 date
- [ ] 模型：禁止字段单测（特征中不含对手未知手牌/牌库 cardID、账号标识）；标签泄漏检查（历史聚合类特征为 out-of-fold）
- [ ] 模型：PyTorch ↔ Core ML 数值一致性校验（`max |Δ| < 1e-3`）；模型缺失/版本不符时静默回退 L2；推理不阻塞主线程
- [ ] 模型：UI 文案断言不出现「最优 / 推荐 / 应该」；概率低于阈值或样本不足时不显示
- [ ] LLM：上传 payload 断言不含禁止字段；关闭开关时零网络请求
- [ ] 训练闭环（§14.3）：`retrain.sh` 端到端可跑；注册表含数据集指纹与指标；指标下降不替换；保留两版可回滚
- [ ] 服务器化（§14.4–14.8）：上传 payload 白名单 + 幂等去重测试；`featureVersion` 不一致样本不入训并统计比例；模型 `sha256`/版本校验；影子模式达标才启用；下载失败沿用旧模型
- [ ] 隐私（§14.6）：默认关闭上传；关闭后零网络请求；撤回删除链路可用；k-匿名**只作为服务端聚合统计的发布门槛**生效（不能宣称保护逐条上传样本）；manifest 验签单测通过
- [ ] UI：新页面不破坏悬浮面板固定高度计算与截图；空态/降级态可见
- [ ] 隐私：默认本地；清理历史时同步删除 `actions/`、`choices/`、模型缓存
- [ ] 文档：README（功能/隐私/已知限制）、版本号、Release notes 同步

---

## 13. 风险与开放问题

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 日志格式随补丁变化 | 动作识别错误、统计失真 | spike + 真实语料回归；不确定就 `note` 标注并不统计 |
| 目标/攻击识别不完整 | 交换类指标偏差 | 先只上可靠的指标；覆盖率写进 UI |
| 样本量不足 | 误导性结论 | 全局阈值 + 分片阈值；显示样本量；`—` 代替 0% |
| 补丁/卡组漂移 | 旧样本污染 | 时间窗 + `build` + `deckKey` 过滤与降权 |
| 隐藏信息泄漏到特征 | 用对手不可见信息「学习」 | 特征白名单 + 单元测试 |
| 实时建议的合规风险 | 账号/口碑风险 | 明确不做；文案不出现「最优解」 |
| LLM 幻觉 / 密钥泄露 / 成本 | 错误建议、账单、安全 | 赛后、opt-in、白名单、缓存、超时回退 |
| **标签泄漏**（用全量历史保留率等当特征） | 验证指标虚高、上线即崩 | 历史聚合类特征一律 out-of-fold；报告里打印该类特征清单 |
| **训练/推理特征漂移**（Python 复刻特征） | 模型静默失效、结论错乱 | 特征只在 Swift 侧实现并导出；`featureVersion` 不一致即拒绝加载 |
| **候选集还原误差** | 学到错误标签 | 不确定样本丢弃；丢弃率进报告，> 20% 先修解析 |
| **模型衰减**（补丁/环境/水平变化） | 提示越来越不像你 | 时间窗加权 + 定期重训 + 滚动命中率监控 + 低于阈值自动停用 |
| 训练环境门槛（需 Python + PyTorch） | 普通用户无法自训 | 先定位为「开发者能力」；是否做 App 内训练见开放问题 6 |
| **服务端复刻特征导致漂移**（§14.5） | 服务器训出的模型在客户端静默失效 | 优先把 Swift 特征代码做成可上服务器的 CLI（方案 A）；`featureVersion` 锁定；不一致样本不入训 |
| **客户端版本碎片化** | 样本特征版本混杂 | manifest 声明支持的 `featureVersion`；旧版本只读不训；必要时强制升级 |
| **上传数据的隐私与条款风险** | 口碑/合规问题 | opt-in、字段白名单、k-匿名、可撤回删除、条款写明用途；默认关闭 |
| **上传样本偏差** | 全局模型偏向某类玩家 | 统计上传率；个人模型与全局模型分开展示；UI 标注数据来源 |
| **灰度回归** | 线上模型变差 | 影子模式 + 分档灰度 + 保留 3 版可回滚 |
| 范围膨胀 | 核心记牌器质量下降 | L3/L4 均为可选；P-D/P-E 不达标不上线；P-F/P-G 先做本机再上服务器 |
| 数据体积增长 | 磁盘与性能 | 体积预算、保留策略、gzip |

**开放问题（需要产品决策）**

1. L4 是否允许云端 LLM？若允许，部署区域与隐私政策如何确定？
2. 是否接受「学习打法」只在**本机**（不跨设备、不上传）？
3. 局内是否展示 L2 提示（换牌阶段）？还是只做赛后复盘，保守起步？
4. 历史与动作流的保留上限（当前历史 80 局）是否需要调整？
5. 是否为 L3 训练提供「导出训练数据」的显式入口（默认关闭）？
6. **L3 自训模型的定位**：只作为「开发者/高级用户」能力（本机 Python + PyTorch 训练，App 只负责导出与推理），还是要在 App 内做一键训练（Create ML / 端上 SGD）？后者门槛低但灵活度受限，建议先按前者做。
7. **是否允许上传脱敏决策样本用于服务器训练**（§14.6）？若允许：部署区域、隐私政策、保留期限、撤回与删除机制如何确定？默认建议**关闭**，且与 B 组社区统计的授权分开开关。
8. **服务器训练的数据来源边界**：只用「愿意上传的用户」会带来偏差，是否接受并在 UI 标注？是否需要同时提供「只本机」的降级路径（保证不上传也能用 L2/L3）？
9. **个性化微调放在哪一端**（§14.9）：Core ML 端上更新（门槛低、灵活度受限）还是本机 Python 微调（开发者路径）？

---

## 14. 训练与部署演进：本机自训 → 服务器化（可选）

> **v0.4 启动门禁**：截至 v1.12.0，L0–L4、S1–S3 **都未开始**；本章是可选研究与预案，不是当前迭代承诺。**不得先做 P-G 服务器化**：必须先 P-A 的 L0 真实日志验证、至少一种 L3 产出在换牌上通过 §7.11 门槛、P-F 本机闭环可用，并完成 §14.6 的隐私与法律评审，才讨论 S3。没有这些前提，S3 只是运维负担。

### 14.1 结论：路径可行，而且顺序是对的

1. **可行**。MLP + 几万到几百万条决策样本，**单机 CPU 就能训**，不需要 GPU 集群；真正的工程量在**数据管道、特征一致性与发布门禁**，不在算力。
2. **顺序正确**：先本机单人自训（验证链路与指标）→ 再做本机自动化闭环（持续优化）→ 最后服务器化（多人数据、统一训练、统一下发）。反过来做会一头扎进分布式与隐私问题，却还没证明模型有用。
3. **服务器化不改变产品边界**：推荐形态是**服务器训练 + 客户端本地推理**，推理仍在你的 Mac 上离线完成，输出仍然是「你过去通常这么打」，**不突破 §9**。
4. **不推荐服务器在线推理**（把局面发到服务器算、把结果回传）：延迟、隐私、合规（滑向实时建议/代打）、断网即失效、成本，全是负收益。

### 14.2 三个阶段总览

| 阶段 | 训练在哪 | 推理在哪 | 数据在哪 | 目标 | 触发 |
| --- | --- | --- | --- | --- | --- |
| **S1 本机自训** | 你的 Mac（PyTorch + MPS） | 本机 Core ML | 本机 | 验证「导出→训练→评估→上线」链路与指标 | §7.17 四步 |
| **S2 本机闭环** | 你的 Mac（脚本自动） | 本机 Core ML | 本机 | 持续优化、回归门禁、模型注册表、衰减监控 | 累计新增 ≥ 300 局 / 补丁更新 |
| **S3 服务器化** | 服务器（定时任务） | **仍是客户端本地** | 脱敏样本上传（opt-in） | 多人数据提升泛化、统一下发与灰度 | S2 稳定、样本与用户量够，且 L0 已验证、隐私/法律评审通过 |
| S4 联邦（可选） | 客户端本地 | 本机 | 只上传梯度 | 更强隐私 | S3 稳定后再评估，非必需 |

### 14.3 S2：本机持续优化闭环（先做，收益最大）

**一键重训脚本** `scripts/retrain.sh`：

```
导出决策样本 → 训练 → 评估（含四类基线）→ 门禁判定 → 导出 Core ML → 数值一致性校验 → 写注册表
```

**模型注册表** `~/Library/Application Support/stonedeck/models/registry.json`

```json
{
  "current": "playstyle-1-20261217",
  "models": [
    {
      "id": "playstyle-1-20261217", "featureVersion": 1, "schemaVersion": 1,
      "datasetFingerprint": "sha256:…", "trainWindow": ["2026-10-01", "2026-12-17"],
      "samples": 18432, "metrics": { "top1": 0.61, "top3": 0.88, "ece": 0.05, "baselineTop1": 0.44 },
      "sha256": "…", "createdAt": "2026-12-17T14:00:00Z"
    }
  ]
}
```

**规则**

- **回归门禁**：与当前线上模型对比，top-1 下降 > 2 个百分点或 ECE 明显恶化 → **不替换**，保留旧模型。
- **全量重训优先于增量**：MLP 太小，几分钟就能全量训完；增量 warm start 容易累积偏差。若用 warm start，必须记录基线并与全量结果对比。
- **数据集指纹**：`sha256(jsonl)` 写入注册表，保证「指标 ↔ 数据」可追溯（这是本地完整性校验，不是对外匿名性保证）。
- **发布签名**：模型 manifest 必须用固定公钥对应的 Ed25519 私钥签名；客户端先验签再读取模型哈希。`sha256` 只保证完整性，不保证来源。
- **保留最近两个模型**，可一键回滚；`featureVersion` 变化时旧模型自动失效。
- **滚动监控**：最近 100 局的 top-1 命中率，低于「最强基线 + 3 个百分点」自动停用并提示重训。
- 每次训练产出一份评估报告（JSON + 简版 Markdown），与模型同目录。

### 14.4 S3：服务器化 —— 推荐形态是「服务器训练 + 客户端本地推理」

**为什么不做在线推理**

| 维度 | 在线推理的问题 |
| --- | --- |
| 延迟 | 局内换牌/发现只有几秒决策窗口，网络往返 + 排队不可控 |
| 隐私 | 每一步都要把局面发出去，暴露面远大于「赛后上传样本」 |
| 合规 | 服务器实时返回「你会怎么打」离「代打/实时建议」更近，突破 §9 |
| 可用性 | 断网、限流、服务故障都会让功能直接消失 |
| 成本 | 每次决策一次请求，量级远高于「每局上传一条样本」 |

**推荐架构**

```
客户端（opt-in）── 上传脱敏决策样本（幂等 sampleId）──► 上传 API ──► 对象存储 raw/YYYY/MM/DD/
                                                                    │
                                              定时训练任务（Swift 特征 CLI + PyTorch，CPU 即可）
                                                                    │
                                              评估门禁 ─► 模型注册表 ─► models/*.mlmodelc + manifest.json
                                                                    │
客户端（拉 manifest + 模型，ETag/强缓存）◄──────────── CDN ◄──────────┘
客户端本地 Core ML 推理（离线、毫秒级；失败回退旧模型 / L2 / 不显示）
```

- **服务器只负责「训练 + 发布」**，不承担客户端实时查询；与 B 组社区统计的「定时聚合 + 静态 JSON 下发」是同一套骨架，可复用上传 API / 对象存储 / CDN，但**样本桶与社区统计桶必须隔离**。
- 模型文件与 manifest 走 CDN 静态分发：`manifest.json` 短缓存（如 10 分钟），模型文件按 `sha256` 命名永久缓存。**manifest 必须携带 Ed25519 签名；HTTPS + sha256 不能阻止同一路径上的恶意替换。**

### 14.5 特征一致性：服务器训练最大的坑

服务器训练意味着特征计算要能在服务端复现，而 §7.3 要求「特征单一来源」。三种解法：

| 方案 | 做法 | 优点 | 代价 |
| --- | --- | --- | --- |
| **A. Swift 特征 CLI 上服务器（推荐）** | 把 `PlaystyleFeatures` 抽成独立可执行 target（只依赖 Foundation，Linux 可编译），服务器拉**结构化样本**自己算特征 | 单点实现、同一代码可复核；不需要客户端各自装特征版本 | 服务器需装 Swift 工具链；样本原始度更高（隐私面更大，需最小字段白名单）；仍要锁定 CLI commit 和 `featureVersion`，所谓「零漂移」需 golden test |
| B. 客户端算好特征再上传 | 上传特征向量 | 服务端最简单、传输小 | 特征版本碎片化、错误无法服务端复核；特征仍可能泄露牌/职业；不适合作为第一版 |
| C. Python 复刻 + golden test | 双实现，用同一批样本做逐维对齐测试 | 无需 Swift | **长期漂移风险**，每次改特征都必须跑对齐，漏跑即静默失效 |

**推荐 A，C 只作为过渡**。无论哪种，都必须用 `featureVersion` 锁定：客户端与服务端版本不一致时，**该批样本不参与训练**并记录比例；比例过高说明客户端升级滞后，需要保留旧版本特征管道或强制升级。**无论 A/B，上传必须按字段白名单最小化；不需要的原始动作序列、手牌全文、截图一律不传。**

### 14.6 上传数据契约（白名单，客户端发送前断言 + 服务端二次校验）

```json
{
  "schemaVersion": 1, "featureVersion": 1, "sampleId": "随机 UUID（重试时幂等）",
  "exportGameID": "g_7f3a…（随机分组，不可从 history gameID 推导）",
  "installID": "安装时随机 UUID（不是硬件/账号哈希）", "build": "…",
  "dateBucket": "2026-12-17", "context": "mulligan",
  "mode": "standard", "deckKeyHash": "…", "opponentClass": "MAGE", "localIsFirst": true,
  "candidates": [ { "cardID": "CARD_A", "cost": 1 }, { "cardID": "CARD_B", "cost": 3 } ],
  "chosen": ["CARD_A"], "result": "win"
}
```

**禁止字段**：BattleTag、账号 ID（GameAccountId）、对手名、原始日志、截图、完整对局时间序列、对手未知手牌/牌库信息。

**工程要求**

- **幂等**：按随机 `sampleId` 去重，重复上传不重复计数；`exportGameID` 只用于按局分组/防泄漏拆分。**两者都不能由原始 `gameID`、对手名或账号 ID 的哈希派生。**
- **限流 + 体积上限**：按 `installID`/IP 限每小时 N 条；单样本上限 64 KB。
- **k-匿名（更正）**：k-匿名只能作为**服务端对外发布聚合统计**的门槛（某卡组/分片 < k 不发布），**不能保证逐条上传的训练样本匿名**。如果产品不能接受「服务器收到逐条样本」，就不要做 S3 上传；可以保留本机训练。
- **可选差分隐私**：本地给数值字段加噪会同时伤害训练，只能作为独立研究项，默认不做；`dateBucket` 默认日级，不默认小时级。
- **opt-in 与撤回**：默认关闭；用户可随时关闭并请求删除（服务端按 `installID` 删除样本与派生数据）；服务条款需写明聚合与训练用途（Firestone 早期因默认上传 + 条款宽泛被社区质疑过）。
- **样本最小化**：只上传训练必需字段；禁止原始 `gameID`、精确 `date`、对手名/账号 ID、原始日志、截图、完整对局时间序列、对手未知手牌/牌库信息；`result` 只能用于评估，不能进入特征。

### 14.7 服务器训练流水线

1. **拉取**当日/当周新增样本（按天分区），校验 schema 与白名单，统计**丢弃率**（> 20% 先查客户端解析质量）。
2. **特征**：Swift 特征 CLI 生成训练行（方案 A）。
3. **训练**：PyTorch，**CPU 即可**；样本量 > 100 万条再考虑单卡 GPU。全量重训为主。
4. **评估**：`GroupKFold(groups=exportGameID)` + 一次前向时间 holdout + **简单统计/逻辑回归/GBDT/L2 检索**等基线，分 context 出指标与按局 bootstrap CI。
5. **门禁**：不达标不发布；达标才进入导出。
6. **导出**：coremltools → `.mlmodelc`，并做 PyTorch ↔ Core ML 数值一致性校验（`max |Δ| < 1e-3`）。
7. **写 manifest**：版本、`featureVersion`、`sha256`、指标、训练窗口、数据集指纹、灰度比例、context 容量 K、校准阈值，并附 Ed25519 签名。
8. **灰度**：5% → 25% → 100%，每档观察若干天（看命中率、崩溃、回退率）。
9. **回滚**：保留最近 3 个版本，manifest 指回旧版本即可。

### 14.8 客户端下发与启用

- 拉 `models/manifest.json`（短缓存）→ 验证 manifest 的 Ed25519 签名 → 按 `sha256` 下载模型（长缓存）→ 校验 `sha256` / `featureVersion` / `schemaVersion` / 维度 D / context 容量 K。
- **影子模式（shadow）**：新模型先只记录预测、**不展示**，累积 N 局后命中率达标才启用；不达标自动弃用。
- **优先级链**：本机个人微调模型（§14.9）→ 服务器全局模型 → L2 习惯检索 → 不显示。
- 断网、下载失败、校验失败：**沿用旧模型**，绝不影响记牌器主功能。
- 模型与 manifest 缓存可一键清除；清理历史时一并删除。

### 14.9 个性化：全局模型 + 本机微调（「在本机不断优化」的自然延伸）

- 服务器下发 **base 模型**（多人数据，泛化好）；客户端用**自己最近的样本**只微调**最后一层或 head**（小学习率、少量 epoch），既保留全局先验又贴合个人习惯。
- 实现路径：① Core ML 可更新模型（`MLUpdateTask`，只更新末尾几层）；② 开发者路径：本机 Python 微调后重新导出。
- **融合**：`P = α·P(个人) + (1-α)·P(全局)`，α 随个人样本量增长（先验平滑，样本少时更信全局）。
- 风险与对策：**灾难性遗忘**（小学习率 + 混入约 20% 全局样本）、本机算力（M 系列几分钟可完成）、个人样本噪声（时间窗加权 + 样本量门槛）。

### 14.10 联邦学习（可选，隐私更强，非必需）

- 客户端本地训练 → **只上传梯度/权重增量**，不上传样本；服务端做加权聚合（FedAvg）。
- 必须防**梯度反演**：梯度裁剪、加噪、多设备聚合后再更新。
- 工程复杂度明显高于 S3（客户端训练、版本协商、掉队设备、聚合调度），**建议 S3 稳定后再评估**；它不是达成「服务器化」的必要条件。

### 14.11 服务器配置与成本量级

| 组件 | 用途 | 说明 |
| --- | --- | --- |
| 上传 API | 接收脱敏样本 | Serverless 函数即可：校验 + 写对象存储 + 幂等去重 |
| 对象存储 | 样本（按天分区）、模型、manifest | 样本保留策略 + 生命周期（过期自动清理） |
| 定时训练任务 | 每日/每周训练 + 评估 + 导出 | CPU 即可；MLP 训练几分钟到几十分钟 |
| CDN | 下发 manifest 与模型 | manifest 短缓存、模型永久缓存；**出网是主要成本项** |
| 模型注册表 | 版本、指标、指纹 | 一个小 JSON/表即可，不需要数据库集群 |

- 复用 B 组后端的选型结论（海外 Cloudflare Workers + R2 + Cron；大陆腾讯云 SCF + COS + CDN；原型 Supabase），**但样本桶与社区统计桶隔离、权限分开**。
- 成本量级：**训练与存储几乎可忽略，主要在 CDN 出网流量**；具体价格以各厂商控制台实时报价为准。

### 14.12 与产品边界的关系（§9 不变）

- 服务器训练 + 客户端本地推理，输出仍是「你过去通常这么打」，**不构成实时最优建议**。
- **禁止**：在线推理、局内实时出牌建议、把模型输出包装成「最优 / 推荐 / 应该」。
- 上传必须 **opt-in**，隐私说明写清上传字段、用途、保留期限与撤回方式；关闭后零网络请求（需单测断言）。

### 14.13 阶段路线与退出条件

| 阶段 | 内容 | 规模 | 退出条件 |
| --- | --- | --- | --- |
| **P-F** | S2 本机闭环：`retrain.sh` + 注册表 + 回归门禁 + 滚动监控 | S/M | 一键重训可跑通；指标下降不替换；可回滚；报告可追溯 |
| **P-G** | S3 服务器化：上传 API + 样本桶 + 定时训练 + manifest + CDN 下发 + 客户端校验/影子模式 | M/L | 白名单与幂等测试通过；端到端可训练可下发；断网/失败不影响主功能；灰度与回滚可用 |
| **P-H** | 个性化：全局 base + 本机 head 微调 + α 融合 | M | 个人模型在个人 holdout 上优于纯全局模型；不出现灾难性遗忘 |
| **P-I**（可选） | 联邦学习 | L | 隐私评估通过；聚合后指标不劣于集中训练 |

**顺序不可颠倒**：P-F 先于 P-G（没有本机闭环，服务器化只会把问题放大到线上）；P-H 依赖 P-G 的 base 模型；P-I 仅在隐私要求成为硬约束时启动。

### 14.14 风险

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 训练/推理特征漂移（服务端复刻特征） | 模型静默失效 | 优先方案 A（Swift 特征 CLI 上服务器）；`featureVersion` 锁定；不一致样本不入训并统计比例 |
| 客户端版本碎片化 | 样本特征版本混杂 | manifest 声明支持的 `featureVersion`；旧版本只读不训；必要时强制升级 |
| 隐私与条款风险 | 口碑/合规问题 | opt-in、字段白名单、k-匿名、可撤回删除、条款写明用途；默认关闭 |
| 样本偏差（只有愿意上传的用户） | 全局模型偏向某类玩家 | 分片统计上传率；UI 标注数据来源；个人模型与全局模型分开展示 |
| 灰度发布回归 | 线上模型变差 | 影子模式 + 分档灰度 + 保留 3 版可回滚 |
| 模型被逆向 | 反推对局数据 | 模型不下发原始样本；稀有卡组 k-匿名；必要时对输出做四舍五入 |
| 集中训练单点故障 | 训练中断 | 定时任务可重跑、幂等；失败不影响客户端（沿用旧模型） |
| 成本失控 | 账单 | 样本体积上限、保留策略、CDN 缓存命中率监控、流量告警 |

---

## 附：与现有文档的关系

- `docs/Firestone对齐开发文档-v0.2.md`：总体对齐计划；本文的 L0 依赖其 **F1（逐事件时间戳）**、**F3（ChoiceRecord）**，并扩展其 **D1**。
- 新增编号建议：**D5 打法学习（L0–L3）**、**D6 教练/复盘（L4）**；在 v0.2 §5 与 §7 路线图中登记。
- 社区数据（B 组）仍按 v0.2 §4 执行；本文不重复后端方案。个人习惯与社区基准必须**分开展示**。
- **§14 的服务器化与 B 组后端共用骨架**（上传 API / 对象存储 / CDN / 定时任务），但**样本桶与社区统计桶必须隔离、权限分开、授权开关分开**；两者不可混用同一份数据。

---

# 附篇：UI / UX Firestone 对齐开发文档（v0.1，2026-12-18）

> 参考来源：`/Users/wanghan/WorkBuddy/2026-12-18-12-50-05/firestone_ui_gallery/index.html`
> （Firestone 官方 Wiki 截图图库：148 张、22 个模块）。
> 硬约束：**先做构筑模式与竞技场模式**；**不做对决模式（Duels）相关的任何页面、入口或数据**；不编造 Firestone 数据（没有胜率/统计就明确为空）；保留现有识别、统计、持久化功能。
> 本附篇并入 `docs/Firestone对齐开发文档-v0.2.md`，每轮实现后更新状态；尚未完成项必须显式列出，不把占位页算作完成。

## UX.0 先分析：Firestone 的页面怎么交互

### UX.0.1 全局壳（app window）

从 Constructed / Arena 的 app window 截图可归纳：

1. **左侧窄图标栏**：一级模块（My Decks、Arena、Battlegrounds、Collection、Replays、Profile 等）；图标选中带高亮，页面切换不弹新窗口。
2. **内容顶部浅色金标题 + 横向 tab**：Constructed 为 `My Decks / Meta Decks / Meta Archetypes / Stats / Ranking / Deckbuilder`；Arena 为 `My Runs / My Stats / Class Tier List / Card Stats / High-win runs`。
3. **筛选器贴近内容**：格式、职业、时间、分段、排序等是短 chip / 下拉 / 搜索框；选定后列表即时刷新。
4. **列表 / 网格**：主体是紧凑行或卡组 tile（图标 + 名称 + 关键数字），没有大段说明；行 hover 提亮、整行或明确按钮可点击。
5. **钻取**：点卡组 / 一轮 → 进入详情（牌表 + 对战统计 + 对局记录）；详情返回保持原筛选与滚动位置。
6. **数据为空时不假装有数据**：显示短空态，或隐藏不适用的筛选；当前筛选结果计数（如 `N 套`）。
7. **色彩**：深茄紫 #120b16 / #1d1220 / #241629；紫色描边 #3a2440；金 #e8b552；正文 #efe3ef / 次要 #a892ab。金色只用于选中、标题、主要数字、主操作。

### UX.0.2 构筑模式各页交互

| 页面 | Firestone 截图中的内容 | 交互 | 现有可复用数据 |
| --- | --- | --- | --- |
| My Decks | 卡组卡片网格；顶部 All formats / All ranks / All decks 过滤 | 选过滤、点击卡组进入卡组 recap；详情中卡牌 hover 高亮、synergy 提示 | `collectionDecks`、`learnedDecks`、`DeckDetailView`、`DeckWinStats` |
| Meta Decks | 各职业强势卡组列表，带职业 / 胜率 / 场次 / 卡牌预览 | 模板/格式/时间筛选，点行看卡组详情 | `OpponentArchetypeStore.shared`（标准 90 / 狂野 90，但无胜率） |
| Meta Archetypes | 原型族列表，每原型有代表卡表 | 点原型看所属卡组 | 同上（按职业聚合） |
| Stats | 总场次、胜率、优势/劣势对局、回合数饼图 | 切换总体/分段，看胜率 breakdown | `RankBracketCard`、`PlaystyleProfileCard`、`DeckWinStats` |
| Ranking | 段位/名次随时间的折线；按 season / format / rank 筛选 | 缩放/过滤，查看历史 | `MatchRecord.rankPosition`（旧记录可能为 nil） |
| Deckbuilder | 卡组构建器：卡牌搜索、费用曲线、拖拽/点击加入、牌表计数 | 搜索、加入/移除、已有卡牌高亮、导入 | 目前仅 `ImportCard` + 现有卡库 |

### UX.0.3 竞技场各页交互

| 页面 | Firestone 截图中的内容 | 交互 | 现有可复用数据 |
| --- | --- | --- | --- |
| My Runs | 日期 / 套牌 / 职业 / 战绩 / 卡组评分列表 | 时间、职业筛选，点展开查看 run | `ArenaRunsCard` + `ArenaRunBuilder` |
| My Stats | 职业、场次、平均胜场、胜率表 | 按时间筛选，点击列排序 | 仅能从 `model.history` 统计本机轮次（简版已做） |
| Class Tier List | 职业 tier、pick/win rate、胜场分布 | 环境筛选、点击职业看详情 | 无环境数据，不能编造 |
| Card Stats | 卡牌 pick/win rate 表格 | 搜索、职业筛选、列排序 | 无环境数据 |
| High-win runs | 12 胜 / 高胜套牌列表 | 过滤、查看 draft | 可从本机 `runs` 筛选（尚未接线） |
| run / draft 详情 | 牌表、每张牌的 pick、胜率、对局列表 | 返回、翻页 | `DeckDetailView(.arenaRun)` 已有 |

### UX.0.4 其它非对决模块（后续）

- In-game deck tracker / overlays：对局牌表、抽牌、历史、发现、对手牌表；已有 A 组。
- Battlegrounds：Overlay、App window、BG window（统计、meta、composition）；目前仅分数卡片。
- Collection：`CollectionPage` 卡池浏览器（搜索、标准/狂野、职业、类型筛选）；v2.0.34 加入 `CardArtThumb` 卡图与点击打开 `CardTooltipBody` 详情 sheet；拥有数量/金卡异画/合成建议等待数据接口。
- Achievements：成就追踪；暂无。
- Mercenaries：佣兵战纪；暂无。
- Profile：个人档案（好友/排名/统计）；暂无。
- Replays：v2.0.37 新增左侧 rail「回放」与 `ReplaysPage`：搜索、结果、职业、时间筛选，点击打开现有逐回合回放窗口；历史页保留 HistoryCard，回放移出为独立一级页。
- Streams / Twitch 扩展 / Tavern Brawl：联网与扩展，后续。
- **Duels：明确不做，不建入口、不做占位页。**

## UX.1 实施状态图例

- `[x]` 已实现并验证
- `[~]` 已有可交互版本，但与 Firestone 的布局/筛选/详情仍有差距
- `[ ]` 尚未开始
- `[!]` 数据未接入，不能伪造，保留短空态

### 第一轮（v2.0.22）已落地

- [x] **UX-N1 一级导航壳**：顶部 `构筑模式 / 竞技场 / 酒馆战棋 / 对局记录 / 工具` tab；选中金色下划线；不再把全部卡片纵向堆在一屏。
- [x] **UX-C1 Constructed 子导航**：`我的套牌 / 环境卡组 / 环境原型 / 统计 / 排名 / 组牌`；所有 tab 都切到对应页或明确占位。
- [x] **UX-A1 Arena 子导航**：`我的轮次 / 我的统计 / 职业强度 / 卡牌统计 / 高胜套牌`。
- [~] **UX-C2 我的套牌**：`MyDecksPage` deck tile 网格（搜索 + 格式 + 职业筛选 + 排序：最近更新/名称/胜率 + 详情/悬浮/右键菜单 + hover 金色边），下方仍接 `LearnedDecksCard`。
- [x] **UX-C3 环境卡组**：`OpponentArchetypeStore.shared` 标准/狂野、职业筛选、搜索；卡片网格；点卡打开现有 `DeckDetailView`。
- [x] **UX-C4 环境原型**：按职业聚合的标准/狂野原型列表；点原型的卡组打开详情。
- [~] **UX-C5 统计**：v2.0.25 新增 `ConstructedStatsPage`（模式/最近30天筛选、总场次/胜率/先手/后手/胜负/平均回合/平均时长、我方/对手职业分布条），下方仍接 `RankBracketCard` + `PlaystyleProfileCard`；尚无 Firestone 的详细 matchup 表与完整饼图/分段组合筛选。
- [~] **UX-C6 排名**：`MatchRecord.rankPosition` 简版折线（标准/狂野、全部/30天/90天、最近5条、段位分）；悬停据鼠标水平位置取最近记录并显示日期/段位 tooltip、竖向辅助线；仍无官方 season / 分段筛选。
- [~] **UX-C7 组牌**：`DeckBuilderPage` 已有职业/标准狂野切换、卡牌搜索、费用筛选、加牌/减牌、30 张计数、费用曲线、保存、复制代码、载入已有卡组；v2.0.27 已为卡池/已选列表加卡图，点信息按钮或已选卡名可看 `CardTooltipBody` 卡牌详情弹层；v2.0.35 支持把卡池卡牌拖到右侧牌组，落点高亮、同名上限/30 张校验沿用。仍无牌组内拖拽排序。
- [x] **UX-A2 我的轮次**：时间（全部/7天/30天）+ 职业筛选 + 排序（最新优先/最高胜场）、按日期分组、筛选计数；取消 8 条上限；有详情入口。
- [~] **UX-A3 我的统计**：时间 + 职业筛选；轮次/胜场/负场/平均胜场/最高胜场/胜率/竞技场等级；新增胜场分布（0–2/3–5/6–8/9–11/12）；只统计本机历史。仍无日期分组。
- [~] **UX-A4 职业强度**：v2.0.25 前端完成（时间筛选、表头、11 职业行、胜率/选择率/样本列）；环境数据后端未接通，数值均显示 `—` 并有待接入提示，不编造数字。
- [~] **UX-A5 卡牌统计**：v2.0.25 前端完成（时间/搜索/职业/费用筛选、表头与空态）；环境数据后端未接通，暂无事实数据。
- [~] **UX-A6 高胜套牌**：`ArenaHighWinsCard` 过滤本机 `wins >= 10`，时间 + 职业筛选，可点击现有详情；仍按最近轮次，无日期分组。
- [~] **UX-B1 酒馆战棋**：v2.0.32 新增 `BattlegroundsPage` + 子 tab：总览/英雄/任务/奖励/我的统计/评分/完美对局/模拟器；总览保留实时分数，我的统计读本机 `.battlegrounds` 历史。英雄/任务/奖励/完美对局/模拟器为筛选+表头+空态的前端，环境数据待接入；评分仅有当前分数，无历史曲线。
- [~] **UX-H1 对局记录**：`HistoryCard` 保留；回放独立为左侧 rail 的 `ReplaysPage`（搜索/结果/职业/时间筛选 + 回放窗口），对局历史自身的旧筛选仍在。
- [~] **UX-T1 工具**：日志、牌表、卡牌库、悬浮窗设置卡片归组到工具页；未做面板内导航。
- [x] **UX-D1 预览回归**：`SnapshotRenderer` 新增构造/竞技场每个 tab 的 960×700 离屏截图，提交前用 `--snapshot` 校验。

### 第二轮（v2.0.23）已落地

- [x] **UX-C2b My Decks tile 网格**：新增 `MyDecksPage`（`DashboardMyDecksPage.swift`）：职业色带封面 + ClassBadge + 套牌名 + 格式/张数 + 胜率 badge + 详情/悬浮按钮 + 右键菜单；搜索框、格式筛选、职业筛选、空态计数。
- [x] **UX-S1 局部筛选条**：My Decks 搜索/格式/职业、Meta Decks/Archetypes 格式/职业/搜索、Arena Runs 时间/职业、Arena Stats 时间、High-win 时间筛选已落地。
- [x] **预览种子**：`AppModel.setPreviewCollectionDecks` + SnapshotRenderer 给 `dashModel` 注入 2 副真实结构收藏套牌，`dashboard_constructed_myDecks.png` 可复核 tile 网格；实际模型逻辑不变。
- [ ] 尚未做：其余 module 的 date/sort 筛选、Meta 的胜率字段（数据没有）、完整 deckbuilder 等（以上保留在待办）。

### 第三轮（v2.0.24）已落地

- [x] **UX-C7 Deckbuilder**：新增 `DashboardDeckBuilderPage.swift`；`CardDB.collectibleCards(...)` 卡池按职业/标准/狂野/搜索过滤；卡牌行 + 费用 0–2/3–4/5+ 筛选；+ 加牌、− 减牌，传说 1 张/其他 2 张、总数上限 30。
- [x] **组牌右侧**：30 张计数、费用曲线、已选牌表、保存为卡组（复用 `decks.json`，已有卡组可覆盖更新）、复制卡组代码、载入我的卡组、清空。
- [x] 保留下方 `ImportCard`，导入代码/文本功能未变；未动对决模式。
- [x] 自测新增 CardDB 卡池断言（职业/标准/搜索/同名去重）：73 组 / 4605 条通过。
- [ ] 尚未做：拖拽排序、卡牌大图/详情悬停、更完整费用曲线与“卡组替换建议”、按当前收藏（拥有/未拥有）过滤。

### 第四轮（v2.0.25）已落地

- [x] **ConstructedStatsPage**：模式（标准/狂野）与最近 30 天筛选；总场次、胜率、先手胜率、后手胜率、胜/负、平均回合、平均时长；我方职业与对手职业分布条（按场次降序）。
- [x] **ArenaClassTierPage**：时间筛选、职业表头（Tier/胜率/选择率/样本）、11 个职业行与短空态；数据数值 `—`，来源待接入。
- [x] **ArenaCardStatsPage**：时间/名称或效果搜索/职业/费用筛选、表头与空态；数据待接入。
- [x] 这两页为“数据未接入但前端完成”的可交付页面，后续只接数据服务/模型，不改布局。
- [ ] 尚未做：它们的后端环境数据、完整 matchup 表、图表动效与排序点击等（见待办）。

### 第五轮（v2.0.26）已落地

- [x] **Firestone 左侧窄图标栏**：一级模块（构筑模式/竞技场/酒馆战棋/对局记录/工具）由顶部横向 tab 改为左侧图标 rail，选中金色指示条；顶部只为当前模式保留二级 tab。
- [x] **竞技场我的轮次**：时间（全部/最近 7 天/30 天）+ 职业筛选、筛选计数与空态；仍保留 8 条显示和详情入口。
- [x] **竞技场我的统计**：时间筛选（全部/7天/30天）与无数据空态。
- [x] **高胜套牌**：时间筛选（全部/7天/30天）。
- [ ] 尚未做：`ArenaRunsCard` 的日期分组/按胜负排序、筛选状态跨 tab 记忆；其它模块的日期/排序筛选。

### 第六轮（v2.0.27）已落地

- [x] **组牌器卡图**：`DeckBuilderPage` 卡池每行加入 `CardArtThumb` 宽幅卡图（右对齐渐隐），已选牌组行也显示小卡图；使用现有 `CardArtStore` 磁盘/内存缓存，离线时静默回退无色条。
- [x] **卡牌详情**：卡池行新增 ⓘ 按钮、右侧已选卡名可点击，打开 `CardTooltipBody` 详情 sheet（含卡牌效果、类型、稀有度、来源/衍生等现有详情内容）；关闭按钮与 Esc 可退出。
- [x] **收藏页前端**：「收藏」已加入左侧 rail；`CollectionPage` 用 CardDB 卡池：搜索、标准/狂野、全部职业、卡牌类型筛选与卡牌列表。拥有数量/金色/异画尚无数据，页面已明示待接入，不编造。
- [x] 里程碑文档 + 本附篇第六轮。**用户要求版本停在 v2.0.27：本轮之后暂停发版，保持 backlog。**
- [ ] 尚未做：收藏拥有数量/金卡异画/合成建议数据、组牌拖拽与卡牌大图、之前列出的其余模块。

### 第七轮（v2.0.28）已落地 · 界面切换卡顿修复

- [x] **CardDB 卡池查询去 O(n²)**：`collectibleCards` 的同名去重从逐项 `contains` 改为 `Set`，并加入有界查询缓存（48 条，`replace/reload` 清空）。
- [x] **集团后台加载**：`DeckBuilderPage` 卡池不再在 body 里同步扫 38k 张卡；`@State cardPool` + `.task(id: poolKey)` + `Task.detached` 计算，搜索 80ms 防抖；模型高频发布不会再重复计算。`CollectionPage` 同样改为 `.task(id: filterKey)` 后台加载。
- [x] **切页/输入不再卡**：筛选变化时立即保留旧列表、后台完成后替换；首次加载显示“正在加载卡池”。`AppModel` 更新不会触发卡池重算。
- [x] 缓存命中正确性测试 +1（73组/4606）。
- [ ] 尚未做：按 tab 保活各页草稿、日期分组/排序筛选等既有 backlog。

### 第八轮（v2.0.29）已落地 · 切页状态保持

- [x] **Firestone 式 tab 保活**：`DashboardView` 对访问过的一级模块和 Constructed/Arena 子 tab 用 `ZStack + 零高度隐藏` 保留在视图树中；切回后搜索文字、筛选器、组牌草稿、收藏/统计筛选、段位选择等 `@State` 不丢失。
- [x] **避免首屏全部加载**：未访问页面不创建（visited sets）；访问过才保活，兼顾首屏和切换性能。
- [x] **切换后回顶部**：`ScrollViewReader` 在 activeSection / constructedTab / arenaTab 改变时滚到内容顶部，避免旧滚动位置让新页面看起来从中间开始。
- [x] 快照路径同步初始化 visited sets（SnapshotRenderer 的 initial tab 正常渲染）。
- [ ] 尚未做：每个 tab 各自的滚动位置记忆、hover 细节、键盘 tab 导航等 backlog。

### 第九轮（v2.0.30）已落地 · 竞技场列表与统计补齐

- [x] **Arena My Runs 分组/排序**：新增 `ArenaRunSort`（最新优先 / 最高胜场）；按天分组（M月d日）、显示筛选计数；取消最多 8 条限制；保留详情入口。
- [x] **Arena My Stats**：新增职业筛选与胜场分布柱状条（0–2 / 3–5 / 6–8 / 9–11 / 12）；时间/职业筛选实时联动。
- [x] **Arena High-win runs**：新增职业筛选（与时间筛选联动）。
- [ ] 尚未做：Arena Stats 按日期分组；其它 backlog 见下。

### 第十轮（v2.0.31）已落地 · Achievements / Profile 前端

- [x] **左侧 rail 扩展**：新增「成就」「个人档案」两个一级入口（共 8 个模块），保留 visited tab 保活与 scroll-to-top。
- [x] **AchievementsPage**：搜索框、状态菜单、6 个分类 tiles（全部/对战/竞技场/酒馆战棋/收藏/生涯）；数据接口未接入时明确空态，不显示伪造解锁进度。
- [x] **ProfilePage**：本机总场次 / 总胜率 / 最常玩职业 / 当前段位四格；竞技场等级 / 酒馆战棋分数摘要；复用 PlaystyleProfileCard；云端账号/好友/赛季档案留空态说明。
- [x] SnapshotRenderer 增加 `dashboard_achievements.png` / `dashboard_profile.png` 回归预览。
- [ ] 尚未做：成就后端数据与解锁状态、战网账号/好友/云端档案、Mercenaries 等。

### 第十一轮（v2.0.32）已落地 · 酒馆战棋页面拆分

- [x] **BattlegroundsPage**：新增 `DashboardBattlegroundsPage.swift`，子 tab：总览 / 英雄 / 任务 / 奖励 / 我的统计 / 评分 / 完美对局 / 模拟器；内部同样 visited 保活。
- [x] **总览**：沿用实时 `BattlegroundsScoreCard` + 环境数据待接入提示。
- [x] **英雄/任务/奖励/完美对局**：时间筛选、2 个下拉、搜索框、表头与空态前端；不造假排行数据。
- [x] **我的统计**：读取本机 `.battlegrounds` 历史并用四格显示场次/胜负/胜率，无数据时短空态。
- [x] **评分**：当前识别分数 + 历史曲线待接入提示；模拟器前端为禁用操作 + 待接入说明。
- [x] SnapshotRenderer 新增 8 个 `dashboard_battlegrounds_*` 预览。
- [ ] 尚未做：BG 环境数据源、评分历史、模拟器规则引擎、BG overlays/阵容队列等 Firestone 完整功能；仍不做 Duels。

### 第十二轮（v2.0.33）已落地 · 排名时间窗与 hover

- [x] **Ranking 时间窗**：`RankingWindow` 取代二态 toggle：全部时间 / 最近 30 天 / 最近 90 天。
- [x] **ranking hover**：`GeometryReader + onContinuousHover` 按鼠标 x 取最近点；tooltip 显示日期与段位，Canvas 绘制竖向辅助线与放大点。
- [x] 切换 ladder / window 时清理 hover 状态；未改变历史数据。
- [ ] 尚未做：官方 season / 分段筛选、数据点点击滚到详情等。

### 第十三轮（v2.0.34）已落地 · 收藏页卡图与详情

- [x] **Collection 卡图**：每个卡牌格子右侧加入 `CardArtThumb`（渐隐），与组牌器一致的 Firestone 卡图风格。
- [x] **Collection 详情**：点击整张卡牌打开 `CardTooltipBody` 详情 sheet（效果、类型、稀有度、来源/衍生），Esc / 关闭；无数据时短空态。
- [x] SnapshotRenderer 预取 Collection 首屏卡图，便于截图复核。
- [x] 异步卡池加载（v2.0.28）保留；无数据（拥有/金卡）仍明确提示。
- [ ] 尚未做：拥有数量、金卡/异画、分解/合成建议。

### 第十四轮（v2.0.35）已落地 · 组牌器拖拽加入

- [x] **卡池 → 牌组拖拽**：`cardRow` 加 `.onDrag(NSItemProvider)`；右侧牌组 `.dropDestination(for: String.self)` 接收卡牌 ID，并沿用 30 张容量 / 传说 1、其他 2 张 / 当前卡池校验。
- [x] 拖动进入牌组区域金色描边提示；拖入失败不改变牌组。
- [x] 空牌组提示更新为「点击 + 或拖入卡牌」；点击 +、ⓘ 详情、已选卡名详情保持。
- [ ] 尚未做：牌组内拖拽排序、拖出移除、拖拽预览卡片样式。

### 第十五轮（v2.0.36）已落地 · My Decks 排序与 hover

- [x] **My Decks 排序**：新增 `MyDeckSort`：最近更新 / 名称 / 胜率（按当前胜率筛选口径，胜率相同时按最近更新）。
- [x] **hover 反馈**：鼠标经过 deck tile 时金色描边，离开还原；不影响点击。
- [x] 计数显示当前筛选/排序后的数量；现有搜索、格式、职业筛选与详情/悬浮/右键菜单未变。
- [ ] 尚未做：按卡组类型更复杂的牌面大图/标签等；继续见 backlog。

### 第十六轮（v2.0.37）已落地 · 独立 Replays 页

- [x] **左侧 rail 新增「回放」**（第九个一级入口）：`ReplaysPage` 用 `model.replays` 本机数据；不再只藏在「对局记录」下。
- [x] **Replays 筛选**：搜索套牌名、结果（全部/胜/负/平）、职业、时间（全部/7 天/30 天）；显示筛选计数。
- [x] **回放行**：职业徽记、套牌、胜负、职业对阵、模式、时间、回合节点数；点击调用现有 `ReplayDetailWindowManager` 打开回放窗口。
- [x] **History 页整理**：只保留 `HistoryCard`，移除重复的 `ReplaySessionsCard`；回放独立展示。
- [x] SnapshotRenderer 增加 `dashboard_replays.png`。
- [ ] 尚未做：回放页日期分组、收藏/置顶、回放详情的新 UI（沿用现有窗口）。

### 第十七轮（v2.0.38）已落地 · 导航 hover 与快捷键

- [x] **全局导航 hover**：`DashboardSideRail` 和 `DashboardTabStrip` 鼠标悬浮时显示金色浅底；选中态不变。
- [x] **Cmd+1…9 快捷键**：一级模块按侧栏顺序绑定 `⌘1`…`⌘9`，按钮 help 显示快捷键。
- [x] 保留 v2.0.29 visited tab 状态与回顶、v2.0.28 异步卡池。
- [ ] 尚未做：焦点 Tab 遍历/子 tab 快捷键、详情返回滚动记忆等。

### 接下来（按顺序）

1. [ ] **UX-S1 二级筛选条**：把“格式 / 职业 / 排序 / 时间”做成 Firestone 的短控件条，驱动 My Decks / Meta / Runs；记录筛选状态、空态计数。
2. [x] **UX-C2b 我的套牌网格**：`MyDecksPage` 的 deck tile（职业色带 + 胜率 badge）、搜索 / 格式 / 职业筛选、点 tile 详情、悬浮、右键菜单已做。
3. [~] **UX-C6 排名页**：全部/30天/90天 + hover tooltip 已做；仍缺官方 season / 分段筛选。
4. [x] **UX-C7 组牌器**：卡牌搜索、费用过滤、点卡加入、拖到牌组、牌组计数、费用曲线、复制代码、保存/更新、载入我的卡组已做；牌组内拖拽排序未做。
5. [x] **UX-A3b Arena 统计**：职业/时间筛选、平均胜场、胜场分布已做；日期分组仍未做。
6. [~] **UX-A6 高胜 runs**：简版本机过滤与详情已做；补时间/职业筛选。
7. [~] **UX-A4/A5 环境数据**：按用户“后端暂时无法做的先做前端”，前端表格/筛选已完成；仍需接入可验证的竞技场环境数据源后填入数字，禁止伪造。
8. [~] **UX-B2/BG 页面**：v2.0.32 的 app window 8 个子 tab 前端已建；还需英雄/任务/奖励/完美对局数据源、评分历史与模拟器，叠层类 BG overlay 仍未对齐。
9. [ ] **UX-G1 其余模块**：Collection、Achievements、Mercenaries、Profile、Replays 对齐；Streams/Twitch/Tavern Brawl 后置。
10. [~] **UX-S2 交互细节**：搜索防抖、visited tab 状态保留、tab 切换回顶部、一级导航/子 tab hover、Cmd+1…9 切换一级模块已做；仍缺焦点 Tab 遍历、详情返回精确滚动恢复、860×620 窄窗验证。
11. [ ] **UX-S3 移动/窗口自适应**：Firestone 截图的宽屏比例；我们最少在 860×620 检查无截断。
12. [ ] **Duels：不做**（永久排除，不计入完成率）。

## UX.2 每轮验收与回归

- 新增/改 tab：`swift build --disable-sandbox`；`swift build --product StoneDeckSelfTest --disable-sandbox`；`script -q /dev/null .build/debug/StoneDeckSelfTest` 全部通过并记录实际数量（v2.0.38 基线为 73 组 / 4606 条断言）。
- `--snapshot <dir>` 必须生成所有 `dashboard_constructed_*` / `dashboard_arena_*` / `dashboard_battlegrounds|history|tools` 预览；检查无裁切、无重叠、空态文案短。
- 每次发布写：版本、实现条目、尚未做好（对应上面 checkbox）、测试数、zip SHA-256。
- 任何数据驱动 UI 必须能回答“数据从哪里来”；没有数据则 `[!]` 空态，不展示编造数字。
