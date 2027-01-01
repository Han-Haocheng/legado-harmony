# domain-b2 —— domain 批 2：domain/model 收口 6 件

来源：任务卡 #614（侦察文档 `.tmp-work/domain-inventory.md`，#603）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点树 `origin/main` `75289d0`。上游路径前缀 `app/src/main/java/io/legado/app/`，产品路径前缀 `entry/src/main/ets/`。

## 证据边界

- 金标准由闭包内上游 Kotlin（6 目标 + 8 个直接依赖：`BookContentProcessModels` / `MangaTranslation` / `MangaTranslationPipeline` /
  `MangaInpaintEngine` / `MangaOcrEngine` / `MangaCloudOcr` / `MangaOcrOptions` / `MangaAiGeometry`）经 kotlinc 执行产出；11 条边界 stub
  只经 `manual-extractions.json` 内联注入（`BookContentProcess` 实体、`GSON`+`fromJsonObject`、`@Keep`、`ImmutableList`、`@Stable`、
  `@Serializable`、`@JsonNames`、`Json`、`MangaAiTypesetting`、`AiReasoningLevel`、`TranslationConstants`），闭包目录自身保持干净。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 仅补 import `.ts` 后缀并展开枚举），
  验证的是产品 ETS 语义与本案 stub 边界语义相符；**不是** ArkTS 运行时等价，也**不**代表与原 Android 实现等价。
- 替身可证范围：GSON stub 覆盖 `TextProcessAnchor` / `TextProcessAction` 的平面 JSON 反序列化（解析失败 -> null）；`Json` stub 的
  `decodeFromString` 永不调用（MangaTranslationPlan 的 parse/companion 路径不在场景内）；`MangaAiTypesetting` stub 只保留类型与空 `validate`。
- 替身失效范围：GSON 对复杂嵌套 JSON / 缺字段非空型的真实行为、kotlinx.serialization 行为、`MangaAiTypesetting` 的排版校验。
- 未验证项：整棵产品树的 ArkTS 编译由 Lead 的统一构建/可达性门禁另测；本 case 的行为证据只来自 Node 重放。

## 上游 → 产品对照（6 文件 / 717 行）

| 上游文件（`domain/model/` 下） | 行 | 产品 `.ets`（`domain/model/` 下） | 形态映射 |
|---|---|---|---|
| `MatchMode.kt` | 10 | `MatchMode.ets` | 带 value 枚举 + companion `of` -> 类 + 静态常量 + 静态 `of` |
| `BookshelfConflict.kt` | 37 | `BookshelfConflict.ets` | `@Stable` 删；`ImmutableList` -> 数组；`String?` -> `string \| null` |
| `manga/MangaSettingsRelevance.kt` | 192 | `manga/MangaSettingsRelevance.ets` | enum -> 数值 enum；`usesModel` 属性 -> `mangaInpaintEngineUsesModel` 函数 |
| `readaloud/HttpTtsCatalogDraft.kt` | 34 | `readaloud/HttpTtsCatalogDraft.ets` | `@Keep` 删；data class -> 可赋值字段类；`isEmpty` -> getter |
| `readaloud/ReadAloudSpeechModels.kt` | 235 | `readaloud/ReadAloudSpeechModels.ets` | 17 类型；storageValue 枚举 -> 字符串枚举 + `fromStorage` 导出函数 |
| `BookContentProcessEngine.kt` | 209 | `BookContentProcessEngine.ets` | object -> 静态类；`ApplyResult` 顶层化；IntRange -> `TextRange`；GSON -> `JSON.parse` |

