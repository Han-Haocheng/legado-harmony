# apk2hap 工具反馈（活动页：只留未解决）

> 状态：实测。**取证构建**：`apk2hap-cli 0.2.0`、build **5d89039a24f8**（安装目录 mtime 2026-11-28 21:16:10），
> 入口 `~/.local/bin/apk2hap`；下表「实测」均指这一构建（2026-11-28 21:4x 只读核对，**未跑整条 case、未跑 hvigor、未跑探针**）。
> 已归档：`archive/apk2hap-tool-feedback-2026-11-28-5d89039a24f8.md`（5d89039a24f8）——P0-1/2/3/4、P1-2/4/5、P2-1/2 与
> v1「已确认修好的」表、文档债都已整段搬到那里；本页不再保留已修条目。
> **构建已更新（2026-11-29 15:05）**：现装 build **`16b3a10bb167`**（`apk2hap --version` 次行与 `dist/build-info.json` 的 `gitSha` 一致）。
> 本页 2026-11-28 那批实测仍对应 `5d89039a24f8`（保留原样、不追改历史）；**2026-11-29 起的复现与上游 issue 一律以 `16b3a10bb167` 为准**，
> 引用「工具 build」时不要再写 `5d89039a24f8`。
> **构建再次更新（2026-11-30 21:0x）**：现装 `apk2hap-cli 0.2.1` / build **`a6161aa012bb`（工作树有改动）**。
> 该版已修「空集 `NO_ITEMS` exit 0 假通过」（改为默认 exit 1）、探针 `--files`、`injectedList`、`doctor` 构建段；
> 本页表格仍是旧构建读数，逐项对照见 `apk2hap-021-upgrade.md`（本轮未复核的条目在新页 §3 脚注登记）。
> 排序依据：修了能省多少调试轮次（沿用 v2 归因的 Top-5 口径 + 本轮实测复核）。

## 未解决（按省下的调试轮次排序）

| # | 条目 | 21:16 版实测 | 修了省多少 |
|---|---|---|---|
| 1 | 没有 `--dry-run` / `--explain` | `case --dry-run` / `case --explain` → `case: 未知参数：--dry-run`，RC=2 | **最高**：一次看全每 stage 解析后的 argv / cwd / env(PATH,CASE_REFS,CODE_ROOT) / 命中的 case 目录，能同时消掉第 2、3 条 |
| 2 | 裸 `case --list` 只认 codeRoot/cases | `case --list` → **31** 行；`case --list --cases-dir <H>/cases` → **50** 行；差集含 `ai-message-parts`、`book-group-repository`、`cast-markers` 等 | 高：靠 `--list` 判「case 存不存在」会误判（差 19 条），只能退回 `ls cases/` 自查 |
| 3 | `--json` 缺 `codeRoot`/`casesDir`，`logPath` 仍相对 | `--digest --json` 只有 `caseDir`(绝对) + `casesSource`，无 `codeRoot`/`casesDir`；stage 结果的 `logPath` 走 `relPath(logPath)`（`case.js` L779/789/841/935/947/959） | 中：排错第一跳要自己拼 cwd 才能打开日志 |
| 4 | runner 模式 cwd 仍是 `repoRoot` | `case.js`：L796 stages 用 `WORK_DIR`，L898 runner argv 仍过 `toolDataPath`，L913 `runProcess(…, repoRootPath(), …)` | 中：`js-ts` / `js-ts-yoga` 这类 runner case 产物写向安装目录 |
| 5 | 探针没有 `--files` | `reachability-probe -h` 参数表无此项 | 低：整树探针能跑时不阻塞，只是慢 |
| 6 | CLI 里**没有** `gate` 子命令 | `apk2hap gate --changed --json` → `未知子命令 "gate"` + 全量帮助 + RC=2；32 个子命令表里无 `gate` | 中：批次末门禁的真实入口是仓内 `node scripts/gate-harmony-slice.mjs --changed`，每轮误用都白烧一次调用 |
| 7 | `reachability-probe` 已移除 `--product-tree` | 传该参数 → `未知参数` RC=2；现口径 `--include-oh-modules --strip-signing --hvigor <staging-nm>` | 低：与文档同步即可，但旧口径散落在技能/历史页里 |
| 8 | 探针 JSON 的 `injectedFiles` 是**数字不是列表** | 三次不同输入都得到 `probeModules=663 totalEts=664 injectedFiles=664 missing=0`，无法核对注入的是哪 664 个文件 | 中：判绿只能靠 `errorCount`/`arktsErrors`，文件级差分要靠 sha 与删除实验替代 |

## 三处绕行现状（**门禁线正在拆除，删完回报数字后更新本节**）

