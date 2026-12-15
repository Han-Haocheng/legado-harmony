# ui/book/read 移植拆解方案（只做结构，不含实现）

- 对象：上游 `app/src/main/java/io/legado/app/ui/book/read/**`（116 文件 / 44,735 行，本端 `entry/src/main/ets/ui/book/read/` 目前**空目录**）
- 结论先行：**不能只按 44,735 行拆**。真正的渲染核心不在这个包里，在 `feature/reader/**`（100 文件 / 18,617 行）。
  本端已有一个 1.0 阅读器（约 12,700 行），其中**分页算法是真移植、绘制层是另一种实现**。
- 本文数字均为实测（`wc -l` / 目录统计），不含工期估算。

## 0. 前提纠正：上游阅读器是三层

| 层 | 包 | 文件 | 行数 | 内容 |
| --- | --- | ---: | ---: | --- |
| 1 UI/状态 | `ui/book/read/**` | 116 | 44,735 | Controller/ViewModel/Contract、菜单栏、47 个 Sheet、页面估算、下划线 Span |
| 2 渲染核心 | `feature/reader/**` | 100 | 18,617 | CanvasSurface、排版、页模型、文本源、翻页动画、选区、手势、平台绘制 |
| 3 菜单原子件 | `ui/widget/components/reader/**` | 7 | 580 | ReaderMenuPrimitives/Glass/Effects/ActionSquare 等 |

另：`model/reader/ReaderChapterInput.kt` 51 行、`domain/reader/MangaRegionDecoder.kt` 51 行（可忽略）。

> 只按第 1 层拆会导致一个错误判断：以为「页面 + 面板」搬完就能跑。实际第 2 层才是硬骨头，
> 且它和本端已有资产的关系是「部分等价、部分完全不同」（见 §3）。

## 1. 文件清单（第 1 层，116 个）

| 目录 | 文件 | 行数 | 说明 |
| --- | ---: | ---: | --- |
| `read/`（根） | 51 | 24,824 | Controller 3,456 / ViewModel 2,775 / Contract 2,112 / 18 个 Delegate / 9 个菜单栏 |
| `read/sheet/` | 47 | 17,939 | 设置、目录、书签、划线、朗读、AI、排版、主题… |
| `read/pageestimate/` | 8 | 1,129 | 全书页数估算/校准/索引 |
| `read/config/` | 7 | 781 | SVG/波浪/虚线等下划线 Span 绘制 |
| `read/page/` | 3 | 62 | 标题分段、翻页方向枚举 |

根目录 51 个文件按大小前 12：ReadBookController 3,456 / ReadBookViewModel 2,775 / ReadBookContract 2,112 /
ReadAiDelegate 1,431 / ReadBookRouteScreen 1,184 / ReadBookMenuBar 1,044 / ReadBookScreen 1,020 /
ReadBookMenuBarTitle 1,014 / ReadConfigUpdateDelegate 898 / TextActionSelectionMenu 725 /
ReadAloudDelegate 676 / ReadStyleDelegate 638。

## 2. 分组（A/C/D/E 是第 1 层；B 单独列第 2 层）

| 组 | 含义 | 文件 | 行数 |
| --- | --- | ---: | ---: |
| A | 纯 Compose 页面 + 菜单栏（可逐页重写） | 16 | 8,083 |
| C | Controller / ViewModel / Contract / 18 Delegate（逻辑，可翻译） | 31 | 16,110 |
| D | Sheet / Dialog（可复用组件） | 47 | 17,939 |
| E | 其他（页数估算 1,129 / 下划线 Span 781 / 护眼 149 / 视口 117 / 色彩 365） | 22 | 2,606 |
| **B** | **渲染核心（不在本包内，见 §3.1）** | 100 | **18,617** |

### A 组（8,083 行）
`ReadBookRouteScreen`(1,184)、`ReadBookScreen`(1,020)、9 个菜单栏(3,743)、`ReadBookFloatingActionBar`(153)、
`ReadBookSearchBar`(92)、`ReadAloudCapsule`(461)、`TranslationThinkingCapsule`(57)、
`TextActionSelectionMenu`(725)、`MarkingSelectionMenu`(593)、`SelectionMenuMotion`(55)。
- 本端现状：**0**。菜单体系在 1.0 里是「设置面板 + 目录面板」两个 Sheet（`view/SettingsSheet.ets` 845、TOC 内建），
  没有菜单栏、没有浮动工具条、没有选区菜单。
