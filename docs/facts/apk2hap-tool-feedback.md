# apk2hap 工具反馈（2026-11-28，apk2hap-cli@0.2.0）

> 状态：实测。安装路径 `~/.local/lib/node_modules/apk2hap-cli`（16:53 版），入口 `~/.local/bin/apk2hap`，
> 分布式产物（`dist/`，无 `.ts`），`--list` 报 32 个子命令。
> 我们的用法：语料在 `harmony/cases/`，`case.json` 的 stage argv 全部是 `apk2hap <子命令>`；
> 门禁经 `APK2HAP_CODE_ROOT=<repo>/harmony/.tmp-work/toolroot` 接入。
> 今天跑通：切片 **41/41 PASS**（4m03.9s）、产品可达 **arktsErrors=0 / hvigorExitCode=0**。

## P0-1 外部语料只能靠"伪造 code root"

**现象**：`case --case <任意路径>` 都会把 stage 里的 `cases/<id>/...` 按**代码包根**解析。安装到
`~/.local/lib/...` 后它指向工具自带的只读语料，于是 prepare 在安装目录里炸：

```
at file:///home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/cases/progress-manager/prepare.mjs:16:1
EROFS … path: '/mnt/d/Project/legado-with-MD3/.refs/b2/progress-manager/closure-min/Main.kt'
```

注意第一行：即使传的是**绝对路径** `$PWD/cases/progress-manager`，跑的仍是安装包里的同名 case。

**影响**：外部工程想用自己的语料，必须自己造一个 code root（我们生成 `harmony/.tmp-work/toolroot`：
`package.json` 带 `harmonySupportRole` + 软链 `cli/src/rules/templates/adapters/skills` + `cases -> harmony/cases`）。

**建议**（任一即可）：
1. 加 `--cases-dir <dir>` / `APK2HAP_CASES_DIR`，只覆盖语料根，不动 code root；
2. 或 `--case` 给绝对路径时，stage 里的 `cases/<id>/...` 按该 case 的父目录解析；
3. 错误信息里打印"我实际解析到哪个目录"。

## P0-2 `--case <相对路径>` 静默换源

**现象**：`--case cases/progress-manager` 与 `--case <绝对路径>` 都落到 `codeRoot/cases/<id>`（日志见上），
这是**静默换源**：用户以为跑的是自己的语料，实际跑的是工具自带的同名 case。
只有工具**没有**同名 case 时才回落到 cwd（所以 `--case cases/epub-bom` 看起来正常）。

**影响**：我们门禁一度 26 条假红/假绿都源于此。

**建议**：按「`--case` 值 → cwd 解析，存在就用；不存在再查 codeRoot/cases」的顺序，并在 `--json` 里回显
`caseDir` 绝对路径（现在只有 `case` id）。

## P1-1 两种模式的 cwd 语义不一致

`dist/src/orchestration/case.js`：stages 模式已用 `WORK_DIR`（595 行：`runProcess(command, childArgs, WORK_DIR, …)`），
**runner 模式仍用 `repoRoot`**（709 行）。于是 `js-ts` 这类 runner case 的产物还会写向安装目录。

**建议**：统一到 `WORK_DIR`，或在文档里写明两种模式的 cwd 差异。

## P1-2 没有 `--version`

`apk2hap --version` → `apk2hap: 未知子命令 "--version"`（退出码 2，这点是对的，但没有版本入口）。
我们的缓存键只能读 `package.json` 的 version。

**建议**：加 `--version` 输出 `name@version` + 安装路径。

## P1-3 `--list` 只认 codeRoot/cases

外部语料列不出来（我们的 44 条只能自己 `ls cases/`）。建议 `--list [--cases-dir <dir>]`。

## P2-1 没有 digest / 增量

门禁的缓存键是我们自己算的（case 内容 sha + 工具 sha + 本案闭包内容 sha）。建议工具侧暴露
`case --digest`（返回 case/闭包/工具的摘要），或内置 `--since <digest>`。

## P2-2 "未知 case" 不给候选目录

`未知 case：X（找不到 case.json；可用 --list 查看）` 不告诉他找了哪里。建议附
`codeRoot/cases`、`cwd/cases` 两条候选与实际解析结果。

## 已确认修好的（正向确认）

