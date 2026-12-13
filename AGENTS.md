# AGENTS.md

本文件是本仓（`legado-harmony`，鸿蒙移植独立仓）的路径级不变量：动手之前先读一遍。
2026-11-29 起本仓不再是某个父仓的 `harmony/` 子树——仓根即产品树根；上游 Android 源码是外部依赖，
由 `UPSTREAM.lock` + `APK2HAP_UPSTREAM_ROOT` 定位（见 `README.md`「上游如何 pin 与同步」）。
用户级全局约束（`~/.dsh/AGENTS.md`）优先于本文件；本文件只补充本仓特有的判据与写域，不复述教程。

## 1. 资料优先级

从上往下建立上下文，冲突时上位覆盖下位：

1. 用户本次目标、范围与验收条件。
2. 本文件。
3. `docs/PIPELINE.md`（九阶段强制流程 + 9 条硬性规则）与
   `docs/s-tier-slice-loop.md`（步 0–14 切片循环 + 5 条铁律）。
4. `docs/arkts-three-layer-spec.md`（三层划分与 Q1–Q3 判据）。
5. `docs/facts/*.md`（证据页：口径、数字、已知坑）。
6. 当前源码（`entry/src/main/ets/**`、`cases/**` 等）。

- facts 页是**带树 sha 与日期的实测快照**，不是实时读数；引用时连 sha、日期、口径一起引用。
- **文档与源码冲突时先指出差异，不静默改代码**（同根 `AGENTS.md`「资料优先级」）。
- 两个覆盖率口径不许混用、不许合成一个数，见 §4.3。

## 2. 三层划分路由

口径见 `arkts-three-layer-spec.md`（定于 2026-11-21；**2026-12-03 重切（用户裁定）：数据层、逻辑层、模型 1:1；控制逻辑一致；视图位置一致**）。**先按路径判层**，再定做法：

| 层 | 范围（上游路径） | 验收 |
|---|---|---|
| 数据层 | `data/**`、`api/**` | **1:1 逐字**（golden / fidelity 或与上游可 diff） |
| 逻辑层 | `domain`、`help`、`utils`、`lib`、`service`、`web`、`base`、`core`、`constant`、`di`、`receiver`、`exception`、app 根文件，外加 `modules/book`、`modules/rhino` | **1:1 逐字** |
| 控制层·模型 | `model/**`（实体 / POJO） | **1:1 逐字**（移出数据面，标准不降） |
| 控制层·控制 | `ui/**`、`feature/**` 里的 `*ViewModel` / `*Controller` / `*Contract` | **逻辑一致**（不逐字、不产 golden） |
| 控制层·视图 | `ui/**`、`feature/**` 其余（含画像素 / 算位置） | **位置一致**（ArkUI 重新设计；功能点 + 点检；不按行数计） |
| （旁路）装配 | DI 组合根 / 注册表 / 调用点切换 | spec §1.5 三条判据 + 两个对照 |

**三段口径**：

- **1:1 面 = 数据层 + 逻辑层 + 模型**：唯一要求逐字对齐的面，必须有 golden / `verify-fidelity` 或与上游可 diff。
- **控制**：只要求**逻辑一致**（2026-12-02 用户裁定；2026-12-03 重切后仍属控制层）。
- **视图**：只要求**位置一致 + 功能点**；渲染核心（绘制/手势/动画/分页/断行/测量）整体在这里。
- **「待复刻」只等于 1:1 剩余**（数据 + 逻辑 + 模型的剩余）；控制余量、视图余量是另外两种工序，**三者不许相加**成任何「总完成度」。各段的分母/分子/剩余见 `docs/facts/conversion-progress.md` 的「分层缺口」段（连树 sha 与日期一起引，**本文件不复制数字**）。

约束：

- **1:1 指类名、字段名、方法名、枚举值、Intent/Effect 密封类层次与参数逐字对齐**；允许不同的只有内部实现（Flow→回调、协程→async）、日志、错误处理细节。
- **控制只要求逻辑一致**（2026-12-02 用户裁定）：控制层与设备关系极大（生命周期、返回栈、权限、窗口、输入法、后台调度都与 Android 不同），
  逐字照抄既做不到也无意义。一致的是**逻辑**：有哪些状态、有哪些动作、分支条件、动作到数据的调用顺序、操作后状态如何变化；
  不要求类名逐字一致、不要求调用顺序逐行一致、不产 golden。判据是「功能点齐全 + 操作结果可断言（行数/字段/跳转目的地）」。
