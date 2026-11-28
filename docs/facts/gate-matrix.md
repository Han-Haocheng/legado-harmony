# 门禁矩阵复核（37 条切片独立重跑）

树 sha：`harmony/ohos7 @ 5ff6b70f5`｜日期：2026-11-28｜状态：**实测（逐条串行，`--case` 单跑 37 次，12:03:26–12:06:51，wall 205s）**｜证据落盘：`harmony/.tmp-work/facts-docs2/results/<id>.json`（37 份 gate 报告）、`harmony/.tmp-work/facts-docs2/fidelity/<id>.json`（37 份 verify-fidelity 报告）、运行脚本 `harmony/.tmp-work/facts-docs2/run-gate.sh`

## 命令

```bash
# 0) refs 可写副本（本轮一次性准备，20M）
cp -a .refs/b1 .refs/b2 .refs/s1 .refs/s2 harmony/.tmp-work/facts-docs2/refs/

# 1) 行为门禁：逐条串行，一次一个 --case
node harmony/scripts/gate-harmony-slice.mjs --case <id> \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/facts-docs2/refs --json

# 2) 保真复核（本页 fidelity 列的数字来自这一步，见口径 3）
node tools/arkts-port/cli/verify-fidelity.ts \
  --golden harmony/cases/<id>/golden.json \
  --actual harmony/cases/<id>/actual.json --json
```

- 37 次 `--case` 串行，不并行（kotlinc/javac 不并发多开，见 `s-tier-slice-loop.md` 铁律 4）。
- 脚本的全量语义：带 `--json` 但不带 `--case`、且工作区没有命中 `harmony/cases/<id>/` 的改动时回退全量；`HARMONY_SLICE_ALL=1` 会连带 3 条非切片（`js-ts`、`js-ts-yoga`、`legado`），故本页清点只用 `--case`。

## 结论

| 项 | 值 |
|---|---|
| 切片总数 | **37**（40 个 `case.json` − 3 条非切片，见口径 2） |
| gate PASS | **37 / 37** |
| gate FAIL | **0** |
| 逐条 counts | 34 例 `{pass:5,warn:0,fail:0,skip:0}`、3 例 `{pass:6,...}` |
| `pass=6` 的 3 例 | `book-knowledge-repository`、`check-book-content-quality-usecase`、`default-manga-reader-session`（各多一个 `diff:PASS`） |
| 逐条串行 wall | **205s**（各 case `durationMs` 求和 **203 299 ms**，两种口径见口径 6） |
| 最慢单 case | `whole-book-page-coordinator` **8 928 ms** |
| 最快单 case | `epub-string-util` **1 046 ms** |
| fidelity（case 内 actual，37 条） | **37 / 37 PASS**、`fidelityPct=100`、`missingScenarios=0`、合计 **2 936 项 / 447 场景**、最小 9 项 / 最大 921 项 |
| 覆盖范围 | 只覆盖**行为 / 等价门禁**；**不覆盖 reachability**（见口径 4） |

- 今日新增 9 条：`epub-string-util`、`umd-reader`、`string-utils`、`epub-bom`、`epub-relator`、`epub-metadata`、`epub-media-types`、`chinese-line-breaker`、`cast-markers`，全部 PASS。
- 相对上一版（28/28）：28 + 9 = 37，无 FAIL、无 SKIP；旧 28 条的 `counts` 分布与今日重跑一致（34 例 pass:5 + 3 例 pass:6 未变）。**fidelity 列是本轮首次按 37 条全量复核的口径**——上一版 28/28 页只有 `counts`、没有逐条 fidelity 数字，因此不写「与上一版相同」。

## 逐条明细（37 条，2026-11-28 12:03–12:06 实测）

counts 记为 `pass/warn/fail/skip`；用时为 gate 报告自带的 `durationMs`（含 conventions + case.ts + adapt 三步）；fidelity 为「项/场景」，全部 `100%`、`missing=0`。

