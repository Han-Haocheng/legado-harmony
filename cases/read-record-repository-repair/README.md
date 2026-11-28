# read-record-repository-repair — 阅读记录仓库修复/巡检方法族

上游 `ReadRecordRepository.kt`（990 行单类）中**修复 / 巡检 / 报表重建**方法族的逐字节转写：
重复会话修复、修复后明细重建、身份归一合并、问题巡检、恢复后总量对账，以及本族直接引用的
总量重算 / 删除 / 清空 / 独立记录合并。

本切片与 `read-record-repository-stats`、`read-record-repository-progress-save`、
`read-record-repository-delete` **同属一份 990 行真文件的方法族子集**；完成度按各自驱动面分别计，
**不跨 README 重复计数**。

**merge 三方法裁定**：`mergeIndependentReadRecordsInto`（L702-707）、`mergeSingleReadRecordInto` +
`mergeIndependentReadRecords`（L709-746）、`rebuildMergedDetails`（L748-789）已由
`read-record-repository-progress-save` 带入转写；本片为编译闭包保留它们（`repairReadRecordIdentities`
直接调用 `mergeIndependentReadRecordsInto`），**本片不计入转写面计数、不重复声明完成**。

## 闭包构成

| 来源 | 取法 | 规模 |
|---|---|---|
| `data/repository/ReadRecordRepository.kt` | 17 个方法块逐字节切出（块 sha 由 `prepare.mjs` 断言） | 376 行 |
| `data/entities/readRecord/{ReadRecord,ReadRecordDetail,ReadRecordIdentity,ReadRecordRepairReport,ReadRecordSession,ReadRecordTimeTotals}.kt` | 整文件照抄 | 6 文件 / 139 行 |
| case 自带边界桩 `stubs/boundary/{AppDatabase,ReadRecordDao,androidx/room/Transaction,kotlinx/DateTime}.kt` + 内存 DAO 桩 `stubs/readrecord/ReadRecordDaoStub.kt` + harness `harness/Main.kt` | 本 case 编写（非上游） | 8 文件 |
| 共享桩 `_shared-stubs/room/Annotations.kt`、`_shared-stubs/coroutines/Scheduler.kt` | 原样复制、不修改 | 2 文件 |

**规模对账**：上游转写面 = 376 行（方法块）+ 139 行（实体）= **515 行 / 7 个上游文件**，
均在上限内（≤1500 行、≤10 文件）。闭包内共 15 个 `.kt` 文件，其中 8 个为 case 自带桩与 harness、
**不是上游转写面**（列在这里是为了说明 staged 文件数 15 > 10 的原因）。

已转方法块（行号即上游行号，`sed -n 'a,bp'` 逐字节，sha 由 `prepare.mjs` 断言）：

| 方法块 | 上游行 | 计入本片 |
|---|---|---|
| `toDateString` | L41-42 | ✅（与 stats/delete 共享，本片只作依赖） |
| `ReadRecordSession.durationByDate` | L44-58 | ✅（同上） |
| `listDurationByDate` | L60-63 | ✅（同上） |
| `wordsByStartDate` | L65-67 | ✅（同上） |
| `boundsOnDate` | L69-76 | ✅（同上） |
| `minPositive` | L637-641 | ✅ |
| `updateReadRecordTotal` | L643-678 | ✅ |
| `deleteReadRecord` | L680-690 | ✅ |
| `clearReadRecords` | L692-700 | ✅ |
| `mergeIndependentReadRecordsInto` | L702-707 | ❌ 已由 save 带入 |
| `mergeSingleReadRecordInto` / `mergeIndependentReadRecords` | L709-746 | ❌ 已由 save 带入 |
| `rebuildMergedDetails` | L748-789 | ❌ 已由 save 带入 |
| `repairDuplicateSessions` | L790-819 | ✅ |
| `rebuildDetailsAfterSessionRepair` | L821-866 | ✅ |
| `repairReadRecordIdentities` | L868-927 | ✅ |
| `scanReadRecordIssues` | L929-952 | ✅ |
| `reconcileRestoredReadRecordTotals` | L954-990 | ✅ |

## 转写面（重要）

闭包只含修复/巡检/报表重建方法族；下列行区间**不在**本切片转写面内，也不得宣称被本 golden 覆盖：

1. **L1-40 文件头**：仅取 `package`（L1）与 16 条 `import`（L3-32 中本片用到的）；类声明取
   `dao` + `database` 两个参数（结构性删减见第 6 条）。L34-38 的 `localPreferencesRepository` 参数、
   L39 `getCurrentDeviceId()` **未转**（设备标识边界，本片正文不引用）。
2. **L43 / L59 / L64 / L68 / L642 / L701 / L708 / L747 / L820 / L867 / L928 / L953**：方法间空行与
   KDoc 分隔行，随块边界留白，不属于任何块。
3. **L77-98**：`readRecordEnabled`、`skipDeleteConfirm`、`setReadRecordEnabled`、
   `setSkipDeleteConfirm`、`getTotalReadTime` —— 设置读写与 Flow 边界，本片方法族不引用，未转。
