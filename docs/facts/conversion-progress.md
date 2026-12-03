# 本分支转换进度（结构覆盖口径）

代码快照：`7278136`（`origin/main`，本页分支 `feat/facts-progress` 的 base；读数时刻 2026-12-03 14:35 +08:00）；上游 Android 侧按 `UPSTREAM.lock` 的 pin commit `2e2c63c` 直接读 git 对象｜工具：`apk2hap @ 32bf187`｜日期：2026-12-03（Asia/Shanghai）｜状态：**实测（`bash docs/facts/conversion-progress.repro.sh` rc=0、耗时 0.20 s：2,064/400,266、1075 `.ets`、715/137,898 → 34.5%/34.6%）**｜口径：同名文件配对。较上一版 34.1%/34.4%（@ `42ecb99`，1060 `.ets`、709/136,379）**上升**：PR #66（朗读胶囊样式数据面 + 胶囊屏，`CastCapsuleStyle` 93 行、`CastCapsuleStyleStore` 181、`CastCapsuleGeometry` 131、`CastCapsuleStyleScreen` 776）与 PR #69（`ui/common` 组件包，`AppIcons` 218、`ColorUtils` 120）新增 6 个上游同名对应物、+1,519 行，落在 `app/ui` 50,548 → 51,542、`app/feature` 4,604 → 4,828、`app/help` 11,121 → 11,302、`app/utils` 1,784 → 1,904；`app/data`（34,089）、`app/model`（9,220）、`app/domain`（13,794）、`app/service`（6,336）、`app/lib`（3,877）、`modules/book`（191）未变——**是新增产品文件带来的读数变化，不是口径变化，也不代表等价**

## 结论

| 指标 | 值 |
|---|---|
| Android 侧（app + modules/book + baselineProfile，排除 test/generated） | **2,064 文件 / 400,266 行** |
| ArkTS 侧 | 1075 个 `.ets`（脚本只扫工作树；HEAD 树同为 1075） |
| 同名配对命中 | **715 文件 / 137,898 行** |
| **结构覆盖率** | **34.5% 行 / 34.6% 文件** |
| ArkTS 无同名 Kotlin 对应 | 360 个（33%，DI/页面/shim/改名） |

> **准入规则更新（工具 `68cf797` 起）**：15% 工程级硬停已取消，改为切片级 ROI（`autoLines ≥ setupCost` 且 `closureFiles ≤ 20`）。本页的 34.5% 只作背景分布，不是停止条件；切片准入实测见 `s-tier-roi-scan.md`。
>
> **这不是等价覆盖。** 等价覆盖只能由 golden + `verify-fidelity` 给出；`gate-matrix.md` 2026-11-28 实测 28 条切片 `pass=true` / `FAIL 0`（等价口径以此为准）。本页的 34.5% 不因该数字变动而变，两者必须分开引用，不得用 34.5% 推断"转对了"。
>
> **口径裁定（2026-11-28，Lead）**：本页早前写的「全仓只有 2 个切片达到 100%」是树 sha `5a12ab5c4` 时的读数，已被 `gate-matrix.md` 的等价口径取代（该页 2026-11-28 为 28/28）；两页冲突时等价口径以 `gate-matrix.md` 为准，本页的结构覆盖率数字继续有效。

## 三层缺口：待复刻 vs 待重设计（2026-12-03 重算 @ `5e2ba1b`）

口径（写死在本节引用的脚本里，页内只引用、不复述判定）：上游 = `app/src` + `modules/book/src` + `modules/rhino/src`，
按 `UPSTREAM.lock` 的 pin commit `2e2c63c` 读 git 对象，排除 `build/generated/test/androidTest/node_modules/oh_modules`；
`app/**/data/**` 归**数据层**；`app/**/ui/**` 里除 `*ViewModel`/`*Controller`/`*Contract` 之外的文件归**视图+渲染**
（2026-12-02 裁定：渲染核心整体归前端面，故不单列）；其余（app 非 data 非 ui、ui 里的控制类、`modules/book`、`modules/rhino`）归**逻辑层**。
「已同名对应」= `entry/src/main/ets` 下存在同名 `.ets`，**按该上游文件的行数**计入分子（与本节上方的配对口径同一个）。
读数时刻 2026-12-03 20:31 +08:00｜复算命令 `bash docs/facts/conversion-gaps.repro.sh`（rc=0、0.20 s）。

