# webdav-backup-chain —— WebDAV 备份/恢复链（1:1 面 · 逻辑层，#368）

被测物（产品源码；`cases/_shared/runner.mjs` 按 `replay-plan.json` 原样复制成 .ts，不改一行逻辑）：

| 产品文件 | 覆盖面 |
|---|---|
| `entry/src/main/ets/help/storage/BackupRestoreLock.ets` | 备份/恢复互斥（上游 `Mutex.withLock` 的语义：FIFO、单并发、出错也释放） |
| `entry/src/main/ets/help/storage/BackupNaming.ets` | `backupZipFileName`（上游 `getNowZipFileName`）+ `backupModeTargets`（上游 `backup()` 的两处 mode 判定） |
| `entry/src/main/ets/help/AppWebDav.ets` | 结构断言：`restoreWebDav` 的调用顺序与锁包裹（不重放，只读源文本） |
| `entry/src/main/ets/help/storage/Backup.ets` | 结构断言：`backupLocked` 的锁、`backup` 的写包/上传顺序、`backupPath`/`zipFilePath` 可见入口 |
| `entry/src/main/ets/data/repository/WebDavBackupRepository.ets` | 结构断言：`backup()` / `restore(name)` 已接线 |
| `entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets` | 结构断言：旧手写落库块已换成 canonical `Restore.apply`（§5.1 替换即删除） |

上游：`help/storage/Backup.kt`（109-118 / 144-150 / 152-367 / 410-433）、`help/storage/BackupRestoreLock.kt`（10-14）、
`help/AppWebDav.kt`（216-223），pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 复现

```bash
node cases/_shared/runner.mjs --case webdav-backup-chain
```

