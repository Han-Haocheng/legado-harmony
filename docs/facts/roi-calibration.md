# ROI 系数校准与 v3 双门判据（19 条实测样本）

树 sha：`harmony/ohos7`｜工具：`apk2hap @ e3cfd23`｜日期：2026-11-23｜状态：**实测反推（只读，未编译）**｜来源：`.refs/b2/roi-calibration.md`

## 一、量纲错位已证实（Q1）

- `autoLines` 中位 **2**、均值 14.47、最大 74；`harnessLines` 中位 **227**（最小 134）；**19/19 条 `autoLines < harnessLines`**。
- 即使把 `20`/`15` 两个系数归零，仍是 **0/19 通过**——说明问题不在系数大小，而在 `autoLines` 的定义：它只统计命中 Android 等价映射的行，而本仓 99.06%（中位）的工作是语义转写（agent 槽）。
- `coverage`（autoLines/setupCost）中位 0.94%、最大 16.35%；`evidence/body` 中位 1.42。

## 二、两种修法都不成立（Q2）

- **(a) `autoLines + α×agentLines`**：α=0.3/0.5/1/1.5/2/2.5/3 → 通过 0/0/2/4/8/15/17 条；半数需 α≈**2.10**（α* 区间 0.68–3.53）。且 α=1 时先放行的是 agentLines 最大的 `whole-book`(0.68) 与 `read-bookmark`(0.91)——**反向选择**：把最贵的切片当成最划算。
- **(b) 只重定 20/15**：无解（a=b=0 仍 0/19）；若剔除 harness 则退化成"桩数过滤"（a=1→7/19、a=2→7/19、a=3→5/19），等于把中位 227 行的真实一次性成本记 0。

## 三、建议采用 ROI v3 双门（本项目工作口径）

**门 A（自动转写通道）**：`coverage ≥ 0.30 ∧ autoLines ≥ 40` → 19 条样本 **0/19** 通过。结论：legado 这批切片**在映射表补齐 okhttp3/gson 之前，不存在自动转写通道**，应全部走"手写 + golden 取证"。

**门 B（证据投资门）**：`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles` → **8/19 通过**：

| 通过 | evidence/body |
|---|---|
| `translation-cache-repository` | 0.34 |
| `whole-book-page-coordinator` | 0.40 |
| `read-bookmark-delegate` | 0.44 |
| `cache-download-repository` | 0.91 |
| `concurrent-rate-limiter` | 1.23 |
| `read-aloud-audio-store` | 1.31 |
| `check-book-content-quality-usecase` | 1.33 |
| `rule-big-data-help` | 1.57 |

其余 11 条被拒：stub 超标 7 条 + `evidence/body > 2.0` 4 条。

## 四、对已 blocked 三条的判定（不会误放）

- `save-marking-usecase`：门 A 侧 include 808 行全是编排（无 Android 映射行，coverage≈0）；门 B 侧 gson 桩 24 文件 > `2×7=14`，拒。
- `ai-image-repository` / `book-source-repository`：同理被门 B 拒（桩数/耦合面超标）。

## 五、边界

- 样本仅 19 条（另 7 条无 pack 实测，未填估算）；
- `_shared-stubs` 摊销项 `−0.7×sharedStubLines` 当前为 0（无 case 接入），故门 B 的 8/19 是**未摊销基线**，接入共享桩后预计放宽；
- 原始报告全文见下。

## 原始报告（全文）

# ROI 系数校准：用 19 条实测切片反推 `20` / `15`

> **结论先行**：现行判据 `autoLines ≥ setupCost`（setupCost = harnessLines + 20×stubCount + 15×manualPoints）
> **不是阈值偏低，而是量纲错位**——它拿"命中 Android 等价映射的行数"去比"一次性证据成本（harness + 语义替身）"。
> 证据：19 条里 `autoLines` 中位 **2**、最大 **74**，而 `harnessLines` 中位 **227**（最小 134）——
> 只 harness 一项就超过全部 19 条的 autoLines；**即使把 20/15 都设为 0，仍然 0/19 通过**。
> 建议改双门（§5），本批 S 档切片：门 A（自动转写）**0/19**、门 B（证据投资）**8/19**。
> 数据：`cases/<id>/README.md` 的 ROI 节（transcribe-pack summary）、`case.json`、`stubs/`、`harness/Main.kt`、
> `.refs/**/closure-report.json`；采集 2026-11-23，逐条可复算（§6）。**纯分析，未跑编译、未跑 case.ts。**