- 缺口：顶部/底部菜单栏 3,743 行、选区菜单 1,373 行、朗读胶囊 461 行。

### C 组（16,110 行）
`ReadBookController`(3,456) + `ReadBookViewModel`(2,775) + `ReadBookContract`(2,112) + 18 个 Delegate(6,874) +
`ReadMenuActionDefs`(536) + 4 个次要 Contract(172) + 3 个状态文件(139) + 2 个 bus(46)。
- 本端现状：**状态全在 `view/ReaderView.ets` 里**（`@State chapters/chapterIndex/pages/pageIndex/contentBlocks/`
  `sheetType/sheetVisible/bookmarks/markings/search…` + 30 余个私有方法）。没有 Controller/ViewModel/Contract 分层，
  没有 Intent/Effect，也没有 Delegate 切分。
- 缺口：整个 C 组都要新建。**但它是逻辑层，可以脱离渲染先做**（见 §5 Batch 1）。

### D 组（17,939 行 / 47 个）
最大的几个：HighlightRuleEditSheet 1,467 / ReaderBookSheet 1,432 / AiCastDialogSheet 1,280 /
TypographyTabs 1,262 / SystemMenuPage 905 / ThemeListContent 883 / ReadAloudConfigContent 619 /
TextProcessingSheet 602 / GlobalThemePage 565。
- 本端现状：`view/SettingsSheet.ets`(845) 覆盖了其中「排版/主题/翻页/其他」的一部分；
  `BookmarkSheet`(204)、`MarkingSheet`(240) 覆盖书签/划线两个面板；TOC 内建在 ReaderView。
- 缺口：约 40 个面板没有对应物。其中 **AI 相关的 4 个（1,280+463+222+208 ≈ 2,173 行）依赖 AI 数据层，
  而 AI 数据层当前无实现者**（`ui/ai` 的三个 Port 没有 implements），这批应整体后置，不计入近期范围。

### E 组（2,606 行）
pageestimate 1,129（全书页数估算与校准）、config 781（SVG/波浪/虚线/双下划线 Span）、
ReadBookColorTheme 350 + ColorPickerIds 15、EyeProtection 149、ReaderViewport 117、page 62。
- 本端现状：仅 `view/Theme.ets`(35) 的配色；下划线样式、护眼、页数估算、视口计算全无。
- 特点：pageestimate 与 config 都是**纯逻辑/纯绘制工具**，可以独立做、独立测（见 §5 Batch 6/7）。

## 3. 本端既有资产评估（本方案的核心）

### 3.1 `feature/reader/core/**`：7,903 行，是第 2 层的*部分*等价物

