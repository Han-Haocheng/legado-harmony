# apk2hap 工具反馈（活动页：只留未解决）

> 状态：实测。**取证构建**：`apk2hap-cli 0.2.0`、build **5d89039a24f8**（安装目录 mtime 2026-11-28 21:16:10），
> 入口 `~/.local/bin/apk2hap`；下表「实测」均指这一构建（2026-11-28 21:4x 只读核对，**未跑整条 case、未跑 hvigor、未跑探针**）。
> 已归档：`archive/apk2hap-tool-feedback-2026-11-28-5d89039a24f8.md`（5d89039a24f8）——P0-1/2/3/4、P1-2/4/5、P2-1/2 与
> v1「已确认修好的」表、文档债都已整段搬到那里；本页不再保留已修条目。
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
