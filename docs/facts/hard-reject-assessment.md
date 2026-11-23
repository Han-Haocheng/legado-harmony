# 硬拒候选预评估（closureFiles > 20，共享 stub 库落地前）

树 sha：`harmony/ohos7`｜工具：`apk2hap @ e3cfd23`｜日期：2026-11-23｜状态：**结构推断，未编译**｜来源：`.refs/b2/hard-reject-assessment.md`

## 结论（三条线）

1. **明确可由共享库解锁**：`AiToolAwareGenerationUseCase`（22 文件 / 2,980 行，3c 命中 Gson 13；需 mini-Gson + serialization + immutable + rule 实体/网关结构桩）。
2. **条件解锁但已非 S 档**：`CastRenderOptions`（51 文件 / 10,238 行、include 23 文件 / 5,063 行）——即使能编译，规模已超出半自动切片范围。
3. **不解锁（必须人写）**：`HttpTtsAudioSynthesizer`（AnalyzeUrl）、`BgmSceneStore`（兄弟 store + 语义桩）、`LegadoDataUrlLoader`（Glide 12 符号）、`BookCastStore`（Gson + 兄弟 store）——替身需机器语义，会自证。

## 顺带发现的更便宜入口（未在原 triage 表内）

| 入口 | 闭包 files/loc | manualPoints | 备注 |
|---|---|---|---|
| `HttpTtsSynthesisLimiter.kt` | 1 / 40 | 0 | 最便宜，已派切片 |
| `CastSyntaxStore.kt` | 2 / 213 | 0 | 需 AndroidX 2 + koin 1 |
| `BgmSceneMark.kt` | 1 / 44 | 0 | 实体，可作伴生切片 |

## 原始报告（全文）

# 硬拒候选预评估：closureFiles > 20 的 6 条（共享 stub 库落地前）

> 数据源：`/mnt/d/Project/legado-with-MD3/.refs/tmp/t5.json`（`triage-boundary` version 2，`root="."`，`minLines=100`）。
> 方法：只读分析，逐条用 `extract-closure --root /mnt/d/Project/legado-with-MD3/app`（缩根到 app/，默认 minimal）重抽闭包，只读报告；**未写 stub、未建 case、未编译**。
> 口径：3c/3d 取自 `harmony/docs/s-tier-slice-loop.md` §3c/§3d（行 15/16）。3c 的「外部库符号族」只统计**语义外部库**，
> `java.*`/`javax.*`/`kotlin.*` 是 kotlinc 自带（报告里记为 unresolved 但编译不需要桩），不计；`kotlinx.coroutines` 已有共享桩（见 `cases/latest-chapter-scheduler`），单列不计入「新需」。
> 完成度核对：`tools/arkts-port/cases/` 无这 6 条任何一条的 case id，均为未完成候选。

## 总表

| # | 候选（入口 loc） | 闭包 files/loc | include / coupled（文件数） | includeLoc / coupledLoc | ratio | unresolved（外/内） | 语义外部家族 | manual | 3c | 3d① | 3d② | 3d③ | 共享库后 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `AiToolAwareGenerationUseCase.kt`（115） | 22 / 2,980 | 9 / 13 | 1,625 / 1,355 | **0.83** | 26 / 0 | Gson 13、serialization 3、coroutines 2、immutable 2 | 15 | **HIT**（Gson≥10，且合计20×4库） | pass | **HIT** | pass | **能解锁** |
| 2 | `HttpTtsAudioSynthesizer.kt`（159） | 22 / 3,740 | 9 / 13 | 927 / 2,813 | 3.03 | 36 / 0 | Gson 12、coroutines 9、OkHttp 2、jsonpath 2 | 14 | **HIT** | pass | **HIT** | pass | 不解锁 |
| 3 | `BgmSceneStore.kt`（243） | 23 / 7,433 | 15 / 8 | 3,378 / 4,055 | 1.20 | 6 / 0 | coroutines 2 | **pass** | pass | **HIT** | **HIT** | 不解锁 |
| 4 | `LegadoDataUrlLoader.kt`（106） | 25 / 7,975 | 6 / 19 | 417 / 7,558 | **18.12** | 19 / 0 | Glide 12、Rhino 1、coroutines 1、splitties 1 | 23 | **HIT** | **HIT** | **HIT** | **HIT** | 不解锁 |
| 5 | `CastRenderOptions.kt`（104） | 51 / 10,238 | 23 / 28 | 5,063 / 5,175 | 1.02 | 25 / 1 | Gson 12、coroutines 2、koin 1 | 34 | **HIT** | pass | **HIT** | **HIT** | 条件（已非 S） |
| 6 | `BookCastStore.kt`（371） | 41 / 10,941 | 11 / 30 | 2,339 / 8,602 | 3.68 | 22 / 1 | Gson 12、coroutines 2、koin 1 | 32 | **HIT** | pass | **HIT** | **HIT** | 不解锁 |