| 修复 | 证据 |
|---|---|
| 探针 `cpSync` 缺 `verbatimSymlinks` | `dist/src/arkts/probe-copy.js`（新增）+ `reachability-probe.js` 引用 + `tests/reachability-probe-copy.test.ts`（61 行单测）；实测 OhmUrl 假阳性 2→0 |
| stage 产物写进安装目录 | stages 模式改为 `WORK_DIR`（595 行）后，`out/logs`、`out/case/…` 落在调用者 cwd |
| 报告结构 | `--json` 的 `counts{pass,warn,fail,skip}`、`stoppedEarly`、`remaining`、`skipReason` 足够判红，门禁直接消费 |

## 环境坑（不是工具 bug，但会咬人）

WSL 的 drvfs 上空 `.refs/.../Main.kt` 之类**只读属性文件**被 `cpSync` 覆盖时 `unlink` 报 `EROFS`，
工具自带的 `cases/progress-manager/prepare.mjs` 会中招。建议 prepare 模板里 cp 前先 `rmSync(force)`/chmod。

## 我们侧的绕行（供参考，不必照抄）

`harmony/scripts/gate-harmony-slice.mjs`：`ensureToolRoot()` 生成 `.tmp-work/toolroot`；
`childEnv()` 把 CLI 目录前置到 PATH、`ARKTS_PORT_CASE_REFS` 用绝对路径、`APK2HAP_CODE_ROOT` 指向 toolroot。
---

## v2 补录（2026-11-28 20:5x，三份第一手实录）

原文落盘 `harmony/.tmp-work/tool-feedback/{gate-runner,nav-wire,device-smoke}.md`（本页为合订版）。

### 覆盖边界（防混用）

| 代理 | 域 | 真跑过 apk2hap CLI？ | 说明 |
|---|---|---|---|
| gate-runner | 切片门禁 | **是**（case / verify-fidelity / reach / 缓存） | 本页 apk2hap 侧的实录全部来自它 |
| nav-wire | 视图/导航 | 否（只跑过 `harmony/tools/apk2hap` 的本地脚本，该目录**已不存在**） | 对既有 7 条不给确认 |
| device-smoke | 构建/签名/安装 | 否（全程真机 `10.80.9.233`，未用模拟器、未用 `l3-install.sh`） | 对既有 7 条不给确认 |

### apk2hap 侧新增证据（v1 已有条目不重复）

- **P0-3 绝对 `--case` 也不够**：stage argv 的 `cases/<id>/prepare.mjs` 按**代码包根**解析（既非 cwd、也非 `--case` 目录）。
  日志首行 `# 命令: node .../apk2hap-cli/cases/<id>/prepare.mjs`（绝对 `--case` 那轮 28 条仍 EROFS）。
  建议：`--case` 值所在目录优先 + 解析结果做存在性校验 + 失败列出 `cwd / --case 目录 / CASES_DIR / codeRoot` 四候选。
- **P0-4 配错 `APK2HAP_CODE_ROOT` 时 rc=1 且 stdout/stderr 全空**（gate-runner 花 30 min 才靠直接 import `repo-root.js` 定位）。
  工具内部其实有完整报错（`repo-root: … 下没有 package.json（要求同目录含 package.json，且有 cli/ 或 src/，或声明 harmonySupportRole）；已尝试：…`），但没有透传到 CLI 顶层。
- **P1-4 stage FAIL 的 JSON summary 只有栈首帧**（`"summary": "exit 1：node:fs:3028"`），真因只在 `out/logs/case-<id>-<stage>.log`。
  建议 summary 附 stderr 末 3 行 + 日志绝对路径。
- **P1-5 可达性探针的失败面被归错桶**：/tmp 副本因未提交 `signingConfigs` 失败，对外表现为 `arktsErrors=1`
  （`Invalid profile value … auto_ohos_*.p7b … /tmp/arkts-probe-19/build-profile.json5`），看起来像 ArkTS 错。
  建议默认剥离 `signingConfigs` 或提供 `--strip-signing`，并在 JSON 写 `signing` 字段（我们已在 gate 脚本自造派生副本绕过）。
- **新能力（按收益）**：`case --dry-run|--explain`（只打印每 stage 解析后的 argv / cwd / env(PATH,CASE_REFS,CODE_ROOT) / 命中的 case 目录）
  ＞ `--json` 顶层带 `resolvedCaseDir|codeRoot|casesDir` ＞ `reachability-probe --files a.ets,b.ets` 只编改动闭包。

