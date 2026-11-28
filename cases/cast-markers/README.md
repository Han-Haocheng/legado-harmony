# cast-markers（第一层，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/feature/reader/core/cast/CastMarkers.kt`（267 行，`object CastMarkers`）
与 `app/src/main/java/io/legado/app/feature/reader/core/cast/CastSyntax.kt`（108 行，`class CastSyntax` + `object CastSyntaxHolder`）。
转写产物：`src/castMarkers.ts`（1:1）→ `out/case/cast-markers/ets/castMarkers.ets`。

## 范围

- 判层：第一层（功能侧，Q2「定义状态/动作/数据」）→ 严格 1:1：类名 / 函数名 / 参数名、分支顺序、
  正则结构、下标夹紧（`coerceIn`）、UTF-16 code unit 下标语义全部对齐。
- 语义：语音朗读标记的 offset 计算（标记抹除、引擎下标还原、文本切片边界），纯函数无外部类型。
- 侦察实测：`extract-closure --root <repo>/app` 得 `closureMode=minimal`、include 2 文件、
  `includeLoc=375`、`coupled 0`、`unresolved 0`、`boundaries 0`、`manualExtractions 0`。
- 闸门：3c 外部库族未命中（unresolved 为空，无 Gson/OkHttp/Hutool 类语义库）；
  3d 自研耦合未命中（`manualExtractions=0 < 8`、`coupledLoc/includeLoc=0`、手工清单内无 object/Room/Koin）。
  闭包里的 `CastSyntaxHolder` 是**同包被一并抽入**的真实源码，不是替身桩。
- ROI v3：门 A 不过（`autoLines=0`，全部人工语义转写）；门 B 过（body 375 ≥ 80、
  `evidenceCost/body=0.60×` ≤ 2.0、`stubFiles=0` ≤ 2×2）。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 17 场景 / 231 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；重跑到临时 out 复验，sha256 与入库 golden 相同 |
| 判栈（`port --stages analyze`） | exit 0、`route=source-translate`、`confidence=high`、`requiresHuman=false` |
| verify-fidelity | verdict=PASS、fidelity 100%（231/231 项、17/17 场景）、missingScenarios 0、totalItems 231（非 NO_ITEMS） |
| replay 与 golden | 逐字节相同（`cmp` 无差异，sha256 相同） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 1 文件 |
| case.ts / gate | 5 stage 全 PASS，`counts.fail=0`、`counts.skip=0` |

## 判栈与环境

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

"$APK2HAP_BIN" port --src <repo> --stages analyze --report ${refs}/b2/cast-markers/out/port-report.json --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

- 实测 `stackGate`：`pass=true`、`exitCode=0`、`route=source-translate`、`confidence=high`、
  `inputSource=--src`、`requiresHuman=false`；`blockers=[modules:rhino, baselineprofile]`
  —— 两条都与本切片无关（`CastMarkers` 不依赖 Rhino JS 引擎，也不依赖基线 profile 模块），登记备查。
- 环境预检：`doctor --project harmony` exit 0（未设 `OHOS_BASE_SDK_HOME` / `HVIGOR_HOME`，
  属 L5c 构建面缺口）；本切片不产 HAP、不跑 lint/reach，`case.ts` 的 `sdk` 为空即可通过。

## 复现

工作目录：`cd <repo>/harmony`（`cases` 与 `harmony/cases` 是同一真身的符号链接）。
`${refs}` 换成任意可写 refs 根（本机实际用 `harmony/.tmp-work/refs`，因为子代理写域只有 `harmony/`）。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

# 1 自举：闭包缺失时就地跑 extract-closure（参数与 case.json 的 note 同源），随后把 Main.kt 拷进闭包、
#   按 manual-extractions 的内联 content 派生 stubs/（本切片 0 个）、同步 src/store-only。
#   全新空 refs 目录实测：rc=0、closureSource=extracted、includeLoc=375、files=2、stubsWritten=0。
node cases/cast-markers/prepare.mjs --refs ${refs}

# 2 golden（必须串行：与其它切片共用一把 kotlinc 锁）
flock <可写目录>/.kotlinc.lock -c 'apk2hap gen-golden --lang jvm   --src ${refs}/b2/cast-markers/closure-min   --main ${refs}/b2/cast-markers/closure-min/Main.kt   --manual-extractions cases/cast-markers/manual-extractions.json   --out out/case/cast-markers/golden --json'

# 3 重放 + 保真
node --experimental-strip-types cases/cast-markers/src/replay.ts > out/case/cast-markers/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/cast-markers/golden.json   --actual out/case/cast-markers/actual.json --json

# 4 适配（只吃 src/store-only，禁把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/cast-markers/src/store-only --out out/case/cast-markers/ets   --ets --report out/case/cast-markers/adapt-report.json --fail-on-residual

