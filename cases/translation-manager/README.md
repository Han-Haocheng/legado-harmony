# translation-manager —— model 批 M-4：章节翻译任务管理（2 文件）

来源：任务卡 #651（承接 #632 侦察 §2.6 / §4 M-4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
上游前缀 `app/src/main/java/io/legado/app/model/translation/`，产品前缀 `entry/src/main/ets/model/translation/`。
本 case 接续既有同名切片（原 2 文件 / 14 场景 / 36 项）：就地刷新为「pin 真身 golden + 产品 .ets 重放」，不另立第二份；
旧 `src/store.ts`、`src/replay.ts`、`src/store-only/store.ts` 与根 `prepare.mjs` 已在本批删除。

## 证据边界

- golden 由 pin commit 的 4 个上游 Kotlin 文件真身经 kotlinc 编译执行产出：`TranslationManager.kt`(202)、
  `TranslationChapterState.kt`(35)，以及闭包依赖 `TranslationCacheGateway.kt`(70)、`TranslationCache.kt`(29)。
- 边界替身共 10 个文件（`manual-extractions.json` 内联 content 注入，闭包目录保持干净）：`kotlinx.coroutines`、
  `kotlinx.coroutines.flow`、`org.koin.core.component`、`androidx.annotation.Keep`、`Book`+`BookChapter`、
  `TranslationSettings`、`TranslationSettingsGateway`、`BookHelp`、`Coroutine`、`TranslateChapterUseCase`。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（`src/prepare.mjs` 落在 `.tmp/tree`，Node `--experimental-strip-types`），
  证明的是产品实现与本案替身语义逐项一致；**不等于**原 Android 实现的运行时等价，也**不是** ArkTS 运行时验证。
- `TranslationChapterTaskFlow` 只承载 `value` / `update` / `subscribe`；真实 StateFlow 的相等去重、收集挂起与并发写未建模。
- `synchronized` / `@Synchronized` 在 ArkTS 单线程模型下省略；并发互斥面不属本 case 证据。
- 失败文案：上游 `error.message ?: "Translation failed"`；本端 `Error.message` 恒为 string，空串（等价上游 null message）回落默认文案。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `model/translation/TranslationManager.kt`(202) + `model/translation/TranslationChapterState.kt`(35) |
| 闭包 | `minimal` 路径等价：4 文件（上述 2 个 include + 2 个 gateway/entity 依赖），全部从 pin commit 的 git blob 就位 |
| 边界 stub | 10 个（`stubs/*.kt` 为文档镜像，内联 content 为真源） |
| 场景 | **14 个场景 / 36 项**，全部确定性 |
| 转写产物 | `TranslationManager.ets`(326 行) + `TranslationChapterState.ets`(73 行) |
| 期望数字 | fidelity **100%（36/36 项、14/14 场景）**；case 三 stage PASS |

## 上游 → 产品对照（2 文件 / 237 行）

| 上游文件 | 行 | 产品 `.ets` | 形态映射 |
|---|---|---|---|
| `TranslationChapterState.kt` | 35 | `TranslationChapterState.ets` | data class → readonly 字段类 + `copy(patch)`（TextChunk 同口径）；enum 成员名即值 |
| `TranslationManager.kt` | 202 | `TranslationManager.ets` | `object : KoinComponent` → 静态类 + `install(deps)`；`MutableStateFlow` → `TranslationChapterTaskFlow`；`File` → 路径字符串 + `@kit.CoreFileKit`；`Result.onSuccess/onFailure` → try/catch |

## 平台替身四档登记（第四档：平台替身）

| 上游依赖 | 本端形态 | 可证范围 | 失效范围 |
|---|---|---|---|
| Koin `by inject()` | `TranslationManager.install(deps)`（组合根注入） | 依赖字段名与调用序列 | Koin 容器作用域、懒加载时机、多实例替换 |
| `MutableStateFlow<TranslationChapterState>` | `TranslationChapterTaskFlow`（当前值 + `subscribe`） | `value` 读取、`update` 后立即可见、订阅回调 | 相等值去重、collector 挂起、背压、并发写 |
| `Coroutine.async { }` + `withContext(Dispatchers.IO)` | `TranslationTaskRunner.launch(task)` + async/Promise | 任务入队顺序由注入 runner 决定，`onError` 不用于本类 | 真实协程调度、取消传播、线程切换 |
| `File.exists()/readText()` | `getCacheFile` 返回路径字符串 + `@kit.CoreFileKit` `accessSync`/`readTextSync` | 存在性与文本读取结果（重放用 fake fs 注入） | 真实文件系统权限、编码、IO 异常细节 |
| `BookHelp.getContent(book, chapter)` | `BookContentReader.getContent` 端口 | 原文缺失返回 null 的分支 | 真实 `BookHelp.ets` 尚无 `getContent`（缓存/本地书解析未接线） |
| `@Synchronized` / `synchronized(lock)` | 省略（单线程） | 顺序调用下的注册/去重/清理 | 多线程竞态与互斥 |