闸判定口径（每条都按这三条算，不挑有利的）：3d① `coupledLoc/includeLoc ≥ 5`；3d② `manualExtractions ≥ 8`；3d③ 手工清单含 `object` 单例 / RoomDatabase / Room DAO / KoinComponent。
**6 条全部至少命中一条闸**；3c 只有 BgmSceneStore 未命中。

## 逐条理由与处置

### 1) AiToolAwareGenerationUseCase.kt — 唯一「等共享 stub 库就能解锁」
闭包 22 文件 / 2,980 行，include 9 文件 1,625 行（比 coupled 还大，ratio 0.83，是六条里唯一结构性倒挂到「本体占多数」的）。unresolved 26 个全是外部：Gson 13、kotlinx.serialization 3、kotlinx.collections.immutable 2、coroutines 2、JDK/标准库 6。manual 15 = 5 个 `Ai*Gateway` 接口 + 6 个 rule 实体（BookInfoRule/ContentRule/ExploreRule/ReviewRule/SearchRule/TocRule）+ 4 个工具函数（inputStream/isJsonArray/isJsonObject/list），**没有 object 单例 / Room / Koin**，3d③ 干净。
这些边界符号都是**结构性**的（DTO、枚举、纯函数、网关接口），适合做共享桩：给 `mini-Gson`（13 个符号见下）+ `kotlinx.serialization` + `kotlinx.collections.immutable` + 一组 legado rule 实体/网关/工具桩后，3c 清、3d② 由 15 降到 0，三条闸全过。
处置：**等共享 stub 库解锁**；解锁后是 9 include 文件 / 1,625 行（S+ 上限、M 体量），建议第一轮先只测 prompt/工具参数组装，不整包转写。

### 2) HttpTtsAudioSynthesizer.kt — 共享库清不掉语义桩，人写移植 + 换入口
3c 命中（Gson 12；语义外部合计 25、4 个库），3d② 命中（manual 14）。Gson 12 + OkHttp 2 + jsonpath 2 落地后可清掉 unresolved 的大部分，但 manual 里的 `AnalyzeUrl`（网络请求引擎）与 `HttpTtsRepository`（数据仓库）是**被测语义本身**，把它们做成桩就是自证 golden（正是 3c 要防的）。ratio 3.03 尚可，但 include 9 / 927 行只是薄壳，语义在 coupled 的 2,813 行里。
处置：**必须人写移植**（或用真实 ArkTS 网络栈重写 159 行合成器）；若要行为基线，**换入口** `HttpTtsSynthesisLimiter.kt`（实测 1 文件 / 40 行、coupled 0、manual 0、仅 coroutines 2 个符号，用现有协程桩即可做 S 档）。

### 3) BgmSceneStore.kt — 3c 全绿但被自研耦合闸挡住，换入口
3c pass（外部只有 coroutines 2；JDK 1 / 标准库 3 是编译自带），ratio 1.20、include 15 文件 3,378 行反而比 coupled 大。挡住它的是 3d②（manual 9）与 3d③：manual 里有 `BookHelp`（object，章节正文获取）、`ContentProcessor`（class）、`AndroidReaderHtmlSemanticTextResolver`（object，Android HTML 流式解析）、`appDb`（RoomDatabase）、reader layout 的 `ReaderParagraphDecoration`。这些是语义单例，做桩 = 自证；且 Android HTML resolver 是平台能力。
处置：**不靠共享库解锁**；**换入口** `BgmSceneMark.kt`（实测 44 行、1 文件、仅 1 个 AndroidX 符号，语义很薄）或直接人写这段场景标记逻辑。