### 工具链侧（hvigor / hdc / 签名）——不是 apk2hap 的锅，但吃掉最多轮次

| # | 问题 | 报错关键行 | 提出者 |
|---|---|---|---|
| 1 | hvigor 缺 `NODE_PATH` 启动即挂，提示把真因引向 hvigor-config 依赖 | `00302039 Script Error` / `Cannot find module '@ohos/hvigor-ohos-plugin'` | device-smoke |
| 2 | hvigor 启动清 `entry/build`，放在那里的日志与辅助脚本一起消失 → 假象「构建没跑」 | `can't open file …/entry/build/nav.py`、`grep: entry/build/hv.log: 没有那个文件` | device-smoke；nav-wire 的 `/tmp` 日志换轮读回 0 行同源 |
| 3 | 单任务 `:entry:default@CompileArkTS` 不被接受，栈顶只有 `HvigorLogger.printErrorExit` | `EXIT=1` 无「未知任务」提示 | nav-wire |
| 4 | `SignHap` 恒 exit 255（缺 profile），编译过没过要靠人肉 grep 任务行 | `00303107 Invalid profile value …` | device-smoke **★** + nav-wire **★** |
| 5 | hdc 会话不跨调用存活；显式 `-t` 更差 | `ExecuteCommand need connect-key?` / `Not match target founded` | device-smoke |
| 6 | `hdc install` 失败但**退出码 0**；`aa start` 报成功却起旧版 | `failed to install bundle. code:9568263 install version downgrade.` | device-smoke |
| 7 | `uitest dumpLayout` 熄屏静默只给 7 节点；`hdc file recv` 落 `/dev/shm` 静默失败；`hdc install -h` 不打印帮助 | 输出仅状态栏；`PARSE_ERR [Errno 2]` | device-smoke |
| 8 | 签名材料发现：有 p12 缺 p7b、p7b 的 bundle-name/device-ids 不匹配、口令错，工具都不提示 | `Mac verify error: invalid password?` | device-smoke |

**★ 共性**：3、4 两项被两个代理**独立**提出，收益最高——建议给 hvigor 封装 `--arkts-only|skipSign`，末尾打印一行机器可读
`RESULT {arktsErrors, compileTask:"ok|fail", signSkipped:true}`，替代「跑 assembleHap + grep 日志」。
建议新增：`apk2hap device smoke`（内置 hdc 纪律：kill/start/tconn、断连重试；install 走 `bm install -r -d` 且失败非 0 退出；装完 `bm dump` 校验 versionCode）与 `apk2hap sign` 材料自检。

### harness 侧（DSH 工具面，不混进上面两份清单）

| 问题 | 现象 | 建议 |
|---|---|---|
| `tools.ops_*` 未先 `ops_load_sdk` | `tools.ops_glob is not a function`，不提示可用工具名（nav-wire 撞 4 次、每次 1–2 轮） | 分类型错误 + 附本工具面可用清单 |
| ops 空结果不可区分 | `items: []` 无法分辨 matched=0 / 模式不支持（brace `{a,b}` 不展开）/ 路径存在但沙箱不可读 | 加 `matched` / `unsupported` / `denied` 三态 |
| 工作区外临时路径 | `/tmp/x.log` 当轮写可读、换轮读回 0 行或空 items，无报错 | 显式声明沙箱可见性 |
| `run_code` 输出校验 | 返回含 `undefined` 字段 → 整段失败且不指字段（`program completion must be lossless JSON`） | 指出出错字段路径 |
| `tools.edit` 未命中 | 错误里的路径被截断（`old_string was not found in "/mnt/d/…/ui/`） | 打全路径 |
| `tools.glob` 路径基准不一致 | 实测 `path:"cases"` 返 0 条（目录确有 49 个子目录），`path:"entry/src/main/ets/data"` 正常 | 统一基准并在结果里回显解析后的绝对根 |
| `flow_decision` | answer/withdraw/gc 在本会话被判成子代理会话而拒绝（host header `origin=subagent`） | 修 header / 放开 root 会话 |
| auto-review 拒子代理 `grep`/`write` | repo-reader 每条切片仍被拒 1–2 次，全程绕 `/tmp/*.mjs` + `node` 落盘 | 放行或给出可复用的白名单写法 |
| 工作区 `.git` 只读 | 每次 git 写都要单独申请 `danger-full-access` | 给工作区 `.git` 常态写权限 |

