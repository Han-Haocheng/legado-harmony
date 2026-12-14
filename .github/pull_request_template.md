<!-- 规范主源：CONTRIBUTING.md「§18 平台侧治理」；本文件只是机械配置。合并由 Lead 做（或 automerge 标签门控），提交者不点 merge。 -->

Refs #    <!-- 未实测达成时只写这行 -->
Fixes #   <!-- 只有「验收判据已实测达成」才写这行；两行二选一，删掉不用的那行 -->

> **关联规则（别写错）**：`Fixes #N` 会在合并时自动关闭 issue。验收判据**没有实测达成**时只能写 `Refs #N`
> （部分交付、待 reviewer 复算、待设备验证），并让 issue 保持 open 等后续 PR。写 `Fixes` 却没跑判据 = 制造假绿。
> pr-checks 的 cheap-checks 会校验关联行（`Goal|Fixes|Refs|Closes|Resolves` + `#N`），缺了判红。

## 关联 issue

<!-- 对应 issue 的哪一条要求；分支从 main 切出（命名见 CONTRIBUTING §2/§3.1） -->

- 对应 issue / 要求条目：
- 分支：

## 改动面

<!-- 改了哪些文件/目录；明确没有改的东西（范围外核对：`gh pr view --json files`）。
     动了 `refs/**`、`cases/*/golden.json`、产品树 `entry/` 必须逐条写明并给理由（改 golden 迁就实现 = 直接打回） -->

- 改动清单（文件/目录）：
- 对应 issue 的哪一条要求：
- 明确**没有**改的东西：
- `refs/**` / golden / `entry/**`：否（如是，逐条写明文件与理由）

## 证据（命令 + 原始数字）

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

```text
无
```

<!-- 自动合并互链：打 `automerge` 标签且非 draft → auto-merge.yml 等 `cheap-checks（无鸿蒙工具链）` 在当前 head sha 绿后合并（merge 方式）并删分支；不要自动合并打 `no-automerge`。判据唯一主源：CONTRIBUTING §18。 -->
