# case: book-source-repository（S 档切片，书源族 M1 第 3 优先序）

> **证据边界**：golden 由 **3 个上游真身**（BookSourceRepository.kt 216 行、BookSourceDao.kt 419 行、
> AppPattern.kt 76 行，逐字节照抄）+ **7 个本 case 边界桩**驱动。它证明「TS 转写与这些真身 + 这些桩的语义逐项一致」，
> **不等于**与原 Android 实现等价：真实 Room 的 @Query SQL、DatabaseView DDL、@Transaction 原子性、Flow 冷流与
> Dispatchers 调度、SourceHelp 的删除行为都在证据范围外。

## 范围

| 项 | 值 |
|---|---|
| 上游入口 | `app/src/main/java/io/legado/app/data/repository/BookSourceRepository.kt`（216 行 / 42 个方法） |
| 闭包口径 | `prepare.mjs` 自举的 `closure-min`：**14 个 .kt**（含 Main.kt）= 3 真身 + 7 边界桩 + 3 共享桩 + harness |
| 真身 | BookSourceRepository 216 行 + **BookSourceDao 419 行** + AppPattern 76 行 = **711 行 / 3 文件**（sha 逐个断言） |
| 闭包 root | 不缩根：真身按 `src/main/java/...` 原包路径落盘，桩补 `androidx/room`、`android/text`、`kotlinx/coroutines`、`io.legado.app.*` |
| 边界桩 | 7 个（BookSource / BookSourcePart / SourceHelp / StringHelpers / FlowExtras / TextUtils / BookSourceDaoStub） |
| 共享桩 | 3 个（`_shared-stubs/room/Annotations.kt`、`coroutines/Flow.kt`、`coroutines/Scheduler.kt`），只复制不改 |
| 场景 / 项 | **16 场景 / 73 项** |
| 转写产物 | `src/store.ts`（824 行：42 个仓储方法 + DAO 默认方法口径 + VIEW 投影 + 分组纯函数）、`src/replay.ts`（393 行） |
| 期望数字 | fidelity **100%（73/73 项、16/16 场景、MISSING 0）**；adapt 残留 **0**；diff 漂移全 0；`case --json` → `pass=true counts={pass:7,warn:0,fail:0,skip:0}`（2026-11-29 实测） |

### 为什么是「人写移植」而不是自动转写

`docs/facts/s-tier-roi-scan.md:39` 记 `BookSourceRepository.kt | 21 | 19 | 39 | 725`：工具口径闭包 **21 文件**，
超自动转写硬线（`closureFiles ≤ 20`），且 `s-tier-slice-loop.md` 步 3d 对本入口实测命中**三条硬闸**
（ratio **14.1**、manualExtractions **19**、手工清单含 `ReadBook: object … KoinComponent` / `RoomDatabase` / Room DAO）。

按步 3d 的处置：「命中 → **降级人写移植**或换入口，不写替身」。因此本 case：

1. **不**沿工具的 21 文件闭包转写（那里面是 SourceHelp → AppDatabase/ReadBook/AudioPlay/SourceConfig 的平台面）；
2. **只**收 3 个真身 + 最小边界桩，转写面由人写（`src/store.ts`），等价性由 golden 证明；
3. 差额（21 − 3 = 18 文件）在下面「转写面（重要）」逐条登记，**不计入本 case 的完成度**。

## 复现

```bash
cd harmony
export PATH="$HOME/.local/bin:$PATH"
export ARKTS_PORT_CASE_REFS="$PWD/.tmp-work/refs"

# 一条命令跑 7 个 stage（prepare → golden → freeze → replay → fidelity → adapt → diff）
apk2hap case --case cases/book-source-repository --json

# 分步
node cases/book-source-repository/prepare.mjs --refs "$PWD/.tmp-work/refs"
apk2hap gen-golden --lang jvm \
  --src "$PWD/.tmp-work/refs/m1/book-source-repository/closure-min" \
  --main "$PWD/.tmp-work/refs/m1/book-source-repository/closure-min/Main.kt" \
  --manual-extractions cases/book-source-repository/manual-extractions.json \
  --out out/case/book-source-repository/golden --json
node cases/book-source-repository/freeze.mjs
node --experimental-strip-types cases/book-source-repository/src/replay.ts > out/case/book-source-repository/actual.json
apk2hap verify-fidelity --golden cases/book-source-repository/golden.json \
  --actual out/case/book-source-repository/actual.json --json
apk2hap adapt-arkts --src cases/book-source-repository/src/store-only \
  --out out/case/book-source-repository/ets --ets --fail-on-residual
apk2hap diff-gate --before cases/book-source-repository/src/store-only \
  --after out/case/book-source-repository/ets --json
```

