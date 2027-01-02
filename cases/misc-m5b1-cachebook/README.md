# misc-m5b1-cachebook —— 其余逻辑根批 M-5b-1：B 档 2 件（CacheBook 协调器 + CacheBookService）

来源：任务卡 #757（#750 按裁决 M-5b 切分为 M-5b-1 / M-5b-2 的前半）；上游 pin
`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；产品分支 `feat/issue-757-misc-m5b1`，
基线 `origin/main @ 6abd241`（2027-01-02）。上游源码前缀 `app/src/main/java/io/legado/app/`，
产品落点前缀 `entry/src/main/ets/`。

## 被测面（2 上游文件 / 1,491 行）

| # | 上游文件 | 行 | 档 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|---|
| 1 | `model/CacheBook.kt` | 855 | B | `model/CacheBook.ets`（1,459 行：协调器 taskMap/explicitFifo/stateStore、调度循环、暂停/恢复/remove/close/shutdown、flows 投影、兼容读面） | s04–s09（协调器/exit）与全部场景的协调器段 |
| 2 | `service/CacheBookService.kt` | 636 | B | `service/CacheBookService.ets`（853 行：Intent 重建、准入队列与 generation、flush/admit/drain、下载循环、通知/诊断） | s01–s03、s10–s12 |

合计 **12 场景 / 389 项**：

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_service_intent_rebuild` | 44 | onCreate 前台通知快照；无 bookUrl → stopSelf、返回 3；Indices（set 去重排序）/Range/缺省 0..0/end<start 拒绝/空 indices 回落 Range；source 枚举解析（Batch/ReadPreload/未知→Manual）；显式 FIFO 顺序、cacheBookMap、summary、pending、state；推进 1000ms 后 8 章下载与 通知/stopSelf |
| `s02_service_stop_remove_actions` | 26 | stop 动作返回 2 + stopSelf；remove 动作移除 model（model.stop + stopSelf + removeRequestId 完成）；缺书 remove；`removeAwait` 命中 true / 缺书 false（Intent removeRequestId 递增） |
| `s03_service_pause_resume_continue` | 27 | pause（flush 全部入选 model → pauseAll → force 通知）、resume（resumeFromService + ensureDownloadJob + 通知）、二次 pause、continueDownload（解全局暂停 + 调度的下载顺序）与冻结旗标 |
| `s04_cachebook_start_requests` | 6 | startRequest 的 isLocal 短路/无效选择（end<start、空 Indices）/Single 展开；start(book, range) 与 startIndices；startRequests 的 getCacheableBooks 本地过滤、非法请求过滤、空结果短路；Intent extras 形状 |
| `s05_flows_pending_summary` | 30 | addPendingAdmissions 计数合并（Range 3 + Single 1）、removePendingAdmissionRequest / removePendingAdmission / 空操作；getOrCreate 同 bookUrl 复用与 map；markBookFailed/errorIndices；diagnostics；totalCount/completedCount/isRun/hasQueued/hasPaused/isGloballyPaused；pauseBook/resumeBook（重复 resume=false）；removeChapter/pauseChapter/resumeChapter |
| `s06_coordinator_fifo_parallel` | 66 | 显式 FIFO 队首独占（A 20 章按 threadCount=8 每轮 emit 8 → 8 → 4）、非显式书 C 每轮 1 次并行、总完成 26、状态/计数/summary 与 map 顺序 |
| `s07_coordinator_wait_and_working_state` | 11 | waitingRetry 触发 delay(800) 的保留等待行（advanced 100ms 仍 active → 800ms 后退出）；setWorkingState(false)/(true)；setLoading 书被调度一次 download 后 loading 清零退出 |
| `s08_pause_resume_fifo_reposition` | 56 | pauseBook/resumeBook 的 hasActiveExplicitDownloadBesides → moveToTail/moveToHead（order[0..3]）；pauseChapter/resumeChapter 与 kickContinueDownload（continueDownload Intent）；pauseAllFromService/resumeFromService/clearGlobalPauseFromService；pause()/resume() 的 service-less 回退分支 |
| `s09_remove_and_shutdown` | 31 | removeChapter；markBookFailed 后 state；model.download 之后 completedCount/totalCount/summary；removeBookFromService（model.stop + fifo/pending/state 清理）；removeModelFromService 幂等；shutdownPreservingPaused 保留 paused 书；close(false)/close(true) 的完成计数与失败态清理；`afterClose` 尺寸/文案 |
| `s10_notification_diagnostics` | 18 | 1s ticker 的 5×notify + 2×诊断日志节流（5s 间隔）：诊断日志文案（activeBooks/admittingBooks/pendingBooks/waitingChapters/runningChapters/chapterTasks/loadingBooks/retryingBooks/configuredThreads，heap 段归一为 `<runtime>`）、通知 content/progress（total=13, progress=1） |
| `s11_model_admission_loading_paths` | 36 | chapterCount==0 → setLoading → tocUrl 空：详情失败（AppLog 文案 + markBookAdmissionFailed + model.stop + 失败 state）；详情成功+目录失败（totalChapterNum 归零 + db.book.update + AppLog + 失败 state）；chapterCount>0 路径（addRequest + 显式 FIFO + 下载 + summary）；Batch 请求进 FIFO |
| `s12_admission_generation_flush` | 38 | 双请求 submit 后立即 pause：flushPendingAdmissionsIntoModels 代际 +1、缓冲清空、getOrCreate+addRequest（顺序 A、B）、pauseAll、force 通知、通知进度；0-delay 准入任务看到空缓冲后 finishAdmissionJob/ensureDownloadJob/stopSelf；resume 后 5 章下载；remove 抢占未落地的准入（cancelAdmission 代际 + waitAdmissionIdle 释放） |

