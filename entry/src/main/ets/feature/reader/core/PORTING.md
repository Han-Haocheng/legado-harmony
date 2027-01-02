# 阅读器渲染核心（feature/reader/core）接线说明

上游：`app/src/main/java/io/legado/app/feature/reader/core/`（模型 / 排版 / 样式三组）。
本端：`entry/src/main/ets/feature/reader/core/`（30 个 `.ets`，纯模型与几何算法，不含 UI）。
阅读页 UI：`entry/src/main/ets/view/ReaderView.ets`（1,823 行 → 本轮接线后 2,110 行）。

> **口径**：本目录是**数据面**（纯计算，1:1 + golden），`cases/legado/ts/` 下有副本与 `.provenance.json`。
> **本轮只做「接到渲染链上」，不改这些文件的算法。**
> 验证状态：本批**未经构建/真机验证**（构建由 Lead 统一跑）；下列断言路径是**代码可复算**的路径，不是实测结论。

---

## 1. 八个模块的接线表

行数按 `read` 报的 totalLines 计（`wc -l` 各 +1，即 767）。

| # | 模块 | 行 | 解锁的设置项（真实 key） | 接到哪个渲染点 | 状态 |
| --- | --- | ---: | --- | --- | --- |
| 1 | `model/ReaderNineSliceLayout.ets` | 152 | `HighlightRule.manualNineSlice`（`data/entities/HighlightRule.ets:37`）+ `npTop/npBottom/npLeft/npRight`；读取侧 `ReadStyleHighlightRuleAdapter.ets:113` | 需要把 `textBackgroundRuns` 产出的 run 按 9 宫格切 cell 绘制（本模块只算 source/destination/painted） | **数据已产出，渲染未接**（#792 产出 runs；绘制无入口，见 §2.1/§8） |
| 2 | `model/ReaderTextBackgroundRun.ets` | 117 | `HighlightRule.bgImage` + np* → `ReaderTextBackgroundImage`（`ReaderPage.ets:260`） | `ReaderHighlightStyleMapper.buildRuns` 消费 `textBackgroundRuns`；`ReaderView` 尚未按 run 分段绘制 | **数据已产出，渲染未接**（#792，见 §2.2/§8） |
| 3 | `style/ReaderBackgroundBounds.ets` | 141 | `HighlightRule.bgColor` / `borderColor`+`borderWidthPx`+`borderRadiusPx` | `ReaderHighlightStyleMapper.buildRuns` 消费 `mergeBackgroundBounds`；渲染未接 | **数据已产出，渲染未接**（#792，见 §2.2/§8） |
| 4 | `model/ReaderUnderlineRun.ets` | 66 | `HighlightRule.underlineColor` / `underlineSvgPath`、`ReadBookConfig.underlineHeight`/`underlinePadding` | `ReaderHighlightStyleMapper.buildRuns` 消费 `underlineRuns`；`ReaderPageUnderlineFactory` 从 `ReadBookConfig` 产出页面下划线；渲染未接 | **数据已产出，渲染未接**（#792，见 §2.2/§8） |
| 5 | `model/ReaderBackgroundAlpha.ets` | 11 | `ReadBookConfig.bgAlpha`（`help/config/ReadBookConfig.ets:151`，0..100 百分比，默认 100） | `ReaderView.pageBackground()` → 正文区 / 提示行 `.backgroundColor` | **已接**（§3.1） |
| 6 | `model/ReaderTipColor.ets` | 7 | `tipHeaderColor`/`tipHeaderColorNight`/`tipFooterColor`/`tipFooterColorNight`（`:363-369`，0 = 跟随正文字色） | `ReaderView.tipRow()` 的 `.fontColor` | **已接**（§3.2） |
| 7 | `model/ReaderTipRowLayout.ets` | 29 | `headerPadding*`/`footerPadding*`（`:317-331`）、`headerFontSize`/`footerFontSize`（`:203/205`） | 无可用渲染点（见左栏） | **判为接不上**（§2.3） |
| 8 | `model/ReaderTipValue.ets` | 236 | `tipHeaderLeft/Middle/Right`、`tipFooterLeft/Middle/Right`（`:339-349`）、`customTipHeader*/Footer*`（`:351-361`） | `ReaderView.tipRow()` 三个槽位的 `Text` 文本 | **已接**（§3.2） |