| 上游子域 | 上游行数 | 本端对应 | 本端行数 | 判定 |
| --- | ---: | --- | ---: | --- |
| `core/layout/` | 2,265 | ReaderPaginator 1,639 + ChineseLineBreaker 431 + ParagraphDecoration 119 + LayoutMath 88 + TextShaper 84 + ColumnMode 39 | 2,400 | **已覆盖，且是真移植**（见下） |
| `core/model/` | 1,231 | ReaderPage 1,519 + TipValue 236 + EmphasisUnderlineRun 162 + PageColorTransform 153 + NineSliceLayout 152 + BackgroundBounds 141 + ContentClip 124 + TextBackgroundRun 117 + ImageDrawLayout 89 + BookmarkBadge 78 + UnderlineRun 66 + ImageCachePolicy 57 + TipRowLayout 29 | 2,700 | 已覆盖（本端更厚，含布局胶水） |
| `core/source/` | 580 | ReaderChapterSource 768 + LocalPresentation 473 + BodyOnlyFilter 160 + HtmlText 118 + TitleSegmentation 101 | 1,620 | 已覆盖（本端更厚） |
| `core/cast/` | 597 | CastMarkers 349 + CastSyntax 137 | 486 | 基本覆盖 |
| `core/style/` `core/semantic/` | 323 | ReaderCharacterStyle 257 + SemanticContract/Location 199 | 456 | 已覆盖 |
| `core/selection/` | 508 | — | 0 | **缺** |
| `core/transition/`（含 curl） | 4,547 | — | 0 | **缺**（其中 ioscurl 网格生成 3,750 行） |
| `core/navigation/` | 446 | — | 0 | **缺** |
| `core/gesture/` | 270 | — | 0 | **缺** |
| `core/readaloud/` | 271 | — | 0 | **缺**（朗读 UI 在 `ui/book/readaloud`，已有 8 个文件） |
| `core/accessibility/` | 22 | — | 0 | 缺 |
| 根 `ReaderCanvasSurface` 等 | 4,037 | — | 0 | **缺（这是绘制层）** |
| `platform/**` | 1,625 | 部分（当时 `service/TextLayoutService` 111（2026-12-15 已删，迁至 `feature/reader/core/layout/ParagraphMeasurer.ets`）+ `ReaderContentBlockLayout` 84 + `HtmlFormatter` 已有） | ~200 | 部分等价 |
| `legacy/**` | 1,358 | — | 0 | 缺（旧 View 兼容层） |

**两个必须说清的事实：**

1. **分页算法是真移植，不是自研。** `ReaderPaginator.ets`(1,639) 是上游
   `core/layout/ReaderPaginator.kt`(1,075) 的逐行 TS 转写；`.refs/pag-exp/src/layout/ReaderPaginator.kt`
   与上游**字节相同（md5 d5dc039f…）**，且 `.refs/pag-exp/` 已有一套差分夹具
   （`golden.json` 38.8 KB、`compare.mjs`、`probe.ts`、`replay.ts`）。**这是全仓阅读器最值钱的资产。**
2. **绘制层是另一种实现。** 上游用 `ReaderCanvasSurface`(3,931) 在 Canvas 上自绘（TextPaint + Paragraph）；
   本端用 ArkUI 声明式 `Text` 逐段渲染 + `MeasureUtils.measureText` 预测量再分页
   （当时的 `service/TextLayoutService.ets` 111；2026-12-15 已删，现 `feature/reader/core/layout/ParagraphMeasurer.ets`）。**这两者不可能逐行等价**，等价性只能落在
   「同一章在同一配置下，每页包含哪些段落/图片、断在哪个字」这一层。

### 3.2 `view/ReaderView.ets`（1,794 行）+ 周边：一个能跑的 1.0 阅读器

已覆盖（逐条在代码里核过）：

| 能力 | 证据 |
| --- | --- |
| 目录（含卷折叠、可读章索引归一） | `TocDataSource`/`buildTocItems`/`toggleVolume`/`prepareReadableIndexes` |
| 分页 | `pages: ReaderPage[]` + `ReaderPaginator` + `ParagraphMeasurer` 测量 |
| 翻页 | **仅**底部 34% / 32% / 34% 三列 `Column().onClick`（`prevPage`/`nextPage`），无手势无动画 |
| 插图 | 行内图片块 + `ReaderImageLoader`(114) + `EpubBookParser`(672) 取包内图片 |
| 设置 | `SettingsSheet.ets`(845) |
| 书签 / 划线 | `BookmarkSheet`(204) / `MarkingSheet`(240) + `BookMarkingCodec` |
| 搜索 | `BookSearchService`(262) + 结果列表（Sheet） |
| 简繁 / 替换 | `ContentProcessor` + `createContentProcessor` 适配器（已移植并有 golden） |
| 滚动兜底 | `Scroll` + 逐段 `Text` |
| 章标题 / 进度 | `currentTitle`/`progressText` |

没有的（对应上游 A/B/C/E）：