## 期望数字（2027-01-02 本分支实测）

- `gen-golden`：exit 0、`runs=2`、`stable=true`，golden sha256 `5926dee55e9587e6c9d3e5c991aee35bd24fc37508bb06db2f1df0ea9887a757`（389 项 / 12 场景）。
- `verify-fidelity`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=389/totalItems=389`、`sameScenarios=12/12`。
- `apk2hap case --case cases/misc-m5b1-cachebook --refs .tmp-work/refs --json`：prepare / replay / fidelity 三 stage PASS、fail 0 / skip 0。

## 同 PR 收口与复用核对（§5.1）

- 替换即删除：旧 `model/CacheBook.ets`（397 行波 3 薄适配：私有 `runQueue/runBook/nextAdmissible/chapterOf` 简化下载循环 + `CacheBookState/CacheQueueEntry` 读面 + `install/WebBookContentPort/MaintenanceSavePort/sourceDaoGetter/chapterDaoGetter` 装配面）被同 PR 的 canonical 1:1 实现替换；旧简化循环删除，改由 canonical `CacheBook` + `CacheBookModel` 承担。
- 旧静态面的显式替代（均登记在 `docs/known-deviations.md`「其余逻辑根批 M-5b-1 四档登记」）：
  - `install(contentPort, savePort)` + `sourceDaoGetter/chapterDaoGetter` → `CacheBook.install(bookDaoGetter, bookSourceDaoGetter, bookChapterDaoGetter, settingsGatewayGetter, serviceContextGetter)`（`di/AppModule.ets` :161 与 :740-744 两处装配行；卡 A（#773）已接平台宿主（serviceContextGetter 走 AppModule 宿主 getter，宿主文件 service/cachebook/CacheBookServicePlatform.ets））。
  - `WebBookContentPort` / `MaintenanceSavePort` → canonical 侧不再使用（CacheBookModel 经 `CacheBookModel.install` 的 repositoryFactory/platform 端口 + `CacheBookServiceHost/CacheBookServiceDataPort`；AppModule 旧两行已删）。
  - 既有调用点的读面保留为 canonical 状态投影：`CacheBookState` + `getState(bookUrl)`、`getPendingAdmission()`、`isDownloadRunning()`、`startAll(entries)`、`onCacheSuccess/onQueueChanged/onStateChange` 兼容回调（仅投影，不含第二套执行逻辑）。
- 复用：`model/cache/CacheDownloadModels`（ChapterSelection/CacheDownloadRequest/CacheDownloadSource）、`CacheDownloadStateStore`、`ExplicitCacheBookFifo`、`CacheDownloadAdmissionQueue`、`model/CacheBookModel.ets`（`downloadNext/isPausedChapter/...`）、`constant/IntentAction`、`constant/NotificationId`、`constant/AppConst`、`utils/AppLog`、`help/book/BookExtensions#isLocal`；不另写第二份。
- `node scripts/find-reuse.mjs` 核对后 `docs/facts/reuse-index.json` 登记 2 族：`cacheBook`（canonical=model/CacheBook.ets#CacheBook）、`cacheBookService`（canonical=service/CacheBookService.ets#CacheBookService）。
- 未碰：`bridge/**`（bridge 的 `CacheBook.remove(bookUrl)` 签名保留）、`flutter_module/**`、`.github/**`、押题/别域 case。

