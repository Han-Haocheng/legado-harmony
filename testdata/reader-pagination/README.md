# reader-pagination — 分页器 golden 门禁

上游：`app/src/main/java/io/legado/app/feature/reader/core/layout/ReaderPaginator.kt`（1,075 行）
采用版：`harmony/entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets`（1,639 行）

> 这个 case 和别的 case 有一点不同：**跑的不是手抄的 TS 副本，而是从生产 `.ets` 生成的镜像**。
> 生成规则在 `mirror.mjs`，生成器 `gen-ts-mirror.mjs`，漂移检查 `check-drift.mjs`（门禁第一步）。

## 1. 目录

| 路径 | 作用 |
| --- | --- |
| `golden.json` | 上游 Kotlin 生成的期望值：16 场景 / 62 页，逐页记文本、元素数、页高、滚动高度 |
| `src/` | **golden 的出处**：上游 23 个 Kotlin 文件（layout/model/style）+ `Main.kt`（采集器），只作 provenance，不参与门禁 |
| `ts/` | **从生产 `.ets` 生成**的镜像（22 文件，规则见 `mirror.mjs`）；不要手改，改生产代码后重新生成 |
| `layout.json` | **布局输入锁**：所有影响分页的常量 + `signature`（见 §4） |
| `make-layout.mjs` | 生成/重算 `layout.json`（改夹具后必须跑它，否则 signature 对不上） |
| `replay.ts` | 重放 16 个场景，输出 `actual.json`（跑之前校验 layout signature） |
| `compare.mjs` | 逐页比对 golden 与 actual，输出 JSON 报告 |
| `check-drift.mjs` | 校验 `ts/` 与生产 `feature/reader/core/**` 逐字节一致（按生成规则归一） |
| `run-gate.mjs` | 一键门禁：漂移检查 → 重放 → 比对 → 打印 N/N |

## 2. 复跑

```bash
cd harmony/testdata/reader-pagination
node run-gate.mjs
```

期望输出：

```text
[1/3] 漂移检查（ts/ vs 生产 feature/reader/core）
DRIFT OK (22/22 文件与生产一致)
[2/3] 重放 16 个场景
[3/3] 与 golden 比对
READER-PAGINATION golden=unknown pages=62 pass=62 fail=0 scenarios=16/16 fidelity=100%
GREEN
```

## 3. 保真度（实测）

**62/62 页、16/16 场景、100%**。覆盖：中文基础、中文标点、英文单词换行、段间距、首行缩进、
居中对齐、双栏、字间距、空行块、恰好整页、以及 4 组压力场景（手机/平板/双栏/极小视口）
+ 多段大文本 + 密集标点。

当前是**精确相等**（0 容忍）。如果将来因为字形度量差异出现边界差，按
`harmony/docs/read-port-plan.md` §8.1 的口径记入 `knownDeviation`（同一 layout 输入下差异集合必须固定），
不许「整体放过」。

## 4. 布局输入锁（为什么有这个文件）

分页结果只对「固定的 layout 输入」有意义。上游用 `layoutGeneration` 标识这套输入
（字号/行距/段距/边距/视口/栏数/对齐/字间距）；输入一变，页数必然变。
所以本 case 把所有这类常量收进 `layout.json`，并用 `signature`（对所有字段做 canonical JSON 的 sha256）锁定：

- 改夹具 → `replay.ts` 启动即报 signature 不匹配并退出 2；
- 有意改动 → 跑 `node make-layout.mjs` 重算 signature，同时必须确认 golden 是否需要更新。

这条是 `pageestimate` 调研的副产品：如果 golden 不锁输入，「分页错了」和「输入变了」在红的时候分不清。

## 5. 漂移检查（为什么镜像也要门禁）

`ts/` 是生产的镜像，不是独立实现。若有人改了 `feature/reader/core/**` 却没重生成镜像，
门禁会拿旧代码去比 golden 并通过——这种「假绿」比红更危险。
所以 `check-drift.mjs` 是门禁第一步，且**只比较、不自动生成**：红了要人决定是重新生成镜像还是回退代码。

## 6. 边界

- 不含 `pageestimate`（已确认它消费分页结果、不产生分页结果，见 `harmony/docs/read-port-plan.md` §7-1）。
- 不含真实文本测量：block 的逐字宽度是**构造出来的确定性数字**（`layout.json` 的 `widthFormula`/uniform），
  所以这个 case 校验的是**分页算法**，不是 ArkUI 度量。度量差异由真机对比负责（B0 之外）。
- 不含图片块/富文本块（`<usehtml>`）场景，这两类在 B0 之后的批次里补。