合计 759 行（`wc -l` 767）。本轮解锁 **254 行**（5 + 6 + 8），另 1 个模块判定不可接（7）。

### 1.1 与上一轮取证的两处出入（我不同意的地方）

1. **「设置位已经在，用户能改设置」只对了一半。** `ReadBookConfig` 的字段、`ReadBookConfig.merge/json`、
   `ReadBookStyleConfigRepository.updateCurrentStyle` 的 setter 都在；但**设置界面里没有任何一个控件绑这些 key**：
   `grep -n 'tipHeader\|tipFooter\|headerMode\|footerMode\|bgAlpha' entry/src/main/ets/ui/` 在阅读设置相关页面
   **0 命中**（`view/SettingsSheet.ets` 全文也没有），命中的只有 `data/repository/*` 与 `domain/gateway/*`。
   所以「改了看不到效果」的真因有两个：**渲染没接** + **没有 UI 入口**。本轮补了 `bgAlpha` 的 UI（§3.1），
   提示行仍然只有数据通道（§3.2 的断言路径走 repository，不走界面）。
2. **`ReaderNineSliceLayout` 的设置位是 `HighlightRule` 的字段，不是阅读设置项**，而且本仓没有高亮规则编辑页
   （`manualNineSlice` 在 `ui/` 下 0 命中），所以它连「用户能改」都不成立。

---

## 2. 未接的四个模块：断在哪一层

### 2.1 `ReaderNineSliceLayout` —— 平台不可映射，不是接线

本模块产出 9 个 `ReaderNineSliceCell{source, destination, painted}`，其中 `painted` 做了**半像素拼缝外扩**
（`seamOverlapPx = 0.5`，L152）、中间行上下界用**带子外扩**（`bandOverhangPx`）而不是文字框。
ArkUI 的 `Image().resizable({slice: SliceOptions})` 只接受 `left/right/top/bottom` 四个 vp 长度、由框架内部等分切图，
**没有「逐 cell 指定 source/destination」的入口**，吃掉不进去。要保留这些数字只能 `Canvas` + 逐 cell `drawImage`。
按「牵动绘制核心的先别动」，本轮不碰。

### 2.2 `ReaderTextBackgroundRun` / `ReaderBackgroundBounds` / `ReaderUnderlineRun` —— 数据生产层已补（#792），渲染消费仍待接

- **#792 / 784-a 已补数据生产层**：
  - `feature/reader/core/style/ReaderHighlightStyleMapper.ets`（新增）：高亮规则 → `ReaderCharacterStyle` / `ReaderStyleRange`
    （`styleOf` / `mapRules` / `matchRanges` / `rangesForLiteralRange` / `toReaderStyle` 逐行对齐上游
    `LegacyReaderStyleRangeMapper.kt`；`mergeCharacterStyle` 对齐 `ReaderChapterBlockMeasurer.kt` 的 `ReaderTextStyle.merge`）；
    `compile(rules, titleText, bodyText, metrics, background?)` 调 `ReaderCharacterStyleResolver.compile()`（全仓不再 0 引用）；
    `buildRuns(page)` 同时消费 `textBackgroundRuns` / `mergeBackgroundBounds` / `underlineRuns`。
  - `data/repository/ReadStyleHighlightProducer.ets`（新增）：`HighlightRuleRepository.loadEnabled(configName)` →
    `mapRules` → `compile`；`metricsFromConfig` / `pageUnderlineFromConfig` / `pageRuns`。
  - `feature/reader/core/style/ReaderPageUnderlineFactory.ets`（新增）：`ReadBookConfig.underline` /
    `underlineHeight` / `underlinePadding` / `underlineExtend` / `dotted*` / `underlineColor(Night)` → `ReaderPageUnderline`。
  - `feature/reader/core/layout/ParagraphMeasurer.ets`：`buildTextBlocks` / `buildTitleBlock` 可选收
    `ReaderCompiledStyleRanges + basePosition + isTitle`，逐字 resolve + merge 后写进 `ReaderMeasuredInlineItemText.style`
    （`markingId` 同透传）；`service/ReaderContentBlockLayout.ets` 可选透传同一组参数。默认参数 null/0/false = 旧行为。
