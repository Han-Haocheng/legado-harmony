# 门禁矩阵复核（独立重跑 27 条切片）

树 sha：`harmony/ohos7`｜日期：2026-11-23｜状态：**实测（串行逐条重跑）**｜来源：`.refs/b2/gate-matrix.md`

## 结论

| 项 | 值 |
|---|---|
| 总 case 数 | **27** |
| `case.ts` PASS | **27 / 27** |
| fidelity 100%（用 case 内 actual 复核） | **27 / 27**，missing 全 0 |
| 与 README 声明数字不一致 | **0** |

- 阶段：24 例 `{pass:5}`、3 例 `{pass:6}`（`book-knowledge-repository`、`check-book-content-quality-usecase`、`default-manga-reader-session` 多一个 `diff:PASS`）。
- fidelity 覆盖：最小 9/9 项 / 9 场景（`cache-download-repository`、`cast-syntax-store`），最大 37/37 项 / 12 场景（`read-aloud-audio-store`）。
- `coroutine` 的 `actual.json` 已恢复（18/18 项、12 场景）——此前那次缺文件是 `case.ts` 中断留下的空档，已修复。

## 发现的 5 条口径/措辞差异（不影响数字）

1. 27/27 例 `case.json` 的 fidelity stage 指向 `out/case/<id>/actual.json`，不是 case 内 actual；本次另用 case 内 actual 复核，两者结论一致。
2. README 示例命令 `--actual` 路径不统一：19 例未写、2 例 `out/…`、5 例 `../../.refs/…`、**1 例 `/tmp/actual.json`（按原文不可复现）**。
3. `missing` 四种写法：`MISSING 0` / `missingScenarios=0` / `0 MISSING` / 省略（22 例）。
4. 3 例 fidelity 括号省略「项/场景」字样，只能按位置判读。
5. case 内 golden vs actual：10 例逐字节相同，17 例**仅 JSON 格式不同、结构等价**（canon 比较确认，内容不同 0 例）。

## 原始矩阵（全文）
# 门禁矩阵（27 条切片 case 独立复核）

- 复核时间：2026-11-23 12:22–12:40（Asia/Shanghai）
- case 门禁：node cli/case.ts --case <id> --refs /mnt/d/Project/legado-with-MD3/.refs --timeout 180000 --json（**串行**，逐条执行）
- 保真复核：node cli/verify-fidelity.ts --golden cases/<id>/golden.json --actual cases/<id>/actual.json --json（按任务要求使用 **case 内 actual**）
- 范围：本次 27 条；跳过 js-ts / js-ts-yoga / legado / _shared-stubs（非切片）与 http-tts-synthesis-limiter（在制）

## 矩阵

| case | pass | counts | stage | fidelity（项/场景） | README 声明（项/场景/pass） | 一致 |
|---|---|---|---|---|---|---|
| ai-chat-repository | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 13/13 / 13/13 | 13/13 / 13/13 / 5 | ✓ |
| ai-sse-utils | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 11/11 / 11/11 | 11/11 / 11/11 / 5 | ✓ |
| ai-task-manager | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 32/32 / 10/10 | 32/32 / 10/10 / 5 | ✓ |
| book-image-file-store | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 36/36 / 16/16 | 36/36 / 16/16 / 5 | ✓ |
| book-knowledge-repository | true | pass:6,warn:0,fail:0,skip:0 | 6/6 PASS（6 stage） | 13/13 / 12/12 | 13/13 / 12/12 / 6 | ✓ |
| cache-download-repository | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 9/9 / 9/9 | 9/9 / 9/9 / 5 | ✓ |
| cache-download-state-store | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 11/11 / 10/10 | 11/11 / 10/10 / 5 | ✓ |
| cast-syntax-store | true | pass:5,warn:0,fail:0,skip:0 | 5/5 PASS（5 stage） | 9/9 / 9/9 | 9/9 / 9/9 / 5 | ✓ |
| check-book-content-quality-usecase | true | pass:6,warn:0,fail:0,skip:0 | 6/6 PASS（6 stage） | 34/34 / 13/13 | 34/34 / 13/13 / 6 | ✓ |