# case: read-record-repository-progress-save（阅读记录仓库 save 方法族，S 档切片）

> **证据边界**：入口是上游 `ReadRecordRepository.kt`（990 行**单类**）的**行区间子集**——save 方法族 15 个方法块
> （284 行）逐字节照抄，块 sha 由 `prepare.mjs` 断言；6 个 readRecord 实体是上游真文件。DAO / AppDatabase /
> SettingsRepository / 时区库 / 协程都是**边界桩**，语义逐条列在下文。golden 钉的是「输入 -> save 的可观测写入
> （会话表 / 明细表 / 汇总表 + 事务计数）」，**不证明**与原 Android 运行时整体等价（见末节「证明 / 不证明」）。

## 范围与尺寸

| 项 | 值 |
|---|---|
| 上游（真文件） | `app/src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt`（990 行 / 单类）+ `data/entities/readRecord/*.kt`（本切片用 6 个 / 165 行，含行尾换行计 6 个额外元素） |
| 本 case 入口 | 同文件 save 方法族：**15 个方法块 / 284 行**逐字节切片（L41-79、L356-488、L637-678、L709-789），类声明与 import 逐字取自上游 L34-38 与 import 段 |
| 闭包（落地） | **21 个 `.kt`**：上游 7 个（子集 1 + 实体 6）+ 边界桩 10 + 共享桩 3 + harness 1；上游 loc **443 行** ≤ 1500，上游文件 **7 个** ≤ 10 ✓（尺寸口径同 defaults-a：只数上游源码） |
| 边界桩 | 10 个：`androidx.room`（共享）、`io.legado.app.stub.room.MemoryTable`（共享）、`kotlinx.coroutines.flow`（共享）、`Dispatchers/withContext`、`kotlinx.datetime`、`androidx.datastore Preferences.Key`、`LocalPreferencesKeys`、`SettingsRepository`、`AppDatabase`、`Book/BookDao/ReadRecordDao`（接口）+ DAO 替身 |
| 场景 | **9 场景 / 46 项**：01 单日会话、02 跨午夜拆分、03 总开关关闭、04 非法时段、05 单本书禁用、06 重复会话幂等、07 未知作者合并、08 KEEP 决定、09 事务内失败回滚 |
| 数字 | `case --json` → **pass=true counts={pass:7,warn:0,fail:0,skip:0}**；fidelity **100%（46/46 项、9/9 场景、MISSING 0）**；adapt 残留 0；diff 漂移全 0 |

## 为什么是「方法族子集入口」（实测，不是偏好）

1. 上游是 **990 行单类**，整文件闭包会把 delete / repair / reassign / stats 等 20+ 方法族一起拖进来，超尺寸上限
   （10 文件 / 1,500 行），也违背「一个切片一个可说明的边界」。
2. 按**行区间截断**不可行：多个方法互相调用（`saveReadSession` -> `hasKeepAliasDecision` / `updateReadRecord` /
   `updateReadRecordDetail` -> `mergeSingleReadRecordInto` -> `mergeIndependentReadRecords` -> `rebuildMergedDetails`
   -> `updateReadRecordTotal`），截断处会留下编译不过的引用。
3. 因此取 **`saveReadSession` 的传递闭包**（方法族）作为入口：每个块整段照抄、不改一字；子集头（package / import /
   类声明）也逐字取自上游并由 `prepare.mjs` 断言（类声明比对 L34-38，import 逐条要求在上游文本中出现）。
4. **`prepare.mjs` 是 fail-closed 的**：上游全文 sha、每个方法块 sha、6 个实体行数任一不符即 `exit 2`；
   子集里出现 `override`（说明混进了别的族）也 `exit 2`。

## 闭包与切片（行区间 = 上游真文件行号）

| 方法块 | 上游行 | 行数 | 驱动场景 |
|---|---|---|---|
| `Long.toDateString()` | 41-42 | 2 | 01/02/05/07/08 |
| `ReadRecordSession.durationByDate()` | 44-58 | 15 | 01/02/06/07 |
| `List<ReadRecordSession>.durationByDate()` | 60-63 | 4 | 07 |
| `List<ReadRecordSession>.wordsByStartDate()` | 65-67 | 3 | 07 |
| `ReadRecordSession.boundsOnDate(date)` | 69-76 | 8 | 01/02/07/08 |
| `val readRecordEnabled` | 78-79 | 2 | 全部（前置闸） |
| `suspend fun saveReadSession(newSession)` | 356-418 | 63 | 全部 |
| `hasKeepAliasDecision(bookName, bookAuthor)` | 420-429 | 10 | 07 / 08 |
| `updateReadRecord(session, durationDelta)` | 431-452 | 22 | 01/02/05/06/07/08 |
| `updateReadRecordDetail(session, durationDelta, wordsDelta, date)` | 454-488 | 35 | 01/02/07/08 |
| `minPositive(left, right)` | 637-641 | 5 | 07 / 08 |
| `updateReadRecordTotal(deviceId, bookName, bookAuthor, legacy)` | 643-678 | 36 | 07（合并路径） |
| `mergeSingleReadRecordInto(target, source)` | 709-710 | 2 | 07 |
| `mergeIndependentReadRecords(target, sources)` | 712-746 | 35 | 07 |
| `rebuildMergedDetails(...)` | 748-789 | 42 | 07 |

