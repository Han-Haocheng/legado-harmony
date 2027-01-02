## 2027-01-02 facts 刷新收口读数（case 条数现算 + 新增 case 计数；门禁与构建未重跑）

代码快照：`origin/main @ 7853698`（tree `46b7a36`）｜日期：2027-01-02（Asia/Shanghai）｜状态：**实测**（case 条数、`git diff` / `git rev-list` 计数与结构覆盖率复算为本轮实跑；L0/L1/L2/L3、全量 build、reach 与逐 case `--no-cache` 本轮未重跑）

| 项 | 读数 | 来源 / 命令 |
|---|---|---|
| case 条数（现算） | **178** | `ls cases/*/case.json \| wc -l` @7853698 |
| 相对 `dd9a60a` 新增 case | **80** | `git diff --diff-filter=A --name-only dd9a60a..HEAD -- cases` 过滤 `/case.json`：同一命令 `dd9a60a` 98 → 178；名单见下 |
| 期间合入 main | **218** 个 merge PR（`--first-parent` 提交 218、`--merges` 341 含分支内合流、非 merge 提交 372） | `git rev-list --count --first-parent dd9a60a..7853698`；`git log --oneline --merges dd9a60a..7853698 \| grep -c 'Merge pull request'` |
| 相对 `38d4eda` 期间合入 | 293 个 merge（`--merges`，含分支内合流）/ 308 个非 merge 提交 | `git rev-list --count --merges 38d4eda..7853698`、`--no-merges` |
| 结构覆盖率复算 | `android=2064f/400266l matched=941f/162306l => 40.5% lines, 45.6% files`；`ets=1415`；rc=0 | `bash docs/facts/conversion-progress.repro.sh` @7853698（结构口径见 `conversion-progress.md`，引用连 sha 与日期） |
| 未验证项（本轮未重跑） | L0（`test-tier.sh l0`）、L1、L2、L3（设备点检）、全量 build、reach、其余 case 的 `--no-cache` | 上一节 @dd9a60a 与 2026-12-15 @3abd982 的读数只作其树 sha 的证据 |

新增 case（80 条，`git diff --diff-filter=A --name-only dd9a60a..HEAD -- cases` 过滤 `/case.json`）：`analyze-rule-m2-basics`、`cn-compare-golden`、`data-d1-api`、`data-d2-rule`、`data-d3-entities`、`domain-b1`、`domain-b2`、`domain-b3`、`domain-b4`、`domain-b5`、`engine-registry-wiring`、`epub-bom-proxy`、`epub-date-event`、`epub-dom-util`、`epub-guideref-chain`、`epub-io-util`、`epub-manifest-props`、`epub-ncx-reader`、`epub-package-doc-base`、`epub-package-doc-reader`、`epub-package-metadata-reader`、`epub-reader-chain`、`epub-spineref-linear`、`epub-urlencode`、`epub-xml-reader`、`epub-zip-surface`、`help-h1-basics`、`help-h2-bigdata`、`help-h2-coroutine`、`help-h2-ratelimit`、`help-h3-localconfig`、`help-h3-style-svg`、`help-h3-themeconfig`、`help-h3-tip-source`、`help-h4-crypto`、`help-h5-book-image`、`help-h5-source-extensions`、`help-h5-source-help`、`help-h5-video-preload`、`http-tts-request`、`lib-a1-selectitem`、`manga-data-gateway-wiring`、`manga-png-writer`、`manga-reader-sheets`、`misc-m1-constants`、`misc-m2-logic-roots`、`misc-m3-logic-roots`、`misc-m4-web`、`misc-m5a-logic-roots`、`mobi-b1b2`、`mobi-b34`、`mobi-b5`、`mobi-b6`、`mobi-import-fail-loud`、`model-m3-localbook`、`model-remote-m5`、`multitts-import`、`readaloud-ai-cast-usecase`、`readaloud-b0-b1`、`readaloud-bgm-store`、`readaloud-cast-misc`、`readaloud-cast-store`、`readaloud-cloud-tts`、`readaloud-cloud-tts-synth`、`readaloud-config-rows`、`readaloud-http-tts-catalog`、`readaloud-local-resolver`、`readaloud-media-control`、`readaloud-system-tts-synth`、`readaloud-voice-pool-store`、`readaloud-wave1`、`reader-chapter-input`、`restore-transaction-injection`、`rss-source-importer`、`utils-u1-pure-extensions`、`utils-u2-formatters-encoding`、`utils-u3-string-codecs`、`utils-u4-string-ext-convert`、`utils-u5-json-xml-image-url`、`utils-u6-network-cache-log-thread`。

- case 条数只回答「`cases/` 下有多少条 case」，与结构覆盖率（`facts/conversion-progress.md`）、等价覆盖率（本页 golden 读数）都不是一个口径，三者不得合成。
- 引用本节须连树 sha `7853698` 与日期一起引；本节未重跑任何门禁，不得写成「全量门禁绿」。