| 层 | 上游（分母） | 已同名对应（分子） | 剩余 | 计入「翻译完成度」 |
|---|---|---|---|---|
| 逻辑层 | 1,173 文件 / 203,836 行 | 346 / 58,102 | **827 / 145,734** | ✅ |
| 数据层 | 281 文件 / 35,455 行 | 264 / 34,089 | **17 / 1,366** | ✅ |
| **待复刻合计** | | | **844 文件 / 147,100 行** | ✅ |
| 视图+渲染（待重设计） | 639 文件 / 163,464 行 | 105 / 45,707 | 534 / 117,757（仅参考，不作分母） | ❌ 另列「待重设计」 |

- **视图+渲染不是翻译对象**（2026-11-28 定：只有数据层和逻辑层要复刻；2026-12-02 裁定渲染核心整体归前端面）。它按
  「功能点清单 + 真机可点」验收，不产 golden、不按行数算（`arkts-three-layer-spec.md` §1 第二层 / §3，
  `PIPELINE.md`「视图侧不走本流水线」）。表里 534 / 117,757 只是同名配对的**参考读数**，不是「待重设计」的完成度。
- **「翻译完成度」这一指标只统计逻辑层 + 数据层**：当前待复刻 **844 文件 / 147,100 行**。
- **视图+渲染单列「待重设计」**，按功能点 / 目的地计：**27/85 目的地可点**是 2026-11-30 的手工盘点，本批**没有可复算的生成脚本**，
  原值保留并标「未复核」；上表那一行是文件/行参考读数，**不能替代目的地计数**，也不能换算成行数（`arkts-three-layer-spec.md` §3 明文）。
- **两个数不许相加。**「待复刻 844 / 147,100」与「参考 534 / 117,757」是两种不同工序的余量，相加得出的任何
  「总完成度」都是错的；本页上方 34.5% / 34.6% 是**含视图+渲染**的全仓同名配对结构覆盖率，同样不是翻译完成度。
- 与页首读数**不同源、不可相减归因**：本节范围是 `app` + `modules/book` + `modules/rhino`（2,093 文件 / 402,755 行），页首 `repro.sh` 是
  `app` + `modules/book` + `baselineProfile`（2,064 文件 / 400,266 行）；两处「已同名对应」恰好同为 **715 / 137,898**
  （`modules/rhino` 31 文件 / 2,699 行、`baselineProfile` 2 文件 / 210 行**均无同名对应物**，两处差的 29 文件 / 2,489 行就是这一进一出），但**分母不同**，两处百分比不可互减。
- **与 2026-11-30 旧表不可比、不相减**：旧表（逻辑 953/160,790、数据 282/35,573、视图 753/185,939，待复刻 1,009/151,173）当时的取数口径没写死
  （`ui/**` 里的控制类算哪层、是否含 `modules/rhino`、读工作副本还是 pin 对象都不明确），本轮把规则写死并落脚本，两版文件集合不同，
  **不做逐项差值归因**；本批只报上表这一个读数。旧读数里可单独看的一项：**数据层同名对应 105/10,456 → 264/34,089**（2026-11-30 起的数据层批量并入），
  逻辑层 121/34,734 → 346/58,102、视图 114/34,346 → 105/45,707 的增减则同时受「控制类改判层」影响，同样不归因。

## 分域（按 Android 行数；2026-12-03 重算 @ `7278136`）

> 2026-12-03 14:35 重算（@ `7278136`，数字取自工作树磁盘，`repro.sh` rc=0、0.20 s）：Android 行数不变（pin `2e2c63c` 同一分母），「已匹配行」按 1075 个 `.ets` 的同名集合重算。相对上一版（2026-12-03 @ `42ecb99`：709 文件 / 136,379 行、1060 `.ets`）本轮 **+6 文件 / +1,519 行**，落在 `app/ui`（50,548 → 51,542）、`app/feature`（4,604 → 4,828）、`app/help`（11,121 → 11,302）、`app/utils`（1,784 → 1,904）——即 PR #66 的 4 个胶囊样式文件（`CastCapsuleStyle` 93 行、`CastCapsuleStyleStore` 181 行、`CastCapsuleGeometry` 131 行、`CastCapsuleStyleScreen` 776 行）与 PR #69 的 2 个 `ui/common` 文件（`AppIcons` 218 行、`ColorUtils` 120 行）；`app/data`（34,089）、`app/model`（9,220）、`app/domain`（13,794）、`app/service`（6,336）、`app/lib`（3,877）、`modules/book`（191）六项未变（本轮新增的 15 个 `.ets` 里另有 9 个在上游无同名对应物：`CastCapsuleImageCache` 与 `ui/common` 的 `AppToast`/`index`/`AppBar`/`PageScaffold`/`ColorRow`/`SliderRow`/`SwitchRow`/`HosIcon`）；逐域数字以本节表为准；**同名配对只证「有对应物」**，不证等价。

