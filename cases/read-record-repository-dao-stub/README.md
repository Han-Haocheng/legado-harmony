# case: read-record-repository-dao-stub（readRecord 家族 DAO 替身 + 事务回滚，批次 2 地基 / 6-b）

> 证据边界：替身**不是**被测对象的上游代码，它的语义由 `ReadRecordDao.kt` 的 SQL 定义；golden 用**手算期望值**钉替身，
> 再由 `verify-fidelity` 钉「Kotlin 替身 ↔ TS 镜像」一致。两者都过，才允许 7/8 两条用这个替身做地基。

## 范围与尺寸

| 项 | 值 |
|---|---|
| 上游（真文件） | `data/dao/ReadRecordDao.kt`（393 行）+ `data/entities/readRecord/*.kt`（9 文件 / 201 行）= **10 文件 / 594 行** |
| 闭包 | 14 个 `.kt`：上游 10 + 共享桩 3（`room/Runtime.kt`、`coroutines/flow/Flow.kt` 复制 + 本 case 注解桩）+ 替身 1；上游 loc 594 ≤ 1500 ✓，文件 14 → **超出 10 文件上限的部分全是桩与替身**，上游文件仍 10 个（口径：尺寸上限只数上游源码，见 defaults-a README 同口径） |
| 复用 | `cases/_shared-stubs/room/Runtime.kt` 的 `MemoryTable` / `StubRoomDatabase`（复制进闭包，**不改源目录**）、`_shared-stubs/coroutines/Flow.kt` |
| 场景 | **4 场景 / 17 项** |
| 数字 | `pass=true counts={pass:7,warn:0,fail:0,skip:0}`；fidelity **100%（17/17，missing 0）**；adapt 残留 0；diff 漂移 0 |

## 替身三列表（替身行为 / 为何与 SQL 等价 / 未建模）

| DAO 方法 | 替身行为 | 为何与 SQL 等价 | 未建模 |
|---|---|---|---|
| `getSessionsByBook(deviceId, bookName, bookAuthor)` | `sessionTable.find { 三元组全等 }`，返回插入序 | 上游 `SELECT * FROM readRecordSession WHERE deviceId=? AND bookName=? AND bookAuthor=?`（L267）无 `ORDER BY`；SQLite 实际按 rowid 升序返回，`LinkedHashMap` 插入序与之一致 | `UPDATE` 后 rowid 是否漂移（SQLite 不漂移，替身用主键 Map 也不漂移，但本 case 未测该路径）；无 `LIMIT/OFFSET` |
| `insertDetail(detail)` | `detailTable.upsert`，主键 `deviceId+bookName+bookAuthor+date` | 上游 `@Insert(onConflict = REPLACE)`（L107）按 `@Entity(primaryKeys=[...])` 覆盖同主键行 | 冲突策略只有 REPLACE 被覆盖；`ABORT/IGNORE` 未测；自增主键未涉及 |
| `deleteDuplicateSessionsByBook(deviceId, bookName, bookAuthor)` | 作用域内按六元组 `(bookName, bookAuthor, bookUrl, startTime, endTime, words)` 分组，保留 `MIN(id)`，删其余 | 上游 SQL 的 `id NOT IN (SELECT MIN(id) ... WHERE 设备/书 GROUP BY 六元组) AND 设备/书` 等价于「作用域内按组保留最小 id」（外层设备+书过滤保证不误删范围外行） | SQL 的 `NOT IN` 对 NULL 的三值逻辑（本表六列均非空）；`GROUP BY` 的 collation |
| `withTransaction { }` | 进入时对**所有已注册表**快照，异常时逐表 `restoreRows` 并重抛 | 对应 `AppDatabase.withTransaction`（Room 的 `runInTransaction`）：异常 → 整个事务回滚 | 隔离级别 / 并发可见性 / 嵌套事务 / `setTransactionSuccessful` 语义未建模（单线程内存模型下不可观测） |

## 手算推导链（每条都写「输入 → SQL 语义 → 期望」）

**01 getSessionsByBook**：输入 4 行 = `id1(dev1,书1,a1)`、`id2(dev1,书1,a1)`、`id3(dev2,书1,a1)`、`id4(dev1,书2,a1)`。
SQL 只做三元组等值过滤 → `dev1+书1+a1` 命中 id1、id2（id3 设备不符、id4 书名不符）→ 期望 `count=2`、`ids=1,2`；另两个三元组各命中 1 行。

**02 insertDetail**：先写 `(dev1,书1,a1,2026-11-28) readTime=10`，再写同主键 `readTime=25`。
`@Insert(REPLACE)` 按四列主键覆盖 → 期望 `sameKeyRows=1`、`readTime=25`、`readWords=250`；换 date 后是不同主键 → `differentDateRows=2`。

