# stonedeck 2.2 开发与验收计划

**产品目标**　让玩家在炉石窗口内看清剩余牌、确认关键牌的抽取机会、比较衍生牌，并能在窄屏收回不需要的区域。首批面向标准、狂野和竞技场实战，保留独立的战棋数据入口。

基线为 [v2.1.6](https://github.com/zrf2ny9fhy-hash/stonedeck/releases/tag/v2.1.6)。本文管理 2.2 起的任务，已有战绩、日志解析、权限和版本演进见[历史开发文档](Firestone对齐开发文档-v0.2.md)。版本安排表示实现顺序。验收记录单列，未验证的能力不能标为完成。

战棋 T11、T12 已细分为[酒馆战棋开发计划](battlegrounds.md)。按 Firestone 的主客户端、局内浮层和独立战棋窗口先做交互验收，阶段号不占用客户端版本号。

## 1. 对照方法与边界

参考用户提供的 Firestone 图库（编号沿用文件名前三位）及 [Firestone 公开仓库快照](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1)。本次检索全仓目录，重点审阅 12 个 TypeScript 组件与 10 份样式文件的结构、输入和交互。客户端、竞技场、战棋仅做入口盘点，后续分模块复核。没有解包二进制。依据[参考产品条款](https://github.com/Zero-to-Heroes/firestone/blob/0a30f066eb77a417637d95cec86444456f607ba1/tos.md)，独立实现行为，不复制其代码、品牌、原图或私有服务。图库与真实玩家样本均不进仓库。

| 图库 | 参考组件或目录 | 观察到的行为 | 本地基线与缺口 | 任务 |
|---|---|---|---|---|
| 000–003 | [双侧面板、控制栏、区域与卡行](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1/libs/legacy/feature-shell/src/lib/js/components/decktracker/overlay) | 双侧独立、按区域折叠、额外来源单列、费用与状态同屏 | 双栏已有，头部占高，跨页丢失折叠，生成与原始牌混排 | T01–03 |
| 004–006、015–016 | [卡牌详情](https://github.com/Zero-to-Heroes/firestone/blob/0a30f066eb77a417637d95cec86444456f607ba1/libs/shared/common/view/src/lib/components/tooltip/card-tooltip.component.ts) | 原牌、关联牌、来源与动态集合 | 有关联数据与返回栈，缺少多牌并排比较 | T05 |
| 007–008 | [对手手牌](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1/libs/legacy/feature-shell/src/lib/js/components/overlays/opponenthand) | 按牌位排列标记 | 已有入手回合条，未定位卡背 | T06 |
| 010–012 | [计数器](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1/libs/app/view/src/lib/counters) | 两侧计数、整体收起 | 两栏分别滚动，缺少并列比较 | T08 |
| 013 | [棋盘标记](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1/libs/legacy/feature-shell/src/lib/js/components/overlays/board) | 随从上方显示入场顺序 | 有行内序号，未跟随棋盘重排 | T07 |
| 014、017 | [时间组件](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1/libs/legacy/feature-shell/src/lib/js/components/overlays/turntimer)、胜率摘要 | 本局时长、双方当前和累计、胜负场次 | 标题计时与点击弹窗已有，独立组件待开发 | T08 |
| 018、030–031 | 选牌与换牌 | 预览与局内衔接、起手参考 | 已有预览与个人换牌记录，缺按卡统计样本与明确分母 | T09 |

## 2. 架构决策

保留 SwiftPM、AppKit 非激活窗口、SwiftUI、StoneDeckCore。日志事件、OCR 与历史库已有独立回归样本，替换它们会同时改变识别与渲染，难以定位回归。优先重构高耦合的展示路径。若实测布局耗时仍超标，先用 Instruments 定位 SwiftUI 刷新范围，再决定是否改用 NSCollectionView。当前不引入浏览器运行时或另一套卡库。

```text
Power.log / Decks.log / Arena.log → 解析器 → GameSnapshot → 牌表补全
                                                        ↓
窗口 OCR → 模式 + 段位确认 → AppModel → 展示数据 → 两个 TrackerPanelView
                                        ↑                ↓
                              本局分区与偏好         卡行 / 详情 / 浮窗
```

| 层 | 职责 | 约束 |
|---|---|---|
| StoneDeckCore | 实体、回合、牌库计数、抽牌数学、分区筛选规则 | 无 AppKit 窗口依赖。不能从未公开的对手手牌推断具体卡名 |
| 展示层 | 从同一快照构造有序分区、过滤、费用桶、概率标签 | 同一张实体计一次。筛选不能改变牌库分母、实际张数和历史 |
| SwiftUI | 每侧独立选择、折叠、滚动和紧凑布局 | 切换页面清悬停，折叠按局保存，换局重置。预览渲染不改用户偏好 |
| AppKit | 屏幕坐标、拖动、点击穿透、大小限制、窗口层级 | 保持顶边，新功能不抢游戏焦点。不在定时器里反复创建窗口 |
| 本地存储 | 左右布局偏好与战绩、OCR 缓存分开 | 版本更新不迁移账户、不清空历史、不重置 TCC |

### 状态转换

| 事件 | 必须执行 | 不得发生 |
|---|---|---|
| 标准切狂野、竞技场切编辑器 | 切换模式证据并取消旧候选，清旧卡牌提示 | 把职业胜场或奖励读为段位、混用星数 |
| 选牌进入换牌 | 根据本局标识重置交互，手牌优先，保留同天梯新近确认值 | 旧折叠状态挡住起手，未确认星数沿用 |
| 抽牌、洗入、沉底、生成、回手 | 按实体重建计数，更新分区和抽牌条件 | 同一张牌在生成区和底牌区同时计数 |
| 窄窗或切页 | 标题与工具保留，卡名优先，详情收回 | 内容越过可见区域，清掉另一侧状态 |
| 重连、末局、日志截断 | 同一局保留可证实内容，结束关闭抽牌估算 | 重复写战绩，展示已过期预测 |

## 3. v2.2.0 首批开发包

| 编号 | 开发项 | 交互与验收 |
|---|---|---|
| T01 P0 | 左右独立精简视图 | 标题按钮在完整、精简之间切换。精简保留职业、生命护甲、手牌、牌库、场攻、奥秘和已确认分数。可恢复原布局。200pt 宽不裁掉数字 |
| T02 P0 | 分区状态 | 点击分区名切换，切换标签后仍记住各自状态。费用筛选有结果时能展开查看。进入新局复位 |
| T03 P0 | 来源拆分 | 我方已知生成牌独立显示，牌库底优先于生成区。费用柱、关联高亮与筛选包含生成牌，未揭示洗入只显示数量 |
| T04 P0 | 抽牌概率 | 我方“牌库”可切换未来 1、2、3 抽与关闭。只在构成可解释时展示百分比，空库显示疲劳，数据冲突时明确原因。此项是本地增强 |
| T05 P0 | 关联牌比较 | 在悬停详情中可切换卡图和列表。保留来源、模式过滤、返回、离线名与费用。大集合限制同时载入的卡图 |
| T13 P0 | 按名称搜索 | 两侧独立。点击放大镜后输入已知牌名，支持与牌库费用叠加。查询结果可独立折叠，关闭后还原。换局或回到选牌页清空输入 |
| R01 P0 | 单实例交付 | 固定 /Applications/stonedeck.app，应用名 stonedeck。校验签名、版本、资源、运行进程。替换失败能还原。成功后不残留构建和解压的 .app |

### 视觉规范与交互预算

参考样式中普通行 26 CSS px、费用块宽 30 CSS px、分区标题与控制栏 30 CSS px（源码核对见 §8；设计手册把行高/费用块标反为 30/26，以源码为准）。macOS 用逻辑点布局，Retina 按系统缩放。v2.2.1 起面板 256pt 宽（与 Firestone `decktracker-overlay` :host 一致），保留 200pt 窄窗样本；卡行 26pt、行间 2pt 间隙、无分隔线。完整布局保留战绩、法力与计数器，精简布局优先释放垂直空间。深蓝底、暖金选中、浅蓝数据、绿色本回合新增、红色危险。交互必须有文本或图标，避免只靠颜色。超长卡名悬停可读，隐藏面板及切换标签时提示清理。

### 数据契约

普通抽取按不放回抽样计算。总数 N、目标张数 K、预计抽数 D，至少一次命中的概率为 1 − ∏(1 − K/(N−i))，i 从 0 到 min(D,N)−1；剩余全为目标时直接返回 1。按卡牌 ID 合并份数，包括已知生成牌。展示按当前牌表估算，默认牌序随机，抽取期间无洗牌、定向检索或额外效果。费用筛选仅隐藏行。已知底牌、未知牌或计数不闭合时采取保守降级，不输出伪精确数值。例：20 张含 2 张，1 抽 10%，2 抽约 19.47%，3 抽约 28.42%。

## 4. 后续迭代与依赖

| 阶段 | 模块及负责人入口 | 前置与边界 | 可验收结果 |
|---|---|---|---|
| 2.2.x P0 | T06 手牌定位，T07 棋盘定位。WindowControllers、GameSnapshot | 先取得游戏内容矩形，排除标题栏与黑边。按显示器转换点与像素。无可靠位置时退回侧栏 | 手牌 1/5/10、场面 1/4/7、全屏/窗口/跨屏测试；拖动和游戏点选不被拦截 |
| 2.2.x P1 | T08 可选独立计时与双方计数器、奥秘候选 | 同一时钟、同一计数源，支持隐藏、复位和逐项排除撤销 | 日志重放、换边、跨午夜、多个奥秘同时存在时互不干扰 |
| 2.3 P1 | T09 客户端总览、卡组版本、对阵矩阵、单卡起手、回放时间轴、设置 | 优先本机已结束且结果明确的对局。按模式、版本、日期切分；分母为该卡起手出现且决策已知的对局。样本不足展示样本量 | 详情到对局列表再到回放能追溯。局内和控制台共享统计口径 |
| 2.3 P1 | T10 竞技场选牌与重选 | 选牌选项、弃牌、最终套牌、断线重连分开建模。全服评分需要获准的数据源 | 连续两轮重选不重复计牌，复连只恢复当前轮，胜负和个人积分分栏 |
| 2.4 P2 | T11 战棋英雄、随从池、对手上次阵容、评分趋势 | 单排双排分开键，未知队列暂存，阵容标最后观察回合。补丁数据须可追溯 | 不跨队列覆盖。能从时间轴定位一条评分变化，缺数据留空 |
| 研究 P2 | T12 战棋战斗模拟、全服胜率 | 随从规则按补丁维护。模拟依赖完整场面、效果顺序、随机种子与独立校验样本。外部数据须记录来源与刷新时间 | 用固定种子回放，从确定性战斗开始。遇到未实现机制不报告预测 |

## 5. 验证和发布

1. 每次先运行 `swift build --disable-sandbox` 与 `.build/debug/StoneDeckSelfTest`。可设置 STONEDECK_TRACE_FIXTURE 读取本机脱敏或私有日志，分别记录比较、跳过、差异数。段位两份图由 STONEDECK_LOBBY_IMAGE 和 STONEDECK_RANK_IMAGE 指定，禁止提交样本。
2. 用 `--snapshot` 导出双侧、窄窗、换牌、结算、手牌、费用筛选、概率、关联牌图。逐项检查标题遮挡、数字截断、滚动、无图占位。静态图不能替代点击、全屏与多屏测试。
3. 在签名应用上运行 `--rune-smoke` 与 `--demo-smoke 10`。验证归档解压、应用标识、签名要求和版本。升级只停止记牌器，不停止炉石。若旧应用被占用或签名不匹配，停止替换并保留原件。
4. 发布前检查 git 差异清单。只推送自写源码、测试、文档与脚本。固定 main 提交与版本标签，Release 上传安装用的同一 ZIP，核对远端 SHA-256。禁止推送战绩、日志、签名材料、个人截图和参考产品文件。

## 6. 资料核验

四个 ZIP 均通过 CRC 检查。下列 SHA-256 前 16 位仅用于区分本次输入。校验和只能确认文件的一致性。对产品功能的判断还要看公开页面、具体源码版本与可复现的交互。

| 材料 | 核验发现 | 采纳范围 |
|---|---|---|
| UI 全套界面图 `d467593c6bc3c990` | 23 组，共 137 PNG、8 JPG、4 MP4。018 与 031 内容一致，按字节去重为 148 项。“149 张截图”和“148 个文件”都不能直接当作截图数 | 作为历史布局证据，不能据此认定当前版本、收费级别或所有界面均已覆盖 |
| 记牌器 UX 补全原型 `b8db9689faa6066f` | 出牌记录和奥秘场景为模拟。recomputeSecrets 把人工权重归一化，没有对局样本可供校准 | 借用搜索与折叠的操作方式。保留本地证据及手动排除，不显示模拟奥秘概率 |
| 设计系统还原手册 `0cd5ac43dca6fd60` | [卡行样式](https://github.com/Zero-to-Heroes/firestone/blob/0a30f066eb77a417637d95cec86444456f607ba1/libs/legacy/feature-shell/src/lib/css/component/decktracker/overlay/deck-card.component.scss)中普通行高 26 CSS px、费用区宽 30 CSS px，手册标注为 30 和 26 | 参考深蓝背景与金色高亮。按 macOS 可用高度和中文可读性确定行高 |
| 仓库审查与安全审计 `39bd567534c8f18d` | 公开仓库可核对版本和目录。所附 OSV 汇总将不同统计单位相除 | 仅记录离线复算结果，不据此判定当前 Firestone 或 stonedeck 有可利用的安全问题 |

**媒体来源。** 在[官方功能页](https://github.com/Zero-to-Heroes/firestone/wiki/Firestone-features)等页面找到全部 149 个文件名所用的短标识。标识匹配只能用来定位。记牌器分组 000–018 共 19 个文件经完整下载比对，均和对应公开原件字节一致。019 只有旧签名地址，未核实。其他分组未逐个做全文件比对。功能页注明最后更新于 2025-05-28，支持核对手牌信息、计时、关联卡池与计数器等功能。[旧会员页](https://github.com/Zero-to-Heroes/firestone/wiki/Premium-features)已注明停用，不据此判定当前权益。

**颜色。** 用 sRGB 相对亮度计算纯色背景 #07081F 上的对比度。#FFB948 为 11.55∶1，#23D847 为 10.33∶1，#BFC1C4 为 10.94∶1。#5B628D 和 #6D3E92 仅为 3.36∶1、2.59∶1，不用于小号正文。透明面板与卡图叠加需在游戏画面复测。

**仓库与审计。** 固定到 [0a30f06](https://github.com/Zero-to-Heroes/firestone/tree/0a30f066eb77a417637d95cec86444456f607ba1)，[package.json](https://github.com/Zero-to-Heroes/firestone/blob/0a30f066eb77a417637d95cec86444456f607ba1/package.json) 标示 16.12.8。树中有 2,665 个 TypeScript 文件、735 个 SCSS 文件。GitHub 未识别仓库授权协议，不能据此推定可分发代码与资源。按[锁文件](https://github.com/Zero-to-Heroes/firestone/blob/0a30f066eb77a417637d95cec86444456f607ba1/package-lock.json)中有版本的 node_modules 路径统计，所附离线 OSV 数据命中 289/3,557，约 8.13%。按路径提取包名并按包名与版本去重，命中 142/2,776，约 5.12%。原报告 142/3,557 混用了两种单位。去重得到 418 个公告标识，含开发依赖，未重扫最新数据库、归并公告别名或验证运行时可达性。

## 7. v2.2.0 验收记录

- 普通自测和指定本地三类真实日志的自测均通过 80/80 组、4,817 条断言。真实日志分批重放比较 103 项，差异 0，跳过 2。测试含人为插入的开局前残片。期望摘要由同一版解析器独立生成，此项验证重放一致性，不能独立证明游戏读数准确。
- 发行包通过三种符文资源解码、10 秒演示和 ZIP 完整性检查。生成 77 张预览，抽查双侧精简、窄窗对手栏、搜索、概率与狂野衍生卡图。示例牌库 20 张，搜“银”余 7 张匹配项，2 张同 ID 牌未来三抽仍显示 28.4%。
- 使用 macOS 解压并执行包内安装命令。原 2.1.6 覆盖至 2.2.0，签名要求匹配，启动后 1 个进程，解压副本已移入废纸篓。安装器先校验和试运行，再在同一卷暂存旧包。若替换后启动检查失败则尝试还原。尚未注入断电、权限变化等故障。
- 后续实测优先验证输入中文和 Esc 后的游戏焦点、全屏与跨屏拖动、战斗中快速切换卡图、不同缩放下手牌定位。对局内搜索与概率无需额外屏幕授权。本版没有改变段位、竞技场积分或战棋评分识别算法。

## 8. v2.2.1 记牌器 UI 对齐（逐项审查记录）

依据：用户提供的 UI 全套图库（001/002/007/008/013 等）、设计系统还原手册，以及 Firestone 公开仓库固定提交 `0a30f06` 的实际源码。颜色与尺寸以源码 CSS 为准，截图用于核对真实观感。

### 8.1 与参考材料的差异结论

| 项 | 手册 / 原型说法 | Firestone 源码实际 | 处理 |
| --- | --- | --- | --- |
| 卡行高度 | 组件规格 30px | `deck-card.component.scss` `.deck-card { height: 26px }` | 以源码为准：26pt |
| 费用块宽度 | 26px | `.mana-cost { width: 30px; height: 100% }` | 以源码为准：30pt |
| 面板宽度 | tokens `panel-w: 320px` | `decktracker-overlay.component.scss` `:host { width: 256px }` | 以源码为准：256pt |
| 面板底色 | 多档表面色 + 渐变建议 | `.backdrop { background: #07081f; opacity: 0.7 }`，直角 + `drop-shadow(0 0 5px rgba(0,0,0,.75))` | 直角、#07081f 72%、外投影 |
| 行 hover | 任意高亮 | `.deck-card:hover { transform: scale(1.1) }`；关联牌整行覆盖 `rgba(255,185,72,.4)` | 关联牌用 40% 金色整行覆盖；hover 保留左侧金线 |
| 奥秘概率 | 原型 `recomputeSecrets` 归一化权重 | 无此逻辑（原型为模拟数据） | 不显示模拟概率，保留本地证据 + 手动排除 |
| 审计报告 OSV 比例 | 142/3557（4.0%） | 路径 289/3557、按包名版本去重 142/2776 | 不据此判断漏洞，本地不引入同类 JS 依赖 |

### 8.2 逐项对齐清单

| 部位 | Firestone 依据 | 本地实现 |
| --- | --- | --- |
| 顶部控制栏 | `decktracker-control-bar.component.scss`：30px、`background:#07081f`；`.logo` margin-left 10、图标 `var(--color-1)`；controls 靠右，按钮 30×30，图标 #9fb6d7，hover 背景 #303352；关闭键 hover 反色（#9fb6d7 底 + #101530 图标） | `TrackerTitleBar.controlBar`：30pt；火焰 + 衬线应用名；ladybug（打开主界面 › 工具 › 开发者诊断）/ 齿轮（打开主界面 › 工具 › 记牌器悬浮窗设置）/ —（精简·恢复，激活金色）/ ×（关闭，hover 反色），全部 30×30 |
| 牌组名格 | `decktracker-deck-name.component.scss`：height 30、`border:1px solid #9fb6d7`、`background:#07081f`、padding-left 3 / right 10、Sumana 14 #9fb6d7、省略号、复制图标 margin-left 7 | `deckNameCell`：30pt、1px #9fb6d7 边框、#07081f 底、衬线 14 #9fb6d7、右端复制卡组代码；我方显示识别到的我方身份（BattleTag → 账号 ID → 卡组名，v2.2.4 起），对手侧显示对手名（无名为职业） |
| 手牌 / 牌库计数 | `decktracker-cards-recap.component.scss`：`.cards-recap` 120px；`.recap` 60×30、1px #9fb6d7、#1f2142 底、padding 2；`.icon` 30px 居中；`.count` 24×24、#07081f 底、#9fb6d7、Sumana bold 13 | `recapCell`：60×30、#1f2142 底、1px 边框、30pt 图标区 + 24×24 #07081f 数字格（衬线粗体 13） |
| 信息行（本地扩展） | `decktracker-winrate-recap.component.scss`：`.recap` 60×30、1px #9fb6d7 | `infoRow`：阵营格 + 计时格（点击展开双方累计，保留 v2.1.6）+ 模式/回合文本；精简模式下隐藏 |
| 分区标题 | `deck-zone.component.scss`：`.zone-name-container` 30px、#07081f；`.zone-name` Sumana 15 #9fb6d7 居中「名称 (数量)」；`.collapse-caret` 12×6、margin-right 8；展开向下，收起 `scaleY(-1)` | `TrackerSectionView`：30pt、#07081f、居中衬线 15「名称 (数量)」、右侧箭头旋转 ±90° |
| 行间距 | `deck-zone.component.scss` `.card-list li:not(:last-child){margin-bottom:2px}` | `TrackerRowsListView`：VStack spacing 2，移除 1pt 分隔线 |
| 卡牌行 | `deck-card.component.scss`：`.deck-card` 26px、overflow hidden、hover scale 1.1；`.mana-cost` 30px 宽全高、#303352 底、Sumana bold 16 #9fb6d7；`.color-mana-cost` 普通 #bfc1c4（字 #07081f）/ 稀有 #357ee3 / 史诗 #6d3e92 / 传说 #ae7014；`.linked-card-overlay` rgba(255,185,72,.4) | `TrackerRowView` + `TrackerCostTile`：26pt 行、30pt 直角费用块按稀有度着色、卡名衬线 14pt #d9c3ab、右侧渐隐卡图、关联牌 40% 金色整行覆盖 |
| 数量 / 传说徽章 | `.number-of-copies, .legendary-symbol { width:23px; height:23px; background:#131010; border:1px solid #9fb6d7 }` + `.inner-border` 1px #9fb6d7；数字 Sumana bold 15 #9fb6d7 | `TrackerCountBadge` / `TrackerStarBadge`：23×23、#131010 底、外框 + 内框双 1px #9fb6d7；传说单张显示金色星标 |
| 行内标记 | `.icon-symbol` 同款深底 + 1px 边框 | `TrackerMiniBadge` / 入场顺序圆徽章统一为深底 #131010 + 1px #9fb6d7 |
| 颜色 token | `decktracker-theme.scss`：--color-1 #9fb6d7、-2 #767faf、-3 #5a5f87、-4 #303352、-5 #1f2142、-6 #101530、-7 #07081f；--default-text-color #d9c3ab；--default-title-color #ffb948；wins #61ff47、losses #ff4747 | `TrackerTheme` 全量替换；记牌器相关视图不再使用旧渐变与白色描边 |

### 8.3 验证

- `swift build --disable-sandbox` 通过；`.build/debug/StoneDeckSelfTest` 80/80 组、4,814 条断言通过（未改解析/统计逻辑）。
- `--snapshot` 重新导出双侧完整 / 精简 / 窄窗 200pt / 换牌 / 结算 / 搜索 / 概率 / 卡组详情，抽查顶部按钮、标题格对齐、费用块稀有度配色、徽章双框与窄窗截断。
- 宽 256pt 与 Firestone 一致；200pt 窄窗仍完整显示四按钮，信息行在窄窗自动收紧（不含被截断的「行动中」文案，行动方由控制栏底部金线 + 金色回合文案表示）。

### 8.4 v2.2.2：控制栏 bug / 齿轮映射修正

用户指出 v2.2.1 的 bug 与齿轮两处映射不对。复核 Firestone 源码：

| 按钮 | Firestone 实际行为 | v2.2.1 误映射 | v2.2.2 修正 |
| --- | --- | --- | --- |
| `control-bug` | `showBugForm()`：`settingsController.selectNodeFromOutside('general-bug')` + 恢复并置前设置窗口 → 打开设置里的**问题反馈表单页** | 直接执行本机「标记当前错误」（`Diagnostics.shared.mark()`） | 打开主界面 › 工具 › 开发者诊断卡（`DiagnosticsCard`，标记/回归/导出诊断包都在其中；不再误触标记） |
| `control-settings` | `showSettings()`：`showSettingsWindow()`；记牌器控制栏传入 `settingsApp='decktracker'`、`settingsSection='your-deck' / 'opponent-deck'` → 打开**设置窗口** | 仅打开主界面，停在默认的「构筑模式」页 | 打开主界面并自动切到「工具」页，滚动定位「记牌器悬浮窗」设置卡（`OverlayControlCard`） |

实现：`AppModel.requestDashboardTool(_:)`（`DashboardToolRequest { id, focus }`）+ `DashboardView.consumeToolRequest`（切 `.tools`、插入 `visitedSections`、延迟 0.08s `scrollTo` 卡片 id `tools-diagnostics` / `tools-overlay`）；通知拆为 `.openTrackerDiagnostics` / `.openTrackerSettings`，`AppDelegate` 监听后先登记请求再 `dashboardController.show()`。自测 80/80 组、4,814 条断言通过。

### 8.5 v2.2.3：标题行缝隙与最小化按钮修正

用户反馈左右仍不完全一致（标题行三个框之间有缝隙、缺最小化按钮）。复核 Firestone 源码与截图尺寸后修正：

| 项 | Firestone 依据 | v2.2.2 现状 | v2.2.3 修正 |
| --- | --- | --- | --- |
| 标题行框间距 | `decktracker-title-bar.scss`：`.title-bar { display:flex }` 无 gap；`decktracker-deck-name` + `decktracker-cards-recap`（120px = 2×60）紧邻 | `HStack(spacing: 1)` + 每格 1pt 内描边，接缝出现 1pt 深色空隙 | `HStack(spacing: 0)`，相邻 1px 边框相贴成 2px 亮色接缝（截图实测 Firestone 接缝约 10px @4.54x ≈ 2 CSS px） |
| 最小化按钮 | `decktracker-control-bar.component.ts`：`.controls` 恒为 `control-bug` → `control-settings` → `button(minimize)` → `control-close` | `if model.snapshot != nil && !isShowingDeckPreview` 才显示 | 始终显示，精简状态高亮金色 |
| 计数格内边距 | `.recap { width:60; height:30; border:1px; padding:2px; background:var(--color-5) }`（全局 `box-sizing: border-box`） | 图标高 26、外框 30，内容区高度不齐 | 内容区 54×24 居中（边界 1 边框 + 2 内边距），`.count` 24×24 `--color-7` 底；图标 18pt |
| 牌组名格 | `.deck-name { height:30; border:1px; background:var(--color-7); padding-left:3; padding-right:10 }`；`copy-deckstring { margin-left:7 }` 恒显 | padding-right 2；预览/无对局隐藏复制按钮 | padding-right 10；复制按钮 margin-left 7 且常显 |
| 控制栏底线 | `.control-bar { background:#07081f }`，无分隔线 | 非行动时也画 1pt `--window-outline-color` 通栏线 | 移除；仅行动方本地高亮保留 2pt 金色底线 |
| 图标 | `controls.scss` 按钮 30×30；截图实测 bug ≈ 15×16.5、齿轮 ≈ 15、最小化 ≈ 12×2.4、关闭 ≈ 10.5 | SF minus 较短、bug 为线框 | bug `ladybug.fill` 15.5、齿轮 15、最小化 12×2.4 矩形、关闭 xmark 12.5 |
| 品牌区 | `decktracker_logo.svg`：73×20、margin-left 10；实测火焰约 15×20、文字行高约 14–15 | 火焰 14pt + 应用名 14pt | 火焰 18pt + 衬线 15pt、间距 7、左缩进 10 |

验证：`swift build` 通过，自测 80/80 组、4,814 条断言通过；重导快照核对完整 / 精简 / 选牌预览三种状态：三框紧贴无深色缝、四个按钮齐全、预览模式同样显示最小化与复制按钮。

### 8.6 v2.2.4：标题栏身份格显示识别到的我方 ID

用户指出标题栏最左格（此前显示卡组名「古神之血」）应为识别到的我方 ID。

| 项 | 实现 |
| --- | --- |
| 身份取值 | `PlayerSnapshot.trackerIdentity`（Core）：真实 BattleTag（过滤 `你` / `对手` / `UNKNOWN…`）→ `ID <accountLo/Hi>` → nil；`realName(from:)` 抽出供对手侧与持久化共用 |
| 我方标题格 | `TrackerTitleBar.deckNameText`：对局中 `snapshot.local.trackerIdentity` → 持久化的 `model.storedLocalIdentity`（`localPlayerName` + 原有 `localAccountHi/Lo`，`AppModel.learnLocalAccountIfReliable` 在身份来源可靠时一并写入 UserDefaults）→ 选牌预览卡组名 → `deckTitle` |
| 对手标题格 | 保持对手 BattleTag；改用 `realName(from:)` 避免显示 `UNKNOWN HUMAN PLAYER`，无名时「职业 · 对手」 |
| 长 ID 适配 | 身份格 `Text` 加 `minimumScaleFactor(0.6)`：如「山有木丨木有丶枝#5277」「无聊的法师#5150」先整体缩小字体，不先省略掉 `#编号` |
| 悬停提示 | `deckNameHelp`：完整身份 / 账号 ID / 当前卡组名；复制按钮仍复制卡组代码 |
| 测试 | CoreChecks 增加 `trackerIdentity` 断言（有 BattleTag、占位名+账号、`UNKNOWN HUMAN PLAYER`、全空），共 80 组 / 4,820 条断言 |

验证：编译通过；自测 80/80 组、4,820 断言通过；快照中我方标题栏显示演示玩家名「余烬旅人」，对手侧显示「霜语者」。

### 8.7 v2.2.4 追加修正（框线 / 最小化 / 待机行 / 衍生传说 / 胜率）

| 项 | 问题 | 修正 |
| --- | --- | --- |
| 框线均匀 | 各格独立描边，接缝叠成 2px，外框 1px，视觉有粗有细 | 标题行 + 信息行外层统一 1pt 外框，内部只用 1pt 分隔线；去掉所有逐格 strokeBorder |
| 控制栏黄线 | 行动方金色底线为本地多余元素 | 删除（`acting` 只保留信息行金色文案） |
| 最小化映射 | 之前把最小化映射成「精简模式」，与 Firestone 不符 | 改为收起为 Firestone 同款 80×80 火焰小图标（我方贴右上 / 对手贴左上，点击恢复原尺寸与贴边）；清理旧 `compactPanelsV1`；窗口控制器单独处理小图标尺寸与位置记忆 |
| 待机/结束/选牌行 | 无对局时仍显示标题行 + 信息行，且预览时会带出上一局残留的手牌/牌库数字 | `showHeaderRows` 仅在 `phase != .ended` 且非预览时显示两行；结束/等待/选牌预览只留控制栏 |
| 身份格显示 | 长对手 ID 如「瘦长的法师#59633」被省略成 `#596…` | Text 改为 `.frame(maxWidth:.infinity, alignment:.leading)` + `.layoutPriority(1)` + `minimumScaleFactor(0.5)`，优先完整缩放显示 |
| 衍生传说黄星 | `TIME_020t1` 塞纳留斯之斧 rarity 为空但游戏内为传说 → 没有黄星 | `CardDB.effectiveRarity(for:)`：rarity 缺失且 `elite == true` 时返回 LEGENDARY，星标与费用块配色都走有效稀有度 |
| 胜率消失 | 旧版最小化写入了 `compactPanels` 导致局内隐藏「套牌胜率」；记录模式停在狂野导致标准卡组客户端胜率为空 | 启动清理 `compactPanelsV1`；新天梯开局时自动把标准/狂野记录模式同步为本局模式 |

验证：自测 80/80 组、4,825 条断言通过；快照确认：标题/信息行单线均匀、结束/待机只留控制栏、换牌阶段仍显示两行、最小化小图标 80×80 正常渲染。

### 8.8 v2.2.5 全局效果面板照搬 Firestone grouped-counters

> 注：用户要求全局效果「先改回之前的版本」，v2.2.6 已回退本节改动，恢复 v2.2.4 的列表式面板；以下记录仅作历史留存。

依据：用户提供的 UI 图库 `In_game_deck_tracker_and_overlays/011_e32f2946.png`（「You can also decide to regroup all counters into a single compact widget」）与 Firestone 仓库固定提交 `0a30f06` 的 `libs/app/view/src/lib/counters/` 源码（`grouped-counters.component.scss`、`grouped-counters-side.component.scss`、`grouped-counters-element.component.scss`、`grouped-counters.component.ts`）。

| 部位 | Firestone 源码 / 截图 | 本地实现 |
| --- | --- | --- |
| 面板 | `.grouped-counters { min-width:220px; color:var(--color-2); background:var(--color-7); border-radius:10px }` | `GlobalEffectsPanelView`：`#07081f` 底、圆角 10、最小宽 220（默认 300）、无描边/无渐变 |
| 标题栏 | `.header { height:30px; margin-bottom:5px; justify-content:center }`；右侧 `.minimize-container` 正方形、hover `background:var(--color-2)` 且图标变 `--color-7`；折叠时箭头 `rotate(180deg)` | 30pt 高居中「全局效果」（15pt `#767faf`）+ 右侧 30×30 折叠按钮（`chevron.down`，hover 反色，折叠旋转 180°，底部留 5pt 间隔） |
| 两列布局 | `.content { grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px }` | `HStack(alignment:.top, spacing:10)` 左右等宽两列 |
| 侧栏标题 | `.grouped-counters-side .header { height:25px; margin-bottom:5px }`；`.player .header { color:#61ff47 }`、`.opponent .header { color:#ff4747 }` | 「我方」绿 / 「对手」红，15pt medium，高 25pt + 下间距 5pt |
| 计数器行 | `.grouped-counters-element { height:100%; border-radius:10px; padding-right:5px; background:#2c891d69(player)/#ff474769(opponent); color:white }`，`.counters { gap:5px; padding-bottom:6px }`，玩家侧 `padding-left:6` / 对手侧 `padding-right:6` | 行高 40pt、圆角 10、半透明绿/红底、右内边距 5、行距 5、底内边距 6、外侧 6pt 缩进；`.value` 白色 14pt semibold 居中 |
| 图标 | `.icon { aspect-ratio:1; margin-right:10px }`，`img { clip-path: circle(28% at 50% 50%); transform: scale(1.5) }` | 40×40 圆形卡图（`CardArtThumb` 居中裁圆）+ 10pt 间距；离线/未缓存时圆形深底 + 类别图标；加载卡图后右下角 14pt 类别徽标（本地面板类别多于 Firestone 计数器） |
| 数据映射 | 原版计数器只有 `icon + value`，按 player/opponent 两列 | `GlobalEffectsCounterBuilder` 把对战开始、光环/持续、撕牌、爆牌、疲劳、复制、牌库洗入按归属侧摊平成行；数值列显示卡名 /「疲劳 N」/「洗入 +N」等短文本；完整类别、目标、说明与来源在悬停提示 |
| 窗口高度 | 组件高度随内容（视频/截图为约 220×160 级别紧凑面板） | `GlobalEffectsPanelMetrics.naturalHeight(for:)` = 标题 30 + 5 + 侧栏标题 25 + 5 + 行列表 + 6，控制器未手动拖拽时自动贴合并保持顶边不动；手动拖过后记住用户高度（`globalEffectsPanelUserSized`）；最小高度 90，折叠高 30 |
| 快捷关闭 | grouped-counters 只有折叠箭头，无关闭 × | 移除面板内 ×，保留折叠箭头；隐藏/显示仍由主界面开关与菜单栏项控制 |
| 空态 | Firestone 无计数器时隐藏整个 widget | 保留紧凑空态：「等待对局开始…」/「本局暂无全局影响」+ 一行范围说明（避免开关打开却看不到面板） |

验证：`swift build` 通过；自测 80/80 组、4,825 条断言通过；重导 `global_effects.png`（300×336pt @2x，6 行我方 / 1 行对手）确认两列配色、40pt 行高、圆形卡图、标题与折叠箭头外观与图库 011 一致。

### 8.9 v2.2.6：亮星识别 / 洗入牌库计数 / 全局效果回退

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 铂金 2 两颗星未识别 | 选牌页 OCR 回退里 `RankStarRecognizer` 把搜索区内所有符合尺寸的亮金色连通域都当星统计，大厅的金色边框/文字会让计数 >3 直接返回 nil；且数字高度门槛 0.04（相对 0.48H 裁剪）偏高，大厅徽章偏小时整条被跳过 | `RankStarRecognizer.countFilledStars` 改为同行聚类：搜索区扩为数字上方 1.4～5.2 个数字高度、左右 ±3.2；金色连通域按相对数字高度的星形尺寸过滤后按中心高度聚类（±0.38 dH），每簇取靠近数字中心的 1～3 颗且重心在 ±1.6 dH 内、星距合理；完全无金色元素返回 0，有金色元素但无星形簇返回 nil（不误写 0 星）。`DeckSelectionWatcher` 回退路径改为围绕数字框裁局部图（上 5.4 / 左右 3.0 / 下 1.4 个数字高）后再做亮星与联赛颜色判定，字号门槛降到 0.022 |
| 对局中段位有、星数没有 | 对局内左下角徽章画面本身不显示星星；`captureGameRankIfNeeded` 开局把 `currentGameRankStars = fresh?.stars`，大厅这一帧没读出星数就成 nil，即使段位簿里已有星数也不显示 | 改为 `fresh?.stars ?? ladder.flatMap { rankStarsByLadder[$0.rawValue] }`，开局沿用该天梯最近一次识别的星数 |
| 洗入的传送门不计入牌库 | `generatedInDeck`（非初始且仍在牌库的牌）被单独放在「生成与洗入」分区，`牌库中` 数量 = `deckCount - bottomTotal - generatedCount`，列表也不含它 | `localSections` 把 `generatedInDeck` 行并入 `deck` 分区（保留「生成」角标），`牌库中` 数量改为 `local.deckCount - bottomTotal`；移除单独的 `deck-generated` 分区；新增快照 `overlay_deck_inserted`（4 张初始牌 + 第三道阿古斯传送门）确认显示「牌库中 (5)」且传送门在列表内 |
| 全局效果面板 | 用户要求先改回之前的版本 | `EffectsPanelView.swift`、`WindowControllers.swift`、`SnapshotRenderer.swift` 与 `docs/screenshots/global_effects.png` 回退到 v2.2.4（列表式面板、旧窗口尺寸逻辑），§8.8 标注已回退 |

验证：`swift build` 通过；自测 80/80 组、4,827 条断言通过（新增装饰噪点/仅装饰返回 nil 用例）；快照 `overlay_deck_inserted.png` 显示「牌库中 (5)」且传送门带「生成」角标；`global_effects.png` 恢复 300×380 旧版列表布局。

### 8.10 v2.2.7：段位识别修复与标题格复制 ID

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 对局内段位识别失败（真实窗口截图数字「1」） | `matchArtwork` 阈值 0.68，而真实左下角徽章窄字形「1」与内置模板相关度 0.636（top-1 仍领先 0.135）被拒；回退的字体模板只有 0.504/0.583，低于 0.60 | artwork 阈值 0.68→0.58、gap 仍 ≥0.075；`recognize` 对每个字形同时算 `matchArtwork` 与 `classifyComponent` 取分数更高者（圆体「1」不会被 artwork 的「4」抢走） |
| 实际钻石 10 被显示成铂金 10 | 真实钻石徽章数字两侧翼片是青蓝金属（hue 206.25 / sat 0.497 / val 0.518），旧 `classifyLeague` 只有 hue 235–326 的蓝紫才判钻石，其余落空回退 platinum 0.45；选牌页 OCR 回退在颜色低置信时沿用旧联赛（铂金）+ OCR 的 10 写成 `platinum:10` | 新增 `hue 178–250 && sat ≥0.32 → diamond 0.80`（低饱和青灰仍归 silver）；真实徽章合成窗口复测得 `diamond:10`（digit 0.662 / league 0.80） |
| 双位「10」与字体模板 | 配对边距取 `min(1, 0)`，衬线「1」边距仅 0.019～0.043 被 0.03 门槛拒；字体模板仅无衬线 Arial 粗体 | 最终边距门槛 0.03→0.015（单字仍在 `bestDigit` / `matchArtwork` 内要求 0.03 / 0.075）；`bestDigit` 合并无衬线与 Cochin-Bold 衬线两套模板逐数字取最高分 |
| 选牌页大厅读不到段位（ladder_rank 未形成候选） | 16:9 窗口模式下右侧套牌栏徽章位置/字号与竖屏样本不同 | `recognizeLobby` 搜索区 x 0.60–0.78 / y 0.18–0.30 → x 0.56–0.88 / y 0.10–0.36，字高 1.9%–3.4% → 1.3%–4.0%；`RankMedalWatcher` / `DeckSelectionWatcher` 门槛 0.60→0.55 |
| 标题格复制按钮复制的是卡组代码 | 按钮固定调用 `copyDeckstring()` | 新增 `titleCopyText` / `copyTitleIdentity()`：我方复制 `player?.trackerIdentity ?? storedLocalIdentity`，对手复制 `player?.trackerIdentity`；提示与对勾状态改为「复制我方 ID / 复制对手 ID」（未识别时不写入） |

验证：`swift build` 通过；自测 80/80 组、4,830 条断言通过（合成铂金 1–10 全覆盖、新增钻石 5/10 青蓝分类回归）；真实对局窗口截图复测 `platinum:1`（0.636/0.78）、`platinum:2`（0.752/0.78），真实钻石 10 徽章像素复测 `diamond:10`（0.662/0.80），大厅搜索区合成图 `diamond:10`。私人截图不入库。

### 8.11 v2.2.8：竞技场牌库补全修复 + 对手手牌/棋盘覆盖层

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 竞技场对局牌库全显示「未知卡牌」（交易牌/洗入牌进牌库后不识别） | 竞技场选牌得到的 30 张牌表（`arenaDraftDeck` / `lastArenaDeck`）没有接入牌库补全链路 `completionDeck`，而竞技场不点收藏卡组、`DeckDetector` 又检测不到竞技场牌表，导致 `importedDeck == nil`，未抽到的牌全走 `unknownDeckCount` | `completionDeck` 在 `raw.mode == .arena` 时优先返回 `arenaDraftDeck ?? lastArenaDeck`（经 `isCompatible` 校验职业/张数），再走 `completingUnknownDeck` 用牌表补全；天梯卡组检测链路不变 |
| T06 对手手牌入手回合未叠加到游戏画面 | 数据（`opponentSlots` 的 ZONE_POSITION / 入手回合）只在侧栏 `OpponentHandStrip` 里显示，没有 Firestone 式的「覆盖在对手卡背上方」定位 | 新增透明覆盖层窗口 `BoardHandOverlayController`（`ignoresMouseEvents`、`CGWindowList` 跟踪炉石窗口 frame、非炉石前台自动隐藏）+ `BoardHandOverlayView`，按 Firestone `buildHandAdjustment` 1–12 张手写偏移表（positionLeft/Top，单位 0.2 vw）把入手回合号（起手 M / 回合数字）排成弧形；已知牌金色、本回合抽到绿色 |
| T07 随从入场顺序未叠加到随从上方 | `MinionInfo.playOrder` 只在侧栏行内序号徽章显示，未叠加到棋盘 | 同一覆盖层里，我方随从（下半区 ~0.80H）与对手随从（上半区 ~0.34H）按 `zonePosition` 排序后用排序 index 均分在中央区域，显示 `playOrder` 序号；无入场记录不显示 |

验证：`swift build` 通过；自测 80/80 组、4,830 条断言通过；快照 `overlay_board_hand.png`（1600×900）显示 4 个对手手牌圆形标记（M/3/4/6）+ 3 个随从方形序号（5/6/7，白银之手新兵无入场记录故不显示）。设置页「记牌器悬浮窗」新增「对手手牌入手回合标记」「棋盘随从入场顺序」两个开关。竞技场补全依赖诊断复现（`模式: arena`、`剩余牌` 为空、`竞技场预览` 有 30 张牌表）。

### 8.12 v2.2.9：战斗统计独立小部件（T08）

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 计时不可独立常显 | 双方行动时间只在点击标题格弹出的 popover（`CombatClockDetails`）里，不常显 | 新增 `CombatStatsPanelView` 的计时区块，双方累计行动时间（我方绿 / 对手橙红）+ 全局用时，每秒刷新，附双方时间占比条 |
| 计数器只有单条我方，无对手并列 | `TrackerCountersStrip` 只渲染 `snap.localCounters`/`localPeaks`，横向滚动 | 战斗统计小部件里我方/对手两列并排渲染 `localCounters` vs `opponentCounters`、`localPeaks` vs `opponentPeaks`，同一计数项按行对齐，缺项显示「—」 |
| 奥秘候选只在对手面板 log 标签里 | `secretCandidates` 只进侧栏「奥秘候选」分区 | 战斗统计小部件独立列出候选，点击复用 `manuallyExcludedSecretCardIDs` 手动排除/恢复，与主面板共享同一状态 |

验证：`swift build` 通过；自测 80/80 组、4,830 条断言通过；快照 `combat_stats.png`（300×380）显示计时（我方 0:00 / 全局 / 对手 0:00 + 占比条）、计数器（生命峰×2、疲劳我方+3/对手+2、尸体我方4、法强我方+2，共 6 项两列对齐）、奥秘候选（标准猎人 6 个：冰冻陷阱/压感陷阱/失时往生/捕鼠陷阱/爆炸陷阱/狙击）。设置页「记牌器悬浮窗」新增「战斗统计面板」开关；菜单栏新增「显示/隐藏战斗统计」。

### 8.13 v2.2.10：覆盖层标记位置校准（T06/T07）

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 对手手牌回合标记偏下（偏到卡背下方） | `opponentHandMarkers` 的 `centerY = 0.11`（11% 高），叠加 Firestone `positionTop`（正值向下，最多 34×0.2vw≈102px）后标记落到卡背下方 | 弃用 `FirestoneHandAdjustment` 手写偏移表；`centerY → 0.055`（卡背顶部），水平 30%–70% 扇形均分，中间卡背最高故中间标记最靠上、两侧略靠下（`arc²` 下移） |
| 我方随从序号严重偏下（跑到英雄头像区） | `boardOrderMarkers` 我方 `y = 0.80`（误用英雄头像位置） | 我方随从标记 `y → 0.55`（随从头顶）；对手 `0.34 → 0.33` |
| 随从序号整体偏左 | `boardX` 用 18%–82% 均分（左对齐），而炉石随从是居中对称排列 | `boardX` 改为居中对称：7 个槽位 33%–67%，N 个随从取连续 N 槽并整体居中（奇数个中间居中、偶数个对称两侧） |

验证：`swift build` 通过；自测 80/80 组、4,830 条断言通过；快照 `overlay_board_hand.png`（1600×900）显示 4 个对手手牌圆标在顶部 5%–7%（此前在 11%+ 偏下）、3 个我方随从序号在 56% 高度居中对称（此前在 80% 英雄区）。校准基于真实对局截图（炉石窗口 1512×892）实测的卡背/随从位置比例。

### 8.14 v2.2.11：竞技场选英雄误算入选牌修复

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 竞技场选牌时选择战士职业也被算入选牌（牌表第 1 张变成英雄卡 `HERO_01e`） | 真实日志顺序 `OnBegin`（choosingHero）→ `SetDraftMode - DRAFTING` → `Client chooses: 安海尔德 (HERO_01e)` → `OnChosen(): hero=`；原 `SetDraftMode - DRAFTING` 无条件把 phase 切到 drafting，导致选英雄的 `Client chooses` 被 `state.cards.append` | `SetDraftMode - DRAFTING` 改为仅 `state.heroCardID != nil` 时才切 drafting；`Client chooses` 增加 `!picked.hasPrefix("HERO_")` 过滤（双保险，即使 phase 状态异常也不会把英雄卡算进牌表） |

验证：`swift build` 通过；自测 81/81 组、4,837 条断言（新增 `arenaLogChoosingHeroNotCounted`）；真实 Arena.log（2026-12-19 06:39 这局 9613875906）复算：28 次 `Client chooses` 中 1 次为英雄 `HERO_01e`、27 次真实选牌，修复后英雄不再计入，最终 30 张牌表由 `OnChoicesAndContents` 完整列表对齐（`arena_decks.json` 三条记录均 30 张且无英雄卡）。

### 8.15 v2.2.12：对手手牌标记恢复 Firestone 偏移表 + 修正垂直单位

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 对手手牌回合号对位不准（反复校准仍偏） | v2.2.10 为「跨分辨率」删掉了 Firestone 手写 `buildHandAdjustment` 扇形偏移表，改用水平均分+弧线近似，且把垂直单位误当成 vw（窗口宽）；Firestone 源码明确 `cardPositionTop` 用 **vh**（窗口高），因游戏区域高度不随窗口缩放 | 恢复 `FirestoneHandAdjustment` 1–12 张表；水平 `0.2×positionLeft×vw + 中心 50%`、垂直 `0.2×positionTop×vh`（相对窗口顶部） |

验证：`swift build` 通过；自测 81/81 组、4,837 断言通过；快照 overlay_board_hand.png 中 4 个对手手牌标记在 31%–58% 宽、2%–5.8% 高（positionTop ×0.2 vh），贴合真实炉石对手手牌卡背扇形（30%–60% 宽、顶部）。Firestone 表 positionLeft 间距不等（-95/-52/-7/39），精确匹配卡背扇形而非均分。

### 8.16 v2.2.13：交易牌/洗入牌导致牌库补全整体失效的修复

| 问题 | 原因 | 修正 |
| --- | --- | --- |
| 竞技场牌库又显示「未知卡牌」（牌库 10 张全未知，`剩余` 字段空） | 交易牌（灶头厨师 VAC_337 可交易）回牌库时炉石 `HIDE_ENTITY` 旧 entity 并重建新 entity（entity ID 10→12→82），加上开局重连快照重建，导致牌库已揭示卡牌 CardID 丢失、`remainingDeck` 骤降为空；`completingUnknownDeck` 完整卡组要求 `sumExpected == unknownDeckCount`，交易/洗入/重连导致 ±几张偏差时整体放弃 | `DeckInference.completingUnknownDeck`：偏差 ≤3 张（符合交易/洗入特征）时降级填充 `fillTotal = min(sumExpected, unknownDeckCount)`，剩余卡位保持未知；偏差 >3 张仍严格拒绝（保留「错配卡组不硬套」保护，测试 `deckCompletionFillsHiddenDeckCards` 的火球术错配卡组偏差 4 仍拒绝） |

验证：`swift build` 通过；自测 81/81 组、4,837 条断言通过（`deckCompletionFillsHiddenDeckCards` 的错配卡组/40张卡组保护断言保留）。诊断复现：当前会话竞技场战士（HERO_01e，牌表 9613875906 就绪 30 张）牌库 10 张全未知，`剩余` 空，交易牌灶头厨师反复交易（entity ID 10→12→82）。

### 8.17 v2.2.14 · 面板缩放、任务与段位、竞技场套牌

- 我方、对手、全局效果和战斗统计面板使用同一套边缘命中规则。macOS 15 及以上采用系统窗口缩放光标，14 保留横竖光标并自绘斜向箭头。边缘沿单轴移动，四角沿双轴移动，按开始时的屏幕和对边计算边界。拖动过程中暂停自动布局回写，松开保存。最小化时关闭缩放。
- 手动调整高度后，列表使用标题、计数器和搜索栏剩余的空间。鼠标单击边框不会锁定自动布局。运行发行版的 --resize-smoke 可验证八向命中、连续两步拖动、最小尺寸和负坐标屏幕。
- 炉石的 SECRET 区域也容纳任务与目标。快照结合实体标签、进度上限及卡牌机制分类。对手任务单列并显示日志进度，未看到完成依据只标离场。牌库补全后仍保留任务。没有公开身份的任务不推测卡名。
- 段位数字先筛掉分差不足的候选，再比较得分。金星支持平排和中间星较高的浅弧。开局只接受最近 60 秒同天梯的大厅读数，同级徽章复核保留本局星数，跨级清空。强证据的连续局内读数可更正过往联赛。?★ 表示本局未确认，点击星数可选 0–3 星，当前对局采用手动值。控制台段位簿保留历史，下一局不会用旧星数填空。
- 竞技场套牌按游戏 ID 隔离，匹配、重选编辑、收藏刷新和启动恢复共用同一条规则。选牌证据晚到时移除误入的同 ID 收藏。未出现任何竞技场证据时，单独一次编辑仍按普通收藏处理。按本地保存时间排列，可检索套牌、单卡或 ID，有对局时进入轮次详情。与[Firestone 公开功能页](https://github.com/Zero-to-Heroes/firestone/wiki/Firestone-features)的轮次记录对照，独立套牌页为 macOS 本地扩展。当前只保存每个 ID 最新完整牌表，不还原每次重选前后的版本。
- 牌库候选数超过卡位时，按每种卡能确定的最少张数补全。剩余卡位保留待确认标记，悬停查看候选，暂停不可靠的抽牌概率。

验收采用合成鼠标事件、旧段位截图、合成星位及本机日志回放。尚需在全屏游戏前台复测实体鼠标、跨显示器缩放，以及钻石 8 两星和钻石 7 的完整选牌页。日志不包含大厅亮星，无法从局内数字直接反推出星数。

本版回归通过 83 组检查。在带真实日志和历史截图的测试中共执行 4,867 条断言。回放比较 1,147 项，差异 0，跳过 14。指定牧师任务样本为三条任务、零奥秘。指定竞技场会话按行与整批均得到四副构筑及两副竞技场套牌。

### 8.18 v2.2.15 · 移动面板和统一段位管理

**悬浮窗**　双方控制栏高 30 pt，右侧四个按钮共 120 pt。边缘优先缩放，其余标题区显示张开的手，按下显示握手。移动时按屏幕坐标计算相对按下点的位移，暂停自动布局，松手时把面板约束到可见区域并分别保存位置。移动不会切换到手动尺寸模式。

**天梯**　RankCoordinator 处理输入，RankBook 持久化每种模式的段位、分组和可选星数。优先读取 rankBookV2，旧字典可迁入并保留兼容副本。手动锁、待确认候选和本局快照只留在内存中。

| 输入 | 接受条件 | 结果 |
| --- | --- | --- |
| 大厅 | 非对战中，同天梯同来源两帧确认 | 更新段位簿。60 秒内同天梯开局可使用一次，确认后拒收上一局迟到的结算 |
| 局内 | 本局标识和天梯相符，两帧确认，无手动锁 | 同级保留本局已确认星数。跨级清空星数。零星和未知分开处理 |
| 结算 | 同局已结束，两帧确认且尚未收到更新的大厅结果或手动校正 | 更新段位簿，不改写本局开局快照 |
| 手动 | 明确选择天梯。本局星数校正还需校验对局标识和段位 | 立即写入。局内锁定至本局结束或主动重新识别。局外校正留给该模式下一局，可重新识别解除 |

**命名与兼容**　应用和可执行目标使用 stonedeck，库和测试使用 StoneDeckCore、StoneDeckSelfTest。同步更新资源包、在线卡表路径及脚本。保留 macOS 原有签名和偏好域。StoneDeckStorage 在已有安装上沿用原数据目录，避免复制大体积回放与牌图。新安装使用 stonedeck。旧脚本的环境变量前缀 EMBER_ 更新为 STONEDECK_。

**回归**　84 组检查通过。含本地日志和历史截图的回归运行 4,913 条断言，日志比较 1,147 项，差异 0，跳过 14。隔离进程中对双方真实 AppKit 窗口分发鼠标事件，分别左移 32、82 pt 和右移 20、63 pt，纵坐标和尺寸保持不变，重建控制器后位置恢复。另测八向缩放和标题按钮避让。尚未验证系统级鼠标在全屏游戏中的事件投递。钻石 8 两星和钻石 7 使用状态序列测试，仍需对应的完整大厅画面验证像素识别。

### 8.19 v2.2.16 · 竞技场符文、光环、牌库核对与拖动性能

**死亡骑士首选组合**

- 根据[暴雪的竞技场构筑说明](https://hs.blizzard.cn/news/24208800/index.html)，第一选包含一张传说和三张配套牌。本机样本中切换预览也会写出 `Client chooses`，三张配套牌没有各自的选择事件。
- 在首次选牌且尚无牌表快照时，将开头连续的传说记录视为同一组选项，只保留当前项。出现普通选择或牌表快照后停止合并，保留合法重复项。临时牌表显示已知符文需求，冲突时提示待确认。构筑编辑器的屏幕符文不参与竞技场计算。
- 本机回放共 32 条选择事件，开头 6 条合并为 1 项。临时牌表的 27 张均能在最终 30 张中找到，未逐张记录的 3 张随完整牌表补齐。全程超限 0 次，最终需求为 1 鲜血、2 冰霜、0 邪恶。若后续版本允许开局连续独立选择传说，需要重新核对这条合并规则。

**任务、奥秘与光环**

炉石的 SECRET 区可以容纳多种实体。识别时优先检查 OBJECTIVE_AURA，再检查奥秘机制及任务、目标标签。缺少光环机制字段时，使用中文法术名的「光环」后缀辅助判断。对手的光环记录保留已离场实体。全局效果只计当前仍生效的光环。双方的牌库移出记录和奥秘候选使用同一套分类。没有公开卡名时不猜具体牌。

**原始牌库与洗入牌**

- 使用初始实体第一次揭示的身份扣减牌表。变形后的身份用于实际卡面，生成的疫病单独计数。旧快照缺失首次揭示记录时回退到当前已知身份。
- 真实回放中，前两张疫病洗入后牌库仍可补全。历战无面者变成另一张随从后，之前的扣减逻辑多留了一个原始牌候选。修复后第 11 回合能显示 9 张原牌、冰霜疫病和鲜血疫病，待确认数为 0。
- 牌表存在小幅冲突时继续计算每种牌的保守下限。候选单列，允许浏览卡面，不计入法力曲线、牌库总数或抽牌概率。

**计时和鼠标行为**

- STATE=COMPLETE 时结束最后一段行动计时，忽略结算后的 CURRENT_PLAYER 变化。独立统计和累计时间详情共用截止时刻。战斗统计在结算后移除定时刷新。
- 双方记牌器和两个辅助面板共用标题拖动。辅助面板右侧留出 54 pt 按钮区，最小化后关闭缩放并保留移动。首个拖动事件立即响应，CADisplayLink 合并每帧内的位置更新，释放时提交最终坐标并保存。窗口移动通知不再逐条排队写偏好。
- 屏幕文字识别和徽章识别移到串行后台 actor。拖动和缩放时暂停新识别请求，异步返回后重新检查页面或对局，日志跟踪继续。

**回归**

运行 `scripts/check_panel_interaction.sh`。测试在独立进程实例化实际控制器，通过 AppKit 发送标题拖动事件，检查四窗左右移动、辅助面板收起、连续 600 次事件合并、释放和位置恢复。输出 p95 和最大耗时只衡量事件分发，不能用于推算屏幕帧率。尚需系统鼠标在炉石全屏、跨屏及多刷新率下验证。

85 组检查通过，含本机样本时为 4,941 条断言。回放比较 1,147 项，零差异，跳过 14。另以本机日志验证圣骑士六次光环记录与疫病牌库，渲染两幅局部面板核对。回归覆盖跨午夜结算、结算后迟到标签、变形与生成并存、任务与奥秘及光环同场。日志与局部截图不随仓库发布。

### 8.20 v2.2.17 至 v2.2.18 · 酒馆战棋卡池

v2.2.17 接入本地卡库的随从与法术池。v2.2.18 增加可独立打开的查牌浮窗、多选星级、机制筛选、跨窗口标记及金色详情。完整入口和数据边界见[战棋计划第 2 节](battlegrounds.md#pool-panel)。

- 核心自测 85 组、4946 条断言通过。新增基础池过滤、双打、标记及金色牌关联检查。
- `scripts/check_panel_interaction.sh` 现覆盖五个展开面板的拖动和位置恢复。战棋用合成日志检查开局、手动收起、下一局、结算、自动显示偏好及切回天梯。
- 独立进程向真实 AppKit 窗口发送点击事件，验证一星随从、展开金色详情、切换一星法术以及收起窗口。尚缺真实战棋对局日志，未验证实战窗口出现时机。

### 8.21 v2.2.19 · 048 排行榜悬停与战棋日志会话

首个接入实战日志的战棋功能：从 `GameState.DebugPrintPower` 重建 8 人大厅和每场交手的战前阵容，悬停左侧排行榜头像时显示横向对手条。

- 新 Core 文件 `BattlegroundsSession.swift`：`BGUnit` / `BGBoardSnapshot` / `BGLobbyPlayer` / `BGSessionState` / `BattlegroundsLogTracker` / `BattlegroundsLeaderboardHitTest`。追踪器只吃 GameState Power 行，状态在每次 feed 后重建；`CREATE_GAME` 清空。
- 事实来源：`PLAYER_ID` 是 8 名大厅玩家的主键（不是名次），`PLAYER_LEADERBOARD_PLACE` 是当前名次；血量用 `HEALTH − DAMAGE`，`ARMOR` 另存；`PLAYER_TECH_LEVEL` 上升时记「升本轮次」；`NEXT_OPPONENT_PLAYER_ID` 在开战时即当前对手。
- 开战快照：`BACON_IN_COMBAT_PHASE=1` 后新建的随从是本场战斗体（旧商店随从仍在 PLAY，不能用 PLAY 区直接当对手）；首条 ATTACK 前冻结，之后战斗中的召唤和增益不写回。本地阵容取 PLAY 区随从并排除 `TB_BaconShop*` 助手。记录攻、血、星级、金色、嘲讽、圣盾、复生、风怒。
- AppModel 在 `routeBattlegrounds()` 为真时把同一批 lines 交给追踪器，暴露 `battlegroundsSession`、`battlegroundsHoverPlace`、`showBGHoverTooltip`（偏好 `showBGHoverTooltip`，酒馆战棋 → 卡池页可关）。战斗中/结算清理悬停名次，离开战棋 reset。
- 新 `BattlegroundsHoverController`：50ms 定时器，`CGWindowList` 取炉石窗口，`BattlegroundsLeaderboardHitTest` 把左侧 20% 宽、纵向 13%–92% 的 8 等分映射成名次 1…8；上方 `BattlegroundsOpponentTooltipView`（664×112，顶部居中，`ignoresMouseEvents`）。空态：从未交手 / 交手时空场；三连与任务奖励显示「—」。选将阶段（候选 PLACE 都是 1）用 `lobbyReady` 挡住。
- `SnapshotRenderer` 新增 `bg_hover_tooltip.png` 合成预览（第 3 名，7 轮时见过的 6 个随从，10 轮时 3 轮前）；只验证界面，不是实战验收。
- 回归：88 组自检 / 4984 条断言（无真实日志；加上 `STONEDECK_BG_REAL_LOG` 为 4988 条；v2.2.20 新增星数回归后为 89 组 / 4988 / 4990）；`check_panel_interaction.sh` 新增战棋接线检查，并在 `STONEDECK_BG_REAL_LOG` 下用 15 场真实日志走一遍 AppModel：15 次交手、8 人大厅、7 名对手阵容、STATE=COMPLETE 结束。
- 已知缺口：排行榜热区比例来自 Firestone 局内覆盖层近似，没有逐像素校准（窗口标题栏、黑边、非 16:9 都可能偏移）；三连/任务奖励尚无日志来源；英雄名依赖本地卡库。

### 8.22 v2.2.20 · 段位 0 星识别修复

- 现象：大厅选牌页标题「标准 · 钻石 4 · 1★」，游戏内徽章上方三颗星全是空的（0 星）。
- 根因：`RankStarRecognizer.countFilledStars` 的星搜索窗（数字上方 1.4–5.2 个数字高）顶部被裁断的金色边框碎片（40×22，数字高 52）通过了星形尺寸过滤；随后它又因离数字中心 2.8 个数字高超出 `near` 的 2.2 限制而不构成候选 → 整个函数返回 nil。0 星无法提交，旧的 1★ 就一直留着。
- 修复（`Sources/StoneDeckCore/RankStarRecognizer.swift`）：① 亮星候选必须完整位于搜索窗内，贴边被裁的块直接丢弃；② 没有亮星候选时，在星行里找暗色空星槽位（max(r,g,b)<110 且饱和度<0.72，大小/长宽比沿用亮星同一套阈值，居中且在数字上方）→ 确认 0 星。只有金饰/噪点时仍返回 nil，不覆盖旧值；0 星同样走两帧确认门。
- 回归：合成用例（贴边金块→nil；加空星槽→0；另一侧空星→0；空星+亮星→1）。用户截图在 Vision 数字框下：修复后 `countFilledStars` 返回 0。89 组 / 4,988 条断言（加截图样本 4,990）。

### 8.23 v2.2.21 · 本局战棋卡片与每轮交手时间轴

- Core：`BGSessionState.rounds: [BGRoundRecord]`（round / opponentSeat / opponentHeroCardID / localUnits / opponentUnits）。`BattlegroundsLogTracker` 在开战冻结时同时写入 `rounds`（同一轮覆盖），对手英雄由座位 `PLAYER_ID` + `PLAYER_LEADERBOARD_PLACE` 的英雄实体反查；`reset()` 清空。
- UI：新增 `BattlegroundsLiveMatchCard`，挂在「酒馆战棋 → 总览」顶部。头部显示轮次、招募中/战斗中/已结束与本地英雄；8 人头像（血量/名次/护甲/酒馆等级 tooltip）；「交手时间轴」按轮次按钮切换，展示该轮对手与双方战前阵容（复用 048 的 `BGTooltipUnitChip`），空场有独立空态。
- 快照：`SnapshotRenderer` 新增 `bg_live_match.png`，复用 048 预览大厅并补 3 轮 `BGRoundRecord`。
- 回归：89 组 / 4,996 条断言（含 `STONEDECK_BG_REAL_LOG` 时为 5,001）。真实 15 轮日志 `rounds.count == combatCount == 15`。
- 边界：不显示胜负/伤害（未解析）；本局数据不落盘（BG-3）；双打按轮次键尚未拆分。

### 8.24 v2.2.22 · 战棋卡牌详情补齐（046/047 UI/UX）

- 现象：战棋卡池点击后只有一行纯文本（名称 / 种族 / 卡面文字 / 金色文字），不能像卡牌对战模式那样浏览完整卡牌详情；大卡图从 `v1/render/latest` 取，战棋牌 404 一直「正在载入卡图…」。
- 新增 `BattlegroundsCardDetailView`：点击卡池行进入（`detailCardID`），上栏返回按钮 + 金色切换；顶部战棋元信息（星级、随从/法术、种族、全部机制、双打专属、基础身材）；下方 `CardTooltipBody(content:, interactiveRelated: false)` 复用构筑详情（卡图/属性/文本/衍生牌/相关卡牌/生成来源）。
- 卡池行 `.background(CardHoverArea(cardID:mode:.battlegrounds))`：悬停即触发构筑同款 `CardTooltipController` 详情浮窗；点击进入完整详情（原来的行内 `selected` 展开被替换）。
- `CardArtStore.loadRender` 在 `v1/render/latest/zhCN/512x/<id>.png` 404 时回退 `v1/bgs/latest/zhCN/512x/<id>.png`（战棋专用卡面，普通随从与酒馆法术验证 200；金色 `_G` 没有 bgs 渲染 → 金色视图用普通卡面 + 金色数据）。
- `CardTooltipBody` 在 `.battlegrounds`：隐藏「费用 0」与职业，改显示「N 星 · X 攻 / Y 血」。
- 快照 `bg_card_detail.png`：`BG37_238` 详情，已验证战棋卡面能加载（之前是加载占位）。构建通过；自检 89 组未受影响。

### 8.25 v2.2.23 · 胜率预测基础机制 + 手动拔线就绪判定

- Core 新 `BattlegroundsBattleSimulator.swift`：`BGBattleForecast`（samples/wins/ties/losses/rulesVersion/seed）、`BGBattleForecastResult`（`.ok` / `.unavailable(reason)`）；`forecast(local:opponent:samples:seed:)` 2000 次 Monte Carlo，SplitMix64 固定种子。
- 机制：随机首攻、随机攻击者（每回合该方重置攻击次数：风怒 2 次）、嘲讽优先、圣盾吸收一次伤害、复生（1 血且脱去复生/圣盾/风怒）、死亡清理、空场判负、同时清场平局、0 攻僵局平局。
- 闸门：`unsupportedReason` = 卡库无卡 / mechanics 不在 {TAUNT,DIVINE_SHIELD,WINDFURY,REBORN} / 去掉关键词后的文本仍含战斗相关词 → `.unavailable`；当前基础池 26/281 随从可模拟。
- UI：`BGLiveMatchCard` → `BGCombatForecastView`（.task(id: 输入摘要) 后台计算；胜/平/负 + 比例条 + 2000 次 · bg-sim-v1；不支持显示原因）。
- 拔线（仅第 1 层）：AppModel `manualDisconnectEnabled`（默认 false，UserDefaults 持久化）、`manualDisconnectArmedRound`、`manualDisconnectNotice`、`manualDisconnectBlockReason`、`requestManualDisconnect()`；仅战斗阶段、未淘汰、本轮未尝试时可拔，每轮一次。UI：酒馆战棋→卡池页开关 + 「本局战棋」卡片按钮/状态/提示。**没有网络操作**。
- 回归：90 组 / 5009 断言；新增 `battlegroundsBattleSimulator` 用例；`check_panel_interaction.sh` 增加拔线闸门断言（默认关闭 → 开启 → 战斗可拔 → 一次 → 本轮已尝试 → 关闭重置）。`bg_live_match.png` 重渲染含预测。

### 8.26 v2.2.24 · 按 HDT 3.1 结构重做第 1 阶段

- 对照来源：Hymac HDT 3.1（HSTracker 3.1）app 内的类名与 zh-Hans 本地化（BattlegroundsSessionView / BattlegroundsMinionsView / BattlegroundsHeroPickingView / BattlegroundsOpponentInfoView / BattlegroundsTurnCounterView / BattlegroundsTierTriplesView），仅参考 UI 结构，不移植第三方二进制。
- 时段回顾：`BGSessionReviewCard` 置于「酒馆战棋 → 总览」顶部；`BGBattleHistoryEntry`（id=game token，heroCardID, placement, rounds, endedAt, startRating, endRating）在 STATE=COMPLETE 时由 AppModel 去重写入 `battlegrounds_history_v1.json`；界面显示等级积分开始→当前与最近 8 局表。可用/禁用随从、随从类型日志无法给出 → 「未接入」。
- 随从浏览器：`BattlegroundsPoolView.groups` 改成按 techLevel 分组，`LazyVStack(pinnedViews:[.sectionHeaders])` + 「酒馆等级 N」吸顶标题；筛选/标记/详情保留。
- 卡牌详情交互：meta 用 shownCard（金色时取 premium）→ 顶部 4/6 与下方一致；加说明；Esc 返回（.keyboardShortcut(.cancelAction)）；返回卡池恢复滚动（restoreCardID + ScrollViewReader）；CardTooltipBody 的 battlegrounds 标题改「战棋卡池」；新增 bg_card_detail_golden.png 快照（欢悦）。
- 未做（用户全选了四块）：英雄选择浮层、回合计数器 / 升级三连历史浮层；「全都有问题」的交互逻辑仍需继续按 HDT 修。