> 本节只登记现状，不预判结论。拆除期间的临时判断不要当最终状态引用；
> 删完由门禁线回填实测数字（`l0` / `gate --changed` / 探针轮次）。

| 绕行 | 位置 | 21:16 版现状 |
|---|---|---|
| 假 code root `ensureToolRoot()` | `harmony/scripts/gate-harmony-slice.mjs` L85 / L106 | 工具侧已具备替代能力：`--cases-dir`（case 目录发现）+ `resolveStagePath()`（stage argv 不再换源，见归档第 2 条）。**能否整段删由门禁线实测裁定** |
| reach 自造副本 + 剥离 `signingConfigs` | `harmony/scripts/gate-harmony-reach.mjs` L460–527 | 工具侧已有 `--strip-signing`（默认关）与 `signingErrors` 单列（见归档第 6 条）。**先对照跑确认 `arktsErrors` 不变再删** |
| 门禁读 `out/logs` 找真因 | `gate-harmony-slice.mjs` | `failSummary` 现在带 stderr 片段 + 日志路径，但 `logPath` 仍是相对路径（见上表第 3 条），暂不能只读 JSON |

## 附录 A：非 apk2hap 条目（未解决，留在本页避免丢失）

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

**★ 共性**：3、4 被两个代理**独立**提出，收益最高——建议给 hvigor 封装 `--arkts-only|skipSign`，末尾打印一行机器可读
`RESULT {arktsErrors, compileTask:"ok|fail", signSkipped:true}`，替代「跑 assembleHap + grep 日志」。
建议新增：`apk2hap device smoke`（内置 hdc 纪律）与 `apk2hap sign` 材料自检。

### harness 侧（DSH 工具面，不混进上面两份清单）

| 问题 | 现象 | 建议 |
|---|---|---|
| `tools.ops_*` 未先 `ops_load_sdk` | `tools.ops_glob is not a function`，不提示可用工具名 | 分类型错误 + 附本工具面可用清单 |
| ops 空结果不可区分 | `items: []` 无法分辨 matched=0 / 模式不支持（brace `{a,b}` 不展开）/ 路径存在但沙箱不可读 | 加 `matched` / `unsupported` / `denied` 三态 |
| 工作区外临时路径 | `/tmp/x.log` 当轮写可读、换轮读回 0 行或空 items，无报错 | 显式声明沙箱可见性 |
| `run_code` 输出校验 | 返回含 `undefined` 字段 → 整段失败且不指字段（`program completion must be lossless JSON`） | 指出出错字段路径 |
| `tools.edit` 未命中 | 错误里的路径被截断（`old_string was not found in "/mnt/d/…/ui/`） | 打全路径 |
| `tools.glob` 路径基准不一致 | 实测 `path:"cases"` 返 0 条（目录确有子目录），`path:"entry/src/main/ets/data"` 正常 | 统一基准并在结果里回显解析后的绝对根 |
| `flow_decision` | answer/withdraw/gc 在子代理会话被判成子代理会话而拒绝（host header `origin=subagent`） | 修 header / 放开 root 会话 |
| auto-review 拒子代理 `grep`/`write` | repo-reader 每条切片仍被拒 1–2 次，全程绕 `/tmp/*.mjs` + `node` 落盘 | 放行或给出可复用的白名单写法 |
| 工作区 `.git` 只读 | 每次 git 写都要单独申请 `danger-full-access` | 给工作区 `.git` 常态写权限 |

## 附录 B：环境坑（不是工具 bug）

WSL 的 drvfs 上，空 `.refs/.../Main.kt` 这类**只读属性文件**被 `cpSync` 覆盖时 `unlink` 报 `EROFS`。
触发路径已随 stage argv 换源修好（不再跑包内 `prepare.mjs`），但 prepare 模板里 cp 前 `rmSync(force)`/chmod 仍更稳。
详见归档快照第 11 节。

## 附录 C：我们侧的绕行脚本

`harmony/scripts/gate-harmony-slice.mjs`：`ensureToolRoot()` 生成 `.tmp-work/toolroot`；
`childEnv()` 把 CLI 目录前置到 PATH、`ARKTS_PORT_CASE_REFS` 用绝对路径、`APK2HAP_CODE_ROOT` 指向 toolroot。
（现状与拆除计划见上文「三处绕行现状」。）

## 附录 D：2026-11-29 本轮实测坑（工具 / 环境）

> 日期：2026-11-29｜树 sha：`harmony/feat-m1 @ 4aab752eb`｜状态：**实测**（标注「推测」的除外）
> 记录：facts-docs 子代理在本会话 shell 内逐条重跑；每条给命令、原始输出与落盘位置。
> 本节只收**本轮新踩到**的坑，附录 A / A-harness / B / C 原文一个字不动。

