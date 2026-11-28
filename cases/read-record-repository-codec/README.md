# case: read-record-repository-codec（阅读记录实体层，S 档切片 3/5）

> **先指出一处与任务书的差异**：上游 `data/entities/readRecord/*.kt` 9 个文件里**没有 JSON / Room 编解码**（无 TypeConverter、无 toJson/fromJson）。
> 可证据化的逻辑是 4 个纯逻辑单元 + 5 个数据类字段默认值。本条按实测内容做，不虚构「编解码」覆盖面。
> 意义不变：progress/stats 两条要用的 8 个实体**已真转写**，后续不再拿实体当 stub。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `data/entities/readRecord/` 整目录 **9 文件 / 201 行**（ReadRecord / Detail / Session / TimelineDay / RepairReport / HomeRecentBookRow / Identity / AliasDecision / TimeTotals） |
| 闭包 | 整目录原样复制，**无子集、无 source 裁剪**；唯一外部依赖 `androidx.room`（注解）用桩替代 |
| 边界桩 | `androidx.room`（`@Entity` / `@ColumnInfo` / `@PrimaryKey` 注解，编译期无运行时行为） |
| 场景 | **5 场景 / 30 项**：① Identity 规范化与身份键 8 项；② AliasDecision 编解码 9 项；③ TimeTotals 4 项；④ Session 指纹与归属 5 项；⑤ 数据类默认值 5 项 |
| 数字 | `pass=true counts={pass:7,warn:0,fail:0,skip:0}`；fidelity **100%（30/30，missing 0）**；adapt 残留 0；diff 漂移 0 |

## 覆盖 / 未覆盖（规则 1）

**覆盖**：
- `ReadRecordIdentity`：`normalize` 的 `Regex("[\\p{Z}\\s]+")` 折叠 + `trim`（含 NBSP U+00A0、表意空格 U+3000、混排空白串、纯空白）；`key` 的 `书名 + U+0000 + 作者`。
- `ReadRecordAliasDecision`：`encode`（key + U+0001 + 小写动作名）、`decode`（键前缀匹配 / 未知动作 / 键不匹配）、`removeForKey`（多行过滤空行与目标键）。
- `ReadRecordTimeTotals`：`legacy` 与 `total` 的 `coerceAtLeast(0)` 夹取。
- `ReadRecordSession`：`stableFingerprint`（7 段 U+0001 拼接）、`matchesBook`（副本/书名/作者三者全等）、`CONTINUOUS_READ_SESSION_GAP_MILLIS`。
- 5 个数据类的字段默认值（`ReadRecord` / `ReadRecordDetail` / `ReadRecordRepairReport` / `ReadRecordTimelineDay` / `HomeRecentBookRow`）。

**未覆盖（逐条）**：
1. Room 实体->表结构映射（`@Entity` / `@ColumnInfo` / `@PrimaryKey` 是平台层，鸿蒙端走 RDB 建表，不在本 case）
2. `ReadRecord.readTime` / `lastRead` 的时间推进逻辑（在仓库层，属 progress/stats 两条）
3. Kotlin 与 JS 正则方言差异：`\uFEFF` 等 JS `\s` 含而 Kotlin `\s` 不含的字符未纳入 oracle（样本已避开，不宣称等价）

**实体转写状态**：9 个实体已 1:1 落到产品侧（见 `ReadRecordEntities.ets`），progress/stats 不再需要实体 stub。