- **App 路径接线（已做，诚实口径）**：`ReaderView.loadChapter` 读 `HighlightRuleRepository.loadEnabled(ReadBookConfig.durConfig().name)`
  并经 `ReadStyleHighlightProducer.produce` 产 compiled 样式区间；`buildRenderSegments` 按 `ReaderChapterSource` 语义坐标落
  `ReaderContentBlock.chapterPosition`（`ReaderImageTags.parseWithPositions`），`measuredBlocks` 把 compiled 传给标题/正文测量
  → **命中规则的字进入页元素时已带 `backgroundArgb` / `underline` / `backgroundImage`**；`paginateChapter` 已把
  `ReadBookConfig` underline 几何写成 `ReaderPaginationConfig.pageUnderline`（默认 `underline=false` 行为不变）。规则读取失败
  只降级为无高亮，不阻塞章节。数据生产层非空性由 `cases/reader-highlight-style` 证明（6 场景 / 81 项，fidelity 100%；s4 三个 run 均非空）。
- **仍待接（渲染消费）**：① `ReaderView` 尚未把 `ReaderHighlightStyleMapper.buildRuns(page)` 接进绘制，**逐字底色 / 下划线 /
  背景图在当前 ArkUI `Text` 渲染里还看不到**（需 `StyledString` + `ContainerSpan` 或 `Canvas` 分段绘制）；② `ReaderPageUnderline`
  元素已由分页器产出，`ReaderView.render` 的 `Rule` 分支按 PORTING §7 消费，页下划线绘制也需点检。属新功能 + 绘制核心改造，不在 #792。

### 2.3 `ReaderTipRowLayout` —— 判为接不上（ArkUI 无 FontMetrics）

四个静态方法的入参全部是 `fontTopPx` / `fontBottomPx`，上游来自 Android `Paint.FontMetrics.ascent/descent`：

| 方法 | 入参 | 本端能否取值 |
| --- | --- | --- |
| `lineHeight(fontTop, fontBottom)` | 字面上下沿 | 否 |
| `extent(padTop, fontTop, fontBottom, padBottom, dividerExtent)` | 同上 | 否 |
| `headerBaseline(padTop, fontTop)` | 同上 | 否 |
| `footerBaseline(height, padBottom, fontBottom)` | 同上 | 否 |

ArkUI `Text` 不暴露基线度量（`measure.measureTextSize` 只给宽高，不给 ascent/descent）。
硬接只能把 `fontTopPx` 当 0、`fontBottomPx` 当字号，这是**猜**，会把替身行为写成上游语义（`AGENTS.md` §2 禁止）。
所以提示行的行高 / 内边距改由 `ReaderView.tipRow()` 直接用
`ReadBookConfig.headerPadding*` / `footerPadding*` / `headerFontSize` / `footerFontSize` 走 ArkUI 的
`.padding()` / `.fontSize()`——**信息区块与位置一致，基线级对齐不复刻**，登记为 C 类平台替身（§4）。

---

## 3. 已接部分与断言路径

### 3.1 背景不透明度 `bgAlpha`

- 接线：`ReaderView.ets` `pageBackground()` → `withAlpha(base, readerBackgroundAlpha(this.config.bgAlpha))`
  （`withAlpha` 在同文件模块级，`readerBackgroundAlpha` 是 `model/ReaderBackgroundAlpha.ets` 原函数，算法未改）。
