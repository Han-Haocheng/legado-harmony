# reader-paginator（第三层 · 渲染核心，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/feature/reader/core/layout/ReaderPaginator.kt`（1075 行，含 `object ReaderPaginator` 与推送式 `ReaderPaginationSession`）。
转写产物：本 case 内 `src/store.ts`（分页会话 + 页/元素模型 + 九宫格几何辅助）与 `src/lineBreaker.ts`（断行核心，与 chinese-line-breaker 切片同源）
→ `out/case/reader-paginator/ets/{store,lineBreaker}.ets`。

这是阅读器的**整页 oracle**：输入是「已测量的 block 列表」（`ReaderMeasuredBlock` 构造器，宽度由 harness 钉死），
输出是「整章全部页 + 每页元素列表」。它补的是此前只有边界修复标量举证的缺口——现在有 291 项整页证据。

## 范围

- 判层：第三层（渲染核心，Q1「算位置」）→ 逐行 1:1，不接受组件重建。判据见 `harmony/docs/arkts-three-layer-spec.md` §1/§2。
- 侦察实测（`extract-closure --root <repo>/app --entry .../layout/ReaderPaginator.kt`）：`closureMode=minimal`、`files=7`、
  `effectiveIncludeLoc=2014`、`unresolved=2`（全 `kind=external`：`kotlin.math.max` / `kotlin.math.roundToInt`）、`manualExtractions=2`；
  闭包内无 `tools/` 路径，不需要 3b 去污染。
  七文件：`ChineseLineBreaker.kt`(283) / `ReaderChapterBlockMeasurer.kt`(816) / `ReaderPaginator.kt`(1075) / `ReaderBookmarkBadge.kt`(41) /
  `ReaderEmphasisUnderlineRun.kt`(53) / `ReaderPage.kt`(449) / `ReaderCharacterStyle.kt`(113)。
  `ReaderChapterBlockMeasurer.kt` 是 boundary：闭包只收它的两条声明（`ReaderParagraphDecorationKind` / `ReaderParagraphDecoration`），
  以 `--manual-extractions` 的内联 content 注入（逐字复制声明，见「证据边界」）。
- 闸门：3c 外部库族未命中（未解析 2 项，都是 Kotlin stdlib，无 Gson/OkHttp/Hutool 面）；3d 自研耦合未命中
  （`manualExtractions=2 < 8`、无 object 单例 / Room / Koin 行为依赖、coupled 面只有测量类 boundary）。
