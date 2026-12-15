# restore-transaction-injection —— #29 恢复包事务化失败注入（行为重放，无 golden）

判据原文（issue #29「[backup] 恢复包事务化：清表与写书不在同一事务」）：
「构造一次中途失败（如备份里某表字段非法），恢复后 `book_groups` 与 `books` 均保持恢复前状态。」

被测物：`entry/src/main/ets/help/storage/Restore.ets` 的执行面 `Restore.apply`（origin/main `3e9eb50`，:986-993）——
按 `buildRestorePlan` 顺序逐条 `applyStep`，**没有 `AppDatabase.withTransaction` 包裹**（全文件 grep
`ransaction|rollBack|beginTransaction` 零命中）；调用方 `ui/main/routes/BackupRouteScreen.ets:98` 也是裸 `await Restore.apply(payload)`。

上游锚点（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，`app/src/main/java/io/legado/app/help/storage/Restore.kt`，681 行）：
`:9 import androidx.room.withTransaction`；`:146 appDb.runInTransaction {` 包住主写库段（books 删/改/插 :148-154、书签 :162、
划线 :168、分组 replaceAll :175、书源 :181、RSS :195…:283）；`:287 appDb.withTransaction {` 包住加密段（servers :313）。
**上游有事务，本端原来没有 = 1:1 缺口（非故意不照抄上游缺陷），本分支补齐，不登记 known-deviations。**

## 注入点

`Restore.applyStep` 的 `bookGroup.json` 分支（:1047-1054）：`:1050 await AppModule.bookGroups.deleteEverything();`
之后 `:1051 for (const group of payload.groups)` 逐条 insert——stub DAO 故障位让**第 2 个分组（备份分组乙）写入抛错**
（派工「第二步写入抛错」；与卡面「备份里某表字段非法」落在同一步）。

## 复现

```bash
node cases/_shared/runner.mjs --case restore-transaction-injection
# 或
~/.local/bin/apk2hap case --case cases/restore-transaction-injection --json
```

## 修复前实测读数（origin/main `3e9eb50`，红——#29 缺陷可复算证据，PR 对照用；2026-12-15 实测）

| 断言 | 读数 |
|---|---|
| a0 预置状态 | PASS books=2，book_groups=2 |
| a1 中途失败抛出 | PASS（注入故障 message） |
| a2 失败点 | PASS daoCalls = books.insert×3 → bookmarks.insert → **bookGroups.deleteEverything** → 备份分组甲 insert → 备份分组乙 **THROW** |
| a3 books 行数 | **FAIL before=2 after=5** |
| a4 books 内容 | **FAIL** 首个差异行 idx=2 = 备份书一（备份 3 本书全部落库） |
| a5 book_groups 行数 | **FAIL before=2 after=1** |
| a6 book_groups 内容 | **FAIL** 首个差异行 idx=0 = 备份分组甲（预置 2 组被 deleteEverything 清空，只剩第 1 个备份分组） |

摘要：`{"pass":false,"counts":{"pass":3,"fail":4,"skip":0},"readings":{"booksBefore":2,"booksAfter":5,"groupsBefore":2,"groupsAfter":1}}`
——与 #29 卡面「中途失败留下『分组已清空、书已写』的半成品」逐字吻合。

## 修复（本分支已落地）

- `Restore.ets`：`apply` 的 step 循环包进 `AppDatabase.withTransaction`（import 增 `AppDatabase`）；`buildSteps`（纯计算）在事务外，
  zip/文件 IO 在 `restore()` 上半段原位未挪；调用方 `BackupRouteScreen.ets:98` 未改。
- `replay-plan.json`：Restore.ets replaces 增补 `["from '../../data/AppDatabase'", "from './stub-appdatabase.ts'"]`；
  `stub-appdatabase.ts` 语义对齐产品 AppDatabase.ets:344-381（嵌套复用外层、抛错回滚 begin 时刻全表快照）。
- 判据一字未改，case 即转绿。

## 修复后实测读数（本分支，全绿 rc=0；2026-12-15 实测）

| 断言 | 读数 |
|---|---|
| a0 预置状态 | PASS books=2，book_groups=2 |
| a1 中途失败抛出 | PASS（事务回滚后错误照常透出，调用方仍拿得到失败原因） |
| a2 失败点 | PASS daoCalls 序列同修复前（事务不增减 DAO 调用） |
| a3 books 行数 | PASS before=2，after=2（回滚生效） |
| a4 books 内容 | PASS 内容逐行一致 |
| a5 book_groups 行数 | PASS before=2，after=2 |
| a6 book_groups 内容 | PASS 内容逐行一致 |

摘要：`{"pass":true,"counts":{"pass":7,"fail":0,"skip":0},"readings":{"booksBefore":2,"booksAfter":2,"groupsBefore":2,"groupsAfter":2}}`。

## 证据边界

- **可证范围**：`Restore.apply` 的落库顺序、每张表的读写先后（daoCalls 序列）、注入失败后两表的行数与内容（前后快照逐行比对）；
  `BackupConfig.dbIsNotIgnored`、`BackupSupport.unsupported`、`AppLog.Logger` 为真身复制参与执行。
- **失效范围（C 类替身）**：
  - 实体（Book/BookGroup 等 12 个）只作透传占位——实体默认值/校验与 `RestoreDataParser` 构造段不在重放路径
    （check.ts 直接构造与备份 JSON 同形的普通对象；parser 属 restoreUnzipped 上半段）。
  - `@kit.*`（common/fileIo/hilog）与 `Backup`/`BackupExporter`/`BackupRestoreLock`/`BookSourceImport` 为触达即抛的响亮替身——
    锁/解压/lastBackup/书源导入不在本 case 路径。
  - `AppModule` DAO 为内存表替身：可证「调用序列与行集合」，不可证 RDB 约束（主键/触发器）与真 SQLite 事务机制本身——
    事务机制的真伪由产品 `AppDatabase.withTransaction` 语义承担，本 case 只判判据「失败后两表是否保持原状」。
- 只证 ETS 语义等价，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）。

## 写域

`cases/restore-transaction-injection/**` + 产品修复 `entry/src/main/ets/help/storage/Restore.ets`（apply 包事务 + import），其余零改动。
