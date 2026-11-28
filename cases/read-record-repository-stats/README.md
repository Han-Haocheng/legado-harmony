# read-record-repository-stats — 阅读记录仓库统计方法族

上游 `ReadRecordRepository.kt`（990 行单类）中**统计方法族**子集的逐字节转写：最新阅读聚合、每日明细聚合、
作品维度会话、副本维度会话、时间线、累计时长。

本切片与 `read-record-repository-progress-save`、`read-record-repository-delete` **同属一份 990 行真文件的方法族子集**，
三者只共享 `toDateString`（L41-42）一个方法块。完成度按各自驱动面分别计，**不跨 README 重复计数**。

## 闭包构成

| 来源 | 取法 | 规模 |
|---|---|---|
| `data/repository/ReadRecordRepository.kt` | 9 个方法块逐字节切出 | 143 行 |
| `data/entities/readRecord/{ReadRecord,ReadRecordDetail,ReadRecordSession,ReadRecordIdentity,ReadRecordTimelineDay}.kt` | 整文件照抄 | 5 文件 / 122 行 |
| `domain/model/BookMatchKey.kt` | 整文件照抄 | 23 行 |
| `data/entities/ShelfBookSummary.kt` | 整文件照抄 | 20 行 |

已转方法块（行号即上游行号，`sed -n 'a,bp'` 逐字节，sha 由 `prepare.mjs` 断言）：

| 方法块 | 上游行 |
|---|---|
| `toDateString` | L41-42 |
| `getLatestReadRecords` | L99-121 |
| `getAllRecordDetails` | L123-149 |
| `getBookSessions` | L160-178 |
| `getBookCopySessions`（驱动 `countShelfCopies`） | L180-212 |
| `countShelfCopies` | L214-231 |
| `getBookCopyTimelineDays` | L241-247 |
| `getBookReadTime` | L249-253 |
| `toTimelineDays` | L329-337 |

## 转写面（重要）

闭包只含统计方法族；下列内容**不在**本切片内，也不得宣称被本 golden 覆盖：

1. **同文件其余方法族（未转，按族登记）**
   - 设备/偏好/日期基础族 L39-97（`getCurrentDeviceId`、`readRecordEnabled`、`skipDeleteConfirm`、`setReadRecordEnabled`、
     `setSkipDeleteConfirm`、`getTotalReadTime`、`durationByDate` 两个重载、`wordsByStartDate`、`boundsOnDate`）：
     依赖 Android 设备标识与设置读写边界，由后续切片承接。
   - 保存/更新族 L356-488：见 `read-record-repository-progress-save`。
   - 删除族 L490-635：见 `read-record-repository-delete`。
   - 合并/修复/巡检族 L234-239、L264、L339-354、L637-990（`getBookCopyReadTime`、`reassignBookReadSessions`、
     `getMergeCandidates`、`getUnknownAuthorRecords`、`hasKeepAliasDecision`、合并三件套、`repairDuplicateSessions`、
     `rebuildDetailsAfterSessionRepair`、`repairReadRecordIdentities`、`scanReadRecordIssues`、
     `reconcileRestoredReadRecordTotals`）：本批未转写。
2. **实体只取 5 / 9**。`readRecord/` 目录其余 4 个文件（`HomeRecentBookRow.kt` 14 行、`ReadRecordAliasDecision.kt` 33 行、
   `ReadRecordRepairReport.kt` 13 行、`ReadRecordTimeTotals.kt` 10 行）不被统计方法族引用，故不在闭包内。
3. **DAO 面收窄**：`ReadRecordDao.kt` 上游 55 个方法，边界桩只声明本族点名的 6 个
   （`getAllReadRecordsSortedByLastRead`、`searchReadRecordsByLastRead`、`getAllDetails`、`searchDetails`、
   `getAllSessions`、`getReadTimeFlow`）；`BookDao.kt` 只声明 `getShelfBookSummaries`、`flowBookCount`；
   `AppDatabase` 只留 `bookDao`。
