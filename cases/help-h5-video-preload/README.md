# help-h5-video-preload（逻辑层 1:1 · help 其它域批 H5：VideoBookPreloader）

来源：任务卡 #746（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H5，被测 VideoBookPreloader）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-746-help-h5`，本 case 被测 VideoBookPreloader，落点 `entry/src/main/ets/help/book/`（上游 `app/src/main/java/io/legado/app/help/book/`）。

## 被测面（1 目标文件）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `VideoBookPreloader.kt` | 60 | `help/book/VideoBookPreloader.ets` | `preload(bookUrl)`：幂等（完成前重复调用只跑一次）、并发上限 4、非视频/缺书/已有目录/缺源早退、tocUrl 空先 loadBookInfo、loadChapters 后 index 改写 0..n-1、一次 replaceChaptersAndUpdateBook 落库、异常吞掉并清 runningKey 可重试；另导出 `whenIdle()` 等待点与 `configure(deps)` 注入点 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 1 个上游 pin 文件（VideoBookPreloader.kt），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；11 场景 / 28 项 |
| golden sha256 | `8d5e5ad5b4b5c950d4e6d385ca4f7b76cc0116b9f2da8202ebc7b81d7ec941e8` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（28/28 项、11/11 场景）、`missingScenarios=0`、`totalItems=28` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 1 条（VideoBookPreloader.ets） |

## 场景表（11 场景 / 28 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_not_video | 2 | 非视频书只调 getBook，不落库 |
| s2_book_missing | 2 | 缺书只调 getBook |
| s3_existing_chapters | 2 | 已有目录只调 getBook,getChapterList |
| s4_source_missing | 2 | 缺源调 getBook,getChapterList,getBookSource 后停止 |
| s5_preload_flow | 4 | tocUrl 空：getBook,getChapterList,getBookSource,loadBookInfo,loadChapters,replace；old=v5/book=v5；index=0,1,2 |
| s6_toc_present | 3 | tocUrl 在：跳过 loadBookInfo，仍 loadChapters 并落库 |
| s7_empty_chapters | 2 | loadChapters 返回空：不调 replace |
| s8_dedup | 3 | 完成前重复 preload 只跑一次（getBookCalls=1）；完成后可再跑（=2、replace=2） |
| s9_failure_swallowed | 3 | getBook 抛错不外泄、不落库；清 key 后重试成功 |
| s10_load_failure | 4 | loadChapters 抛错不外泄、不落库；重试成功 |
| s11_old_book_url | 1 | loadBookInfo 把 bookUrl 改成 newUrl：old 仍为 oldUrl，replace 收到 newUrl |

## 平台替身与证据边界（VideoBookPreloader · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H5 四档登记」）

- `VideoBookPreloader.ets`：Koin/appDb/VideoContentRepository/BookRepository → `VideoBookPreloaderDeps`（`configure(deps)`；未注入时 preload 内抛错按上游 catch Throwable 吞掉，不预热）；`CoroutineScope+launch` → 异步 Promise 任务，另导出 `whenIdle()`；`Semaphore(4)+withPermit` → permit 计数 + FIFO 等待；`ConcurrentHashMap.newKeySet` → Set；`Book.isVideo` 复用产品 `Book.isVideo`；`replaceChaptersAndUpdateBook` 走 deps 端口。**可证范围**：s1–s11；**失效范围**：MAX_CONCURRENT=4 并发限流与第 5 个等待次序未进 golden（golden launch 替身入队同步 drain）；issue #759 已把 `domain/usecase/AddToBookshelfUseCase.ets` 改为调用 `VideoBookPreloader.preload(b.bookUrl)`；`configure(deps)` 组合根注入与 AddToBookshelfUseCase 的 UI 调用方（BookshelfConflictController/ExploreShowViewModel/SearchViewModel/HomepageViewModel）仍待 AppModule/UI 域接线。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（appDb DAO / VideoContentRepository / BookRepository / Koin GlobalContext / Book·BookChapter·BookSource / BookType / kotlinx.coroutines 与 sync）。**golden 基于 stub，不等于真实 Android/Koin/协程运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（Book/BookChapter/BookSource 为同形最小替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h5-video-preload/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h5-video-preload/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h5-video-preload/golden.json --actual out/case/help-h5-video-preload/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/book/VideoBookPreloader.ets` | `6b5496fabe10139a9aba6f6709cc49e3d12f5aed725aa100b154b97d2df85cda` |
| `cases/help-h5-video-preload/golden.json` | `8d5e5ad5b4b5c950d4e6d385ca4f7b76cc0116b9f2da8202ebc7b81d7ec941e8` |
| `cases/help-h5-video-preload/actual.json` | `c8e332f384deb5ff637c39393857579868cdd83d22166974d1d80c49b9be5e10` |
| `cases/help-h5-video-preload/harness/Main.kt` | `12bb16c7886401a2f380956ab95785d940850698793f6a6a34c0f4e3adc0e702` |
| `cases/help-h5-video-preload/src/scenarios.ts` | `9c37d2dbb324aa2a70068f783ef22d9a356d9e3ba2b8bad83444270537fb8ba4` |
| `cases/help-h5-video-preload/src/prepare.mjs` | `ddd043ac7647e545d97fba4673d63f55b58b5824aba025442ec3d79728fd49f2` |
