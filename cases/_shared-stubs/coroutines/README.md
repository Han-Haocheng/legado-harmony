# shared stub: coroutines（kotlinx.coroutines 最小语义）

> 证据边界：**确定性单线程 + 虚拟时钟**的语义替身，不是 kotlinx-coroutines 的移植。
> 它保证「同一调用序列 → 同一执行序与时间」，用于 golden 对拍；**不**提供真实并发、抢占与线程池。
> 自测：`cases/_shared-stubs/selftest/Main.kt`（10 场景，stable golden）。

## 文件与支持矩阵

| 文件 | 提供 | 语义 |
|---|---|---|
| `Scheduler.kt` | `VirtualScheduler`（就绪队列 + 定时器 + `drain()`/`now`/`steps`）、`Dispatchers.IO/Default/Main/Unconfined`（可观测 `dispatches`）、`withContext`（`PASSTHROUGH`/`SWITCH` 两档）、`launch`/`async`、`Job`/`Deferred`/`await`/`join`/`cancel`、`delay`（虚拟时钟）、`runBlockingStub` | 只有 `drain()` 推进；取消是**注入式**（在 `delay` 恢复点生效，不打断执行中的代码）；`runBlockingStub` 在队列空而协程未完成时**抛错** |
| `Sync.kt` | `kotlinx.coroutines.sync.Mutex`、`withLock` | 单线程互斥，等待者 FIFO，`unlock` 直接移交队首。`withLock` 是 **`suspend inline`**（与上游签名一致；非 inline 时调用块内的挂起点过不了 kotlinc，见 `docs/known-deviations.md`「共享桩缺陷」） |
| `Flow.kt` | `Flow`/`FlowCollector`、`StateFlow`/`MutableStateFlow`/`update`、`map`/`filter`/`first`/`toList`、`flow { }` 冷流构建器 | 见下方「sequence / flow builder 语义受限」 |

### sequence / flow builder 语义受限（硬约束）

`flow { }` 与 `sequence { }` 在本替身里**只保证「collect 时顺序执行 block」**，其余一律不支持：

- 无背压/缓冲/`conflate`，`emit` 不会挂起等待下游；
- 无 `flowOn`/`buffer`/`channelFlow`/`transformWhile` 等算子，只有一个 `emit`；
- 无 collector 取消传播（`cancel` 只影响 `delay` 恢复点）；
- `StateFlow` 是**当前值快照**：`collect` 立即发一个值，不做去重/重放/失效通知。

**适用**：切片只做 `flow { emit(...) }` 的顺序发射、且 golden 只观测发射序列与取值。
**不适用**：依赖并发、取消传播、背压或热流订阅的切片——这类要用真实运行时或另建强替身。

## 已知缺口（相对真实 kotlinx）

| 缺口 | 影响 |
|---|---|
| 无 `Semaphore`/`Channel`/`SupervisorJob`/`CoroutineExceptionHandler` | 用到这些的切片需要新增替身 |
| `withContext` 的 `SWITCH` 档仍是单线程排队，不模拟线程切换成本 | 不能证明线程安全，只证明调度顺序 |
| `Job.cancel` 不打断执行中代码 | 协作式取消路径（`ensureActive`）无法验证 |
| 无 `async` 的 `start`/`CoroutineStart` 语义 | LAZY/UNDISPATCHED 只做声明 |

## 引用方式（--manual-extractions）

按**文件**引用，禁止 `--src cases/_shared-stubs`（会被并行代理的半成品打断）：

```json
{ "version": 1, "boundarySymbols": ["kotlinx.coroutines", "kotlinx.coroutines.flow", "kotlinx.coroutines.sync"],
  "stubs": [
    { "symbol": "kotlinx.coroutines", "path": "stubs/kotlinx_coroutines.kt", "stub": "../../../_shared-stubs/coroutines/Scheduler.kt" },
    { "symbol": "kotlinx.coroutines.sync", "path": "stubs/kotlinx_coroutines_sync.kt", "stub": "../../../_shared-stubs/coroutines/Sync.kt" },
    { "symbol": "kotlinx.coroutines.flow", "path": "stubs/kotlinx_coroutines_flow.kt", "stub": "../../../_shared-stubs/coroutines/Flow.kt" }
  ] }
```

`stub` 路径相对 `manual-extractions.json` 所在目录解析；`path` 必须落在 `--src` 内且不与闭包重名。
