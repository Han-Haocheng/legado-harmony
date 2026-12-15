# 贡献流程（issue → 分支 → PR → main）

本仓（`legado-harmony`）按 **一 issue 一分支一 PR** 推进：`main` 只接受 PR 合并，不接受直接提交。
本文件是这条流程的**唯一说明处**；PR 正文骨架见 `.github/pull_request_template.md`，
issue 模板见 `.github/ISSUE_TEMPLATE/`（GitHub Issue Forms，YAML）。
门禁与验收判据本身不在这里，见 `AGENTS.md` 与 `docs/PIPELINE.md`。

## 1. 全流程一张表

| 步 | 做什么 | 判据 |
|---|---|---|
| 1 | 用模板建 issue（`bug` / `feature` / `task` / `docs`） | Issue Form 的必填项填满，验收判据可复算 |
| 2 | 从 `main` 切分支 `<type>/issue-<N>-<slug>` | 分支名带 issue 编号 |
| 3 | 只改本 issue 范围内的文件 | `git status --porcelain` 只含本任务条目 |
| 4 | 本地自验，跑对应门禁并留原始输出 | 有命令 + 原始数字 |
| 5 | 推分支、开 PR（正文含 `Goal:`/`Fixes`/`Refs` 关联行） | PR 正文按模板填满 |
| 6 | 远程 CI `pr-checks` 自动跑便宜检查 | Checks 绿 |
| 7 | 本机跑门禁，用 `report-pr-evidence.sh` 贴成**证据评论** | PR 下有该评论且数字绿 |
| 8 | Lead 看结论 + 证据评论后 **合并** `main`（提交者不自己合并；automerge 走 auto-merge.yml 门控） | 合并前数字已在 PR 里 |
| 9 | 合并后删分支（Lead 或作者） | 远端分支消失 |

### 1.1 issue 怎么建（Issue Forms）

`.github/ISSUE_TEMPLATE/` 用的是 **Issue Forms（YAML）**，不是 Markdown 模板；`blank_issues_enabled: false`，
所以只能从模板建，不会出现空壳 issue：

| 模板 | 用途 | 必填 |
|---|---|---|
| `bug.yml` | 现象与预期不符（构建、门禁、切片、产品树、文档口径） | 现象、复现步骤与命令、期望行为、影响面、环境 |
| `feature.yml` | 新增行为 / 流程 / 口径调整 | 背景、要做、**验收判据（命令 + 期望数字）**、不在范围、依赖 |
| `task.yml` | 工程任务（门禁 / CI / 工具 / 流程，不产用户功能点） | 任务内容、现状与证据、**验收判据（可复算）**、不在范围 |
| `docs.yml` | 文档缺失 / 与现状冲突 / 口径对齐（不改代码） | 受影响文档路径、冲突点、依据、验收判据 |

- 验收判据**必须可复算**（命令 + 期望数字）。写「已完成」「看起来对」不算判据。
- YAML 写错会让模板在 GitHub 上**直接不出现**，所以改完要校验：
  `python3 -c 'import sys,yaml;yaml.safe_load(open(sys.argv[1],encoding="utf-8"))' .github/ISSUE_TEMPLATE/bug.yml`。

### 1.2 PR 检查项：替换即删除

- 本 PR 替代了谁？正文写 `删除：<旧文件:行>`；**只增不减不合并**（看「旧文件消失数」，不看「新增文件数」）。
- 跑过 `node scripts/check-no-dup.mjs`；新增族必须能在 `docs/facts/reuse-index.json` 找到登记。
- 规则、白名单与例外**只在 `AGENTS.md` §5.1 写一份**，本节只列检查动作，不复制口径。

## 2. 分支：一 issue 一分支

- 命名：`<type>/issue-<N>-<slug>`，例：`docs/issue-1-collab-workflow`、`fix/issue-7-gate-exit-code`。
  `type` 取提交类型前缀：`docs`、`feat`、`fix`、`chore`、`refactor`、`test`、`perf`、`ci`。
- **必须从 `main` 切出**，不要从别的功能分支续切（续切会把别人的未合并改动带进来）。
- 一条 issue 一条分支；不同 issue 不复用同一分支。

```bash
git switch main
git pull --ff-only
git switch -c docs/issue-1-collab-workflow
```