## 2026-12-15 §6 收口批 2 读数（case 条数现算 + 7 条新增 case + 合并后全量 build/reach 含阳性对照）

代码快照：`origin/main @ dd9a60a`（tree `24ed170`）｜日期：2026-12-15（Asia/Shanghai）｜状态：**实测**（case 条数、7 条新增 case 的 `--no-cache` 门禁、全量 `scripts/build.sh`、`gate-harmony-reach --product-tree`（含阳性对照三读数）均为本轮实跑；L0/L2/L3 与其余 case 未重跑）

| 项 | 读数 | 来源 / 命令 |
|---|---|---|
| case 条数（现算） | **98** | `ls cases/*/case.json \| wc -l` @dd9a60a |
| 相对 `3abd982` 新增 case | **7** | `git diff --diff-filter=A --name-only 3abd982..HEAD -- cases`：`backup-restore-repository`、`manga-page-source-extract`、`multitts-voicepack`、`pdf-pixel-chain`、`refresh-toc-usecase`、`txt-no-toc-byte-slice`、`webdav-backup-chain` |
| 新 case `--no-cache` 干净树首跑 | **4 PASS / 3 FAIL**：PASS = `webdav-backup-chain`（`ran1/pass1/fail0`，322 ms）、`backup-restore-repository`（264 ms）、`refresh-toc-usecase`（233 ms）、`multitts-voicepack`（1,975 ms）；FAIL = `pdf-pixel-chain`、`txt-no-toc-byte-slice`、`manga-page-source-extract`（均 `prepare:FAIL(exit 2)`「缺 gen-golden 产物 …（先跑 golden stage）」，151–166 ms） | `node scripts/gate-harmony-slice.mjs --case <id> --no-cache --json` @dd9a60a |
| 同上三案补跑自身 golden stage 后 | **3/3 PASS**：`pdf-pixel-chain`（520 ms）、`txt-no-toc-byte-slice`（580 ms）、`manga-page-source-extract`（518 ms），均 `ran1/pass1/fail0` | 先 `apk2hap gen-golden --lang js-ts --main cases/<id>/src/oracle.mjs --out out/case/<id>/golden --json`（`GEN_RC=0`，三条）再同上；补跑后 `git status --porcelain cases/<id>` 为空（冻结 `golden.json` 与入库版逐字节一致） |
| 旧 case 重跑 | `webdav-multistatus` **PASS**（332 ms，`ran1/pass1/fail0`） | 同上 |
| 全量构建（合并后，本卡主义务） | **`BUILD_RC=0`**、日志 **`ERROR` 0 行**；产物 `entry/build/default/outputs/default/entry-default-unsigned.hap` + 副本 `out/legado-3.26.68-main-dd9a60a.hap` | `bash scripts/build.sh` @dd9a60a（`DEVECO_SDK_HOME=/opt/deveco-sdk`，hvigor `/opt/deveco-sdk/cmdline-tools/hvigor` 6.26.22）；日志 `.tmp-work/logs/build-391.log`（worktree 内、未入库） |
| reach 探针（干净树，读数 ①） | `arktsErrors=0`、`hvigorExitCode=0`、`spawnError=null`、`warnArktsErrors=0`、`probeModules=1125`、`totalEts=1126`、`injectedFiles=1126`、`missing=0`；gate rc=0 | `node scripts/gate-harmony-reach.mjs --product-tree --json --hvigor .tmp-work/hvigor-shim` @dd9a60a；报告 `.tmp-work/gates/reach-391-base.json` |
| 阳性对照（注入必错，读数 ②） | `arktsErrors=1`、`hvigorExitCode=255`、`spawnError=null`、`probeModules=1125`、`totalEts=1126`、`missing=0`；报文 `Type 'string' is not assignable to type 'number'.`（`data/ServerDaoImpl.ets:116`，`rule="?"`）；gate rc=1 | 追加 `const __probe_type_error: number = "x";` 后同命令；报告 `.tmp-work/gates/reach-391-ctl.json` |
| 阳性对照（撤回后，读数 ③） | `arktsErrors=0`、`hvigorExitCode=0`、`spawnError=null`、`missing=0`；gate rc=0 | `git checkout -- entry/src/main/ets/data/ServerDaoImpl.ets` 后同命令；报告 `.tmp-work/gates/reach-391-rev.json` |
| 未验证项（本轮未重跑） | L0（`test-tier.sh l0`）、L2、L3（设备点检）、其余 case 的 `--no-cache` | 上一节 @3abd982 与 2026-12-12 @80326bc 的读数各自只作其树 sha 的证据 |