### D1 任何 shell 都解析不到 `apk2hap`，必须显式给 PATH 或 `APK2HAP_BIN`

- 现象：本会话 shell 的 `PATH` 只有 `/usr/local/bin:/usr/bin`，`~/.profile` 里没有任何 `local/bin` 导出
  （`grep -c local/bin ~/.profile` → `0`）。`bash -c` 与 `bash -lc` 都找不到 `apk2hap`。
- 命令与原始输出：

```text
$ bash -c  'command -v apk2hap'        → 无输出（not found）
$ bash -lc 'command -v apk2hap'        → 无输出（not found）
$ echo "PATH=$PATH"                     → PATH=/usr/local/bin:/usr/bin
$ PATH=$HOME/.local/bin:$PATH bash -c 'command -v apk2hap; apk2hap --version'
/home/hanhaocheng/.local/bin/apk2hap
apk2hap-cli 0.2.0 (/home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/dist)
```

- 结论（实测）：**不要依赖 shell 初始化**。门禁按 `harmony/AGENTS.md` §8 的解析顺序
  `APK2HAP_BIN` → `$HOME/.local/bin/apk2hap` → `PATH`，脚本内显式拼绝对路径再调。
- 与口头记录的差异：上一轮结论是「只有 `bash -c` 不可见、`-lc` 可见」，本机复测 `-lc` **同样不可见**
  （登录 profile 不导出该目录）。以本机实测为准；这是环境事实差异，不是工具 bug。

### D2 `/tmp` 每次 bash 调用都是新的 tmpfs，跨调用产物会消失

- 命令与原始输出：

```text
$ cat /tmp/dsh-tmp-probe.txt        # 上一轮 run_code 内 bash 写入 20 B
cat: /tmp/dsh-tmp-probe.txt: 没有那个文件或目录
$ findmnt -no TARGET,SOURCE,FSTYPE /tmp
/tmp tmpfs tmpfs
```

- 结论（实测）：同一次调用内 `/tmp` 可读写，**下一次调用读不到**。需要跨步骤的产物一律写
  `harmony/.tmp-work/`（已被 `.gitignore` 覆盖，见 D8），不要写 `/tmp` 再回头读。

### D3 L2 只能在派生副本上跑，不能在 `harmony/` 原地跑 hvigor

- `test-tier.sh l2` 只是入口（`scripts/test-tier.sh` L150–153）：
  `node "$HERE/gate-harmony-reach.mjs" --product-tree --report "$REPORTS/reach.json"`。
- 建副本与剥离签名在 `scripts/gate-harmony-reach.mjs`：L460–469 `stageRoot = harmony/.tmp-work/reach-stage`、
  `project = <stageRoot>/project`、先 `rmSync(stageRoot)` 再 `copyTreeInto(HARMONY_DIR, project, …)`；
  L461–462 注释写明「签名剥离**不再由本门禁手写 JSON5 文本改写**：探针自带 `--strip-signing`，在它自己的
  tempdir 副本里剥离（源 `harmony/build-profile.json5` 一个字不动）」，L502 `probeArgs.push('--strip-signing')`。
- 结论（实测）：原地跑会读到用户未提交的 `signingConfigs` → hvigor 报 `Invalid profile value`，被计成
  `arktsErrors=1`（假红，L500–501 注释即为此写的）。L2 一律走 `test-tier.sh l2` 或等价的派生副本。

### D4 L3 无设备 = `rc=2` + `SKIPPED-ENV`，既不是红也不是绿

- 命令与原始输出：

```text
$ hdc list targets                     → [Empty]        （hdc Ver: 3.2.0f，rc=0）
$ bash scripts/test-tier.sh l3
[L3] 设备点检：模拟器 127.0.0.1:5555（3–5 分钟）
[L3] 失败：连不上 127.0.0.1:5555（hdc list targets: [Empty]）
[l3] FAIL rc=2
```

- 结论（实测）：`scripts/test-tier.sh` L160–164 拿不到 target 就 `return 2`；判据是 **`SKIPPED-ENV`**，
  不计通过、不算失败。细则与当日完整记录见 `l3-emulator-check.md` §8（L112–118）。

### D5 DevEco `Emulator` 是子命令 CLI，实例名带空格，headless 起不来

- 命令与原始输出：

