# help-bubble-directory-transaction（上游 `help/config/BubbleDirectoryTransaction.kt` → 本端 `entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets`）

气泡包安装的「目录事务替换」：先备份旧目录、再换上 staging、提交失败整条回滚。JVM golden 对拍，故障用注入式 FileExchange 逼出来。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`BubbleDirectoryTransaction.kt`，93 行）
- 闭包：`refs/b2/help-bubble-directory-transaction/closure-min`，**2 文件 242 行**（含 `AtomicTextFileStore.kt` 里的 `FileExchange`/`NioFileExchange`），`stubs=0`
- 故障注入：harness 里的 `FailingMovesExchange` 按**第 N 次 move** 失败（与上游单测 `BubbleDirectoryTransactionTest.kt:160` 同构），产品侧由 replay 传入同样的失败序列

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1 items=6` |
| fidelity | `verdict=PASS fidelityPct=100 totalItems=6 sameItems=6 missingScenarios=0` |
| case | `pass=true counts={pass:4,warn:0,fail:0,skip:0}` |

## 覆盖内容（6 场景）

- s1 首次安装：staging 移入 target，`afterInstall` 能看到内容，staging 不再残留
- s2 安装失败且**无**备份：抛出注入错误，staging 被清掉
- s3 安装失败且**有**备份：出错后 backup 还原回 target（内容仍是旧目录）
- s4 提交失败且有备份：新建的 target 移到 `.pkg.failed-<uuid>` 后删除，backup 还原
- s5 提交失败且无备份：直接删掉刚装上的 target
- s6 安装成功且有备份：backup 在成功后删除

## 对拍抓到的问题（已修）

1. 上游 `deleteRecursively()` 的递归删除：首版只 `rmdirSync`，非空目录删不掉 → s2/s4 残留 staging 与 `.failed-*`，对拍立刻红。改为自底向上递归删除后再 `rmdir`。
2. 重放垫片 `statSync` 起初只给 `isFile()`、没给 `isDirectory()`，导致目录分支被异常吞掉——垫片补齐两方法后 s2/s4 一致。

## C 类（平台替身）说明

- `File` → 路径 string；`IOException` → `Error`（消息文本逐字保留：`failed to restore bubble package; backup kept at …` / `failed to remove newly installed bubble package` / `failed to delete …`）。
  可证范围：错误消息与分支触发条件（6 场景覆盖全部 3 条消息）。失效范围：Java 异常类型层次（调用方 `catch (IOException)` 的语义在 ArkTS 无对应）。
- `UUID.randomUUID()` → `util.generateRandomUUID(false)`；失败目录名只作临时占位，不参与断言（golden 里已归一为 `<uuid>` 之外的通配形式——实际断言只看最终目录树）。
- 递归删除 `deleteRecursively` → `listFileSync` 自底向上递归 + `rmdirSync`。可证范围：单层/多层目录（s2/s4）。失效范围：符号链接环、只读文件。

## 重放垫片（只用于 Node 重放，不是产品代码）

`run.mjs` 把两个产品 `.ets` 复制成 `.ts`，只换平台 import（`@kit.CoreFileKit` → `fs-shim.ts`、`@kit.ArkTS` → `ark-util-shim.ts`）与扩展名；
接口 `FileExchange` 只作类型使用，重放副本里去掉其值导入。**只证 ETS 语义等价，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）。

## 证据边界（未覆盖）

- 真实磁盘上的「移动到一半断电」未验证（只验证调用序列与最终目录树）。
- 上游消费方 `BubblePackageManager`（本端未移植）与本文件未接线；接线后需补一次可达性构建。

## 复现

```
node cases/help-bubble-directory-transaction/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-bubble-directory-transaction/closure-min --main refs/b2/help-bubble-directory-transaction/closure-min/Main.kt --out out/case/help-bubble-directory-transaction/golden --json
node cases/_shared/runner.mjs --case help-bubble-directory-transaction --golden > out/case/help-bubble-directory-transaction/actual.json
apk2hap verify-fidelity --golden cases/help-bubble-directory-transaction/golden.json --actual out/case/help-bubble-directory-transaction/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets` | `6e8499420bf100a298120d5fe365096708d39227f1c58fb81fa5aa5819b1828c` |
| `cases/help-bubble-directory-transaction/golden.json` | `180da72e5ceb5c25a91d8a9157497d356d3b8f6cc5f145c5beb0174a21e48f15` |
| `cases/help-bubble-directory-transaction/harness/Main.kt` | `48799e9268dbe9ffe41fa13dd7ec0861633d9099f86b9f9159cfe08a116d9c63` |
