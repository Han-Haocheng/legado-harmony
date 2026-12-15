# S 档切片循环流程（派单必须内联这份）

用途：给实施子代理的**逐步骤循环**。技能给的是编排原则，不是可直接执行的循环；派单时把这份原文贴进 prompt，
并把每条判据改成该切片的具体数字。

**适用范围（2026-11-28；2026-12-03 重切）**：本循环只处理 **1:1 面（数据层 / 逻辑层 / 模型）**切片。视图侧（`*Screen.kt`、`*Content.kt`、
`components/`、`sheet/`、`dialog/`）**不是翻译对象，不得按本表派单**——否则会有人拿它去「翻译」Screen。
视图（2.3）走「功能点清单 + 位置一致 + 真机可点」另一条通道：口径见 `PIPELINE.md`「控制与视图不走本流水线」，判据与验收见 `arkts-three-layer-spec.md` §1 / §2.2 / §2.3 与 §3。所有面都要 `arktsErrors === 0` 与真机可点，但**只有 1:1 面（数据层 / 逻辑层 / 模型）产 golden**；控制（2.2）只要求逻辑一致（状态、动作、分支、调用顺序、操作结果可断言），不产 golden、不跑 `verify-fidelity`；视图（2.3，含渲染核心的画像素/算位置/手势/时序）**整体用鸿蒙能力实现**，按功能点 + 位置一致 + 点检验收，不产 golden、不再要求不变量 oracle（2026-12-02 裁定）。

**单 case 尺寸上限（2026-11-28 定）**：闭包 **≤10 文件 / ≤1,500 行**。超了就按**方法族**拆子 case（同一产品类可有多条 case），但必须满足三条：
1. 每条子 case 的 README 显式列「本 case 覆盖哪些方法 / **不覆盖哪些**」，不覆盖的逐条列出，**不许用总绿冒充类完成**；
2. 语义本体（默认值表、编解码、算法常量）不许 stub 掉——stub 掉它 golden 就只是自证；确需 stub 的必须在未覆盖清单里点名；
3. 类级完成度 = 所有子 case 绿 **且** 未覆盖清单为空；`gate-matrix` 按子 case 计数。


## 循环（一轮 = 一个切片；每步失败都回到指定上游步，不许跳步）

