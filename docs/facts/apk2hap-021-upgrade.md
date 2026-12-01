# apk2hap 0.2.1 升级与 `NO_ITEMS` 判据反转（2026-11-30 实测）

> 树 sha：`feat/m1-integration @ 8f09df5`｜日期：2026-11-30｜状态：**实测**
> 取证时段：2026-11-30 20:57–21:02（Asia/Shanghai）。本文「原始输出」全部为该时段命令 stdout 原文，
> 复跑只需 `~/.local/bin/apk2hap`，不依赖本仓任何产物；取证时工作树另有他车道的未提交改动（与本页数字无关，故不列名）。
> 影响面：`AGENTS.md` §4.1 / §4.2 / §5 / §7 / §8 与 `docs/PIPELINE.md` 第 7 阶段、硬性规则 5、
> 已知工具限制三处已按本页同步改。

## 1. 版本事实

```console
$ ~/.local/bin/apk2hap --version
apk2hap-cli 0.2.1 (/home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/dist)
build a6161aa012bb（工作树有改动）
```

新版 `doctor` 首行即构建段（旧版没有这段）：

```console
$ ~/.local/bin/apk2hap doctor | head -1
构建: apk2hap-cli 0.2.1  build a6161aa012bb（dist；分支 main；提交时间 2026-11-30T20:22:43+08:00；工作树有改动）
```

- **`（工作树有改动）` 必须一起引用**：dist 由带未提交改动的源码树构建，`a6161aa012bb` 是提交 sha、
  **不是**实际代码内容的哈希。正确说法是「0.2.1 / build `a6161aa012bb`（工作树有改动）」，
  不要声称装的东西与该 sha 逐字节一致。
- 子命令数：`apk2hap --list | grep -c '"file"'` → **34**（`grep -c '"name"'` 同为 34；0.2.0 时代文档记作 32）。
- 旧证据页（`apk2hap-tool-feedback.md` 的 2026-11-28/29 段、`archive/` 快照）写的是 0.2.0 +
  `5d89039a24f8` / `16b3a10bb167`；引用那些页时**不要**把这几个构建与本页混说。

## 2. 判据反转：空集 `NO_ITEMS` 由 fail-open 改为 fail-closed（本轮核心）

fixture：两个空数组 `g.json=[]`、`a.json=[]`（`.tmp-work/doc021/`，不入库）。

### 2.1 默认行为 → `门禁: FAIL` + **exit 1**

```console
$ ~/.local/bin/apk2hap verify-fidelity --golden g.json --actual a.json
保真度: N/A（0 items 可比较）
场景全等: 0/0
警告: NO_ITEMS —— 0 个可比较 item，等价性未证明：默认判不通过（exit 1）；确需放行加 --allow-empty
门禁: FAIL（NO_ITEMS：0 个可比较 item，等价性未证明；确需放行加 --allow-empty）
$ echo $?
1
```

`--json` 同一份输入：

```json
{"totalItems":0,"sameItems":0,"fidelityPct":null,"sameScenarios":0,"totalScenarios":0,
 "missingScenarios":0,"noItems":true,"allowEmpty":false,
 "verdict":"NO_ITEMS","pass":false,"details":[]}
```

exit 1；`fidelityPct` 为 `null`（不再打印误导的 `0%`）。

### 2.2 `--allow-empty` → exit 0，但**等价性仍未证明**、`verdict` 仍是 `NO_ITEMS`

```console
$ ~/.local/bin/apk2hap verify-fidelity --golden g.json --actual a.json --allow-empty
保真度: N/A（0 items 可比较）
场景全等: 0/0
警告: NO_ITEMS —— 0 个可比较 item；--allow-empty 已显式放行（exit 0），等价性仍未证明
门禁: PASS（NO_ITEMS：无可比较 items，--allow-empty 显式放行，未做逐项比对）
$ echo $?
0
```

`--json`：`{"noItems":true,"allowEmpty":true,"verdict":"NO_ITEMS","pass":true,"fidelityPct":null,…}`。
即 `pass` 与 `verdict` 此时**互相矛盾**（pass=true / verdict=NO_ITEMS）——这正是「显式放行 ≠ 证明」的机器表达，
所以**判据永远看 `verdict=PASS` 且 `totalItems>0`，不看 `pass` 单字段**。

### 2.3 旧行为（0.2.0 及更早，已被本版取代）

