# help-h2-ratelimit（逻辑层 1:1 · help 其它域批 H2：ConcurrentRateLimiter）

来源：任务卡 #715（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-715-help-h2`。上游路径前缀 `app/src/main/java/io/legado/app/help/`，产品路径前缀 `entry/src/main/ets/help/`。

## 被测面（1 目标文件 + 2 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `ConcurrentRateLimiter.kt` | 140 | `help/ConcurrentRateLimiter.ets` | 并发率解析更新（`updateConcurrentRate`：次数/间隔、单值 1/N、非法保留旧记录）与访问判定（`fetchStart/getConcurrentRecord/getConcurrentRecordBlocking/withLimit/withLimitBlocking`） |
| `exception/ConcurrentException.kt` | 8 | `exception/ConcurrentException.ets`（#727 落点；`help/ConcurrentRateLimiter.ets` 改引） | `waitTime` + 无栈异常（继承 `exception/NoStackTraceException.ets`） |
| `model/analyzeRule/AnalyzeUrl.ConcurrentRecord` | 内嵌 | `help/ConcurrentRateLimiter.ets` 内承载 | 四字段 data class：time/accessLimit/interval/frequency；待 AnalyzeUrl 落点后改引 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 3 个上游 pin 文件（ConcurrentRateLimiter + ConcurrentException + NoStackTraceException），0 个 stub 在闭包内 |
| golden | 复制自 `cases/concurrent-rate-limiter/golden.json`（上游 pin 同源：13 场景 / 13 项） |
| golden sha256 | `9484af26079fb65ae8ebf4f7e0f2a31502d4f67a40285af84e73792b0d7be8a7` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（13/13 项、13/13 场景）、`missingScenarios=0`、`totalItems=13` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 3 条（ConcurrentRateLimiter.ets + exception/ConcurrentException.ets + exception/NoStackTraceException.ets） |

## 场景表（13 场景 / 13 项）

| 场景 | 断言 |
|---|---|
| s1_parse_slash | `3/5000` → accessLimit=3/interval=5000/freq=0 |
| s2_parse_single | `2500` → 1/2500/freq=0 |
| s3_parse_invalid_absent | `0/5`、`5/0`、`abc`、`7/`、`/8` 均不建记录（0/5） |
| s4_invalid_keeps | 非法值保留既有 a 记录且 time 不变 |
| s5_first_fetch | 首次访问新建记录 frequency=1 |
| s6_fetch_within_limit | 限额内 frequency 自增且返回同一对象 |
| s7_exceed_delays | 超限抛 ConcurrentException 并按 waitTime 挂起（VirtualDelay 可观测） |
| s8_reset_after_interval | 间隔过后重置 time、frequency=1 |
| s9_rate_disabled | null / 空串 / `0` / source=null → null |
| s10_fetch_fallback | fetch 内解析失败回退默认值（1/0 与 1/0） |
| s11_update_preserves | 更新限速保留 time 与 frequency |
| s12_with_limit | withLimitBlocking 与 withLimit 双入口返回块值 |
| s13_shared_map | companion map 跨实例共享计数 |

## 平台替身与证据边界（平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H2 四档登记」）

- `kotlinx.coroutines.delay` → 可注入 `delayImpl`（默认 setTimeout；测试 `setDelayImpl` 注入 VirtualDelay）；`Thread.sleep` → `sleepBlocking` 忙等；`ConcurrentHashMap` → Map；`synchronized(record)` 去锁；`System.currentTimeMillis` → `Date.now`。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 3 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（BaseSource / AnalyzeUrl.ConcurrentRecord / kotlinx.coroutines.delay）。**golden 基于 stub，不等于真实协程调度/Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（BaseSource 为同形边界替身；Models 替身已删，ConcurrentException / NoStackTraceException 走产品真身，2027-01-02 #727 收口），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件；ConcurrentRecord 仍先在本文件内承载并导出（待 AnalyzeUrl 落点）；ConcurrentException 已由 `exception/ConcurrentException.ets` 单源承载，本文件改引（#727 收口，`cases/concurrent-rate-limiter` 的独立 TS 参考实现不受影响）。

## 复现

```bash
node cases/help-h2-ratelimit/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h2-ratelimit/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h2-ratelimit/golden.json --actual out/case/help-h2-ratelimit/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/ConcurrentRateLimiter.ets` | `afe45d6289bf3349de7bcc571f9c34f5a3b6f6a515cee7ba1085f4e03e1ba9f3` |
| `cases/help-h2-ratelimit/golden.json` | `9484af26079fb65ae8ebf4f7e0f2a31502d4f67a40285af84e73792b0d7be8a7` |
| `cases/help-h2-ratelimit/actual.json` | `a03604d017de84b98e3bc3f435d395e265eda0da99b3627815c9a372814ccbac` |
| `cases/help-h2-ratelimit/harness/Main.kt` | `f368a7ac50702023e5b015ea9c15f6248775ec18d252a6e963f75dece5eebfb8` |
| `cases/help-h2-ratelimit/src/scenarios.ts` | `7ffbf6cf6da21c5046cbdecb153f897140dd092bedb75abf0fcecd709d0e4dc1` |
| `cases/help-h2-ratelimit/src/prepare.mjs` | `f6347aafcf32859478520e0a3101fe9c6beeb4e44f412cebe6c19f050d8605e1` |
