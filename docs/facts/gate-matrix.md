# 门禁矩阵复核（独立重跑 28 条切片）

树 sha：`harmony/ohos7 @ a656fcef6`｜日期：2026-11-28｜状态：**实测（逐条串行，`--case` 单跑 28 次）**｜证据落盘：`.refs/lead/slice-gate2.json`（全量一括复算 `counts={pass:28,fail:0}`、`durationMs=164698`）、`.refs/lead/g3.json`（单 case 冒烟 `--case regex-cast-store`、`durationMs=6912`）

## 命令

```bash
node harmony/scripts/gate-harmony-slice.mjs --case <id> --refs <可写副本> --json
```

- 逐条串行执行 28 次，一次一个 `--case`，不并行。
- 脚本的全量语义有两种：带 `--json` 但不带 `--case`、且工作区没有命中 `harmony/cases/<id>/` 的改动时**回退全量**（本轮也跑过一次，即 `.refs/lead/slice-gate2.json`）；`HARMONY_SLICE_ALL=1` 会**连带 3 条非切片**（`js-ts`、`js-ts-yoga`、`legado`），故本页清点按 `--case` 逐条做，不用该 env。

## 结论

| 项 | 值 |
|---|---|
| 总 case 数 | **28** |
| gate PASS | **28 / 28** |
| gate FAIL | **0** |
| 逐条 counts | 25 例 `{pass:5,warn:0,fail:0,skip:0}`、3 例 `{pass:6,warn:0,fail:0,skip:0}` |
| `pass=6` 的 3 例 | `book-knowledge-repository`、`check-book-content-quality-usecase`、`default-manga-reader-session`（各多一个 `diff:PASS`） |
| 逐条串行 wall | **220s** |
| 最慢单 case | `read-bookmark-delegate` **14s** |
| 覆盖范围 | 只覆盖**行为 / 等价门禁**；**不覆盖 reachability**（reach 需 SDK + hvigor，本轮未跑） |

## 逐条明细（28 条，2026-11-28 实测）

| case | pass | counts | 备注 |
|---|---|---|---|
| `ai-chat-repository` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `ai-sse-utils` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `ai-task-manager` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `book-image-file-store` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `book-knowledge-repository` | 6 | `pass:6,warn:0,fail:0,skip:0` | pass=6，多一个 `diff:PASS` |
| `cache-download-repository` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `cache-download-state-store` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `cast-syntax-store` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `check-book-content-quality-usecase` | 6 | `pass:6,warn:0,fail:0,skip:0` | pass=6，多一个 `diff:PASS` |
| `concurrent-rate-limiter` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `coroutine` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `default-manga-reader-session` | 6 | `pass:6,warn:0,fail:0,skip:0` | pass=6，多一个 `diff:PASS` |
| `http-tts-synthesis-limiter` | 5 | `pass:5,warn:0,fail:0,skip:0` | 上一版标「在制」被排除，本轮入列 |
| `latest-chapter-scheduler` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `manga-export-writer` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `okhttp-utils` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `progress-manager` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `read-aloud-audio-store` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `read-bookmark-delegate` | 5 | `pass:5,warn:0,fail:0,skip:0` | 最慢 14s（逐条串行） |
| `read-record-alias-delegate` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `reader-session` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `regex-cast-store` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `resolve-bookshelf-conflict-usecase` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `rss-repository` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `rule-big-data-help` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `translation-cache-repository` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `translation-manager` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |
| `whole-book-page-coordinator` | 5 | `pass:5,warn:0,fail:0,skip:0` |  |

## 已知口径 / 限制（引用本页数字时必须一起引用）

1. **`--refs` 指向 `.refs` 的可写副本**：`b1` 2.0M / `b2` 15M / `s1` 2.9M / `s2` 172K 是复制出来的，其余是指回只读 `.refs` 的符号链接。闭包内容与真身逐字节一致，但**字面 `.refs` 原路径未复跑**——不要写成"在 `.refs` 原地复跑过"。
2. **跳过 4 条非切片**：`js-ts`、`js-ts-yoga`、`legado`、`_shared-stubs`（`scripts/gate-harmony-slice.mjs` 首部注释：runner case、带整仓 acceptance 的 case、共享桩夹具）。28 条是切片数，不是 `harmony/cases/` 下的目录总数。
3. **只覆盖行为 / 等价门禁，不覆盖 reachability**：进产品判据是 `arktsErrors === 0`（见 `facts/product-integration-pilot.md`），本轮未跑，不得用 28/28 推断"能进产品"。
4. **本轮未重跑 `verify-fidelity`**：`.refs/lead/slice-gate2.json` 的 `case.ts` 步骤只记 `counts`；fidelity 100% / missing 0 的逐 case 数字是 2026-11-23 那一版的读数（见文末留档），不能写成"2026-11-28 复核过 fidelity"。
5. **两个耗时不是一回事**：逐条串行累计 **220s**（28 次进程冷启动）与全量一括 `durationMs=164698`（约 165s，单次调用）是两种调用方式，不可互换或相加；`read-bookmark-delegate 14s` 属逐条串行那次。
6. **结构覆盖率不在本页**：结构口径见 `facts/conversion-progress.md`（20.5% 行 / 17.0% 文件），两口径不得合成一个数（`harmony/AGENTS.md` §4.3）。

## 历史快照

- 上一版快照 **27/27 @2026-11-23**（原文整段留档于本页末，未删改任何行）。
- 相对上一版的差量：新增 `http-tts-synthesis-limiter`（上一版标「在制」排除，本轮入列并 PASS），27 → 28。
- 本页现行数字为 2026-11-28 的 **28/28**，与 27/27 不得混用。

## 上一版留档（2026-11-23，27/27）——原文照录

> 以下为 2026-11-23 快照原文（来源 `.refs/b2/gate-matrix.md`），数字属历史；与上方 28 条冲突时以上方为准。除把内嵌的一级标题降级为三级、加本段说明外，未删改任何行。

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

### 上一版原始矩阵（全文，27 条切片；原一级标题「门禁矩阵（27 条切片 case 独立复核）」已降级）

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