# 提交信息里的项目事实（facts schema v1）

- 状态：已实现并实测（2026-12-03，git 2.56.1 / node v26.13.1，基线树 aaa7e46 @ feat/ui-batch4）
- 契约文件：本页（schema + 用法 + 反例）；**证据快照不放这里**，放 `docs/facts/<主题>.md`
- 实现：`scripts/fact.mjs`（只读检索 CLI）、`scripts/check-commit-facts.mjs`（提交信息校验器）
- 唯一真源：**git 对象**。事实写在提交信息的 `Fact:` trailer 里，检索每次从 git 现读

## 1. 口径：事实只存 git，只从 git 读

三条不变量（任何一条被破坏，就等于出现第二份真源）：

1. **唯一载体**是提交信息**最后一个段落**里的 `Fact:` trailer（每行一条，可重复）；放不下的长读数写进正文的 `Evidence:` 段落，trailer 只留引用。
2. **只读现取**：`scripts/fact.mjs` 每次运行都 `git log` 现读，**不建索引、不写缓存、不写 json/sqlite、不读工程内其它文件**。
3. **唯一写入方式**是 `git commit -F msg.txt`（或 `-m`）：事实随提交一起进入 git 对象，不需要任何额外存储，也不需要额外的 push 步骤。

为什么不用 `git notes`：notes 也是 git 对象，但（a）`git clone` 之后很多 CI / 托管默认不 fetch `refs/notes/*`，事实会静默消失；（b）托管页面不显示；（c）读取要多一条 `git notes show` 路径，和 `%(trailers:)` 不是同一套。提交信息 trailer 只有一条读取路径，`git log --format='%(trailers:key=Fact,valueonly)'` 一命令全量取。

## 2. schema v1

一行一条，单行 JSON，UTF-8，**每行 <= 300 字节**；trailer 只能单行，不许换行。

| 字段 | 必填 | 类型 | 约束 | 说明 |
|---|---|---|---|---|
| `v` | 必填 | number | 必须 `=== 1` | schema 版本；未知版本一律违规 |
| `kind` | 必填 | string | 枚举见下 | 事实类别 |
| `id` | 必填 | string | 非空 | 事实标识；同一 `kind` 下应唯一（建议 `<lane>-<切片>`） |
| `verdict` | 必填 | string | `PASS` / `FAIL` / `NO_ITEMS` / `SKIP` / `RED` | 结论文；`NO_ITEMS` 不是通过 |
| `items` | 可选 | object | `{total,pass,fail}` 均为非负整数 | 可比项计数；`total=0` 即 `NO_ITEMS` |
| `tree` | 必填 | string | 7–40 位小写 hex | 事实对应的树 sha（短 sha 即可，全 sha 也接受） |
| `at` | 必填 | string | `YYYY-MM-DD`，且必须是合法日期 | **该事实最后一次复算的日期**（不是写作日期） |
| `cmd` | 必填 | string | 非空；`kind=decision` 时可为 `""` | 复算命令，从仓根、热 refs 下可直接跑 |
| `ref` | 可选 | string | 非空 | 关联 PR / 决策卡 / issue |
| `unverified` | 可选 | string[] | 元素为非空字符串 | 明确没验到的范围（不许默认为空表示全验过） |
| `note` | 可选 | string | 任意单行字符串 | 一句话；`search` 表格的 summary 列优先取它 |

`kind` 枚举（10 个）：`golden` / `fidelity` / `reach` / `build` / `gate` / `device` / `runner` / `coverage` / `pin` / `decision`。

规范形（一行，266 字节，见 §4 正例全文）：

```
Fact: {"v":1,"kind":"golden","id":"cast-capsule-style","verdict":"PASS","items":{"total":40,"pass":40,"fail":0},"tree":"aaa7e46","at":"2026-12-03","cmd":"node cases/cast-capsule-style/run.mjs --json","ref":"#66","unverified":["设备级点检"],"note":"40/40 items"}
```

上面这条已经用掉 300 字节里的 266：`items` + `unverified` + `note` 一起出现时余量很小。**超过 300 字节就拆**：trailer 只留 `cmd` 引用，读数写成正文 `Evidence:` 段。

