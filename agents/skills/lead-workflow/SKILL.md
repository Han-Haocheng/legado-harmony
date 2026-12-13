---
name: lead-workflow
description: legado-harmony lead-workflow 角色工作流（#183 治理固化）。派工任务书首行写「先加载 skill: lead-workflow」，子代理按本流程执行并回报已加载。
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