### 4) LegadoDataUrlLoader.kt — 结构性硬拒，最不该碰
3d 三条全中：ratio **18.12**（include 6 文件 417 行 vs coupled 19 文件 7,558 行）、manual 23（7 个 object：AppCacheManager/AppLog/AudioPlay/EncoderUtils/NetworkUtils/ReadBook/SourceConfig，外加 appDb、BookSource/Book/RssSource 等实体）、3c 命中 Glide 12。就算补 `com.bumptech.glide.*` 12 个桩，① 的结构比也不会变，而且它的语义本来就是「Glide 的 DataFetcher/ModelLoader 插件」——离开 Glide 的引擎行为就不成立。
处置：**必须人写移植**：ArkTS 侧直接实现 data-url 图片加载（ImageSource/数据协议），不追求与原实现 golden 等价；不要为它写 Glide 桩。

### 5) CastRenderOptions.kt — 闸可清但已不是 S 档，优先换入口
ratio 1.02、include 23 文件 5,063 行、coupled 28 文件 5,175 行；manual 34；3d③ 命中（AppConfigStore/CastAvatarCache/CastCapsuleStyleStore/ReadBookConfig/ReaderTextBackgroundLoader 5 个 object + appDb + Koin）。3c 命中来自 Gson 12（另有 koin 1、BuildConfig 1）。理论上 `mini-Gson` + settings 网关接口桩 + config store/实体桩 + Room/appDb 假实现可以把 34 个 manual 清掉、3c/3d 全过，但 **23 个 include 文件 / 5,063 行已经不是 S 档**（S 档期望单文件量级），且 object `CastRenderOptions` 自己的 104 行只是「开关→角色档案→头像预热→变声器状态」的装配壳，语义大头在 coupled。
处置：**条件解锁但优先级低**；建议**换入口** `CastSyntaxStore.kt`（实测 2 文件 / 213 行、coupled 0、manual 0，仅需 AndroidX 2 + koin 1 三个符号的共享桩），它和 cast 域的业务距离最近。

### 6) BookCastStore.kt — manual 里全是兄弟 store，桩不可信；换入口/人写
3c 命中 Gson 12；3d② 32、3d③ 命中（6 个 object 含 CastAssignmentStore/CastMemoryMirror/CastSyntaxStore/VoicePoolStore——**同目录兄弟 store，本身就是业务逻辑**，外加 appDb/Room、koin、ReadBook）。ratio 3.68 还行，但 include 11 文件 2,339 行 + coupled 30 文件 8,602 行，桩掉兄弟 store 等于把被测编排拆空。
处置：**不靠共享库解锁**；371 行 Store 建议人写移植；若必须留行为基线，换入口到 `CastSyntaxStore.kt`（2/213，同 #5）或 `RegexCastSplitter.kt`（2 文件 / 469 行、ratio 2.09、manual 1，但同类已有 `cases/regex-cast-store`，先别重复）。

## 共享 stub 库最小清单（按实测 unresolved/manual 反推）