- UI 入口（本轮新增）：阅读设置 → 「背景与配色」→ **背景不透明度** 滑杆（`view/SettingsSheet.ets`
  `SLIDER_BG_ALPHA = 11`，0..100，步长 1，读写 `config.bgAlpha`）。
- **断言路径（改设置 → 哪个渲染属性变）**：

  | `config.bgAlpha` | `readerBackgroundAlpha()` | `pageBackground()` 返回值 | 变化的渲染属性 |
  | ---: | ---: | --- | --- |
  | 100 | 1.0 | `'#FF' + bgStr(去#)` | 与改动前的不透明色等价 |
  | 50 | 0.5 | `'#80' + rgb`（round(0.5×255)=128=0x80） | 正文区 `Stack.backgroundColor` / 两条提示行 `.backgroundColor` 的 alpha 通道 |
  | 0 | 0.0 | `'#00' + rgb` | 完全透明，露出 `build()` 最外层 `this.colors().background` |

  取值代码位置：`view/ReaderView.ets` `withAlpha()` 与 `pageBackground()`。
  `bgStr` 不是 `#` 开头（主题包其它写法）时原样返回，不造 ArkUI 不认的色串。
- 也可走数据通道复算：`ReadBookStyleConfigRepository.updateCurrentStyle(new ReadStyleIntValue(ReadStyleIntKey.BgAlpha, n))`。

### 3.2 页眉 / 页脚提示行 `ReaderTipValue` + `ReaderTipColor`

- 接线：`ReaderView.ets` 新增 `@Builder tipRow(isHeader: boolean)`，插在 `topBar()` 之后、`bottomBar()` 之前
  （`build()` 内，**在 `onAreaChange` 测量的 `Stack` 之外**——所以分页面积不变、分页结果零回归）。
  三槽各占满行宽、靠 `textAlign` 贴左/中/右；三槽全空时整行不渲染（`tipRowVisible()`）。
- 取值：`tipTypeValue(ReadTipType int) → ReaderTipValueType`，再由
  `ReaderTipValueFormatter.format(type, tipContext(), customTip*)` 出文本（**算法未改**）。
- 颜色：`resolveReaderTipColor(configured, textColorArgb())`；`configured = 0` → 跟随正文字色，非 0 → 用它。
  白天 / 夜间分别取 `tip*Color` / `tip*ColorNight`。
- **断言路径（改设置 → 哪个 Text 属性变）**：

  | 设置（`ReadStyleIntKey`） | 改前 → 改后 | 可断言的渲染结果 |
  | --- | --- | --- |
  | `TipFooterRight` | `tipPageAndTotal`(6) → `tipBookName`(7) | 页脚右槽 `Text` 文本由 `'1/12  8%'` 变 `book.name`；判据取 `ReaderTipValueFormatter.format` 返回值 |
  | `TipFooterRight` | `tipPageAndTotal`(6) → `tipNone`(0)（左/中也 none 时） | `tipRowVisible(false) === false` → 整个页脚提示行不渲染 |
  | `TipFooterLeft` | `tipChapterTitle`(1) → `tipTimeBattery`(8) | 左槽文本由章节标题变 `'HH:mm NN%'` |
  | `TipHeaderRight` | `tipBattery`(3) → `tipBatteryClassic`(15) | 右槽 `Text` 由 `'NN%'` 变空串（15 不在 `ReaderTipValueTypeValue` 覆盖范围，见下方「未覆盖类型」） |
  | `TipFooterColor` | `0` → `0xFF00FF00` | `resolveReaderTipColor` 返回 `0xFF00FF00` → `argbToHex` → `'#FF00FF00'` → 页脚三槽 `.fontColor` |
  | `ShowFooterLine`（boolean） | `true` → `false` | `Divider()` 节点从页脚提示行消失（`tipDividerVisible`） |
  | `TipDividerColor` | `-1` → `0xFF888888` | `Divider().color` 由 `colors().subText` 变 `'#FF888888'` |

  数据通道：`ReadBookStyleConfigRepository.updateCurrentStyle(new ReadStyleIntValue(key, value))`
  （key 见 `domain/gateway/ReadStyleMutation.ets:16-28`），随后重开书或触发 `publishState` 刷 `ReaderView.config`。