- 工作区里如果已有与本 issue 无关的未提交改动（含未跟踪文件），先处理掉或加进 `.gitignore`，
  **不要**用 `git add -A` 把别人的东西一起提交。

## 3. 禁止直推 main

`main` 不接受任何直接提交，包括「只改一行文档」。所有改动一律走分支 + PR。

**禁止本地 `git merge` 到 `main` 再 push**——那等于直提，历史里同样留下没有 PR 的提交。

实现方式自 2026-12-14（#268）起为**服务端 Rulesets 强制**（main ruleset `main-pr-only`，见第 7 节与 §18）+ 文档约定 + 证据评论 + review。
也靠 review 检查：如果 `git log --oneline main` 上出现了没有 PR 的提交，就是违规。

本地另有一道**机械**拦截：`scripts/git-hooks/pre-commit`（装法 `bash scripts/install-git-hooks.sh`，
装到 `git-common-dir/hooks`，**所有工作树共用**）守护分支集合 `main` + `harmony/ohos7`；在这两个分支上
直接 `git commit` 会被拒绝（exit 1），合并提交（存在 `MERGE_HEAD`）与其它分支放行。它仍可被
`git commit --no-verify` 或 `GIT_ALLOW_MAIN_COMMIT=1` 绕过，所以只是「钩子 + PR 流程 + CI」三道里的一道。

### 3.1 分支与合并（机械要求）

| 步 | 做什么 | 判据 |
|---|---|---|
| 1 | 从 `origin/main` 切分支：`git fetch origin && git switch -c feat/<scope> origin/main` | 命名沿用第 2 节（`<type>/issue-<N>-<slug>`，`feat`/`fix`/`docs`/… 都是合法前缀）；**不**从别的功能分支续切 |
| 2 | 在分支上提交，提交信息带 `Fact:` trailer | 见第 11 节；契约 `docs/commit-facts.md`（schema v1） |
| 3 | 推送（单命令凭据，第 4 节）并开 PR（第 5 节） | 正文有关联行 `Goal:`/`Fixes`/`Refs #N`、命令与原始数字 |
| 4 | 等 CI `pr-checks` 在**当前 head** 上跑绿 | workflow `pr-checks`（`cheap-checks` + `slice-subset` 两个 job）conclusion=success；**新 push 之后旧 head 的绿不算** |
| 5 | 合并：打 `automerge` 标签，由 `auto-merge.yml` 在 checks 全绿后合并（`gh pr merge --merge`）并删远端分支 | 本地不 merge `main`、不 push `main`；不用 `gh pr merge` 直合 |

- 本地 `main` 只当镜像：只做 `git fetch` / `git pull --ff-only`（合并由远端 PR 完成后同步），
  不在其上开发、不在其上提交、不在其上 merge 后再推。
- **合并唯一入口 = `automerge` 标签**（用户流程 2026-12-12 定稿）：checks 全绿后由工作流合并（squash）并删除远端分支。执行代理**禁止** `gh pr merge` 直合；`gh pr merge --auto` 在本仓必然失败（`allow_auto_merge=false`），失败后**不得转直合**，报 Lead 处置。
- **rerun 不是重判入口**：改正文或标签后对旧 run `gh run rerun` 只会重放旧事件的负载，新判据不生效——要让 automerge 重新判，必须产生新事件（close/reopen、或推一个空提交 `git commit --allow-empty -m "chore: trigger automerge" && git push`），这同时会让 `pr-checks` 在新 head 上重跑（#201）。
- 不 force push、不改写已推送历史（第 8 节）。

## 4. 推送：只用单命令的 gh 凭据助手

本机没有可用于 GitHub 的 SSH key，远端走 HTTPS + `gh` 的 token。**不要**修改全局或仓库级 `git config`
（那会把 token 的取用方式固化到别人/别的仓库），只在需要推送的那条命令上临时指定：

```bash
git -c credential.helper='!gh auth git-credential' push -u origin <branch>
```

前置是 `gh auth status` 显示已登录且 token 有 `repo` scope。推不上去就停下来说明原因，
**不要**改用 force push、换远端协议或改历史绕过。

## 5. 开 PR

```bash
gh pr create -R Han-Haocheng/legado-harmony --base main --head <branch> \
  --title '<type>: <一句话说明>' --body-file <正文文件>
```

PR 正文的硬要求（2026-12-13 简化口径，门禁只查第 1 条）：