> 说明：`updateReadRecordTotal` 本来规划给后续 `progress-total` 切片，但它是 save 合并路径的**传递依赖**
> （save -> merge -> rebuildMergedDetails -> updateReadRecordTotal），删掉就编译不过，因此本切片包含并由 07 场景驱动。
> 后续 total 切片请按「其它公共入口（deleteDetail / deleteSession / repairDuplicateSessions / reassignBookReadSessions）
> 驱动同一方法」来切，避免与本条重复计完成度。

## 覆盖 / 未驱动（逐条，规则 1）

**本 case 驱动的方法（15 块，见上表）**：save 方法族的全部方法块都被至少一个场景执行过。

**同一真文件里不在本切片的方法族（逐条点名，不写空实现、不宣称有 golden）**：

1. 偏好读写其它成员：`skipDeleteConfirm` L81-82、`setReadRecordEnabled` L84-86、`setSkipDeleteConfirm` L88-90
2. `getCurrentDeviceId` L39：上游**无调用点**（恒返回空串的私有函数），未纳入闭包
3. 读路径（stats 族）：`getTotalReadTime` L95、`getLatestReadRecords` L103、`getAllRecordDetails` L127、
   `getAllSessions` L151、`getBookSessions` L161、`getBookCopySessions` L192、`countShelfCopies` L221、
   `getBookCopyReadTime` L234、`getBookCopyTimelineDays` L242、`getBookReadTime` L250、`toTimelineDays` L329、
   `getMergeCandidates` L339、`getUnknownAuthorRecords` L352
4. 删除 / 维护族：`deleteDetail` L490、`deleteSession` L526、`rebuildDetailsAfterSessionMutation` L603、
   `mergeIndependentReadRecordsInto` L703（公共合并入口）、`repairDuplicateSessions` L792、
   `rebuildDetailsAfterSessionRepair` L821、`repairReadRecordIdentities` L869、`scanReadRecordIssues` L930
5. 备份恢复族：`reassignBookReadSessions` L264、`reconcileRestoredReadRecordTotals` L961
6. 未复制的 3 个实体：`HomeRecentBookRow.kt`、`ReadRecordRepairReport.kt`、`ReadRecordTimelineDay.kt`
   （save 路径不引用；实体语义已在 `read-record-repository-codec` 覆盖）
7. **已编译但未被场景驱动**的 DAO 分支：`getReadRecordsByName`（只在 `mergeIndependentReadRecords` 的
   `targetRecord.deviceId` 为空分支被调用，本切片 07 场景 deviceId 非空）、`insert/update` 的多参 vararg 形式
   （本切片全部单参调用）

## 边界桩（桩了什么、为什么无行为影响）

| 桩 | 替代的上游成员 | 语义与「为什么可观测等价」 | 未建模 |
|---|---|---|---|
| `androidx.room` 注解（共享桩） | `@Entity` / `@ColumnInfo` / `@PrimaryKey` | 只被 Room 注解处理器读，运行时对数据类无行为 | 建表 DDL、索引、列默认值下发 |
| `io.legado.app.stub.room.MemoryTable`（共享桩） | Room 内存表 | 真 `LinkedHashMap`（保序），insert/update/delete 真改数据；快照/恢复支撑回滚 | 共享文件里的 `StubRoomDatabase` 本 case 未使用（事务引擎在 `AppDatabase` 桩内，与 dao-stub 同口径） |
| `kotlinx.coroutines.flow.Flow`（共享桩） | `Flow` / `flow{}` / `map` / `first` | 同步冷流：`first()` 立即取当前值 | 背压、取消、热流订阅 |
| `Dispatchers` / `withContext` | 调度器 | 内联执行（`block()`） | 线程切换、取消传播 |
| `kotlinx.datetime` | `Instant` / `TimeZone` / `LocalDate` / `toLocalDateTime` | 用 `java.time` 实现「毫秒 -> 系统默认时区的本地日期」，与上游调用点 L41-42 同语义 | 时区数据库差异、非公历日历 |
| `androidx.datastore Preferences.Key` | `Preferences.Key<T>` | 只建模 `name`（getPreference 按 name 取值） | datastore 持久化 / 迁移 / 冲突合并 |
| `LocalPreferencesKeys` | 300+ 键对象 | 只声明 save 路径用到的 2 个键，键名逐字一致：`enableReadRecord` / `readRecordAliasDecisions` | 其余键 |
| `SettingsRepository` | datastore 实现（约 40KB） | `getPreference` 按「键名 -> 值」返回，`getString` 同理 | 快照层、落盘回灌、`distinctUntilChanged` |
| `AppDatabase` | Room 数据库 | `bookDao` + `withTransaction{}`：进入时全表快照，异常逐表恢复后重抛 | SQLite、隔离级别、并发可见性、嵌套事务 |
| `Book` / `BookDao` | Room 实体 / 140+ 方法 DAO | save 只读 `getBook(bookUrl)?.disableReadRecord`（L365） | Book 其余字段、DAO 其余方法 |

