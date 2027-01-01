# cache-download-state-store —— model 批 M-1：cache 纯模型 5 文件

来源：任务卡 #634（侦察 #632 `.tmp-work/model-inventory.md` §2.2 / §4 M-1）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点树 `origin/main` `59a1c17`。上游路径前缀 `app/src/main/java/io/legado/app/model/cache/`，产品路径前缀 `entry/src/main/ets/model/cache/`。

本 case 承接既有 `cache-download-state-store`（原 2 文件切片 Models+StateStore、10 场景），按 §5.1 就地扩展为 M-1 的 5 文件 / 24 场景，
不另立第二份 case；转写主体也从 case 内 TS 转写改为产品 `.ets` 真身重放（原 TS 转写、store-only、根 prepare.mjs 与 stubs 文件已在本批删除）。

## 证据边界

- golden 由闭包内 5 个上游 Kotlin 文件真身经 kotlinc 编译执行产出；唯一边界 stub 是 `kotlinx.coroutines.flow`
  （`MutableStateFlow` + `asStateFlow`/`update` 扩展，仅 `CacheDownloadStateStore.kt` 使用），只经 `manual-extractions.json` 的内联 content 注入，
  闭包目录自身保持干净。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；`prepare.mjs` 只改 import 后缀、
  接口类型导入与纯值 enum 展开），证明的是 ETS 语义与本案替身语义一致；**不是** ArkTS 运行时等价，也**不**是原 Android 实现等价的证明。
- `stateFlow` 按本仓口径改写为 `get state()` + `subscribe(listener)`（同 `model/audio/ReadAloudSessionStore.ets`）；
  golden 只驱动 `state` / `bookState` 与方法语义，不覆盖真实 StateFlow 的「相等值不重发 / collector 挂起」并发语义。
- Queue 的 `synchronized(explicitIndices)` 在 ArkTS 单线程模型下省略锁；golden 与重放都是单线程顺序调用，不证并发互斥面。
- `CacheChapterProgress.fraction` 上游 `Float` → 产品 `number`；s11 用 1/4、3/4、2/0、2/-3 这类可精确表示的值并以 4 位小数断言，
  不覆盖非二进制精确分数的 Float 舍入面。
- 5 个产品文件当前未被产品树其它文件 import（`CacheBookModel` / `CacheBookService` 属 M-5 批次）；接线与
  `domain/usecase/BatchCacheDownloadUseCase.ets:13-29` 内联投影的删除不在本卡写域，留待 M-5 收口（届时 reachability 才覆盖这 5 文件）。
- 既有 `cases/cache-download-repository` 不受影响（它转写的是已落地的 `CacheDownloadRepository.kt`，不在本清单）。

## 上游 → 产品对照（5 文件 / 708 行）

| 上游文件 | 行 | 产品 `.ets` | 形态映射 |
|---|---|---|---|
| `CacheDownloadModels.kt` | 77 | `CacheDownloadModels.ets` | 常量/函数同名；sealed interface 变体→顶层类 `ChapterSelectionRange` / `ChapterSelectionIndices` / `ChapterSelectionSingle` 实现 `ChapterSelection`；data class→readonly 字段类；enum 成员名即字符串值；`Float`→`number` |
| `CacheDownloadQueue.kt` | 348 | `CacheDownloadQueue.ets` | 私有嵌套类 `IntRangeSet` / `RangeCursor`→模块级私有类（区间用 `IntSpan`）；ArrayDeque→数组；`linkedSetOf`→`Set`；重载 `enqueue(request)` / `enqueue(selection)`→`enqueue` / `enqueueSelection`；`synchronized` 省略 |
| `CacheDownloadAdmissionQueue.kt` | 59 | `CacheDownloadAdmissionQueue.ets` | ArrayDeque→数组；`size` / `isEmpty` / `shouldQueue` / `add` / `pollReady` / `removeBook` / `drainAll` / `clear` 同名 |
| `CacheDownloadStateStore.kt` | 162 | `CacheDownloadStateStore.ets` | MutableStateFlow→当前值 + `subscribe`；data class copy→显式 new；其余方法名与判定逐条对齐 |
| `ExplicitCacheBookFifo.kt` | 62 | `ExplicitCacheBookFifo.ets` | ArrayDeque→数组；HashSet→`Set<string>`；方法名同名 |

合计 5 文件 / 708 行（上游 `wc -l` 口径）。