## 3. 放置规则（三条硬规则，全部实测，违反即「git 抽不到」）

### 3.1 提交信息必须有标题行；Fact 块必须是**最后一个段落**，且该段只能有 trailer 行

git 把**第一个段落当作标题**，永远不算 trailer 块：一条提交信息至少要有「标题 + 空行 + Fact 块」。没有标题行时整块 Fact 被静默丢掉（校验器报 `fact-outside-trailer-block`）。实测：

```
$ printf 'Fact: {"v":1,"id":"one"}\nFact: {"v":1,"id":"two"}\n' | git interpret-trailers --parse
$                                                                # 空：没有标题行，第一段不能当 trailer 块
$ printf 'chore: t\n\nFact: {"v":1,"id":"one"}\nFact: {"v":1,"id":"two"}\n' | git interpret-trailers --parse
Fact: {"v":1,"id":"one"}
Fact: {"v":1,"id":"two"}
```

`Evidence:` 段（含长表、原始读数）**必须放在 Fact 块之前**，中间用一个空行隔开。实测：

```
$ git -C $TMP log -1 --format='%(trailers:key=Fact,valueonly)'   # Fact 块在最后
{"v":1,"kind":"golden","id":"cast-capsule-style",...}
{"v":1,"kind":"build","id":"m1-build",...}

$ git -C $TMP log -1 --format='%(trailers:key=Fact,valueonly)'   # 把 Evidence: 段放到 Fact 块之后
$                                                                # 输出空：整块 Fact 一条都抽不到
```

同一段落里混入普通正文行也不行（git 要求该段 100% 是 trailer 行）：

```
$ printf 'test: mix\n\nFact: {"v":1,"kind":"gate","id":"mixed","verdict":"PASS","tree":"aaa7e46","at":"2026-12-03","cmd":"true"}\nsome prose\nanother prose\n' > m.txt
$ git -C $TMP log -1 --format='%(trailers:key=Fact,valueonly)'
$                                                                # 输出空
```

### 3.2 Fact 行之间不许空行

空行会把块切成两段，只有最后一段生效，前面的 Fact **静默丢失**：

```
$ git -C $TMP log -1 --format='%(trailers:key=Fact,valueonly)'
{"v":1,"id":"two"}                                               # 只有最后一段；"one" 丢了
```

### 3.3 key 大小写不敏感，但本仓统一写 `Fact:`

`%(trailers:key=Fact)` 同时匹配 `fact:` / `FACT:` / `Fact:`。统一写法便于 grep 与评审。

其余实测结论：JSON 里的 `%` 与 `: `（如 `cmd":"echo 100% …"`、`note":"a: b, c: d"`）原样保留，不会被 git 当分隔符或格式符吃掉；单行长度 git 不限制，300 字节是本仓自定的预算（为了 search 表格与评审可读）。

## 4. 正例

### 正例 1（两个事实 + Evidence 在前，校验器 OK）

```
feat(cast): 接入胶囊样式切片（golden 40/40）

跨过编译期接线，等价证据与残留未验证项分开记。

Evidence:
- case: node cases/cast-capsule-style/run.mjs --json -> 40/40 items
- 墙钟 12 s，热 refs
- 未做：设备级点检

Fact: {"v":1,"kind":"golden","id":"cast-capsule-style","verdict":"PASS","items":{"total":40,"pass":40,"fail":0},"tree":"aaa7e46","at":"2026-12-03","cmd":"node cases/cast-capsule-style/run.mjs --json","ref":"#66","unverified":["设备级点检"],"note":"40/40 items"}
Fact: {"v":1,"kind":"build","id":"m1-reach","verdict":"PASS","tree":"aaa7e46","at":"2026-12-03","cmd":"node scripts/reach.mjs --json"}
```

逐行字节数（`LC_ALL=C awk '{print length($0)}'` 实测）：`54 0 69 0 9 67 24 26 0 266 134` —— 两条 Fact 分别 266 / 134 字节，都在 300 内。
校验：`node scripts/check-commit-facts.mjs --file good1.msg --strict` -> `summary: inputs=1 factLines=2 violations=0 warnings=0 -> OK (exit 0)`