## DAO 替身（14 个方法，逐条对应上游 SQL）

替身只声明本切片点名的 14 个方法；**其余 41 个方法不声明、不写空实现**（空实现会让后续切片在同名方法上假绿）。

| 方法（上游行） | 替身行为 | 上游语义 |
|---|---|---|
| `getReadRecord`（L86-87） | 三元组等值 `findOne` | `SELECT * FROM readRecord WHERE deviceId/bookName/bookAuthor=` |
| `insert`（L89-90） | 按三元组主键 upsert | `@Insert(onConflict = REPLACE)`，PK=(deviceId,bookName,bookAuthor) |
| `update`（L92-93） | 按主键 upsert | `@Update`（按 PK 覆盖） |
| `insertDetail`（L107-108） | 四元组主键 upsert（+ 故障注入开关） | `@Insert(onConflict = REPLACE)`，PK 含 date |
| `getDetail`（L114-115） | 四元组等值 | `SELECT ... WHERE deviceId/bookName/bookAuthor/date=` |
| `insertSession`（L153-154） | `id<=0` 时按插入序分配自增 id | `@Insert(REPLACE)` + `@PrimaryKey(autoGenerate=true)` |
| `getSession`（L296-317） | 七元组等值 `findOne` | `SELECT ... WHERE 七列 = LIMIT 1` |
| `getSessionsByBook`（L267-268） | 三元组过滤，插入序 | 无 `ORDER BY` -> SQLite 实际按 rowid 升序，与保序 Map 一致 |
| `getDetailsByBook`（L389-390） | 三元组过滤 | `SELECT ... WHERE 三元组=` |
| `getReadRecordsByName`（L247-248） | bookName+bookAuthor 过滤 | 跨设备按书名作者取汇总 |
| `updateSession`（L147-148） | 按 id upsert | `@Update`（会话改挂） |
| `deleteReadRecord`（L371-372） | 按三元组删 | `@Delete` |
| `deleteDuplicateSessionsByBook`（L283-294） | 作用域内按六元组保留 `MIN(id)` | 上游 SQL：`id NOT IN (SELECT MIN(id) ... GROUP BY 六元组)` + 作用域过滤 |
| `deleteDetailsByBook`（L383-384） | 三元组删除 | `DELETE FROM readRecordDetail WHERE 三元组=` |

## 手算推导链（每条都写「输入 -> 上游语义 -> 期望」）

- **01 单日会话**：start=D0+1h、end=D0+3h（D0=2026-11-27T00:00:00Z）、words=120。
  `durationByDate` 单日 -> 7200000；明细 readWords 只记开始日 -> 120；汇总 readTime=7200000、lastRead=end。
- **02 跨午夜**：11-28T23:00 -> 11-29T01:30（共 9000000）。午夜拆分 -> 11-28 记 3600000、11-29 记 5400000；
  字数只记开始日 -> 11-28 readWords=55、11-29=0；首末次时间取当日段边界。
- **03 总开关关闭**：预置一条 readTime=111 的汇总记录；`readRecordEnabled.first()==false` -> 事务都不开
  （transactions=0），记录原样保留。
- **04 非法时段**：end==start -> L361 直接 return，三表空、transactions=0。
- **05 单本书禁用**：book url1 的 `disableReadRecord=true` -> 按 bookUrl 跳过（transactions=0）；
  `bookUrl` 为空串时不走该分支（`isNotBlank()`）-> 正常写入，事务数 1。
- **06 重复会话**：同一会话连写两次 -> 第二次 `getSession` 命中七元组，`return@withTransaction`；
  事务数 2、会话 1 条、汇总不翻倍。