| 域 | Android 行 | 已匹配行 | 覆盖率 | 备注 |
|---|---|---|---|---|
| `app/ui` | 214,010 | 51,542 | **24%** | 最大面，L4 领域；模板只到页面骨架，不含组件内部 |
| `app/data` | 35,455 | 34,089 | 96% | 数据层（2026-11-30 同名文件大批并入） |
| `app/help` | 35,280 | 11,302 | **32%** | 含规则/解析等胶水 |
| `app/feature` | 24,521 | 4,828 | 20% | 新 Feature 结构 |
| `app/model` | 18,595 | 9,220 | **50%** | 运行时协调器 |
| `app/domain` | 15,345 | 13,794 | 90% | 同名面基本铺满（等价另证） |
| `modules/book` | 13,980 | 191 | **1%** | 最大空洞：epub/TXT 解析几乎未动 |
| `app/utils` | 11,776 | 1,904 | 16% | |
| `app/lib` | 11,296 | 3,877 | 34% | 含 vendored（icu4j 等） |
| `app/service` | 9,870 | 6,336 | **64%** | 进度最好 |
| `other` | 2,428 | 0 | 0% | 未归类残留 |
| `app/base` / `app/core` / `app/di` / `app/api` | 2,381 / 1,212 / 995 / 924 | 0 | **0%** | **结构性**：宿主装配与兼容层，不按同名转；0% 不代表落后 |
| `app/constant` | 1,119 | 800 | 71% | |

## 方法（同名配对）

对每个 Android `.kt/.java`（取自 `UPSTREAM.lock` pin commit 的 `app/src`、`modules/book/src`、`baselineProfile/src`）取基名（去扩展名），若 `entry/src/main/ets` 下存在同名 `.ets` 即判"已转换"，按该 Android 文件行数计入覆盖。排除 `build/generated/test/androidTest/node_modules/oh_modules`（含 `comic`/`testComic` 等 flavor 的测设目录）。

**偏差方向（必须一起引用）**：

- **低估**：改名、合并、一个 `.ets` 承载多个 Kotlin 文件的情况不计。
- **高估**：同名但只转了一部分（例如某个 Store 只转了一半）仍全额计入。
- 因此本口径回答"**结构上有没有对应物**"，不回答"行为是否等价"。

## 复现

```bash
cd <legado-harmony-仓根>
bash docs/facts/conversion-progress.repro.sh
```

期望首行：`android=2064f/400266l matched=715f/137898l => 34.5% lines, 34.6% files`。

2026-12-03 14:35 实跑（@ `7278136`，rc=0、0.20 s）与声明**无差异**，输出首两行：

```text
android=2064f/400266l matched=715f/137898l => 34.5% lines, 34.6% files
ets=1075
```

相对上一版 2026-12-03（@ `42ecb99`，709/136,379、34.1%/34.4%、1060 `.ets`）：配对 +6 文件 / +1,519 行，`.ets` 1,060 → 1,075，覆盖率 34.1% → 34.5% / 34.4% → 34.6%；新增同名对应物逐文件为 `CastCapsuleStyle` 93、`CastCapsuleStyleStore` 181、`CastCapsuleGeometry` 131、`CastCapsuleStyleScreen` 776（PR #66）与 `AppIcons` 218、`ColorUtils` 120（PR #69）。历史读数（原样保留，未重算）：2026-12-03 @ `93ebda8` = 690/128,630、32.1%/33.4%、1037 `.ets`；2026-12-01 @ `d68463d` = 669/120,265、30.0%/32.4%、1010 `.ets`；2026-11-30 @ `b95911a0` = 662/116,560、29.1%/32.1%、1000 `.ets`；2026-11-29 @ `45ce03c3b` = 353/82,915、20.7%/17.1%、664 `.ets`；2026-11-28 @ `a656fcef6` = 20.5%/17.0%。**Android 侧分母 2,064 文件 / 400,266 行未变**——脚本改按 `UPSTREAM.lock` 的 pin commit 读 git 对象，与 2026-11-29 口径同源（仓内不再有 `app/`）。

## 何时该更新

- 每批切片并入 `entry/src/main/ets` 之后重算一次。
- 工具侧若新增 `progress` 子命令，本页改为记录工具输出 + sha，不再手写脚本。

## 已知工具空档（建议提上游）

`apk2hap` 没有"已转换进度"命令：`assess-conversion` 算可转比例，`docs-metrics`/`ai-touch` 算工具自身证据量。建议加 `progress`：同名 + sha/人工映射表配对，输出 per-package matched/unmatched，并可挂 fidelity 结果列，让"结构覆盖"与"等价覆盖"并排。