## 1 样本与口径

- **样本**：19 条有实测 ROI 的切片（README 有「ROI 实测」节）。
- **未纳入**：`ai-task-manager`、`book-image-file-store`、`cache-download-state-store`、`coroutine`、
  `latest-chapter-scheduler`、`manga-export-writer`、`regex-cast-store`（未跑 transcribe-pack，无 autoLines/agentLines，
  不填估算值）。
- **字段来源**：`autoLines / agentLines / manualPoints` 取 README 记录的 `transcribe-pack summary`；
  `harnessLines` = `wc -l cases/<id>/harness/Main.kt`；`stubFiles` = `cases/<id>/stubs/` 递归文件数
  （含注解桩子目录；19 条与 README 声明的 `manual-extractions.stubs` 条数一致，共享桩 `_shared-stubs` 不计入）；
  `includeLoc / includeFiles` 取自 `closure-report.json` 的 `totals`（5 条报告缺失的取 README 范围节）。
- **setupCost**：统一按 `harnessLines + 20×stubFiles + 15×manualPoints` 复算（与 README 声明的 16 条一致）。
  其中 `book-knowledge-repository`、`check-book-content-quality-usecase`、`default-manga-reader-session` 三条
  README 用的是另一口径（`(stub 行 + harness) ÷ 转写行` 的倍率），本表按上式复算以便横向比较，差异在 §6 说明。

## 2 明细（按 setupCost 降序）

| case | autoLines | agentLines | manualPoints | harnessLines | stubFiles | setupCost | coverage | α* | evidenceCost | body(includeLoc) | evidence/body |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `ai-sse-utils` | 74 | 803 | 47 | 151 | 18 | 1216 | 8.44% | 1.42 | 624 | 1280 | 0.49 |
| `okhttp-utils` | 0 | 533 | 36 | 231 | 19 | 1151 | 0.00% | 2.16 | 1116 | 595 | 1.88 |
| `read-bookmark-delegate` | 58 | 998 | 34 | 261 | 10 | 971 | 5.49% | 0.91 | 489 | 1123 | 0.44 |
| `default-manga-reader-session` | 19 | 549 | 11 | 357 | 7 | 662 | 3.35% | 1.17 | 586 | 601 | 0.98 |
| `whole-book-page-coordinator` | 56 | 886 | 18 | 308 | 4 | 658 | 5.94% | 0.68 | 625 | 1570 | 0.40 |
| `rss-repository` | 1 | 318 | 5 | 227 | 17 | 642 | 0.31% | 2.02 | 624 | 351 | 1.78 |
| `resolve-bookshelf-conflict-usecase` | 1 | 280 | 6 | 286 | 12 | 616 | 0.36% | 2.20 | 511 | 339 | 1.51 |
| `translation-manager` | 21 | 277 | 6 | 313 | 10 | 603 | 7.05% | 2.10 | 477 | 336 | 1.42 |
| `read-aloud-audio-store` | 2 | 211 | 13 | 260 | 6 | 575 | 0.94% | 2.72 | 351 | 268 | 1.31 |
| `ai-chat-repository` | 1 | 302 | 13 | 191 | 9 | 566 | 0.33% | 1.87 | 535 | 328 | 1.63 |
| `translation-cache-repository` | 3 | 328 | 15 | 189 | 7 | 554 | 0.91% | 1.68 | 373 | 1109 | 0.34 |
| `check-book-content-quality-usecase` | 17 | 251 | 6 | 282 | 5 | 472 | 6.34% | 1.81 | 391 | 295 | 1.33 |
| `rule-big-data-help` | 2 | 198 | 11 | 205 | 5 | 470 | 1.00% | 2.36 | 357 | 227 | 1.57 |
| `read-record-alias-delegate` | 3 | 144 | 7 | 207 | 6 | 432 | 2.04% | 2.98 | 365 | 177 | 2.06 |
| `cache-download-repository` | 0 | 105 | 4 | 166 | 7 | 366 | 0.00% | 3.49 | 393 | 431 | 0.91 |
| `book-knowledge-repository` | 0 | 195 | 3 | 248 | 3 | 353 | 0.00% | 1.81 | 463 | 215 | 2.15 |
| `concurrent-rate-limiter` | 0 | 146 | 6 | 177 | 3 | 327 | 0.00% | 2.24 | 203 | 165 | 1.23 |
| `progress-manager` | 17 | 87 | 3 | 199 | 4 | 324 | 16.35% | 3.53 | 280 | 134 | 2.09 |
| `reader-session` | 0 | 141 | 6 | 134 | 4 | 304 | 0.00% | 2.16 | 321 | 159 | 2.02 |