4. **构造参数删减（唯一结构性删减）**：类声明去掉 `localPreferencesRepository: SettingsRepository`。统计方法族
   全文不引用设置，删除后与原类无调用面差异。
5. **协程语义偏差**：`combine`/`flowOn` 由 case 内 `stubs/boundary/kotlinx/FlowExtras.kt` 供给（共享 `_shared-stubs/Flow.kt`
   里没有这两个算子，本切片不修改共享桩）。转写取「两个上游快照直取」一次：上游 `combine` 在单次 `first()` 下也只
   产出一帧，帧内容等同；`flowOn(Dispatchers.IO)` 是调度语义，单线程转写面不存在，折算为恒等。
   `withContext(Dispatchers.IO)` 同理（块内无挂起点）。
6. **时区固定**：`TimeZone.setDefault(UTC)` 在 harness `main` 首行执行；golden 的日期字符串全部是 UTC 口径。
   **非 UTC 时区与夏令时未覆盖**。

## golden 场景（11 场景 / 28 项）

| 场景 | 覆盖方法 | 项数 |
|---|---|---|
| 01 最新阅读聚合 | `getLatestReadRecords` | 2 |
| 02 最新阅读检索 | `getLatestReadRecords(query)` | 4 |
| 03 每日详情聚合 | `getAllRecordDetails` | 2 |
| 04 每日详情检索 | `getAllRecordDetails(query)` | 2 |
| 05 作品维度会话 | `getBookSessions` | 2 |
| 06 bookUrl 为空退回 | `getBookCopySessions` | 2 |
| 07 单副本计入未归属 | `getBookCopySessions` + `countShelfCopies` | 3 |
| 08 双副本不计入 | `getBookCopySessions` + `countShelfCopies` | 3 |
| 09 副本计数 | `countShelfCopies` | 3 |
| 10 时间线 | `toTimelineDays` / `getBookCopyTimelineDays` | 2 |
| 11 累计时长 | `getBookReadTime` | 2 |

fidelity：**28/28 项、11/11 场景、missingScenarios=0、fidelityPct=100**。

## 证据边界

- golden 证明的是：**转写面（上表 143 行）+ 本 case 的边界桩**在给定 fixture 下的输出等价。
- 边界桩对 Room/SQL 的复刻由 `stubs/readrecord/ReadRecordDaoStub.kt` 显式承担（ORDER BY / LIKE 手写），
  **不是真实 Room 行为**；SQLite 排序稳定性、`LIKE` 大小写折叠等真实数据库语义不在本证据内。
- 本 README **不对上游 Android 原文件作整体等价声明**；未转方法族与真实 DB 语义均无本 golden 覆盖。
- `adapt-arkts` 只吃 `src/store-only/store.ts`（`prepare.mjs` 复制），harness 与 `replay.ts` 不进 adapt。

## 复现

```bash
cd harmony
node cases/read-record-repository-stats/prepare.mjs --refs "$PWD/.tmp-work/refs"
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/read-record-repository-stats" \
  --refs "$PWD/.tmp-work/refs" --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs \
  --case read-record-repository-stats --refs "$PWD/.tmp-work/refs" --json
```

## sha256

- 上游全文：`b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa`（990 行 / 991 split 元素）
- 方法块：`toDateString` `c3db55b9…e718f`，`getLatestReadRecords` `c228a2e9…9abbc0`，`getAllRecordDetails` `b298adb2…2aff`，
  `getBookSessions` `6f571bdb…98235`，`getBookCopySessions` `3f7040ff…52ea`，`countShelfCopies` `d0a8ed5e…f30d0`，
  `getBookCopyTimelineDays` `4d18f8a4…e902`，`getBookReadTime` `94eb11c1…cb7e7`，`toTimelineDays` `7f9e864f…b79503`
- golden：`391a45ca6520e504563259e96a3e12ff2900295aadd1c846bdefca2966c5bb35`

## 未覆盖

真机/模拟器点检、hvigor 构建、`reachability-probe` 接入：本批（批次验证）内不跑，由 Lead 在批次末统一执行；
本 case 只承诺 golden + fidelity 自验与 `gate-harmony-slice` 切片门禁结论。