### 正例 2（`kind=decision`，`cmd` 允许为空）

```
decision(cast): 本轮只做非数据层

Fact: {"v":1,"kind":"decision","id":"D-20261205-01","verdict":"SKIP","tree":"ccc7e46","at":"2026-12-05","cmd":"","ref":"D-20261205-01","note":"设备级点检推迟到五里程碑之后"}
```

校验：`OK (exit 0)`，该行 187 字节。

## 5. 反例（7 条，全部 `--strict` 实测 exit 1）

| # | 反例 | 坏在哪 | 校验器原文（node v26.13.1） |
|---|---|---|---|
| 1 | `Fact: {"v":1,"kind":"gate",...,"cmd":"true",}` | JSON 语法错（多一个逗号） | `L3 json-parse  Fact #1 JSON 解析失败: Expected double-quoted property name in JSON at position 102 (line 1 column 103)` |
| 2 | `{"v":2,...}` | 未知 schema 版本 | `L3 v-invalid  Fact #1 v=2（必须等于数字 1）` |
| 3 | `{"kind":"made-up",...}` | kind 不在枚举 | `L3 kind-invalid  Fact #1 kind="made-up" 不在枚举内: golden/fidelity/…` |
| 4 | `{"kind":"build","verdict":"PASS","tree":...,"at":...,"note":"nothing"}` | 缺 `cmd` | `L3 missing-cmd  Fact #1 kind="build" 时 cmd 必填（只有 kind=decision 可以为空）` |
| 5 | 一行 520 字节（`note` 塞 400 个 x） | 超过 300 字节预算 | `L3 line-too-long  Fact 行 520 字节 > 300（长读数写进正文的 Evidence: 段，trailer 只放引用）` |
| 6 | `{"v":1,"kind":"gate","id":"bad-tree","verdict":"PASS","at":"2026-12-03","cmd":"true"}` | 缺 `tree` | `L3 missing-field  Fact #1 缺必填字段 tree` |
| 7 | Fact 块之后再写 `Evidence:` 段 | 不在最后段落，整块抽不到 | `fact-outside-trailer-block  git 只抽出 0/1 条 Fact：Fact 块必须是提交信息最后一个段落（第一段是标题，不算 trailer；Evidence: 等正文要放在 Fact 块之前；Fact 行之间不能有空行）` |

反例 7 是**最危险的**：JSON 完全合法、字段全齐，但事实对 `fact.mjs` 不可见（`search` / `for` / `show` 全部看不到），只有校验器能拦住。

## 6. 检索 CLI `scripts/fact.mjs`

零依赖（node 内置模块），只读 git，不联网。

```
node scripts/fact.mjs search [filters] [-C <repo>] [--json]
node scripts/fact.mjs for <path>     [filters] [-C <repo>] [--json]
node scripts/fact.mjs show <sha>                [-C <repo>] [--json]
```

`search` / `for` 的 filters：

| 参数 | 含义 |
|---|---|
| `--kind <k>` | 按 kind 过滤，可重复（OR）；枚举外的值直接 exit 2，不静默 0 条 |
| `--verdict <v>` | 按 verdict 过滤，可重复（OR） |
| `--id <id>` | 按 id 精确过滤，可重复（OR） |
| `--tree <sha>` | tree 前缀匹配 |
| `--text <s>` | Fact JSON 行内不区分大小写的子串匹配 |
| `--path <p>` | 只保留改过该路径的提交，可重复 |
| `--since <date>` | 传给 `git log --since` |
| `--rev <rev>` | 扫描起点，默认 `HEAD`（可写 `origin/main..HEAD` 这类区间） |
| `--limit <n>` | 最多输出 n 条事实，默认 0 = 不限 |

`search` 输出（fixture 仓实测，四类事实各一条）：

