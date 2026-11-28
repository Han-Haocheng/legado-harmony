# 本分支转换进度（结构覆盖口径）

树 sha：`harmony/ohos7 @ a656fcef6`｜工具：`apk2hap @ 32bf187`｜日期：2026-11-28｜状态：**实测（复算脚本重跑，rc=0）**｜口径：同名文件配对

## 结论

| 指标 | 值 |
|---|---|
| Android 侧（app + modules/book + baselineProfile，排除 test/generated） | **2,064 文件 / 400,266 行** |
| ArkTS 侧 | 647 个 `.ets` |
| 同名配对命中 | **350 文件 / 81,928 行** |
| **结构覆盖率** | **20.5% 行 / 17.0% 文件** |
| ArkTS 无同名 Kotlin 对应 | 297 个（46%，DI/页面/shim/改名） |

> **准入规则更新（工具 `68cf797` 起）**：15% 工程级硬停已取消，改为切片级 ROI（`autoLines ≥ setupCost` 且 `closureFiles ≤ 20`）。本页的 20.5% 只作背景分布，不是停止条件；切片准入实测见 `s-tier-roi-scan.md`。
>
> **这不是等价覆盖。** 等价覆盖只能由 golden + `verify-fidelity` 给出；`gate-matrix.md` 2026-11-28 实测 28 条切片 `pass=true` / `FAIL 0`（等价口径以此为准）。本页的 20.5% 不因该数字变动而变，两者必须分开引用，不得用 20.5% 推断"转对了"。
>
> **口径裁定（2026-11-28，Lead）**：本页早前写的「全仓只有 2 个切片达到 100%」是树 sha `5a12ab5c4` 时的读数，已被 `gate-matrix.md` 的等价口径取代（该页 2026-11-28 为 28/28）；两页冲突时等价口径以 `gate-matrix.md` 为准，本页的结构覆盖率数字继续有效。

## 分域（按 Android 行数）

| 域 | Android 行 | 已匹配行 | 覆盖率 | 备注 |
|---|---|---|---|---|
| `app/ui` | 214,010 | 38,574 | 18% | 最大面，L4 领域；模板只到页面骨架，不含组件内部 |
| `app/data` | 35,455 | 10,456 | 29% | 数据层 |
| `app/help` | 35,280 | 8,705 | 25% | 含规则/解析等胶水 |
| `app/feature` | 24,521 | 4,713 | 19% | 新 Feature 结构 |
| `app/model` | 18,595 | 6,343 | 34% | 运行时协调器 |
| `app/domain` | 15,345 | 2,802 | 18% | |
| `modules/book` | 13,980 | 88 | **1%** | 最大空洞：epub/TXT 解析几乎未动 |
| `app/utils` | 11,776 | 562 | 5% | |
| `app/lib` | 11,296 | 3,321 | 29% | 含 vendored（icu4j 等） |
| `app/service` | 9,870 | 5,580 | **57%** | 进度最好 |
| `other` | 2,428 | 0 | 0% | 未归类残留 |
| `app/base` / `app/core` / `app/di` / `app/api` | 2,381 / 1,212 / 995 / 924 | 0 | **0%** | **结构性**：宿主装配与兼容层，不按同名转；0% 不代表落后 |
| `app/constant` | 1,119 | 781 | 70% | |

## 方法（同名配对）

对每个 Android `.kt/.java` 取基名（去扩展名），若 `harmony/entry/src/main/ets` 下存在同名 `.ets` 即判"已转换"，按该 Android 文件行数计入覆盖。排除 `build/generated/test/androidTest/node_modules/oh_modules`。

**偏差方向（必须一起引用）**：

- **低估**：改名、合并、一个 `.ets` 承载多个 Kotlin 文件的情况不计。
- **高估**：同名但只转了一部分（例如某个 Store 只转了一半）仍全额计入。
- 因此本口径回答"**结构上有没有对应物**"，不回答"行为是否等价"。

## 复现

```bash
cd <legado>
bash harmony/docs/facts/conversion-progress.repro.sh
```

期望首行：`android=2064f/400266l matched=350f/81928l => 20.5% lines, 17.0% files`。

2026-11-28 实跑（@ `a656fcef6`，rc=0）与声明**无差异**，输出首两行：

```text
android=2064f/400266l matched=350f/81928l => 20.5% lines, 17.0% files
ets=647
```

相对 2026-11-23（@ `5a12ab5c4`）数字逐位未变（400,266 / 81,928 / 350 / 647），说明这段时间合入的产品改动没有新增同名配对文件。计数按工作区文件名集合统计：该提交上另有未提交改动，但 `.ets` 只改内容、不改文件名集合，不影响配对结果。

## 何时该更新

- 每批切片并入 `harmony/entry/src/main/ets` 之后重算一次。
- 工具侧若新增 `progress` 子命令，本页改为记录工具输出 + sha，不再手写脚本。

## 已知工具空档（建议提上游）

`apk2hap` 没有"已转换进度"命令：`assess-conversion` 算可转比例，`docs-metrics`/`ai-touch` 算工具自身证据量。建议加 `progress`：同名 + sha/人工映射表配对，输出 per-package matched/unmatched，并可挂 fidelity 结果列，让"结构覆盖"与"等价覆盖"并排。