1. **关联行必带**：`Goal: #<N>`（挂 Goal）或 `Fixes #<N>` / `Refs #<N>`（二选一），N 是真实 issue 编号；`Fixes`/`Refs` 的选择规则见 5.1。
2. **必须贴命令与原始数字**，不是「已通过」「全绿」这种结论词（见第 6 节）。
3. **「未验证项」为建议节**——CI 不再强制，但仍建议如实写：没跑的门禁、没覆盖的场景、已知风险，没有就写「无」。

正文骨架用 `.github/pull_request_template.md`，不要自己另起结构。**不要自己合并**：合并由 Lead 做。

### 5.1 `Refs` 还是 `Fixes`（别写出假绿）

| 情况 | 用哪个 | 后果 |
|---|---|---|
| 验收判据**已实测达成**（命令跑过、数字对得上） | `Fixes #N` | 合并时自动关闭 issue |
| 部分交付 / 待 reviewer 复算 / 待设备验证 / 判据未跑 | `Refs #N` | issue 保持 open，等后续 PR |
| 只是想提一下关联 | `Refs #N` | 同上 |

规则：**验收判据没实测达成时只能写 `Refs`**。写 `Fixes` 却没跑判据 = 制造假绿，
issue 会在合并瞬间被关掉而实际没做完。二选一，不要两行都留。

## 6. 验证：远程 CI + 本地证据评论（两层）

### 6.1 远程 CI：`.github/workflows/pr-checks.yml`（分两层：便宜检查 + 切片子集）

远程分两层，分级细则见 [`docs/ci-tiering.md`](docs/ci-tiering.md)：

- **`cheap-checks`**：不需要任何编译器的便宜检查（下表）。
- **`slice-subset`**：3 条代表切片的 apk2hap 门禁子集。`ubuntu-latest` 装 JDK 17 + kotlinc 2.4.21 + Node 22；
  `refs/` 随仓入库，上游按 `UPSTREAM.lock` 的 commit 现 clone，CLI 按 workflow 里的 `APK2HAP_SHA` 现构建；
  跑 `bash scripts/ci-slice-subset.sh`，判据 fail-closed（gate rc=0 且 `pass=true`、`counts.fail=0`、`counts.skip=0`、`counts.ran>=1`）。
  自 2026-12-13 起按**路径过滤**触发（`changes` job）：`cases/**`、`entry/src/main/ets/{data,logic}/**`、
  `scripts/gate-*` 命中才跑（另含 fail-closed 例外 `scripts/ci-slice-*`、`UPSTREAM.lock`、`refs/**`）；
  纯 UI/文档 PR 跳过（Skipped 不算失败）。

| 检查 | 命令实质 | 失败含义 |
|---|---|---|
| 工作区洁净 | `git diff --check <base>...HEAD` | 尾随空格 / 冲突标记残留 |
| JSON 解析 | `jq empty` 遍历 `cases/**/*.json` 与 `agents/**/*.json` | `case.json`/`golden.json`/门禁注册写坏 |
| YAML 解析 | `yaml.safe_load` 遍历 `*.yml`/`*.yaml` | Issue Forms 或 workflow 语法错（模板会不出现） |
| Shell 语法 | `bash -n` 遍历 `*.sh` | 脚本语法错 |
| Node 语法 | `node --check` 遍历 `*.mjs`/`*.cjs` | 脚本语法错 |
| case 目录完整性 | `case.json`+`golden.json` 存在、`id`==目录名、非 runner case 的 `stages` 非空、有 `src/` 就必须有 `prepare.mjs` | 语料目录残缺 |
| UI 门禁（颜色棘轮） | `node scripts/check-ui.mjs`：`ui/**`（除 `theme/**`）内联 hex / `Color.White|Black` 直用计数 ≤ 基线（只降不升） | 新增颜色字面量债 |
| PR 正文 | 含 `Goal:`/`Fixes`/`Refs #N` 关联行（「未验证项」自 2026-12-13 起不再强制） | 正文缺关联行 |
| 切片门禁子集 | `scripts/ci-slice-subset.sh`（3 条 case 的 prepare→golden→replay→fidelity→adapt） | 这 3 条切片的 golden/fidelity 不再等价 |

