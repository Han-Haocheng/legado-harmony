# case: read-record-repository-delete（阅读记录仓库 delete 方法族，S 档切片）

> **证据边界**：入口是上游 `ReadRecordRepository.kt`（990 行**单类**）的**行区间子集**——delete 方法族 9 个方法块
> （212 行）逐字节照抄，块 sha 由 `prepare.mjs` 断言；4 个 readRecord 实体是上游真文件。DAO / AppDatabase /
> 时区库都是**边界桩**，语义逐条列在下文。golden 钉的是「删除输入 -> 会话/明细/汇总三表的可观测结果 + 事务计数」，
> **不证明**与原 Android 运行时整体等价（见末节「证明 / 不证明」）。

## 范围与尺寸

| 项 | 值 |
|---|---|
| 上游（真文件） | `app/src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt`（990 行 / 单类）+ `data/entities/readRecord/*.kt`（本切片用 4 个 / 106 行，含行尾换行计 4 个额外元素） |
| 本 case 入口 | 同文件 delete 方法族：**9 个方法块 / 212 行**逐字节切片（L41-76、L490-635、L643-678），类声明与 import 逐字取自上游 |
| 闭包（落地） | **12 个 `.kt`**：上游 5 个（子集 1 + 实体 4）+ 边界桩 4 + 共享桩 2 + harness 1；上游 loc **318 行** ≤ 1500，上游文件 **5 个** ≤ 10 ✓（尺寸口径同 defaults-a：只数上游源码） |
| 边界桩 | `androidx.room`（共享）、`io.legado.app.stub.room.MemoryTable`（共享）、`AppDatabase`、`kotlinx.datetime`、`ReadRecordDao` 接口 + 替身 |
| 场景 | **7 场景 / 42 项**：01 删单条明细（保留历史时长/删空汇总）、02 明细不存在（existed=false 仍删会话）、03 删跨天会话（明细重算 + 空日删除）、04 只剩历史时长（沿用旧首末）、05 连续会话组整组删、06 会话不存在（false 且不动表）、07 事务内失败回滚 |
| 数字 | `case --json` → **pass=true counts={pass:7,warn:0,fail:0,skip:0}**；fidelity **100%（42/42 项、7/7 场景、MISSING 0）**；adapt 残留 0；diff 漂移全 0 |

## 与 save 切片的关系（防止重复计完成度）

本切片与 `read-record-repository-progress-save` **同属一份 990 行真文件的方法族子集**，两切片共享下列 5 个块
（各自 prepare 用同一个块 sha 断言）：

| 共享块 | 上游行 |
|---|---|
| `Long.toDateString()` | 41-42 |
| `ReadRecordSession.durationByDate()` | 44-58 |
| `List<ReadRecordSession>.durationByDate()` | 60-63 |
| `List<ReadRecordSession>.wordsByStartDate()` | 65-67 |
| `ReadRecordSession.boundsOnDate(date)` | 69-76 |
| `updateReadRecordTotal(...)` | 643-678 |

**口径**：两条切片的完成度**各按自己的驱动面计**，不因为共享块而互相抵扣，也不把同一条链算两次。
按 Lead 裁决，原计划的 `read-record-repository-progress-total` 独立切片**已取消**：`updateReadRecordTotal` 是 private，
公共入口只有本切片的 delete 链（与 save 的 merge 分支），它的 total 语义在本 case 的 01/02/03/04/05 场景里被 golden 覆盖。

## 为什么是「方法族子集入口」

1. 上游是 990 行单类，整文件闭包会拖进 stats / maintenance / 备份恢复等 15 个方法族，超尺寸上限。
2. 按行区间截断不可行：`deleteSession` -> `rebuildDetailsAfterSessionMutation` -> `updateReadRecordTotal` 是传递依赖，
   而 `deleteDetail` / `deleteSession` 与 save 族互不调用（它们只共享日期工具与 total 重算）。
3. 因此入口 = `deleteDetail` + `deleteSession` 的传递闭包（方法族），每个块整段照抄；子集头逐字取自上游并由
   `prepare.mjs` 断言（import 逐条要求在上游出现）。
