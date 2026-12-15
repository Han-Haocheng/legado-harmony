---
name: lead-workflow
description: "legado-harmony lead-workflow 角色工作流（#183 治理固化）。派工任务书首行写「先加载 skill: lead-workflow」，子代理按本流程执行并回报已加载。含 Lead 六步（建 issue→分析→实现→PR→CI→合并删分支）与 GitHub 项目管理面：Goal 卡与原生 sub-issue、调度真值（node scripts/dispatch.mjs state|plan|sync [--apply]|log；Project #3 板只是投影）、Status 真值映射与在飞 ≤3、Project 内置 workflow 的覆盖与不可覆盖、每轮收口与失败模式。派工取活、建 Goal 卡、看板漂移、批间收口时加载；Status 判据主源是 CONTRIBUTING.md §16/§17，本技能只给操作步骤。"
---

# lead-workflow（Lead 六步流程）

对应 #183【治理新增：角色工作流强制化】；全局角色与派工约束见用户级 AGENTS.md 一节。

## 六步

1. **建任务 issue**：标题带前缀（`[Goal]`/`[任务]`/`[修复]`/`[分析]`/`[审计]`，issue-lint 门禁强制），正文含目标、写域、验收判据（命令 + 期望数字）。
2. **分析**：派 analyst 出候选 + 证据；裁决放行后才动代码。
3. **实现**：派 implementer，**写域互斥**；共享文件（注册表、常量表）串行改，或由固定一人负责。
4. **PR**：一 issue 一分支一 PR（CONTRIBUTING §1–§5），正文 `Refs`/`Fixes` + 「未验证项」；打 `automerge` 走轮询合并。
5. **CI**：pr-checks 绿（cheap-checks + slice-subset）才合；红按领域打回原实现者。
6. **合并删分支**：squash 合并后删远端分支，台账记 branch → main（经远程 PR）。

## 调度铁律

- **写域互斥**：并行子代理写域不相交；必须同写一个文件的任务串行。
- **并发上限 3–4**：在跑 + 新派 ≤4，超限先停最低价值车道并把「待重派」写进回报（AGENTS.md §9）。
- **崩溃续跑**：大任务分批提交；子代理崩溃后按最后一批续派，不从头重来。
- **blocked 处置**：子代理报 blocked 即换角度重派或升级用户，不硬等。

## GitHub 项目管理面（Goal 卡 / Project #3 看板 / 收口）

> 判据主源是 CONTRIBUTING.md §16（issue 标题/标签）与 §17（调度脚本化）；本分节**只写操作步骤**，不复述判据。三张事实源：GitHub 事实（open issue / open PR / CI）＝真源；Project #3 板（https://github.com/users/Han-Haocheng/projects/3）＝投影；scripts/dispatch.mjs 输出＝事实的机读出口。

前置（本机 gh 的缓存目录要落在工作区内，不设会报缓存/权限错）：

```bash
export XDG_CACHE_HOME=/mnt/d/Project/legado-harmony/.tmp-work/ghcache
```

### 目标设计（Goal 卡 + 原生 sub-issue）

- Goal = issue，标题 [Goal] 开头，打 type:goal，正文写目标/写域/退出判据（命令 + 期望读数）；**不引入 milestone**。
- 子任务 = 普通 issue，正文**首行**写 Goal: #N——plan 按首行归组，写在别处等于没挂。
- 建完立即挂原生 sub-issue，**先查后挂**（重复 addSubIssue 会产生重复子项）；模板与防重见 references/subissue-graphql.md（指针，正文单源在 docs/facts/subissue-migration.md）；父已关闭的引用只统计、不挂。
- 退出判据三件套：子项全部关闭 + 父 subIssues.totalCount 与归组表一致 + Goal 正文的验收命令实测通过。

### 任务调度（真值 → 取活）

```bash
node scripts/dispatch.mjs state --json    # 真值 vs 板：漂移>0 退出码 1，明细 drifts[] / offBoard[]
node scripts/dispatch.mjs plan            # 取活建议（按 Goal 归组 + 优先级）；空档期用它，不凭记忆挑活
node scripts/dispatch.mjs sync            # dry-run：逐条打印待执行的 item-add / item-edit
node scripts/dispatch.mjs sync --apply    # 真正写板
node scripts/dispatch.mjs log "<动作>"     # 留痕 .tmp-work/dispatch-log.md（本地，不入库）
```