4. **L99-253（统计族）**：见 `read-record-repository-stats`，已在该切片转写，本片不重复。
5. **L234-239、L254-356**：`reassignBookReadSessions`（L255-327）、`toTimelineDays`（L329-337）、
   `getMergeCandidates`（L339-349）、`getUnknownAuthorRecords`（L351-354）等 —— 任务书允许「按需带」
   L234-239 / L264 / L339-354，实测它们**不在本片方法族的调用闭包内**（无人调用、不被本片块引用），
   故未纳入。
6. **L356-488（保存族）** + **L489-636（删除族）**：见 `read-record-repository-progress-save` /
   `read-record-repository-delete`，已各自转写；本片只在 L637-990 体内调用点复用其语义。
7. **实体只取 6 / 9**。`readRecord/` 目录其余 3 个文件（`ReadRecordTimelineDay.kt` 6 行、
   `HomeRecentBookRow.kt` 14 行、`ReadRecordAliasDecision.kt` 33 行）不被本族引用，故不在闭包内。
8. **DAO 面收窄**：`ReadRecordDao.kt` 上游 55 个方法，边界桩只声明本族点名的 **26 个**
   （其余 29 个未声明，Kotlin 编译期即证明本片不触碰它们）；`AppDatabase` 只留 `readRecordDao`
   与 `withTransaction`。
9. **构造参数删减（唯一结构性删减）**：类声明去掉 `localPreferencesRepository: SettingsRepository`
   —— 本片 17 个块全文不引用设置，删除后与原类无调用面差异。
10. **协程 / 时区**：`withTransaction` 由 case 内桩 `androidx/room/Transaction.kt` 折算为
    `runTransactionBlock`（`MemoryTable` 快照 + 抛异常回滚）；harness 首行 `TimeZone.setDefault(UTC)`，
    golden 日期全部 UTC 口径，**非 UTC 时区与夏令时未覆盖**。

## golden 场景（6 场景 / 6 项）

| 场景 | 覆盖方法 | 项数 |
|---|---|---|
| 01 重复会话修复 | `repairDuplicateSessions` + `updateReadRecordTotal` + `rebuildDetailsAfterSessionRepair` | 1 |
| 02 身份归一合并 | `repairReadRecordIdentities` + `mergeIndependentReadRecordsInto`（save 带入） | 1 |
| 03 问题巡检 | `scanReadRecordIssues` | 1 |
| 04 恢复后总量对账 | `reconcileRestoredReadRecordTotals` | 1 |
| 05 独立记录合并 | `mergeIndependentReadRecordsInto` + `rebuildMergedDetails`（save 带入） | 1 |
| 06 删除与清空 | `deleteReadRecord` + `clearReadRecords` | 1 |

fidelity：**6/6 项、6/6 场景、missingScenarios=0、fidelityPct=100**。

## 证据边界

- golden 证明的是：**转写面（上表 17 块 / 376 行 + 6 实体 / 139 行）+ 本 case 的边界桩**在给定
  fixture 下的输出等价。
- 边界桩对 Room/SQL 的复刻由 `stubs/readrecord/ReadRecordDaoStub.kt` 显式承担（`insertDetail` 主键 upsert、
  `deleteDuplicateSessions` 的 6 元组去重手写），**不是真实 Room 行为**；SQLite 排序稳定性、事务隔离级别、
  `ON CONFLICT` 真实语义不在本证据内。
- 本 README **不对上游 Android 原文件作整体等价声明**；未转方法族（尤其设置族、设备标识、合并族的
  真实 Room 边界）均无本 golden 覆盖。
- `adapt-arkts` 只吃 `src/store-only/store.ts`（`prepare.mjs` 复制），harness 与 `replay.ts` 不进 adapt。

## 复现

```bash
cd harmony
node cases/read-record-repository-repair/prepare.mjs --refs "$PWD/.tmp-work/refs"
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/read-record-repository-repair" \
  --refs "$PWD/.tmp-work/refs" --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs \
  --case read-record-repository-repair --refs "$PWD/.tmp-work/refs" --json
```

## sha256

- 上游全文：`b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa`（990 行 / 991 split 元素）
- 方法块（前 12 位）：`toDateString` `c3db55b9e940`、`durationByDate` `98ff7ac14566`、
  `listDurationByDate` `2acd81730154`、`wordsByStartDate` `9eb521e6f752`、`boundsOnDate` `ab905db47bbb`、
  `minPositive` `adb6314052f1`、`updateReadRecordTotal` `62e7e47edefa`、`deleteReadRecord` `bc4ba234f1b9`、
  `clearReadRecords` `db60ba41ec7d`、`mergeIndependentReadRecordsInto` `bc34d572d9d7`、
  `mergeFamily` `1666a6dba78b`、`rebuildMergedDetails` `c473ef830c26`、`repairDuplicateSessions` `d4bcdb63f964`、
  `rebuildDetailsAfterSessionRepair` `1cf09ffb190a`、`repairReadRecordIdentities` `b3cf2a61c4af`、
  `scanReadRecordIssues` `b3d3f551dbf0`、`reconcileRestoredReadRecordTotals` `06f92ab2169e`
- golden：`8ab2cedbae48f654ff10d3152b08b0498d60d2cc1abb479bcdf0c6b6c62ee439`

## 未覆盖

真机/模拟器点检、hvigor 构建、`reachability-probe` 接入：本批（批次验证）内不跑，由 Lead 在批次末统一执行；
本 case 只承诺 golden + fidelity 自验与 `gate-harmony-slice` 切片门禁结论。
