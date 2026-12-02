# 归档快照：apk2hap 工具反馈（已核对不再复现项）

**归档快照**：`apk2hap-cli 0.2.0`、build **5d89039a24f8**；安装目录 `~/.local/lib/node_modules/apk2hap-cli`，
mtime **2026-11-28 21:16:10**；入口 `~/.local/bin/apk2hap`。
**核对日期**：2026-11-28（Asia/Shanghai 21:3x）。
**路径口径（2026-12-03 注）**：下文的父仓前缀已记作 `<旧前缀>`（当年为 `harmony/`，2026-11-29 起仓根即产品树根）；除该替换外，命令输出字节未改。
**核对方式**：只读静态核对 + CLI 面实测；本批禁构建，**未跑整条 case、未跑 hvigor、未跑探针**。
用到的命令：`apk2hap --version`、`stat -c %y ~/.local/lib/node_modules/apk2hap-cli`、`apk2hap case -h`、
`apk2hap case --list [--cases-dir <H>/cases]`、`apk2hap case --digest --json`、
`apk2hap case --case nosuchid --json`（负向，RC=2）、`APK2HAP_CODE_ROOT=/tmp/emptyroot apk2hap case …`（负向，RC=2）、
`grep -n "resolveStagePath\|failSummary\|relPath" dist/src/orchestration/case.js`、
`grep -rhoE "signingErrors|strip-signing|stripSigning" dist`。
**归档时仍未解决项的去向**：[`../apk2hap-tool-feedback.md`](../apk2hap-tool-feedback.md)（活动页，只留未解决项）。
**本文件收录**：P0-1、P0-2、P0-3、P0-4、P1-2、P1-4、P1-5、P2-1、P2-2、v1「已确认修好的」表、文档债。

## 0. 取证环境

```text
$ apk2hap --version
apk2hap-cli 0.2.0 (/home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/dist)
build 5d89039a24f8
$ stat -c "%y" ~/.local/lib/node_modules/apk2hap-cli
2026-11-28 21:16:10.423468124 +0800
```

> 上一版反馈页的取证构建是 `efa91c8593c9`（mtime 20:43），下表结论**只对 5d89039a24f8 成立**；
> 旧构建上的现象原文一并保留在各条「原现象」里，不复述为新问题。

## 1. P0-1 外部语料只能靠「伪造 code root」（已修：`--cases-dir`）

**原现象**（16:53 版实录）：`case --case <任意路径>` 都会把 stage 里的 `cases/<id>/...` 按**代码包根**解析，
安装到 `~/.local/lib/...` 后指向工具自带的只读语料，prepare 在安装目录里炸：

```text
at file:///home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/cases/progress-manager/prepare.mjs:16:1
EROFS … path: '/mnt/d/Project/legado-with-MD3/.refs/b2/progress-manager/closure-min/Main.kt'
```

**现状**：`case -h` 已有 `[--cases-dir <dir>]`；`case --digest --json` 回报 `casesSource` 字段；
`case --list --cases-dir <H>/cases` 列出 **50** 条（裸 `case --list` 只有 31 条，见活动页第 1 条）。
→ 「必须造一个假 code root 才能用外部语料」的前提消失。注意 `--cases-dir` **只改 case 目录发现**，
不影响 stage argv（见第 2 条）。

## 2. P0-2 / P0-3 `--case` 与 stage argv 静默换源（已修：`resolveStagePath()`）

**原现象**：相对 `--case cases/<id>` 与绝对 `--case <abs>` 都落到 `codeRoot/cases/<id>`，只有工具**没有**同名 case
时才回落到 cwd；stage argv 里的 `cases/<id>/prepare.mjs` 按代码包根解析（首行日志 `# 命令: node <pkg>/cases/<id>/prepare.mjs`）。
我们的门禁一度 26 条假红/假绿都源于此。

**现状**（静态走查 `dist/src/orchestration/case.js`）：

```text
89: * 旧行为走 toolDataPath：只认代码包根，于是 `--case /my/cases/foo` 里写的
97: * 不许再静默换成工具自带的那份。非 cases/ 前缀的项继续走 toolDataPath，行为不变。
99:function resolveStagePath(item, ctx) {
762:          argv.push(resolveStagePath(item, pathCtx));
```

上位记录（同构建、2026-11-28 门禁批）：`epub-bom` / `progress-manager` 的 stage 首行已指向调用者 cwd 下的 case 副本，
RC=0。本批未复跑整条 case，只核对解析函数已进入 stage argv 路径。

## 3. P0-4 配错 `APK2HAP_CODE_ROOT` 全静默（已修，RC 从 1 变 2）

**原现象**：rc=1 且 stdout/stderr 全空，内部完整报错没有透传到 CLI 顶层（gate-runner 花 30 min 靠直接 import
`repo-root.js` 才定位）。

