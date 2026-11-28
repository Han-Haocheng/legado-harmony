# git hooks（仓内维护，安装到 .git/hooks）

安装：`bash harmony/scripts/install-git-hooks.sh`（在仓库任意位置执行；用 `git rev-parse --git-common-dir`，工作树共用）。

| hook | 作用 | 依据 |
|---|---|---|
| `pre-commit` | 在 `harmony/ohos7` 上直接提交时拒绝；合并提交（存在 `MERGE_HEAD`）放行 | 用户死命令 2026-11-28，见 `harmony/AGENTS.md` §9 |

覆盖开关：`GIT_ALLOW_OHOS7_COMMIT=1 git commit …`（须在提交信息写明原因）。

为什么用 hook 而不是只写文档：规则写在文档里靠自觉，写在 hook 里靠机制。2026-11-28 当天已有数十笔
提交在 `ohos7` 上直接落地，事后才发现——这类规则必须有机械执行面。