## 四档登记（平台替身，完整表见 `docs/known-deviations.md`「其余逻辑根批 M-5b-1 四档登记」）

| 文件 | 替身 | 可证范围（golden） | 失效范围（未证/不承诺） |
|---|---|---|---|
| `model/CacheBook.ets` | 上游 `object CacheBook` → 静态类；Koin/appDb/Context → `install(...)` getter 闭包；`Mutex/CompletableDeferred/withTimeout` → CacheBookMutex/CacheBookDeferred/Promise.race；`flow+onEachParallel(concurrency)` → `runProcessFlow`（inflight 队列上限 + emit 顺序）；`StateFlow/SharedFlow` → 当前值 + subscribe 回调；`Pair<String,Set<Int>>` → `CacheBookBookIndicesState`；`ConcurrentHashMap` 侧 LinkedHashMap 对齐 Map 插入序（见 manual-extractions replacements） | s01–s09、s11–s12 的协调器段：Intent/FIFO/调度/暂停恢复/remove/close/shutdown/summary/diagnostics/stateStore 投影 | 真实多线程并发（inflight 队列代替 Executor 并发度）；协程取消（currentCoroutineContext().isActive 未模拟）；StateFlow 后台 collector 挂起/背压；`removeAwait` 的 30s 超时（只证成功路径，未入 golden）；SharedFlow 订阅者先于 emit 的时序 |
| `service/CacheBookService.ets` | Android Service/NotificationCompat/PendingIntent/notificationManager/appCtx/Runtime → `CacheBookServiceHost` + `CacheBookServiceContext`；`execute(...).onFinally {}` → `setTimeout(0)` 起跑 + then 收尾；`lifecycleScope.launch`/`serviceCommandScope.launch` → async 函数 + active 标志；`CompletableDeferred<Unit>` idle 等待者 → resolve 回调表；`appDb` 章节/Book.update → `CacheBookServiceDataPort`；R.string/drawable → 资源名（string.json 英文值校验）；ExecutorCoroutineDispatcher → CacheBookExecutorDispatcher 标记对象 | s01–s03、s10–s12：Intent 重建、准入 generation/flush、下载循环 drain、通知/诊断、stop/remove/pause/resume/continue、异常文案 | 真实线程池与并发调度；协程取消/超时语义；真实通知栏/前台服务/长时任务/唤醒锁；资源本地化（只验产品 base 英文串）；诊断日志 heap 段（运行时内存读数归一为 `<runtime>`）；卡 A（#773）已接平台宿主 `service/cachebook/CacheBookServicePlatform.ets`（AppModule 构造，EntryAbility/pages 动作回链）；下载未恢复（CacheBookModel.install 仍无调用点，首次下载在 CacheBookModel.createRepository 抛错） |

## 证据边界