| case | gate | counts | 用时 ms | fidelity 项/场景 | 备注 |
|---|---|---|---|---|---|
| `ai-chat-repository` | PASS | `5/0/0/0` | 6580 | 13/13 |  |
| `ai-sse-utils` | PASS | `5/0/0/0` | 7548 | 11/11 |  |
| `ai-task-manager` | PASS | `5/0/0/0` | 5094 | 32/10 |  |
| `book-image-file-store` | PASS | `5/0/0/0` | 5940 | 36/16 |  |
| `book-knowledge-repository` | PASS | `6/0/0/0` | 5487 | 13/12 | 多一个 `diff:PASS` |
| `cache-download-repository` | PASS | `5/0/0/0` | 4892 | 9/9 |  |
| `cache-download-state-store` | PASS | `5/0/0/0` | 5291 | 11/10 |  |
| `cast-markers` | PASS | `5/0/0/0` | 6495 | 210/16 | 今日新增 |
| `cast-syntax-store` | PASS | `5/0/0/0` | 5445 | 9/9 |  |
| `check-book-content-quality-usecase` | PASS | `6/0/0/0` | 6609 | 34/13 | 多一个 `diff:PASS` |
| `chinese-line-breaker` | PASS | `5/0/0/0` | 7034 | 205/19 | 今日新增 |
| `concurrent-rate-limiter` | PASS | `5/0/0/0` | 5111 | 13/13 |  |
| `coroutine` | PASS | `5/0/0/0` | 5977 | 18/12 |  |
| `default-manga-reader-session` | PASS | `6/0/0/0` | 7066 | 27/12 | 多一个 `diff:PASS` |
| `epub-bom` | PASS | `5/0/0/0` | 1048 | 115/10 | 今日新增 |
| `epub-media-types` | PASS | `5/0/0/0` | 1103 | 368/9 | 今日新增 |
| `epub-metadata` | PASS | `5/0/0/0` | 1453 | 293/15 | 今日新增 |
| `epub-relator` | PASS | `5/0/0/0` | 1121 | 921/7 | 今日新增；本页项数最大 |
| `epub-string-util` | PASS | `5/0/0/0` | 1046 | 132/12 | 今日新增 |
| `http-tts-synthesis-limiter` | PASS | `5/0/0/0` | 5063 | 12/9 |  |
| `latest-chapter-scheduler` | PASS | `5/0/0/0` | 6039 | 17/10 |  |
| `manga-export-writer` | PASS | `5/0/0/0` | 5674 | 33/12 |  |
| `okhttp-utils` | PASS | `5/0/0/0` | 7956 | 18/18 |  |
| `progress-manager` | PASS | `5/0/0/0` | 4974 | 32/11 |  |
| `read-aloud-audio-store` | PASS | `5/0/0/0` | 6345 | 37/12 |  |
| `read-bookmark-delegate` | PASS | `5/0/0/0` | 8699 | 15/12 |  |
| `read-record-alias-delegate` | PASS | `5/0/0/0` | 5582 | 15/12 |  |
| `reader-session` | PASS | `5/0/0/0` | 4749 | 13/11 |  |
| `regex-cast-store` | PASS | `5/0/0/0` | 6642 | 13/11 |  |
| `resolve-bookshelf-conflict-usecase` | PASS | `5/0/0/0` | 5823 | 14/12 |  |
| `rss-repository` | PASS | `5/0/0/0` | 6952 | 18/18 |  |
| `rule-big-data-help` | PASS | `5/0/0/0` | 5390 | 31/12 |  |
| `string-utils` | PASS | `5/0/0/0` | 7497 | 77/15 | 今日新增 |
| `translation-cache-repository` | PASS | `5/0/0/0` | 7173 | 10/10 |  |
| `translation-manager` | PASS | `5/0/0/0` | 6537 | 36/14 |  |
| `umd-reader` | PASS | `5/0/0/0` | 2936 | 43/8 | 今日新增 |
| `whole-book-page-coordinator` | PASS | `5/0/0/0` | 8928 | 32/12 | 最慢（8.9s） |