## 场景表（6 场景 / 178 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s01_match_mode` | 7 | `DEFAULT.value`/`EXACT.value`；`of(-1/0/1/2/99)` 的默认回退 |
| 02 | `s02_bookshelf_conflict` | 7 | 封面优先级（自定义非空白 > 封面非空白 > null）、空白串、默认章节数与标题、冲突 incoming/candidates 顺序 |
| 03 | `s03_manga_settings_relevance` | 60 | 12 组设置组合：ignored/degraded 表、isActive、inactiveOf/degradedOf 分桶（含 AI_PAGE、本地缺失降级） |
| 04 | `s04_http_tts_catalog_draft` | 8 | 空草稿、speaker 默认 tags、显式 tags、情绪字段顺序、speakers/emotions 计数与 isEmpty |
| 05 | `s05_readaloud_speech_models` | 52 | 4 个枚举的 storageValue/fromStorage、ReadAloudVoice 常量与默认值、clone 独立性、各 data class 默认值、BookVoiceBinding 常量 |
| 06 | `s06_book_content_process_engine` | 44 | apply 四种动作、enabled/status/stage 过滤、就近/空白归一匹配、onReplace 区间计数、underline/highlight、异常 JSON、resolveRange、normalizeProcessText 13 组空白字符 |

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| s01 `of(-1/2/99)` | `DEFAULT` | `MatchMode.kt:7` `entries.getOrElse(value) { DEFAULT }` |
| s02 `b` 的 displayCover | `coverB`（custom 为三个空格） | `BookshelfConflict.kt:24` customCoverUrl?.takeIf { it.isNotBlank() } ?: coverUrl… |
| s02 `d` 的 displayCover | `null`（coverUrl 为空串） | `BookshelfConflict.kt:24` coverUrl 同样过 isNotBlank |
| s03 `default` ignored | 含 OCR_OPTIONS:RECOGNITION_IS_AI、LOCAL_OCR_ENGINE/CLOUD_OCR:RECOGNITION_NOT_LOCAL、IMAGE_MODEL/IMAGE_EDIT_PATH:LOCAL_COMPOSITION | `MangaSettingsRelevance.kt:64-125` 识别 AiVision + 合成 LocalLayout 分支 |
| s03 `localPatchGoogle` | TEXT_MODEL/REASONING_LEVEL:TEXT_ENGINE_NOT_AI、INPAINT_ENGINE:SOURCE_TEXT_KEPT | `MangaSettingsRelevance.kt:100-115` |
| s03 `noLocalEngineDegraded` | degraded=LOCATOR/INPAINT_ENGINE/BUBBLE_SOURCE:PRODUCT_WITHOUT_LOCAL_ENGINE | `MangaSettingsRelevance.kt:148-160` stored 端侧档位 + localEngine=false |
| s05 `SpeechRoleType.fromStorage("Narrator")` | `Unknown`（大小写敏感） | `ReadAloudSpeechModels.kt:207-215` storageValue 精确比较 |
| s05 `voice.copyIndependent` | `true` | `ReadAloudVoice` data class copy 互不影响 |
| s06 `nearestOccurrence` | `cat dog X bird cat`，回调 `8:11:X` | `BookContentProcessEngine.kt:171-189` 按 chapterPosition 取最近命中 |
| s06 `normalizedWhitespace` | `X  again`，回调 `0:13:X` | `BookContentProcessEngine.kt:141-168` 去空白后按源索引回映 |
| s06 `normalize.nbsp` | `a`（NBSP 两端被整体 trim） | `BookContentProcessEngine.kt:104-110` Kotlin trim -> Char.isWhitespace = isWhitespace \|\| isSpaceChar |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/domain-b2 --refs .tmp-work/refs --json --timeout 180000

# 仅当需要重算 golden 时（prepare 先把 pin commit 的 14 文件闭包落到 refs 下）
node cases/domain-b2/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/domain-b2/closure \
  --main .tmp-work/refs/domain-b2/closure/Main.kt \
  --manual-extractions cases/domain-b2/manual-extractions.json \
  --out out/case/domain-b2/golden --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=178`；`apk2hap case` 三 stage PASS。
重算 golden 后把 `out/case/domain-b2/golden/golden.json` 拷回 `cases/domain-b2/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/domain-b2/golden.json` | `c5948e3c5050612caa7355be18cee2ed02bca0934f94047e4fd9124643d3d3a2` |
| `cases/domain-b2/harness/Main.kt` | `3a53fb1c09f6b675d110b774da5834bd1f0cdec345340032b8a40ce6650ba8ea` |
| `cases/domain-b2/manual-extractions.json` | `b6c94b85b3da40780dafecbc4da53d2331fab07874e56420cd5fb081fc05adba` |
| `cases/domain-b2/src/prepare.mjs` | `9c58387eaf5a2599743dd5ac9e5e64d3418c2ea8c48034efc4bd4b9d02bb985f` |
| `cases/domain-b2/src/scenarios.ts` | `eab4e01d81eeb77bcb69de37a27d71e0bb04510826a9f17f976419eccb2645c7` |
| `cases/domain-b2/case.json` | `264609a21156fa43f68e2bf657dc3a6bb5ee0dbe2ba8e4a213ed6d75df2623c7` |

## 转写面（重要）

- 6 个目标文件全部落到产品同名路径，没有未转文件；同 PR 内的散落副本删除/改 import 清单见下行。
- 删除清单：`MatchMode` 删 `SearchBooksUseCase` 与 `SearchContract` 内联两份；`ConflictBookSummary`/`BookshelfConflict` 从 `AddToBookshelfUseCase` 移出；
  `HttpTtsCatalogDraft` 3 类型从 `ReadAloudTypes.ets` 移出；`ReadAloudSpeechModels` 17 类型从 6 处散落文件归位（`ReadAloudTypes.ets`、`BookVoiceBinding.ets` 整文件删除、
  `ChapterSpeechRepository.ets`、`SyncReadAloudVoicesUseCase.ets`、`BuildSpeechPlanUseCase.ets`、`ResolveLocalSpeakersUseCase.ets`）；`BookContentProcessEngine` 从 `SaveMarkingUseCase.ets` 移出；
  `MangaSettingsRelevance.ets` 为历史删除提交 2699492 的复活。
- 产品侧口径：`BookContentProcess` 实体未导出常量，引擎用字面量 + 上游锚；`TextProcessAnchor` 构造参数顺序按产品 `BookContentProcessModels.ets` 现有构造器适配（属性与上游同名）。
