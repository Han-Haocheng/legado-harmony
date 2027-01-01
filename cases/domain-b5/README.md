# domain-b5 —— domain 批 5：B 档 5 件（5 文件 / 1,358 行）

来源：任务卡 #663（侦察表 `.tmp-work/domain-inventory.md`，来自 #603）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品基线 `origin/main` `2d761c27e4d35b8fb8d540d3fa5aadd596319570`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 17 文件（5 目标 usecase + `AiToolAwareGenerationUseCase` / `BookshelfAutoGroupPlanParser` /
  `AiModels` / `BookshelfAutoGroup` / `BookshelfAutoGroupPromptText` / `ContentChunker` / `AiTextGateway` / `AiToolGateway` /
  `BookshelfAutoGroupGateway` / `BookshelfAutoGroupPromptGateway` / `BookCacheDownloadGateway` / `CacheDownloadModels`）
  经 javac + kotlinc 编译执行产出；边界 stub 见 `manual-extractions.json` + `stubs/`（AiTaskManager、AiProfileGateway、
  AiArtifactGateway、AiArtifact / Book / BookShelfItem / BookUiItem / BookRepository、android.content.Context / Uri、
  GSON bridge、FileUtils、MD5Utils、TranslationConstants、TextChunk、ToolTraceBuilder、Flow）。Gson / JsonParser / JsonWriter
  走 `cases/_shared-stubs/gson`（24 文件）；coroutines 调度走 `cases/_shared-stubs/coroutines/Scheduler.kt`，
  Flow 走本案 `stubs/kotlinx_coroutines_flow.kt`（fun interface + flow/flowOn/toList）。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改 import 后缀、`@ohos.util`→固定 UUID stub、
  `enum`→等值对象、接口 import→`import type`）；证明的是产品 ETS 语义与本案 stub 边界语义一致，**不是** ArkTS 运行时等价，
  也不代表与原 Android 实现等价。
- 替身可证范围：
  - AiTaskManager：记录 submit artifact 字段、reporter content / reasoning 回调、observe 参数；同步执行 work
    （Kotlin 走 `runBlockingStub`，TS 走 `await lastTask`）。真实类已由 `cases/ai-task-manager` 取证，不属本批被测面。
  - 网关族（AiProfileGateway / AiArtifactGateway / AiTextGateway / AiToolGateway / BookshelfAutoGroupGateway /
    BookshelfAutoGroupPromptGateway / BookCacheDownloadGateway）：确定性脚本化响应与调用抓取；AI 网关按「端口注入 + 脚本化
    Content/Reasoning 流」产出，**不伪造 AI 输出**（无网络、无模型调用）。
  - GSON bridge：对齐真实 GSON（`GsonExtensions.kt:42`：setPrettyPrinting + disableHtmlEscaping + serializeNulls 默认 false）
    在 ExportBookshelf 的两路输出（pretty 两空格缩进、null 键省略、HashMap 键迭代序 author→intro→name）。
  - android.content.Context / Uri / OutputStream + FileUtils：URI 写出走内存流（RecordingOutputStream 记录 closed 与文本）；
    exportToFile 在 Kotlin 侧写真实临时目录 `apk2hap-domain-b5-export/books.json` 后读回文本再删除（行内只记文件名与内容，
    不含绝对路径），TS 侧走记录 stub。
  - MD5Utils：Java MessageDigest MD5 小写 hex（与产品 `utils/MD5Utils.ets` 逐位一致）；网络 / 数据库 / 文件系统 / AppModule
    装配不在证据范围。
- 替身失效范围：
  - 共享 gson stub 的 `JsonObject` / `JsonPrimitive` `toString` 不做字符串转义（原样拼接），因此 CleanSelectedText 的
    user content 场景只使用单行、无引号 / 换行的字符串；带转义内容由产品 `JSON.stringify` 产生的真实行为不在本案 golden 断言面。
  - Java `HashMap` 键序只对固定三键（author / intro / name）成立；换键集不复用该结论。
  - `AiArtifact.STATUS_SUCCESS` 数字差异：上游 = 2、产品实体无常量按 `AiTaskManager` 口径用 1；本案按语义 `SUCCESS` 标签对比
    （不比较原始数字），与既有 `GenerateChapterSummary` / `AiTaskManager` 同口径。
  - 真实 URI 选择器、系统文件权限与写入持久化、AI 真实网络响应均未验证（ExportBookshelf 的 C 项：URI 选择器 / 文件写验证
    登记为未验证，归 device）。
- 未验证项：整棵产品树 ArkTS 编译 / 可达性由 Lead 统一构建门禁另测；本 case 的 8 场景 52 项只覆盖 Node 重放面。

## 上游 → 产品对照（5 文件 / 1,358 行 + 2 处 model 缺件）