## 场景表（24 场景 / 105 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s1_enqueue` | 2 | 入队汇总 waiting/running + failureMessage 清空 |
| 02 | `s2_success` | 1 | `markSuccess` running 清零、success+1、总 success |
| 03 | `s3_failed` | 1 | `markFailed` failedIndices 入集、totalFailure +1 |
| 04 | `s4_message_kept` | 1 | `markBookFailed` 后空队列更新保留 failureMessage |
| 05 | `s5_clear_failure` | 1 | `clearFailure` 移除 failedIndices，failureMessage 仍计 1 |
| 06 | `s6_progress` | 1 | 章节进度 phase / fraction / size |
| 07 | `s7_two_books` | 1 | 跨书汇总 totalRunning |
| 08 | `s8_clear_runtime` | 1 | `clearRuntimeState` 只保留有 paused/failed/message 的书 |
| 09 | `s9_remove_book` | 1 | `removeBook` 重算 |
| 10 | `s10_clear` | 1 | `clear` 归零 |
| 11 | `s11_models` | 11 | retry limit / backoff / 默认 source / 三变体字段 / 枚举名 / fraction 4 值 / 默认 State 与 BookState |
| 12 | `s12_queue_range` | 10 | Range 等待数、等待列表、snapshot、`next`、`isWaiting`、`hasLaunchableChapter`、耗尽 |
| 13 | `s13_queue_explicit` | 9 | selection-only 不置 explicit、Indices/Single 顺序、request 形式按 source 决定 explicitIndices |
| 14 | `s14_queue_remove` | 8 | `removeChapter` 打孔、对已下发/未排队返回 false、等待数与 drain |
| 15 | `s15_queue_running` | 9 | running 章节挤入 indices、`hasLaunchableChapter` 扣 blocked、再次请求已下发章节 |
| 16 | `s16_queue_prioritize` | 6 | `prioritize` 从 range 挖孔提到队首 + 已下发章节 prioritize |
| 17 | `s17_queue_clear` | 3 | `clear` 清状态、非法区间（end < start）不入队 |
| 18 | `s18_queue_multi_range` | 7 | 多 Range 游标 FIFO 顺序与 `mergedPendingRanges` 计数 |
| 19 | `s19_admission_should_queue` | 6 | `shouldQueue` 判据（空 / below / fullOther / fullActive / maxZero） |
| 20 | `s20_admission_poll_ready` | 6 | `pollReady` 优先 active 书、容量满返回 null、FIFO、空队列 |
| 21 | `s21_admission_remove_drain` | 5 | `removeBook` 全删、`drainAll` 取空、`clear` |
| 22 | `s22_fifo_ensure_move` | 5 | `ensure` 去重、`moveToHead` / `moveToTail`、缺失书不变 |
| 23 | `s23_fifo_head_where_remove` | 5 | `headWhere` 谓词、`remove` 返回值 |
| 24 | `s24_fifo_urls_besides_clear` | 4 | `urlsBesides`、`snapshot` 副本、`clear` |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/cache-download-state-store --refs .tmp-work/refs --json --timeout 180000

# 只跑该 case 的切片门禁（conventions + case.ts）
node scripts/gate-harmony-slice.mjs --case cache-download-state-store --no-cache --refs .tmp-work/refs --json

# 仅当需要重算 golden 时（先跑 prepare，把 pin commit 的 5 文件闭包与 harness 落到 refs 下）
node cases/cache-download-state-store/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/cache-download-state-store/closure \
  --main .tmp-work/refs/cache-download-state-store/closure/Main.kt \
  --manual-extractions cases/cache-download-state-store/manual-extractions.json \
  --out out/case/cache-download-state-store/golden --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=105`（105/105 项、24/24 场景）；`apk2hap case` 三 stage PASS。
重算 golden 后把 `out/case/cache-download-state-store/golden/golden.json` 拷回 `cases/cache-download-state-store/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/cache-download-state-store/golden.json` | `538aa1c2717acdc70d15e6c7eca373fca3ac09801575dab43eba497d3c223fa6` |
| `cases/cache-download-state-store/harness/Main.kt` | `da3b0359165543bcfbbc3a5d3d60e7b4b6d6a0a3001a4f40aec67cc2a42ee626` |
| `cases/cache-download-state-store/manual-extractions.json` | `850f2706767ebd207dfb9837d22eebd3a4a61724095f3679c3beb2d2e383192e` |
| `cases/cache-download-state-store/src/prepare.mjs` | `eb6a5247674debdb3166f1284e229cb9d76f4a1e73c3fed215e67e1f11bacef7` |
| `cases/cache-download-state-store/src/scenarios.ts` | `a05d6b94c75476100ea0a24fe26db4dc91fc220a02ae8a4fb08741ad29d669ff` |
| `cases/cache-download-state-store/case.json` | `b7c4075dfbb0b87f414b2740d49154f78fa2f29be037a06a1b9f55fffed9d7d6` |

## 转写面（重要）

- 5 个目标文件的转写面闭合：上游 5 个 `.kt` 全部落到产品同名路径 `.ets`，没有未转文件。
- 全部形态改写逐条列在「上游 → 产品对照」表：`ChapterSelection` 嵌套变体→顶层类（判型 `instanceof`）、重载 `enqueue`→`enqueue`/`enqueueSelection`、
  `stateFlow`→`get state()` + `subscribe`、`synchronized` 省略、`Float`→`number`。它们都是 ArkTS 语言限制下的形态映射，不是语义裁剪。
- 未验证项：ArkTS 编译与运行时（本批不构建产品全量，由 Lead 统一跑）；StateFlow 并发语义；`synchronized` 互斥面；
  `Float` 非精确分数舍入面；产品 import 接线（M-5 前 5 文件是死码，reachability 不覆盖）。
- 产品侧收口缺口（不在本卡写域）：`domain/usecase/BatchCacheDownloadUseCase.ets:13-29` 仍保留 `CacheDownloadRequest` / `ChapterRange` /
  `CACHE_SOURCE_BATCH` 的最小投影，且 `domain/gateway/BookCacheDownloadGateway.ets` 与 `data/repository/{CacheBookDownloadRepository,manga/MangaReaderDataRepository}.ets` 仍 import 该投影；
  按 §5.1 应在 M-5 接入时改为 import 本批 `model/cache/CacheDownloadModels.ets` 的 1:1 类型并删除内联投影。
