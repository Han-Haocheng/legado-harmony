# reader-highlight-style（#792 / 784-a · 阅读器高亮数据生产层，1:1 面）

> 范围：`HighlightRuleRepository.loadEnabled` + `ReadBookConfig` → `ReaderHighlightStyleMapper`
> → `ReaderCharacterStyleResolver.compile()` → `ReaderTextStyle.merge` → 页元素 →
> `textBackgroundRuns` / `mergeBackgroundBounds` / `underlineRuns` 非空。
> 上游 pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。
> 本 case 是**数据生产层**证据；渲染消费（`ReaderView` 按 run 分段绘制 / ArkUI StyledString+ContainerSpan）不在本卡。

## 期望读数

| 项 | 数字 |
| --- | --- |
| golden 场景 / 项 | 6 场景 / 81 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=8e09ca578daf…` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`、`sameItems=81`、`totalItems=81`、`missingScenarios=0`、`sameScenarios=6` |
| replay | 6 场景 / 81 页；`textBackgroundRuns=1 / backgroundBands=1 / underlineRuns=1`（s4 非空） |
| 产品钉 | 14 文件显式 sha256（`src/prepare.mjs`，`check-case-pin-drift --changed` 依赖） |
| 边界 stub | 7 条内联（`manual-extractions.json`；< 3d 硬闸 8） |

## 覆盖的场景（6）

| 场景 | 断言到的东西 | 上游依据 |
| --- | --- | --- |
| `s1_rule_style` | 9 条规则的 `styleOf` 全字段：字色/底色/边框成对/下划线 7 模式颜色兜底（规则色→字色→ReadBookConfig.textColor）/字体字重斜体字号偏移/命中字距（<=0 归 0）/行距/背景图手动九宫格+自动 .9 切线+空白背景图 | `LegacyReaderStyleRangeMapper.kt` `styleOf` / `toReaderStyle` / `backgroundImageSize` |
| `s1b_literal_ranges` | `rangesForLiteralRange` 的三段拆分（首字带 before / 段内 / 末字带 after）与空区间返回空 | `LegacyReaderStyleRangeMapper.kt` `rangesForLiteralRange` / `matchRanges` |
| `s2_map_ranges_compile` | `mapForRules` 18 个区间：targetScope ALL/TITLE/BODY、disabled 规则不进 enabled 下标、非法正则与零长匹配跳过但下标照常消耗、重叠规则按 priority 后者胜；`ReaderCharacterStyleResolver.compile` 逐位 body/title 解析 + 越界 null | `LegacyReaderStyleRangeMapper.kt` `map` 规则循环 / `ReaderCharacterStyle.kt` compile/resolve |
| `s3_merge_text_style` | `ReaderTextStyle.merge(ReaderCharacterStyle?)`：null/空覆盖保持底样式、部分覆盖、边框三件套成对、下划线/字体覆盖、字号偏移下限 1、命中间距/行距取 max | `ReaderChapterBlockMeasurer.kt` `ReaderTextStyle.merge` |
| `s4_runs_non_empty` | 规则→compile→逐字 merge→`ReaderPage`，三个 run 函数**均非空**（背景图 run 1 条 / 背景色带 1 条 / 下划线 run 1 条），并核对 bounds/图像/边框/下划线全字段 | `ReaderTextBackgroundRun.kt` / `ReaderBackgroundBounds.kt` / `ReaderUnderlineRun.kt` |
| `s5_page_underline_config` | `ReadBookConfig` underline 几何 → `ReaderPageUnderline`：underline=false/image 书=null、高度、padding-10 的 Int.dpToPx 向零截断、extend、虚线（eInk 压掉）、base/ratio、夜/日色 | `LegacyReaderPaginationStyleFactory.kt` pageUnderline 段 / `ReadBookConfig.kt` `curUnderlineColor` |

## 产品改动（被本 case 重放/钉住）

- `entry/src/main/ets/feature/reader/core/style/ReaderHighlightStyleMapper.ets`：新增。`styleOf` / `toReaderStyle` 级换算、`mapRules`、`matchRanges/rangesForLiteralRange`（private/public 按上游）、`compile`、`mergeCharacterStyle`、`buildRuns(page)`（`textBackgroundRuns`/`mergeBackgroundBounds`/`underlineRuns` 的消费入口）。
- `entry/src/main/ets/feature/reader/core/style/ReaderPageUnderlineFactory.ets`：新增。`ReadBookConfig` underline 字段 → `ReaderPageUnderline`（含日/夜色解析与兜底）。
- `entry/src/main/ets/data/repository/ReadStyleHighlightProducer.ets`：新增。`HighlightRuleRepository.loadEnabled(configName)` → `mapRules` → `ReaderCharacterStyleResolver.compile`；`metricsFromConfig` / `pageUnderlineFromConfig` / `pageRuns`。
- `entry/src/main/ets/feature/reader/core/layout/ParagraphMeasurer.ets`：`buildTextBlocks` / `buildTitleBlock` 可选收 `ReaderCompiledStyleRanges + basePosition + isTitle`，逐字 `mergeCharacterStyle` 并透传 `markingId`（不传 = 旧行为）。
- `entry/src/main/ets/service/ReaderContentBlockLayout.ets`：`buildBlocks` 可选透传 `compiledStyleRanges/isTitle`，按每个 `ReaderContentBlock.chapterPosition` 落语义坐标（缺省 0 = 旧行为）。
- `entry/src/main/ets/reader/model/ReaderContentBlock.ets`：新增 `chapterPosition` 与 `ReaderImageTags.parseWithPositions`（图片标签占 1 个语义字符、换行/空白按字符推进）。
- `entry/src/main/ets/view/ReaderView.ets`：`loadChapter` 经 `HighlightRuleRepository.loadEnabled(ReadBookConfig.durConfig().name)` + `ReadStyleHighlightProducer.produce` 产 compiled 样式区间，`measuredBlocks` 把 compiled 传给标题/正文测量；`buildRenderSegments` 按 `ReaderChapterSource` 语义坐标落 `ReaderContentBlock.chapterPosition`；`paginateChapter` 把 `ReadBookConfig` underline 几何写成 `ReaderPaginationConfig.pageUnderline`（`underline=false` 默认不改变行为）；规则读取失败只降级无高亮、不阻塞章节。
- `entry/src/main/ets/feature/reader/core/PORTING.md`：同步 #792 数据生产层状态（4 类 run 的「未接」改为「数据已产出、渲染未接」口径）。

