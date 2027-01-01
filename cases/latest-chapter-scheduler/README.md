# latest-chapter-scheduler —— model 批 M-4：最新章节任务调度器（1 文件）

来源：任务卡 #651（承接 #632 侦察 §2.6 / §4 M-4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。
本 case 接续既有同名切片（原 10 场景 / 17 项）：就地改为「pin 真身 golden + 产品 .ets 重放」，不另立第二份；
旧 `src/store.ts`、`src/replay.ts`、`src/store-only/store.ts` 与根 `prepare.mjs` 已删除。

## 证据边界

- golden 由 pin commit 的 `model/LatestChapterTaskScheduler.kt`(126 行) 真身编译执行产出；唯一边界替身是
  `kotlinx.coroutines`（同步协程替身，`manual-extractions.json` 内联 227 行，闭包目录保持干净）。
- 重放驱动产品 `LatestChapterTaskScheduler.ets`（复制为 `.ts`），协程挂起/恢复由重放侧 generator 驱动的
  `CoroutineRuntime` 承担；证明的是与本案替身语义下的调度表逐项一致，**不是**真实 `Dispatchers.IO` 并发下的行为证明。
- `synchronized(lock)` 在 ArkTS 单线程模型下省略；`TaskJob.cancel` 的扩展口径「异常完成也算 cancelled」按旧案替身口径保留。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `model/LatestChapterTaskScheduler.kt`（126 行，单文件） |
| 闭包 | `minimal`：1 文件，从 pin commit 的 git blob 就位到 `${refs}/latest-chapter-scheduler/closure` |
| 边界 stub | 1 个：`kotlinx.coroutines` 同步替身（`manual-extractions.json` 内联；`stubs/` 为文档镜像） |
| 场景 | **10 个场景 / 17 项** |
| 转写产物 | `entry/src/main/ets/model/LatestChapterTaskScheduler.ets`(301 行) |
| 期望数字 | fidelity **100%（17/17 项、10/10 场景）**；case 三 stage PASS |

## 上游 → 产品对照（1 文件 / 126 行）

| 上游声明 | 产品落点 | 形态映射 |
|---|---|---|
| `CancellationException`（kotlinx） | `CancellationException`（同文件导出） | 继承 `Error`，`name='CancellationException'` |
| `CompletableDeferred<Unit>` / `Job` / `CoroutineRuntime` | `TaskDeferred` / `TaskJob` / `CoroutineRuntime<B>` | 状态位 + `complete` / `cancel` / `settledError`；任务由注入 runtime 启动/取消 |
| `scope.launch(context, LAZY) { try/catch/finally }` | `LaunchCompletion` 四回调（成功/取消/失败/结束）+ `SchedulerCompletion` | 顺序由 runtime 保证；调度表本体 `submit` / `cancel` / `cancelIf` / `stateOf` 逐行对齐 |
| `synchronized(lock)` | 省略 | 单线程顺序模型；并发交错未证 |
| `Entry` / `Running` / `Request` / `TaskState` | 同名类（Entry/Running/Request 私有，TaskState 导出） | `TaskState(running=false, pending=false)` 默认值对齐 |

## 场景表（10 场景 / 17 项）

| 场景 | 项 | 断言的行为 |
|---|---|---|
| `s1_sync_complete` | 1 | 提交后同步完成：条目清理、completed=true |
| `s2_running_suspended` | 2 | 挂起后 running=true；gate 完成后回落 |
| `s3_pending_replace` | 2 | 运行中再提交→pending；重复提交替换并把旧 deferred 标 cancelled；gate 后自动接续 |
| `s4_cancel_key` | 3 | `cancel(key)` 先摘条目再取消 pending/running；缺失 key 与重复 cancel 幂等 |
| `s5_cancelif` | 2 | `cancelIf` 只取消命中 key，其余继续 |
| `s6_error_sync` | 1 | 同步异常 → completeExceptionally + onError，条目清理 |
| `s7_error_pending` | 1 | pending 提升后异常再次触发 onError |
| `s8_success_no_error` | 1 | 成功路径不触发 onError |
| `s9_reentrant` | 1 | block 内重入 submit，内层任务独立完成 |
| `s10_cancelall` | 3 | cancelAll 清空 key；gate 完成不再恢复 |

## 复现

```bash
apk2hap case --case cases/latest-chapter-scheduler --refs .tmp-work/refs --json
node cases/latest-chapter-scheduler/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/latest-chapter-scheduler/closure --main .tmp-work/refs/latest-chapter-scheduler/closure/Main.kt --manual-extractions cases/latest-chapter-scheduler/manual-extractions.json --out out/case/latest-chapter-scheduler/golden --json
node --experimental-strip-types cases/latest-chapter-scheduler/src/scenarios.ts
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `09ae4de918cac1e22ab7bc6308c5ef68fdce6cbb3d8938543a33036cd171273f` |
| `harness/Main.kt` | `49e62627633f52dc412a43eaaeca2703f7dd75951a30daa6dc2f612dc78f5866` |
| `manual-extractions.json` | `7b56521e382b7b20375a9639ba557f9fafdfbf79181c1708d8a293f65fe8202e` |
| `src/prepare.mjs` | `1228ff52469bf3ec6aab15bc5f760d2abe4d221a13a7457d23953be9aceb276a` |
| `src/scenarios.ts` | `2f66ead4c68754eeb000ecc4710df9e9034702cd4c8158f23d857087228fc4b4` |
| `case.json` | `496f24e306842647cff7b61b2e08c79b5e0ba7ae11339a057a4b1c4587c17060` |
| 产品 `LatestChapterTaskScheduler.ets` | `d12fe326cb68655b17a26544566244d71102d614907eadea38a3f2e800d59549` |

## 未验证风险

1. 并发语义未验证：真实 `Dispatchers.IO` 下 submit/cancel/onTaskFinished 交错与锁竞争未覆盖。
2. 产品 runtime 端口（`CoroutineRuntime`）尚无产品实现（`help/coroutine` 未移植）；模型目前无产品调用方。
3. `TaskDeferred` 未实现 `await()` 挂起等待面；调度器只用到状态位与取消/完成。
4. 产品树无 import 接线，可达性由 Lead 全量构建复核。