| 上游文件（`domain/` 下） | 行 | 产品 `.ets` | 形态映射 |
|---|---|---|---|
| `usecase/AiTextFactoryUseCase.kt` | 410 | `usecase/AiTextFactoryUseCase.ets` | 嵌套 `Request`→顶层 `AiTextFactoryRequest`（必填在前，默认值逐项对齐）；sealed `StreamEvent`→抽象基类 `AiTextFactoryStreamEvent`+3 子类；`Flow<StreamEvent>`→尾参 `onEvent` 回调；`Result<String>`→Promise reject；`Flow` 观察→AiTaskManager 回调+退订；`AiArtifact.STATUS_SUCCESS`→`ARTIFACT_STATUS_SUCCESS=1` |
| `usecase/CleanSelectedTextUseCase.kt` | 346 | `usecase/CleanSelectedTextUseCase.ets` | 同口径；Gson `JsonObject` / `JsonParser`→按字段序拼 JSON + `JSON.parse` 校验（含三反引号围栏与首尾 `{}` 截取）；顶层 `parseCleanReplacement` 保留并 export |
| `usecase/GenerateBookshelfAutoGroupPlanUseCase.kt` | 487 | `usecase/GenerateBookshelfAutoGroupPlanUseCase.ets` | 私有 `PromptBook` / `InputBudget`→文件内类；`Gson()`→`JSON.stringify` DTO（字段插入序一致）；`String.toByteArray(UTF_8).size`→手算 UTF-8 字节（代理对 4 字节、孤立代理项 1 字节）；`preset.runtimeOptions` 依赖 AiModels 本批补齐；Flow 进度→回调 |
| `usecase/ExportBookshelfUseCase.kt` | 79 | `usecase/ExportBookshelfUseCase.ets` | Context / Uri / OutputStream→端口 `BookshelfExportContext` / `BookshelfExportOutputStream`（Uri / File→string）；`JsonWriter` + GSON→手写 Gson pretty 输出；`Result<T>`→Promise reject；本地 `BookUiItem` 为扁平字段（name / author / bookUrl） |
| `usecase/CacheBookChaptersUseCase.kt` | 36 | `usecase/CacheBookChaptersUseCase.ets` | `Iterable<Int>`→`number[]`、`distinct()`→保序去重数组、`toSet()`→`Set<number>`（插入序）；canonical `CacheDownloadModels`（M-1 已落，直接复用）；`BookCacheDownloadGateway`→同形端口 `CacheBookChaptersDownloadPort`（见下） |

### AiModels 缺件补齐（`domain/model/AiModels.ets`）

- 新增 `AiPromptTemplate` 三常量（`DEFAULT_CHAPTER_SUMMARY` / `DEFAULT_CLEAN_SELECTION` / `DEFAULT_TEXT_FACTORY`，上游
  `domain/model/AiModels.kt:46-57` 逐字）。
- `AiTaskPresetConfig` 补第 7 字段 `runtimeOptions: AiTaskRuntimeOptions = new AiTaskRuntimeOptions()`（上游 `AiModels.kt:322` 起
  data class；旧 6 参调用点兼容）。

### 端口 / 缺件登记（写域外，接线时适配）

| 上游调用 | 产品端口 / 现状 | 缺口事实 |
|---|---|---|
| `BookCacheDownloadGateway.start(CacheDownloadRequest)` | `CacheBookChaptersDownloadPort`（`CacheBookChaptersUseCase.ets`） | 产品 `domain/gateway/BookCacheDownloadGateway.ets:1,9` 仍绑定 `BatchCacheDownloadUseCase` 旧最小投影（`selection: ChapterRange`）；实现 `data/repository/CacheBookDownloadRepository.ets` 与 `data/repository/manga/MangaReaderDataRepository.ets` 按旧形状构造；本卡写域只到 `domain/usecase/**`，未改 `data/**` 与既有 case 钉（`manga-reader-sheets` / `manga-data-gateway-wiring`）。接线待网关迁移到 canonical `CacheDownloadModels` 后把端口换回 `BookCacheDownloadGateway` |
| `ExportBookshelfUseCase(context, bookRepository)` | `BookshelfExportContext` + 产品 `BookRepository` / `Book` / `BookUiItem` | Context / Uri / FileOutputStream 无鸿蒙同名 API（平台替身）；本地 BookUiItem 为扁平模型；URI 选择器与文件写验证归 device（C 项，未验证） |
| `AiTaskManager` | 产品真实 `domain/usecase/AiTaskManager.ets` | 本案 golden / 重放在边界处按 stub 注入（真实类已有 `cases/ai-task-manager` 覆盖）；产品接线直接注入真实 AiTaskManager |
| `Book.getDisplayIntro()` | 产品 `data/entities/Book.ets:711` | 已存在，直接调用 |