4. **fail-closed**：上游全文 sha、每个方法块 sha、4 个实体行数任一不符即 `exit 2`；子集含 `override` 也 `exit 2`。

## 闭包与切片（行区间 = 上游真文件行号）

| 方法块 | 上游行 | 行数 | 驱动场景 |
|---|---|---|---|
| `Long.toDateString()` | 41-42 | 2 | 01/02/03/04/05/07 |
| `ReadRecordSession.durationByDate()` | 44-58 | 15 | 03/04/05/07 |
| `List<ReadRecordSession>.durationByDate()` | 60-63 | 4 | 03/04/05/07 |
| `List<ReadRecordSession>.wordsByStartDate()` | 65-67 | 3 | 03/05/07 |
| `ReadRecordSession.boundsOnDate(date)` | 69-76 | 8 | 03/05 |
| `deleteDetail(detail): Boolean` | 490-524 | 35 | 01/02 |
| `deleteSession(requestedSession): Boolean` | 526-601 | 76 | 03/04/05/06/07 |
| `rebuildDetailsAfterSessionMutation(...)` | 603-635 | 33 | 03/04/05/07 |
| `updateReadRecordTotal(...)` | 643-678 | 36 | 01/02/03/04/05/07 |

## 覆盖 / 未覆盖（逐条，规则 1）

**本 case 驱动的方法**：上表 9 块全部被至少一个场景执行；其中 `readTime<=0 && readWords<=0 -> deleteDetail` 分支
由 03 场景（11-28 明细）驱动，事务回滚由 07 场景驱动，跨天边界由 03/07 场景驱动。

**同一真文件里不在本切片的方法族（逐条点名，不写空实现、不宣称有 golden）**：

1. 偏好读写：`readRecordEnabled` L78-79、`skipDeleteConfirm` L81-82、`setReadRecordEnabled` L84-86、`setSkipDeleteConfirm` L88-90
2. `getCurrentDeviceId` L39：上游无调用点
3. save 族：`saveReadSession` L356-418、`hasKeepAliasDecision` L420-429、`updateReadRecord` L431-452、
   `updateReadRecordDetail` L454-488、`minPositive` L637-641、merge 三方法 L709-746、`rebuildMergedDetails` L748-789
   —— 由 `read-record-repository-progress-save` 覆盖
4. 读路径（stats 族）：`getTotalReadTime` L95、`getLatestReadRecords` L103、`getAllRecordDetails` L127、
   `getAllSessions` L151、`getBookSessions` L161、`getBookCopySessions` L192、`countShelfCopies` L221、
   `getBookCopyReadTime` L234、`getBookCopyTimelineDays` L242、`getBookReadTime` L250、`toTimelineDays` L329、
   `getMergeCandidates` L339、`getUnknownAuthorRecords` L352 —— 计划由 `stats` 切片覆盖
5. 维护族：`mergeIndependentReadRecordsInto` L703、`repairDuplicateSessions` L792、`rebuildDetailsAfterSessionRepair` L821、
   `repairReadRecordIdentities` L869、`scanReadRecordIssues` L930
6. 备份恢复族：`reassignBookReadSessions` L264、`reconcileRestoredReadRecordTotals` L961
7. 未复制的实体：`ReadRecordIdentity` / `ReadRecordAliasDecision` / `ReadRecordTimelineDay` / `ReadRecordRepairReport`
   / `HomeRecentBookRow`（删除路径不引用；语义分别由 codec 切片与后续 stats 覆盖）
8. **已编译但未被场景驱动**的 DAO 分支：`insert/update/deleteReadRecord` 的 vararg 形式（本切片全部单参调用）

## 边界桩（桩了什么、为什么无行为影响）