```text
$ Emulator -list 2>&1 | grep -v config.ini
Pura 90 Pro                      （rc=0；另有 7 行 Config file not found: "/opt/deveco-sdk/…/config.ini" 噪声）
$ Emulator -list -details 2>&1 | grep -v config.ini | head -3
[ { "configPath": "/home/hanhaocheng/.config/Huawei/DevEcoStudio26.0",
    "deviceModel": "PHEMU-FD00", … "instancePath": "/opt/deveco-sdk/Pura 90 Pro", … } ]
```

- 入口：`PATH` 上是 `/usr/bin/Emulator`；同机另有 `/opt/deveco-sdk/emulator/Emulator`、
  `/opt/deveco-studio/tools/emulator/Emulator`。JSON 里**没有**独立 `instanceName` 字段，名字在
  `instancePath` 末段（带空格 `Pura 90 Pro`），`deviceModel` 是机型代号 `PHEMU-FD00`，不是实例名。
- 拒绝 Android SDK 语义参数，三次启动尝试的原始输出（原文 `l3-emulator-check.md` §8 L124–127）：

```text
$ Emulator -avd Small_Phone -no-window
Unknown options: avd, no-window, no-audio, gpu
$ Emulator -start Small_Phone
"Small_Phone" is not found. Please create the device(folder)
$ Emulator -start "Pura 90 Pro" -noWindow
KVM is supported and accessible
GLib: g_hash_table_remove_all: assertion 'hash_table != NULL' failed      （×3，3 分钟无 hdc target）
```
- 结论（实测）：headless 冷启动在本机不可用；L3 等用户在 DevEco Studio GUI 里起模拟器，再跑
  `bash scripts/test-tier.sh l3`。别把 CLI 拉起写进脚本当默认路径。

### D6 0 字节产物 = 假绿；后台任务 `exit 0` ≠ 门禁通过

- 命令与原始输出：

```text
$ find .tmp-work -name '*.json' -size 0
.tmp-work/reports/f15-reader-paginator.json        （同目录 863 个 JSON 中唯一 0 字节）
```

- 结论（实测）：判绿只能解析报告 JSON 的 `pass` / `counts`（如 `pass=true counts={ran:52,pass:52,fail:0}`）；
  报告文件 0 字节、或后台 job `exit 0`，都只说明进程退出了，不说明门禁过了。同理 `--report` 写不出内容时
  必须先看文件大小再引用。

### D7 冷 `.refs` 缺一句 → `prepare` `exit 2` + 「closure 缺失」，属环境原因

- 现状（实测）：冷 `.refs/` 现有 **48** 个 `closure-min` 目录；`harmony/.tmp-work/` 不参与版本控制。
- 缺口后果见 `refs-recovery.md` §1 表：「闭包缺失 9 条 → `case.ts` → `prepare:FAIL(exit 2)`，detail 含
  `closure 缺失`」；该页 §2 L23 明确 `.refs/` 与 `.tmp-work/` **都不入库**，新克隆/新工作树必须按 §3 重建。
- 重建配方 `refs-recovery.md` §3（L27–32，首行就是 `export PATH=$HOME/.local/bin:$PATH`，与 D1 同源）。
- 分工：子代理只读 `.refs` 与 `.tmp-work`，回填冷闭包由 Lead / root 会话做。

### D8 `.gitignore` 已收紧到切片重放临时目录，根 `.gitignore` 仍须与 `origin/main` 一致

- 命令与原始输出：

```text
$ git log --oneline -1 be94af53a
be94af53a chore(harmony): 忽略 cases/**/.tmp 切片重放临时目录（曾误入库后清理）
$ git show --stat be94af53a | tail -2
 harmony/.gitignore | 3 +++
 1 file changed, 3 insertions(+)
$ git diff --name-only origin/main -- .gitignore          → 空
```

- 规则原文：`# 切片重放/日志临时目录（2026-11-29：read-record-repository-repair 曾误入库，见 45ce03c3b）`
  + `**/.tmp/`。结论（实测）：切片重放产物不再可能误入库；本机专属规则写 `.git/info/exclude`，
  根 `.gitignore` 保持与 `origin/main` 一致（`harmony/AGENTS.md` §8）。

### D9 相关坑的索引（不重复内容）

- 构建侧 E2BIG：`build-env-l0-cxx.md` —— `build.ninja` 最长行 **133 947 B** > `MAX_ARG_STRLEN` **131 072**，
  处置 `rm -rf harmony/entry/.cxx` 后重编得 `[l0] PASS`。
- 批次门禁口径：`gate-matrix.md` 顶部 2026-11-29 的 **53 条**表（`counts={ran:53,pass:53,fail:0,skippedCached:0}`、
  255 068 ms，报告 `.tmp-work/reports/gate-b36.json`；此前 52 条/243 075 ms 是并入 `epub-book-info` 前的口径），
  其下 37 条表是 2026-11-28 历史快照，三者不许混说。