2026-12-13 简化口径（#183）：原 UI 双门禁（令牌门 + 组件门）合并为 `scripts/check-ui.mjs`——颜色强制（基线棘轮只降不升），字号/圆角/间距**几何字面量解禁**（组件内部自有几何，逐处棘轮的维护成本高于收益）；toast 收编/手拼返回键/深嵌套/同名 struct 四项结构判据**未搬**（实测它们在 `check-no-dup.mjs`：toastDirect/uiBackKey/uiHandcraftLayout/uiDupStruct，判据唯一不复制）。

已知边界：`cheap-checks` 与 `slice-subset` 都**不能**代替 `arktsErrors=0`、全量 `verify-fidelity`（55 条池）或真机点检；
`slice-subset` 只覆盖 3 条代表 case，**通过 ≠ 全量等价**。l0/l2/l3 仍在本机跑（§6.2）。
CI 绿 ≠ 等价性达标；等价性只认 golden + `verify-fidelity`（`AGENTS.md` §4.1）。


### 6.2 本地门禁 → 贴回 PR（合并前置）

环境先置好（`HVIGOR_HOME` 必须显式给，否则含 `${hvigor}` 的 stage 会静默 SKIP，SKIP 不算过）：

```bash
export PATH=$HOME/.local/bin:$PATH
export OHOS_BASE_SDK_HOME=/opt/deveco-sdk/openharmony-sdk
export HVIGOR_HOME=$PWD/.ohos-tools/node_modules
```

按改动面选档（四档从便宜到贵固定顺序 L0 → L1 → L2 → L3，详见 `README.md`「怎么构建」）：

| 改了哪里 | 至少跑 | 要贴的原始数字 |
|---|---|---|
| 只改文档/脚本 | `git diff --check`、`node --check` / `bash -n` | 退出码 0、无输出 |
| 改了 `cases/**` | `node scripts/gate-harmony-slice.mjs --changed --json` | `counts={ran,pass,fail,skippedCached}`、`pass=true`、`counts.ran>=1`（全部命中缓存即 `ran=0` 时判红，#422） |
| 改了产品树（`entry/` 等） | 再加 `node scripts/gate-harmony-reach.mjs --product-tree --json` | `arktsErrors=0`、`hvigorExitCode=0` |
| 动了签名/打包/依赖 | 再加 `bash scripts/test-tier.sh l0` | `arktsErrors=0`、`compile=ok`、`package=ok` |

| 改了产品树里被 case 依赖的文件（`entry/` `cmp/` `kmp/` `AppScope/`） | `node scripts/check-case-pin-drift.mjs --changed` | `pass`、`casesAffected`、`findings`（`class`/`staticExecBreach`）；判红即该 case 的产品 sha 钉或重放清单已过期 |

产品依赖漂移（#402）：`scripts/check-case-pin-drift.mjs` 是切片门禁的**前置** —— 依赖过期时 case 的绿可能是拿旧代码比出来的假绿。
`--changed` 只看本次改动触及的产品文件并列出受影响 case；全量模式对「未钉依赖」只 warn，`--changed` 下对本次改动触及的未钉依赖判红。
处置两档：脚本静态可证的只有执行面断裂（`manifest-gap`/`dep-missing`，属「行为已变」）；只有 sha 漂移时不替人下结论 —— 复跑该 case，绿＝刷新 sha 钉（golden 不重产），红＝按「行为已变」重产 golden。
语义边界（判据主源）：`check-no-dup.mjs` 管重复族债务棘轮、`gate-harmony-slice.mjs` 管行为等价，本脚本只管依赖漂移；单源写在脚本头部注释。

跑完用一条命令把**原始行**贴成 PR 评论：

```bash
bash scripts/report-pr-evidence.sh --pr <N>               # 默认只跑 l0
bash scripts/report-pr-evidence.sh --pr <N> --tiers l0,l1  # 改了 cases 时加 l1
bash scripts/report-pr-evidence.sh --pr <N> --dry-run     # 只看要贴的 Markdown，不发评论
```

脚本做的事：串行跑 `scripts/test-tier.sh <tier>` → 把退出码与 `[l0] PASS arktsErrors=… compile=… package=…`
这类原始行汇成 Markdown → `gh pr comment <N> --body-file -` 贴到 PR；日志落 `.tmp-work/reports/evidence-*.log`。

**合并前置（两条都要满足）**：