- **未覆盖的提示类型（明确落空串，不是遗漏）**：`ReadTipType` 有 21 个值（0..20），
  `ReaderTipValueTypeValue` 只有 14 个。上游用专用图标 / 「经典样式」另画的
  `tipTimeBatteryPercentage`(9)、`tipBatteryPercentage`(10)、`tipTotalProgress1`(11)、
  `tipBatteryInside`(13)、`tipBatteryIcon`(14)、`tipBatteryClassic`(15)、
  `tipTimeBatteryClassic`(16)、`tipChapterTitleArrowClassic`(17) 在 `tipTypeValue()` 里落到 `NONE`（空串）。
  要补这些必须在 `ReaderView` 里另画电池图形，属新增功能。
- 整书页数：本端没有「全书分页」缓存，`tipContext()` 传 `wholeBookPageIndex/Count = null`，
  让 formatter 走它自己的「整书页数还没算出来 → 退回本章页码」兜底分支（不是本端新造的分支）。
- `headerMode` / `footerMode` **未接线**：全仓只有 setter（`ReadBookStyleConfigRepository.ets:435/437`），
  没有任何注释或使用方说明取值语义（0/1/2 各是什么），不猜。

---

## 4. 平台替身登记（C 类候选，待 Lead 落 `docs/known-deviations.md`）

| 项 | 替身做法 | 可证范围 | 失效范围 |
| --- | --- | --- | --- |
| 提示行基线 / 行高 | 不用 `ReaderTipRowLayout` 的 FontMetrics 算法，改由 `header/footerPadding*` + `header/footerFontSize` 走 ArkUI `.padding/.fontSize` | 三槽先后关系、内边距、字号、颜色、分隔线与上游一致 | 基线级对齐（`headerBaseline`/`footerBaseline`/`extent`）不复刻；`ReaderTipRowLayout` 四个方法在本端无调用方 |
| 电池百分比 | `batteryInfo.batterySOC`（`@kit.BasicServicesKit`）代替上游 BatteryManager | 0..100 整数百分比 | 未验证：该 kit 导出名**未经构建验证**（本轮不能跑构建）；上游「充电中」等状态位未取 |
| 整书页数 | 传 `null`，走 formatter 兜底 | 与上游「未算出整书页数」时同一分支 | 上游有整书页数时本端显示本章页码，不是整书页码 |

---

## 5. 本轮改动清单

| 文件 | 改动 |
| --- | --- |
| `view/ReaderView.ets` | +5 行 import；+1 个模块级 `withAlpha()`；`pageBackground()` 接 `bgAlpha`；+12 个私有取值方法；+1 个 `@Builder tipRow()`；`build()` 插页眉/页脚两行 |
| `view/SettingsSheet.ets` | +1 个 `SLIDER_BG_ALPHA` kind、6 处派发分支、`updateBgAlpha()`、「背景与配色」区 1 行滑杆 |
| `feature/reader/core/PORTING.md` | 本文件（新建） |

**未改**：`feature/reader/core/**` 下任何 `.ets` 的算法（8 个模块逐字未动），`cases/`、`.refs/`、任何 git 写。

---

## 6. #366 W1：测量适配层替换（2026-12-15）

- **范围**：新增 `layout/ParagraphMeasurer.ets`（测量唯一入口）与 `style/ReaderParagraphStyleFactory.ets`（样式唯一产地）；
  **删除 `service/TextLayoutService.ets`（整文件 164 行）**；调用点 `service/ReaderContentBlockLayout.ets` 与
  `service/TxtBookParser.ets`（注释）改指新入口。`layout/ReaderPaginator.ets` 与 `core/model/**` **一行未动**。