**现状**（本批实测）：

```text
$ APK2HAP_CODE_ROOT=/tmp/emptyroot apk2hap case --case <H>/cases/epub-bom --json
rc=2, stdout_bytes=0
stderr: case: repo-root: APK2HAP_CODE_ROOT=/tmp/emptyroot 下没有 package.json（要求同目录含 package.json，
        且有 cli/ 或 src/，或在 package.json 里声明 harmonySupportRole）；已尝试：/tmp/emptyroot
```

## 4. P1-2 没有 `--version`（已修）

```text
$ apk2hap --version
apk2hap-cli 0.2.0 (/home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/dist)
build 5d89039a24f8
```

附带好处：缓存键可以直接取 `build` 段，不必读 `package.json`。

## 5. P1-4 stage FAIL 的 JSON summary 只有栈首帧（已修：真因 + stderr 片段 + 日志路径）

**原现象**：`"summary": "exit 1：node:internal/fs/cp/cp-sync:86"`，真因只在 `out/logs/case-<id>-<stage>.log`。

**现状**：`case.js` L398 `failSummary(base, stderr, logPath, max = 200)`，L813 / L816 / L819 三处调用均传
`run.stderr` 与 `logPath`；函数体拼 `stderrTag + tail` 与 `logTag + logPath`（L403–L410），超出 200 字符时截尾并保留路径尾段。

**遗留**（已进活动页第 2 条）：JSON 里该字段仍是 `relPath(logPath)`（L779 / L789 / L841 / L935 / L947 / L959），
即日志路径**相对 cwd**；工具内部并没有把路径弄丢，只是输出基准没变。

## 6. P1-5 可达性探针把签名失败归进 `arktsErrors`（已修：拆桶 + `--strip-signing`）

**原现象**：/tmp 副本因未提交 `signingConfigs` 失败，对外表现为 `arktsErrors=1`（`Invalid profile value … auto_ohos_*.p7b`），
看起来像 ArkTS 错。

**现状**：`reachability-probe -h` 有 `--strip-signing   复制后剥离副本 build-profile.json5 的 signingConfigs（默认关）`，
并写明「签名错误数 … 仅当有 profile/signing 类失败时打印；JSON 里是 `signingErrors`」；
`dist` 内 `signingErrors` 7 处、`strip-signing` 5 处、`stripSigning` 7 处（`arkts/probe-copy.js`、`arkts/reachability-probe.js`）。

**与我们裁决的差异**：我们 2026-11-28 答复要求 **默认剥离**；作者落地为**默认关 + `signingErrors` 单列**。
判定不受影响（签名失败不再计入 `arktsErrors`），故按现状归档，不再追默认值。原始往返见下。

### 与工具作者的往返（原文，2026-11-28 消费方定稿）

**作者立场**：`--strip-signing` 默认关；只把「签名失败」从 ArkTS 桶里拆出来、**不改退出码语义**，
理由是不悄悄改变现有消费方的判定；若要改成默认剥离，需要我们点头。

**我们的答复：同意默认剥离**，附三条硬条件：

1. `--json` 顶层必须有 `signing: "stripped" | "kept"`（谁看结果都能知道签名被跳过了）；
2. 人读摘要打一行说明，例如 `signing skipped (probe judges ArkTS compile only)`；
3. 保留 `--no-strip-signing`（恢复旧行为）与显式 `--strip-signing`。

**退出码语义不要改**：红绿仍只由 ArkTS 编译决定，签名不再成为 `arktsErrors` 的来源。
「拆桶」在默认剥离下退化为 `--no-strip-signing` 时的兜底行为，两者不冲突。

**理由**：探针的目的是 ArkTS 可达性；签名失败被报成 `arktsErrors=1` 是**误报**，
默认给误报的代价（每轮排查一次假红）大于「同一工程跑出什么」发生变化带来的代价。

**我们的落地条件**：先在对照跑里确认 `arktsErrors=0` 且 JSON 有 `signing`/`signingErrors` 字段，之后才删
`scripts/gate-harmony-reach.mjs` 里「自造副本 + 剥离 signingConfigs」这段绕行；**未对照验证前不动**。

## 7. P2-1 没有 digest / 增量（已修：`case --digest`）

`case -h`：`[--cases-dir <dir>] [--list] [--digest] [--json] [--report <path.json>] [--update]`；
`--digest` 说明「只算摘要（caseSha/toolSha/digest），不执行任何 stage、不写 out/」。实测：