1. PR 下有一条由 `report-pr-evidence.sh` 生成的证据评论，且档位退出码全 0；
2. reviewer（或 Lead）复算 accept——只需看评论里的数字与改动文件清单，不逐行读 diff（第 9 节）。

规则：**没有数字的「已完成」不验收**（`docs/PIPELINE.md` 硬性规则 9）。复述别人跑的数字要注明来源，
不要把自己的推测写成实测。

## 7. main 服务端强制：Rulesets（2026-12-14 起，#268）

本仓曾是 **private 仓 + 免费账号**，GitHub 分支保护实测 403（历史存档见下）；GitHub 已把 Rulesets
开放给私有仓（2025-04 起），**#268 起对 main 建有 ruleset：PR-only 是服务端强制，不再只靠自觉**。
ruleset 内容、required checks、标签与模板口径的**唯一规范主源是 §18「平台侧治理」**。

历史实测（存档，别再当现状引用）：

```
$ gh api repos/Han-Haocheng/legado-harmony/branches/main/protection
gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)
# body: {"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}
```

- 现在可以写「main 已由 ruleset 强制 PR-only」，但必须引用 §18 的 ruleset 名与读回命令，不凭记忆断言。
- ruleset 变更本身走 PR：改 `.github/rulesets/main-pr-only.json` → PR 合并 → 按 §18.1 命令应用到远端。

## 8. 已推送的历史不回改、不强推

- 已经推到远端的提交**不 rebase、不 amend、不 squash 重写**，要改就往上加新提交。
- 禁止 `git push --force` / `--force-with-lease` / `--mirror` / `push origin +refs/...`。
- 禁止 `git filter-repo`、`filter-branch`、`rebase -i` 改写已推送范围。
- 例外只有一种：Lead 明确要求整理某段历史，并在 PR/issue 里写明范围与原因。
- 同理**不许删别人的分支**；自己推的分支在合并后由合并者处置。

## 9. Review 只看结论，不逐行读 diff

本仓的 Lead 口径：**review 只看结论与证据**——改动文件清单、证据评论里的原始数字、未验证项、有没有越界改文件；
不逐行通读 diff。这条对 PR 作者的含义是：

- PR 正文与证据评论必须**自证**：只看它们就能判断「改了什么、证据是什么、还有什么没验」。
- 结论与证据不符（比如贴了绿数但命令是别的分支跑的）比代码错更严重，会被直接打回。
- 作者要主动声明**范围外文件**：`gh pr view --json files` 的文件清单要和自己说的一致。

## 10. 不可碰的文件与写域

下面这些在普通 PR 里**一律不动**：

| 路径 | 为什么 |
|---|---|
| `refs/**` | 冷 refs 是等价性证据真身（闭包源码、golden），改它等于改证据 |
| `cases/*/golden.json`、`cases/*/actual.json` | golden 是判据，禁止改 golden 迁就实现（`docs/s-tier-slice-loop.md` 步 9） |
| `.agents/**`、`agents/gates/*.json` 的口径字段 | 台账与门禁判据，改它属于口径变更，要单独 issue + Lead 裁决 |

口径变更（判据、闸门、失败回退）必须**同时**改 `docs/PIPELINE.md` 与 `docs/arkts-three-layer-spec.md`，
再改引用它们的 `docs/s-tier-slice-loop.md`；只改一处等于制造两份互相矛盾的规格。

## 11. 提交信息

用 Conventional Commits：`<type>(<scope>): <中文一句话>`，type 与分支前缀一致。

```
docs: 新增 CONTRIBUTING、Issue Forms 与 PR 模板，README 链接协作流程
fix(gate): gate-harmony-slice 的 --changed 漏掉未跟踪文件
```

- 一个提交一件事；文档与代码改动不混在同一提交里（除非它们属于同一条 issue 的同一处改动）。
- 提交前 `git status --porcelain` 再过一遍，别把 scratch 目录（`.tmp-work/`、`out/`、`.dsh-ops/`）带进去。
- **末段必须带 `Fact:` trailer 块**：每行一条单行 JSON，`v/kind/id/verdict/tree/at/cmd` 必填，单行 ≤300 字节，`kind` 取 10 个枚举之一。契约、7 条反例与检索 CLI 见 `docs/commit-facts.md`（该文件当前在本分支 `efdf6db` 上）。三条放置硬规则：**必须有标题行**、**`Fact:` 块必须是最后段落**（`Evidence:` 等正文放它之前）、**`Fact` 行之间不许空行**——违反任一条，`git` 会**静默**抽不到，事实等于没写。