- **三读数含义**：① 普通绿 → ② 注入一条确定类型错误后 `arktsErrors` 由 0 变 1（证明探针不是 fail-open 假绿）→ ③ 撤回后回到 0/0。三次的 `totalEts / probeModules / injectedFiles / missing` 完全一致，读数可比。
- reach 的阳性对照由调用方自己加（探针无内置 fail-open 自证，见 `AGENTS.md` §4.2 与 `docs/facts/apk2hap-021-upgrade.md`）；注入与撤回都在同一棵树，撤回后 `git status --porcelain entry/src/main/ets/data/ServerDaoImpl.ets` 为空。
- **本卡补的是 #337 那批的欠账**：提交门禁「合并后必须重跑一次全量构建」（`AGENTS.md` §4.2）；本节的 build/reach 三读数只作树 `dd9a60a` 的证据，不得移作其它树 sha 的证据。
- **新 case 的干净树 bootstrap 缺陷（本次实测，`cases/**` 在写域外未改）**：三案把 `prepare` 排为第 1 个 stage，而该 `prepare.mjs:24` 断言 `out/case/<id>/golden/golden.json` 存在（`out/` 不入库、干净树必缺）→ 干净树必红；先跑自身 `golden` stage 即全绿。
- case 条数只回答「`cases/` 下有多少条 case」，与结构覆盖率（`facts/conversion-progress.md`）、等价覆盖率（本页 golden 读数）都不是一个口径，三者不得合成。
- **合并后复验（main 已前进）**：本节读数取得后 `origin/main` 由 `dd9a60a` 前进到 `1cb181e`（PR #395 / #388：改 `service/PdfBookParser.ets`、`service/localBook/import/ImportPlatform.ets`、`view/ReaderView.ets` 等，**无新增 `.ets`**）。本卡 `git merge origin/main` 后（合并提交 `d67606e`）复跑：`bash scripts/build.sh` **BUILD_RC=0、`ERROR` 0 行**（日志 `.tmp-work/logs/build-391-merge.log`）；`node scripts/gate-harmony-reach.mjs --product-tree --json --hvigor .tmp-work/hvigor-shim` → **`arktsErrors=0`、`hvigorExitCode=0`、`spawnError=null`、`probeModules=1125`、`totalEts=1126`、`injectedFiles=1126`、`missing=0`**，gate rc=0（报告 `.tmp-work/gates/reach-391-merge.json`）；`bash docs/facts/conversion-progress.repro.sh` 首行仍为 `android=2064f/400266l matched=698f/134730l => 33.7% lines, 33.8% files`、`ets=1126`。即上表 `dd9a60a` 读数在合并树上复现，`AGENTS.md` §4.2 的「合并后重跑」义务落在本 PR 最后一次合并后的树上。

## 2026-12-15 §6 收口读数（case 条数现算 + 新 case 实跑）

代码快照：`origin/main @ 3abd982`（tree `82a4027`）｜日期：2026-12-15（Asia/Shanghai）｜状态：**实测**（case 条数与两条新 case 的 `--case --no-cache` 门禁为本轮实跑；全量 L1/L2/L3 与 reach 探针**未重跑**，见「未验证项」行）

| 项 | 读数 | 来源 / 命令 |
|---|---|---|
| case 条数（现算） | **91** | `ls cases/*/case.json` 后 `wc -l` @3abd982；同值复核：`git ls-tree -r --name-only HEAD cases` 过滤 `case.json` |
| 同命令复算 `80326bc` | 80 | 同一命令两读；**不与上一节自记的「cases/ 74→76」跨节相减**（上一节是该轮自己的清点口径） |
| 相对 `80326bc` 新增 case | **11** | `b3-repoimpl-wave1`、`b3-repoimpl-wave2`、`backup-rss-domain`、`js-host-ajax-f4`、`js-host-cache-f1`、`js-host-cookie-f2`、`js-host-log-f3`、`js-host-source-scope-a3`、`js-jsonpath-p2`、**`txt-toc-rule-selector`**、**`webdav-multistatus`** |
| 新 case 门禁（`--no-cache`） | **`webdav-multistatus` PASS**，`counts={pass:1,warn:0,fail:0,skip:0}`，208 ms；**`txt-toc-rule-selector` PASS**，`counts={pass:3,warn:0,fail:0,skip:0}`，302 ms | `node scripts/gate-harmony-slice.mjs --case <id> --no-cache --json` @3abd982；两条均 `mode=stages`（txt-toc 3 步 = prepare / replay / fidelity，webdav 1 步 = check；`adapt` 两步均 NA） |
| 期间合入 main | 138 个 merge PR（#157–#370 区间）、201 个非 merge 提交 | `git log --oneline --merges 80326bc..3abd982` 计数 |
| 未验证项（本轮未重跑） | 全量 L1、L2（`test-tier.sh l2`）、L3（设备点检）、reach 探针 | 上一节 2026-12-12 的 build/reach/L1 读数是树 `80326bc` 的证据，**不得当作 3abd982 的证据** |