| 缺什么 | 上游归属 | 行数 |
| --- | --- | --- |
| 手势（点击区策略/滑动/音量键/长按选书签） | `core/gesture` + `ReadBookController` | 270 + 部分 3,456 |
| 翻页动画（cover/slide/none/simulation/curl） | `core/transition` | 4,547 |
| 菜单栏（顶/底/浮动/搜索栏/标题栏） | A 组 9 个文件 | 3,743 |
| 选区菜单（文本操作/划线/朗读入口） | A 组 + `core/selection` | 1,373 + 508 |
| 自动阅读 / 亮度 / 沉浸 / 页眉页脚 | C 组 Delegate | 分散 |
| 下划线样式（实线/虚线/波浪/SVG） | E 组 config | 781 |
| 全书页数估算 | E 组 pageestimate | 1,129 |
| 正文编辑 / 换源 / 进度同步 / 缓存下载 | C 组 Delegate | 分散 |
| 章节导航（跳章/进度定位语义） | `core/navigation` | 446 |

### 3.3 资产估值（结论）

| 判定 | 内容 | 行数 |
| --- | --- | ---: |
| **可直接复用，不重写** | `feature/reader/core` 的 layout/model/source/cast/style/semantic | 7,903 |
| **可复用但需扩接口** | `ReaderImageLoader`、`EpubBookParser`、`ContentProcessor` 接线、`BookSearchService` | ~1,200 |
| **需替换（1.0 交互层）** | `ReaderView.ets` 的 build/翻页/面板入口部分（约 800–1,000 行），保留其数据装载（`loadChapter`/`prepareChapterSegments`） | ~900 |
| **需新建** | C 组逻辑 16,110 + A 组页面 8,083 + D 组面板（去掉 AI 约 15,766）+ E 组 2,606 | ~42,500 |
| **需新建（第 2 层缺口）** | gesture 270 + selection 508 + navigation 446 + readaloud 271 + transition 725（先不含 curl）+ platform 差额 + 绘制层替代 | ~3,000 |
| **明确后置/不做** | curl 网格 4,547 + AI 面板 2,173 + legacy 1,358 | ~8,000 |

一句话：**1.0 资产把「排版 + 页模型 + 章节源」这三块最难的算法层白送给我们了（7,903 行，且分页有 golden 夹具）；
它没有送「交互 + 菜单 + 面板 + 动画」，那部分正好是纯 UI，可以按页面逐块重写。**

## 4. 依赖关系

```
A（菜单栏/页面/选区菜单）
  └─ 依赖 C 的 Intent/Effect/State（不依赖绘制）
C（Controller/ViewModel/Contract/Delegate）
  └─ 依赖 B 的 ReaderPage / ReaderPaginator / ReaderChapterSource 接口
  └─ 依赖数据层：AppModule.books/chapters、ReadBookConfig、ContentProcessor、BookSearchService
B（渲染核心）
  ├─ layout（paginator，已有）← ParagraphMeasurer 测量（ArkUI MeasureUtils；2026-12-15 起，旧 TextLayoutService 已删）
  ├─ model / source / style / semantic / cast（已有）
  ├─ gesture → 只依赖 model + config（可先做）
  ├─ navigation → 依赖 model + chapters（可先做）
  ├─ selection → 依赖 model 的 run/位置 + 布局页信息
  ├─ transition（翻页动画）→ 依赖绘制层（**第 2 层最深处**）
  └─ 绘制层：上游 CanvasSurface；本端等价物 = ArkUI Text 渲染（ReaderView 已证明可行）
```

**关键判断：A 和 C 不依赖绘制层**，只有 transition/curl 与「页内像素级还原」才依赖。所以可以先做
「菜单 + 状态 + 面板」，让 1.0 的渲染继续当下面的画布，再逐步替换。

## 5. 建议实施顺序（每批可独立验证）