## 12. 常见错误

| 错误 | 后果 | 正确做法 |
|---|---|---|
| `git push origin main` | 违反本流程，历史里留下无 PR 的提交 | 推分支 + 开 PR |
| 判据没跑就写 `Fixes #N` | issue 被自动关闭，实际没做完（假绿） | 未达成写 `Refs #N` |
| PR 正文只写「已通过」 | 无数字不验收，直接打回 | 贴命令与原始输出，或跑 `report-pr-evidence.sh` |
| 分支从别的 feat 分支切 | 把别人的未合并改动带进 PR，diff 变脏 | 一律从 `main` 切 |
| `git add -A` | 把 scratch / 别人的改动提交进去 | 按路径 `git add <file>` |
| 一个 PR 顺手改了别的 issue 的文件 | 范围外改动，review 无法只看结论 | 拆 PR 或拆 issue |
| 用自己的分支 rebase 后强推 | 违反「已推送历史不回改」，评论与 review 锚点全丢 | 加新提交 |
| Issue Form 改完没校验 YAML | 模板在 GitHub 上不出现，等于没有模板 | `python3 -c 'import yaml,sys;yaml.safe_load(open(sys.argv[1]))' <file>` |

## 13. 引用

- 门禁四档与环境变量：[`README.md`](README.md)「怎么构建」「门禁」
- 九阶段与硬性规则：[`docs/PIPELINE.md`](docs/PIPELINE.md)
- 三层划分与验收判据：[`docs/arkts-three-layer-spec.md`](docs/arkts-three-layer-spec.md)、[`AGENTS.md`](AGENTS.md)
- 切片循环与铁律：[`docs/s-tier-slice-loop.md`](docs/s-tier-slice-loop.md)
- 远程检查：[`.github/workflows/pr-checks.yml`](.github/workflows/pr-checks.yml)
- 证据评论脚本：[`scripts/report-pr-evidence.sh`](scripts/report-pr-evidence.sh)

## 14. run_code 长文本纪律（#193 治理批）

任何代理在 DSH 会话里用 `gh --body` 等方式提交长文本（issue/PR 正文、评论）或写长文件时：

- **内联 heredoc ≤15 行**：超长正文先落 `.tmp-work/`（或 `/tmp`）草稿，再 `--body-file` / `--notes-file` 引用，不在命令行内联全文。
- **反引号与双引号分离**：含反引号的内容走文件引用或单引号包裹，不在双引号字符串里混排，防 shell 命令替换吞内容。
- **同签名失败两次即改写路径**：同一写法连续失败两次不原样重试第三次，改走「落盘 + 文件引用」，并保留两次原始报错。
- **长输出回收**：命令输出 >8KB 落文件回路径，不整块贴回对话。
- **跨程序不传 /tmp**：run_code 各程序沙箱不共享 /tmp，跨程序传文要么内联重写、要么落工作区（`.tmp-work/`）。

## 15. API 签名索引纪律（#193 治理批）

涉及 HarmonyOS SDK API 的实现/排障，按固定链路取签名，禁止凭记忆或旧结论直接写代码：

1. 先查 [`docs/facts/sdk-signature-index.md`](docs/facts/sdk-signature-index.md)（含「已查无」与勘误登记）。
2. 未命中跑 `node scripts/sdk-sig.mjs <符号名>`：在 `{hms,openharmony}/ets/{api,kits}` 的 d.ets 里 grep 声明行 + 向上最近 `@since` + `文件:行`。
3. 字段级/行为级细节才直接翻 d.ets；结论（含勘误与「已查无」）用 `node scripts/sdk-sig.mjs <符号名> --update-index` 回写索引。
4. 旧结论引用必须带 SDK 版本：d.ets 行号随版本漂移（实例：#183 W4「HdsActionBarButton 无 onClick」被 26.0.1 `ActionBarButtonOptions.onClick`（@hms.hds.HdsActionBar.d.ets:175）推翻）。

## 16. issue 标题与标签（#193 治理批）