- 引用本节须连树 sha `3abd982` 与日期一起引；等价口径仍以 golden + `verify-fidelity` 为准，两条新 case 的 PASS 属**行为 / 等价门禁**读数，不是结构覆盖率、也不是进产品证据（进产品判据见 `AGENTS.md` §4.2）。
- case 条数只回答「`cases/` 下有多少条 case」，与结构覆盖率（`facts/conversion-progress.md`）、等价覆盖率（本页 golden 读数）都不是一个口径，三者不得合成。

## 2026-12-12 M1 收口读数（m1-verify 判定，引 [#125 收口评论](https://github.com/Han-Haocheng/legado-harmony/issues/125#issuecomment-7631084799)）

代码快照：`origin/main @ 80326bc`（version 32630/3.26.30，totalEts 1081）｜日期：2026-12-12｜状态：**实测（m1-verify 判定：M1 退出判据五项全部达标）**

| 项 | 读数 | 来源 |
|---|---|---|
| case 门禁（--no-cache） | **ran 64 / pass 64 / fail 0** @2d41e96 | #125 收口读数（2026-12-11） |
| 干净全量构建 | **BUILD_RC=0**，33 s，hap 30,458,872 B @80326bc | m1-verify（波 2 装配链一轮归零 #154→#156） |
| reach 探针 | **arktsErrors=0 / hvigorExitCode=0**，probeModules=1080，totalEts=1081，missing=0 @80326bc | m1-verify |
| 新 case 待攒批 | bookshelf-manage-cache-counts（#146）、repoimpl-wave1 golden（#150/#154）；cases/ 74→76 | m1-verify |

- 读数引用规则不变：引用本节须连树 sha（80326bc / 2d41e96）、日期与来源评论一起引；等价口径仍以 golden + verify-fidelity 为准，本节 build/reach 读数是**进产品验证**证据，不是等价覆盖。

## 2026-11-29 批次重跑（`epub-book-info` 收口后）

代码快照：`harmony/feat-m1 @ b0f07de4e`；`harmony/ohos7` 已自 `f4b00a7f0` 基线对本分支做**单次** `--no-ff` 合并，两 ref 树相同；其后只余 `docs/facts/*.md` 文档改动（不参与同名配对），合并提交 sha 见 `git log --first-parent harmony/ohos7 -1`｜日期：2026-11-29｜状态：**实测**（L1 / L2 / L3 三档；L3 见下表 L3 行的三档结论，**不是无条件 PASS**）

| 层 | 命令 | 结果 | 用时 | 证据 |
|---|---|---|---|---|
| L1 | `node scripts/gate-harmony-slice.mjs --changed --json` | `pass=true`，`counts={ran:29,pass:29,fail:0,skippedCached:24}` | 303 459 ms | `.tmp-work/reports/l1-batch-1225.json` |
| L2 | `bash scripts/test-tier.sh l2` | `结论: PASS`，`arktsErrors=0 warn=0 probeModules=663 totalEts=664 injectedFiles=664 missing=0 hvigorExitCode=0` | 63 980 ms | `.tmp-work/reports/reach.json`、`.tmp-work/reports/l2-batch-1232.log` |
| L3 | `device-smoke` 点检（`hdc` / `uitest dumpLayout` / `hilog` / 拉库复核） | **安装启动 通过（需先 `hdc uninstall`：`hdc install -r` 退出码 0 却假成功，实为 `code:9568332 install sign info inconsistent`）；首屏渲染 通过（`layout-home2.json` 58 433 B + 1256×2760 截图）；EPUB 取值链 二次导入通过、首次导入回退文件名（`dc:title`/`dc:creator` 已落 `books`）；阅读链路未验证（`chapters` 0 行）** | — | `l3-emulator-check.md` §9、`.tmp-work/device-smoke/` |

- **L1 只能这样报**：本轮 29 条实跑全绿 + 24 条缓存命中（`SKIPPED_CACHED`）。按仓库口径 SKIP 不算过，所以**不是 53/53 全绿**；下一段的 53/53 是 `d06852de7` 那次 `--no-cache` 的读数。
- `l0` 同日重跑：`[l0] PASS arktsErrors=0 compile=ok package=ok sign=ok`（`sign` 已不再是 `SKIPPED-ENV` —— 用户签名配置生效，l0 红不能再归因为「签名环境跳过」）。

---
## 2026-11-29 更新：53 条口径（本页后续 37 条快照仅作历史）

树 sha：`harmony/feat-m1 @ d06852de7`｜日期：2026-11-29｜状态：**实测**（L1 = 53 条批次实测；L2 / L3 为同日早先一轮，本轮未重跑）

