# legado-harmony —— Legado 的鸿蒙（HarmonyOS / ArkTS）移植独立仓

本仓是 Legado（阅读）Android 源码的**鸿蒙移植工程**，2026-11-29 从上游工作副本
`HapeLee/legado-with-MD3` 的 `harmony/` 子树抽出，成为一个**自洽的独立仓**：

- 产品树（`entry/`、`cmp/`、`kmp/`、`AppScope/`、`lib/`…）就在仓根，不再是某个子目录；
- 切片证据语料 `cases/`、冷 refs `refs/`、门禁脚本 `scripts/`、门禁注册与技能 `agents/` 都在仓根下；
- 上游 Android 源码是**外部依赖**，用 `UPSTREAM.lock` pin 住一个对照提交（见下）。

历史保真说明：历史提交信息里仍带 `harmony/` 作用域前缀（`feat(harmony/cases): …`），
这是 subtree split 保留的原文，不改写；同理 `docs/`、`AGENTS.md` 里部分正文仍按旧路径书写，
属已知文档债（见文末「已知遗留」）。

## 目录结构

| 路径 | 是什么 |
|---|---|
| `entry/` | 鸿蒙主模块（ArkTS 产品代码、资源、ability） |
| `cmp/` | Compose Multiplatform 试点模块（原生产物不入库） |
| `kmp/` | KMP 测量工程 |
| `lib/` | 第三方/内嵌库产物 |
| `AppScope/`、`build-profile.json5`、`oh-package.json5`、`hvigor/`、`hvigorfile.ts` | 鸿蒙工程骨架（hvigor 构建入口） |
| `cases/` | 切片语料：58 个 `case.json`（其中 55 条切片）+ `_shared-stubs/`。**证据真身入库**，是等价性验收的唯一依据 |
| `refs/` | 冷 refs（闭包源码、golden、日志），427 个文件，**入仓**（理由见下） |
| `scripts/` | 门禁与工具脚本（见「门禁」） |
| `agents/` | 门禁注册 `gates/*.json`、技能 `skills/`、产品文件→case 映射 `test-map.json` |
| `docs/` | 流程规格（`PIPELINE.md`、`s-tier-slice-loop.md`、`arkts-three-layer-spec.md`）与证据页 `facts/` |
| `testdata/` | 切片复现所需的测试数据 |
| `UPSTREAM.lock` | 上游 pin（repo / commit / localPath），见「上游如何 pin 与同步」 |
| `AGENTS.md` | 本仓的工作不变量（资料优先级、三层划分、验收判据、写域与 git 纪律） |
| `CONTRIBUTING.md`、`.github/` | 协作流程（issue → 分支 → PR → main）、PR 模板、Issue Forms 与远程检查 workflow |
| `LICENSE`、`NOTICE` | GPL-3.0（与上游逐字节一致）与衍生关系说明 |

`.tmp-work/`（热 refs、报告、派生副本）、`out/`（case stage 产物）、`.agents/`（本地兼容链接）、
`.ohos-tools/`（本机 hvigor shim）都是本机 scratch，已被 `.gitignore` 忽略。

## 协作流程（issue → 分支 → PR → main）

`main` 只接受 PR 合并，不接受直接提交。完整规则（分支命名、推送方式、`Refs` vs `Fixes`、合并前置的证据评论、
为什么没有分支保护）见 [`CONTRIBUTING.md`](CONTRIBUTING.md)；issue 用 `.github/ISSUE_TEMPLATE/` 的 Issue Forms 建，
PR 正文用 `.github/pull_request_template.md`。

一句话版：

1. **用模板建 issue**：`bug` / `feature` / `docs`（YAML Issue Forms，必填项填满，验收判据要可复算）；`blank_issues_enabled: false`，不能开空壳 issue。
2. **切分支**：一条 issue 一条分支，`<type>/issue-<N>-<slug>`，从 `main` 切出；只改该 issue 范围内的文件
   （`refs/**`、`cases/*/golden.json`、`cases/*/actual.json` 一律不动）。