- issue 标题必须以 `[Goal]` / `[任务]` / `[修复]` / `[分析]` / `[审计]` 之一开头，由 `.github/workflows/issue-lint.yml` 强制：违规自动评论正确格式，并按前缀映射自动补打 type 标签。
- 标签三族判据已随 #268 扩充并以 §18「平台侧治理」为唯一主源：type 增 `type:bug/feat/docs/ci/chore`、domain 增 `domain:reader/rss/discover/bookshelf`、status 增 `status:needs-adjudication`；`automerge` / `no-automerge` 归 PR 自动合并（§5、§18.2 与 auto-merge.yml）。
- 角色工作流五件在 [`agents/skills/`](agents/skills/)（analyst / implementer / reviewer / device / lead-workflow）：派工任务书首行写「先加载 skill: <role>」，子代理回报声明已加载。
- PR 标题沿用 Conventional Commits（§11 与 pr-checks），不经 issue-lint。
- 新任务 issue 创建后必须立即挂为对应 Goal 的原生 sub-issue：先查父 issue 已有 subIssues 防重复，再用 GraphQL `addSubIssue` 挂载（建卡脚本/命令见 [`docs/facts/subissue-migration.md`](docs/facts/subissue-migration.md) 的扫描归组表与 GraphQL 模板）。
## 17. 调度脚本化（dispatch.mjs，#193 治理续批）