### 前置缺口登记（未在本批收口）

`domain/usecase/TranslateChapterUseCase.ets:88` 的内联 `TranslationCacheGateway` 只有 7 个方法，缺 `getCacheFile` 与
`deleteTranslation`；实现类 `data/repository/TranslationCacheRepositoryImpl.ets:38` 已有 `getCacheFile`，并在 70 行已有
`deleteTranslation`。本批写域不含 `domain/**`，故未改该接口；`TranslationManager.ets` 在模型侧声明窄端口
`TranslationCacheFileGateway`（`getCacheFile` / `deleteTranslation`），待 domain 车道补齐 canonical gateway 后替换 import。

## 场景表（14 场景 / 36 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s1_no_cache` | 2 | 无缓存：`hasTranslatedCache=false`、`getCachedTranslation=null` |
| 02 | `s2_has_cache` | 2 | 有缓存：存在且读出正文 |
| 03 | `s3_no_content` | 3 | 原文缺失：返回 null、无注册、不排任务 |
| 04 | `s4_cache_blocks_start` | 1 | 缓存存在时即使原文存在也不启动 |
| 05 | `s5_start_ok` | 4 | 启动返回 Translating flow、可查到、排 1 个任务、onTranslateStarted 未在 drain 前触发 |
| 06 | `s6_dedup` | 1 | 重复启动返回同一 flow 实例、不再排队 |
| 07 | `s7_progress` | 5 | onProgress 回调期间 chunk/mixed 已更新；drain 后 Translated、key 移除 |
| 08 | `s8_thinking` | 3 | onThinkingChanged true→Thinking、false→Translating，终态 Translated |
| 09 | `s9_failure` | 2 | 失败：Failed + 异常 message，key 移除 |
| 10 | `s10_empty_message` | 1 | 空 message 回落 `Translation failed` |
| 11 | `s11_delete_cache` | 2 | `deleteTranslationCache` 删缓存 + 清状态 |
| 12 | `s12_clear_state` | 4 | 清状态后任务启动即 return，flow 状态不变 |
| 13 | `s13_clear_all` | 3 | 两条在途任务一起清；drain 后累计 asyncCalls |
| 14 | `s14_target_language` | 3 | targetLanguage 每次现取：en 命中、zh 不命中 |

## 复现

```bash
apk2hap case --case cases/translation-manager --refs .tmp-work/refs --json
node cases/translation-manager/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/translation-manager/closure --main .tmp-work/refs/translation-manager/closure/Main.kt --manual-extractions cases/translation-manager/manual-extractions.json --out out/case/translation-manager/golden --json
node --experimental-strip-types cases/translation-manager/src/scenarios.ts
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `7749dbf6d76e41b16a84c65ac2e837aeead9e5526a7527acfad3d89b3cb1294f` |
| `harness/Main.kt` | `5bb3a38464991b0bfca4fdd952499d1e381b74dc83e66966429fdb489506e750` |
| `manual-extractions.json` | `56e957a355cc76d73c8932d98833bfb5f004bf34d81e0444b26fc73850c854bd` |
| `src/prepare.mjs` | `288189de3ea41626ae275f8e76dcefa670a61cdf5ce46a5494b6010b22220c6f` |
| `src/scenarios.ts` | `bf40019119cf8911d29df08af5e64bcd6278ac45d8895a7a4f33c267d4b625e8` |
| `case.json` | `ce47f677b57480a20771f09f8652b4528832b8c46ff9d141c4a7793ad2b12655` |

## 未验证风险

1. 真实 StateFlow 订阅、相等去重、并发读写未建模；`TranslationChapterTaskFlow` 订阅回调只证单线程顺序。
2. 真实文件 IO（`@kit.CoreFileKit`）未在 golden/重放路径执行；重放以 `__replay__/CoreFileKit.ts` fake fs 替代。
3. `BookHelp.getContent` 与真实 `TranslateChapterUseCase` 的分块/重试/网络行为不在本 case 边界内（替身由 script 注入）。
4. 产品树内暂无其它文件 import 这两个新模型（`ReadBook.kt` 与 `ReadAiDelegate`/`ReadBookViewModel` 接线未做），可达性由 Lead 全量构建复核。
