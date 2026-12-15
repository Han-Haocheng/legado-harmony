---
name: legado-harmony-port
description: 把上游 Kotlin 逻辑切片移植成鸿蒙 ArkTS（.ets）并给出可复算的行为证据。当任务是「鸿蒙化 / ArkTS 移植 / 把某个 Kotlin 文件转到 .ets / 判一个切片值不值得做 / golden 与 fidelity / 可达性探针 / 三层归属判定」时用本技能；纯 Android Compose 迁移走 legado-compose-migration，Compose 审查走 legado-compose-review，Gradle/KMP 边界走 legado-kmp-migration。
---

# Legado 鸿蒙移植（ArkTS 切片）

## 何时用 / 何时不用

**用**：判某个切片该不该做（ROI v3 双门、3c/3d 闸）；把单个上游 Kotlin 文件转成 `.ets` 并用 golden 取证；
跑或复核 `verify-fidelity`、`adapt-arkts` 残留；把 `.ets` 接进工程并用 `reachability-probe` 验可达性；
判三层归属；写 `cases/<id>/README.md` 的证据边界与 ROI 记录。

**不用**：纯 Android Compose 页面迁移 → `legado-compose-migration`；Compose/状态/导航审查 → `legado-compose-review`；
Gradle 模块拆分、`commonMain` 抽取、`expect/actual`、CMP → `legado-kmp-migration`。
**2.3 视图（`ui/**`、`feature/**` 的其余文件）不产 golden**：它按 `arkts-three-layer-spec.md` §3 的功能点清单勾选验收，不走本循环；**2.2 控制**只要逻辑一致，也不产 golden。

## 开工前必读（不读就动手 = 返工）

1. `AGENTS.md` —— 仓库级不变量（skill 路由、不造空抽象、交付要写未验证风险）。
2. `docs/PIPELINE.md` —— 九阶段 + 9 条硬性规则；「已知工具限制」的 5 个坑必看。
3. `docs/s-tier-slice-loop.md` —— 15 步表、ROI v3、3c/3d 闸、派单前置、5 条铁律。
   **本技能是它的入口；任何冲突以该文件原文为准，并立即回报。**
4. `docs/arkts-three-layer-spec.md` —— 三层判据：Q1 画像素/算几何 → 第三层；Q2 定义状态/动作/数据 → 第一层；其余 → 第二层；拿不准归第三层。
5. `docs/facts/gate-matrix.md` 与 `facts/conversion-progress.md` —— 证据口径。前者是 27/27 复核样例；
   后者 20.5% 只是**结构**覆盖，不得当等价覆盖引用。
6. 步 0：先加载 `apk2hap` 技能，读完再动手。

## 15 步循环（压缩版，判据数字照抄 s-tier-slice-loop.md）

| 步 | 动作 | 判据 | 失败回退 |
|---|---|---|---|
| 0 / 0b | 加载 `apk2hap`；过 ROI v3 双门定通道 | 见下节两个门 | 两门都不过 → 停手，别做 |
| 1 | 判栈 `port --src <repo> --stages analyze` | exit 0；读 `out/logs/stack-gate.json` 的 blockers | exit 2/5/6 → 回报 blocked |
| 2 | 环境预检 `doctor` | 无 FAIL | FAIL 先修环境 |
| 3 | 最小闭包 `extract-closure`（**默认缩根 `app/`**） | `closureMode=minimal`，files 个位数 | 文件数暴涨 = 误用 package-complete/full |
| 3b | 去污染 | 闭包内不含 `tools/` | 否则缩根，或删 `tools/` 并在 README 记一行 |
| 3c | 外部库闸 | 某一家库符号 ≥10，或外部库符号 ≥15 且跨 ≥2 语义库，且体量 ≥ 主体 → blocked | 不写透传替身 |
| 3d | 自研耦合闸 | 硬闸 `manualExtractions ≥ 8`，或手工清单含 object 单例/RoomDatabase/Room DAO/KoinComponent 且需其行为 | 命中 → 降级人写或换入口 |
| 4 | 边界 stub | 0 处未解析；stub 只经 `--manual-extractions` 内联 content | 改桩后必须重建 json，否则「改了但错误不变」 |
| 5 | harness `Main.kt` | ≥8 个确定性场景，无时间戳/随机/绝对路径 | 不稳 → 去随机化 |
| 6 | golden `gen-golden` | exit 0、`stable=true`、`runs=2` | 不稳 → 回 5 |
| 7 | TS 转写 `store.ts`+`replay.ts` | 禁 any/unknown/as const/globalThis；场景与 harness 一一对应 | — |
| 8 | 重放 | JSON 数组、场景数一致；**同一 scenario 追加进同一 pages** | 拆散 → 回 7 改分组 |
| 9 | 保真 | `fidelityPct=100`、`missingScenarios=0` | 不过 → 回 7；**禁改 golden 迁就** |
| 10 | 适配（仅 `src/store-only/`） | exit 0、残留 0；**unknown 与 any 同算硬残留** | 残留 → 回 7 修结构 |
| 10b | 产品接入 | `arktsErrors === 0`，fileCount 只含新文件 | **不要用 lint-arkts** |
| 11 / 11b | diff 记录；转写面裁定 | 记录 typeOnly/importPath/needsReview；未转文件在 README「转写面」逐条列出 | 全闭包硬转 → 无 golden 覆盖的未验证代码 |
| 12 | 落盘 `cases/<id>/` | README 写明「golden 基于 stub，不等于与原 Android 实现等价」 | — |
| 13 | 自验 `case.ts` | `pass=true`，`counts` 的 fail/skip 为 0（stage 5 或 6） | 任一 stage FAIL → 回对应步 |
| 14 | 回报 R/D/E/F/K | 带 case.ts 判据、fidelity、adapt 残留、golden sha256 前 12 位 | — |