| 批 | 范围 | 产出 | 验证手段 |
| --- | --- | --- | --- |
| **B0** ✅ | 固化分页差分夹具（**不含 pageestimate**；必须固定 layout 输入） | 已落地：`testdata/reader-pagination/`（16 场景/62 页 + layout.json 输入锁 + ts/ 漂移检查 + `run-gate.mjs`） | **62/62 页、16/16 场景、100%**；改生产分页器不重生镜像会红；改夹具 signature 不符会拦 |
| **B1** | C 组骨架：Contract/Intent/Effect/State 枚举 + 三个 bus，先不接 UI | `ui/book/read/` 下的 `ReadBookContract.ets`/`ReadBookViewModel.ets` 空实现 | 与上游 Contract 枚举逐项对照表（名称/字段/默认值）；状态机单测 |
| **B2** | D 组高频面板迁入 `ui/book/read/sheet/` | 设置/目录/书签/划线/搜索 五块 | 与 `view/SettingsSheet` 等逐项行为对比（人工 + 现有 golden） |
| **B3** | A 组框架：ReadBookScreen 容器 + 菜单栏 primitives（第 3 层 580 行）+ 顶/底菜单栏 | 菜单能开关、按钮能派发 Intent | 真机：菜单打开/关闭/动作触发 |
| **B4** | B 的 gesture + navigation | 点击区策略、滑动翻页、跳章/进度定位 | 与上游 `ReaderTapAction`/`ReaderMainAxisPolicy` 策略表对照 + 真机 |
| **B5** | B 的 selection + 选区菜单替换 | 长按选词、划线、朗读入口 | 真机 + 与上游选区几何对照 |
| **B6** | E 组 pageestimate（**已确认不影响分页，可随时独立开工**） | 全书页数估算/校准/索引 + FullBookPaginator 的后台精确页数 | 纯单测（可造数据，不依赖 UI） |
| **B7** | E 组 config（下划线 Span，781） | 实线/虚线/波浪/SVG | 真机截图对照 |
| **B8** | transition：用 ArkUI 原生 `animateTo`/`PageTransition` 做 cover/slide/none（**curl 明确不做**） | 翻页动画 | 真机观感 + 页内容与 B0 golden 一致 |
| 后置 | curl（4,547）、AI 面板（2,173）、legacy（1,358） | — | — |

## 6. 明确不做

1. **不逐行复刻 `ReaderCanvasSurface`**：ArkUI 没有 Android TextPaint/Paragraph 的等价物，本端已确定用
   声明式 Text 渲染。这条要在 PORTING 里写死，否则会给后续实现者一个不可能完成的目标。
2. **不做 curl（googlecurl/ioscurl）**：5,000 行以上纯视觉特效，收益与成本不成比例。
   **替代方案（已定）**：翻页动画用 ArkUI 原生 `animateTo`/`PageTransition` 实现滑动/淡入三类，
   成本远低于 curl；**这不是「忘了做」，是明确不做 curl**，实现时在 PORTING 里写明"curl 不移植，替代是原生过渡"。
3. **不重写 paginator**：已是真移植 + 有 golden 夹具。
4. **不动 `view/ReaderView.ets`**，直到 B2/B3/B4 有替代品，避免把唯一能跑的阅读器改坏。
5. **不为了「页面齐全」造空面板**（与 ui/main 的占位页结论一致）。

## 7. 风险与待核对

1. **pageestimate 是否影响分页结果（已查，结论：不影响）**：`pageestimate` 是「整书页数」的后台服务，
   `WholeBookPageCoordinator.correctChapter(chapterIndex, realPageCount, …)` 由 `model/ReadBook.kt:565,635`
   **在真实分页之后**调用，箭头是「分页 → 估算」（估算消费真实页数，不产生页数）；
   另一消费者 `FullBookPaginator`（model/FullBookPaginator.kt）也是用真分页器逐章跑精确页数。
   → **B0 的 golden 不需要包含 pageestimate**，B6 可完全独立做。
   但 B0 有一条必须做：**golden 必须固定 layout 输入**（字号/行距/段距/边距/屏宽高/adaptSpecialStyle/chineseConverter），
   上游用 `layoutGeneration` 标识这套输入，输入不同页数必然不同。
2. **分页边界可能差 ±1 行**：上游在 Canvas 上按 TextPaint 字形宽度断行，本端用 MeasureUtils 预测量；
   汉字断行已移植 `ChineseLineBreaker`(431)，但**西文/混排/表情/全角标点没有 golden**。
   → 建议 B0 阶段把 golden 样本从现有规模扩到含中英混排、标点挤压、图片块、`<usehtml>` 的段。