3. **推分支 + 开 PR**：本机 SSH key 不可用，用 `gh` token 的**单命令**凭据助手推送；PR 正文按模板填，
   关联行按「判据实测达成才写 `Fixes`，否则写 `Refs`」二选一。
4. **验证两层**：远程 `pr-checks` 自动跑便宜检查（`git diff --check`、JSON/YAML 解析、`bash -n`、`node --check`、
   case 目录完整性、PR 正文硬要求）；编译与门禁在本机跑，用 `bash scripts/report-pr-evidence.sh --pr <N>`
   把原始数字**贴成 PR 证据评论**——这条评论是合并前置之一。
5. **squash 合并 + 删分支**（Lead 做）：提交者不点 merge；合并后删掉远端分支。

> 本仓是 private 仓 + 免费账号，GitHub 分支保护要求 Pro（实测 `GET /branches/main/protection` → HTTP 403
> `Upgrade to GitHub Pro`），所以**没有**服务端强制的 `main` 只读；流程靠文档约定 + 证据评论 + reviewer accept 维持。
> 远程 CI 也**不可能**覆盖 `arktsErrors=0` / golden / 真机点检——托管 runner 装不了 DevEco SDK 与 hvigor。
## 怎么构建

前置（本机实测口径）：

```bash
export PATH=$HOME/.local/bin:$PATH
export OHOS_BASE_SDK_HOME=/opt/deveco-sdk/openharmony-sdk   # 需含 26.0.0/ets
# hvigor：要么 HVIGOR_HOME 指向含 @ohos/hvigor/bin/hvigor.js 的目录，要么本机造一个 shim：
mkdir -p .ohos-tools/node_modules/@ohos
ln -sfn /opt/deveco-studio/tools/hvigor/hvigor            .ohos-tools/node_modules/@ohos/hvigor
ln -sfn /opt/deveco-studio/tools/hvigor/hvigor-ohos-plugin .ohos-tools/node_modules/@ohos/hvigor-ohos-plugin
```

> **hvigor 为什么必须显式指名**：`apk2hap` 的 `DEFAULT_HVIGOR` 是写死在**某个具体工程**下的绝对路径（工具缺陷，已向上游报 issue），
> 拿不到就返回空串，含 `${hvigor}` 的 stage 会被判成 **SKIP**（SKIP 在门禁口径里不算过）。
> 因此本仓的 `scripts/test-tier.sh` 已默认 `export HVIGOR_HOME=$PWD/.ohos-tools/node_modules`，`gate-harmony-slice.mjs` 也把它下发到子进程；
> **如果你手跑 `apk2hap case …`，要自己先 export 一次**，否则会看到莫名的 `缺少 hvigor` SKIP。

四档测试入口（先便宜后贵，固定顺序 L0 → L1 → L2 → L3）：

```bash
bash scripts/test-tier.sh l0    # 只编译 + 打包（约 30s）。判据 arktsErrors=0、compile=ok、package=ok；
                               # 签名错误单独记 sign=SKIPPED-ENV，不算 L0 判据
bash scripts/test-tier.sh l1    # 受影响切片（select-tests 选中 → gate-harmony-slice --changed，带缓存）
bash scripts/test-tier.sh l2    # 产品树可达编译（reachability-probe，判据 arktsErrors===0，40–60s）
bash scripts/test-tier.sh l3    # 设备点检（模拟器 127.0.0.1:5555，3–5 分钟）
bash scripts/test-tier.sh all   # 依次 L0→L1→L2→L3，任一档红即停
```

L0 直接调用全局 `hvigorw assembleHap --no-daemon`（cwd = 仓根），日志落 `.tmp-work/reports/l0.log`。

`entry/src/main/cpp/CMakeLists.txt` 会链接 `compose::skikobridge`，该 target 由 hvigor 依据
CMP 产物注入（`PACKAGE_FIND_FILE = entry/.cxx/.../hvigor/<abi>/summary.cmake`）。因此 L0/L2 需要下面这些
**gitignored 的本地产物**，缺任一会在 `BuildNativeWithCmake` 报 `00303300 Configuration Error`（`compose::skikobridge` not found）：