| 层 | 命令 | 结果 | 用时 | 证据 |
|---|---|---|---|---|
| L1 | `node scripts/gate-harmony-slice.mjs --changed --no-cache --base origin/main` | `pass=true`，`counts={ran:53,pass:53,fail:0,skippedCached:0,skippedNotSelected:0,failedRetry:0}` | 255 068 ms | `.tmp-work/reports/gate-b36.json` |
| L2 | `bash scripts/test-tier.sh l2`（派生副本剥离签名） | `结论: PASS`，`arktsErrors=0 warn=0 probeModules=663 totalEts=664 missing=0 hvigorExitCode=0` | 28 127 ms | `.tmp-work/reports/l2-merge.log`、`reach.json` |
| L3 | `bash scripts/test-tier.sh l3` | **`SKIPPED-ENV`**：`hdc list targets=[Empty]`，`rc=2`；DevEco 模拟器 CLI headless 启动崩（见 `l3-emulator-check.md` §8） | — | `.tmp-work/reports/l3-merge.log`、`emulator.log` |

- 切片池由 37 扩到 **53**（`e1129a074` 注册表重建 26→51、实际跑出 52；`d06852de7` 并入 `epub-book-info` 后 53）。
- 2026-11-29 早先一次 `--changed` 得到 51 ran / 22 pass / 29 fail，红因是 20G 清理删掉冷 `.refs`，**不是回归**；重建闭包后 52/52 全绿，本轮并入 `epub-book-info` 后 53/53 全绿，过程见 `refs-recovery.md`。
- L2 必须在**派生副本**上跑并剥离 `build-profile.json5` 的签名配置，否则 hvigor 读不到用户签名材料；本层用的正是 `test-tier.sh l2` 的 stage 布局。
- L3 未通过不等于代码红：本机现在没有运行中的模拟器，且 CLI 无法 headless 拉起；需要用户在 DevEco Studio GUI 里启动后再跑 `bash scripts/test-tier.sh l3`。
- **L2 / L3 本轮未重跑**：表中 L2、L3 两行是同日早先一轮（52 条口径）的实测值，`gate-b36` 只跑了 L1；引用时不要写成 53 条批次三层齐绿。

---
# 门禁矩阵复核（37 条切片独立重跑）

树 sha：`harmony/ohos7 @ 32306b39d`｜日期：2026-11-28｜状态：**实测**（首轮 37 条于 12:03:26–12:06:51 在 `5ff6b70f5` 上逐条串行跑完、wall 205s；`cast-markers` 于 12:2x 在保真修复提交 `32306b39d` 上重跑）｜证据落盘：`harmony/.tmp-work/facts-docs2/results/<id>.json`（37 份 gate 报告）、`harmony/.tmp-work/facts-docs2/fidelity/<id>.json`（37 份 verify-fidelity 报告）、运行脚本 `harmony/.tmp-work/facts-docs2/run-gate.sh`

## 命令

```bash
# 0) refs 可写副本（本轮一次性准备，20M）
cp -a .refs/b1 .refs/b2 .refs/s1 .refs/s2 harmony/.tmp-work/facts-docs2/refs/

# 1) 行为门禁：逐条串行，一次一个 --case
node scripts/gate-harmony-slice.mjs --case <id> \
  --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/facts-docs2/refs --json

# 2) 保真复核（本页 fidelity 列的数字来自这一步，见口径 3）
node tools/arkts-port/cli/verify-fidelity.ts \
  --golden cases/<id>/golden.json \
  --actual cases/<id>/actual.json --json
```

- 37 次 `--case` 串行，不并行（kotlinc/javac 不并发多开，见 `s-tier-slice-loop.md` 铁律 4）。
- 脚本的全量语义：带 `--json` 但不带 `--case`、且工作区没有命中 `cases/<id>/` 的改动时回退全量；`HARMONY_SLICE_ALL=1` 会连带 3 条非切片（`js-ts`、`js-ts-yoga`、`legado`），故本页清点只用 `--case`。

## 结论

| 项 | 值 |
|---|---|
| 切片总数 | **37**（40 个 `case.json` − 3 条非切片，见口径 2） |
| gate PASS | **37 / 37** |
| gate FAIL | **0** |
| 逐条 counts | 34 例 `{pass:5,warn:0,fail:0,skip:0}`、3 例 `{pass:6,...}` |
| `pass=6` 的 3 例 | `book-knowledge-repository`、`check-book-content-quality-usecase`、`default-manga-reader-session`（各多一个 `diff:PASS`） |
| 逐条串行 wall | **205s**（各 case `durationMs` 求和 **203 299 ms**，两种口径见口径 6） |
| 最慢单 case | `whole-book-page-coordinator` **8 928 ms** |
| 最快单 case | `epub-string-util` **1 046 ms** |
| fidelity（case 内 actual，37 条） | **37 / 37 PASS**、`fidelityPct=100`、`missingScenarios=0`、合计 **2 957 项 / 448 场景**（`cast-markers` 修复后 231/17 计入；修前口径为 2 936 / 447）、最小 9 项 / 最大 921 项 |
| 覆盖范围 | 只覆盖**行为 / 等价门禁**；**不覆盖 reachability**（见口径 4） |