```
$ node scripts/fact.mjs search -C "$TMP"
commit   date        kind      id                  verdict  summary
8509422  2026-12-03  decision  D-20261205-01       SKIP     设备级点检推迟到五里程碑之后
d7c1e02  2026-12-03  gate      cast-gate           FAIL     1 case 红：golden 40->39
8234d3a  2026-12-03  golden    cast-capsule-style  PASS     40/40 items
8234d3a  2026-12-03  build     m1-reach            PASS     arktsErrors=0
total: 4 fact(s)
```

`for <path>`（改过该路径的提交上的事实，git `log -- <path>` 取交集）：

```
$ node scripts/fact.mjs for cases/cast-capsule-style/run.mjs -C "$TMP"
path: cases/cast-capsule-style/run.mjs
commit   date        kind    id                  verdict  summary
d7c1e02  2026-12-03  gate    cast-gate           FAIL     1 case 红：golden 40->39
8234d3a  2026-12-03  golden  cast-capsule-style  PASS     40/40 items
8234d3a  2026-12-03  build   m1-reach            PASS     arktsErrors=0
total: 3 fact(s)
```

`show <sha>`（该提交的全部 Fact trailer + 正文 `Evidence:` 段，并报「git 抽不到」的行）：

```
$ node scripts/fact.mjs show HEAD~2 -C "$TMP"
commit 8234d3a  (2026-12-03)
sha: 8234d3ad2f81d78b980bac9f2e4c6c0aad8d84f1
subject: feat(cast): 接入胶囊样式切片（golden 40/40）
facts: 2
  1. kind=golden id=cast-capsule-style verdict=PASS tree=aaa7e46 at=2026-12-03
     items: {"total":40,"pass":40,"fail":0}
     cmd: node cases/cast-capsule-style/run.mjs --json
     ref: #66
     unverified: 设备级点检
     note: 40/40 items
  2. kind=build id=m1-reach verdict=PASS tree=aaa7e46 at=2026-12-03
     cmd: node scripts/reach.mjs --json
     note: arktsErrors=0
evidence:
  - case: node cases/cast-capsule-style/run.mjs --json -> 40/40 items
  - 墙钟 12 s，热 refs
  - 未做：设备级点检
```

事实块放错位置时，`show` 会把它列在 `unplaced fact lines` 并给 warning，而不是假装没有：

```
facts: 0
unplaced fact lines (不在最后一个段落，git 抽不到) 1 条:
  {"v":1,"kind":"gate","id":"misplaced",...}
warning: Fact 行 1 条，git 只抽出 0 条：Fact 块必须是最后一个段落（第一段是标题，不算 trailer；Evidence: 等正文要放在 Fact 块之前；Fact 行之间不能有空行）
```

`--json` 是机读出口：`search` / `for` 输出 `{schema,ok,command,source,filters|path,count,facts[]}`，`show` 输出 `{schema,ok,command,source,sha,short,date,subject,facts[],rawFactLines,unplacedFactLines,evidence,warnings[],body}`；事实对象字段与 schema 一一对应（外加 `parseError`：JSON 坏掉时给出原因，不静默丢）。**0 条也是一次成功**：现存 549 条提交的历史里还没有 Fact，`search` 输出 `total: 0`、exit 0。

`search` 不看 merge 提交的特殊语义：任何提交（含 `--allow-empty` 空提交、merge 提交）都按同一规则抽取。

## 7. 校验器 `scripts/check-commit-facts.mjs`

```
node scripts/check-commit-facts.mjs --file <msgfile>   [--strict] [--json]
node scripts/check-commit-facts.mjs --commit <sha>     [--strict] [--json]
node scripts/check-commit-facts.mjs --range <rev>      [-C <repo>] [--strict] [--json]
```

- 三种入参可组合、可重复；`--range` 按 `git log` 逐提交检查。
- **默认 warn 档**：打印违规但 exit 0；`--strict` 时只要有违规就 exit 1；用法错 / git 错 exit 2。
- `--json` 输出 `{schema,ok,strict,inputs[],summary{inputs,factLines,violations,warnings,inputsWithoutFacts,strict,exitCode}}`。

违规码（12 个）：