`prepare.mjs` 是 fail-closed 的：3 个真身任一 sha/行数漂移、入口方法面不是 42 个 `fun`、任一桩缺失，都 `exit 2`。
`freeze.mjs` 把本次 `gen-golden` 产物冻结成 case 目录下的 `golden.json`（提交物；`out/` 下只是当次输入）。

## golden 场景（16 场景 / 73 项）

| # | 场景 | 覆盖方法 | 项数 |
|---|---|---|---|
| 01 | Flow 转发面（6 个 flow*） | flowAll / flowEnabled / flowGroups / flowHomepageModules / flowExploreSources / flowExploreSourceParts | 7 |
| 02 | 单点读取 | getBookSource / getBookSourcePart / getBookSourceSync / has / getBookSourceAddBook | 8 |
| 03 | 列表投影 | getHasBookUrlPattern / getAllEnabledPart / getAllPart / getAllTextEnabledPart | 4 |
| 04 | **moveToEdge 置顶** | sortBy customOrder → `minOrder - size + index` | 3 |
| 05 | **moveToEdge 置底** | `maxOrder + 1 + index` | 2 |
| 06 | **topSources** | `minOrder - 1 - index` | 1 |
| 07 | **bottomSources** | `maxOrder + 1 + index` | 1 |
| 08 | 删除转发 | deleteSourceParts / deleteSource → SourceHelp（spy） | 4 |
| 09 | disableSource | 命中置 `enabled=false` 并 update；未命中无副作用 | 3 |
| 10 | moveSourceToTop / Bottom | 走 DAO 默认方法 moveToTop / moveToBottom，返回 `Int?` | 4 |
| 11 | 单条写面 | updateSources(vararg) / setEnabled(url) / updateGroups | 4 |
| 12 | 批量写面 | setEnabled(Boolean,List) / setExploreEnabled(Boolean,List) | 5 |
| 13 | 全表查询族 | getAll / Enabled / Disabled / Login / NoGroup / Explore 两档 / getByGroup / searchByGroup | 9 |
| 14 | 检索三口径 | getByGroup 子串 vs searchByGroup 逗号边界 vs search 四字段 | 5 |
| 15 | insert / delete | 单条入库、按主键删、按列表走 DAO 默认方法逐项删 | 4 |
| 16 | 分组字符串纯函数 | BookSourcePart.addGroup/removeGroup、BookSource.hasGroup/getDisPlayNameGroup/getInvalidGroupNames | 9 |

每条 `expect` 的期望值都是**手算常量**（笔算过程写在 `harness/Main.kt` 注释里），不是从实现里抄的；
手算错了 harness 直接抛，gen-golden 变红——所以 golden 记的是上游行为，不是 TS 转写行为的自证。

## 转写面（重要）

### A. 已转写（有本 golden 覆盖）

| 文件 | 转写范围 | 说明 |
|---|---|---|
| `BookSourceRepository.kt`（216 行真身） | **42/42 方法** | `src/store.ts` 的 `BookSourceRepository` 类逐方法对齐；差异只在实现形态：`Flow<T>`→同步数组、`suspend + withContext(Dispatchers.IO)`→同步方法、`vararg`→数组参数 |
| `BookSourceDao.kt`（419 行真身） | **默认方法 13 个** + 本切片触达的 @Query 抽象成员 29 个 | 默认方法（delete(List)/moveToTop/moveToBottom/enable(List)/enableExplore(List)/upOrder(List)/upOrder(Part)/upGroup(List)/dealGroups/allGroups/flowGroups…）在闭包内是上游字节，TS 侧必须逐字转写才可能过 golden；@Query 抽象成员由 `BookSourceDaoStub.kt`（内存实现）复刻 SQL 语义，TS 镜像同名语义 |
| `AppPattern.kt`（76 行真身） | 整文件 | 实际只消费 `splitGroupRegex`，但整文件自包含（纯 Regex），照抄比裁剪更安全 |
| `BookSource.kt` / `BookSourcePart.kt`（裁剪桩） | 字段面 + 6 个纯字符串方法 | addGroup/removeGroup/hasGroup/getInvalidGroupNames/getDisPlayNameGroup/hashCode/equals 逐字照抄 |

### B. 边界桩（替身，**不是**上游语义）

