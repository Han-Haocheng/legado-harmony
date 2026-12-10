# help-atomic-text-file-store（上游 `help/config/AtomicTextFileStore.kt` → 本端 `entry/src/main/ets/help/config/AtomicTextFileStore.ets`）

配置类文本文件的「写入—校验—原子替换—失败恢复」store，JVM golden 对拍。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`app/src/main/java/io/legado/app/help/config/AtomicTextFileStore.kt`，150 行）
- 同文件内一并定义：`FileExchange`、`NioFileExchange`、`AtomicFileRestoreException`（本端同样放在同一个 `.ets` 里）
- 闭包：`refs/b2/help-atomic-text-file-store/closure-min`，1 文件 150 行，`stubs=0`；
  `unresolved=7` 全部是 JDK 的 `java.io.*` / `java.nio.file.*`（kotlinc 直接解析，**不是**需要桩的业务符号）

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1 items=7`（两次编译字节一致） |
| fidelity | `verdict=PASS fidelityPct=100 totalItems=7 sameItems=7 missingScenarios=0` |
| case | `pass=true counts={pass:4,warn:0,fail:0,skip:0}` |

## 覆盖内容（7 场景）

- s1 首次写：staging 校验通过后替换成 target，目录里只剩 `cfg.json`
- s2 覆盖写：旧值进 backup、写成功后 backup 删除（目录只剩新值）
- s3 校验失败：抛 `failed to verify <staging>`，**target 保持旧值**，staging 清理
- s4 恢复：target 缺失 + backup 存在 → backup 还原成 target
- s5 恢复：target 存在 → backup/staging 都清掉，target 不变
- s6 `delete()`：返回已提交大小（5），三个文件全删
- s7 `delete()` 只读到 backup：返回 3，全删

## C 类（平台替身）说明

- Kotlin 的 `synchronized(pathLock)` + `ConcurrentHashMap` 路径锁在本端**不存在**：ArkTS 单线程事件循环下由调用方串行化。
  可证范围：单线程内的调用顺序与文件结果一致（本 case 7 场景即单线程）。失效范围：多线程并发写同一路径时的互斥性本端未实现。
- `NioFileExchange.move` 的 `ATOMIC_MOVE` 在鸿蒙侧退化为 `fs.renameSync`（同分区原子，跨分区不保证）。
  可证范围：同目录内替换（本 case 全部场景）。失效范围：跨分区 target 的原子性未验证。
- `File` → 路径字符串、`FileOutputStream+fd.sync` → `openSync/writeSync/fsyncSync`（对应平台 API，非行为替换）。

## 重放垫片（只用于 Node 重放，不是产品代码）

`run.mjs` 把产品 `.ets` 里的 `import { fileIo as fs } from '@kit.CoreFileKit'` 换成 `./fs-shim.ts`（`cases/help-atomic-text-file-store/fs-shim.ts`，直通 node:fs）。
垫片只搬平台 API 语义（`renameSync` 目标已存在即失败、`statSync` 的 `size/isFile`），不含业务判断。
**这条重放只证明 ETS 语义等价，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）。

## 证据边界（未覆盖）

- 真实掉电/进程被杀后的 fsync 持久性未验证（只验证了调用序列）。
- 上游 `AtomicTextFileStore.kt` 在业务侧由 `BubblePackageManager` 使用；本端该消费方尚未移植，本切片当前**未进可达图**，
  待 `help/config/BubblePackageManager` 落地后接线（同一功能族）。

## 复现

```
node cases/help-atomic-text-file-store/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-atomic-text-file-store/closure-min --main refs/b2/help-atomic-text-file-store/closure-min/Main.kt --out out/case/help-atomic-text-file-store/golden --json
node cases/_shared/runner.mjs --case help-atomic-text-file-store --golden > out/case/help-atomic-text-file-store/actual.json
apk2hap verify-fidelity --golden cases/help-atomic-text-file-store/golden.json --actual out/case/help-atomic-text-file-store/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/AtomicTextFileStore.ets` | `27e39f71b7259999500ecbe9b4df817ee71c8f15ec198eb6c96cb6ea426cfc67` |
| `cases/help-atomic-text-file-store/golden.json` | `9c89f64c9e114b68f93870f1846839963fa9cc720e696b3ae7a21ccf4cc9210a` |
| `cases/help-atomic-text-file-store/harness/Main.kt` | `60d28b2d159254093340ba758370d2df03ef67e1666e535f1b354bfa8e1cd797` |
