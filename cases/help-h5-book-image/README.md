# help-h5-book-image（逻辑层 1:1 · help 其它域批 H5：BookImageFileStore）

来源：任务卡 #746（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H5，被测 BookImageFileStore）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-746-help-h5`，本 case 被测 BookImageFileStore，落点 `entry/src/main/ets/help/book/`（上游 `app/src/main/java/io/legado/app/help/book/`）。

## 被测面（1 目标文件）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `BookImageFileStore.kt` | 223 | `help/book/BookImageFileStore.ets` | pin 租约 / .online 在线标记 / .downloads 显式下载索引（Properties）/ trimOnlineCache 预算淘汰 / deleteIfIdle·moveIfIdle / withFileLock 串行 / isValid / write 临时文件原子替换 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 1 个上游 pin 文件（BookImageFileStore.kt），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；12 场景 / 70 项 |
| golden sha256 | `3293583b4f8162835f3f213b30b80c3691ef9af206b28c0c9bd3d102ed3c5f3e` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（70/70 项、12/12 场景）、`missingScenarios=0`、`totalItems=70` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 1 条（BookImageFileStore.ets） |

## 场景表（12 场景 / 70 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_pin_release | 5 | pin 期间文件与父目录 deleteIfIdle=false；close 后 true；二次 close 幂等；复用后仍可回收 |
| s2_online | 7 | setOnline(true) 建 .online/<name>；touch 保持；setOnline(false) 删标记；重复 clear 不抛 |
| s3_explicit | 9 | retainDownload 建 .downloads/<name>；hasDownloadChapter 按章精确；setOnline(true) 对显式下载无效；多章累积 |
| s4_upgrade | 4 | 在线文件 retainDownload 后 online=false、explicit=true、hasChapter=true |
| s5_corrupt | 6 | 坏 \uXXXX 转义 has=false 且 retainDownload 可恢复；garbage 行版本仍解析；version=2 为 false |
| s6_trim | 10 | 预算 10 淘汰 b(1)/c(2) 保留 a(5)，显式 d 不动；预算 100 不动；仅标记缺文件删标记；pin 跳过、释放后淘汰；负预算抛 IllegalArgumentException |
| s7_write_valid | 5 | 40000B 写入：exists/size=40000/首字符 A/ensureActive=6 次/无 .tmp 残留 |
| s8_write_invalid | 3 | 校验失败保留旧内容 OLD、抛「图片数据无效」、无 .tmp 残留 |
| s9_write_cancel | 3 | ensureActive 第 2 次抛 cancel：calls=2、保留 OLD、无 .tmp 残留 |
| s10_is_valid | 4 | 缺失/空/非空有效/validate 抛错→四态 false,false,true,false |
| s11_delete_move | 9 | 默认 delete 删文件；重复 delete=false；moveIfIdle 空闲成功；pinned source/target 均 false 且文件不动 |
| s12_file_lock | 5 | 锁期 deleteIfIdle=false、返回值透传；两线程串行次序 start1,end1,start2,end2；异常释放后可回收 |

## 平台替身与证据边界（BookImageFileStore · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H5 四档登记」）

- `BookImageFileStore.ets`：`java.io.File` → 路径 string + `@kit.CoreFileKit` fileIo；`java.util.Properties` → 自实现 parseProperties/storeProperties（store 无日期注释行）；`Files.move(ATOMIC_MOVE, REPLACE_EXISTING)` → `fs.renameSync`；`File.createTempFile` → 进程内计数唯一名；`kotlinx.coroutines.sync.Mutex/withLock` → AsyncMutex；`synchronized` → 单线程不加锁；`Closeable` → PinLease；`InputStream` → Uint8Array（仍 16KB 分块，每块前调 ensureActive）；构造参数顺序 (validate, readAccessTime?)。**可证范围**：s1–s12；**失效范围**：多线程并发、Properties.store 字节级形态、符号链接、相对路径、真实设备外部存储 IO 错误码（仅按 boolean 吞掉）。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（kotlinx.coroutines.sync.Mutex/withLock 用 ReentrantLock 实现）。**golden 基于 stub，不等于真实 Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（@kit.CoreFileKit 换 node:fs 同步垫片），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

1/1 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h5-book-image/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h5-book-image/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h5-book-image/golden.json --actual out/case/help-h5-book-image/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/book/BookImageFileStore.ets` | `fdc4783a3dcb21b704186c57b1ae18c9bcc45109baefe6fa84ac7380e7d8b676` |
| `cases/help-h5-book-image/golden.json` | `3293583b4f8162835f3f213b30b80c3691ef9af206b28c0c9bd3d102ed3c5f3e` |
| `cases/help-h5-book-image/actual.json` | `8662b443af0bfe20027c59c8e3ba529ecf75b19a064dd31a02d734e2c6a945be` |
| `cases/help-h5-book-image/harness/Main.kt` | `0df3f189ece29cb732e6dfb008cd92c85b682be8d29fa6f77a41887235c0ab57` |
| `cases/help-h5-book-image/src/scenarios.ts` | `f4414de109cb13a7571a0ecadcf12699e0d0b30475e6a2bd8374eeb6b396046b` |
| `cases/help-h5-book-image/src/prepare.mjs` | `0b1991c582bdf9f284c2564cfede3920cd95e065b7fc2fdfa505ce5ac24ba892` |