3. **`<usehtml>` 富文本段（已测量，结论：接受降级）**：扫 `.refs/source-engine/work/bookSource.json`
   （2,641 个源）递归统计——含 `usehtml` 的源 **5 个（0.19%）**，其中正文规则 `ruleContent` 用的 **4 个（0.15%）**：
   Pixiv 小说、Pixiv 小说备用（同站）、Linpx、兽人小说站；另 1 个是哔哩哔哩的 `ruleBookInfo.intro`（简介，不进阅读页）。
   这 4 个源都是「JS 生成 `<usehtml><h3>章名</h3>` / `<usehtml><a href>`」来嵌样式化标题与链接。
   上游 `adaptSpecialStyle` **默认 true**（`ReadSettingsRepository.kt:378`），所以默认会走 HTML 通道；
   本端现按纯文本降级（保留文字、丢样式与交互），**影响面 = 4 个源、样式与点击丢失、文字不丢**。
   → 结论：**不单独立批**，写进 ui/book/read 的 known-deviations；若以后要补，范围是
   `JsoupReaderPresentationParser`(305) + `AndroidReaderHtmlSourceResolver`(202) + 内嵌 HTML 块的测量与交互。
4. **C 组 18 个 Delegate 的 Intent/Effect 面很大**（Contract 2,112 行），B1 阶段必须先出「Intent/Effect 全量表」，
   否则会在实现中反复返工。
5. **朗读**：`ui/book/readaloud` 已有 8 个文件（agent-8 交付），reader 侧的 `core/readaloud`(271) 与其边界未核对，
   B5 之前要先定边界，避免重复实现。

### 7.1 未核对项（实现前必须确认）

- `ReaderBookSheet`(1,432) 与 `SystemMenuPage`(905) 的职责边界（影响 B3）；
- `ReadBookColorTheme`(350) 与 `ui/config/themeManage` 的关系（影响 B3，且可能与 agent-3 撞车，需先确认）；
- reader 侧 `core/readaloud`(271) 与 `ui/book/readaloud` 的边界（影响 B5）。

## 8. 已定口径（2026-11-21 裁决记录）

### 8.1 验收标准：分页结果一致，不追求像素级

> 下面这段是**给 `ui/book/read/PORTING.md` 的原文**（该目录目前不归我，等实现落地时抄过去）。

```text
本端阅读器的验收标准是「分页结果一致」，不是「像素级一致」。

一致的定义（必须逐条满足）：
1. 同一章、同一 layout 输入（字号/行距/段距/边距/屏宽高/adaptSpecialStyle/chineseConverter）下，
   每一页包含哪些段落、哪些图片块、断在哪个字（页末最后一个可显示字符）与上游一致；
2. 页数一致（由 1 推出，但单独计数便于门禁报告）；
3. 图片块的页归属一致（图片不与段落重叠、不跨页拆分）。

为什么不追求像素级一致：
- 上游是 Canvas 自绘（ReaderCanvasSurface 3,931 行，TextPaint + Paragraph），逐像素可控；
- 本端是 ArkUI 声明式 Text + MeasureUtils.measureText 预测量再分页；
- 两套引擎的字体度量、行高舍入、字距/对齐算法不同，像素级一致等价于重写一个 Skia，成本远超收益；
- 用户能感知的是「这一页从哪段到哪段、断在哪个字」，0.5px 的基线偏移不可感知。

因此：分页边界允许出现「同一 layout 输入下 ±1 字符」的已知差异，但**必须记录在 golden 的
knownDeviation 字段里**，且不得随实现漂移（每个 layout 组合的差异集合是固定的）。
```

### 8.2 curl 翻页：不移植

googlecurl + ioscurl 合计 ≈5,000 行（含 ioscurl 网格生成 3,750 行）。**明确不做**。
替代：ArkUI 原生过渡（`animateTo`/`PageTransition`）实现滑动、淡入、覆盖三类，
对应上游 `core/transition` 的 cover/slide/none 语义（不含 curl/simulation）。

### 8.3 pageestimate：不影响分页，B0 不必等

见 §7-1。B0 只需固定 layout 输入；B6 独立。

### 8.4 <usehtml>：接受降级，不立批

见 §7-2：正文通道 4 源 / 0.15%，降级后果是「样式与点击丢失、文字保留」。