- ROI v3：门 A 不过（`autoLines=0`，第三层要求逐行人工转写，不承诺自动转写）；门 B 过（body 2014 ≥ 80、桩 2 条 ≤ 2×7）。
- 形状（**本 case 的关键裁口**）：harness 只消费 `ReaderParagraph` / `ReaderMeasuredInlineItem` / `ReaderMeasuredBlock` 构造器，
  **不复刻** `ReaderChapterBlockMeasurer` 的 816 行测量面，全程无 `Paint` / `StaticLayout` / `Canvas` 符号（出现即说明进错面）。
  宽度、行高、基线、内缩全部由 harness 常量给定，因此 JVM 与 Node 两侧逐字节一致。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 11 场景 / 291 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=2f907e801020…` |
| verify-fidelity | fidelity 100%（291/291 项、11/11 场景），missingScenarios 0，totalItems 291（非 NO_ITEMS） |
| replay | `node --experimental-strip-types src/replay.ts` 输出 291 项，与 golden 同 sha256（`2f907e801020…`） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 2 文件、`transforms=0`、`excludedFiles=0`、输出 `store.ets` / `lineBreaker.ets` |
| case.ts | 5 stage 全 PASS，counts fail 0 / skip 0 |

## 覆盖的整页分支（11 场景）

| 需求 | 场景 | 断言到的东西 |
|---|---|---|
| 单页纯文本 | `s01_single_page` | 游标从 `paddingTopPx` 起步、首行缩进 2 字、6 个 Text 元素落位 |
| 多页分页 | `s02_multi_page` | 90 字 / 每行 7 字 → 2 页；换页时 `y` 复位、`contentBottomPx` 按 `pageExtents - paddingBottom` 递减 |
| 两端对齐 | `s03_justify_words` | JUSTIFY + `justifyAtWordBoundaries`：词间空格分掉剩余宽（`wordSpaceExtra`），最后一行的 `shouldJustify` 为假 |
| 标题段三级间距 | `s04_title_segments` | `titleTopSpacingPx` / `titleBottomSpacingPx` / `titleSegmentSpacingPx × titleSpacingScale`，含「标题接标题」与「标题接正文」两条路径 |
| 独立图三模式 | `s05_images` | `CONTAIN_NO_UPSCALE` / `FIT_WIDTH` / `FIT_PAGE`、`pageBreakBefore/After` 的单图竖向居中、START/CENTER/END 水平对齐 |
| 行内项撑行高 | `s06_inline_items` | 行内图 + 角色胶囊（按 `profiles` 补 `avatarUri/characterId`）+ 配乐胶囊；`\uFFFC` 与零字符占位对 pageText 的不同贡献 |
| 空行 / 分隔线 / 段首装饰 | `s07_blank_rule_decoration` | `BlankLine`（含行距倍率）、`Rule`（带/不带 `chapterPosition` 的 Spacer）、QUOTE 竖线与 BULLET 圆点（含 `label` 分支） |
| 双栏 + 页下划线 | `s08_two_columns` | `columnCount=2` 的 `columnStridePx` / `contentWidthPx`、`PageBreak` 推栏、`extendToColumn` 的下划线延伸整栏 |
| 连续滚动 | `s09_continuous_scroll` | 页高改为排版游标、章末页加 `chapterEndPaddingPx`、`textBottomJustify` 把行摊开并计入页高 |
| 逐字富文本 | `s10_rich_style` | 命中字距（`matchSpacingBefore/AfterPx`）、命中行距（`linePadTop/BottomPx`）、九宫格四边外扩（`frameTop/Bottom/Left/RightPx`）、下划线与虚线参数、阴影、删除线、原生下划线、`link` / `markingId` |
| 整页标题竖向居中 | `s11_title_page_center` | `titlePageCenterVertical` 只在「首页且只有标题」时整体下移，位移回写进 `scrollExtentPx` |

## 元素字段集

整页输出是元素列表，**字段集与精度在写 harness 之前就定死**（本 case 的裁定），两侧（`harness/Main.kt` 与 `src/replay.ts`）逐字同构。

编码基元：

| 类型 | 写法 | 说明 |
|---|---|---|
| 浮点 | `h` + 8 位小写十六进制 | **f32 原始位模式**（`Float.floatToRawIntBits` / `DataView.setFloat32`），不做十进制舍入，避免精度抖动 |
| 颜色 | `x` + 8 位十六进制 | 无符号 ARGB；`null` 输出 `-` |
| 整数 / 长整数 | 十进制 | `revision` / `layoutRevision` 按长整数 |
| 布尔 | `0` / `1` | |
| 文本 | 转义后原样 | 反斜杠 → `\\`、竖线 → `\p`、分号 → `\s`、逗号 → `\c`、换行/回车/制表 → `\n` / `\r` / `\t`、其余控制字符 → `\uXXXX` |

行格式（`|` 分隔；bounds 记作 `h,h,h,h`）：

- `P`（页头）：`chapterIndex | pageIndex | widthPx | heightPx | contentTopPx | contentBottomPx | contentLeftPx | contentRightPx | scrollExtentPx | revision | layoutRevision | chapterTitle | text | elementCount`
- `T`（文字）：`bounds | baselinePx | value | style | selected | emphasized | readAloud | searchResult | emphasisUnderline | link | markingId | chapterPosition | paragraphIndex | bgFrameTopPx | bgFrameBottomPx | bgFrameLeftPx | bgFrameRightPx | continuesBackgroundRun`
- `I`（图）：`bounds | source | action | chapterPosition | inline | touchBounds`
- `C`（角色胶囊）：`bounds | name | voicePoolLabel | avatarUri | assigned | voiceEffectMark | quoteOrdinal | characterId | chapterPosition`
- `B`（配乐胶囊）：`bounds | paragraphIndex | poolName | trackName | chapterPosition`
- `S`（Spacer）：`bounds | chapterPosition | paragraphIndex | semanticLength`
- `M`（段首装饰）：`bounds | colorArgb | strokeWidthPx | circular | label | textSizePx`
- `U`（分隔线 / 页下划线）：`bounds | colorArgb | widthPx | dashed | dashOnPx | dashOffPx | overlayStyledUnderline`
- `E`（Review）/ `A`（Action）：行格式已定义，但**分页器不产生**这两类元素，本切片不可达、不构成覆盖。

`style` 是分号分隔的 20 个字段（顺序固定）：
`colorArgb;fontSizePx;fontPath;fontWeight;italic;backgroundArgb;borderColorArgb;borderWidthPx;borderRadiusPx;underline;shadow;backgroundImage;fontFamily;linearText;strikeThrough;nativeUnderline;matchSpacingBeforePx;matchSpacingAfterPx;linePadTopPx;linePadBottomPx`

嵌套字段再按逗号展开：

- underline = `mode,colorArgb,widthPx,offsetPx,svgPath,dashOnPx,dashOffPx,waveAmplitudePx,waveLengthPx,doubleLineGapPx`
- shadow = `colorArgb,radiusPx,dxPx,dyPx`
- backgroundImage = `source,fit,scale,ninePatchLeft,ninePatchRight,ninePatchTop,ninePatchBottom,lengthOffsetLeftPx,lengthOffsetRightPx,contentInsetLeftPx,contentInsetRightPx,contentInsetTopPx,contentInsetBottomPx,contentBandHeightPx`
- emphasisUnderline = `colorArgb,widthPx,bottomOffsetPx`
- 缺省值一律输出 `-`（如 backgroundImage 为 `-`）。

为什么是位模式而不是定点：分页里有 5 处单精度运算链（`x` 逐字推进、`naturalWidth`、`justifyGap`、`frameTopPx`、`y` 累加），
十进制舍入会把「同一算式在 f32 与 f64 下的 1 ULP 差异」抹平——实测 s03 出现过一次 `0x435f5556` vs `0x435f5555`（1 ULP），
若用 4 位小数会被静默吃掉。位模式把这类差异全部暴露，因此 TS 侧必须在每个运算节点取 `Math.fround`（代码里记作 `F(...)`）。

## 转写面（重要）

本切片按 `s-tier-slice-loop.md` 步 11b 做**闭包子集转写**：只转被测主体（分页器）真正消费的声明。

**已转写（受 golden 覆盖）**

| 上游 | 行数 | 落点 | 说明 |
|---|---|---|---|
| `ReaderPaginator.kt` | 1075 | `src/store.ts` | paginateBlocks / ReaderPaginationSession / ReaderPaginationConfig / ReaderPageUnderline / ReaderMeasuredBlock / ReaderMeasuredInlineItem / ReaderCastOptions(Profile) 全部逐行 1:1 |
| `ChineseLineBreaker.kt` | 283 | `src/lineBreaker.ts` | 与 chinese-line-breaker 切片同一份转写（该切片 19 场景 / 205 项自证），本切片经分页路径再证一次 |
| `ReaderPage.kt` | 449 | `src/store.ts` | 只转分页器读写的部分：ReaderRect / ReaderElement 八类 / ReaderPage / ReaderTextStyle / ReaderTextBackgroundImage 与 frameTop/Bottom/Left/RightPx、verticalScalePx、bandOverhangPx |
| `ReaderEmphasisUnderlineRun.kt` | 53 | `src/store.ts` | 只转 `data class ReaderEmphasisUnderline`（分页器把它透传进 ReaderPage.emphasisUnderlineStyle） |

**未转写（不得宣称有 golden 覆盖）**

1. `ReaderCharacterStyle.kt`（113 行）：分页器只把它当类型（ReaderCastOptions.bubbles: Map<String, ReaderCharacterStyle>），
   全程不读其中任何字段；ReaderCharacterStyleResolver.compile/resolve 与 ReaderCompiledStyleRanges **未转写，无 golden 覆盖**。
2. `ReaderEmphasisUnderlineRun.kt` 的三个回溯函数（emphasisUnderlineRuns / emphasisUnderlineRunsFor / underlineRuns）：
   分页器只透传样式对象、不调用它们；**未转写，无 golden 覆盖**（整行下划线的行分组语义不在本切片证据内）。
3. `ReaderBookmarkBadge.kt`（41 行）：分页器完全不读；**未转写，无 golden 覆盖**。
   它的 `import androidx.compose.runtime.Stable` 与 `@Stable` 在 Kotlin 侧用 `--manual-extractions.replacements` 机械剥离（不 stub 注解）。
4. `ReaderChapterBlockMeasurer.kt`（816 行）：整块测量面**不转写**。只把它声明的 `ReaderParagraphDecorationKind`（enum，2 值）与
   `ReaderParagraphDecoration`（5 字段，逐字复制）以 `--manual-extractions` 的内联 stub 引入 Kotlin 闭包；
   这两个声明是纯数据（行为由 golden 覆盖），**测量逻辑不受覆盖**。
5. `ReaderPage` 中分页器不写入的字段：decoration、searchStart / searchEndInclusive / searchIsTitle、readAloudParagraphIndex、isPlaceholder、
   以及 `inlineImagesPreserveScrollLine` 的绘制语义——页构造里取默认值或只透传引用，**未在 TS 侧建模，无 golden 覆盖**。
6. `ReaderElement.Review` / `ReaderElement.Action`：分页器不产生，行格式保留但不可达（不算覆盖）。

## 证据边界

- golden 由**真实上游 Kotlin 源码**经 kotlinc 编译执行产出（11 场景 / 291 项，两次运行逐字节一致），不是桩替身的自证。
- 但闭包**不是零桩**：ReaderParagraphDecorationKind / ReaderParagraphDecoration 是内联 stub（逐字复制声明，无行为差异），
  ReaderBookmarkBadge 的 `@Stable` 被机械剥离。因此本 case 证明的是「分页器 + 断行 + 页/元素模型」这一层的等价，
  **不等于与原 Android 渲染链整体等价**：测量面（Paint / StaticLayout）、九宫格位图尺寸换算（`withBitmapSize`，读真实位图宽高）、
  绘制与命中测试都不在证据面内。
- ReaderPage.decoration（页眉页脚、书签角标）只在配置里占位，未进元素列表。

## 复现

工具为**全局 CLI**（`apk2hap-cli@0.2.0`，入口 `$HOME/.local/bin/apk2hap`；**仓内已无 `harmony/tools/apk2hap` 副本**），`<refs>` 换成可写的 refs 根
（**空目录即可**，prepare 会自举闭包）。外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）：

```bash
# 工具为全局 CLI（apk2hap-cli@0.2.0），仓内无副本；单步 prepare/replay 的相对路径以 harmony 为根
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
cd <repo>/harmony