| 家族 | 符号数 | 内容 | 覆盖候选 |
|---|---|---|---|
| mini-Gson | 13 | `Gson`、`GsonBuilder`、`JsonElement`、`JsonObject`、`JsonDeserializer`、`JsonDeserializationContext`、`JsonParseException`、`JsonSyntaxException`、`TypeToken`、`JsonWriter`、`Strictness`、`ToNumberPolicy`、`internal.LinkedTreeMap` | 1/2/5/6（#4 不用） |
| kotlinx.serialization | 3 | `Json`、`Serializable`、`SerialName` | 1 |
| kotlinx.collections.immutable | 2 | `ImmutableList`、`persistentListOf` | 1 |
| OkHttp | 2 | `Call`、`Response` | 2 |
| jsonpath | 2 | `com.jayway.jsonpath.DocumentContext`、`jsonpath.*` | 2 |
| Koin / BuildConfig | 2 | `GlobalContext`、`io.legado.app.BuildConfig` | 5/6 |
| AndroidX 注解 | 1–2 | 供 CastSyntaxStore 等纯逻辑文件编译 | 5 |
| legado 结构桩 | 25+ | rule 实体 6、Book/BookSource/BookSourcePart/RssSource、CastCharacter/BookVoiceBinding/VoiceEffectPreset、ReaderParagraphDecoration(+Kind)、settings 网关接口 7、工具函数（inputStream/isJsonArray/isJsonObject/list/splitNotBlank/dpToPx/spToPx/configNames/compatDsBoolean/isNightMode/sysConfiguration） | 1/5/6 |

**明确不建议进共享库**（语义桩，命中的就是 3c 告警）：`BookHelp`、`ContentProcessor`、`AnalyzeUrl`、`HttpTtsRepository`、`AudioPlay`、`ReadBook`、`AppLog`、`ReadBookConfig`、Glide `com.bumptech.*`、Room DAO 的查询语义。

## 备选入口实测（供「换入口」决策，非候选本体）

| 入口 | 闭包 files/loc | includeLoc/coupledLoc | ratio | manual | unresolved | 结论 |
|---|---|---|---|---|---|---|
| `HttpTtsSynthesisLimiter.kt` | **1 / 40** | 40 / 0 | 0 | 0 | coroutines 2 + JDK 2 | 可立即做 S 档（现有协程桩） |
| `CastSyntaxStore.kt` | **2 / 213** | 213 / 0 | 0 | 0 | AndroidX 2 + koin 1 | 需 3 个共享桩，最适合替换 #5/#6 |
| `BgmSceneMark.kt`（实体） | **1 / 44** | 44 / 0 | 0 | 0 | AndroidX 1 | 可做，但语义很薄 |
| `RegexCastSplitter.kt` | 2 / 469 | 152 / 317 | 2.09 | 1 | 无 | 已有同类 `regex-cast-store`，勿重复 |
| `CastVoicePicker.kt` | 18 / 2,744 | 1,027 / 1,717 | 1.67 | 15 | koin 1 + internal 1 | 不比 #5 好，不做 |

## 结论分级

- **能解锁（等共享库）**：`AiToolAwareGenerationUseCase`（明确）；`CastRenderOptions`（条件，闸可清但 23 文件非 S，建议先不排）。
- **必须人写移植**：`HttpTtsAudioSynthesizer`、`LegadoDataUrlLoader`、`BookCastStore`。
- **换入口**：`BgmSceneStore → BgmSceneMark`；`HttpTtsAudioSynthesizer → HttpTtsSynthesisLimiter`；`CastRenderOptions/BookCastStore → CastSyntaxStore`。

## 数字漂移与复现

- 任务给出的 53/43/25/25/26 与 `harmony/docs/facts/s-tier-roi-scan.md` 记录一致（`CastRenderOptions 53、BookCastStore 43、LegadoDataUrlLoader 26、BgmSceneStore 25、HttpTtsAudioSynthesizer 25`）；本次 `t5.json` 实测为 51/41/23/22/26。差异来自 `triage-boundary` 版本与根口径（文档用整仓根，本次缩根 app/），排名与结论不变，以 `t5.json` 数字入表。
- 复现（只读）：`cd tools/arkts-port && node cli/extract-closure.ts --root /mnt/d/Project/legado-with-MD3/app --entry <app 内相对路径> --json`；原始 6 份报告已存 `.refs/b2/hard-reject/reports/<slug>.json`。
- 未验证/边界：缩根 `app/` 看不见 `:modules:book`/`:modules:rhino` 的跨模块符号（本 6 条未涉及，换入口若跨模块需回退 `--root <repo>` + 3b 清污）；未写桩、未跑 kotlinc，所有「解锁」判断只基于闭包/符号结构，落地时仍以 3c/3d 实测为准。
