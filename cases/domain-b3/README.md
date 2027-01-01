# domain-b3 —— domain 批 3：gateway 声明面 8 件（8 文件 / 177 行）

来源：任务卡 #638（侦察表 `.tmp-work/domain-inventory.md`，来自 #603）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；产品基线 `origin/main` `4490632`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 证据边界

- 8 个目标都是 Kotlin interface 纯声明（无方法体）。golden 由闭包内 11 个上游 Kotlin 文件（8 目标 + `TranslationModels.kt` / `ReadAloudSpeechModels.kt` / `WebDavBackup.kt`）经 kotlinc 编译后 Java 反射产出；10 条边界替身（`BookSource` / `BookSourcePart` / `SearchBook` / `Book` / `BookChapter` / `TranslationCache` / `BookSearchScope` / `MangaReaderSession` / `Flow` / `Keep`）只经 `manual-extractions.json` 内联注入，闭包目录自身干净。
- 重放侧从 `.tmp/tree` 下的产品网关源码解析成员名与参数个数（Node `--experimental-strip-types` 擦除 interface，无运行时值），并对随本批归位的 `BookDictionary` 走运行时字段/默认/copy 对拍；证明的是声明面与书词典模型语义一致，**不是** ArkTS 运行时等价。
- 反射口径：`declaredMethods` 剔除 synthetic/bridge 与含 `$` 的默认参数合成方法；`suspend` 尾参 `Continuation` 不计入参数个数；属性 getter（如 `isJianGuoYun`）与产品 `readonly` 属性同名同参（0）。
- 不覆盖：任何实现类（Room/文件/网络）、AppModule/Koin 装配、调用方 usecase 的行为；这些由既有 case（repoimpl-wave1、webdav-backup-chain 等）与 Lead 的统一构建承担。
- 替身失效范围：实体/scope 替身只保留类型身份，不证明字段布局；`Flow` 替身只证明返回类型引用。

## 上游 → 产品对照（8 文件 / 177 行）

| 上游文件（`domain/gateway/` 下） | 行 | 产品 `.ets` | 形态映射 |
|---|---|---|---|
| `BookSearchGateway.kt` | 12 | `gateway/BookSearchGateway.ets` | suspend→async；`List`→数组；scope 用 canonical `domain/model/BookSearchScope.ets` |
| `ChapterSpeechGateway.kt` | 22 | `gateway/ChapterSpeechGateway.ets` | suspend→async；`List`→数组 |
| `DictionaryGateway.kt` | 11 | `gateway/DictionaryGateway.ets` | 同步 fun→Promise；返回 canonical `BookDictionary`/`DictPair` |
| `ExploreBooksGateway.kt` | 15 | `gateway/ExploreBooksGateway.ets` | suspend→async；`key: String? = null`→可选参数 `key?: string \| null` |
| `MangaReaderSessionFactory.kt` | 5 | `gateway/MangaReaderSessionFactory.ets` | `fun interface`→单方法 interface |
| `ReadAloudVoiceGateway.kt` | 28 | `gateway/ReadAloudVoiceGateway.ets` | suspend→async；`Flow<List<T>>`→`Promise<T[]>` 快照；行类型用 domain 模型 |
| `WebDavBackupGateway.kt` | 14 | `gateway/WebDavBackupGateway.ets` | suspend→async；`val isJianGuoYun`→`readonly isJianGuoYun` |
| `TranslationCacheGateway.kt` | 70 | `gateway/TranslationCacheGateway.ets` | B1：`java.io.File`→路径 `string`；suspend→async；Long→number |

直接依赖复用产品已落地的 canonical：`domain/model/BookSearchScope.ets`、`data/entities/{BookSource,BookSourcePart,SearchBook,Book,BookChapter,TranslationCache}.ets`、`domain/model/{TranslationModels,WebDavBackup}.ets`、`domain/model/readaloud/ReadAloudSpeechModels.ets`、`domain/gateway/MangaReaderSession.ets`。

## 场景表（9 场景 / 20 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s01_book_search_gateway` | 2 | 成员 `getBookSourceParts:1,getBookSource:1,saveSearchBooks:1`，count=3 |
| 02 | `s02_chapter_speech_gateway` | 2 | 6 成员：`getAnalysis:4` / `upsertAnalysis:1` / `saveAnalysis:2` / `getSegments:1` / `replaceSegments:2` / `deleteChapter:2` |
| 03 | `s03_dictionary_gateway` | 2 | 3 成员：`getBookDictionaries:1` / `mergeDiscoveredPairs:2` / `clearBookDictionary:1` |
| 04 | `s04_explore_books_gateway` | 2 | 3 成员：`getBookSource:1` / `exploreBooks:4` / `saveSearchBooks:1` |
| 05 | `s05_manga_reader_session_factory` | 2 | 单成员 `create:0` |
| 06 | `s06_read_aloud_voice_gateway` | 2 | 13 成员（含 `withTransaction:1`、`getBinding:3`、4 个 observe/读/删绑定方法） |
| 07 | `s07_webdav_backup_gateway` | 2 | 7 成员（`isJianGuoYun:0`、`restore:1`、其余 5 个 0 参） |
| 08 | `s08_translation_cache_gateway` | 2 | 15 成员（`getCacheFile:3`、`saveChunk:10`、`computeCacheKey:4` 等） |
| 09 | `s09_book_dictionary` | 4 | 默认 `pairs=0`；字段 `u1|a->甲,b->乙|123`；`copy` 换 pairs/updatedAt 且 bookUrl 不变；copy 后原对象不变 |

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| s01 `getBookSourceParts` | 1 参（scope） | `BookSearchGateway.kt:8` `suspend fun getBookSourceParts(scope: BookSearchScope)`（Continuation 不计） |
| s02 `getAnalysis` | 4 参 | `ChapterSpeechGateway.kt:9-14` 四个形参 |
| s04 `exploreBooks` | 4 参（含默认 key） | `ExploreBooksGateway.kt:11-16`；`$default` 合成方法被剔除 |
| s06 `withTransaction` | 1 参（suspend lambda） | `ReadAloudVoiceGateway.kt:9` `<T> withTransaction(block: suspend () -> T): T` |
| s07 `isJianGuoYun` | 0 参成员（属性 getter） | `WebDavBackupGateway.kt:6` `val isJianGuoYun: Boolean` |
| s08 `saveChunk` | 10 参 | `TranslationCacheGateway.kt:52-63` 十个形参 |
| s09 `BookDictionary("u0")` | pairs 为 0 项 | `TranslationModels.kt:19-23` `pairs: List<DictPair> = emptyList()` |
| s09 `copy` | 新 pairs/updatedAt、bookUrl 沿用 | `TranslationModels.kt:19` data class `copy` 语义 |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/domain-b3 --refs .tmp-work/refs --json --timeout 180000

