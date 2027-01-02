# help-h2-coroutine（逻辑层 1:1 · help 其它域批 H2：协程三件）

来源：任务卡 #715（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-715-help-h2`。上游路径前缀 `app/src/main/java/io/legado/app/help/`，产品路径前缀 `entry/src/main/ets/help/`。

## 被测面（3 目标文件，另含依赖 ActivelyCancelException）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `coroutine/Coroutine.kt` | 254 | `help/coroutine/Coroutine.ets` | 链式协程 Coroutine<T>：async/create、onStart/onSuccess/onError/onFinally/onCancel、timeout、onErrorReturn、cancel、start、invokeOnCompletion |
| `coroutine/CompositeCoroutine.kt` | 83 | `help/coroutine/CompositeCoroutine.ets` | 组合协程容器：add/addAll/remove（remove 成功 cancel）/delete/clear（逐个 cancel），size/isEmpty |
| `coroutine/CoroutineContainer.kt` | 15 | `help/coroutine/CoroutineContainer.ets` | 容器接口：add/addAll/remove/delete/clear |
| `coroutine/ActivelyCancelException.kt` | 12 | `help/coroutine/ActivelyCancelException.ets`（H1 已落） | 主动取消异常（fillInStackTrace 清栈） |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 4 个上游 pin 文件（Coroutine / CompositeCoroutine / CoroutineContainer / ActivelyCancelException），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；14 场景 / 20 项 |
| golden sha256 | `22b84b63383812e9fb689e58f8bb3864beceec0a49ad506d802518080816db62` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（20/20 项、14/14 场景）、`missingScenarios=0`、`totalItems=20` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 4 条（Coroutine / ActivelyCancelException / CompositeCoroutine / CoroutineContainer） |

## 场景表（14 场景 / 20 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_success_chain | 2 | start → body → success:42 → finally；active=false/completed=true/cancelled=false |
| s2_error_chain | 2 | body 抛错 → error:boom → finally；completed=true/cancelled=false/active=false |
| s3_error_return_value | 1 | onErrorReturn(7) 走 success:7 并吞掉 error |
| s4_error_return_null | 1 | onErrorReturn(null) 不消费，error:boom 照常 |
| s5_timeout_hit | 2 | 虚拟时钟 500 > 300 → error:Timed out waiting for 300 ms → finally；kind=cancelled |
| s6_timeout_ok | 1 | 200 <= 1000 → success:5 → finally |
| s7_semaphore_serial | 1 | Semaphore(1)：a 全程先于 b（a.in,a.out,a.done,b.in,b.done） |
| s8_parent_cancel | 2 | 父 Job cancel：before body|queued=1；trace=body,finally,cancel；cause=cancelled；cancelled=true/completed=true |
| s9_actively_cancel | 1 | 主动取消：trace=body,finally,cancel；cause=actively |
| s10_lazy_start | 3 | LAZY 前 active:true/completed:false/cancelled:false/queued:0；start 后 queued:1；trace=body,success:9 |
| s11_cancel_before_start | 1 | 未启动取消：只跑 cancel，不跑 body/finally |
| s12_callback_context | 1 | 回调带上下文（IO）仍走 success:3,finally；链式返回同一实例 |
| s13_composite_add_remove | 1 | add 判重、size、remove 触发 cancel（aCancelled=true/aCompleted=true）、重复 remove=false |
| s14_composite_addall_clear | 1 | addAll 中途失败保留已加项；clear 后 each cancel、isEmpty=true、size=0 |

## 平台替身与证据边界（平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H2 四档登记」）

- `Coroutine.ets`：kotlinx.coroutines 的 Job / 调度器 / Semaphore / withTimeout / withContext → 自带确定性任务队列 `CoroutineRuntime` + Promise 挂起（默认自动驱动；测试用 `setCoroutineManualMode(true)` + `drainCoroutineTasks`）；`Coroutine.async` → `Coroutine.create`（ArkTS 保留修饰符）；`onXxx(context, block)` → `(block, context?)`；`onErrorReturn` 重载合一为 `onErrorReturn(value)`。**可证范围**：上述 14 场景；**失效范围**：真实多线程调度、真实墙钟超时（仅 `advanceTimeBy` 虚拟时钟触发）、已发出 Promise 不能真正中止、ATOMIC/UNDISPATCHED 与 DEFAULT 同路径。
- `ActivelyCancelException`：基类 `CancellationException` → `Error`（H1 已登记）；本文件新增 `CancellationException` / `TimeoutCancellationException` 承载 kotlinx 类型。
- `CompositeCoroutine` / `CoroutineContainer`：`Coroutine<*>` → `Coroutine<Object>`；三构造器合一；HashSet → 数组；synchronized 去锁。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 4 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（kotlinx.coroutines 确定性替身 / sync.Semaphore / printOnDebug）。**golden 基于 stub，不等于真实 kotlinx-coroutines 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（只改 import 后缀），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

3/3 目标文件全部转写，无未转文件；依赖 `ActivelyCancelException` 沿用 H1 产品文件（本 case 把它列入产品钉）。

## 复现

```bash
node cases/help-h2-coroutine/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h2-coroutine/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h2-coroutine/golden.json --actual out/case/help-h2-coroutine/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/coroutine/Coroutine.ets` | `20946574d2f3a53420876d7734d309ca4ddcba17eef26cdd2734ebdf9bd7a55a` |
| `entry/src/main/ets/help/coroutine/ActivelyCancelException.ets` | `d828ef3ad36a26fbdf79a79e1a7bbe292c9f940776b227fe1bd1505304b48324` |
| `entry/src/main/ets/help/coroutine/CompositeCoroutine.ets` | `5442616cb7fe43f9f21f00a5cfa0ffbf0a1bf79ddc6a20b2dc035a76a1b8f169` |
| `entry/src/main/ets/help/coroutine/CoroutineContainer.ets` | `630bb9b06fa50be6e1405f63cd82017dcaa08dc70f93cba0a173586c27ecf110` |
| `cases/help-h2-coroutine/golden.json` | `22b84b63383812e9fb689e58f8bb3864beceec0a49ad506d802518080816db62` |
| `cases/help-h2-coroutine/actual.json` | `946e85eba1318973752e4e00e94e4bb5c1df2dffa855cc19a2d1a01fc255f6c4` |
| `cases/help-h2-coroutine/harness/Main.kt` | `ec45e585ff041f846520de5d0a1c062b6362e1e79df8c630f6dac25aeb52c2fe` |
| `cases/help-h2-coroutine/src/scenarios.ts` | `2a331c94be3e3446ccb6df1119024382cc14a7f2feb1b45d80cfe89fb8a33bbf` |
| `cases/help-h2-coroutine/src/prepare.mjs` | `cd18299e470f8757d33b270c234aefa28e46c159e2690f09dc56649e05d1f71c` |