- `coverage = autoLines / (autoLines + agentLines)`（映射表能覆盖的份额）
- `α* = (setupCost − autoLines) / agentLines`（要让 (a) 方案恰好通过所需的 α）
- `evidenceCost = harnessLines + stubLines`（一次性证据成本：harness + 替身实现行数）
- `body = includeLoc`（真正被转写的逻辑行）

## 3 Q1：量纲是否错位 —— 是，且是结构性失效

**分布（19 条）**

| 指标 | 中位 | 均值 | 最小 | 最大 |
|---|---|---|---|---|
| autoLines | **2** | 14.47 | 0（5 条为 0） | **74** |
| agentLines | **277** | — | — | — |
| harnessLines | **227** | — | 134 | — |
| setupCost（20/15） | **566** | — | 304 | 1216 |
| coverage | **0.94%** | — | 0 | **16.35%** |
| α* | **2.10** | — | 0.68 | 3.53 |

**三条结构性证据**

1. **harness 一项就压过全部 autoLines**：19/19 条 `autoLines < harnessLines`（auto 最大 74，harness 最小 134）。
   因此 `autoLines ≥ harnessLines + 20×stub + 15×manualPoints` 在 `a,b ≥ 0` 时**无解**：令 a=b=0 得 `autoLines ≥ harnessLines`，
   仍然 **0/19**。这不是"系数偏大"，是公式里 harness 作为正成本项、autoLines 作为收益项，两者不在同一数量级。
2. **工作量的主体是语义转写**：agent 行占 (auto+agent) 的**中位 99.06%、均值 96.90%**；
   19 条里只有 14/19 条 autoLines 非零（5 条为 0），`coverage` 中位 0.94%、最大 16.35%（`progress-manager`）。
   即映射表最多覆盖这条流水线约 1/6 的行，其余全靠手写语义实现 + 语义替身。
3. **判据奖励的是"闭包里有 Android API"，不是"值得自动转写"**：autoLines 只在 `kind∈{symbol,method} ∧ automation∈{measured,inferred}`
   命中时计数，本仓切片 90%+ 的工作落在 agent 槽。故该判据在**纯 Kotlin / 协程 / 工程内符号**切片上必然全灭——
   19 条全灭，且 README 已多处自述"系数未校准"（decision-rules §5）。

**结论**：现行式对 S 档切片**结构性失效**，不应继续用它的通过/不通过来决定是否转换；
它最多能当"映射表还缺多少条 Android 映射"的探测器。

## 4 Q2：两套候选

### (a) 保留 20/15，把收益侧改成 `autoLines + α×agentLines`

通过数（19 条，α 逐档）：**α=0.3 → 0/19；0.5 → 0/19；1 → 2/19；1.5 → 4/19；2 → 8/19；2.5 → 15/19；3 → 17/19**。
要让**半数**通过需 α≈**2.10**（中位 α*），区间 0.68–3.53。

**风险（这是关键）**：α 越大，越先放行的恰恰是 **agentLines 最大、语义最重**的切片——α*=0.68（`whole-book-page-coordinator`，
agent 886 行 / 16 个 agent 槽）、0.91（`read-bookmark-delegate`，agent 998 行 / 32 槽）。也就是说：

- α=1 时通过的 2 条，是全批**语义工作量最大**的两条，而不是"最机械"的两条 → 典型的**反向选择**；
- 要覆盖 11 条以上（半数以上）就必须 α ≥ 2，等于宣称"语义行有 200% 可机械化"，无法解释也无法验证
  （README 记录的 agent 槽本质就是需要人判断的语义单元）；