### 文档债（我们侧，已确认）

**7 份** README + 1 份 facts 页仍以 `harmony/tools/apk2hap` 为 cwd（已修，见下）；另**41 份** README 仍用更早的旧形态（`cd tools/arkts-port` + `node cli/case.ts`），同类债未清（该目录**已不存在**，AGENTS §8 已改全局 CLI）：
`cases/{reader-paginator,umd-reader,ai-message-parts,epub-bom,epub-media-types,epub-relator,epub-string-util}/README.md`、`docs/facts/product-integration-2026-11-28.md:163`。
后果：照派工单命令原样执行会 ENOENT（nav-wire 已复现）。已派 facts-docs2 统一改为全局 CLI 形态。

### 归因与 Top 5（可直接甩给工具作者）

1. `--case` / stage argv 的解析基准与失败候选（P0-1/2/3）——吃掉 gate-runner 4 轮全量 ≈25 min。
2. 环境自检：`--version`、`--list` 补 `codeRoot/casesDir/dist/实际 CASES_DIR`，顶层透传 `repo-root` 报错（P0-4）。
3. `--dry-run/--explain`——一次看全解析后的 argv/cwd/env，能同时消掉 1、2。
4. `--arkts-only|skipSign` + 机器可读 `RESULT` 行（两个代理独立提出）。
5. 失败摘要带证据（stderr 末 3 行 + 日志绝对路径）与 `signing` 字段。

归因一句话：gate-runner 那批红主因是**我们侧**（门禁调用形态 + README 文档债）叠加工具路径契约不清；
工具判据本身没算错，问题是「解析到哪、为什么错」给的信息太少，把每一轮的代价放大了。

### 与工具作者的往返：可达性探针是否默认剥离 `signingConfigs`（2026-11-28，消费方定稿）

**作者立场**：`--strip-signing` 默认关；只把「签名失败」从 ArkTS 桶里拆出来、**不改退出码语义**，
理由是不悄悄改变现有消费方的判定；若要改成默认剥离，需要我们点头。

**我们的答复：同意默认剥离**（`strip-signing` 默认 on），附三条硬条件：

1. `--json` 顶层必须有 `signing: "stripped" | "kept"`（谁看结果都能知道签名被跳过了）；
2. 人读摘要打一行说明，例如 `signing skipped (probe judges ArkTS compile only)`；
3. 保留 `--no-strip-signing`（恢复旧行为）与显式 `--strip-signing`。

**退出码语义不要改**（这一点我们同意作者）：红绿仍只由 ArkTS 编译决定，签名不再成为 `arktsErrors` 的来源。
「拆桶」在默认剥离下退化为 `--no-strip-signing` 时的兜底行为，两者不冲突。

**理由**：探针的目的是 ArkTS 可达性；签名失败被报成 `arktsErrors=1`（P1-5）是**误报**，
默认给误报的代价（每轮排查一次假红）大于「同一工程跑出什么」发生变化带来的代价。

**我们的落地条件**：先在对照跑里确认 `arktsErrors=0` 且 JSON 有 `signing` 字段，之后才删
`scripts/gate-harmony-reach.mjs` 里「自造副本 + 剥离 signingConfigs」这段绕行；**未对照验证前不动**。
---

## v3 核查结果（2026-11-28 21:0x，只读实测，未跑 hvigor/探针）

**取证版本**：`apk2hap-cli 0.2.0`、`build efa91c8593c9`、安装目录 mtime **11-28 20:43**
（反馈页 v1 记录的 16:53 版已被替换，所以下表只对 20:43 版成立）。
原始证据表：`harmony/.tmp-work/tool-feedback/verify-2026-11-28.md`（已由 `.git/info/exclude` 排除）。