| 桩 | 为什么替身 | 替身可证范围 | 替身失效范围 |
|---|---|---|---|
| `help/source/SourceHelp.kt`（上游 175 行） | 删除书源要跑 `appDb.runInTransaction` + `cacheDao` + `SourceConfig` + `AppCacheManager` + `Coroutine` + `ReadBook/AudioPlay`，全是平台面 | 记录 deleteBookSourceParts / deleteBookSource 的**入参**，证明仓储层只转发、自己不动表 | 删除行为本身、事务原子性、缓存/SourceConfig 联动 |
| `data/entities/BookSource.kt`（裁剪） | 上游 334 行依赖 Parcelable / @Entity / GSON / 六个规则实体（SearchRule 等） | 本切片消费的字段名/类型/默认值/顺序 + 纯字符串方法 | rule* 六个规则字段、Converters、`equal(BookSource)`、`getCheckKeyword`、BaseSource 接口 |
| `data/entities/BookSourcePart.kt`（裁剪） | 上游依赖 `@DatabaseView` + `appDb` 全局单例 | 11 个字段 + 3 个纯方法 | `@DatabaseView` 的 DDL（改由 DAO 桩 `view()` 投影复刻）、`getBookSource()`、`toBookSource()` |
| `utils/StringHelpers.kt` | 上游 StringExtensions 整文件拖 android.icu.Collator / Uri / Editable | splitNotBlank ×2 **逐字照抄** | `cnCompare` **不是**逐字：上游 android.icu `ULocale.SIMPLIFIED_CHINESE`，替身走 `java.text.Collator(Locale.CHINA)`；本 case 分组全为小写 ASCII，二者与码点序一致；**中文/混合大小写分组序不在证据内** |
| `text/TextUtils.kt` | `android.text.TextUtils.join` | 与 Android 实现同语义（delimiter + String.valueOf 逐项） | `TextUtils` 其余成员 |
| `kotlinx/FlowExtras.kt` | 共享共享桩没有 `flowOn` | `flowOn` 折算恒等（单线程转写面没有调度语义） | 真实调度 |
| `dao/BookSourceDaoStub.kt`（362 行） | Room 生成 SQL 的那一层 | 见下面「SQL 复刻口径」 | 真实 SQLite：索引、NULL 排序、LIKE 的 ICU 折叠、视图 DDL |

### C. 未覆盖清单（工具口径 21 文件闭包里被裁掉的 18 个，**不计入完成度**）

按 ROI 页的闭包口径，被裁掉的 18 个文件分四族，逐条说明为什么不在本切片：

1. **平台/全局单例族**：`data/AppDatabase.kt`、`data/appDb`（全局 val）、`help/AppCacheManager.kt`、`help/config/SourceConfig.kt`、
   `help/coroutine/Coroutine.kt` —— 要 Android Context / 数据库单例 / 协程作用域才能跑，属 3d 硬闸点名对象。
2. **运行态协调器族**：`model/ReadBook.kt`（`object … CoroutineScope by MainScope(), KoinComponent`）、`model/AudioPlay.kt`
   —— 3d 硬闸点名的 `object` 单例，只为类型引用被拖进闭包；其**行为**不在书源仓储的调用面里。
3. **规则实体族**：`data/entities/rule/{SearchRule,ExploreRule,BookInfoRule,TocRule,ContentRule,ReviewRule}.kt` 及其
   `utils/GSON` 序列化链 —— 属规则解析/序列化面，不属于仓储转发面；`BookSource` 裁剪版已删掉 rule* 字段。
4. **Android 平台 fabric**：`androidx.room` 运行期、`android.text.TextUtils` 真身、`kotlinx.parcelize`、`android.os.Parcelable`
   —— 由共享桩注释替身 + 本 case 桩承接。

另：下列**行为**没有本 golden 覆盖，不得用本 case 宣称：

- 真实 Room `@Query` 的 SQL 执行结果（`LIKE` 的 ICU 折叠、`order by` 无 tiebreak 时的行序、空表 `min()/max()` 返回 NULL→Int 的映射）；
- `@Transaction` 方法（delete(List) / moveToTop / upOrder(List) / upGroup(List) 等 13 个默认方法）的**原子性**；
- Flow 的冷流/背压/取消语义，`Dispatchers.IO` 的真实调度与线程切换；
- `SourceHelp` 的删除行为（含级联清缓存、SourceConfig 清理）；
- `BookSource` 的 Parcelable/GSON 往返、规则字段、`getCheckKeyword`；
- `book_sources_part` 视图的 DDL、索引、`hasLoginUrl/hasExploreUrl` 的 SQL 计算（本切片由桩 `view()` 复刻，口径见下）；
- 重复 `customOrder` 的行序（Kotlin `sortedBy` 稳定 / SQLite 未定义，二者不同源）；
- 多元素分组的 HashSet 迭代序只覆盖了 `{comic,novel}` 一组（桶 12/14，容量 16），未做随机对照。