| 路径 | 来源 | 本机实测体量 |
|---|---|---|
| `entry/libs/compose.har`、`entry/libs/<abi>/libkn.so` | `cmp`（CMP 试点）构建产物 | 70 MB |
| `cmp/ohpm/@cpf-kmp-cmp/compose/`（含 `libs/<abi>/libskikobridge.so`） | CMP 的 ohpm 安装产物 | 3.3 MB |
| `entry/src/main/cpp/include/<abi>/libkn_api.h` | 同一批 K/N link 产物（`napi_init.cpp` 直接 include，缺它报 `fatal error: 'libkn_api.h' file not found`） | 15747 B |
| `oh_modules/`、`entry/oh_modules/` | `ohpm install`（或 `bash scripts/setup-deps.sh`） | 6.6 MB |
| `.ohos-tools/node_modules/@ohos/{hvigor,hvigor-ohos-plugin}` | 上面的 shim | — |

这五类都不入库（`.gitignore` 明确忽略）。新 git worktree 执行 `bash scripts/link-worktree.sh` 会**从主工作树硬链接克隆**它们（`cp -al`，已存在则跳过，缺源只 WARN 不阻断）；没有主工作树可借时需自行构建 CMP 或手工复制。

## 门禁

| 门禁 | 命令 | 判据 |
|---|---|---|
| 切片行为 | `node scripts/gate-harmony-slice.mjs [--case <id>] [--changed] [--json]` | conventions 退 0；`apk2hap case` 退 0 且 `pass=true`、`counts.fail=0`、`counts.skip=0`；有 `src/store-only/` 时 `adapt-arkts --fail-on-residual` 退 0 |
| 产品可达 | `node scripts/gate-harmony-reach.mjs --product-tree [--json]` | 探针报告 `arktsErrors===0` 且 `hvigorExitCode===0`；缺 SDK/hvigor 前置即 exit 2（fail-closed，不判绿） |
| case 口径 | `node scripts/check-case-conventions.mjs [--case <id>] [--json]` | 产物路径/占位符/断言口径违规数为 0 |
| 变更选择 | `node scripts/select-tests.mjs [--base <ref>] [--files <list>] [--json]` | 输出受影响 case / reach / device 判定 |

注册入口在 `agents/gates/*.json`（`flow gate run harmony-slice` / `harmony-reach`）。
apk2hap 是**全局 CLI**（`apk2hap-cli@0.2.0`，本机实测 build 16b3a10bb167）：
解析顺序 `APK2HAP_BIN` → `~/.local/bin/apk2hap` → `PATH`，都找不到显式退 2。

单条 case 直接跑：

```bash
export ARKTS_PORT_CASE_REFS=$PWD/refs        # 也可不设：case.json 的 refsDefault = "refs"（相对 cwd）
apk2hap case --case cases/epub-book-info --json
```

## 上游如何 pin 与同步

上游 Android 源码不在本仓内，pin 在 `UPSTREAM.lock`：

```
repo:      https://github.com/HapeLee/legado-with-MD3
commit:    2e2c63c3a7d2786719919fd0b11a197af9cf29bd   # 对照基线（该仓 origin/main）
localPath: /mnt/d/Project/legado-with-MD3             # 本机上游工作副本缺省位置
```

上游根解析顺序：`APK2HAP_UPSTREAM_ROOT` > `UPSTREAM.lock` 的 `localPath` > `/mnt/d/Project/legado-with-MD3`。
**未设置且目录不存在时一律显式报错退 2**，不会静默产出空清单。

```bash
bash scripts/sync-upstream.sh                  # 报告：上游漂移多少提交、改了多少文件（已排除上游 harmony/）
bash scripts/sync-upstream.sh --commits --changed
bash scripts/sync-upstream.sh --fetch          # 先在上游工作副本里 fetch --all（不动本仓）
bash scripts/sync-upstream.sh --pin <sha> --write   # 重新钉住基线（改 UPSTREAM.lock 的 commit + syncedAt）

bash scripts/upstream-changed.sh               # 上游相对 pin 的改动文件清单（一行一个）
bash scripts/upstream-changed.sh --json        # {repo,commit,root,counts,files}
# 把上游改动折算成受影响切片并跑门禁：
bash scripts/upstream-changed.sh | paste -sd, - > /tmp/upstream-files.txt
node scripts/gate-harmony-slice.mjs --changed --files "$(cat /tmp/upstream-files.txt)"
```