- 今日新增 9 条：`epub-string-util`、`umd-reader`、`string-utils`、`epub-bom`、`epub-relator`、`epub-metadata`、`epub-media-types`、`chinese-line-breaker`、`cast-markers`，全部 PASS。
- 相对上一版（28/28）：28 + 9 = 37，无 FAIL、无 SKIP；旧 28 条的 `counts` 分布与今日重跑一致（34 例 pass:5 + 3 例 pass:6 未变）。**fidelity 列是本轮首次按 37 条全量复核的口径**——上一版 28/28 页只有 `counts`、没有逐条 fidelity 数字，因此不写「与上一版相同」。
- **cast-markers 在 12:2x 修复后已重跑并改数**：修前 210 项 / 16 场景 → 修后 **231 项 / 17 场景**，gate 仍 `pass=true`、`counts={pass:5,warn:0,fail:0,skip:0}`、**8 150 ms**。因此本页汇总由 2 936 项 / 447 场景更新为 **2 957 项 / 448 场景**（+21 项 / +1 场景），原因是补了 **NBSP 三类码点**（`U+00A0`/`U+2007`/`U+202F`）与 **emoji 名字** 两类覆盖场景；修复细节见 `known-deviations.md`「保真缺陷」节与 `facts/product-integration-2026-11-28.md` §3bis。
- **口径差异说明**：修前那份 `cast-markers` 记录（`harmony/.tmp-work/facts-docs2/results/cast-markers.json`，210/16）是 12:03 首轮的快照；本页表格与汇总用 12:2x 重跑后的数字，两者都保留原文件，不互相覆盖。

## 逐条明细（37 条，2026-11-28 12:03–12:06 实测）

counts 记为 `pass/warn/fail/skip`；用时为 gate 报告自带的 `durationMs`（含 conventions + case.ts + adapt 三步）；fidelity 为「项/场景」，全部 `100%`、`missing=0`。

| case | gate | counts | 用时 ms | fidelity 项/场景 | 备注 |
|---|---|---|---|---|---|
| `ai-chat-repository` | PASS | `5/0/0/0` | 6580 | 13/13 |  |
| `ai-sse-utils` | PASS | `5/0/0/0` | 7548 | 11/11 |  |
| `ai-task-manager` | PASS | `5/0/0/0` | 5094 | 32/10 |  |
| `book-image-file-store` | PASS | `5/0/0/0` | 5940 | 36/16 |  |
| `book-knowledge-repository` | PASS | `6/0/0/0` | 5487 | 13/12 | 多一个 `diff:PASS` |
| `cache-download-repository` | PASS | `5/0/0/0` | 4892 | 9/9 |  |
| `cache-download-state-store` | PASS | `5/0/0/0` | 5291 | 11/10 |  |
| `cast-markers` | PASS | `5/0/0/0` | 8150（修复后重跑；首轮 6495） | **231/17**（修前 210/16） | 今日新增；12:2x 保真修复后由 210/16 增至 231/17（补 NBSP 三码点 + emoji 名字两类覆盖） |
| `cast-syntax-store` | PASS | `5/0/0/0` | 5445 | 9/9 |  |
| `check-book-content-quality-usecase` | PASS | `6/0/0/0` | 6609 | 34/13 | 多一个 `diff:PASS` |
| `chinese-line-breaker` | PASS | `5/0/0/0` | 7034 | 205/19 | 今日新增 |
| `concurrent-rate-limiter` | PASS | `5/0/0/0` | 5111 | 13/13 |  |
| `coroutine` | PASS | `5/0/0/0` | 5977 | 18/12 |  |
| `default-manga-reader-session` | PASS | `6/0/0/0` | 7066 | 27/12 | 多一个 `diff:PASS` |
| `epub-bom` | PASS | `5/0/0/0` | 1048 | 115/10 | 今日新增 |
| `epub-media-types` | PASS | `5/0/0/0` | 1103 | 368/9 | 今日新增 |
| `epub-metadata` | PASS | `5/0/0/0` | 1453 | 293/15 | 今日新增 |
| `epub-relator` | PASS | `5/0/0/0` | 1121 | 921/7 | 今日新增；本页项数最大 |
| `epub-string-util` | PASS | `5/0/0/0` | 1046 | 132/12 | 今日新增 |
| `http-tts-synthesis-limiter` | PASS | `5/0/0/0` | 5063 | 12/9 |  |
| `latest-chapter-scheduler` | PASS | `5/0/0/0` | 6039 | 17/10 |  |
| `manga-export-writer` | PASS | `5/0/0/0` | 5674 | 33/12 |  |
| `okhttp-utils` | PASS | `5/0/0/0` | 7956 | 18/18 |  |
| `progress-manager` | PASS | `5/0/0/0` | 4974 | 32/11 |  |
| `read-aloud-audio-store` | PASS | `5/0/0/0` | 6345 | 37/12 |  |
| `read-bookmark-delegate` | PASS | `5/0/0/0` | 8699 | 15/12 |  |
| `read-record-alias-delegate` | PASS | `5/0/0/0` | 5582 | 15/12 |  |
| `reader-session` | PASS | `5/0/0/0` | 4749 | 13/11 |  |
| `regex-cast-store` | PASS | `5/0/0/0` | 6642 | 13/11 |  |
| `resolve-bookshelf-conflict-usecase` | PASS | `5/0/0/0` | 5823 | 14/12 |  |
| `rss-repository` | PASS | `5/0/0/0` | 6952 | 18/18 |  |
| `rule-big-data-help` | PASS | `5/0/0/0` | 5390 | 31/12 |  |
| `string-utils` | PASS | `5/0/0/0` | 7497 | 77/15 | 今日新增 |
| `translation-cache-repository` | PASS | `5/0/0/0` | 7173 | 10/10 |  |
| `translation-manager` | PASS | `5/0/0/0` | 6537 | 36/14 |  |
| `umd-reader` | PASS | `5/0/0/0` | 2936 | 43/8 | 今日新增 |
| `whole-book-page-coordinator` | PASS | `5/0/0/0` | 8928 | 32/12 | 最慢（8.9s） |