## 重放与行为断言

`src/scenarios.ts` 用 `node --experimental-strip-types` 直接跑 `.tmp/tree` 里的产品 `.ets→.ts` 真身，
并额外 `await checkProducerWiring()`（不进 golden，退出码断言）：
- 假仓储 `loadEnabled` 收到 configName 并返回规则 → `produce` 走通；
- `metricsFromConfig` 的日/夜/墨水屏正文字色与 fallback（`textColorNight`/`textColorEInk`）解析；
- `pageUnderlineFromConfig` 的 `underline=true/height=2/padding=15/extend/dotted` 换算；
- `pageRuns(page)` 三个列表均非空；`compiled.resolve(0)` 非空、`resolve(2)` 为 null。

## 转写面（重要）

1. **上游 `LegacyReaderStyleRangeMapper.map()` 的用户标记（`processes` → `BookContentProcessEngine`）与角色气泡（`castBubbles` → `CastMarkers`）两条支路不在 #792 范围**，`ReaderHighlightStyleMapper.mapRules` 只实现高亮规则循环；`s2` 只证规则循环的 target/优先级/正则语义。README 不得宣称标记/气泡已覆盖。
2. `LegacyReaderStyleRangeMapper` 的平台读取（`ReaderTextBackgroundLoader.load/dimensions/nineSliceFractions`）在 golden 与产品回放中都是确定性替身（尺寸 80×40 / 66×26 / 20×10，自动切线 0.25/0.25/0.5/0.25）；产品 `ReaderHighlightBackgroundPort` 未注入时 dimensions=0×0、自动切线=null（等价上游拿不到位图）。真实 Android 读图/降采样不在本 case 覆盖。
3. `ReaderTextStyle.merge` 上游是 `ReaderChapterBlockMeasurer.kt` 内私有扩展，本 case 以 `upstream/ReaderTextStyleMerge.kt` 逐行照抄抽出（仅去 private）；`ParagraphMeasurer` 的 UI 测量适配（UIContext/measureText）无 golden（PORTING.md §6 口径），本 case 只证纯数据生产与 merge 后逐字样式（含 `markingId` 透传路径可达）。
4. `s4` 的 `ReaderPage` 元素由 harness/重放按固定几何（10px/字、行高 20px）构造，不经 `ReaderPaginator` 装箱；因此证明的是「规则→分页元素样式→三个 run 非空」，分页装箱等价仍由 `cases/reader-paginator` 单独持有。
5. 上游映射的自动九宫格只在 `manualNineSlice=false` 且 `.9.png` 时取；产品回放用端口替身同值，未验证真实读图。

## 平台替身登记（C 类候选，已同步 docs/known-deviations.md）

| 项 | 替身做法 | 可证范围 | 失效范围 |
| --- | --- | --- | --- |
| 背景图位图尺寸 / .9 切线 | `ReaderHighlightBackgroundPort`（默认 null → 0×0 / null）；golden stub 与产品端口 test double 同值 | 九宫格切线字段换算、`withBitmapSize` 的整数/取整/夹取分支 | 真实 Android 图片解码、降采样尺寸、自动 .9 引导边读取 |
| dp/sp 换算 | golden stub 钉 density=2.5、scaledDensity=3；产品 `ReaderHighlightStyleMetrics` 由调用方注入 | 换算值与 Int.dpToPx 向零截断 | 真实设备密度 / 字体缩放档位（UI 侧未接入本卡） |

## 复现命令

```bash
node cases/reader-highlight-style/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/reader-highlight-style/closure \
  --main .tmp-work/refs/reader-highlight-style/closure/Main.kt \
  --manual-extractions cases/reader-highlight-style/manual-extractions.json \
  --out out/case/reader-highlight-style/golden --json
node --experimental-strip-types cases/reader-highlight-style/src/scenarios.ts
apk2hap verify-fidelity --golden cases/reader-highlight-style/golden.json \
  --actual out/case/reader-highlight-style/actual.json --json
```

## 证据边界

- golden 来自上游 `pin 2e2c63c` 的 6 个真实文件 + 3 个逐行手工抽取件 + 7 个边界 stub；不是整棵上游运行环境。
- s4 的页元素与 s5 的配置为确定性构造；无真机/模拟器实测（本卡数据层，不含 UI 渲染）。
- 产品 `.ets` 重放仅证明 ETS 语义等价（Node strip-types），不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）。