- **单一真值**：`UIContext.getMeasureUtils().getParagraphs(styledString, { constraintWidth: LengthMetrics.px(w) })[0]`
  → `getLineCount()` / `getLineMetrics()` / `getHeight()` / `getLongestLine()`；逐字宽度仍是
  `MeasureUtils.measureText`（数字入参自 API 12 起是 **fp**，直接传 `style.textSizeFp`），与替换前逐项同值
  —— **逐字宽度契约不变**，回填后 block / item 结构与旧一致。
- **px 模型（硬约束，依据 #365 契约 + #361 W0 探针）**：字号 / 行高 / 字距一律走 `fp2px`（旧式
  `textSize × densityPixels` 只在 fontScale = 1 成立；`scaledDensity` 五档恒 3.5 不能当 fp 比例）；
  字距统一为渲染侧 fp 语义（旧式 `letterSpacing × fontSizePx` ≈ 7px 与渲染 0.1fp ≈ 0.35px 差 20 倍）；
  视口整数化只在 `ReaderView.onAreaChange`（area→px 换算点）做一次，进入 `ReaderPaginationConfig` 后不再取整。
- **线程**：测量必须在 UI 线程（taskpool 把 `UIContext` 传进子线程会退化成普通对象 → `TypeError`，W0 实测）；
  同一 `StyledString` 实例在字号档位变化后无需主动失效（W0 实测 cachedGp == freshGp）。
- **诚实口径（本层无 golden）**：既有整页 oracle（`cases/reader-paginator`，11 场景 / 291 项）只覆盖**分页装箱算法**，
  golden 的宽度 / 行高 / 基线全部由 harness 常量钉死，**不覆盖本层**，新测量层证明不了等价。可用证据只有两类：
  ① 逐字宽度与块结构按替换前逐项同值（代码可复算）；② 设备 `onMeasureSize` / 段落高度对拍读数（W2 接线后取值，
  本卡未验证）。**不得用「golden 全绿」宣称测量同源。**
- **lines / runs / images 的消费**：W1 只产出（`ReaderParagraphMeasurement`）不消费 —— 消费在 W2（段落高度对拍）与
  W4（run rect 位置类功能）；`images` 是段落内**行内**图片占位（正文链目前把图片当独立块，产品路径恒空，
  块级图片仍由 `service/ReaderContentBlockLayout.ets` 走 `ReaderMeasuredBlockImage`）。

---

## 7. #362 W2：渲染与测量同源（A′ 方案，2026-12-15）

- **范围**：`view/ReaderView.ets` 渲染侧重写（分页元素驱动 + `Text` + `TextController.setStyledString`）。
  `feature/reader/core/layout/ReaderPaginator.ets`、`core/model/**`、`core/style/**` **一行未动**。
- **删除（替换即删除，同一改动内）**：旧的 `pageRenderItems()`（只认 Text/Image）、`pageParagraphs()`（含每页
  `[ReaderPerf] renderParas` 日志，被 `paragraphSpacingFor` 每段调用 → O(P²) + P+1 行日志）、
  `paragraphSpacingFor()`、`pageHasImage()`、`imagePageItems()`、`lineHeightVp()`、`paragraphSpacingVp()`（⑦）。
- **① 同源**：文本单元的字号 / 行高 / 字距 / 对齐全部由 `ReaderParagraphStyleFactory` 出（测量与渲染同一份
  产出，不得各造一份）；`.fontSize/.lineHeight/.letterSpacing/.textAlign` 不再出现在正文属性链上，只留
  `.fontColor`（颜色不进排版）。分页那一份 `ReaderParagraphStyle` 由 `paginateChapter()` 存进
  `ReaderView.paragraphStyle`，渲染经 `renderStyle()` 读同一份 —— 渲染侧不再保留第二套 px / vp 公式。