| 条目 | 问题 | 状态 | 关键证据 |
|---|---|---|---|
| P0-1 | 外部语料需假 code root | **部分** | `case -h` 已有 `--cases-dir <dir>`，报告 `casesSource=cases-dir`；stage argv 仍换源 |
| P0-2 | 相对 `--case` 静默换源 | **部分** | `caseDir` 已正确、`casesSource=cwd`；但首行仍是 `# 命令: node <pkg>/cases/<id>/prepare.mjs` |
| P0-3 | 绝对 `--case` 仍按包根 | **部分** | 绝对路径 `casesSource=explicit`、首行按 cwd 解析（包内无同名 case 才正常） |
| P0-4 | 配错 CODE_ROOT 全静默 | **已解决** | `RC=1`、stdout 0 字节、stderr 完整：`repo-root: APK2HAP_CODE_ROOT=/tmp/emptyroot 下没有 package.json… 已尝试：/tmp/emptyroot` |
| P1-1 | runner 模式 cwd | 未解决 | `case.js` `687: runProcess(…, WORK_DIR, …)` vs `804: runProcess(…, repoRoot, …)` |
| P1-2 | 缺 `--version` | **已解决** | `apk2hap-cli 0.2.0 (/…/dist)` + `build efa91c8593c9`，RC=0 |
| P1-3 | `--list` 只认 codeRoot | **部分** | `--list --cases-dir <H>/cases` → 49 行（=我们全部）；裸 `--list` → 31 行、少 18 条 |
| P1-4 | FAIL 摘要只有栈首帧 | 未解决 | `"summary":"exit 1：node:internal/fs/cp/cp-sync:86"`；`logPath` 为相对路径、无 stderr 末行 |
| P1-5 | 探针签名归错桶 | 未解决 | `-h` 无 `--strip-signing`；`grep -rn "signingConfigs\|strip-signing\|stripSigning" dist/src dist/cli` → **0 命中** |
| P2-2 | 未知 case 无候选 | **已解决** | 报错列出「已尝试（按优先级）：1) <cwd>/cases/… 2) <cwd>/… 3) <pkg>/cases/…」，RC=2 |
| 新能力 | `--dry-run`/`--explain` | 未提供 | `case: 未知参数：--dry-run` / `--explain` |
| 新能力 | JSON 带 `resolvedCaseDir\|codeRoot\|casesDir` | **部分** | 有 `caseDir`(绝对)+`casesSource`，无 `codeRoot`/`casesDir` |
| 新能力 | 探针 `--files` | 未提供 | `-h` 参数表无此项 |

**换源机制（静态定位 `dist/src/orchestration/case.js`）**：`L30 WORK_DIR = process.cwd()`；
`L52 const inPackage = resolve(repoRoot, value); return existsSync(inPackage) ? inPackage : value`；`L659` 每个 stage argv 过 `toolDataPath`。
即 **case 目录**已按 cwd 优先修好，但 stage 里 `cases/<id>/…` 仍按「包根下是否存在」改写——同名即执行工具自带那份。

### 三处绕行现在能不能删（结论：**一处都不能删**）

| 绕行 | 结论 | 缺什么 / 删了会怎样 |
|---|---|---|
| `gate-harmony-slice.mjs` 的 `ensureToolRoot()` 假 code root（L85 / L106） | **不能删** | `--cases-dir` 只改 case 目录发现，不改 `toolDataPath(repoRoot)`；删了 31 条同名 case 会改跑工具自带 `prepare.mjs`（只读 → EROFS 或静默跑错语料） |
| `gate-harmony-reach.mjs` 剥离 `signingConfigs` 派生副本（L460–527） | **不能删** | 工具侧 0 处 signing 处理；删了未提交签名配置会被 hvigor 报 `Invalid profile value`，计成 `arktsErrors=1` 且归因错 |
| 门禁读 `out/logs` 找真因 | **不能删** | `summary` 只有栈首帧、`logPath` 是相对路径、无 stderr 末行 |

### 仍未解决（按省下的调试轮次排序）

1. **stage argv 按包根存在性换源**（P0-2/P0-3 残余）——唯一仍会「静默跑错语料」的点，此前直接造成 26 条假红/假绿。
2. **探针 `--strip-signing` / 分桶**（P1-5）——签名错误混进 `arktsErrors`，整轮判据失真；**20:43 版 dist 里 0 命中，说明作者说的是设计意图，尚未落地**（v2 里我们已给「默认剥离＋三条约束」的裁决，等实现）。
3. **FAIL 摘要附 stderr 末 3 行 + 日志绝对路径**（P1-4）。
4. **runner 模式 cwd 统一到 `WORK_DIR`**（P1-1，L804）——`js-ts`/`js-ts-yoga` 产物写向安装目录。
5. **裸 `--list` 合并 `cwd/cases`**（P1-3）——少 18 条，易误判「case 不存在」。

**未跑**：hvigor、探针实跑、P2-1 digest（只读核查禁构建；digest 需在跑通链路上测）。