`cases/_shared/runner.mjs` 是 §5.1 的 canonical case runner（case 内不新增 run.mjs，避让 `caseRunEntry` 棘轮）。
切片门禁 `gate-harmony-slice.mjs` 机械排除 mode=runner 的非切片 case，故本 case 不以它作证据。

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems>0`（`NO_ITEMS` 不算通过）。

## 证据边界（重要：A 类行为重放 / B 类结构断言）

- **A 类（行为重放）**：`BackupRestoreLock` 与 `BackupNaming` 是零平台依赖的纯模块，由 Node 真跑实现体；
  期望值写在 `golden.json`，按下面「期望值推导」独立推出，不是被测实现的输出。
  覆盖：串行顺序、最大并发、出错后仍能继续取锁、文件名（含保留字符归一）、四档 mode 判定。
- **B 类（结构断言）**：`AppWebDav` / `Backup` / `WebDavBackupRepository` / `BackupRouteScreen` 带 `@kit.*` 依赖，
  进不了 Node 重放；本 case 只读这些**产品源文本**，断言「调用顺序单调」「锁在包裹内」「canonical 入口已替换旧块」。
  B 类**不证明运行时行为**，只证明源码里是这条链——真实往返见下面「未验证」。

## 期望值推导（关键条目）

| 条目 | 期望 | 依据 |
|---|---|---|
| `lock.serial.events` | `enter1,exit1,enter2,exit2,enter3,exit3` | `BackupRestoreLock.kt:10-14` 的 `Mutex.withLock`：同一时刻只允许一个 action；入队顺序 = 调用顺序（先 `await previous` 再跑本体） |
| `lock.serial.maxConcurrent` | `1` | 同上；并发 3 个 job 时活动计数峰值只能是 1 |
| `lock.releaseOnError.events` | `a,a-err,b` | 上游 `withLock` 是 `try/finally`：抛错也释放；第二个 action 必须能拿到锁（否则死锁，本 case 有 3 s 截止时间兜底） |
| `zipName.plain` | `backup2026-12-15.zip` | `Backup.kt:109-118`：`backup` + `yyyy-MM-dd` + `.zip`；设备名空白时不加后缀 |
| `zipName.device` | `backup2026-12-15-HanPC.zip` | 同上，`webDavDeviceName` 非空时补 `-<设备名>` |
| `zipName.reserved` | `backup2026-12-15-a_b_c.zip` | `Backup.kt:117` 的 `.normalizeFileName()`；`AppPattern.fileNameRegex2 = [\\\\/:*?"<>|]`，故 `/` 与 `:` 各换成 `_` |
| `mode.both` / `mode.local` / `mode.webdav` | `{local:…,webdav:…}` | `Backup.kt:332`（`both`/`local` 走本地）与 `:347`（`both`/`webdav` 走上传） |
| `mode.empty` / `mode.WebDAV` | 两个 false | 上游只认三个字面量（大小写敏感），其余值两条分支都不走 |
| `chain.restoreWebDav.orderFound` | 五项全 true | `AppWebDav.kt:216-223` 的顺序：`downloadTo` → 删 `backupPath` → 解压 → `restoreUnzipped` → `lastBackup` |

时间基准：`fixtures.json` 的 `at` 是 UTC 时刻；`backupZipFileName` 用**本地日历**取日期（上游 `SimpleDateFormat` 默认时区），
本机 `Asia/Shanghai(+08:00)` 下 `2026-12-15T12:00:00Z` 是 2026-12-15 20:00，故三个探针都落在 `2026-12-15`。换时区跑需同步改 golden。

## 未验证（设备项）

- 真实 WebDAV 往返：`PROPFIND` 列表 / `PUT` 上传备份 / `GET` 下载恢复 / 错密码 401 与本地零写入；
- `Restore.restoreUnzipped` 对真备份包（含十类以上条目）的落库读数（行数/字段）；
- `backupLocked(mode="webdav")` 的上传耗时与 `onlyLatestBackup=true` 时的云端覆盖行为。

以上只在本机模拟器/真机可定论，本 case 不覆盖（Node 重放只证明 ETS 语义等价，PIPELINE 硬性规则 8）。

## 固定产物 sha256（本次读数，2026-12-15）

```text
c5f936d0be4f3cc49f9a7d268f06c3e52485a90009c301ab0d3c6145aa42895e  entry/src/main/ets/help/storage/BackupRestoreLock.ets
7526d2d17d8afdce18d22c90651829bd29b3d3d9315e4912e21fff4409c0a448  entry/src/main/ets/help/storage/BackupNaming.ets
6399fb65505c910cf8453df47126f016a61b8c36e3089903d6d84675035edfdf  entry/src/main/ets/help/webdav/WebDavUtils.ets
b5da6bed96c7edb99eeca5fae5c9cbc84a1a9d18c21883156f55e66c1a2dbfa9  cases/webdav-backup-chain/check.ts
7d9926fddc4cf40f43e3a39fa306777b47546f96362fdec9e0c38aa8dd8e4646  cases/webdav-backup-chain/replay-plan.json
a807d4f24a8175b2b86008287a028506d370c425f2e98ecbaef421752c7ef100  cases/webdav-backup-chain/fixtures.json
95958e887d0b7d019c6a6178db370698092febeb3089de216e4893a8f3678ed8  cases/webdav-backup-chain/golden.json
eb589854e6fe9acfed1666fb30e11bf5b7e4b39ef72e91cb6d5a1ad48ef51f14  cases/webdav-backup-chain/case.json
```

复算：`sha256sum <上列路径>`；任一条不一致说明被测物或语料已被改动，须重跑本 case 并核对期望值。

## 与上游可 diff 面（为什么有些地方不产行为 golden）

- `Restore.restoreUnzipped` 的落库段依赖 Room/SQLite 与 `AppModule`（DAO、设置仓储），Node 无法起库，故只做结构断言；
  逐字段解析语义已由 `cases/backup-rss-domain` 覆盖（`RestoreDataParser.rssSources`）。
- `Backup.backupLocked` 的写包/压缩走 `@kit.CoreFileKit` 与 `@kit.BasicServicesKit`，同样进不了 Node。