| 桩 | 替代的上游成员 | 语义与「为什么可观测等价」 | 未建模 |
|---|---|---|---|
| `androidx.room` 注解（共享桩） | `@Entity` / `@ColumnInfo` / `@PrimaryKey` | 只被 Room 注解处理器读，运行时无行为 | 建表 DDL、索引、列默认值下发 |
| `io.legado.app.stub.room.MemoryTable`（共享桩） | Room 内存表 | 真 `LinkedHashMap`（保序），delete/upsert 真改数据；快照/恢复支撑回滚 | 共享文件里的 `StubRoomDatabase` 本 case 未使用（事务引擎在 `AppDatabase` 桩内） |
| `AppDatabase` | Room 数据库 | `withTransaction{}`：进入时全表快照，异常逐表恢复后重抛 | SQLite、隔离级别、并发可见性、嵌套事务 |
| `kotlinx.datetime` | `Instant` / `TimeZone` / `LocalDate` / `toLocalDateTime` | 用 `java.time` 实现「毫秒 -> 系统默认时区的本地日期」 | 时区数据库差异、非公历日历 |

## DAO 替身（14 个成员，逐条对应上游 SQL）

替身只声明本切片点名的 14 个成员；**其余 41 个方法不声明、不写空实现**（空实现会让后续切片在同名方法上假绿）。

| 方法（上游行） | 替身行为 | 上游语义 |
|---|---|---|
| `val allDetail`（L22） | 明细表全量（插入序） | `SELECT * FROM readRecordDetail` |
| `val allSession`（L25） | 会话表全量（插入序 = rowid 序） | `SELECT * FROM readRecordSession` |
| `getReadRecord`（L86-87） | 三元组等值 | `SELECT * FROM readRecord WHERE 三元组=` |
| `getReadRecordsByName`（L247-248） | bookName+bookAuthor 过滤 | 跨设备取汇总 |
| `getSessionsByBook`（L267-268） | 三元组过滤、插入序 | 无 `ORDER BY` -> rowid 升序 |
| `getDetailsByBook`（L389-390） | 三元组过滤 | `SELECT ... WHERE 三元组=` |
| `deleteDetailByNameAndDate`（L134-135） | 按 bookName/bookAuthor/date 删（**跨设备**） | `DELETE ... WHERE bookName/bookAuthor/date=` |
| `deleteSessionsByBookAndDate`（L352-366） | 三元组 + `startTime` 的本地日 == date | 上游 `STRFTIME('%Y-%m-%d', datetime(startTime/1000,'unixepoch','localtime')) = :date`；harness 钉 UTC |
| `insertDetail`（L107-108） | 四元组主键 upsert（+ 故障注入） | `@Insert(REPLACE)` |
| `insert` / `update`（L89-93） | 按三元组主键 upsert | `@Insert(REPLACE)` / `@Update` |
| `deleteReadRecord`（L371-372） | 按三元组删 | `@Delete` |
| `deleteDetail`（L349-350） | 按四元组删 | `@Delete` |
| `deleteSession`（L368-369） | 按 id 删 | `@Delete` |

## 手算推导链（每条都写「输入 -> 上游语义 -> 期望」）

- **01 删单条明细**：dev1 汇总 8_400_000、两条 11-27 会话共 7_200_000（故历史时长 1_200_000）、明细 8_400_000；
  dev2 汇总 0 且无会话。删 11-27 明细 -> affectedDevices={dev1,dev2}；各自 legacy = readTime - 会话时长；
  先删该日明细（跨设备），再逐设备删该日会话 + 重算 total：dev1 剩 1_200_000（保留历史时长），dev2 因
  「无会话且 legacy<=0」走 `deleteReadRecord` 被删。
- **02 明细不存在**：existed=false，但「按日期删会话 + 重算」仍执行 -> 会话被删、汇总因 0 时长被删、返回 false。
- **03 删跨天会话**：11-28 23:00 -> 11-29 01:30（3_600_000 + 5_400_000）+ 11-29 02:00-02:30（1_800_000）；
  删第一条 -> 分组只含它 -> 删后按剩余会话重算：11-28 的旧明细（3_600_000/55）在 legacy=0、新时长=0 时走
  **deleteDetail 分支**被删；11-29 的旧明细保留历史时长 0 + 新会话 1_800_000/40（首末取剩余会话边界）。
  注意旧会话时长是**删前整表**口径（含 11-29 的 5_400_000），所以 11-29 的 legacy = 7_200_000-7_200_000 = 0。
