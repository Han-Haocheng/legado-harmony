# 测试代价（现状 vs 分档）—— 2026-11-28

> 状态：实测（本轮在本机跑过）＋标注为「推算/标称」的项单列。树 sha `2747d7ff2753`（完整 `2747d7ff27535881e2d5cdcfdd8e6d8ba2f110a8`），
> 采集时间 2026-11-28 15:10–15:25，分支 `harmony/feat-data-book`。
> 采集口径：`node scripts/gate-harmony-slice.mjs --case <id> --refs harmony/.tmp-work/refs --json`；
> 选择器 `node scripts/select-tests.mjs`。原始输出位置：`harmony/.tmp-work/reports/*.json`。

## 结论（先读这段）

用户反馈的痛点是「**同一改动要跑好几次**」，不是「单次太贵」。所以这轮做的不是把单条测快，而是：

1. **按变更选测试**（`select-tests.mjs` + `gate --changed`）：只跑受影响的切片，不再默认 39 条全跑。
2. **结果缓存**（三摘要：case 内容 + 工具代码/版本 + 本案 refs 闭包内容）：没变就直接 `SKIPPED_CACHED`，62ms 收工。
3. **refs 复用**（热目录 `harmony/.tmp-work/refs`）：日常不再每次空 refs 重跑 extract-closure/gen-golden；
   只有专门验「prepare 自举」才 `--cold`。
4. **只重跑红项**（`--rerun-failed`）：红过一条就只回这一条，不重跑全绿批次。
5. **四档顺序 L0→L1→L2→L3**：先便宜后贵，避免在 40–60s / 3–5min 的档上才发现语法错误。

## 现状代价（分档前）

| 项 | 代价 | 状态 |
|---|---|---|
| 切片门禁全量 | 28 条实测 **220s**；**当前 65 条 ≈7.2 分钟**（区间 5.2–8.5，见「缺口」3 的算式） | 单位成本实测，65 条按线性外推 |
| 单条切片 | **1.5–32s**（`epub-bom` 1.4s，`ai-chat-repository` 32s——Kotlin 闭包 stage 多） | 实测 |
| reach 整树编译 | **33–60s** | gate 自带标称，本轮未实测 |
| 设备点检 | **3–5 分钟** | 用户口径，本轮未实测（点检脚本仍是缺口） |
| 只改一个 case README | 分档前=**全量**（65 条 ≈7.2 分钟） | 实测推算 |

## 分档后代价（四档，一档一命令）

脚本：`scripts/test-tier.sh`（顶部注释写清「何时该用哪档」）。顺序固定 **L0 → L1 → L2 → L3**。

| 档 | 命令 | 代价 | 何时用 |
|---|---|---|---|
| L0 只编译 | `bash scripts/test-tier.sh l0` | ≈30s（hvigor 标称） | 只改产品 `.ets` 时兜底；只改 cases 不跑 |
| L1 受影响切片 | `bash scripts/test-tier.sh l1 [--cold/--no-cache/--rerun-failed]` | **命中缓存 62ms**；1 条未缓存 1.4–9.8s；红项重跑 32s（仅那一条） | 日常提交前默认档 |
| L2 产品可达 | `bash scripts/test-tier.sh l2` | 33–60s | 动了产品树/包配置；合并前必跑 |
| L3 设备点检 | `bash scripts/test-tier.sh l3` | 3–5 分钟 | UI/数据链路或收口 |

### 本轮实测数字（全部带命令）

