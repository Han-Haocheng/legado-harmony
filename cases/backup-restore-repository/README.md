# backup-restore-repository —— BackupRestoreRepository 接线到执行面（1:1 面 · 数据/逻辑层，#385）

被测物（产品源码；`cases/_shared/runner.mjs` 按 `replay-plan.json` 把仓储 .ets 原样复制成 .ts，
只改 4 条 import 说明符指向本 case 的替身模块，实现体一行未改）：

| 产品文件 | 覆盖面 |
|---|---|
| `entry/src/main/ets/data/repository/BackupRestoreRepository.ets` | **A 类**：`backup(path, mode)` / `restoreLocal(uri)` 的转发语义（目标、参数顺序与取值、是否 await、失败是否透出、有没有第二份落库） |
| `entry/src/main/ets/help/storage/Restore.ets` | **B 类**：`Restore.restore(context, uri)` 的锁、四步顺序、`lastBackup` 在落库之后、finally 清理 |
| `entry/src/main/ets/domain/gateway/BackupRestoreGateway.ets` | B 类：端口两方法在场 |
| `entry/src/main/ets/di/AppModule.ets` | B 类：装配（零参构造 + 静态 getter）——决定该文件进可达图 |

上游：`data/repository/BackupRestoreRepository.kt`（24 行）、`help/storage/Restore.kt:94-119`、
`help/storage/Backup.kt:144-150`、`di/appModule.kt:535`，pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 复现

```bash
node cases/_shared/runner.mjs --case backup-restore-repository
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=26`（`NO_ITEMS` 不算通过）。

## 证据边界（A 类行为重放 / B 类结构断言）

- **A 类（行为重放）**：仓储是零平台依赖的纯转发体，由 Node 真跑实现体；替身只记录调用。
  期望值写在 `golden.json`，按下面「期望值推导」独立推出，**不是被测实现的输出**。
  覆盖：转发目标与相反顺序、`AppModule.context` 哨兵值、真 await（gate 未放开时 Promise 不 settle）、
  执行面抛错时仓储把错误透出、两次调用之外没有任何 `AppModule` 属性访问（无第二份落库）。
- **B 类（结构断言）**：`Restore.ets` / `AppModule.ets` 带 `@kit.*` 与 DI 依赖，进不了 Node 重放；
  本 case 只读这些**产品源文本**，断言「锁在包裹内」「四步单调递增」「清理在 finally」
  「仓储里没有解压/DAO 写入」「与上游 .kt 同名同参序」。B 类**不证明运行时行为**。

## 期望值推导（关键条目）

| 条目 | 期望 | 依据 |
|---|---|---|
| `repo.backup.delegate` | `Backup.backupLocked` | `BackupRestoreRepository.kt:14` 直接调 `Backup.backupLocked(appCtx, path, mode)`，中间没有第二跳 |
| `repo.backup.args` | `["app-ctx:sentinel", null, "webdav"]` | 同上，参数顺序 `(context, path, mode)`；本端 `Backup.ets#backupLocked(context, path, mode='both')` 保持同序 |
| `repo.backup.awaitBeforeSettle` / `awaitAfterSettle` | `false` / `true` | 上游 `withContext(IO) { ... }` 是挂起语义：`suspend fun backup` 返回即代表执行面已跑完。ArkTS 对应 `await`——若是 fire-and-forget，gate 未放开时就会 settle |
| `repo.backup.errorPropagates` | `backup-failed` | 上游仓储体内无 `runCatching`（`BackupRestoreRepository.kt:12-23` 只有 `withContext`），异常必须上行 |
| `repo.restore.delegate` / `repo.restore.args` | `Restore.restore` / `["app-ctx:sentinel", uri]` | `BackupRestoreRepository.kt:20-22` 的 `Restore.restore(appCtx, uri.toUri())`；`toUri()` 在本端只剩字符串本身 |
| `repo.backup.noDaoWrites` / `repo.restore.noDaoWrites` | `true` / `true` | AGENTS §5.1：仓储不是落库点。替身 `AppModule` 上任何属性访问都会进 `calls`，两次调用后 `calls` 里只允许 `Backup` / `Restore` 两条 |
| `chain.restore.orderFound` / `orderIncreasing` | 四项全 `true` / `true` | `Restore.kt:95-119` 的顺序：删 `backupPath` → 解压 uri → `restoreUnzipped` → `lastBackup` |
| `chain.restore.lastBackupAfterRestore` | `true` | 上游 `Restore.kt:113-114` 把 `lastBackup` 写在 `restoreUnzipped` **之后**（写在前会把「恢复失败」也记成刚备份过） |
| `chain.restore.cleanupInFinally` | `true` | 本端 zip 落点是跨链共享常量 `Backup.zipFilePath(context)`（上游用全局 `appCtx` 推同名路径），不清理会污染下一次恢复 |
| `repo.noSecondWriteSurface` | `true` | §5.1：仓储里禁第二份「解压 + 写 DAO」；判据是源码里不出现 `unZipToPath` / `AppModule.books` / `deleteAll` / `fileIo.` |
| `appmodule.registered` / `appmodule.getter` | `true` / `true` | 上游 `di/appModule.kt:535` 是 `single<BackupRestoreGateway> { BackupRestoreRepository() }`；本端对应 `new BackupRestoreRepository()` + `AppModule.backupRestoreRepository` |
| `upstream.diff.backup` / `upstream.diff.restore` | `true` / `true` | 上游 .kt 与产品源码同时出现同名委托且参数顺序一致；唯一允许的 token 替换：`appCtx` → `AppModule.context`、`uri.toUri()` → `uri` |