旧实现把空集判成通过：`src/golden/verify-fidelity.ts` L166–173 的 `pass = noItems ? allScenariosEqual : …`，
空集 + 场景名全等即 `门禁: PASS（NO_ITEMS）` / exit 0。这是本轮被修掉的**假通过**。
**该断言不再描述现状**：凡旧文档写「`totalItems=0` 时 exit 0 / 假通过」，都要按 §2.1 改写。

## 3. 本轮已修项与实测证据

| # | 原缺陷 | 0.2.1 实测 | 取证 |
|---|---|---|---|
| 1 | `verify-fidelity` 空集假通过（exit 0） | 默认 `NO_ITEMS/FAIL` + exit 1；`--allow-empty` 才 exit 0 且仍写「未证明」 | §2.1 / §2.2 原始输出 |
| 2 | `reachability-probe` 无「只查单文件」入口 | 有 `--files <a,b>`：只把列出的 `.ets`（及其 import 闭包）拉进可达图；路径找不到 exit 2 并给相近名 | `reachability-probe -h` 参数段（含 `--files`、`--include-oh-modules`、`--strip-signing`） |
| 3 | 报告头缺可对照字段 | `probeModules` / `totalEts` / `durationMs` 三个键在 dist 中存在；探针 `-h` 自述的 JSON 字段为 `injectedFiles` / `injectedCount` / `injectedList` / `injectedTruncated` / `probeFiles` / `skippedFiles` | `for k in durationMs probeModules totalEts injectedList; do grep -rl $k dist \| wc -l; done` → **7 / 3 / 3 / 1** 个文件命中；**未跑真实探针**，报告头实际排版未验证 |
| 4 | `doctor` 无构建段 | 首行 `构建: apk2hap-cli 0.2.1 build a6161aa012bb（dist；分支 main；提交时间 …；工作树有改动）` | §1 |
| 5 | 子命令 `--help` 无实质内容（原 30 处「用途说明尚未登记」） | `verify-fidelity -h` / `reachability-probe -h` 均为完整参数表 + 输出格式 + JSON 字段说明 | 两份 `-h` 全文 |
| 6 | `injectedFiles` 是数字、无法核对注入了哪些文件（旧页第 8 条） | 现并存 `injectedList`（工程相对路径，>2000 条截断并置 `injectedTruncated=true`） | 同上第 3 行 |

> 说明：第 6 条**超出**本轮派工给的「issue 覆盖情况」清单（清单只列了 `--files`、报告头、`doctor`、`--help`、`NO_ITEMS` 五项）。
> 判断依据是 `reachability-probe -h` 的 JSON 字段段自述，未跑真实探针验证 `injectedList` 的路径口径。
> 本页未逐条复核的旧条目（`case --dry-run`、`case --list` 只认 codeRoot、`--json` 缺 `codeRoot`/`casesDir`、
> runner 模式 cwd、CLI 无 `gate` 子命令、`--product-tree` 已移除）在本构建上**是否仍成立未知**，引用旧页时要标「未复核」。

## 4. 仍未覆盖的风险（P0，未修）

探针没有「编译阶段是否真的跑了」的自证标记，也没有内置阳性对照：

```console
$ grep -rlE 'arktsStageRan|positiveControl|failOpen' /home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/dist | wc -l
0
```

后果：`门禁: PASS` 仍可能是 fail-open 假绿（hvigor/编译根本没跑起来也算绿）。工具侧没有兜底，
**阳性对照只能由调用方自己加**：在待测 `.ets` 集合里塞一个必错文件，确认 `arktsErrors > 0`，
再撤掉重跑；两次都符合预期才认这一次探针结果。这条已写进 `AGENTS.md` §4.2 与 `docs/PIPELINE.md` 已知工具限制。

## 5. 引用与待办

- 引用本页时连「0.2.1 / build `a6161aa012bb`（工作树有改动）/ 2026-11-30」一起引；不要只写「新版已修」。
- **历史页不改**：`docs/facts/` 既有页（含 `archive/`）记录的 0.2.0 行为是当时凭证，按 `facts/README.md` 的约定原样保留。
  `docs/TRANSLATION-AUDIT.md` §7.1 / §8.5 引用的 `门禁: PASS（NO_ITEMS）` 是**旧构建下的日志原文**，
  同样保留；读它时以本页 §2.3 为解释口径。
- `docs/milestones.md` 里「`apk2hap-cli@0.2.0`，32 子命令」是 M 阶段交付的历史记录，未改。
- **遗留待办（不在本轮写域）**：`agents/skills/legado-harmony-port/SKILL.md`（L81 / L115）仍写
  「`NO_ITEMS` 裸通过 / `NO_ITEMS`/`PASS`」的旧判据，需由技能维护方按本页改写。