调度过程（谁在飞 / 哪批收口 / 下一步）的唯一真源是 **GitHub 事实**（open PR / open issue /
[Project #3](https://github.com/users/Han-Haocheng/projects/3) 板），板只是投影；**调度真值以
[`scripts/dispatch.mjs`](scripts/dispatch.mjs) 的输出为准，不以 Lead 会话记忆为准**（会话断即丢）。

四条纪律：

1. **Lead 派工后必跑** `node scripts/dispatch.mjs state`：确认新开 issue 已在板上、已开的 PR
   让对应 issue 抬进 In Progress。漂移明细会列真值≠板的 issue。
2. **批间收口必跑** `node scripts/dispatch.mjs sync`：默认 dry-run 列出待执行动作（含精确
   `gh project item-edit/item-add` 命令），核对后加 `--apply` 写板。
3. **漂移>0 即修正**：`state` 漂移>0 时退出码 1（可挂 CI），先跑 `sync --apply` 归零再继续派工。
4. **调度动作留痕**：`node scripts/dispatch.mjs log "<动作>"` 追加写
   `.tmp-work/dispatch-log.md`（时间戳+动作，本地不入库）；**不自动发 issue/PR 评论**（避免噪音）。

真值规则：有 open PR 引用（标题/正文 `Refs|Fixes|Closes|Resolves|Goal #N`）的 open issue =
In Progress；open 无 PR = Todo；issue 关闭 = Done；`status:user-test` = 待用户点测、
`status:blocked` = 阻塞（这两档板上无对应列，只披露不计漂移）。`plan` 按 Goal 归组
（issue 正文首行 `Goal: #N`）给派工建议，优先级 type:bug > 阻塞解锁项 > type:task，
In Progress 与待用户点测不重复建议。工具只依赖 gh CLI + node 内置模块。

## 18. 平台侧治理：Rulesets / 标签 / 模板（#268，2026-12-14 起）

> 本节是平台侧治理的**唯一规范主源**：`.github/` 模板、`.github/rulesets/` 与远端 labels/rulesets
> 只是机械配置与指针，语义以本节为准。workflow 本体（`.github/workflows/*`）不在本节改写范围。

### 18.1 main 分支 ruleset（服务端强制）

- ruleset 名 `main-pr-only`：target=branch、enforcement=active、作用域 `~DEFAULT_BRANCH`（main）、
  **不配任何 bypass**（管理员同样受限）。
- 落地实测（#268）：POST 体里 `pull_request` 规则**不带 `parameters`**——带任何参数组合都 422
  `Invalid property /rules/2: data matches no possible input`；省略后服务端默认即
  「免审 `required_approving_review_count=0` + 三种合并方式全允许」，以 GET 读回为准。
- 规则四件：`deletion`（禁删 main）、`non_fast_forward`（禁强推/回改已推送历史，与 §8 同口径）、
  `pull_request`（一切变更必须经 PR 合并；免审 `required_approving_review_count=0`，单人仓可自合）、
  `required_status_checks`（见下）。直推 / 删分支 / 强推 main 被服务端拒绝。
- required checks 用 workflow 的**真实 check 名**（不是 job id）：
  `cheap-checks（无鸿蒙工具链）`、`slice-subset（3 条代表切片 · fail-closed）`。
  `changes`（slice-subset 触发判定）是内部路由 job，不设 required；slice-subset 被路径过滤跳过时
  平台按 skipped=通过 处理（与 pr-checks.yml 头注「Skipped 不算失败」同口径）。
- 定义文件入库 `.github/rulesets/main-pr-only.json`（GitHub API POST 体原样，仓内即真源）。
  **变更 ruleset 走 PR**：改该文件 → PR 合并 → 应用到远端：
  `gh api -X POST repos/Han-Haocheng/legado-harmony/rulesets --input .github/rulesets/main-pr-only.json`；
  更新既有 ruleset 先 `gh api repos/Han-Haocheng/legado-harmony/rulesets` 取 id，
  再 `gh api -X PATCH repos/Han-Haocheng/legado-harmony/rulesets/<id> --input <同一文件>`。
- 读回验证：`gh api repos/Han-Haocheng/legado-harmony/rulesets`（列表）/
  `gh api repos/Han-Haocheng/legado-harmony/rulesets/<id>`（详情）。

### 18.2 标签表（`gh label list` 判据主源）

| 组 | 标签 | 判据 / 用途 |
|---|---|---|
| PR 门控 | `automerge` | auto-merge.yml 门控：非 draft + 打上该标签（且无 `no-automerge`）→ 等 `cheap-checks（无鸿蒙工具链）` 在**当前 head sha** 上 success 后自动合并（`gh pr merge --merge`）并删远端分支 |
| PR 门控 | `no-automerge` | 显式豁免自动合并 |
| type | `type:bug` / `type:feat` / `type:docs` / `type:ci` / `type:chore` | 变更类型；与既有 `type:goal`/`type:task`/`type:analysis`/`type:audit`/`bug` 并存，issue-lint 的映射标签是兼容层，新 issue 以 `type:*` 为准 |
| domain | `domain:ui` / `domain:data` / `domain:logic` / `domain:reader` / `domain:rss` / `domain:discover` / `domain:bookshelf` | 三层归属域；既有 `domain:build`/`domain:device`/`domain:docs`/`domain:deps` 保留 |
| status | `status:blocked` / `status:needs-adjudication` | 阻塞 / 候选待裁决；既有 `status:deferred` / `status:user-test` 保留 |

- 现存 issue/PR 的历史标签**不改判**（不做批量重打；§17 dispatch.mjs 的真值规则不受影响）。

### 18.3 issue 模板与标题前缀

- 模板：`.github/ISSUE_TEMPLATE/{bug,feature,task,docs}.yml` + `config.yml`
  （`blank_issues_enabled: false`，只能从模板建 issue）。
- **标题前缀白名单以 issue-lint.yml 实际行为为准**：`[Goal]` / `[任务]` / `[修复]` / `[分析]` / `[审计]`。
  表单 title 预置：bug→`[修复] `、feature→`[任务] `、task→`[任务] `、docs→`[任务] `。
  #268 提议的 `[缺陷]`/`[功能缺口]`/`[治理]`/`[评估]` 是同义别名（`[缺陷]`≡`[修复]`，其余≡`[任务]` 类），
  不进表单 title——workflow 本体不改，模板必须与其实际白名单一致。
- issue-lint 按前缀自动补打映射标签（`[修复]`→`bug`、`[任务]`→`type:task` 等）；表单同时预置
  `type:*`，两者并存时以表单预置为准，旧标签属兼容层（不追溯清理）。
- 正文最小节：复测步骤 / 证据 / 要求 / 验收（四个表单都含可复算验收判据字段）。

### 18.4 PR 模板与 automerge 互链

- `.github/pull_request_template.md` 四节：**关联 issue / 改动面 / 证据 / 未验证项**。
- 关联行规则见 §5.1（判据实测达成 `Fixes #N`，否则 `Refs #N`）；cheap-checks 校验正则
  `(Goal|Fixes|Refs|Closes|Resolves):? #[0-9]+`（2026-12-13 简化口径，「未验证项」降为建议节）。
- 自动合并互链：`automerge` / `no-automerge` 语义见 §18.2；合并方式是 **merge commit**
  （auto-merge.yml `gh pr merge --merge`），§1/§3.1 历史文案里的「squash」措辞已按 workflow
  实际行为校正（随本 PR 修正）。