时间/环境依赖：无（本 case 不读时钟、不读环境变量）。

## 未验证（设备项）

- `Backup.backupLocked` 真产出 zip：`zlib.compressFile` 与 `@kit.CoreFileKit` 落盘不在 Node 覆盖内；
- `Restore.restore(context, uri)` 对真备份包（含十类以上条目）的落库读数（表行数 / 字段）；
- picker 返回的 `file://docs/...` uri 经 `fileIo.open(uri)` + `fileIo.copyFile` 落到 `Backup.zipFilePath(context)` 的真实行为（含 `file://` 之外 scheme 是否放行）；
- 备份与恢复并发时的互斥（`BackupRestoreLock` 语义已由 `cases/webdav-backup-chain` 的 A 类覆盖，本 case 不重复）；
- 真机/模拟器上的端到端「选 zip → 恢复 → 书架上出现书」。

以上只在本机模拟器/真机可定论，本 case 不覆盖（Node 重放只证明 ETS 语义等价，PIPELINE 硬性规则 8）。

## 与上游可 diff 面（为什么没有整链行为 golden）

- 仓储两方法本身**没有可计算的判定逻辑**（纯委托）：它的 1:1 性由「同名委托 + 同参序 + 同失败语义」
  的机械对拍（`upstream.diff.*`）与 A 类转发读数共同证明；
- 整链落库需要 Room/SQLite 与 `AppModule` 各 DAO（Node 起不了库），`Restore.apply` 的逐类分支与
  `unsupported` 边界已在 `cases/webdav-backup-chain` 登记；
- `Restore.restore` 的解压段走 `@kit.BasicServicesKit` 的 `zlib` 与 `@kit.CoreFileKit` 的 `fileIo`，同样进不了 Node。

## 固定产物 sha256（本次读数，2026-12-15）

```text
50a8596fa6267c52469066e66807c095cebc401693fd3ad689677aea060e29a9  entry/src/main/ets/data/repository/BackupRestoreRepository.ets
3bde76dfb01c3f81be9c00fd8ef76c7a83d5b234189bf618061da749bd0d78c0  entry/src/main/ets/help/storage/Restore.ets
d1183c027a868ffa455dbe118bd930ff97f63fd4dda3f56d64272c3141c1fd78  entry/src/main/ets/di/AppModule.ets
18cb9573aecea2d3292ddee0bcf9c25734612b6028c1875f7bc030bd53ee84d7  cases/backup-restore-repository/check.ts
929608be0fd8823dba3fabbf3ab1f5d6c4f88e29b1ac5baee75a935b82c12007  cases/backup-restore-repository/replay-plan.json
bc23b061ff9f2b4d73b4c3ea474f67a38d46c28f3344d0631ba9871b2cca6ebf  cases/backup-restore-repository/golden.json
2f6b56b821364553eb8e66028d03541cebc7c8e44988bcb4593950ef422fdd03  cases/backup-restore-repository/case.json
```

复算：`sha256sum <上列路径>`；任一条不一致说明被测物或语料已被改动，须重跑本 case 并核对期望值。
