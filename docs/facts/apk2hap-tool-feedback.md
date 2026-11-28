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