| 场景 | 命令 | 数字 |
|---|---|---|
| 同一 case 第一次 | `gate --case epub-bom --refs <热refs> --json` | `ran=1, skippedCached=0`，**1609ms** |
| 同一 case 第二次 | 同上 | `ran=0, skippedCached=1`，**62ms**（≈26× 快） |
| 强制全跑 | 同上 `--no-cache` | `ran=1`，1613ms |
| 只重跑红项 | 先 `--case ai-chat-repository --refs <空目录>`（prepare 缺闭包 → 真红），再 `--rerun-failed` | 红：`fail=1`；重跑：`ran=1, failedRetry=1, skippedNotSelected=38`，**32.3s**，重跑后 PASS |
| 受影响切片跑一条 | `gate --changed --files cases/epub-bom/README.md` | `cases=1`，`ran=1`，**9.8s** |
| 无关变更 | `gate --changed --base HEAD`（当时只剩脚本改动） | `mode=changed-empty`，输出「本次变更无受影响切片」，exit 0 |
| 选择器本身 | `select-tests.mjs --base origin/main` | **132ms**（读 2299 个变更文件） |

## 口径（写死，避免误读）

- **`SKIPPED_CACHED` ≠ PASS**：报告里 `cases[].status=SKIPPED_CACHED`、`counts.skippedCached` 单列；
  `counts` 现在是 `{ran, pass, fail, skippedCached, skippedNotSelected, failedRetry}`，
  「没跑」永远有独立计数，不会混进 pass。
- **缓存键三件套**：`caseDigest`（case 目录逐文件内容 sha）＋ `toolDigest`（apk2hap 版本 +
  case/adapt/gen-golden/check-conventions 与本门禁源的 size+mtime）＋ `refsDigestFor`（**本案闭包内容** sha，
  跳过每次重写的 `Main.kt/Main.java` 与 `stubs/`，否则 mtime 抖动会导致永不命中）。任一项变 → 重跑。
- **缓存不入库**：`harmony/.tmp-work/cache/case-digests.json`（gitignored）。
- **为什么 case 摘要用内容而不是 mtime**：`prepare.mjs` 每次会重写 `src/store-only/` 副本，mtime 每次变、内容不变；
  按 mtime 做键命中率恒为 0（本轮先踩了这个坑，已改内容 hash）。
- **热 refs 与冷 refs**：L1 默认 `harmony/.tmp-work/refs`（按 case 补齐自 `.refs` 的闭包，缺才复制）；
  `--cold` 用临时空目录，专门验 prepare 自举（每案重跑 extract-closure + gen-golden，慢，不要日常用）。
- **--base 的选择**：`origin/main` 在长命特性分支上会把整条分支的 2000+ 文件都算进 diff（本轮实测 2299 文件 → 选中全部 42 条 case）。
  日常用「上一个绿点」或 `HEAD`（只看未提交改动）；合并前再对 `origin/main` 跑一次全量核对。

## 缺口

1. `L3` 的点检脚本（`scripts/device-check.sh|mjs`）**尚不存在**：当前 L3 只做 `hdc tconn 127.0.0.1:5555` +
   target 校验，3–5 分钟的真实点检没有可复算脚本，数值沿用用户口径。
2. `L2` 的 33–60s 是 gate 自带标称，本轮未实测（会跑 hvigor 全树，代价大）。
3. **全量数字的换算（2026-12-03 重算，65 条）**：本页三条实测单位成本——28 条 220s → **7.86 s/条**；
   53 条 255 s（`--changed --no-cache`，见 `AGENTS.md` §4.3 历史口径）→ **4.81 s/条**；55 条全池 365 s（2026-11-30，`counts.ran=55` 无缓存命中）→ **6.64 s/条**。
   取最新且最可比的 55 条口径：**65 × 6.64 s ≈ 431 s ≈ 7.2 分钟**；按三条区间则为 **5.2–8.5 分钟**。
   口径与限制：这是**线性外推**（假设缓存命中率与单条耗时分布不变），**未对 65 条逐条计时**；旧文「39 条 ≈5–6 分钟」按当时条数已作废。
4. `select-tests` 的 case→上游映射只用 `upstream.paths` 精确路径 + `cases/<id>/**` + `test-map.json`；
   隐式依赖（某 case 的 `_shared-stubs`、cases 里被别的 case 引用的夹具）未建模，改共享夹具时需手动加 `--case`。
