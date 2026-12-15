---
name: implementer
description: "legado-harmony implementer 角色工作流（#183 治理固化）。派工任务书首行写「先加载 skill: implementer」，子代理按本流程执行并回报已加载。"
---

# implementer（实现角色工作流）

对应 #183【治理新增：角色工作流强制化】；写域与验收判据以任务书为准，本文件只固化流程。

## 流程

1. **读任务 issue**：把范围、写域、验收命令逐条抄成自查清单；不理解先问，不猜。
2. **find-reuse 查重**：动手前 `node scripts/find-reuse.mjs <能力关键词>`；命中就复用或替换，未命中先登记 `docs/facts/reuse-index.json` 再实现（AGENTS.md §5.1 替换即删除）。
3. **签名索引链**：涉及 SDK API 先查 `docs/facts/sdk-signature-index.md` → `node scripts/sdk-sig.mjs <符号>` → 需要时翻 d.ets → 结论 `--update-index` 回写（CONTRIBUTING「API 签名索引纪律」）。
4. **分批提交、崩溃续跑**：大改动小步 commit（按批次），崩溃后从最后一批续跑；`git add` 按文件清单定点，禁 `git add -A`。
5. **门禁**：跑任务书指定的门禁；1:1 面判据见 AGENTS.md §4.1，产品面 §4.2，脚本类改动至少 `node --check`。
6. **PR**：从 `origin/main` 切分支（或任务书指定 worktree），push 开 PR；正文含 `Refs #<N>`、「未验证项」节与 dsh badge；打 `automerge` 走 auto-merge 轮询（three-green），**禁 `gh pr merge` 直合**。
7. **禁设备点测**：装机与点检归 device 角色，不在本流程内。

## 铁律

- 禁碰任务书写域外文件；提交前 `git status --porcelain` 逐条核对归属。
- 卡 30 分钟无进展回报 blocked（附卡点与已试动作）。