- golden 由 pin `2e2c63c3` 的 2 个目标 `.kt` + 6 个纯 Kotlin 依赖**真身**经 kotlinc 编译执行产出（`gen-golden` 两次 stdout 逐字节一致：`stable=true`、`runs=2`）；边界 stub 只在 `manual-extractions.json` + `cases/misc-m5b1-cachebook/stubs/`（26 文件：android.content/app、androidx.core/ lifecycle、splitties、org.koin、kotlinx.coroutines+flow+sync、io.legado.app 下 R·BaseService·AppConst·AppLog·LogUtils·IntentExtensions·MainActivity·Book/BookChapter/BookSource·BookExtensions·appDb·DownloadCacheSettingsGateway·CacheBookModel·WebBook、utils.FlowExt + probe.Probe）。
- 虚拟时钟：Kotlin 侧 `System.currentTimeMillis()` 经 manual-extractions replacements 换成 `TestScheduler.currentTime()`（固定起点 1767225600000，`reset` 时 `now=max(now,BASE)+1000`，delay 以虚拟时间排队，2 次连续执行稳定）；TS 重放侧在 scenarios.ts 里覆写 `Date.now/setTimeout/clearTimeout` 同约定。**忙等补偿**：连续 64 次读时间且无定时器推进 → 时钟 +100ms（把上游 `runDownloadLoop` 在真实时间里 ≤100ms 的忙等变成可终止的确定性步进；两侧同一约定）。
- 并发集合替身：`ConcurrentHashMap→LinkedHashMap`、`hashMapOf/hashSetOf→linkedMapOf/linkedSetOf`（单线程事件循环下 ArkTS Map/Set 插入序），经 manual-extractions replacements 机械替换并逐处 count 断言；golden 的 map 迭代顺序因此与产品一致。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`）：prepare 只改相对 import 后缀、纯值 enum 展开、边界 import 映射到 `__stubs/*`（`replay-stubs/` 8 个同形替身：probe/entities/app_log/book_extensions/web_book/cache_book_model/host/__ua_name + 生成的 `__strings`）；被测 2 个目标文件与 `CacheDownloadModels/StateStore/ExplicitCacheBookFifo/AdmissionQueue`、`IntentAction`、`NotificationId`、`AppConst` 均为真身；`CacheBookModel`、Book/BookChapter/BookSource、WebBook、Logger、BookExtensions#isLocal 为边界 stub。**证明的是本矩阵逐项同值，不是 ArkTS 运行时等价，也不是 Android 运行时等价。**
- 转写面（重要）：2/2 目标文件全部落盘同名 `.ets`（无未转目标文件）。平台边界新增（同文件导出）：`CacheBookServiceIntent/CacheBookServiceContext/CacheBookServiceHost/CacheBookNotificationBuilder/CacheBookNotificationSpec/CacheBookPendingIntent/CacheBookRuntimeMemory/CacheBookServiceDataPort/CacheBookExecutorDispatcher`（CacheBookService.ets）、`CacheBookMutex/CacheBookDeferred/CacheBookDiagnostics/CacheBookBookIndicesState/CacheBookState/CacheQueueEntry/CacheBookModelHostImpl`（CacheBook.ets）。
- 未入 golden 的面：`removeAwait` 的 30s 超时与 `TimeoutCancellationException`；协程取消（remove/stop/pause 与进行中准入的并发抢占仅覆盖 generation 代际语义）；`CacheBookModel` 真实章节任务并发/重试退避/图片缓存（自身由 cases/model-remote-m5 覆盖）；真实通知/前台服务（宿主已接，见 cases/cachebook-host-wire 与 docs/known-deviations.md「CacheBookService 平台宿主接线四档登记」；下载未恢复）。

## 受影响既有 case（同 PR 刷新并复跑）

- `cases/backup-restore-repository/prepare.mjs` 与 `cases/readaloud-wave1/prepare.mjs` 各钉 `entry/src/main/ets/di/AppModule.ets`（本 PR 改了该文件 :161 与 :740-744 装配行）→ 同步刷新 AppModule 钉为 `852147d93bbcb45809e448f1fabbcb4bd251f30fad5cdddeef4211403b7ca711` 并复跑两 case 的 prepare/replay/fidelity PASS。
- `model/CacheBook.ets` 旧文件另被 `cases/model-remote-m5` 的 README 记为「待协调器接线卡收口」（非产品钉）；`cache-download-*` 等 case 未钉 CacheBook.ets（`check-case-pin-drift --changed` 结论见 PR 正文）。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m5b1-cachebook --refs .tmp-work/refs --json --timeout 180000
node scripts/gate-harmony-slice.mjs --case misc-m5b1-cachebook --no-cache --json

# 单步（在仓根执行）
node cases/misc-m5b1-cachebook/src/prepare.mjs
node --experimental-strip-types cases/misc-m5b1-cachebook/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m5b1-cachebook/golden.json --actual out/case/misc-m5b1-cachebook/actual.json --json

# golden 重生成（需上游工作副本 /mnt/d/Project/legado-with-MD3 且 pin 可读）
node cases/misc-m5b1-cachebook/src/prepare.mjs --closure-only
apk2hap gen-golden --lang jvm --src refs/misc-m5b1-cachebook/closure --main refs/misc-m5b1-cachebook/closure/Main.kt --manual-extractions cases/misc-m5b1-cachebook/manual-extractions.json --out out/case/misc-m5b1-cachebook/gen-golden --json
```
