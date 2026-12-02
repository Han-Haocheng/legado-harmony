# CI 验证分级（什么放 PR 上跑，什么必须本机跑）

> 定于 2026-11-30。用户令：**验证尽量放到 PR 上跑，别在本地反复跑**。
> 本页给三档分级，以及已落地的 slice-subset job 的口径与边界。
> **本页不绑单一快照**：step 列表与数字以 `.github/workflows/pr-checks.yml` 现文件为准（最近校对 2026-12-03，`feat/ui-batch4 @ 1f83989`）；历史读数见 `docs/facts/`。

## 0. 一句话分级

| 档 | 判据 | 例子 | 载体 |
|---|---|---|---|
| **A 已在 CI** | 不需要任何编译器，纯文本/语法/结构检查 | JSON/YAML/Shell/Node 语法、case 目录完整性、PR 正文 | .github/workflows/pr-checks.yml → cheap-checks |
| **B 能在 ubuntu-latest 跑** | 只要 JDK + kotlinc + Node，不需要 DevEco SDK / hvigor | apk2hap 的 jvm 切片链路（prepare→golden→replay→fidelity→adapt） | 同文件 → **slice-subset（本次新增）** |
| **C 必须本机** | 需要 HarmonyOS SDK / hvigor / 模拟器 / 真机 | l0 assembleHap、l2 reach、l3 设备点检、build-hap/sign-hap、ui-check | 本机 test-tier.sh + report-pr-evidence.sh 贴证据 |

## 1. A 档：已在 CI（cheap-checks，ubuntu-latest；11 个 step，按 workflow 顺序）

| 检查 | 命令实质 | 失败含义 |
|---|---|---|
| 工作区洁净 | git diff --check base...HEAD | 尾随空格 / 冲突标记残留 |
| JSON 解析 | jq empty 遍历 cases/**/*.json、agents/**/*.json | case.json / golden.json / 门禁注册写坏 |
| YAML 解析 | yaml.safe_load 遍历 *.yml / *.yaml | Issue Forms 或 workflow 语法错 |
| Shell 语法 | bash -n 遍历 *.sh | 脚本语法错 |
| Node 语法 | node --check 遍历 *.mjs / *.cjs | 脚本语法错 |
| case 目录完整性 | case.json+golden.json 存在、id==目录名、非 runner case 的 stages 非空、有 src/ 就必须有 prepare.mjs | 语料目录残缺 |
| UI 令牌门禁（基线棘轮 · 只降不升） | `node scripts/check-ui-tokens.mjs`：当前值 <= 基线即过（不是必须为 0，是「不许比昨天多」） | 任一文件超出基线（新增字面量债） |
| 主题预设数据与 golden 一致（1128 值） | `node cases/color-scheme-presets/run.mjs --json` 后判 `pass===true`；无上游树时 g1 记 skip、g2/g3 照跑 | 1128 个色值与仓内 committed golden 不一致 |
| PR 正文 | 含 Fixes/Refs #N 且保留「未验证项」一节 | 正文不合格 |

权限：顶层 permissions: contents: read（两个 job 共用，本次未放宽）。

## 2. B 档：能在 ubuntu-latest 跑（本次新增 slice-subset）

能跑的原因：切片的 jvm 链路只需要 java + kotlinc + node；refs/ 里的闭包与 golden 输入随仓入库；
上游 Kotlin 源码按 UPSTREAM.lock 的 commit 现 clone；apk2hap CLI 按 workflow 里的 APK2HAP_SHA 现构建。
全链路不依赖作者机器上的绝对路径。

### 2.1 job 干什么（10 步）

1. actions/checkout（fetch-depth: 1）。
2. actions/setup-node@v4 → Node 22。
3. actions/setup-java@v4 → temurin 17。
4. 装 Kotlin 编译器 **2.4.21**（与本机 kotlinc -version 一致；同时给 /usr/bin/kotlinc 补软链，避开 gen-golden 里的探测分支）。
5. 读 UPSTREAM.lock 的 repo / commit，git init + fetch --depth 1 origin <commit> + checkout FETCH_HEAD，
   导出 APK2HAP_UPSTREAM_ROOT（缺键即红，不静默跳过）。
6. git clone apk2hap-cli 到 APK2HAP_SHA → npm ci → npm run build:dist，导出 APK2HAP_BIN，
   并把 dist/bin 加进 PATH（case.json 的 stage 用裸命令 apk2hap 起子进程，PATH 缺它就 ENOENT —— 该现象已报上游 #38）。