## 口径限制（引用本页数字时必须一起引用）

1. **`--refs` 是 `.refs` 的可写副本，不是字面 `.refs`**：本轮把 `.refs/{b1,b2,s1,s2}` 整目录 `cp -a` 到 `harmony/.tmp-work/facts-docs2/refs`（20M，`du -sh`），门禁的 `--refs` 指向该副本；`.refs` 本身对本会话只读（`touch .refs/../x` → `只读文件系统`），**没有在 `.refs` 原地复跑过**，不得写成「在真身 refs 上复跑」。
2. **跳过 3 条非切片**：`js-ts`、`js-ts-yoga` 无 golden 阶段（`mode` 非 `stages` 的 runner case）；`legado` 有 golden 阶段但是整仓 acceptance 夹具（`scripts/gate-harmony-slice.mjs` 的 `NON_SLICE_CASES`）。另有 `_shared-stubs`（无 case.json）与 `cases/README.md`（非目录）不计。**37 = 40 − 3**，`cases/` 下目录总数不是切片总数。
3. **本轮确实跑了 `verify-fidelity`，但用的是「case 内 actual.json」**：`--actual cases/<id>/actual.json`（入库产物，37 次全 rc=0），不是 gate 内 fresh replay 写到 `out/case/<id>/actual.json` 的那一份。两者口径不同，不得混写：gate 的 PASS 证明「新鲜 replay 与 golden 等价」，本页 fidelity 列证明「入库 actual 与 golden 等价」。
4. **不覆盖 reachability**：进产品判据是 `arktsErrors === 0`（见 `facts/product-integration-2026-11-28.md`）。本页未跑 reach（需 SDK + hvigor），**不能用 37/37 推断「能进产品」**。
5. **golden 阶段 `optional` 已全量统一为 `false`（30 条翻转）**：翻转提交 `252ba8b33`（`git show --name-only --format='' 252ba8b33 | wc -l` = **30**）；当前扫描 37 条切片的 `stages[golden].optional` 全为 `false`，仅非切片 `legado` 仍为 `true`。**翻转前后 30/30 均 PASS**（本轮逐个对账）：翻转涉及的 30 条在翻转前 `harmony/.tmp-work/optional-flip/res/` 全 PASS（refs=`optional-flip/refs`，11:49–11:50，早于 11:54 的翻转提交；该目录 39 份 `--case` 报告全 PASS），翻转后在本轮 `results/` 同样 30/30 PASS（并集为本轮 37/37）。附注：同目录 `res-clean/` 是「空 refs 自举」那次的失败记录（refs=`refs-clean2`，28 条 `prepare:FAIL(exit 2)`），**不是 optional 翻转的反例**，也不构成 PASS 证据。
6. **两个耗时不是一回事**：逐条串行 wall **205s**（37 次进程冷启动）与 `durationMs` 求和 **203 299 ms**（脚本内计时）不可互换或相加；`whole-book-page-coordinator 8.9s` 是单 case 的上界。
7. **结构覆盖率不在本页**：结构口径见 `facts/conversion-progress.md`（数字以该页为准，引用时连该页的树 sha 与日期一起引），两口径不得合成一个数（`AGENTS.md` §4.3）。