- **② 全 element kind 消费**：`pageRenderItems()` 对 `ReaderElementKind` 每个取值都有分支 ——
  Text（按 `paragraphIndex` 并回段落；`emphasized` 段走 `forTitle()` 同源样式）/ Image /
  Spacer（空行）/ Rule（分隔线 + `overlayStyledUnderline` 页下划线，0 高叠加物，不让线宽累积成行距）/
  ParagraphMarker（段首装饰，0 高叠加）/ RoleCast / BgmScene / Review（文本标签占位，视觉规格另卡）/
  Action（上游语义是纯命中区不绘制，命中消费在 `ReaderPage.elementAt()`，本处只在 `[ReaderPerf]` 日志登记）。
  生产者现状：产品链路当前只有 Text / Image / Spacer 有生产者（`ParagraphMeasurer.buildTextBlocks` 不产
  decorations / inline RoleCast / BgmScene / Review；Rule 需要 `config.pageUnderline` 非空），
  其余分支是**显式消费点**（有分支、有登记），不是静默丢弃。
- **③ 空行通道**：分页给 `ReaderMeasuredBlockBlankLine` 留的高由 `Spacer` 元素按原高还给渲染；
  `splitParagraphs` 丢空段只影响滚动兜底路径，不再影响分页路径。
- **⑦ 单遍**：整页只做一次元素归组，只打一行
  `[ReaderPerf] page=<n> rows=<distinct 行顶数> y=<页内容底> contentBottom=<..> items=<..> undrawn=<..>`。
- **标题不再画两遍**：章首标题块本身就在 `page.elements` 里（`emphasized` 段），旧路径的
  `Text(this.currentTitle()) ` + `pageParagraphs()` 会把它画两次；现在只由元素渲染一次，且与
  `buildTitleBlock` 的测量同源（含 `titleMode===1` 的居中对齐）。
- **未验证（列账，交 device）**：设备对拍判据（`|Σ(段实测高) − 行盒高| ≤ 1px`、逐段行数相等、
  页面实测内容底 ≤ `contentBottomPx` 且 ≥ `contentBottomPx − lineHeight`）本卡只埋点、**未取值**。
  埋点：每个正文 `Text` 的 `.onAreaChange` → `[ReaderPerf] textMeasure page=/para=/h=/rowBox=/delta=/
  lines=/expLines=/gap=`；`lines` 取 `TextController.getLayoutManager().getLineCount()`（实测行数），
  `rowBox/expLines` 取分页元素 bounds（分页行盒口径）。
- **平台替身（回读口径，非上游语义）**：卡面写的 `onMeasureSize` 在 SDK 26.0.1 的普通组件上**不存在**
  （`openharmony/ets/component/common.d.ts:26511` 只有 `BaseCustomComponent.onMeasureSize`），
  故同语义回读改用 `onAreaChange`（实测高，vp→px）+ `LayoutManager`（实测行数）。
  「已查无」按签名索引纪律应回写 `docs/facts/sdk-signature-index.md`，该页不在本卡写域，留待证据页收口批。
- **可复算证据**：`bash scripts/build.sh` rc=0 / ERROR 0；`node scripts/gate-harmony-reach.mjs
  --product-tree --json`（须走 cmdline-tools hvigor shim）`pass=true arktsErrors=0`，阳性对照
  塞未声明符号 → `arktsErrors=1 hvigorExitCode=255`，撤掉回 0；`cases/reader-paginator` 291/291
  fidelity 100%、`cases/chinese-line-breaker` 205/205 fidelity 100%（`--no-cache` 真跑，`totalItems>0`）。