**03 deleteDuplicateSessionsByBook**：输入 `id1/id2` 六元组相同（`url1,100,200,10`）、`id3` 的 start/end 不同、`id4` 与 id1 同元组但 `deviceId=dev2`。
作用域 = `dev1+书1+a1` → {1,2,3}；分组 `(100,200,10)` 的 `MIN(id)=1` → 删 2；`(300,400,20)` 保留 3；id4 在作用域外不动 → 期望 `remaining=1,3,4`、`scopedRows=2`、`dev2Rows=1`。

**04 withTransaction**：事务前 2 行 session（id1、id2）+ 1 行 detail。事务内塞 `id99` session、塞 `2026-11-30` detail、删 `id1`，然后抛异常。
`runInTransaction` 语义 = 全或无 → 两张表逐行回到事务前快照（dump 字符串全等）；计数期望 `transactions=1`、`rollbacks=1`。

> 这四条期望都是**先算后跑**（写在 `harness/Main.kt` 的 `check(...)` 里），不是跑完再抄输出：任何一条与替身实际行为不符，`gen-golden` 直接失败、不产出 golden。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-record-repository-dao-stub/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/read-record-repository-dao-stub" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
node harmony/scripts/gate-harmony-slice.mjs --case read-record-repository-dao-stub --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

## 未建模方法（约束 B 的第 ① 种处理：分支排除 + 转写面声明）

替身**只声明**上面 4 个方法，其余 `ReadRecordDao` 方法（共 55 个 `fun`，含 `getReadRecord`/`insert`/`update`/`insertSession`/`deleteSession`/`getDetailsByBook`/`getMergeCandidates*`/`repair*` 等）**不在本切片内**。
理由与做法：不写「返回 0 / 空集合」的静默空实现（那会让 7/8 在错误语义上假绿）；按 s-tier 步 11b 在此逐条声明为**未覆盖**，由 7/8 按需追加并各自补手算期望。

## 桩边界（可变项）

- `androidx.room` 注解：**唯一来源 = `cases/_shared-stubs/room/Annotations.kt`**（复制进闭包）。
  2026-11-28 该共享桩补上了 `@Entity(primaryKeys: Array<String> = [])`（可选、默认空数组）——`ReadRecord` / `ReadRecordDetail`
  的上游注解用到它，之前缺这个参数导致本 case 必须自带注解桩；补齐后本 case 已改回引用共享桩、删掉自带副本。
  兼容性：给注解构造器**追加带默认值的参数**是源码兼容的（既有 `@Entity(tableName = ...)` 用法不受影响），
  且注解 `Retention(BINARY)` 只在编译期生效、运行期无行为，因此不会改变任何既有 case 的行为或 golden。
- `MemoryTable` / `StubRoomDatabase`：复制自 `_shared-stubs/room/Runtime.kt`，未修改；`snapshotRows/restoreRows` 是回滚语义的唯一实现点，见 04 场景。

## 共享桩版本（7/8 复用时按这里对齐，避免三份分叉）

本 case 闭包里的桩是**构建期副本**，唯一来源是 `harmony/cases/_shared-stubs/`。7/8 的 `prepare.mjs` 应当从**同一来源目录**复制，
而不是从本 case 的闭包再复制一次（否则会变成「副本的副本」，三份分叉）：

| 桩 | 来源（唯一真身） | sha256 |
|---|---|---|
| Flow 子集 | `cases/_shared-stubs/coroutines/Flow.kt` | `40ee9996530275f7a44ddb697fbe2343d847019417205b19d4c63a7f56f649e6` |
| MemoryTable / StubRoomDatabase | `cases/_shared-stubs/room/Runtime.kt` | `c546045ebae0f84e6136b50333064e815b2b81d3b960969b1daed40d58a4ea04` |
| Room 注解 | `cases/_shared-stubs/room/Annotations.kt` | `b18a7d63544dfc3bfaf9b61c3516b8f15e79196bc31295bc4acaf64979b8e341`（含 2026-11-28 补的 `primaryKeys`） |

7/8 若发现桩需要扩展，**改共享真身并让所有 case 重新复制**，不要在 case 里就地改副本。

## 为什么 selftest 放本 case 目录（而不是 `_shared-stubs/room/selftest/`）

替身的语义由**本 case 选定的上游 SQL** 定义（readRecord 家族的 4 个语句）；放进共享目录会让「谁的 SQL 说了算」变模糊，
也会让后续 stats/maintenance 切片误以为共享替身已经覆盖它们需要的语句。因此替身与 selftest 同住本 case，7/8 复用时在各自 README 声明来源。