# 5 切片门禁（conventions + case.ts + adapt）
node ../../harmony/scripts/gate-harmony-slice.mjs --case cast-markers --refs ${refs} --json
```

## harness 覆盖（17 场景 / 231 项）

| 场景 | 覆盖点 |
|---|---|
| `s01_empty_text` | 空文本：`blank` / `strip` / `stripKeepingOffsets` / `markerRanges` / `findMarkers` / `parse` 全部短路；`injectParagraph` 的「空段」与「空分配」两条短路分支 |
| `s02_pure_punctuation` | 纯标点（含全角空格 `U+3000`、破折号、省略号），无引号无标记时空转 |
| `s03_long_paragraph` | 长段无法一次读完：436 字符整段 + 按 40 字符分句（TTS 分块），每块带 `base` 偏移；块内还原表单调不减且落在 `[base, base+chunkLen]` |
| `s04_width_mix` | offset 跨全角/半角：`Ａ` 与 `A` 同为 1 个 code unit，标记下标不因宽度改变 |
| `s05_emoji_surrogate` | emoji 代理对：`String.length` 算 2，标记下标随之平移；标记抹除后 `storedOf` 的夹紧 |
| `s06_adjacent_markers` | 连续标记合并：相邻标记抹成连续空格（`<<甲>><<乙>>` → 12 空格）、`strip` 后两段一起消失 |
| `s07_boundary_inside_marker` | 边界恰好落在标记内：`storedOf(-2…len+2)` 全量映射表，`base=0` 与 `base=1000` 两组 |
| `s08_marker_ranges` | 括号形式 / 点号·逗号·顿号三种单字符分隔、名字 24 与 25 字上界、非法输入不命中 |
| `s09_name_and_parse` | 名字合法性（禁用字符 `&` `|` `，` `’`）、`markerText` 的 24/12 截断、`labelOf`、`parse` 的 `find`（允许前后缀）语义；**NO-BREAK 空白档**：`U+00A0`/`U+2007`/`U+202F` 的纯空白名/前导/尾随 9 种组合 + 3 行 `ws U+xxxx` 逐码点断言 `validName`/`parse`/`findMarkers`/`labelOf`/`markerText` |
| `s10_blank_vs_strip` | `blank` 等长（偏移不变）与 `strip` 删字符（偏移前移）的差量 |
| `s11_quote_tracker` | 锚点 ordinal 推进、嵌套引号不排号、`lastClosedSpan` 区间、`fedCharacters` |
| `s12_quote_tracker_mismatch` | 漏半边引号 / 闭符号跨层：`CloseOnlyQuotes` 弹栈分支 |
| `s13_inject_paragraph` | 注入：有分配与空分配两条分支的 tracker 推进一致、`onInsert` 回调、ordinal 命中与未命中 |
| `s14_custom_syntax` | 自定义符号（两组括号 + 一组元字符 `^ -`）+ `CastSyntaxHolder.current` 转发与还原 |
| `s15_passthrough` | `Spoken.passThrough`：不删标记、下标平移、越界夹紧 |
| `s16_no_marker` | 无标记文本的短路分支：`storedOf` 就是「原样 + base」 |
| `s17_emoji_name` | emoji 名字的**码点**计量词：e12/e13/e24 命中、e25 不命中（13 个 emoji = 26 code unit / 13 码点，旧实现按 code unit 计会误判） |

## 转写面（重要）

闭包只有 2 个文件，**全部转写**，无未转文件：`CastMarkers.kt` 与 `CastSyntax.kt` 一并在
`src/castMarkers.ts` 里 1:1 落地。以下为语言构造差异（不是转写面缺口，也不影响 golden 覆盖）：

| Kotlin 构造 | TS/ArkTS 形态 | 语义 |
|---|---|---|
| `object CastMarkers` / `object CastSyntaxHolder` | 静态成员类 | 相同 |
| 嵌套类 `CastQuoteTracker` / `Spoken` / `Parsed` / `Match` / `ClosedSpan` | 顶层导出类 | 相同（ArkTS 不支持类内嵌套类） |
| `companion object` 常量、`CastSyntax.DEFAULT` | 模块级 `const` / `DEFAULT_CAST_SYNTAX` | 相同 |
| `Char` | `string`（长度 1） | 相同；代理对按 2 个 code unit 逐个喂入，与 `for (ch in text)` 一致 |
| `Regex.escape`（`\Q…\E`） | `regexEscape`：元字符逐个加反斜杠 | 相同（PIPELINE 硬性规则 6 的等价展开） |
| `String.trim() / isBlank()` | `kotlinTrim / kotlinIsBlank`（按 Kotlin `Char.isWhitespace` **全口径** = `Character.isWhitespace` ∥ `Character.isSpaceChar`，28 码点） | 相同；不用 JS 的 `trim`/`\s`（JS 会把 `U+FEFF` 当空白，Kotlin 不会，换过去会引入新偏差） |
| 正则量词 `{1,24}` / `{1,12}` | 正则带 `u` 标志（`gu`/`u`），量词按**码点**计 | 相同；Java `Pattern` 本来就按码点计，JS 无 `u` 时按 code unit 计 |
| `internal injectParagraph(onInsert)` 重载 | 同一方法 + 可选第 4 参数 | 相同 |

函数级缺口（有 golden 但覆盖不等同）：

- `CastSyntax` 的 `markerRegex` 正文字符串**不可比**：Kotlin 侧是 `\Q…\E`，TS 侧是显式元字符转义，
  两侧正则结构等价、文本不同。因此 harness 不打印 pattern 原文，改打印「同一样本串的命中区间」（`s14`），
  避免拿不可比的字符串当断言。
- 未覆盖 `CastSyntaxStore`（prefs 装载）：它不在闭包内。`CastSyntaxHolder.current` 只按「被赋值后转发」取证，
  不覆盖从 prefs 读符号的链路。
- 已修（2026-11-28 实跑对拍判 B 后）：原先「按 Java `Char.isWhitespace` 口径」是**错前提**——Kotlin 的 `Char.isWhitespace`
  是 `Character.isWhitespace || Character.isSpaceChar`（28 码点），旧实现只有前一半（25 码点）；见下方「复核修订」。

## 复核修订（2026-11-28，实跑对拍判 B 后修）

对拍方式：用 kotlinc 编译上游原文、直接 `import` 本 case 的 TS，逐调用比较返回值（不是推断等价）。两处根因与修法：

| # | 根因 | 修法 | 取证场景 |
|---|---|---|---|
| 1 | `kotlinTrim / kotlinIsBlank` 只按 `Character.isWhitespace`（25 码点），漏掉 `isSpaceChar` 独有的 `U+00A0` / `U+2007` / `U+202F`；Kotlin 的 `Char.isWhitespace` 是二者取或（28 码点） | 补齐这三个码点；**不**改用 JS 的 `trim()` / `\s`（它把 `U+FEFF` 当空白，Kotlin 不当，会引入新偏差） | `s09` 的 3 行 `ws U+00A0/U+2007/U+202F` + names/pools 里 9 个 NO-BREAK 组合 |
| 2 | Java `Pattern` 的量词 `{1,24}`/`{1,12}` 按**码点**计，JS 无 `u` 标志时按 **code unit** 计：13 个 emoji 的名字（26 unit / 13 码点）在 Java 匹配成功、原 TS 失败 | 全部正则加 `u` 标志（`gu` / `u`），量词按码点计 | `s17_emoji_name` 的 e12 / e13 / e24 / e25 四档 |

修订后：`fidelityPct=100`、`missingScenarios=0`、`totalItems=231`（原 210），`cmp golden actual` 逐字节相同。

## 证据边界

- golden 由 **JVM + 零 stub** 产出（`manualExtractions=0`、`stubFiles=0`、`boundaries=0`）：
  闭包自足，`CastSyntaxHolder` 是同包真实源码一并抽入，不是替身。因此 fidelity 100% 证明的是
  「TS 与本案闭包（即上游这 2 个文件的 JVM 编译产物）语义一致」，**不等于**与原 Android 运行时整体
  （含 prefs 装载、测量侧、TTS 引擎回传）等价——那些链路不在本切片内，未取证。
- `U+00A0` / `U+2007` / `U+202F` 已进 golden（`s09` 的 3 行 `ws` + 9 个 NO-BREAK 名字/池组合），
  不再是「测试字符集内不触发」的盲区；旧 210 项里这三个码点出现 0 次，正是判 B 的直接原因。
- 正则 `\Q…\E` 与显式转义的等价性只由 `s14` 的三组自定义符号（含 `[` `]` `^` `-` `{` `}` 元字符）行为取证，
  未做全量符号空间穷举。
- 文本转义（控制字符、`\u00xx`）由 harness 的 `esc` 固定，两侧同为手写 JSON，
  不依赖 `JSON.stringify` 的转义口径（它会把 `\u0008` 写成 `\b`，与 Kotlin 侧不同）。

## sha256

```text
caaac135fe5a8927f9f170194cef02fc46f860f376d94c28387aba69cc326ffb  golden.json
caaac135fe5a8927f9f170194cef02fc46f860f376d94c28387aba69cc326ffb  actual.json
```

（两者字节相同：replay 直接产出的 JSON 与 JVM harness 输出逐字节一致。）

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | 5 个 stage：prepare / golden / replay / fidelity / adapt（golden 非 optional，不许跳过） |
| `prepare.mjs` | 闭包自举（缺就就地 extract-closure）+ fail-closed 体检 + 把 `harness/Main.kt` 拷进闭包 + 同步 `src/store-only/` |
| `harness/Main.kt` | JVM 侧 17 场景 231 项，输出 `[{scenario,pages:[{text}]}]` |
| `manual-extractions.json` | 空（0 stub / 0 replacement）；保留文件是为了与其它切片的 gen-golden 参数同形 |
| `src/castMarkers.ts` | 1:1 转写主体（`CastMarkers` + `CastSyntax` + 5 个顶层类） |
| `src/replay.ts` | 重放；与 `Main.kt` 逐场景同序，手写 JSON 保证字节一致 |
| `src/store-only/castMarkers.ts` | prepare 同步的 adapt 输入（禁喂 replay/harness） |
| `golden.json` / `actual.json` | 17 场景 231 项，sha256 相同 |