### D. SQL 复刻口径（BookSourceDaoStub.kt 与 TS 镜像）

| 口径 | 上游 | 桩 |
|---|---|---|
| 行序 | `order by customOrder asc` | 稳定排序 by customOrder（平序保留插入序） |
| LIKE | SQLite 对 ASCII 大小写不敏感 | `asciiLower` 后 `includes`；非 ASCII 精确匹配 |
| `allLogin` | `loginUrl is not null and loginUrl != ''`（**不 trim**） | 同口径（与 view 的 `trim(loginUrl) <> ''` **两个口径**，场景 13 专门钉住这点） |
| 视图投影 | `hasLoginUrl = (loginUrl is not null and trim(loginUrl) <> '')` | `view()` 逐字段复刻 |
| 空表聚合 | `select min/max(customOrder)` 返回 NULL | 返回 0（**证据范围外**） |
| `select distinct` | 无 ORDER BY | 首次出现序 |

## 与既有 case 的边界（不重复计完成度）

- `ls cases/ | grep -i source` 在本切片开工时**为空**：仓库里没有 book-source 相关 case，本 case 是新增。
- 与 `book-group-repository`（BookGroupRepository / BookGroupDao 默认方法）、`rss-repository`（RSS 源）**无重叠**：
  三者分别对应 BookSource / BookGroup / RssSource 三个实体族，**不共享任何方法块**。
- 与 `book-source-repository` 同实体的后续切片（如书源规则解析、书源导入导出、SourceHelp 删除链）必须：
  ① 在 README 显式列出本 case 已覆盖的方法块并声明不重复计数；② 不把本 case 的 DAO 默认方法口径再算一次。
- 本 case 覆盖的 `BookSourceDao` 默认方法（13 个）若将来单开 `book-source-dao` 切片，**完成度只在一处计**，
  另一处只能引用本 case 的 golden，不得重复宣称「已覆盖」。

## sha256 / 规模

| 物 | 规模 | sha256 |
|---|---|---|
| 上游 `BookSourceRepository.kt` | 216 行 | `f548bc771569df73ee8c07a5776809f78c015bedd0958c009b9aef74da62375f` |
| 上游 `BookSourceDao.kt` | 419 行 | `64220baeb3ddffef412f514ffc15187b4a538863bc7855dea4b074f9ac98a9c9` |
| 上游 `AppPattern.kt` | 76 行 | `71feafedd85c06c25ab8f879d7bd4277109185ee2b8862e9dd4096383ebb28e1` |
| `golden.json` | **4790 字节** | `d3d2f8a49cabba003e66d873192576146bc1869796fcde0c4ef097ed0051b664` |
| `harness/Main.kt` | 437 行 | `4e34c339e01ee4716ca619c44947eff59ece3cfd311358e1e987af4c39696566` |
| `src/store.ts`（转写面） | 824 行 | `9a4526cb2e9388fd6b3ad59b8a5c61af0b7c67ba1993bf16070386b5187e9e5a` |
| `src/replay.ts` | 393 行 | `96947b0fef066a8224f6f31fdf0fb6d868cde207c24293164d8e9ced2e1eee49` |

## 偏差登记（需证据页代理并入 `docs/known-deviations.md`）

本切片写域不含 `docs/`，下列偏差**待登记**（按三层 spec §5 分类）：

- **C 类（平台替身）**：`SourceHelp` spy、`android.text.TextUtils`、`Flow`/`Dispatchers` 共享替身、Room 注解声明替身。
  替身可证/失效范围见上面 B 表。
- **B 类（照抄上游行为）**：`allLogin` 不 trim 而 view 的 hasLoginUrl trim —— 两个口径并存是上游现状，本 case 照抄并用
  场景 13 钉住，不做「修正」。
- **A 类（不复制上游 bug）**：无。

## 未做

- 产品接入（`harmony/entry` 新文件与装配）：不在本切片写域，由 Lead 另派。
- `reachability-probe` / hvigor / 真机点检：批次验证口径下由 Lead 在批次末统一执行；本 case 只承诺
  golden + fidelity 自验与 7 个 stage 的 `case --json` 结论。