## 历史快照

- **28/28 @2026-11-28 上午**（上一版本页，提交 `9e6404a78`；`git show 9e6404a78:harmony/docs/facts/gate-matrix.md` 可取全文，本轮不再整段留档）。
- **27/27 @2026-11-23**（更早一版，27 条切片 + fidelity 用 case 内 actual 复核；同上见更早提交）。
- 差量：28 → 37 为**新增 9 条今日切片**（epub-string-util / umd-reader / string-utils / epub-bom / epub-relator / epub-metadata / epub-media-types / chinese-line-breaker / cast-markers），旧 28 条数字未变；本页现行数字 37/37，与 28/28、27/27 不得混用。

## 2026-12-16 工具链前置：`DEVECO_SDK_HOME` 的 export 缺口（#333 后续 / #452 关联）

代码快照：`fix/toolchain-export @ 2072d9f`（base `origin/main @ 63bc11e`）｜日期：2026-12-16（Asia/Shanghai）｜状态：**实测**（裸跑前后对照 + `--product-tree` 复跑）｜唯一真源：`scripts/_deveco-toolchain.sh`

| 项 | 读数 | 来源 / 命令 |
|---|---|---|
| ① `gate-harmony-reach --product-tree` **裸跑**（不预置 `DEVECO_SDK_HOME`） | `pass=true`、`reasons=[]`、`errorCount=0`；`detail` = `arktsErrors=0 warn=0 probeModules=1137 totalEts=1138 injectedFiles=1138 missing=0 hvigorExitCode=0`；`durationMs=45821` | `env -u DEVECO_SDK_HOME node scripts/gate-harmony-reach.mjs --product-tree --json`（本树；结果 `.tmp-work/gate-product-tree.json`，探针报告 `.tmp-work/gates/reach.json`） |
| ①′ 同口径独立复现 | `arktsErrors=0`、`hvigorExitCode=0`、`pass=true` | `.agents/worktrees/c6a-video-settings/.tmp-work/gates/reach-c6a.json`（同目录 `reach-c6a-pc.json` 是**阳性对照**：`arktsErrors=1`/255/`pass=false`，报文为注入类型错误的 `Type 'string' is not assignable to type 'number'.`，与本节 ② 的 env 假红**不同因**，不得混引） |
| ② **直调** `apk2hap reachability-probe --hvigor <shim>`，不 export | `arktsErrors=1`、`hvigorExitCode=255`、`pass=false`；`firstError` = `Invalid value of 'DEVECO_SDK_HOME' in the system environment path.`；子进程 env 计数 `DEVECO_SDK_HOME(child env count)=0`（此时 shell 变量已解析出 `/opt/deveco-sdk`） | `env -u DEVECO_SDK_HOME bash .tmp-work/bare-run.sh before`（脚本与原始输出：`.tmp-work/bare-run.sh`、`.tmp-work/probe-before.json`、`.tmp-work/probe-before.log`；脚本内 `source scripts/_deveco-toolchain.sh` 后调 probe，带 `--sdk "$SDK_HOME" --hvigor "$HVIGOR_HOME" --include-oh-modules --strip-signing`） |
| ②′ 同命令 + 本 PR 修法（解析出口补 `export DEVECO_SDK_HOME`） | `arktsErrors=0`、`hvigorExitCode=0`、`pass=true`、`injectedCount=1138`；child env count `=1` | `env -u DEVECO_SDK_HOME bash .tmp-work/bare-run.sh after`（`.tmp-work/probe-after.json`、`.tmp-work/probe-after.log`） |
| ③ 无效值（路径错） | hvigor 逐字报 `Invalid value of 'DEVECO_SDK_HOME' in the system environment path.` | 同 ② 的 `firstError` 原文；可复算、与 ② 的 255 同因 |

**口径（引用本节数字时必须一起引用）**：

1. `gate-harmony-reach.mjs` 的前置经 #333 唯一真源 `scripts/_deveco-toolchain.sh --print` 解析并进子进程 env，**裸跑即绿、不需要用户先 export**（①，①′）。
2. **直调** probe 的路径不同：脚本只被 `source` 时解析结果只落在 shell 变量，子进程 hvigor 拿不到 → 假红 `hvigorExitCode=255`（②；c6a 2026-12-16 实测复现）。修法＝在解析出口 `deveco_resolve_toolchain()` 补 `export DEVECO_SDK_HOME`，**仅非空时 export**（空值 export 会撞 hvigor `00303217`，2026-12-13 实测，见 `scripts/_deveco-toolchain.sh:13-14` 注释）。
3. 无效值不做静默降级：hvigor 直接以 `Invalid value of 'DEVECO_SDK_HOME' …` 报错（③）。