- **渲染单元生命周期（诚实口径）**：`pageRenderItems()` 每次 build 只跑一遍 O(P)，**不做单元缓存** ——
  图片解码结果会随后到达，缓存会把「[图片]」占位项冻结；每个 Text 单元的 `TextController` 随单元一起
  新建，ForEach 键 = 页 + `layoutRevision` + 文本，换页 / 换样式即换键换节点（旧控制器随旧节点失效，
  不做池化）。同一键的重复 build 不重绑（`setStyledString` 在 `.onAppear` 里只跑一次），样式变更必然
  伴随 `pages` 重算 → 新键 → 新节点 → 重新绑定。

---

## 8. #792 / 784-a：阅读器高亮数据生产层

- **新增（数据层）**：
  - `feature/reader/core/style/ReaderHighlightStyleMapper.ets`：`HighlightRule` → `ReaderCharacterStyle` / `ReaderStyleRange`；
    `styleOf` / `mapRules` / `rangesForLiteralRange` / `compile` / `mergeCharacterStyle` / `buildRuns(page)`。
    上游 `LegacyReaderStyleRangeMapper.kt` 的**高亮规则支路** + `ReaderChapterBlockMeasurer.kt` 的
    `ReaderTextStyle.merge(ReaderCharacterStyle?)` 逐行对齐；用户标记（`processes`）与角色气泡（`castBubbles`）
    不在本卡范围（见 `cases/reader-highlight-style/README.md`「转写面」）。
  - `feature/reader/core/style/ReaderPageUnderlineFactory.ets`：`ReadBookConfig` 的 underline 几何 → `ReaderPageUnderline`
    （上游 `LegacyReaderPaginationStyleFactory` pageUnderline 段；含 `Int.dpToPx` 向零截断与 `isImageBook` 短路）。
  - `data/repository/ReadStyleHighlightProducer.ets`：`HighlightRuleRepository.loadEnabled(configName)` → `mapRules` →
    `ReaderCharacterStyleResolver.compile`；`metricsFromConfig`（`ReadBookConfig` 的日/夜/墨水屏正文字色与 fallback）/
    `pageUnderlineFromConfig` / `pageRuns`。
- **测量入口透传**：`ParagraphMeasurer.buildTextBlocks` / `buildTitleBlock` 与
  `ReaderContentBlockLayout.buildBlocks` 新增可选 `compiledStyleRanges / basePosition / isTitle`；逐字
  resolve + merge 进 `ReaderMeasuredInlineItemText.style`（`markingId` 同透传）。默认参数不改变旧行为。
  `ReaderContentBlock` 新增 `chapterPosition` + `ReaderImageTags.parseWithPositions`；`ReaderView` 按语义坐标落位并
  把 compiled 传给测量；`paginateChapter` 接上 `pageUnderline`。
- **口径与限制**：
  - `bgAlpha` 是页面背景不透明度（§3.1 已接），不参与高亮底色换算；上游 `ReaderCharacterStyle.backgroundArgb`
    直接取 `HighlightRule.bgColor`。
  - 背景图位图尺寸 / `.9.png` 自动切线经 `ReaderHighlightBackgroundPort` 注入（默认 null → 0×0 / null，
    等价上游拿不到位图时 `withBitmapSize` 的短路）；平台替身登记见 `docs/known-deviations.md`「阅读器高亮数据生产层」。
  - 逐字宽度仍按正文基础样式测（`ParagraphMeasurer.charWidthPx`），规则的字号偏移/字重/字体只进样式不进宽度；
    这是测量适配层的已知边界，本卡未改测量核心（`cases/reader-highlight-style` 不覆盖 UI 测量层）。
  - 规则变更（DB）需重新 `loadChapter` 才刷新；配置（主题/下划线/字色）变更由 `rebuildHighlightStyleRanges` 同步重编译。
- **证据**：`cases/reader-highlight-style`（6 场景 / 81 项，fidelity 100%，s4 `textBackgroundRuns` / `mergeBackgroundBounds` /
  `underlineRuns` 均非空）。`ReaderView` 已接数据生产与页下划线，**ArkUI 逐字分段绘制仍待接**（见 §2.2）。