## 口径限制（引用本页数字时必须一起引用）

1. **`--refs` 是 `.refs` 的可写副本，不是字面 `.refs`**：本轮把 `.refs/{b1,b2,s1,s2}` 整目录 `cp -a` 到 `harmony/.tmp-work/facts-docs2/refs`（20M，`du -sh`），门禁的 `--refs` 指向该副本；`.refs` 本身对本会话只读（`touch .refs/../x` → `只读文件系统`），**没有在 `.refs` 原地复跑过**，不得写成「在真身 refs 上复跑」。
2. **跳过 3 条非切片**：`js-ts`、`js-ts-yoga` 无 golden 阶段（`mode` 非 `stages` 的 runner case）；`legado` 有 golden 阶段但是整仓 acceptance 夹具（`scripts/gate-harmony-slice.mjs` 的 `NON_SLICE_CASES`）。另有 `_shared-stubs`（无 case.json）与 `cases/README.md`（非目录）不计。**37 = 40 − 3**，`harmony/cases/` 下目录总数不是切片总数。
3. **本轮确实跑了 `verify-fidelity`，但用的是「case 内 actual.json」**：`--actual harmony/cases/<id>/actual.json`（入库产物，37 次全 rc=0），不是 gate 内 fresh replay 写到 `out/case/<id>/actual.json` 的那一份。两者口径不同，不得混写：gate 的 PASS 证明「新鲜 replay 与 golden 等价」，本页 fidelity 列证明「入库 actual 与 golden 等价」。
4. **不覆盖 reachability**：进产品判据是 `arktsErrors === 0`（见 `facts/product-integration-2026-11-28.md`）。本页未跑 reach（需 SDK + hvigor），**不能用 37/37 推断「能进产品」**。
5. **golden 阶段 `optional` 已全量统一为 `false`（30 条翻转）**：翻转提交 `252ba8b33`（`git show --name-only --format='' 252ba8b33 | wc -l` = **30**）；当前扫描 37 条切片的 `stages[golden].optional` 全为 `false`，仅非切片 `legado` 仍为 `true`。**翻转前后 30/30 均 PASS**（本轮逐个对账）：翻转涉及的 30 条在翻转前 `harmony/.tmp-work/optional-flip/res/` 全 PASS（refs=`optional-flip/refs`，11:49–11:50，早于 11:54 的翻转提交；该目录 39 份 `--case` 报告全 PASS），翻转后在本轮 `results/` 同样 30/30 PASS（并集为本轮 37/37）。附注：同目录 `res-clean/` 是「空 refs 自举」那次的失败记录（refs=`refs-clean2`，28 条 `prepare:FAIL(exit 2)`），**不是 optional 翻转的反例**，也不构成 PASS 证据。
6. **两个耗时不是一回事**：逐条串行 wall **205s**（37 次进程冷启动）与 `durationMs` 求和 **203 299 ms**（脚本内计时）不可互换或相加；`whole-book-page-coordinator 8.9s` 是单 case 的上界。
7. **结构覆盖率不在本页**：结构口径见 `facts/conversion-progress.md`（20.5% 行 / 17.0% 文件），两口径不得合成一个数（`harmony/AGENTS.md` §4.3）。

## 历史快照

- **28/28 @2026-11-28 上午**（上一版本页，提交 `9e6404a78`；`git show 9e6404a78:harmony/docs/facts/gate-matrix.md` 可取全文，本轮不再整段留档）。
- **27/27 @2026-11-23**（更早一版，27 条切片 + fidelity 用 case 内 actual 复核；同上见更早提交）。
- 差量：28 → 37 为**新增 9 条今日切片**（epub-string-util / umd-reader / string-utils / epub-bom / epub-relator / epub-metadata / epub-media-types / chinese-line-breaker / cast-markers），旧 28 条数字未变；本页现行数字 37/37，与 28/28、27/27 不得混用。