## 平台替身 / 偏差登记（B 档）

- Context / Uri / OutputStream → `BookshelfExportContext` / `BookshelfExportOutputStream`（替身可证 = 写出文本 / close / 打不开 URI 走
  「Failed to open output stream」；失效 = 真实系统选择器与文件权限）。
- `Result<T>` → Promise reject / resolve（与 AiTextGateway / AiTaskManager 既有口径一致）。
- `Flow<event>` → 回调尾参（executeStream）；`Flow` 观察 → 回调 + 退订函数（observeTask / observeTaskById）。
- sealed interface / data class → 抽象基类 + 子类 / 顶层类（类名拼接外层名，kind 保留上游变体名，instanceof 判型）。
- GSON / JsonWriter → 手写 pretty JSON（对齐 prettyPrinting + disableHtmlEscaping + serializeNulls=false；HashMap 键序按 Java
  HashMap 迭代序固定为 author→intro→name）。
- FileUtils.delete / createFileWithReplace → 产品 `utils/FileUtils.ets` 同名方法（重放里以记录 stub 替代真实文件系统 IO）。
- `AiArtifact.STATUS_SUCCESS` 值差异（上游 2 / 产品 1）按语义标签对比，属既有口径登记（AiTaskManager TODO 1 /
  GenerateChapterSummary）。
- 共享 gson stub 的 JsonPrimitive.toString 不转义（见失效范围）。

## 场景表（8 场景 / 52 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s01_cache_book_chapters` | 6 | distinct 保留首见序进 Set、空集返 0 不发请求、Range 边界（倒序返 0 不发请求）、Manual 来源、request 形状 |
| 02 | `s02_export_bookshelf` | 5 | pretty JSON（author→intro→name / null intro 省略 / 自定义简介优先）、空数组 `[]`、URI 写出 + close（bad URI 报错）、exportToFile 路径 books.json + FileUtils 调用序列 + 内容 |
| 03 | `s03_ai_text_factory_execute` | 7 | 单块提示词 / 参数（AUTO→预设 MEDIUM）、reasoning 覆盖 HIGH + temperature / maxOutputTokens + artifactContentHash、缓存命中不发请求、skipCache 绕过（id 带时间戳归一）、三条校验错误、preset 回退链（unknown→CHAT）、多块（maxCharsPerChunk 500→1000 夹取）2 块 + 合并 |
| 04 | `s04_ai_text_factory_stream_start` | 7 | 流事件序列 Content / Reasoning / Done、缓存流 Content+Done（空 reasoning）、空输出报错、多块流走 generate + Content(merged)+Done、start 托管（artifact id / 提交 / reporter 记录）、skipCache 时间戳归一、observe 转发参数 |
| 05 | `s05_clean_selected_text_execute` | 6 | 默认提示词 + maxOutputTokens 夹到 1200、自定义提示词 + 800 + reasoning LOW、缓存命中、空选中 / 超长 / 无模型三条错误、上下文 takeLast(1000)、parseCleanReplacement 7 例（前后缀 / 花括号 / 围栏 / 非字符串 / null / 缺键 / 无对象） |
| 06 | `s06_clean_selected_text_stream_start` | 6 | 流事件 + Done(replacement/rawText/reasoning) + upsert、缓存流 Content+Done(cached,cached,"")、空选中 / 超长 / 空响应错误、start 托管 artifact id / 提交 / reporter、observe 转发、无预设报错 |
| 07 | `s07_autogroup_preflight` | 8 | loadSource、默认 incrementalOnly 过滤已分组、incrementalOnly=false 全量、全已分组零请求空计划、空书源 / 无模型 / 容量不足三类异常、预算切批 estimated=4 |
| 08 | `s08_autogroup_generate_revise` | 7 | 单批生成（组名截断 / reuseExisting / toShortReason / ignored / 进度 / 完整提示词含 temperature 0.3 + reasoning OFF）、deep thinking + intro + currentGroups（temperature null + HIGH）、多批共享组名 4 批合并（同组合并 / 进度 / 请求哈希）、InvalidResponse、AI 失败、revise 提示词（currentPlan JSON / 去空白指令 / 遗留 ignored 补空）、空指令报错 |

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| s01 `c01_execute_distinct` | `ret:3|uA|Indices[3,1,2]|Manual` | `CacheBookChaptersUseCase.kt:12-23`（distinct 保序 + toSet） |
| s02 `e01_export_to_json` | `"author"` 在 `"name"` 前、`u3` 无 `intro` 键 | `ExportBookshelfUseCase.kt:28-34`（hashMapOf = HashMap）+ GSON pretty / serializeNulls=false |
| s03 `t03_execute_cached` | `reqCount:0`、`upsertCount:0` | `AiTextFactoryUseCase.kt:109-116`（缓存命中直接返回） |
| s03 `t07_execute_multichunk` | 3 次请求（2 块 + 合并） | 同文件 `:137-146`（maxCharsPerChunk.coerceAtLeast(1000) + 多块合并） |
| s04 `t08_execute_stream` | `D:Hello/think-1-2` | 同文件 `:350-390`（reasoning 累积）、`:263`（Done） |
| s05 `c01_execute_default_prompt` | `maxTok:1200` | `CleanSelectedTextUseCase.kt:149-151,314`（coerceAtMost(MAX_OUTPUT_TOKENS)） |
| s05 `c06_parse_replacement` | 7 例中 4 例 `err:Error:AI returned an invalid replacement` | 同文件 `:318-345`（围栏 / 首尾 {} / require 校验） |
| s06 `c13_start` | id `u1_2_clean_selection_<hash>_m1` | 同文件 `:50-82`（artifact id 拼接 + taskManager.submit） |
| s07 `p08_batch_estimate` | `effective:1000|estimated:4` | `GenerateBookshelfAutoGroupPlanUseCase.kt:229-244`（outputReserve 500 → contextTokenLimit 1000）+ `:290-298`（batch 预算 -640 coerceAtLeast 512） |
| s08 `g03_generate_multi_batch` | 4 批、GroupA 合并 u1+u2+u4 | 同文件 `:67-112`（批循环 + 共享组名）+ `:428-455`（mergePlans） |
| s08 `g06_revise` | `ignored[u2:;u3:]` | 同文件 `:447-452`（未覆盖书补 ignored reason ""） |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/domain-b5 --refs .tmp-work/refs --json --timeout 180000