- 优先级 type:bug > 阻塞解锁项（status:blocked）> type:task > 其他（判据 §17）。
- **漂移先归零再派工**：state 漂移 > 0 时先 sync --apply，重跑到 0 再派。
- **三档对照**（取活时看列；判据细节问 §17，此处不复述）：open 且无 PR 引用 = Todo；open 且有 PR 引用 = In Progress；issue 关闭 = Done。status:user-test 与 status:blocked 板上无对应列，只披露。
- **在飞 ≤3**（In Progress 条数，依据 AGENTS.md §9 的并发上限）；超限先停最低价值车道，并把「待重派」写进回报。
- 一 issue 一分支一 PR（feat/<domain>，从 origin/main 切）；PR 正文首行 Fixes #N / Refs #N——这也是板上判 In Progress 的输入。
- 改板只走 sync --apply，不手工在网页上挪列（手工挪不产生事实依据，下一轮 state 会判成漂移）。

### 自动化边界（Project 内置 workflow）

开关位置：Project 页右上角 ⋯ → **Workflows** → 「Default workflows」列表 → 选中 → **Edit** → **Save and turn on workflow**；「Status 与 issue 状态同步」在同一页左侧 Statuses → Sync with issue status，是 Project 设置项，不是 workflow。文档出处：GitHub Docs「Using the built-in automations」。

本板实测（GraphQL projectV2.workflows，2026-12-15 读数：totalCount=6，全部 enabled=true；复算命令见下）：

| # | workflow | 覆盖动作 |
| --- | --- | --- |
| 1 | Item closed | issue/PR 关闭 → Status 置 Done |
| 2 | Pull request merged | PR 合并 → Done |
| 3 | Auto-close issue | item 状态变为 Done 时关闭对应 issue |
| 4 | Auto-add sub-issues to project | 子 issue 自动进板 |
| 5 | Pull request linked to issue | PR 与 issue 关联时抬 In Progress |
| 6 | Item added to project | item 进板时置初始状态 |

- **覆盖**：上述状态迁移与入板都在内置 workflow 里，不需要写 Actions。
- **不可覆盖**：① 板列与「open PR 引用」各自维护——PR 合并后 PR 关闭而 issue 仍 open，事实判 Todo、板可能还停在 In Progress，须 state + sync --apply 收敛；② 本板 workflows 返回里没有 Auto-add to project / Auto-archive items / Item reopened，所以新 issue 自动入板、重开退回 Todo、旧 item 自动归档都不可依赖（入板看 state 的 offBoard 读数）；③ 不引入 PROJECT_TOKEN：Actions 只用默认 secrets.GITHUB_TOKEN（gh secret list 现为空），需要写板时在本机用 gh 凭据执行。

```bash
gh api graphql -f query='query { user(login: "Han-Haocheng") { projectV2(number: 3) { workflows(first: 30) { totalCount nodes { number name enabled } } } } }'
```

### 每轮收口

```bash
node scripts/dispatch.mjs state --json      # 判据：drift=0；>0 先 sync --apply 再重跑
node scripts/dispatch.mjs sync --apply      # 判据：待执行动作 0 条
node scripts/dispatch.mjs log "<本轮收口动作>"
```

人工项：① 关单（PR 正文带 Fixes #N 会随合并自动关，未自动关的 gh issue close <N>）；② 把本轮关闭的子项数与验收读数写进 Goal 的收口评论，不新开 issue；③ 合并后按 AGENTS.md §6 更新对应 facts 页的 sha 与日期。

### 失败模式

| 症状 | 处置 |
| --- | --- |
| gh 报缓存或权限错 | 未设 XDG_CACHE_HOME（见本分节前置） |
| state 退出码 1 | 板漂移 > 0；sync --apply 后重跑 state |
| offBoard > 0 | 新 issue 没进板；sync --apply（长清单见 references/backfill-board-items.md） |
| plan 无建议 | open issue 都在 In Progress 或待用户点测；看 state --json 的 rows |
| 重开后板仍是 Done | 本板返回里没有 Item reopened；sync --apply |
| 子项挂重 | 未先查 subIssues；见 references/subissue-graphql.md |
| PR 合并后 issue 未关 | 正文缺关联行（正则见 CONTRIBUTING.md §18.4）；补写或手工关单 |
| item-edit 报选项不存在 | Status 选项 id 变了；现算见 references/backfill-board-items.md §1 |

支撑件：references/backfill-board-items.md（回填与状态校准的 gh 命令长清单）、references/subissue-graphql.md（指向 docs/facts/subissue-migration.md 的指针）。