## ROI v3 双门与闸阈值（不得自创数字）

- `coverage = autoLines / (autoLines + agentLines)`；`body = includeLoc`；
  `evidenceCost = harnessLines + stubLines − 0.7 × sharedStubLines`。
- **门 A（自动转写）**：`coverage ≥ 0.30` 且 `autoLines ≥ 40`。19 条实测 0/19 通过 → 默认不存在自动转写通道。
- **门 B（证据投资）**：`body ≥ 80` 且 `evidenceCost/body ≤ 2.0` 且 `stubFiles ≤ 2 × includeFiles`。实测 8/19。
- **3c**：单库符号 ≥10，或外部库符号合计 ≥15 且跨 ≥2 个语义库，且语义体量 ≥ 主体。
- **3d 硬闸**：`manualExtractions ≥ 8`；手工清单含 `object` 单例 / `RoomDatabase` / Room DAO / `KoinComponent` 且需其**行为**。
- **3d 预警（不阻断）**：`coupledLoc/includeLoc ≥ 5` —— 只提示看语义体量，不能单独判死。
- ROI 未通过的 case 仍可入库，但 README 必须写死「不过 ROI / 不是自动化样本」。

## 门禁命令块

```bash
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"; cd "$ARKTS_PORT"
# 闭包 / golden / 适配 / 可达性 / 保真 / 自验
# <refs> = 本仓 refs/（入仓冷证据，见 AGENTS.md §8）；临时可写副本用 --refs .tmp-work/refs（不入库）
node cli/extract-closure.ts --root <repo>/app --entry <app 内相对路径> --out <refs>/<lane>/<id>/closure --json
node cli/gen-golden.ts --lang jvm --src <closure> --main <closure>/Main.kt --manual-extractions <json> --out <refs>/<lane>/<id>/out
node cli/adapt-arkts.ts --src cases/<id>/src/store-only --out <refs>/<lane>/<id>/ets --ets --fail-on-residual --json
node cli/reachability-probe.ts --project <工程副本> --sdk "$OHOS_BASE_SDK_HOME" --hvigor "$HVIGOR_HOME" --include-oh-modules --json
node cli/verify-fidelity.ts --golden cases/<id>/golden.json --actual cases/<id>/actual.json --json
node cli/case.ts --case <id> --refs <repo>/refs --timeout 180000 --json
```

判据到命令的对应：