# 仅当需要重算 golden 时（先跑 prepare，把 pin commit 的 11 文件闭包落到 refs 下）
node cases/domain-b3/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/domain-b3/closure \
  --main .tmp-work/refs/domain-b3/closure/Main.kt \
  --manual-extractions cases/domain-b3/manual-extractions.json \
  --out out/case/domain-b3/golden --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=20`；`apk2hap case` 三 stage PASS。
重算后把 `out/case/domain-b3/golden/golden.json` 写回 `cases/domain-b3/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/domain-b3/golden.json` | `75b399ebf7f4c16fa26c43c44aab126abe361dab53a0b29faf32e9bfaa70c02e` |
| `cases/domain-b3/harness/Main.kt` | `2c8d141cc8c33ea3a6c618d1807331eea314c291ac34ec92377d6fc3a943c374` |
| `cases/domain-b3/manual-extractions.json` | `4cc0b8a27565964a5c2cf3d50cba209376f56677e0d4f23d0be48df54e99fae6` |
| `cases/domain-b3/src/prepare.mjs` | `f36a6f8b93061684797ed6eb390604f1695d0c5ba90c2038ae9230bffaa2d27c` |
| `cases/domain-b3/src/scenarios.ts` | `0f5e28ca921cc076c0da5dfed3677c11ea19eee66b30f58d62cbf03aaf767646` |
| `cases/domain-b3/case.json` | `4275c9d4684dd931ae86ba8435ca3f2309fc7a15508aa348152f834abd30efce` |

## 去重与 import 收口（`5.1 替换即删除）

- 删内联网关 7 处：`SearchBooksUseCase.ets`（`BookSearchGateway` + `BookSourcePartRef` + 同名 scope 常量类，改 import canonical `BookSearchGateway`/`BookSearchScope`/`BookSourcePart`）、`AnalyzeChapterSpeechUseCase.ets`（`ChapterSpeechGateway`）、`TranslateChapterUseCase.ets`（`DictionaryGateway` + `TranslationCacheGateway` + `DictionaryBundle`，改用 canonical `BookDictionary`）、`ExploreBooksUseCase.ets`（`ExploreBooksGateway`，保留本地平台替身 `ExploreBooksSourceGateway.copyWithTemporaryVariable`）、`SyncReadAloudVoicesUseCase.ets`（`ReadAloudVoiceGateway`，行类型改 domain `ReadAloudVoice`）、`WebDavBackupUseCase.ets`（`WebDavBackupGateway`）。
- 改 import / 类型面：`RefineSpeechWithAiUseCase.ets`（ChapterSpeechGateway canonical）、`SyncHttpTtsCatalogUseCase.ets`（managedScope 行类型 `ReadAloudVoice`，去实体 import）、`DictionaryRepositoryImpl.ets`（BookDictionary 归位 `TranslationModels.ets`，删就地声明）、`WebDavBackupRepository.ets`（gateway canonical import）、`ExploreRepository.ets`（同前 + copyWithTemporaryVariable 平台替身说明）、`ReadAloudVoiceRepositoryImpl.ets`（gateway canonical import + 主类同时 implements 网关 + `ReadAloudVoiceEntityGateway` 改 13 成员委托适配，保持 AppModule 装配调用不变）。
- 受影响既有 case：`repoimpl-wave1`（3 个钉刷新 + `ReadAloudVoiceGateway.ets` 新钉与新复制项）、`webdav-backup-chain`（`WebDavBackupRepository.ets` 钉刷新）；两条均复跑 PASS。

## 转写面（重要）

- 8 目标全部落同名路径 `.ets`，无未转文件。
- `TranslationCacheGateway.getCacheFile` 返回类型为上游 `java.io.File` → 本端缓存文件路径 `string`（B1 平台替身；实现类 `TranslationCacheRepositoryImpl` 已按路径读写，登记见 `docs/known-deviations.md` 平台替身节）；其余签名逐项映射（suspend→Promise、List→数组、String?→string|null、Long→number）。
- `MangaReaderSessionFactory.ets` 当前无产品 import 引用（上游消费者是 DI 与 `MangaReaderViewModel`；本批写域不含 AppModule / ui，未接线），按声明面交付；其余 7 个网关均被 usecase 或实现类引用。
- 未验证：整树 ArkTS 编译/可达性归 Lead 统一构建；本 case 只声明声明面与 BookDictionary 语义的 golden 结论。