- 结构覆盖率：`conversion-progress.md`（**20.7% 行 / 17.1% 文件**，2026-11-29 复算）；与等价口径分开引用。
- L3 设备细则：`l3-emulator-check.md` §8；冷 refs 重建：`refs-recovery.md` §3。

### D10 l0 热重跑假红：日志里没有 `Finished :…` 就判 `compile=missing,package=missing`

- 状态：**实测（前序会话，未在本轮复跑）**。本轮只做只读脚本核对与既有日志取证，**未跑** hvigor / test-tier。
- 现象：什么都不改直接 `bash harmony/scripts/test-tier.sh l0`，hvigor 全部任务 `UP-TO-DATE`，日志里没有
  `Finished :…` 行，脚本打 `[l0] FAIL reason=compile=missing,package=missing`（`arktsErrors=0`，脚本 rc=1，
  耗时约 2 s）。前序会话记录（`harmony/.tmp-work/handover-2026-11-29.md` §6 第 1 条；reason 串为原文，
  两侧提示行按脚本 L76 / L115 的打印格式）：

```text
[L0] 只编译：hvigorw assembleHap --no-daemon（cwd=harmony；日志 …/l0.log）
[l0] FAIL reason=compile=missing,package=missing
```

- 判据（`scripts/test-tier.sh` 静态核对，本轮实读行号）：
  - L77 是唯一的构建调用 `( cd "$REPO_ROOT/harmony" && "$HVIGORW" assembleHap --no-daemon ) >"$log" 2>&1 || rc=$?`，
    **没有** clean / 强制重编开关；热态下 hvigor 跳过任务，日志自然不出现 `Finished :` 行。
  - L81 `grep -q 'Finished :entry:default@CompileArkTS' … then compile=ok; else compile=missing`；
    L82 `grep -qE 'Finished :entry:default@(PackageHap|Package)' … then package=ok; else package=missing`。
    即「编译绿/打包绿」只是**日志标记是否出现**，不看任务是被执行还是被跳过（`UP-TO-DATE` 不算证据）。
  - L106–109 拼 `reason`，顺序是 `arktsErrors=` → `compile=` → `package=` → `exit=`；L111–118 非空即打
    `[l0] FAIL` 并 `return 1`。观测到的串 `compile=missing,package=missing` 与该拼接顺序一致。
  - 静态推断（由 reason 串反推，未复跑）：该串**不含** `exit=`；按 L109，只有 `rc≠0` 且未命中签名豁免才追加
    `exit=`，所以前序会话那次 hvigor 自身 rc=0，rc=1 来自 L118 的 `return 1` —— 这是纯日志判据造成的假红，
    不是编译失败。
  - 签名豁免（L84–L103）在这里不生效：整段在 `rc -ne 0` 分支内，且要求**只**失败 `@SignHap`。
- 处置：改动过的 `.ets` 用 `touch` 强制重编后再跑 `l0`；或给 `l0` 增加冷跑入口（见下条差异）。
- 与脚本实现的差异（如实记录，不替脚本圆场）：
  - **`--cold` 不能直接救 l0**。脚本里 `COLD` 只在 L46 解析（`--cold) COLD=1; shift ;;`）、L123
    `if [ "$COLD" = "1" ]` 消费，而 L121 `tier_l1()` 是唯一读它的函数；`tier_l0()`（L57–119）全程不引用
    `COLD`。对 l0 传 `--cold` 只被解析、无效果 —— 所以 handover §6 写的「或加 `--cold`」在**当前**脚本上
    对 l0 不成立，须先实现（例如 l0 分支加 clean，或对目标 `.ets` 批量 `touch`）。L19 / L24 的注释也写明
    `--cold` 语义是「L1 用临时空 refs 验 prepare 自举」，与 l0 无关。
  - **假红日志已被覆盖，不能当样本**：`.tmp-work/reports/l0.log`（246 179 B，mtime 2026-11-29 08:09:19）
    是后续一次**真编译**的运行的日志 —— 本轮 `grep -c` 读数：`Finished :entry:default@CompileArkTS` → `1`、
    `@PackageHap` → `1`、`UP-TO-DATE` → `22`、`ArkTS:ERROR` → `0`、`Failed :` → `1`。抓假红请当场存日志
    副本，别指望事后从这份 `l0.log` 复原。
- 正确读法：`[l0] PASS` 必须同时看到 `arktsErrors=0 compile=ok package=ok`（L112）；见到 `compile=missing` /
  `package=missing` 先怀疑热跳过与增量判据，再怀疑代码。