- 任何 α 都缺少"哪些 agent 行可机械化"的标注证据，属于用拍脑袋参数换通过率。

**判定：(a) 不可取**（除非先建立 agent 行的可机械化标注集，用标注集回归 α，那是另一个数据工程）。

### (b) 保留 autoLines 定义，用实测中位重定 20/15

先看可行性：**把 20/15 调到任何非负值都无效**——19/19 条 `autoLines < harnessLines`，a=b=0 仍 0/19（§3 证据 1）。
所以 (b) 只有一种"能算"的变体：**把 harnessLines 从成本里剔除**（视为可复用的 harness 模板），公式退化为
`autoLines ≥ a×stubFiles + b×manualPoints`。此时 b=0 的通过数（实测）：

| a（stub 单价） | 1 | 2 | 3 | 5 | 10 |
|---|---|---|---|---|---|
| 通过数 | 7/19 | 7/19 | 5/19 | 2/19 | 1/19 |

它确实能放行 7 条（a=1–2），但**代价是把 harness 成本当 0**：实测 `evidenceCost/body` 中位 **1.42**
（即一次性证据成本 ≈ 被转写主体的 1.4 倍），harness 中位 227 行是真实投入。剔除 harness 后的通过，
等于"用桩数做过滤器"（a 越大越接近"只看 stub 少不少"），与 autoLines 的映射收益几乎脱钩。

**判定：(b) 不可取**（要么无解，要么等价于取消 harness 预算并退化成桩数阈值）。

## 5 Q3：建议判据（ROI v3，双门）

把"要不要自动转写"和"要不要为这条切片建 golden 证据"**拆成两个决策**，并把 20/15 从"准入系数"降级为**成本估计器**。

```
coverage      = autoLines / (autoLines + agentLines)          # 映射覆盖率
evidenceCost  = harnessLines + stubLines − 0.7 × sharedStubLines
                                                              # 一次性证据成本；用 _shared-stubs 复用的桩行按 30% 计
body          = includeLoc                                    # 被转写的真实逻辑行

门 A（自动转写准入） : coverage ≥ 0.30 且 autoLines ≥ 40
门 B（证据投资准入） : body ≥ 80 且 evidenceCost / body ≤ 2.0 且 stubFiles ≤ 2 × includeFiles
```

- 参数 `0.30 / 40 / 80 / 2.0 / 2` 的来由：coverage 30% 是"映射表能省下三成以上行"的底线；40 行是 19 条里
  autoLines 的上四分位附近（`auto≥40` 仅 3 条）；body 80 行是"转写主体大于一个方法量级"的工程底线；
  evidence/body ≤ 2.0 约为实测中位 1.42 的 1.4 倍（≤2.0 时 19 条中 15 条满足）；
  stub ≤ 2×includeFiles 防"桩比主体多"。
- 20/15 的去留：继续用于 `stubLines/evidenceCost` 的**粗估**（20 行/桩、15 行/人工点），
  **不再**与 autoLines 直接相除做准入。

**19 条样本分布**

- **门 A：0/19**（coverage 中位 0.94%，≥10% 仅 1 条、≥5% 有 6 条、≥30% 为 0 条）。
  → 明确宣告：这批 S 档切片**不走自动转写**，它们是"手写移植 + golden 证据"资产；
  想让某条进入门 A，唯一杠杆是**补映射**（如 okhttp3/gson → rcp/fileIo 的映射到 `rules/api-mapping.md`，重跑 pack 后 autoLines 才可能上去）。
- **门 B：8/19 通过**

| 通过（值得建 golden，成本比低） |
|---|
`cache-download-repository`（evidence/body 0.91，stub 7≤8）
`check-book-content-quality-usecase`（evidence/body 1.33，stub 5≤8）
`concurrent-rate-limiter`（evidence/body 1.23，stub 3≤6）
`read-aloud-audio-store`（evidence/body 1.31，stub 6≤8）
`read-bookmark-delegate`（evidence/body 0.44，stub 10≤14）
`rule-big-data-help`（evidence/body 1.57，stub 5≤6）
`translation-cache-repository`（evidence/body 0.34，stub 7≤32）
`whole-book-page-coordinator`（evidence/body 0.40，stub 4≤20）