- **04 只剩历史时长**：删唯一会话后，该日 oldDetail 4_600_000、oldDurations 3_600_000 -> legacy 1_000_000，
  新时长为 0；`dayBounds` 为空 -> 首末沿用旧明细（`?: oldDetail.firstReadTime/lastReadTime`）。
- **05 连续会话组**：01:00-01:10、01:20-01:30（gap 10min <= 20min，同组）、02:00-02:10（gap 30min，另组）；
  删中间那条 -> **整组 {1,2} 一起删**，剩 3 号；明细重算为 600_000/3，首末取 3 号会话。
- **06 会话不存在**：id=99 查不到 -> `return@withTransaction false`，事务计数 1、三表原样。
- **07 事务内失败**：删完会话进入明细重建，`insertDetail` 抛异常 -> 逐表恢复：会话、明细都回到事务前，汇总未写；
  transactions=1、rollbacks=1、异常消息原样透出。

这 42 条期望都是**先手算再断言**（`harness/Main.kt` 的 `expect(...)`）：任何一条与实现行为不符，`gen-golden` 直接失败、
不产出 golden。实测时 03 场景的手算就出过一次错（旧会话时长应含跨日整段、legacy 因此为 0），由 `expect` 当场拦下。

## 时区与不确定源

- 上游 `toDateString` / `durationByDate` / `boundsOnDate` 与 `deleteSessionsByBookAndDate` 的
  `STRFTIME(..., 'localtime')` 都依赖系统默认时区；`harness/Main.kt` 的 `main` 首行把默认时区钉成 **UTC**，
  TS 侧用 `civil_from_days` 纯算术换算 UTC 日期。非 UTC / 夏令时不在 golden 覆盖面内。
- 本切片没有 `System.currentTimeMillis()` 泄漏（删除路径不构造默认 lastRead 的记录），`gen-golden` 双跑逐字节一致
  （`stable=true`）作为兜底。

## 复现

```bash
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-record-repository-delete/prepare.mjs --refs "$PWD/.tmp-work/refs"
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/read-record-repository-delete" --refs "$PWD/.tmp-work/refs" --json
node scripts/gate-harmony-slice.mjs --case read-record-repository-delete --refs "$PWD/.tmp-work/refs" --json
```

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
9ac4faf529f2c3b949635bff3f2e363fbe86620b823865d57a263fa4c859be7a  golden.json
```

闭包里的共享桩是**构建期副本**，唯一真身是 `cases/_shared-stubs/`（本 case 未扩展真身，只复制）：

| 共享桩 | sha256 |
|---|---|
| `cases/_shared-stubs/room/Annotations.kt` | `b18a7d63544dfc3bfaf9b61c3516b8f15e79196bc31295bc4acaf64979b8e341` |
| `cases/_shared-stubs/room/Runtime.kt` | `c546045ebae0f84e6136b50333064e815b2b81d3b960969b1daed40d58a4ea04` |

## 证据边界：证明 / 不证明

**证明**：7 个场景下 delete 方法族的可观测行为（明细删除的跨设备作用域、历史时长保留、会话连续分组、
明细按剩余会话重建（含空日 deleteDetail 分支与首末时间回退）、汇总重算与「删空即删汇总」、事务回滚）在
JVM（上游真代码 + 边界桩）与 TS 镜像两侧**逐项一致**——即「与本案桩语义一致」，fidelity 100%（42/42 项、7/7 场景、MISSING 0）。

**不证明**（逐条）：

1. Room / SQLite 的真实读写行为（`STRFTIME` 的 localtime 语义、rowid 顺序、事务隔离、并发）；
2. 非 UTC 时区、夏令时、跨时区设备的「本地日」判定；
3. save / stats / maintenance / 备份恢复方法族（§覆盖/未覆盖 已逐条点名，其中 save 由 `-progress-save` 覆盖）；
4. 并发删除、嵌套事务、进程崩溃后的持久化状态；
5. 产品侧（`harmony/entry`）接入：本切片只到 case 语料（数据面切片不写产品树，接入由 Lead 统一做）。