# 仅当需要重算 golden 时（先跑 prepare，把 pin commit 的 17 文件闭包落到 refs 下）
node cases/domain-b5/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/domain-b5/closure \
  --main .tmp-work/refs/domain-b5/closure/Main.kt \
  --manual-extractions cases/domain-b5/manual-extractions.json \
  --out .tmp-work/refs/domain-b5/out --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=52`；`apk2hap case` 三 stage PASS。
重算 golden 后把 `.tmp-work/refs/domain-b5/out/golden.json` 拷回 `cases/domain-b5/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/domain-b5/golden.json` | `4ccc88187239315fe7a577c42df31967f336fbf8fa0662e558547ceda7d4c390` |
| `cases/domain-b5/harness/Main.kt` | `1244d4b9ac54b36cd78f4d639f1eb317c404502460fab4d0a3427d1c06043197` |
| `cases/domain-b5/manual-extractions.json` | `10a660c552c180f961003a6bc77334ec08b6a0e9c326ba93fef909432b051df4` |
| `cases/domain-b5/src/prepare.mjs` | `e4ef464c48d7b3ca5244c5c93d424c9b4bf9f03fa45436743120a387c06d4a50` |
| `cases/domain-b5/src/scenarios.ts` | `461a933c7a9f077e3b4b248beacbc99e5845b26ebac3f9599e50f2f698938ff9` |
| `cases/domain-b5/case.json` | `64fbc0fd31d518b484dc80024fd97423a6707120079d8257adf66ae15f0c2296` |

## 去重与 import 收口（§5.1 替换即删除）

- 5 个 usecase 均为新落盘规范路径；`node scripts/find-reuse.mjs` 逐项核对未发现既有同能力实现（AiTextFactory / CleanSelectedText /
  GenerateBookshelfAutoGroupPlan / ExportBookshelf / CacheBookChapters 均无同名 / 内联副本）。
- `AiPromptTemplate`：此前仓内只有 `AiProfileRepository.ets:90` 的私有常量 `DEFAULT_CHAPTER_SUMMARY_PROMPT`（data/** 白名单，
  且不在本卡写域）；本批在 `domain/model/AiModels.ets` 落 canonical `AiPromptTemplate`，data 侧常量按 §5.1 data/** 白名单保留，
  接线时可改用 canonical 常量。
- `runtimeOptions`：`AiTaskPresetConfig` 补齐上游第 7 字段（旧 6 参构造点兼容，无需改调用方）。
- `CacheDownloadModels.ets`：M-1 已落（`cases/cache-download-state-store` 取证），本案 direct reuse，不新建第二份。
- 没有修改既有文件；没有删除旧文件。

## 转写面（重要）

- 5 个目标全部落到同名路径 `.ets`，无未转文件。
- 未接线说明：5 件按 1:1 面落盘，产品 UI / AppModule 调用点接线归后续卡片（同 domain 批 1–4 的交付口径）；
  `CacheBookChaptersDownloadPort` 与 `BookshelfExportContext` 需要装配层适配实现。
- 平台替身与 C 项未验证面（URI 选择器、真实文件写、AI 网络）见上「平台替身 / 偏差登记」与「证据边界」。