7. apk2hap --version 自检（两行，可对提交）。
8. 让 case.json 里写死的上游路径可解析：把 pin 的上游 clone 软链到 `/mnt/d/Project/legado-with-MD3`（缺 3 个入口即红；不改仓内 cases/ 数据）。
9. bash scripts/ci-slice-subset.sh --refs "$PWD/refs" 跑 3 条代表切片。
10. 上传 .tmp-work/reports/ci-slice（if: always()）。

### 2.2 判据（fail-closed，写在 scripts/ci-slice-subset.sh 里）

任一条不成立 → 非零退出：

1. gate-harmony-slice.mjs --case <id> 退出码为 0；
2. 报告 pass === true；
3. counts.fail === 0 **且** counts.skip === 0（SKIP 与 FAIL 同罪）；
4. counts.ran >= 1 —— 专防「选中 0 条也 pass:true」的 fail-open（本仓 issue #10 的现象）。

不用 --changed：PR 上改动集几乎总命中或总落空，而 --changed 的空选语义是 fail-open；
子集用**显式 --case 列表**，跑没跑由 counts.ran 自证。

### 2.3 代表切片（3 条）与选定理由

| case | 覆盖面 | 上游入口 |
|---|---|---|
| ai-chat-repository | 数据仓库（AI 会话/分支编排），data/repository | app/.../data/repository/AiChatRepository.kt |
| cache-download-repository | 缓存/下载状态机，model/cache | app/.../model/cache/CacheDownloadRepository.kt |
| book-source-repository | 书源仓库（核心数据面，带 freeze 阶段） | app/.../data/repository/BookSourceRepository.kt |

为什么只 3 条：PR 上的子集是「防止等价性无声倒退」的信号，不是全量验收；3 条控制在 5–8 分钟内，
且分别押在数据仓库、缓存状态机、书源三条不同链路上。
加/换 case 的门槛：jvm（kotlinc 可编）、不依赖设备与 hvigor、refs/<lane>/<id>/ 已入仓、
本地 bash scripts/ci-slice-subset.sh --case <id> 能绿。

## 3. C 档：必须本机（HarmonyOS SDK / 设备）

| 检查 | 代表命令 | 为什么上不了云 |
|---|---|---|
| L0 编译 | bash scripts/test-tier.sh l0（assembleHap） | 需要 DevEco Studio SDK + hvigorw，托管 runner 没有 |
| L2 产品可达 | node scripts/gate-harmony-reach.mjs --product-tree --json | 判据 arktsErrors===0 且 hvigorExitCode===0，同样要 hvigor + SDK |
| L3 设备点检 | bash scripts/test-tier.sh l3 / scripts/l3-install.sh | 需要模拟器（127.0.0.1:5555）或真机 + hdc |
| 出包/签名 | apk2hap build-hap / sign-hap | 需要 SDK 工具链与签名材料 |
| UI 核查 | apk2hap ui-check | 需要设备 dumpLayout + 截图 |

这些仍按 CONTRIBUTING §6.2 在本机跑一次（只合并前跑，不在每个提交跑），原始输出用 report-pr-evidence.sh 贴回 PR。

## 4. 已知边界（读之前先认这几条）

- slice-subset 只覆盖 3 条代表 case：**通过 ≠ 全量等价**。全量等价目前是 55 条池，本机 gate-harmony-slice.mjs --no-cache（约 13 分钟）。
- CI 绿 ≠ 等价性达标：等价性只认 golden + verify-fidelity（AGENTS.md §4.1），且要求 totalItems > 0。
- kotlinc 版本必须与本机一致（当前 2.4.21）：换版本会改 gen-golden 的编译产物，可能让 fidelity 假红/假绿。升级时同步改 workflow 的 KOTLIN_VERSION 与本页。
- refs/ 必须保持入仓（.gitignore 故意不忽略它）：CI 不重建闭包，只读现成的；refs 缺失会在脚本第一道检查就红。
- APK2HAP_SHA 是必改项：升级工具后要在同一个 PR 里改它，并附 apk2hap --version 两行作为证据。

## 5. 复算

本地等价于 CI 的切片子集（不依赖 GitHub）：

    bash scripts/ci-slice-subset.sh --refs ./refs

只跑其中一条：

    bash scripts/ci-slice-subset.sh --case book-source-repository

语法校验（cheap-checks 同款）：

    python3 -c "import yaml;yaml.safe_load(open('.github/workflows/pr-checks.yml'))"
    bash -n scripts/ci-slice-subset.sh

判据实现文件：`scripts/ci-slice-verdict.mjs`（读单 case 报告 → 输出 OK/BAD；被 `ci-slice-subset.sh` 调用，单独存在是为了能本地单测一行判据）。