- **模型 1:1**（2026-12-03 用户裁定）：字段必须与上游一致，否则数据层对不上；内部实现可不同。
- **判层兜底**（路径判不出来时按内容问 Q1–Q3）见 spec §2；装配旁路见 spec §1.5。
- 视图**禁止**为「更好看」改变上游交互语义；功能点清单与目的级映射写进该模块 `PORTING.md`（spec §3/§4），
  完成度按勾选算，不按行数算。视图**强制**使用 ArkUI 标准容器/组件（`Navigation` + `NavDestination`、
  `Tabs` + `TabContent`、`List` + `ListItem` + `LazyForEach`、`Search`、`bindSheet`、`bindContentCover`、`Swiper`、
  `Grid`、`Refresh`、`GridRow`/`GridCol`、`SideBarContainer`），禁止手拼系统已有版式、禁止自造脚手架壳（spec §1 2.3 视图）。
  **起手先套模板**：骨架、组件映射表、手拼自查命令与操作习惯核对表见 `docs/ui-baseline.md`（2026-11-30 用户令：尽量别手写、尽量套模板、与上游操作习惯一致）。
- 偏差分三类（A 故意不复制上游 bug / B 照抄上游 bug / C 平台替身），登记在
  `docs/known-deviations.md`（spec §5；该文件 2026-11-28 已建立，按模块分节，另有「保真缺陷」
  「环境与工具链」两个单列节——改前先读骨架，不要整文件重写）。C 类必须写清「替身可证范围」与
  「替身失效范围」，且**不得把替身行为写成上游语义**。

## 3. 强制流水线

- 任何「从上游 Kotlin 翻译」的任务**必须**走 `PIPELINE.md` 九阶段；任务书必须引用该文件，验收逐条核对，
  缺一项不通过。
- 切片按 `s-tier-slice-loop.md` 的步 0–14 表执行（含 3b 去污染、3c 外部库可行性闸、3d 自研耦合闸、
  10b 产品接入、11b 转写面裁定）；每步失败回到指定上游步，**不许跳步**。
- 步 0 先加载技能 `apk2hap`，读完再动手；技能与本表冲突时以技能为准并立即回报。
- **缺 golden 一律不验收**（适用于 **1:1 面：数据层 / 逻辑层 / 模型**），不论「看起来多等价」（PIPELINE 硬性规则 1）。**控制**（2.2）只要求逻辑一致、不产 golden；**视图**（2.3，含分页/断行/测量）不要求整文件 golden、也不再要求不变量 oracle 与上游对齐，判据是功能点 + 点检。
- 3c/3d 任一命中即「降级人写移植或换入口」，**不许写透传替身**：替身可信时 fidelity 也能 100%，但那是自证，
  会污染案例库。
- 步 11b 允许闭包子集转写，但必须在 case README 写「转写面（重要）」逐条列出未转文件与理由，
  且不得宣称它们有 golden 覆盖。
- 卡 30 分钟无进展 → `blocked` 回报，不硬试、不改判据（s-tier 铁律 5）。

## 4. 验收证据（判据写死，不许放宽）

### 4.1 等价性：只能由 golden + verify-fidelity 给出（适用于 1:1 面：数据层 / 逻辑层 / 模型）

- **1:1 面（数据层 + 逻辑层 + 模型）**按本条验收；渲染里能脱离 UI 独立计算的分页/断行/测量**不在本条范围内**——2026-12-03 重切后它们属 2.3 视图，验收是「功能点 + 位置一致 + 点检」，不产 golden、不再要求不变量 oracle；
  **控制（2.2）**不产 golden，判据是「功能点 + 操作结果可断言」；**视图（2.3）**判据是「鸿蒙组件实现 + arktsErrors=0 + 位置一致 + 点检」，无自动证据的须在模块 `PORTING.md` 标注。
  不要用「oracle 抽样通过」宣称整页渲染等价。