- **07 未知作者合并**：预置未知作者（author=""）记录 readTime=2100000、旧会话 1800000（02:00-02:30，words=40）、
  旧明细 readTime=2100000 / readWords=40；保存 author=" 作者 甲 "（归一化为「作者 甲」）的 10:00-12:00 会话。
  合并把旧记录/会话/明细并到「作者 甲」：历史时长 2100000-1800000=300000，明细先重建为 1800000+300000=2100000、
  readWords=40；随后 save 追加 7200000 与 200 -> 明细 9300000/240，汇总 2100000+7200000=9300000，lastRead=end。
- **08 KEEP 决定**：偏好里存 `key\u0001keep` -> `hasKeepAliasDecision` 命中 KEEP -> 跳过自动合并；
  未知作者记录（500000）原样保留，新建「作者 甲」记录 3600000。
- **09 事务内失败**：DAO 替身在 `insertDetail` 抛异常 -> `AppDatabase.withTransaction` 逐表恢复并重抛；
  三表回到快照（空）、transactions=1、rollbacks=1、异常消息原样透出。

这 46 条期望都是**先手算再断言**（`harness/Main.kt` 的 `expect(...)`）：任何一条与实现行为不符，`gen-golden` 直接失败、
不产出 golden。所以 golden 不是「跑完抄输出」。

## 时区与不确定源

- 上游 `toDateString` / `durationByDate` / `boundsOnDate` 都走**系统默认时区**；为了让 golden 与环境无关，
  `harness/Main.kt` 的 `main` 首行把默认时区钉成 **UTC**（`TimeZone.setDefault`）。TS 侧用 `civil_from_days`
  纯算术换算 UTC 日期，不依赖 `Date`/locale。
- 上游 `ReadRecord.lastRead` 默认是 `System.currentTimeMillis()`：golden 里可观测的每一行 `lastRead` 都是显式值
  （07 场景 merge 期间写入的 `now` 会被随后的 `updateReadRecord` 覆盖成 `session.endTime`）；`gen-golden` 双跑
  逐字节一致（`stable=true`）是兜底证据。

## 复现

```bash
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-record-repository-progress-save/prepare.mjs --refs "$PWD/.tmp-work/refs"
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/read-record-repository-progress-save" --refs "$PWD/.tmp-work/refs" --json
node scripts/gate-harmony-slice.mjs --case read-record-repository-progress-save --refs "$PWD/.tmp-work/refs" --json
```

- `prepare.mjs` 干净检出即可自举（读 `<repo>/app` 的上游文件切片，写 `<refs>/m1/read-record-repository-progress-save/closure-min`）。
- `freeze.mjs` 把 `gen-golden` 产物冻结成 case 目录的 `golden.json`（提交物）。
- 热 refs 用 `harmony/.tmp-work/refs`（仓库根 `.refs` 只读、不要当写目标）。

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
89497267240207247e3d7928a1a8fc7c571872db088897faf08f571fef1d18c3  golden.json
```

闭包里的共享桩是**构建期副本**，唯一真身是 `cases/_shared-stubs/`（本 case 未扩展真身，只复制）：

| 共享桩 | sha256 |
|---|---|
| `cases/_shared-stubs/room/Annotations.kt` | `b18a7d63544dfc3bfaf9b61c3516b8f15e79196bc31295bc4acaf64979b8e341` |
| `cases/_shared-stubs/room/Runtime.kt` | `c546045ebae0f84e6136b50333064e815b2b81d3b960969b1daed40d58a4ea04` |
| `cases/_shared-stubs/coroutines/Flow.kt` | `40ee9996530275f7a44ddb697fbe2343d847019417205b19d4c63a7f56f649e6` |

## 证据边界：证明 / 不证明

**证明**：9 个场景下 save 方法族的可观测行为（会话表插入与幂等、跨日拆分的时长与字数归属、明细首末时间与累计、
汇总 readTime/lastRead、未知作者合并的三表迁移、KEEP 分支、事务回滚）在 JVM（上游真代码 + 边界桩）与 TS 镜像两侧
**逐项一致**——即「与本案桩语义一致」，fidelity 100%（46/46 项、9/9 场景、MISSING 0）。

**不证明**（逐条）：

1. Room / SQLite 的真实读写行为（SQL 方言、rowid 顺序、REPLACE 冲突、事务隔离、并发）；
2. Flow 的冷热、调度、`distinctUntilChanged`、datastore 持久化与迁移；
3. 非 UTC 时区、夏令时、跨时区设备的「本地日」切分；
4. 本切片未驱动的方法族：delete / repair / reassign / stats / 备份恢复（§覆盖/未驱动 已逐条点名）；
5. 并发写入、嵌套事务、进程崩溃时的持久化状态；
6. 产品侧（`harmony/entry`）接入：本切片只到 case 语料（数据面切片不写产品树，接入由 Lead 统一做）。
