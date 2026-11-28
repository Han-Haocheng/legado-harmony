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

**实体转写状态**：9 个实体已 1:1 落到产品侧，progress/stats 不再需要实体 stub。

## 三条切片的实际覆盖面（一句话清单，防误读）

- `read-settings-repository-writes`：97 个 `setXxx` 的「键 -> 写入值」绑定（含 16 个 `coerceIn` 夹取、`setPageKeys` 批量写、`setClickAction` 动态键、`setStyleSelect` 分流）。
- `read-settings-repository-defaults-a` / `-b`：117 字段默认值表 + 空库读路径（a）／`toGatewayPrefMap` 117 项键映射与回灌往返 + `showBrightnessView`/`brightnessVwPos` 遗留回退 + `comicStyleSelect`/`ReadMenuBlurStyle.Solid` 依赖默认（b）。
- `read-record-repository-codec`：**4 个纯逻辑单元**（`ReadRecordIdentity` 规范化与身份键、`ReadRecordAliasDecision` 编解码、`ReadRecordTimeTotals` 夹取合计、`ReadRecordSession` 指纹与归属）+ **5 个数据类字段默认值**（ReadRecord / ReadRecordDetail / ReadRecordRepairReport / ReadRecordTimelineDay / HomeRecentBookRow）。
- **未覆盖且容易误读的一条**：readRecord 的 TypeConverter / JSON 编解码在上游**根本不存在**，本批三条都没有覆盖它，也不能被描述成「已覆盖编解码」。

## 桩边界（回答「桩了什么、为什么无行为影响」）

- 桩：`androidx.room` 的 `@Entity` / `@ColumnInfo` / `@PrimaryKey`。
- 为什么无行为影响：这三个注解只被 Room 的注解处理器读取，用于生成 DAO 实现与建表 DDL；运行时对数据类实例没有任何行为（无拦截、无字段改写）。本 case 的 golden 只观察 4 个纯逻辑单元与 5 个数据类的**字段默认值**，不触及任何表读写，因此桩不会替上游「决定」任何语义。
## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
cd /mnt/d/Project/legado-with-MD3/harmony
node cases/read-record-repository-codec/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/read-record-repository-codec" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json
node harmony/scripts/gate-harmony-slice.mjs --case read-record-repository-codec --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

## 证据边界

- golden 由 **JVM + 边界桩**产出：`androidx.room` 注解桩（`@Entity`/`@ColumnInfo`/`@PrimaryKey`）编译期生效、运行时无行为；9 个 readRecord 实体本身是上游真文件。
- **证明**：4 个纯逻辑单元（Identity 规范化、AliasDecision 编解码、TimeTotals 夹取、Session 指纹）与 5 个数据类字段默认值，在 TS 与 JVM 两侧逐项一致（fidelity 100%（30/30 项、5/5 场景、missing 0））——只证明「与本案桩语义一致」。
- **不证明**：Room 实体→表结构映射、`readTime`/`lastRead` 时间推进、Kotlin 与 JS 正则方言差异（见「未覆盖」1–3）；也不证明与原 Android 运行时整体等价。

## 固定产物（sha256）

`golden.json` 是提交物，哈希由文件真实内容重算（`sha256sum cases/<id>/golden.json`）：

```text
e5897bddf225ad7b888f7d5304b9955cd33575a0ab187f60968566750950873a  golden.json
```


