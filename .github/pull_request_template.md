<!-- 规则见 CONTRIBUTING.md。合并由 Lead 做：提交者不点 merge。 -->

Refs #    <!-- 未实测达成时只写这行 -->
Fixes #   <!-- 只有「验收判据已实测达成」才写这行；两行二选一，删掉不用的那行 -->

> **关联规则（别写错）**：`Fixes #N` 会在合并时自动关闭 issue。验收判据**没有实测达成**时只能写 `Refs #N`
> （部分交付、待 reviewer 复算、待设备验证），并让 issue 保持 open 等后续 PR。写 `Fixes` 却没跑判据 = 制造假绿。

## 变更范围

- 改了哪些文件/目录：
- 对应 issue 的哪一条要求：
- 明确**没有**改的东西（含范围外文件清单核对：`gh pr view --json files`）：

## 验证（命令 + 原始数字）

> 只写「已通过」不算证据。远程 CI（`pr-checks`）只覆盖不需要鸿蒙工具链的检查；
> 编译与门禁必须本机跑，并用 `bash scripts/report-pr-evidence.sh --pr <N>` 贴成证据评论。

| 命令 | 结果 | 证据路径 |
|---|---|---|
| `git diff --check` | | |
| `node --check <file>` / `bash -n <file>`（改了脚本时） | | |
| `bash scripts/test-tier.sh l0` | `arktsErrors=? compile=? package=?` | `.tmp-work/reports/l0.log` |
| `node scripts/gate-harmony-slice.mjs --changed --json` | `counts={ran,pass,fail,skippedCached}` | `.tmp-work/reports/…` |
| `node scripts/gate-harmony-reach.mjs --product-tree --json` | `arktsErrors=? hvigorExitCode=?` | `.tmp-work/reports/…` |
| `gh run list --workflow pr-checks.yml`（远程 CI） | `success / failure` | PR 的 Checks 页 |

```
（原始输出关键行粘贴处：保留 counts= / arktsErrors= 这类数字行）
```

## 未验证项（必填）

没有就写「无」。有就写清：哪条门禁没跑、为什么（缺 SDK / 缺本地产物 / 时间预算 / 需真机）、影响面多大。

```
无
```

## 是否动 refs/ 或 golden（必填：是 / 否 + 理由）

- 答案：否
- 若为「是」：动了哪些文件、为什么改（改 `cases/*/golden.json` 必须有 Lead 同意的理由，禁止改 golden 迁就实现）：

## 是否改产品树 entry/（必填）

- 答案：否
- 若为「是」：改了哪些文件、属哪一层（数据面 1:1 / 前端面重设计 / 渲染核心纯计算），并贴 `arktsErrors=0`：

## 合并前自检

- [ ] 分支名符合 `<type>/issue-<N>-<slug>`，从 `main` 切出
- [ ] 关联行按上面的规则选了 `Fixes` 或 `Refs`（不是两行都留）
- [ ] PR 下有一条由 `scripts/report-pr-evidence.sh` 生成的证据评论，或已说明为什么不需要
- [ ] 没有直推 `main`、没有 force push、没有回改已推送历史
- [ ] 知道本 PR 由 Lead squash 合并，自己**不点 merge**