```json
$ apk2hap case --case <H>/cases/epub-bom --digest --json     # rc=0
{"caseId":"epub-bom","caseDir":"…/<旧前缀>/cases/epub-bom","casesSource":"explicit",
 "caseSha":"21c29d7f0c73c9ec85e89cd7386e3722b7f7f90cae3c1cd04c58165d957e7d95","caseFileCount":9,
 "toolSha":"5d89039a24f8","toolVersion":"0.2.0",
 "digest":"3eb29f8748e24f50b088bc67a92f32ee2f373709932535f02d6f27f0279a367e"}
```

## 8. P2-2 「未知 case」不给候选目录（已修）

```text
$ apk2hap case --case nosuchid --json        # RC=2
case: 未知 case：nosuchid
  已尝试（按优先级）：
    1) /mnt/d/Project/legado-with-MD3/<旧前缀>/cases/nosuchid
    2) /mnt/d/Project/legado-with-MD3/harmony/nosuchid
    3) /home/hanhaocheng/.local/lib/node_modules/apk2hap-cli/cases/nosuchid
```

（另有：绝对路径下没有 `case.json` 时明确写「不会按同名 id 回落到工具自带语料」。）

## 9. v1「已确认修好的（正向确认）」（16:53 版记录，原样保留）

| 修复 | 证据 |
|---|---|
| 探针 `cpSync` 缺 `verbatimSymlinks` | `dist/src/arkts/probe-copy.js`（新增）+ `reachability-probe.js` 引用 + `tests/reachability-probe-copy.test.ts`（61 行单测）；实测 OhmUrl 假阳性 2→0 |
| stage 产物写进安装目录 | stages 模式改为 `WORK_DIR`（595 行）后，`out/logs`、`out/case/…` 落在调用者 cwd |
| 报告结构 | `--json` 的 `counts{pass,warn,fail,skip}`、`stoppedEarly`、`remaining`、`skipReason` 足够判红，门禁直接消费 |

## 10. 文档债（我们侧，已清）

- 7 份 case README + 1 份 facts 页的 `harmony/tools/apk2hap` cwd 形态：已在 commit `4fbb1a01c` 改为全局 CLI 形态。
- 「41 份 README 仍用 `cd tools/arkts-port` + `node cli/case.ts`」：2026-11-28 21:4x 复核
  `grep -rn "node cli/case\.ts|cd tools/arkts-port" cases/**/README.md` → **0 命中**，旧形态已清。
- refs 路径：本批把 44 份 README 里的 `--refs /mnt/…/.refs` 统一改成热路径 `harmony/.tmp-work/refs`
  （保留的 16 处 `tools/arkts-port` 字样是「闭包被别案 stub 污染」的历史解释，不是可执行命令）。

## 11. 附录：环境坑（不是工具 bug）

WSL 的 drvfs 上空 `.refs/.../Main.kt` 之类**只读属性文件**被 `cpSync` 覆盖时 `unlink` 报 `EROFS`，
工具自带的 `cases/<id>/prepare.mjs` 会中招。触发路径已随 P0-2/P0-3 修好（stage 不再跑包内 prepare），
但模板里 cp 前 `rmSync(force)`/chmod 仍是更稳的写法。

## 12. 附录：v2 覆盖边界与归因（原样保留，2026-11-28 20:5x）

### 覆盖边界（防混用）

| 代理 | 域 | 真跑过 apk2hap CLI？ | 说明 |
|---|---|---|---|
| gate-runner | 切片门禁 | **是**（case / verify-fidelity / reach / 缓存） | 反馈页 apk2hap 侧的实录全部来自它 |
| nav-wire | 视图/导航 | 否（只跑过 `harmony/tools/apk2hap` 的本地脚本，该目录**已不存在**） | 对既有条目不给确认 |
| device-smoke | 构建/签名/安装 | 否（全程真机 `10.80.9.233`，未用模拟器、未用 `l3-install.sh`） | 对既有条目不给确认 |

### 归因与 Top 5（可直接甩给工具作者）

1. `--case` / stage argv 的解析基准与失败候选（P0-1/2/3）——吃掉 gate-runner 4 轮全量 ≈25 min。
2. 环境自检：`--version`、`--list` 补 `codeRoot/casesDir/dist/实际 CASES_DIR`，顶层透传 `repo-root` 报错（P0-4）。
3. `--dry-run/--explain`——一次看全解析后的 argv/cwd/env，能同时消掉 1、2。
4. `--arkts-only|skipSign` + 机器可读 `RESULT` 行（两个代理独立提出）。
5. 失败摘要带证据（stderr 末 3 行 + 日志绝对路径）与 `signing` 字段。

归因一句话：gate-runner 那批红主因是**我们侧**（门禁调用形态 + README 文档债）叠加工具路径契约不清；
工具判据本身没算错，问题是「解析到哪、为什么错」给的信息太少，把每一轮的代价放大了。

---

归档约定见 [`README.md`](README.md)。