| code | 触发行 | 判据 |
|---|---|---|
| `json-parse` | Fact 行 | JSON 解析失败 |
| `json-shape` | Fact 行 | 顶层不是 JSON 对象 |
| `v-invalid` | Fact 行 | `v` 缺失或不等于数字 1 |
| `kind-invalid` | Fact 行 | `kind` 不在 10 值枚举内 |
| `verdict-invalid` | Fact 行 | `verdict` 不在 5 值枚举内 |
| `missing-field` | Fact 行 | `id` / `tree` / `at` 缺失或空串 |
| `missing-cmd` | Fact 行 | `kind!=decision` 且 `cmd` 为空 |
| `line-too-long` | Fact 行 | 整行 UTF-8 字节 > 300 |
| `at-format` | Fact 行 | 不是 `YYYY-MM-DD` 或不是合法日期（如 `2026-13-01`） |
| `tree-format` | Fact 行 | 不是 7–40 位小写 hex |
| `items-invalid` | Fact 行 | `items` 不是对象，或 `total/pass/fail` 不是非负整数 |
| `field-type` | Fact 行 | `ref` / `note` / `unverified` 类型不对 |
| `fact-outside-trailer-block` | 提交 | git 只抽出 k/n 条 Fact（不在最后一个段落 / 块内混了正文 / 中间有���行） |

另有 2 个 **warning**（不影响退出码）：`unknown-field`（含 schema v1 之外的字段）、`trailer-oracle-unavailable`（调不到 `git interpret-trailers`，跳过块位检查）。

变异自测矩阵（`--file --strict` 实测）：

| 样例 | 违规 | exit |
|---|---|---|
| 好样例 1（2 条事实） | 0 | 0 |
| 好样例 2（decision，cmd 空） | 0 | 0 |
| 坏 JSON | json-parse | 1 |
| 未知 v | v-invalid | 1 |
| 枚举外 kind | kind-invalid | 1 |
| 缺 cmd | missing-cmd | 1 |
| 超 300 字节（520 B） | line-too-long | 1 |
| 缺 tree | missing-field | 1 |
| Fact 块后置 Evidence | fact-outside-trailer-block | 1 |

退出码实测：warn 档跑坏 JSON -> exit 0（`-> WARN (exit 0)`）；`--json --strict` 跑坏样例 -> exit 1、`ok:false`；好样例 `--json --strict` -> exit 0、`ok:true`；无入参 / 未知选项 -> exit 2。

**明确不做**：不判「事实是否真实」——不自动跑 `cmd`、不对 `items` 与 `tree` 做复算、不检查 `id` 是否重复、不查 `ref` 是否存在。真实性由 `cmd` 复算负责（人工或门禁里显式跑）。

## 8. 边界与已知缺口

- **短 sha 会漂移**：`tree` 是写作当时的树；同一 `id` 后来的事实用新 `tree` 覆盖语义，检索时请 `--id <id> --rev <range>` 取全部再按 `at` 取最后一条，不要只看 `search` 第一行。
- **事实会过期**：`at` 是最后一次复算日期；CLI 不判断「相对当前 HEAD 是否还成立」，那是复算（`cmd`）的职责。
- **300 字节很紧**：`items` + `unverified` + `note` 一起出现时，`cmd` 只能留最小入口（完整命令放 `Evidence:` 段）。
- **trailer 只能单行**：多行 JSON / 大表一律走 `Evidence:`。
- **`git log --follow` 不支持多路径**：`for` 走普通 `git log -- <path>`，改名前历史不带过来。
- **v2 候选（本轮不做，记缺口）**：`verdict` 缺 `PARTIAL`（gate 常是部分红，只能记 FAIL）；`items` 只有 `{total,pass,fail}`，`coverage` 类的百分比只能塞 `note`（不可机读）；300 字节上限可考虑 400；`id` 无命名空间约束（不同 lane 会撞名，靠约定 `<lane>-<切片>`）。
- **接门禁的用法（本轮不接线）**：`commit-msg` 钩子可写 `node scripts/check-commit-facts.mjs --file "$1" --strict`；本文件只给用法，不改 `scripts/git-hooks/`。