`--changed` 语义（独立仓口径）：

- `--base` 缺省 → 读 `UPSTREAM.lock` 的 `commit`，比对**上游仓**（排除上游的 `harmony/` 子树，它已抽成本仓）；
- `--base <本仓 ref>` → 比对**本仓**历史；
- 两种情况都**始终**并入本仓的未提交改动（`git status --porcelain`，含未跟踪文件），
  所以「改了本仓的 case/产品文件」和「上游 Android 动了底料」两类变更都能被选中。

## refs 为何入仓

`refs/` 是切片等价性证据的冷副本（每个 case 的闭包源码 `closure-min`、golden、以及 `Main.*` harness），
本仓把它**入 git**而不是做 submodule / 外部路径，理由：

1. **可复现**：`apk2hap case --case cases/<id>` 不依赖任何外部目录就能跑；新克隆即可自验。
2. **可审计**：golden 与闭包源码随提交一起演进，`git diff` 能看出「换了 golden 还是改了实现」
   （PIPELINE 硬性规则 1「缺 golden 一律不验收」、s-tier 步 9「禁止改 golden 迁就实现」都靠这个前提）。
3. **避免历史事故**：2026-11-28 清理磁盘时误删父仓 `.refs`，导致 51 ran / 22 pass / 29 fail 的假红
   （见 `docs/facts/refs-recovery.md`）；入仓后不会再因本地清理而「证据消失」。
4. 体积可接受：427 个文件，3.7 MB（`du -sh refs`）/ 2.9 MB 表观大小（`du --apparent-size`）。
   热 refs（`.tmp-work/refs`）仍由 `scripts/sync-case-refs.mjs` 从 `refs/` 按文件清单增量补齐。

## case.json 的外部路径怎么解析

`cases/<id>/case.json` 有两类外部引用，独立仓下的解析规则：

- `upstream.paths`：历史上写的是**上游仓绝对路径**（`/mnt/d/Project/legado-with-MD3/app/...`）。
  现在按「上游仓相对路径」使用——把任一已知上游根前缀（`APK2HAP_UPSTREAM_ROOT`、`UPSTREAM.lock` 的
  `localPath`、缺省 `/mnt/d/Project/legado-with-MD3`）剥掉后再与变更文件比；**绝对路径存在时仍直接用**（兜底）。
  自检：`node scripts/select-tests.mjs --verify-upstream`（改 `APK2HAP_UPSTREAM_ROOT` 即可验证可重定位）。
- `external.refsDefault`：已统一为 `"refs"`（相对 cwd）。因此 case 命令**在本仓根下执行**才能解析到
  `<repo>/refs`；从别处执行请显式给 `--refs` 或设 `ARKTS_PORT_CASE_REFS=$PWD/refs`。门禁脚本一律显式传绝对 `--refs`。

## 已知遗留

- `docs/facts/**` **故意保留**旧路径与旧数字：它们是切分之前的实测快照，改了就等于篡改历史；
  该目录 `README.md` 顶部有统一前置说明。
- `docs/known-deviations.md`、`docs/TRANSLATION-AUDIT.md`、`docs/kmp-cmp-pilot-prep.md` 属记录型页面，
  其中的 `harmony/...` 引用同属快照，未改。
- 产品树（`entry/**`）里的注释仍按旧路径书写；其中 `entry/src/main/ets/data/LegacyColumnMap.ets` 是
  `scripts/data` 的生成物，改注释必须连生成器与生成物一起重写，留给后续单独一批。
- 3 个非切片 case（`js-ts`、`js-ts-yoga`、`legado`）的 `upstream.paths` 里 3 条指向已不存在的
  `.refs/...` 与父仓外的 `/mnt/d/Project/dsh-TUI/...`，父仓里本来也不存在，未修。