| 步 | 动作 | 命令要点 | 判据 | 失败回退 |
|---|---|---|---|---|
| 0 | 加载技能 | `skill` name=`apk2hap` | 读完再动手 | — |
| 0b | ROI v3 双门（判定走哪条通道） | 门 A（自动转写）：`coverage ≥ 0.30 ∧ autoLines ≥ 40`；门 B（证据投资）：`body ≥ 80 ∧ evidenceCost/body ≤ 2.0 ∧ stubFiles ≤ 2×includeFiles`。口径见 `docs/facts/roi-calibration.md` | 门 A 不过 → 不做"自动转写"承诺，按人工/语义转写 + golden 取证；门 B 也不过 → 停手，别做 | 按旧 `20/15` 硬套 → 19/19 全灭，判据失去区分力 |
| 1 | 判栈 | `port --src <repo> --stages analyze` | exit 0，且读 `out/logs/stack-gate.json` 的 blockers | exit 2/5/6 直接回报 blocked |
| 2 | 环境预检 | `doctor --project <harmony> --sdk … --hvigor …` | 无 FAIL | FAIL 先修环境 |
| 3 | 最小闭包 | `extract-closure --root <repo>/app --entry <app 内相对路径> --out … --json`（**默认缩根到 app/**，工具自己的 `cases/*/stubs` 就不会进闭包；但**缩根看不见跨模块**——闭包路径前缀变成 `src/main/...`，`:modules:book` / `:modules:rhino` 的符号缺失，此时必须回退 `--root <repo>` + 3b 清理。实测两法差异见 `rule-big-data-help` 的 README）（**默认即 minimal**；`--minimal-closure` 已废弃，需显式口径时用 `--closure-mode <minimal\|package-complete\|full>`） | `closureMode=minimal`，files 为个位数；**注意抽取器不解析 inline FQN**（`BookHelp.getDurChapter()` 这类全限定内联引用既不在 unresolved 也不在 manualExtractions，只能靠 kotlinc 阶段兜底补 stub） | 文件数暴涨 = 误用 package-complete/full，重跑 |
| 3b | 去污染 | 工具实体化在 `--root` 内时闭包会收进自己 `cases/*/stubs`（#22）。**优先缩根** `--root <repo>/app`（判定依据不是"有没有报错"，而是看 `unresolved` 里有无 `kind=internal`：只有 `kind=external` 且路径全在 `app/` 内 → 缩根成立；出现 `kind=internal` 跨模块缺失 → 回退 `--root <repo>`）；否则 `rm -rf` 闭包内 `tools/` 并在 README 记一行 | 闭包内不含 `tools/` | 否则重复声明、规模虚高 |
| 3c | 可行性闸（新增，实测 save-marking 触发） | 抽闭包后先数 `unresolved` 里的**外部库符号族**：若某一家（Gson/OkHttp/Hutool…）≥10 个符号，**或外部库符号合计 ≥15 且涉及 ≥2 个语义库**（实测 ai-image-repository：Gson 15 + OkHttp 9 = 24，单看任一家都可能漏），且语义体量 ≥ 被测主体 → **停手上报，不要写替身**（若可用华为 Kit / 成熟第三方包等价承载，改走 `PIPELINE.md`「数据格式兼容豁免」：数据格式兼容 + 功能点齐全 + known-deviations C 类显式登记） | 判定「替身不可信」→ 降级人写移植或换入口 | 硬写透传替身 → fidelity 100% 但 golden 是自证，污染案例库 |
| 3d | 自研耦合闸（新增，实测 book-source-repository 触发） | 从 `closure-min.json` 直接算三条，任一命中即 blocked：**硬闸**：② `manualExtractions ≥ 8`；③ 手工清单含 `object` 单例 / `RoomDatabase` / Room DAO / `KoinComponent` 且需要其**行为**（不是只当类型引用）。**预警（不阻断）**：① `coupledLoc/includeLoc ≥ 5` —— 实测 `rss-repository` 比值 15.6 但真需复刻的行为仅 ~80 行（coupled 里 ReadBook/AudioPlay/AppDatabase 只当类型引用），故比值只提示"要看语义体量"，不能单独判死。本切片实测：ratio **14.1**、manualExtractions **19**、`ReadBook: object … CoroutineScope by MainScope(), KoinComponent` 三条全中 | 命中 → 降级人写移植或换入口，不写替身 | 3c 全绿也可能不可做（本体 216 行拖进 5,748 行耦合面） |
| 4 | 边界 stub | kotlinc 编译 → 按未解析符号补 stub → 再编译；**注解类 import（`androidx.room.Entity`/`ColumnInfo`、`androidx.annotation.Keep`）优先用 `--manual-extractions.replacements` 机械剥离，不要 stub 注解**（否则虚增 stubCount，直接顶高 ROI 的 `20×stub`） | 0 处未解析；stub 只经 `--manual-extractions` 内联 content；**改桩后必须重建 `manual-extractions.json`**（gen-golden 读的是内联 content，只改磁盘文件会出现"改了但错误不变"） | 编译错误未收敛：起看是不是把 stub 预置进了闭包（会 exit 2） |
| 5 | harness | 写 `Main.kt`，输出 `[{scenario,pages:[{text}]}]` | ≥8 个确定性场景，无时间戳/随机/绝对路径 | — |
| 6 | golden | `gen-golden --lang jvm --src <闭包> --main <闭包>/Main.kt --manual-extractions <json> --out <out>` | exit 0、`stable=true`、`runs=2` | 不稳 → 回 5 去随机化/排序 |
| 7 | TS 转写 | 写 `src/store.ts` + `src/replay.ts`（禁 any/unknown/as const/globalThis） | 类型显式、场景与 harness 一一对应 | — |
| 8 | 重放 | `node --experimental-strip-types replay.ts > actual.json` | JSON 数组、场景数一致；**同一 scenario 必须往同一个 pages 里追加**（每 rec 新建 scenario 会被拆散，实测 fidelity 从 100% 掉到 35%） | 场景被拆散 → 回 7 改 replay 的分组写法 |
| 9 | 保真 | `verify-fidelity --golden … --actual … --json` | `fidelityPct=100`、`missingScenarios=0`、`totalItems>0`（`NO_ITEMS`/0 项默认 exit 1，不许 `--allow-empty` 放行，见 `facts/apk2hap-021-upgrade.md`） | 不过 → 回 7，带 scenario 与 DIFF 项；**禁止改 golden 迁就** |
| 10 | 适配 | 仅 `src/store-only/`：`adapt-arkts --fail-on-residual` | exit 0、残留 0；**`unknown` 与 `any` 同样算硬残留**（实测 rss-repository 有 6 处 `any-unknown`，Flow 透传这种"只转发不消费"的返回值也必须给具体类型） | 残留 → 回 7 按 residuals 修结构 |
| 11 | diff 记录 | `diff-gate --before <ts> --after <ets> --json` | 记录 typeOnly/importPath/needsReview，不阻断 | — |
| 10b | 产品接入（可选） | 四类 ArkTS 错误按 `docs/facts/arkts-rewrite-playbook.md` 改（27 条 = 3 种变换，通常 1 轮探针到 0）；用 `reachability-probe --include-oh-modules` 验收，判据是 **`arktsErrors === 0`**（不要只看 `rules` 分桶是否为空——未具名编译错误 `rule="?"` 不计入分桶，会假绿），**不要用 `lint-arkts`**：孤儿 `.ets` 不被 lint 编译（实测同一文件 lint 0 ERROR / reach 27 ERROR），fail-open 会把错误全遮住 | reach 内 `arktsErrors=0` 且 `fileCount` 只含新文件（对既有 647 文件零回归） | 拿 lint 绿当证据 → 上线即红 |
| 11b | 转写面裁定 | 允许**闭包子集转写**：只转被测主体真正消费的声明，闭包里其余（分页/几何/渲染模型）不转，但必须在 README 写「转写面（重要）」小节，逐条列出未转文件与理由，且不得宣称它们有 golden 覆盖 | 转写面已声明；未转部分不计入完成度 | 全闭包硬转 → 产生大量无 golden 覆盖的未验证代码，反而降低可信度 |
| 12 | 落盘 | `cases/<id>/`：case.json、prepare.mjs、README（含 sha256 与证据边界）、harness/、stubs/、src/、golden、actual | README 必须写明「golden 基于 stub，不等于与原 Android 实现等价」 | — |
| 13 | 自验 | `apk2hap case --case <id> --refs <repo>/refs --json`（缺省 refs = 本仓 `refs/`，解析见 `scripts/case-refs.mjs`） | `pass=true`；`counts` 里 fail/skip 必须为 0（stage 数可为 5，也可自行加 diff 变 6，如 default-manga-reader-session） | 任一 stage FAIL → 回对应步 |
| 14 | 回报 | 按 R/D/E/F/K 骨架 ≤12 行 | 带 case.ts 判据、fidelity、adapt 残留、golden sha256 前 12 位 | — |

## 共享桩使用规则（`cases/_shared-stubs/`，2026-11-23 建）

1. **永远不要**用 `--src cases/_shared-stubs` 整目录：并行代理的半成品会让编译失败（实测 `gson/JsonCodec.java` 注释里的 `\u` 触发「非法的 Unicode 转义」）。
2. 引用方式：在 `manual-extractions.json` 里按文件引用，路径相对 `cases/<case>/`，如 `"stub": "../../../_shared-stubs/coroutines/Scheduler.kt"`。
3. 写域按子目录分：一个代理只写自己负责的子目录（`gson/ hutool/ okhttp/` vs `coroutines/ room/`）；**根 `README.md` 由 Lead 收口合并**，代理不要改根级文件。
4. 已有的可用库：`coroutines/`（虚拟时钟调度器、Mutex、Flow 最小集，跨进程 golden 逐字节一致）、`room/`（注解声明 + 内存表 + 事务快照回滚；**`@Query` 字符串完全不解析**，不能用来证明 SQL 方言）。

## 派单前置（Lead 侧，实测踩过两次）

1. **入口路径必须取自候选表**：`triage-boundary --closure-size --json` 的 `candidates[].file` 原样使用。禁止用 basename 猜目录——实测猜 `model/ProgressManager.kt`（真实在 `help/glide/progress/`）与 `feature/reader/core/ReaderSession.kt`（真实在 `model/`）都不存在，靠子代理自己纠正才没白跑。
2. **ROI 未通过的 case 仍可入库**，但产物定位必须是"行为基线 case"：README 写死「不过 ROI / 不是自动化样本」，不得当校准依据。理由：`20`/`15` 系数按 `references/decision-rules.md` §5 属未校准初值，实测已有 5 条反例（autoLines 0–74 vs setupCost 253–1216）。

## 铁律（违反即返工）

1. **不按技能走 = 返工**：本表即技能 L1b/L2a/L2d/L6 的执行化，技能与本表冲突时以技能为准并立即回报。
2. **写域 = issue 声明的路径 + `cases/<id>/`**（旧目录 `.refs` 已不存在：冷 refs 证据入仓在 `refs/<lane>/<id>/`，热副本 `.tmp-work/refs` 本地不入库，见 `AGENTS.md` §8）；**git 写只在从 `origin/main` 切的 `feat/*` / `fix/*` 分支内自做**（自己的 worktree、自提交、推分支、开 PR），**禁直推 `main`**、不 rebase/强推已推送历史（`CONTRIBUTING.md` §2/§3/§8、`AGENTS.md` §9）。
3. 不碰产品树（`entry/`、`cmp/`、`kmp/`）、不碰别人的 case、不改工具源码（`cli/`、`src/`、`rules/` 只读）。
4. 不跑 gradle/hvigor；本机内存紧张，自己串行编译，不并行多开 kotlinc。
5. 卡 30 分钟无进展 → `blocked` 回报，不硬试、不改判据。

## 为什么需要这份表

实测两轮：只给技能名，子代理不加载技能；只给技能要点，子代理仍会跳步（例如直接跑 TS 而不产 golden，或把 harness 喂给 adapt 导致假红）。
把循环写成 15 行可勾选表后，才能在回报里逐条核对。