# 0) 闭包自举 + harness 就位（全新空 <refs> 也能跑）
node cases/reader-paginator/prepare.mjs --refs <refs>
#    期望：closureMode=minimal / files=7 / unresolved 全 external / manualExtractions=2 / stubsInClosure=false

# 1) golden 双跑稳定（真实 Kotlin 编译执行）
"$APK2HAP_BIN" gen-golden --lang jvm \
  --src <refs>/b1/reader-paginator/closure-min \
  --main <refs>/b1/reader-paginator/closure-min/Main.kt \
  --manual-extractions cases/reader-paginator/manual-extractions.json \
  --out out/case/reader-paginator/golden --json
#    期望 exit 0、stable=true、runs=2、291 项

# 2) 重放 + 保真
node --experimental-strip-types cases/reader-paginator/src/replay.ts > out/case/reader-paginator/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/reader-paginator/golden.json \
  --actual out/case/reader-paginator/actual.json --json
#    期望 fidelityPct=100、missingScenarios=0、totalItems=291

# 3) ArkTS 适配残留（只喂 store-only，不要把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/reader-paginator/src/store-only \
  --out out/case/reader-paginator/ets --ets \
  --report out/case/reader-paginator/adapt-report.json --fail-on-residual
#    期望 exit 0、residuals=0

# 4) 切片自验（5 stage）
"$APK2HAP_BIN" case --case "<repo>/harmony/cases/reader-paginator" --refs <refs> --json
#    期望 pass=true、counts.fail=0、counts.skip=0
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

一道门禁：`node harmony/scripts/gate-harmony-slice.mjs --case reader-paginator --refs <refs> --json`（rc=0、三阶段 PASS）。

## 口径备忘（别混用）

- **结构覆盖率**与**等价覆盖率**是两个数，见 `harmony/AGENTS.md` §4.3；本页只谈等价（golden + verify-fidelity）。
- 本 case 的 `src/store.ts` 比上游分页器（1075 行）长，差额来自显式类型标注、`F(...)` 单精度包装，
  以及把 `ReaderPage.kt` 的模型与几何辅助并入同一文件——**不是**新增语义。