- 判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`，**且 `totalItems > 0`**。
- `totalItems=0`（`NO_ITEMS`）**不是通过**——「0 项可比 ≠ 全部一致」。`apk2hap` **0.2.1 起默认 fail-closed**：
  不再打印误导的 `0%`，改打印 `保真度: N/A（0 items 可比较）` + `门禁: FAIL（NO_ITEMS：…等价性未证明）`，
  **exit 1**；JSON 为 `{noItems:true, verdict:"NO_ITEMS", pass:false}`。加 `--allow-empty` 才 exit 0，
  但输出仍写 `--allow-empty 已显式放行（exit 0），等价性仍未证明`、`verdict` 仍是 `NO_ITEMS`——
  **它不是证据，不要用它绕过**。正确做法：扁平数据包成 `[{scenario,pages:[{text}]}]`，或多字段产物按字段分别跑
  （PIPELINE 硬性规则 5）。实测命令与原始输出见 `docs/facts/apk2hap-021-upgrade.md`。
- 禁止改 golden 迁就实现（s-tier 步 9）。

### 4.2 进产品：只能用 reachability-probe

- 判据：`arktsErrors === 0`，且 `fileCount` 只含新文件、对既有文件零回归。
- 不要只看 `rules` 分桶为空：未具名编译错误 `rule="?"` 不计入分桶，会假绿（s-tier 步 10b）。
- **禁止用 `lint-arkts` 作证据**：孤儿 `.ets` 不被 lint 编译，fail-open 会把错误全遮住。实测同一文件
  `lint 0 ERROR` / `reach 27 ERROR`（`facts/product-integration-pilot.md`：`grep -c legacy/cache lint-after.log → 0`，
  `reach-after.log → 27`）。
- `reachability-probe` 仍**没有**「编译阶段真的跑了」的自证标记，也没有内置阳性对照（0.2.1 实测：
  `grep -rlE 'arktsStageRan|positiveControl|failOpen' dist` → **0 文件**）：探针绿仍可能 fail-open 假绿，
  **阳性对照必须调用方自己加**（塞一个必错 `.ets` 确认 `arktsErrors>0`，再撤掉重跑）。见 `facts/apk2hap-021-upgrade.md`。
- **`arktsErrors === 0` 只覆盖 import 可达面**（2026-12-02 实测）：未被任何文件 import 的 `.ets` 不参与编译，
  里面的语法/类型错误一律隐形。当日 `help/config/ThemePackageManager.ets`（11 处类型错）与 `ThemeImportExport.ets`
  （7 处缺参）在「初次被引用」之前一直是绿的，接线那一刻才 18 处全爆。
  所以：**新增 1:1 面文件必须被至少一个 import 引用，否则按死码登记**；接线卡的验收要含「该文件已进入可达图」，
  并且**合并/接线后必须重跑一次全量构建**，不能用合并前的绿当作合并后的证据。
- **本地 helper 与上游同名函数的默认参数要逐项对齐**（2026-12-02 教训）：照抄主逻辑常漏抄边界——
  上游 `JsonObject.string(key, default = "")` 有默认值，本端写成必填三参，7 处按上游习惯只传两参就编译不过。
  做法：把上游 `private fun` 与本地 helper 的签名列成两列表逐项 diff，参数个数、顺序、默认值都要对。
- ArkTS 改写变换查 `facts/arkts-rewrite-playbook.md`（27 条 = 3 种变换，1 轮探针到 0）；其中「判别联合的负向窄化」
  一类**仍未解决**，不要假装有通法。

### 4.3 两个覆盖率口径必须分开说

**本文件不复制任何覆盖率 / 门禁 / case 条数数字**：一律引用 `docs/facts/conversion-progress.md`（结构覆盖率）与 `docs/facts/gate-matrix.md`（等价覆盖率），引用时必须连树 sha 与读数日期；下方历史数字只是沿革、不是当前读数，新增文字不得再抄（§5.1 文档单源）。

- **结构覆盖率**（`facts/conversion-progress.md`，同名文件配对）：**本文件不写死数字**——该页才是权威，引用必须连树 sha 与读数日期一起引；**本句不复制百分比**（该页数字随树变化，抄到这里必然过期，2026-12-03 已因此过期一次）。复算 `bash docs/facts/conversion-progress.repro.sh`，脚本顶部「期望」行需同步改成当次读数。它只回答
  「结构上有没有对应物」，同时存在低估（改名/合并）与高估（同名只转一部分）。
- **等价覆盖率**（golden + verify-fidelity）：只按 case 报，没有全仓汇总数。当前口径是批次门禁 `node scripts/gate-harmony-slice.mjs --changed`，
  case 条数**现算**：`ls cases/*/case.json | wc -l`（读数与树 sha 见 `docs/facts/gate-matrix.md`，本节不写死；旧稿的 65 与实测 66 冲突，已删数字）。旧快照 2026-11-30 按当时 55 条记 `pass=true`，`counts={ran:55,pass:55,fail:0,skippedCached:0}`，墙钟 365 s，命令 `node scripts/gate-harmony-slice.mjs --json`，树 sha `feat/m1-integration @ 08cf602`，报告 `.tmp-work/reports/slice-full.json`；`--changed` 在本分支会给「空作用域」0 条，**不等于通过**）。历史口径：53 条（2026-11-29 实测 `pass=true`，`counts={ran:53,pass:53,fail:0,skippedCached:0}`，255 068 ms，命令
  `node scripts/gate-harmony-slice.mjs --changed --no-cache --base origin/main`，树 sha `harmony/feat-m1 @ d06852de7`，
  原始报告 `.tmp-work/reports/gate-b36.json`）。当日早先一次 `--changed` 得到
  51 ran / 22 pass / 29 fail，红因是清理 20G 时删掉冷 `.refs`（`分类：环境原因`，不是回归），重建 28 个闭包后全绿，
  过程见 `facts/refs-recovery.md`。`facts/gate-matrix.md` 顶部已是 53 条口径（其下 37 条表是 2026-11-28 历史快照），
  不要把历史快照与当前数混说。
- **不得用该页的结构覆盖率推断「转对了」**，也不得把两者合成一个数。该页正文曾称「只有 2 个切片达 100%」，已被 `gate-matrix.md` 的 27/27 取代
  （2026-11-28 Lead 裁定：等价口径以 gate-matrix 为准，结构口径仍以 conversion-progress 为准）。
- **分层缺口按五段分别统计**（数据 / 逻辑 / 模型 / 控制 / 视图，见 `facts/conversion-progress.md` 的「分层缺口」段）：**「待复刻」只等于 1:1 剩余**（数据 + 逻辑 + 模型的剩余，2026-12-03 用户裁定）；控制（逻辑一致）与视图（位置一致）是另外两种工序，**三者不许相加**成任何「总完成度」。上面那项结构覆盖率仍是全仓同名配对覆盖率，不是翻译完成度。
  渲染核心的最低证据线是**功能点 + 点检**（2026-12-02 起不再要求不变量 oracle 抽样；分页/断行属格式控制，用鸿蒙实现，不追求与上游逐页一致）。（有位置类算法时须给可断言读数：跳页目的地/进度/切块边界）

## 5. 写域与 git

- 切片只写两处：`cases/<id>/` 与 `.refs/<lane>/<id>/`（s-tier 铁律 2）。
- 禁碰：产品树（`entry/`、`cmp/`、`kmp/`、`AppScope/`；接入由 Lead 统一做）、别人的 case、全局 CLI 的安装目录
  （`~/.local/lib/node_modules/apk2hap-cli/`，工具的源码与规则都不归本仓管）、任何 `.ets` / `.kt` 工具源码。
- 不改 `.agents/flow`、`.agents/decisions`、`.agents/gates` 等台账。
- **禁止 git 写**（add/commit/push/checkout 全禁），只改工作区；提交由 Lead 统一做。
- 不跑 gradle/hvigor；本机内存紧张，自己串行编译，不并行多开 kotlinc（s-tier 铁律 4）。
- 共享桩 `cases/_shared-stubs/` 按子目录分写域，**永远不要**用 `--src cases/_shared-stubs` 整目录；
  根 `README.md` 由 Lead 收口，代理不改。
- **证据真身入库在 `cases/`**（随本仓受版本控制），切片写域就是 `cases/<id>/`。
  `apk2hap case --case cases/<id>`（cwd=仓根）与 `node cases/<id>/prepare.mjs` 的用法不变。
- 工具是**全局 CLI** `apk2hap`（apk2hap-cli@0.2.1 / build `a6161aa012bb`，见 §8），仓内没有工具副本；`.agents` 下只有指向
  `agents/**` 的符号链接。新克隆 / 新工作树执行一次 `bash scripts/link-worktree.sh` 重建全部链接。

## 5.1 替换即删除（硬规则，2026-12-03 用户令）

> 「新实现的功能必须把旧功能删除，禁止重复实现相似功能」；「包括测试和门禁实现」；
> 「很多时候因为忘记上下文，老是重复实现」——所以动手前先查 `node scripts/find-reuse.mjs <能力>`（见 §9）。

- **同一 PR 内删旧**：任何新实现 / 新组件 / 新工具函数落地，必须在**同一个 PR** 里删除被它替代的旧实现；
  禁止两套并行，**包括**私有 helper 副本、同名双类、注释里写「旧的不动」、测试与门禁脚本各写一份判据。
- **验收看「旧文件消失数」，不看「新增文件数」**：PR 正文写 `删除：<旧文件:行>`；只增不减的 PR 不合并。
- **允许重复的唯一白名单**（判据是路径 + 上游依据，不是「文件在哪」）：`data/**`、`model/**`、`domain/**`，
  以及 `*Contract.ets` / `*ViewModel.ets` / `*Controller.ets` 里**与上游实体字段对齐的模型/状态/动作定义部分**。
  白名单内的重复**必须能给出上游 `文件:行`**（写进 `docs/facts/reuse-index.json` 的 `upstream`）；给不出依据的一律按禁止处理。
- **其余全部禁止并行两套**：`ui/**`、`view/**`、`utils/**`、`help/**`、`service/**`、`feature/**`、`scripts/**`、
  `cases/**`、`docs/**` 与仓内说明文本。**文档同样适用**：同一事实 / 数字 / 清单 / 口径只许一处（单源 + 指针）；
  `docs/facts/*.md` 的实测读数快照因为必须自包含而豁免（脚本里是显式目录前缀白名单）。
- **例外只有两类**：① 上游 **1:1 面**（数据/逻辑/模型）要求的逐文件重复（有 Upper pin 依据，写进 `reuse-index.upstream`）；
  ② 迁移期分批替换，但必须在 `docs/facts/no-dup-migration.md` 登记「迁移中清单」，且**每批 PR 只能让它变短**。
- **机械门禁**：`node scripts/check-no-dup.mjs`（基线 `scripts/no-dup-baseline.json`，只许降不许升；
  `--write-baseline` 收紧、`--allow-increase` 才允许变松）；不该合的族登记在 `docs/facts/reuse-index.json`
  的 `exempt` 段并给判据。**已接 CI**（2026-12-03 用户批准）：`.github/workflows/pr-checks.yml` 的 `cheap-checks` 两步
  （棘轮 + `--check-cmd-drift`，均 fail-closed），另挂 `agents/gates/release.json` 的 release 阶段 + 本机手跑。
- **新增族 = 先登记**：检测到同能力第二份而 `docs/facts/reuse-index.json` 没有该族，门禁判红；登记即声明「这是唯一的」。

## 6. 文档更新义务

- 每批切片并入 `entry/src/main/ets` 之后重算 `facts/conversion-progress.md`
  （`bash docs/facts/conversion-progress.repro.sh`），并更新该页的 sha、日期与期望首行。
- 口径变化（判据、闸门、失败回退）必须**同时**改 `PIPELINE.md` 与 `arkts-three-layer-spec.md`，
  再改引用它们的 `s-tier-slice-loop.md`；只改一处等于制造两份互相矛盾的规格。
- 新证据落 `docs/facts/<主题>.md`，必须带树 sha、日期、状态（实测/推测）、命令、数字与原始输出位置。
- 没有数字的「已完成」不验收（PIPELINE 硬性规则 9）。

## 7. 环境与已知坑

- **闭包里不能预置 stub**：gen-golden 撞到 `--src` 内已有 stub 路径直接 `failUsage` → `exit 2`
  （`src/golden/gen-golden.ts` L407–408 报「拒绝覆盖真实源码…闭包必须干净」，L29 `EXIT_USAGE = 2`）。
  stub 只走 `--manual-extractions` 的内联 `content`；改桩后**必须重建 `manual-extractions.json`**，
  否则出现「改了但错误不变」（s-tier 步 4）。
- **harness 不要喂 adapt**：`adapt-arkts` 只吃 `src/store-only/` 产物（`--fail-on-residual`）；把 harness 或
  `replay.ts` 喂进去会出假红（s-tier 步 10 与「为什么需要这份表」）。
- **缩根到 `app/` 会看不见跨模块**：闭包路径前缀变成 `src/main/...`，`:modules:book` / `:modules:rhino`
  符号缺失；出现 `unresolved.kind=internal` 就回退 `--root <repo>` 再跑 3b 去污染（s-tier 步 3/3b）。
- **inline FQN 不进 unresolved/manualExtractions**：`BookHelp.getDurChapter()` 这类全限定内联引用既不在
  `unresolved` 也不在 `manualExtractions`，只能靠 kotlinc 阶段兜底补 stub（s-tier 步 3）。
- 其余工具限制：`--main` 必须在 `--src` 里（否则「编译成功但运行找不到主类」）；`--logs`/`--out` 指到可写目录；
  `assess-conversion` 默认 `package-complete` 会虚高可转写率；`adapt-arkts` 会覆盖目标目录；
  `reachability-probe` **0.2.1 起有 `--files <a,b>`**（只把列出的 `.ets` 及其 import 闭包拉进可达图，找不到 exit 2），
  不必再靠临时工程副本倒腾；但它仍无 fail-open 自证与内置阳性对照（见 §4.2）。
- **新 worktree 构建会缺四样未入库前置物**（2026-12-03 实测，`git worktree add` 后直接 `scripts/build.sh` 必红；2026-12-13 实测 89aef85 两树对照补第④项）：
  ① `.ohos-tools/` + `oh_modules/` + `entry/oh_modules/`（依赖）；② `entry/libs/arm64-v8a/libkn.so`（`.gitignore:28` 忽略，
  缺它 ninja 报 `no known rule to make it`）；③ `entry/src/main/cpp/include/`（cmake 报 `'libkn_api.h' file not found`）；
  ④ `cmp/ohpm/@cpf-kmp-cmp/compose`（约 4 MB）——缺它则 `entry/oh_modules/@cpf-kmp-cmp/compose` 链接悬空、
  hvigor 生成的 `summary.cmake` 空壳，CMake 报 `Target "entry" links to compose::skikobridge but the target was not found`。
  做法：①–④ 从已有工作树软链，`entry/src/main/cpp/include`、`types` 复制；**`lib/` 必须实体复制不能软链**
  （软链会让 OhmUrl 解析到源树绝对路径，报 `Failed to get a resolved OhmUrl for .../lib/quickjs/Index.ets`）。
  另：`reachability-probe --files` 在这类残缺工作树里会在 cmake 阶段失败（`hvigorExitCode:255` 且 `arktsErrors:0`），
  看起来像 fail-open 假绿，实际是环境缺件——先补齐再用它。
- **根 `oh_modules/` 借道软链会让 ArkTS 编译漏收集依赖、modules.abc 偏小**（2026-12-13 实测，
  89aef85 两树对照）：根 `oh_modules/` 若软链锚到捐献树绝对路径，`.ohpm/*` 内部相对链接全锚到别树，
  ArkTS 编译漏收集依赖 → `modules.abc` 偏小（16,522,808 vs 16,871,604 B，差 348,796 B）→ 冷启 `JS_ERROR` 即崩；
  修复＝实体化重锚（`REFS_ABOVE=0`）后清 `entry/.cxx`、`entry/build`、`.hvigor` 重建。
- **不要把本机前置物软链入库**（2026-12-03 实测，主树曾被它弄坏）：给新 worktree 补 `.ohos-tools` / `entry/libs` 时若用
  `ln -s <绝对路径>`，随后在该树 `git add -A` 会把**软链本体**提交进去（`.gitignore` 里写的是 `.ohos-tools/`、`entry/libs/`，
  带斜杠只匹配目录，**匹配不到软链**）。合到 `main` 后任何 checkout 都会把别人机器上的真实目录替换成自指软链：
  `.ohos-tools -> /mnt/d/Project/legado-harmony/.ohos-tools`（自己指自己）、`entry/libs -> .../entry/libs`，
  于是 hvigor 报「缺少 hvigor」、ninja 报 `Cannot read properties of undefined (reading 'getName')`。
  做法：`.gitignore` 一律写不带斜杠的 `.ohos-tools` / `entry/libs`（目录与软链同时覆盖），提交前 `git ls-files -s | awk '$1=="120000"'` 必须为空；
  已被跟踪的先 `git rm --cached` 摘出索引、本地实体保留。
- **摘掉入库软链之后，每棵工作树都要各自重建一次前置物**（2026-12-03 实测）：`#73` 把 `.ohos-tools` / `entry/libs` 从索引摘掉后，
  任何人再 `git fetch && git pull --ff-only` 都会把它们从工作树里删掉（索引里删了、checkout 就删），于是主树立刻 `缺少 hvigor`、
  `entry/libs/arm64-v8a/libkn.so` 也没了。做法：`.ohos-tools` 软链到已有实体（如上游仓的 `.ohos-tools`），
  `entry/libs` 从实体目录**拷贝**（70 MB 含 `libkn.so`）；两者现在都被 `.gitignore` 不带斜杠的条目覆盖，`git status` 应无条目。
- **`[ -d ]` 判 import 会给出假 OK：目录存在 ≠ 模块可解析**（2026-12-03 实测）：仓里真有 `entry/src/main/ets/common/`
  （只有 `Constants.ets`、**没有 `index.ets`**）。所以 `ui/rss/favorites/X.ets` 写 `from '../../../common'` 时，`[ -d ets/common ]` 为真，
  但 ArkTS 目录导入要求目标有 `index.ets`，构建期才报 `Cannot find module`。校验 import 必须用
  `[ "$(cd <文件目录> && realpath -m <specifier>)" = "$(realpath -m entry/src/main/ets/ui/common)" ] && [ -f <目标>/index.ets ]`。
  另：一个文件可能有**多条** `.../common` import（barrel 一条 + 单独命名一条），校验要遍历**全部**匹配，不要只取第一条。
- **`common` 相对路径深度的机械公式**（2026-12-03，同一处连错两轮）：`hops = 文件所在目录相对 ets/ 的段数 − 1`，
  停在 `ui/` 这一层再拼 `common`。例：`ui/rss/favorites/X.ets` → `../../common`；`ui/rss/source/debug/X.ets` → `../../../common`；
  `ui/about/X.ets` → `../common`。**不要用「路径段数 − 1」**（会把文件名也算进去，少减一次）。
  改 import 后必跑上面那条 realpath 校验，`BAD=0` 才算完。
  **非 `ui/` 下的文件是第二种形态**（2026-12-03 补）：首段不是 `ui` 的（如 `pages/Index.ets`）要**先上跳到 `ets/` 再进 `ui/common`**，
  即 `pages/X.ets` → `../ui/common`，而不是按 `ui/` 内公式得出的 `./common`。两种形态合起来：
  文件目录相对 `ets/` 的段数为 N —— 首段是 `ui` 时 `hops = N − 1` 再拼 `common`；首段不是 `ui` 时 `hops = N` 再拼 `ui/common`。
- 真机不可用时把 `.ets` 复制成 `.ts`（只改 import 后缀）在 Node 重放：只证明 ETS 语义等价，
  **不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）。

## 9. 分支与验证节奏（2026-11-28 定；2026-12-03 扩到 `main`）

- **派工前与动手前先查复用**：`node scripts/find-reuse.mjs <能力关键词>`；命中就复用或替换，不许新写第二份；未命中先登记进 `docs/facts/reuse-index.json` 再实现（§5.1）。

- **死命令（2026-11-28 用户令；2026-12-03 扩到 `main`）：集成基线 `main` 与历史口径 `harmony/ohos7` 禁止任何直接提交
  ——不区分功能、文档、脚本、case、证据页。** `main` **只接受远程 PR 合并**：本地一律从 `origin/main` 切
  `feat/*` 分支提交、推送、开 PR，合并由远端 PR 完成；**禁止本地 `git merge` 到 `main` 后 push**（那等于直提），
  也不做 rebase、不手工挑提交。历史口径 `harmony/ohos7` 同规则保留（若复活也走合并）。
  - **机械执行（三道，缺一道就退回纯约定）**：① 本地钩子 `scripts/git-hooks/pre-commit`
    （`bash scripts/install-git-hooks.sh` 装到 `git-common-dir/hooks`，**所有工作树共用**）守护分支集合
    `main` + `harmony/ohos7`：直接 `git commit` **拒绝提交 exit 1**；识别到 `MERGE_HEAD`（合并提交）放行；
    其余分支放行。② PR 流程（`CONTRIBUTING.md` §2 / §3.1 / §5）。③ CI `pr-checks` 在 PR 当前 head 绿才合。
    分支保护在私有仓不可用（`CONTRIBUTING.md` §7），**不要把安全寄托在服务端**。
  - **本地 `main` 只当镜像**：只做 `git fetch` / `git pull --ff-only`；不在其上开发、不在其上提交、不在其上 merge 后再推。
  - **唯一例外**：用户明确指示，或为修这条规则本身，可用 `GIT_ALLOW_MAIN_COMMIT=1 git commit …` 覆盖
    （历史口径 `harmony/ohos7` 仍用 `GIT_ALLOW_OHOS7_COMMIT=1`；`HARMONY_GUARDED_BRANCH` 可替换守护集合，
    如 `HARMONY_GUARDED_BRANCH=harmony/ohos7`），且必须在提交信息里写明覆盖原因。
  - 新克隆/新工作树第一件事：`bash scripts/install-git-hooks.sh`（`scripts/link-worktree.sh` 已可一并调用）。
  - **历史遗留**：2026-11-28 当天数十笔提交曾直接落在本地 `ohos7`（该分支无 upstream、未推送）；
    如需还原为纯集成基线，可把这些提交移到 feat 分支后 reset，属可选整理，不阻塞推进。
- 每个功能一条分支：`feat/<domain>`（如 `feat-ui-nav`、`feat-data-book`、`feat-readaloud`；历史口径带 `harmony/` 前缀），
  **从 `origin/main` 拉出**；分支内持续提交，**不跑门禁**，允许阶段性自验（切片 `case.ts`、局部 reach 自便）。
- **合入 `main` 之前**（在 feat 分支 / PR 上）才跑合并门禁：`flow gate run harmony-reach`（整棵产品树 `arktsErrors===0 且 hvigorExitCode===0`）
  与 `flow gate run harmony-slice`（切片 case.ts 全 PASS、adapt 残留 0）。两个门禁的 `phase` 已从 `commit` 改为 `release`，
  **提交时不再触发**；提交被 hvigor 构建挡住的问题由此消失。
- 合并后按 §6 重算 `facts/conversion-progress.md`，并在台账记一笔 branch → main（经远程 PR）的合并与门禁数字。
- **里程碑与退出判据见 `docs/milestones.md`**：M0–M5 的范围、规模、退出判据（含可复算命令）与收口四步。功能分支按里程碑切；**验收只看 case + 点检，不看配对率**。
- **验证预算（2026-11-28 定，用户反馈「时间浪费在分析与反复验证上」）**：
  - 一个功能分支**只在合并前验证一次**：一次 `assembleHap` + 一次 `arktsErrors` + 一次真机/模拟器点检。分支内不再逐提交验证、不再逐切片六道复核。
  - 切片复核**改抽样**（约 10%），其余只跑 `case.ts` 单条自验；禁止对已复核过的 case 重复复核。
  - **批次验证（2026-12-03 用户批准提额：5 → 12–15；门禁改每 3 批一次）**：同功能族 **12–15** 条切片为一个批次。批次内**只做 golden/fidelity 自验**（这是等价证据，不能延后），**不跑 hvigor、不跑 reach**；
    批次末只跑**该批 `case.ts` 自验 + 一次构建**（构建由 Lead 在唯一构建树里跑）；`test-tier.sh l0`、`gate --changed`、`check-no-dup` 改成**每 3 批一次**；合并前仍是一次 L1 全量 + L2 + L3。
    提额依据（2026-12-03 实测）：单次构建 10–12 秒且报错带文件路径，原「错误定位贵」的理由已弱化；但**一批仍要按目录/功能族聚簇**，跨域混批会让归因失效。
    回退条件：某一批爆出 ≥50 个错误且无法按文件归位时，**当批拆回 5 件重来**，不要硬批。
  - 分析类任务**一次到位、不复查**：派一个代理做一次盘点/审计，产出即用；不再为同一问题派第二、第三个分析代理。
  - `facts/*.md` 每次合并刷一次，不在每个提交后刷新。
  - 默认目标设备是**本机模拟器**（`127.0.0.1:5555`），真机只在用户明确要求时使用。
- **并发上限 3–4 个子代理**（2026-11-30 用户令：5 个以上服务端会堵塞）。当前在跑的 + 本次新派的合计不得超过 4；
  超限时先中断最低价值的那条（判据：是否阻塞其它车道 / 是否在用户当前推进的里程碑上），并把「待重派」写进本轮回报。
- **视图面（2.3）实现四条原则**（2026-11-30 用户定，2026-12-03 重切后归 2.3；与 §2 口径同时生效）：
  1 **功能一样**：上游该屏的功能点一个不少，逐条清单核对。
  2 **操作结果一样**：操作之后数据库/状态里该变的东西必须变，且**能断言**（行数、字段、查询顺序、跳转目的地），不靠眼看。
  3 **界面对应区域一样**：按「信息区块与操作/触控位置大致一致」理解，**不要求像素级对齐**；优先用鸿蒙标准/现代化布局组件整体套用，
     减少手写版式。像素级复刻要单独立项说明理由，默认不做。
  4 **数据化处理优先于模拟触控**：断言首选 UiTest 组件查找 + 数据库/状态读取 + hilog；**触控不是禁止，是兜底**
     （2026-12-01 用户澄清：「不是不能触控，是最好别触控」）。组件级路径走不通时允许按坐标点击推进，但必须同时
     给出数据侧读数（表行数/字段/组件树）作为判据 —— 坐标点击只能证明"点到了"，不能证明"结果对了"。
- 并行开发用独立 `git worktree`（`.worktrees/<lane>`）：一个 lane 一个工作树，避免三条线在同棵树里互相踩文件。
- **派工优先复用领域代理**：同一领域（视图 ui `/` 数据层 `/` 朗读 `/` 排版核心 `/` epublib `/` AI `/` 门禁 `/` 真机 `/` 证据页）长期复用同一个子代理，用 `send_message` 续派，
  不要为每个新任务新建代理；新代理只在"该领域确实无空闲代理"时创建。

## 8. 工作根布局（2026-11-28 定）

约定：**本仓全部内容都是移植面**；上游 Android 源码不在本仓内（由 `UPSTREAM.lock` pin），
因此不存在「与父仓 `origin/main` 逐字一致」这条约束。

| 资产 | 真身（入库） | 兼容链接（本地） |
|---|---|---|
| 产品代码 | `entry/`、`cmp/`、`kmp/` | — |
| 切片语料 | `cases/`（条数**现算**：`ls cases/*/case.json | wc -l`；读数与树 sha 见 `docs/facts/gate-matrix.md`，本表不写死——旧稿写 65 与实测 66 冲突，已删数字） | —（真身即入库路径，无软链） |
| 门禁注册 | `agents/gates/*.json` | `.agents/gates/*.json` |
| 移植技能 | `agents/skills/legado-harmony-port/` | `.agents/skills/legado-harmony-port/<file>` |
| 门禁脚本 | `scripts/` | — |
| apk2hap 工具 | **全局 CLI** `~/.local/bin/apk2hap`（apk2hap-cli@0.2.1 / build `a6161aa012bb`，34 子命令） | —（无工具副本、无 shim） |
| 冷 refs 证据 | `refs/`（**入库**，427 文件 / 3.7 MB） | `.tmp-work/refs`（热 refs，本地不入库） |

- `.agents/`（本地兼容链接）、`.tmp-work/`、`out/`、`oh_modules/`、`build/`、`.cxx/`、`.ohos-tools/` 由本仓自己的
  `.gitignore` 忽略；`refs/` **故意不被忽略**（入仓证据，见 §4.1）。
- 入库前核对：`git status --porcelain` 只应包含本次任务的条目；改过的 `.mjs` 需 `node --check` 通过，
  且至少一条切片 case（`node scripts/gate-harmony-slice.mjs --case <id> --json`）自验 PASS。
- apk2hap 是外部项目（MIT，Han-Haocheng/apk2hap）：本仓**不再 vendor、也不放本地副本**；按全局 CLI 安装
  （`npm i -g apk2hap-cli`，入口 `~/.local/bin/apk2hap`）。门禁脚本解析顺序：`APK2HAP_BIN` →
  `$HOME/.local/bin/apk2hap` → `PATH`，都找不到就显式报错退出。