| 拒绝 | 原因 |
|---|---|
`ai-chat-repository`（stub 超标 9>6）
`ai-sse-utils`（stub 超标 18>14）
`book-knowledge-repository`（evidence/body 2.15>2.0）
`default-manga-reader-session`（stub 超标 7>4）
`okhttp-utils`（stub 超标 19>10）
`progress-manager`（evidence/body 2.09>2.0）
`read-record-alias-delegate`（evidence/body 2.06>2.0）
`reader-session`（evidence/body 2.02>2.0）
`resolve-bookshelf-conflict-usecase`（stub 超标 12>6）
`rss-repository`（stub 超标 17>6）
`translation-manager`（stub 超标 10>8）

- **save-marking 会不会被误放？** 不会。它在 `.refs/b2` 只有闭包、无 pack 产物：
  门 A 侧结构上就不可能过——include 7 文件 / 808 行全是编排（`SaveMarkingUseCase` 147 + `BookContentProcessEngine` 209 +
  models 105 + CryptoUtils/MD5/MapExtensions 等），Android 映射行≈0，coverage≈0；
  门 B 侧 `stubFiles` 仅 gson 一家就 **24 个 Java 文件** > `2 × includeFiles = 14`，直接拒（且它还要 MessageDigest/Mac/Uuid/coroutines 替身）。
  `ai-image-repository`（okhttp3 全家 + Base64）、`book-source-repository`（coupled 15/5748，含 ReadBook/AppDatabase）同理被门 B/门 A 拒。
- **误放"替身自证"切片的系统风险**：门 A 用 coverage（映射覆盖率）而不是 agentLines 规模，因此**不会**奖励 agent 行多的切片（这正是 (a) 的病灶）；
  门 B 的 `stubFiles ≤ 2×includeFiles` 把"桩多于主体"的切片挡在证据投资之外，避免为强替身切片继续投入。

**落地步骤（不改 golden、不改已有 case）**

1. `transcribe-pack` 的 summary 里补两个派生字段：`coverage` 与 `evidenceCost`（现有 `autoLines/agentLines/harnessLines/manualPoints` 即可算，无需新数据）；
2. `port --stages analyze` 后用门 A 做**分流**（自动转写 vs 手写+golden），不再用 ROI 否决整条切片；
3. 门 B 用于**排期/立项**（先做 evidence/body ≤ 1.0 的档，>2.0 的等共享桩摊薄后重估）；
4. 决策记录里保留旧公式的实测值（19 条全不通过）作为"初值未校准"的证据，避免以后再次误读为"切片不合格"。

## 6 复算与口径说明

```bash
# harness 行数、stub 文件数
wc -l cases/<id>/harness/Main.kt
find cases/<id>/stubs -type f | wc -l
# 闭包 include 规模
node -e 'const j=require(".refs/b2/<id>/closure-report.json");console.log(j.totals.include,j.totals.includeLoc)'
```

- `autoLines/agentLines/manualPoints` 逐条来自各 case README 的「ROI 实测」表（`transcribe-pack summary`），未做二次估计。
- `stubFiles` 与 README 声明的 `manual-extractions.stubs` 条数在 19 条上**全部一致**（递归计数含注解桩子目录）；
  `_shared-stubs` 未计入（当前无 case 接入）。
- 三条 ratio 口径 case（`book-knowledge-repository` / `check-book-content-quality-usecase` / `default-manga-reader-session`）
  的 README 记录是 `(stub 行 + harness) ÷ 转写行 ≈ 2.35 / 1.41 / 0.95`；本表按统一公式复算得
  `book-knowledge-repository=353、check-book-content-quality-usecase=472、default-manga-reader-session=662`，
  两种口径都不改变"不通过"的结论。
- 本文件为**只读分析产物**：未改工具源码、未改任何 case、未跑编译与 case.ts。

---

附：α* 最小的三条（(a) 方案最容易被"反向选择"放行的切片）——
`whole-book-page-coordinator` α*=0.68（agentLines 886 / setupCost 658）；`read-bookmark-delegate` α*=0.91（agentLines 998 / setupCost 971）；`default-manga-reader-session` α*=1.17（agentLines 549 / setupCost 662）。