| 判据 | 命令 | 通过条件 |
|---|---|---|
| 保真 100% | `verify-fidelity` | `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、**`totalItems > 0`**。`NO_ITEMS`（0 项可比）自 apk2hap 0.2.1 起**默认 exit 1 fail-closed**；`--allow-empty` 放行时 `verdict` 仍是 `NO_ITEMS`、`fidelityPct=null`，而 `pass:true` 与之矛盾——**看 `verdict`+`totalItems`，不要看 `pass`**；放行不是证据，扁平数据先包成 `[{scenario,pages:[{text}]}]` |
| adapt 无残留 | `adapt-arkts --fail-on-residual` | exit 0（exit 3 = 有 residual）；harness 文件不计入，但仍不许把 harness 当转写主体 |
| 可达性 | `reachability-probe --include-oh-modules` | **`arktsErrors === 0`**，不是 `rules` 分桶为空（未具名错误 `rule="?"` 不进分桶，会假绿） |
| 切片自验 | `case.ts --case <id>` | `pass=true`、fail/skip 全 0 |
| golden 稳定 | `gen-golden` | exit 0、`stable=true`、`runs=2` |

**禁止用 `lint-arkts` 当可达性门禁**：孤儿 `.ets` 不被 lint 编译，fail-open 会把错误全遮住。
`lint-arkts` 只是 PIPELINE 第 8 阶段的辅助，最终出包判据永远是 `arktsErrors === 0`。

## 写域与禁令

- 只写 issue 声明的路径 + `cases/<id>/`（case.json、prepare.mjs、README.md、harness/、stubs/、src/、golden.json、actual.json）；`_shared-stubs/` 只写自己负责的子目录，根 `README.md` 由 Lead 收口。
- 证据真身按 `AGENTS.md` §8：冷 refs 入仓在 `refs/<lane>/<id>/`（`--refs` 缺省就是本仓 `refs/`），热副本 `.tmp-work/refs` 本地不入库；旧目录 `.refs` 已不存在。
- **git 写只在从 `origin/main` 切的 `feat/*` / `fix/*` 分支内自做**（自己的 worktree、自提交、推分支、开 PR）；**禁直推 `main`**、不 rebase/强推已推送历史（`CONTRIBUTING.md` §2/§3/§8、`AGENTS.md` §9）。
- **禁碰产品树**（`entry/**`、`cmp/**`、`kmp/**`）、不改别人的 case、不改工具源码（`cli/` `src/` `rules/` `cases/` 只读）。
- 不跑 gradle/hvigor 全量；自己串行编译，**不并行多开 kotlinc**。
- 卡 **30 分钟无进展 → 回报 blocked**，不硬试、不改判据。
- 事实要有据：写进文档的每条判据要能追到 PIPELINE / s-tier-slice-loop / facts 页或命令输出；不确定写「待验证」。

## 回报骨架（≤12 行，纯文本）

```text
R 结果：切片 <id> <状态>；case.ts pass=true counts={pass:5,warn:0,fail:0,skip:0}
D 决定：<走门 B 手写移植 / 降级人写 / blocked> + 一句理由（引 3c 或 3d 命中项）
E 证据：fidelity <x>/<y> 项·<s>/<t> 场景；adapt 残留 0；golden sha256 <前 12 位>；命令原文
F 文件：cases/<id>/…、refs/<lane>/<id>/…
K 缺口：<证据边界：golden 基于 stub；未验证项；待验证>
```

## 常见失败模式

| 现象 | 原因 | 处置 |
|---|---|---|
| lint 0 ERROR 但出包红 | 孤儿 `.ets` 不被 lint 编译（fail-open） | 改跑 `reachability-probe`，认 `arktsErrors` |
| `verify-fidelity` 报 `NO_ITEMS`（0.2.1 起默认 exit 1；旧版是 exit 0 假通过） | 扁平数据没有 `[{scenario,pages}]` 形状 | 先包装再比；确认 `totalItems > 0`。`--allow-empty` 只是放行，`verdict` 仍非 `PASS`，不得当证据 |
| fidelity 从 100% 掉到 35% | replay 每条记录新建 scenario，被拆页 | 回步 7 改成往同一 pages 追加 |
| 编译 exit 2 / 改了错误不变 | stub 预置进闭包；或只改磁盘文件没重建 `manual-extractions.json` | stub 只经内联 content；改桩后重建 json |
| adapt 假红 | 把 harness/`Main.kt` 喂给 adapt 当转写主体 | 只对 `src/store-only/` 跑；harness 不计残留但不许当主体 |
| 缩根后大量 unresolved | `--root app/` 看不见 `:modules:book`、`:modules:rhino` | 出现 `kind=internal` 缺失即回退 `--root <repo>` + 3b 清理 |
| adapt 说残留 0 但仍有 `any` | `unknown`/`any` 同算硬残留（实测 6 处 `any-unknown`） | 按 residuals 给具体类型，Flow 透传也要类型 |
| golden 不过就想改 golden | 用结论迁就输入 | 禁止；回 7 改转写，golden 是基准 |
| 闭包收进 `cases/*/stubs` | 工具实体化在 `--root` 内，重复声明 | 3b 缩根，或删 `tools/` 并记 README |
| 只看到技能名就开写 | 跳步：不产 golden 直接写 TS | 按本表逐步勾，第 13 步自验兜底 |
