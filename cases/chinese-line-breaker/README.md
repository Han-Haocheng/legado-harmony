# chinese-line-breaker（第三层 · 渲染核心，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/feature/reader/core/layout/ChineseLineBreaker.kt`（283 行，`class ChineseLineBreaker`）。
转写产物：本 case 内 `src/chineseLineBreaker.ts`（420 行，1:1 逐行）→ `out/.../ets/chineseLineBreaker.ets`。

这是全仓第一条「零外部符号 + 纯几何算法」样本：闭包只有 1 文件、未解析符号 0、无桩（manualExtractions=0），
golden 由**真实上游 Kotlin 源码**经 kotlinc 编译执行产出，不是桩替身。

## 范围

- 判层：第三层（渲染核心，Q1「算位置」）→ 逐行 1:1，不接受组件重建。判据见 `harmony/docs/arkts-three-layer-spec.md` §1/§2。
- 侦察实测（`extract-closure --root <repo>/app --entry ...ChineseLineBreaker.kt`）：`closureMode=minimal`、`files=1`、`effectiveIncludeLoc=283`、`coupled=0`、`unresolved=0`、`manualExtractions=0`；闭包内无 `tools/` 路径，故不需要 3b 去污染。
- 闸门：3c 外部库族未命中（未解析 0 项，无 Gson/OkHttp/Hutool 面）；3d 自研耦合未命中（manualExtractions 0 < 8、coupled 0 文件、无 object/Room/Koin 依赖）。
- ROI v3：门 A 不过（`autoLines=0`，本切片按第三层要求逐行人工转写，不承诺自动转写）；门 B 过（body 283 ≥ 80、桩 0 文件 ≤ 2×1、evidence 成本低于 2.0×）。
- 形状：构造入参 = `clusters`（cluster 串表）+ `widthsPx`（每个 cluster 的像素宽度）+ 行宽/字宽/字距/首行宽/缩进。**宽度由调用方给**，
  本文件不读字体、不读 locale、不读系统宽度表 —— 这正是它能在 JVM 与 Node 两侧逐字节复现的原因。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 19 场景 / 205 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=3008a3c3548ceffa…` |
| verify-fidelity | fidelity 100%（205/205 项、19/19 场景），missingScenarios 0，totalItems 205（非 NO_ITEMS） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 1 文件、`transforms=0`、仅 1 条 `extension-rename` |
| case.ts | 5 stage 全 PASS，counts fail 0 / skip 0 |

## 覆盖的几何分支（19 场景）

需求点与场景一一对应，全部走同一条 `breakLines()` 路径：

| 需求 | 场景 | 断言到的东西 |
|---|---|---|
| 空串 | `s01_empty` | `clusters=[]` 时提前返回，`ch=[0]`、`n=0` |
| 单字符 | `s02_single` | 恰好等于行宽 / 远小于行宽 / 拉丁 / 单个空格四种 |
| 单字符超宽 | `s03_overflow_single` | 上游先产一条零宽行（`wpx=0,100`）再补一行，属**上游行为照抄** |
| 纯中文 + 宽度恰在字符边界 | `s04_cjk_exact` | w=300（3 字整行）/ w=250 / w=101 |
| 中英混排 | `s05_mixed` | w=300 / w=180，含拉丁整词回退 |
| 标点避头尾（行首禁则） | `s06_punct` | 全角 `，。！` 与半角 `,.`；收尾标点不落行首 |
| 行尾禁则（开引号不留行尾） | `s07_opening` | `“` 被带到下一行行首 |
| 超长不可断 token | `s08_long_token` | 拉丁长词与长数字串，整词比行宽还长时退回逐字断 |
| 拉丁整词回退 + 开标点（#2449） | `s09_latin_word` | `[Energy]` 不被拆成 `[E\|nergy`；开标点串贴行首时按字断 |
| 撇号留在单词里 | `s10_apostrophe` | `don't` / `it's` 不被当引号对 |
| 词间空格只能留行尾 | `s11_space` | `keepSpaceAtLineEnd` 分支；行首不出现空格 |
| 首行缩进 + 首行独立宽度 | `s12_indent` | `firstWidthLimit` 与 `indentCharacters` |
| 字距 | `s13_letter_spacing` | `widthLimit = widthPx + letterSpacingPx` |
| 悬挂（HANG） | `s14_hang` | 全角标点留在本行、行宽超出右边界（`wpx=100,300`） |
| 回退（REWIND） | `s15_rewind` | `needsRecheck` + 回退到更早的非标点边界 |
| 多段文本连续断行 | `s16_multi_paragraph` | 三段独立构造，互不串行 |
| 禁断点位图 | `s17_forbidden` | `isForbiddenBreakAt`（分页侧复用同一谓词），含 `symmetricRoles==CLOSE` 分支 |
| 代理对 | `s18_surrogate` | 超 BMP 字符算 1 个 cluster、2 个字符，`ch/che` 偏移跟着走 |
| 极窄行宽 | `s19_narrow` | 每行一字 |

每行输出的字段：`case=` 头行给出 `ch`（字符起点）/ `cl`（cluster 起点）/ `wpx`（行宽）/ `nonint`（非整宽度位置，正常为空）/ `fb`（禁断点位图）；
随后每个物理行一条 `L<i>`，带 `cs/ce`（cluster 区间）、`ch/che`（字符区间）、`w`、`t`（行文本）。

## 复现

工作目录：`cd <repo>/harmony`（`cases` 与 `harmony/cases` 是同一真身的符号链接）。${refs} 换成任意可写 refs 根
（本机实际用 `harmony/.tmp-work/chinese-line-breaker/refs`，因为 `/mnt/d` 对子代理只读）。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

# 1 自举：闭包缺失时就地跑 extract-closure（参数与 case.json 的 note 同源），
#   然后体检（minimal / 1 文件 / unresolved=0 / entry 在列，任一不符 exit 2），
#   再把 Main.kt 拷进闭包、同步 src/store-only。全新空 refs 目录实测：
#   rc=0、closureSource=extracted、closureMode=minimal、files=1、includeLoc=283、unresolved=0。
node cases/chinese-line-breaker/prepare.mjs --refs ${refs}

# 2 golden（必须串行：与其它切片共用一把 kotlinc 锁，本机内存紧张）
flock ${refs}/../.kotlinc.lock -c \
  'apk2hap gen-golden --lang jvm --src ${refs}/b3/chinese-line-breaker/closure-min \
     --main ${refs}/b3/chinese-line-breaker/closure-min/Main.kt \
     --out out/case/chinese-line-breaker/golden --json'

# 3 重放 + 保真
node --experimental-strip-types cases/chinese-line-breaker/src/replay.ts > out/case/chinese-line-breaker/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/chinese-line-breaker/golden.json \
  --actual out/case/chinese-line-breaker/actual.json --json

# 4 适配（只吃 src/store-only，禁把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/chinese-line-breaker/src/store-only \
  --out out/case/chinese-line-breaker/ets --ets \
  --report out/case/chinese-line-breaker/adapt-report.json --fail-on-residual

# 5 切片门禁
node ../../harmony/scripts/gate-harmony-slice.mjs --case chinese-line-breaker --refs ${refs} --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

## 转写面（重要）

本切片按 s-tier-slice-loop 步 11b 只转「被测主体」：`ChineseLineBreaker` 一个类（含 companion object 的两个谓词）。

闭包实测只含 1 文件（283 行），**全部转写完毕**，没有未转文件，也没有桩（`manual-extractions=0`，本 case 不带 `stubs/` 目录）。
逐行对位关系：

| 上游 | 转写 | 说明 |
|---|---|---|
| `class ChineseLineBreaker(...)` | `export class ChineseLineBreaker` | 构造参数顺序、默认值 `firstLineWidthPx = widthPx` 一致 |
| `init { require; classifySymmetricMarks(); breakLines() }` | 构造函数尾部同序 | `clusters.size == widthsPx.size` 校验保留 |
| `lineStarts/lineClusterStarts/lineWidthsPx/lineCount` | 同名 getter | 返回防御性副本（与 Kotlin `toIntArray()/toFloatArray()` 同语义） |
| `classifySymmetricMarks()` | 同名方法 | `mutableSetOf` → `Array<string>` + indexOf/splice（只按值增删，语义等价） |
| `isOpeningAt/isClosingAt/isForbiddenBreakAt` | 同名方法 | `isForbiddenBreakAt` 为 public（上游 internal，分页侧会复用） |
| `breakLines()` | 同名方法 | 两个局部函数 `carryFrom/compressibleAt` 同名；`Mode` 枚举 → 四个 `MODE_*` 常量 |
| `safeBreakStart/latinWordStartBefore` | 同名方法 | `?:` → `=== null` 分支 |
| `companion object { isForbiddenBreak; isWordSpace; closing; opening; symmetricMarks }` | 同名导出函数与模块常量 | `setOf` → `Array<string>`，`in` → `contains()` |

两处**必须显式展开**、不能照抄的地方（PIPELINE 硬性规则 6 认可的做法）：

1. `String.isLatinWordPart()` 里的 `Character` 系列没有 JS 同名物，改用 Unicode 属性转义等价替换：
   `isLetter`→`\p{L}`、`isDigit`→`\p{Nd}`、`NON_SPACING_MARK`→`\p{Mn}`、`COMBINING_SPACING_MARK`→`\p{Mc}`、`UnicodeScript.LATIN`→`\p{Script=Latin}`。
2. `Character.isWhitespace` 与 `Character.isSpaceChar` 在 Java 里不等价（前者排除 `U+00A0/U+2007/U+202F`），
   故拆成 `isJavaWhitespaceChar` 与 `isSpaceCharOfCharCode` 两个函数分别对位，未合并成一个。

浮点：上游全程 `Float`，TS 侧每个累加点外面套 `Math.fround` 并标 `// F32:`，保持 32 位单精度累计行为。
本 case 的输入宽度全是整数且在 `2^24` 以内，任何一步都可精确表示，header 的 `nonint=` 一列为空即是在证明这一点。

## 证据边界

- golden 由 **真实上游源码** 产出：闭包 = 上游 `ChineseLineBreaker.kt` 本体 283 行，**没有桩、没有 manual-extractions**，
  `gen-golden` 报告 `unresolvedReferences=[]`、`manualExtractions=null`。这一点比本批其它切片更强：golden 不是桩替身自证。
- 但 **fidelity 100% 证明的是「TS 与上游同一套几何算法一致」；它不等于与原 Android 实现等价的渲染效果**：
  `widthsPx` 是 harness 钉死的合成宽度（宽字符 100 / 拉丁字母 50 / 数字 45 / 词间空格 30 / 其余 40），不是真实字体测量。
  真机上 `Paint.measureText`、字重、字距、fallback 字体都会改变输入数组，本 case 不覆盖那一段。
- 上游的**行为怪癖照抄**、不改判据：
  - `s03_overflow_single`：单字符比行宽还宽时，先产出一条零宽行（`starts=[0,0,1]`、`wpx=[0,100]`）；
  - `needsRecheck` 分支里 `lineStart` 在首行会取 `indentCharacters`（一个**字符数**被当 cluster 下标用）；
  - `s14_hang` 的悬挂行行宽允许超过 `widthPx`。
  三处 TS 侧都按原样保留，没有"顺手修好"。
- 无真机 / ArkTS 运行时验证：只有 Node 侧重放（PIPELINE 硬性规则 8：证明 ETS 语义等价，**不是** ArkTS 运行时等价）。
  本切片已接入产品树（`harmony/entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets`，与本 case 的
  `src/chineseLineBreaker.ts` 逐字节同 sha `6435d03d8b32…`）；ArkTS 侧证据是 `reachability-probe --include-oh-modules`
  的 **0 ArkTS 错误**，那是**编译证据、不是行为证据**。
- **接线层宽度量化不在 golden 覆盖内**：`fidelity 100%` 只覆盖断行算法本身；产品侧把宽度 / 行宽 / 字距量化成 f32 的
  接线代码（`ReaderPaginator.ets` 的 `widthsPx`、`contentWidthPx`、`indentWidth`、`letterSpacing`、`matchSpacingPx`、
  `available`、`residualWidth` 族）**没有任何 golden**，它的等价性由「kotlinc 编译上游原文做 oracle + 位级对拍」单独举证：
  **1,431 组**（548 组 line-breaker 宽度 + 883 组标量），本轮再加 `residualWidth` 族 **1,008 项**（252 组 × 4 个消费点）。
- **产品仍有多处 f64 未收敛**：`ReaderElementText`、`ReaderElementImage`、`ReaderLayoutRow`、`ReaderRect`、
  `ReaderPageUnderline` 等元素构造点仍把 f64 尺寸喂给上游声明为 `Float` 的模型字段；`compressionGap` 一侧的
  `(available - visibleWidth)` 也未收。清单已有、**未收敛**，不要据此认为排版层已经全 f32。
- **oracle 与 golden 是两套独立证据，不许互相替代**：golden + `verify-fidelity` 证明「断行算法转写对不对」，
  oracle 位级对拍证明「接线层数值契约对不对」；任一方绿都不能替另一方作证，也不能用 fidelity 100% 反推产品无接入缺陷。

## sha256

```text
3008a3c3548ceffaa1fdac02eba5c88f8ce9a6438b955a8dfa1f080dc7a4fced  golden.json
d006efb85020e90e2c640e04726a36813f84613267af6bd4b6f87f14ea0af36d  actual.json
```

（两者字节不同：golden 由 JVM harness 输出，actual 由 replay 直接写出。内容逐项相同，见 fidelity 205/205。
复验 golden 未被回填：把 `gen-golden` 重跑到临时 `--out`，与入库 `golden.json` 比 sha256 —— 本 case 实测一致。）

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | 5 个 stage：prepare / golden / replay / fidelity / adapt |
| `prepare.mjs` | 闭包自举 + 体检（fail-closed）+ 把 `harness/Main.kt` 拷进闭包 + 同步 `src/store-only/` |
| `harness/Main.kt` | JVM 侧 19 场景 205 项；切 cluster、钉死宽度、拼输出全在这里 |
| `src/chineseLineBreaker.ts` | 1:1 转写主体（420 行） |
| `src/replay.ts` | Node 侧重放，驱动逻辑与 `Main.kt` 同构，场景与宽度逐条对应 |
| `src/store-only/chineseLineBreaker.ts` | prepare 同步的 adapt 输入（禁喂 replay/harness） |
| `golden.json` / `actual.json` | 行为基线 / 重放产物 |

## 缺口

- 宽度来源未接入产品：真实 `TextMeasure`（ArkTS `measureText` / `@ohos.graphics`）不在本 case 内；
  接入时把簇宽度数组喂给 `ChineseLineBreaker` 构造器即可，本 case 只证明算法侧。
- 未覆盖：连字（ligature）、双向文本（BIDI）、ZWJ emoji 序列、CJK 与阿拉伯文混排；这些都要平台簇划分先到位。
- 未覆盖：`letterSpacingPx` 与真实字距的非线性关系（上游把它当常数加到行宽上，本 case 只验证这条加法口径）。
