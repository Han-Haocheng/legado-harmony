# 里程碑与工作流（2026-11-28 定）

> 状态：**基线为实测**（本轮跑过），里程碑为**计划**（标注退出判据，未完成即未完成）。
> 基线记录：HEAD `f383157f5` 之后的 `1ec9fab0d`；数字采集时间 2026-11-28 17:20–17:40。
> 复算命令见 §5；上游 = `app/src/main/java/io/legado/app` + `modules/book`。

## 0. 三个口径，不许相加

| 口径 | 回答什么问题 | 当前读数 | 来源 |
|---|---|---|---|
| 结构配对 | "有没有对应物" | **662 文件 / 116,560 行（2026-11-30，口径见 `facts/conversion-progress.md`：29.1% 行 / 32.1% 文件，树 sha `b95911a`）** | 同名文件配对，见 §5 命令 1 |
| 等价覆盖 | "转对了没有" | **41 条切片 case PASS**（42 条可跑里 41 绿） | `apk2hap case` + golden/verify-fidelity |
| 视图目的地 | "用户能不能点进去" | **27 / 85 可点**（45 个路由常量、24 个已派发） | 路由与入口盘点 |

- 29.1% **不是完成度**，它只说"结构上有对应物"，同时存在低估（改名/合并）与高估（同名只转一部分）。
- 视图层是**重设计**，不计入翻译完成度；它的完成度按功能点/目的地勾选。
- 产品侧现状：658 `.ets` / 136,191 行。

### 0.1 两刀切的剩余读数（2026-11-28 实测）

| 切法 | 数据面（1:1 对象） | 前端面（重设计） |
|---|---|---|
| 按目录/文件名 | 991 文件 / 163,048 行 → **剩余 125,499 行** | 966 / 216,555 → 剩余 175,469 |
| 按内容启发式（import/调用信号：DAO/Repository/分页/缓存/测量…） | 1,112 / 207,043 → **剩余 162,744 行** | 845 / 172,560 → 剩余 138,224 |

- 两刀相差约 4 万行，差在 `ui/**` 里**计算与 UI 混在一起**的文件（典型 `ReadBookController.kt` 3,457 行：既算分页偏移又管绘制与手势）。混合文件只能按内容拆开算，行数切不准。
- **行数只是体量参考，不是工作量**。真实工作量单位：Repository 145 个、UseCase 49 个、DAO 10 个、纯渲染算法 50 文件、目的地 58 个。
- 内容启发式的结论：`ViewModel`/`Contract` 那 47,338 行里，**大部分确实含数据计算**（只有约 1,867 行是纯编排），所以按"含数据计算"归数据面站得住；但混合文件会被高估，需人工拆。

## 1. 工作流

### 1.1 分支与验证节奏

- `harmony/ohos7` 只做集成基线，**禁止直接提交功能改动**。
- 每个里程碑一条分支 `harmony/feat-<milestone>`，从 `ohos7` 拉出；分支内持续提交，**不逐提交跑门禁**。
- 合并回 `ohos7` 前跑**一次** release 门禁（`harmony-slice` + `harmony-reach`），合并后刷 `facts/`。
- 默认设备是**本机模拟器** `127.0.0.1:5555`；真机只在明确要求时用。

### 1.2 一片切片的固定动作

1. 选片：`node scripts/select-tests.mjs --files <改动文件>` 或按里程碑清单。
2. 实现（域代理）：写 `cases/<id>/`（case.json + prepare.mjs + harness + golden）并做产品接入。
3. 自验：`apk2hap case --case <abs>/cases/<id> --refs <abs>/.tmp-work/refs`（单条，1–30s）。
4. Lead 抽样复核约 10%，其余只认 case 自验；**同一 case 不重复复核**。
5. 提交：显式路径 `git add`；`build-profile.json5` 永不提交。

### 1.3 门禁档位（`bash scripts/test-tier.sh <档>`）

| 档 | 内容 | 代价 | 何时用 |
|---|---|---|---|
| L0 | `assembleHap` 编译 | ≈25–30s | 只改产品 `.ets` 时兜底 |
| L1 | 受影响切片（`gate --changed`，热 refs + 结果缓存） | 命中缓存 62ms；单条 1.4–9.8s | 日常默认 |
| L2 | 产品可达（`gate-harmony-reach --product-tree`，判据 `arktsErrors===0 && hvigorExitCode===0`） | 33–40s | 动产品树/包配置；合并前必跑 |
| L3 | 模拟器点检 | 3–5 分钟 | 改 UI/数据链路或收口时 |

口径：**L2 会剥掉派生副本里的 `signingConfigs`**（报告写 `signing=stripped-in-copy`），因为探针把工程拷到 `/tmp` 后自动签名 profile 名对不上，属环境假阳性，不属可达性判据。

### 1.4 设备链路（当前有环境缺口）

- 现象：`@SignHap 00303107 Invalid profile value` —— `~/.ohos/config/openharmony/auto_ohos_*_harmony_io.legato.kazusa.p7b` 缺失（同目录只有 `.cer/.csr/.p12`）。**编译与打包正常，只是签名挂**；unsigned HAP 照常产出。
- 用户 p12 口令不可用：`build-profile.json5` 里的 `keyPassword/storePassword` 是 DevEco 加密串，`hap-sign-tool` 报 `11014003 Init keystore failed`。
- **已走通的模拟器路径（2026-11-28 实测）**：用 SDK 自带 OpenHarmony 调试链现签——
  `/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains/lib/{hap-sign-tool.jar, OpenHarmony.p12(口令 123456), OpenHarmonyProfileDebug.pem, UnsgnedDebugProfileTemplate.json}`；
  先 `sign-profile`（改 `bundle-name` + 有效期 + uuid）出 `debug.p7b`，再 `sign-app`（`-appCertFile` 必须是 leaf→CA→root **三段链**，否则报 `verify certificate chain failed`）出 signed HAP，最后 `hdc install -r`。
- **口径**：这条链只证明**模拟器可装可跑**；真机（华为 CA 信任链）需要那张 `.p7b`，属用户侧待办（DevEco 重生成签名材料）。
- 判据：`hdc shell bm dump -n io.legato.kazusa` 有版本号 + 冷启动无 FATAL/JsError + 关键路径点按（`uitest dumpLayout` 取证据）。
- **一条命令出证据**：`bash scripts/l3-install.sh`（11 步全 PASS 才 exit 0；日志在 `.tmp-work/l3/logs/`），实测记录见 `facts/l3-emulator-check.md`。

### 1.5 派工规则

- 按域复用常驻代理：视图 `nav-wire` / 数据 `repo-reader` / 朗读 `readaloud-port` / 门禁 `gate-runner` / 证据页 `facts-docs2`。
- 并行上限 3（2 个编译型 + 1 个轻量）；kotlinc 与 hvigor 串行，不同时抢内存。
- 一次分析只派一个代理，产出即用；不重复审计同一问题。

## 2. 里程碑总览

| # | 里程碑 | 上游规模（文件/行） | 退出判据（可复算） | 状态 |
|---|---|---|---|---|
| **M0** | 工具链与门禁基线 | — | 无仓内工具副本（全局 CLI）；切片全量 PASS；reach `arktsErrors=0`；L0–L3 可跑 | **已完成**（2026-11-28） |
| **M1** | 数据层地基（表→DAO→仓库→用例） | 281 / 35,455 | DAO 48/48；Repository ≥25/82；UseCase ≥20/52；新增 ≥20 条 case 全绿；reach 0 错误 | **已达标（2026-12-12，五项判据逐条 ✓，m1-verify 判定，读数见 [#125 收口评论](https://github.com/Han-Haocheng/legado-harmony/issues/125#issuecomment-7631084799)）**；未尽项见 M1 详情节 |
| **M2** | 书架与主页可用闭环 | 284 / 61,677 | 书架屏**新 UI 完成 + 功能全接线**（功能点按新 UI 自有清单；【2026-12-13 口径变更】原「8 个功能点对上游对账」判据作废）；≥3 条新 case；模拟器点检 | 主页/发现已可点，管理动作未做 |
| **M3** | 阅读器文字链路 | 326 / 96,274 | 【2026-12-13 口径变更】控制面（`ReadBookViewModel`/`ReadBookContract` 等）**不再要求 1:1**、按新 UI 需要自由组织；**渲染核心 7,389 行按 ArkUI 重写，功能点 + 点检 + 有位置类算法时给可断言读数（2026-12-02 裁定后不再要求不变量 oracle）**；现有 7 条 case 保持绿 + 新增 ≥6 条；模拟器：在线书→目录→正文→翻页→返回保位 | 既有 3 条样本（`ReaderPaginator`/`ChineseLineBreaker`/`CastMarkers`）保留 golden，属不回退的既有证据，**不作为新算法退出判据**；目录今天修通；渲染与手势待重写（不再要求 1:1） |
| **M4** | 书籍信息 / 目录 / 编辑 | 93 + 11 / 32,212 + 6,946 | 详情页**新 UI 完成 + 功能全接线**（功能点按新 UI 自有清单；【2026-12-13 口径变更】同 M2）；目录 CRUD；换源；导出 3 种格式；≥4 条 case | 详情页可点；编辑/目录/导出未做 |
| **M5** | 内容生态与服务 | 漫画 7,874 + RSS 6,466 + 后台 8,211 + Web 1,210 + 设置主题 21,950 | 每域至少 1 条端到端可点路径 + 1 条 case；后台服务在模拟器可启停 | 仅零散切片 |

合计剩余：**300,968 行**（结构口径未配对部分）。

## 3. 各里程碑详情

### M0 工具链与门禁基线（已完成）

- 交付：全局 CLI `~/.local/bin/apk2hap`（apk2hap-cli@0.2.0，32 子命令）；仓内工具副本与 `tools/arkts-port` 软链删除；41 个 `case.json` / 126 个 stage 与 8 个 `prepare.mjs` 迁到 `apk2hap <子命令>`。
- 证据：44 条 case 全量逐条跑，42 条 stage 模式中 41 条 PASS（`legado` 依赖工具内部 `scripts/stage-case.mjs`，不属切片）；reach `arktsErrors=0 / hvigorExitCode=0 / missing=0`。
- 提交：`df673cea1`（迁移）、`f383157f5`（reach 剥签名）。

### M1 数据层地基

- 目标：把"表在、行为不在"变成"行为也在"。DAO 补齐 10 个缺口 → Repository（**上游实际 82 个**，产品侧只有 Book/BookSource/SearchContent 三个 + 2 个 Impl）提到 ≥25 → UseCase（**上游 52 个**，产品侧 6 个）提到 ≥20。
- 优先序：书架/书籍、阅读记录、书源、缓存下载、RSS 五族的高频仓库。
- 退出：≥20 条新 case 全绿 + reach 0 错误 + 产品侧 5 个高频仓库可读写（用模拟器点按验证）。
- 风险：Room 方言与 ArkTS 集合语义

- **验证面收口读数（2026-12-11，树 sha 与命令见 issue #125 收口评论）**：case 门禁 64/64（ran 64/pass 64/fail 0，@2d41e96）；reach 探针 arktsErrors=0 / hvigorExitCode=0（@d7da6e7，阳性对照双证未 fail-open）；干净全量构建 BUILD_RC=0（32 s，hap 30,227,920 B）；ReaderKit 缺件链 C 类偏差（kit 可解析→bookParser、不可解析→手写 OPF/NCX 兜底）编译面已证、双路径语义待真机点检（#136/#138/#139 三轮闭环）。内容面（Repository/UseCase 提额）按 #123 §2 继续，不阻塞本里程碑验证面判定。
- **M1 收口判定（2026-12-12，m1-verify @80326bc，[#125 收口评论](https://github.com/Han-Haocheng/legado-harmony/issues/125#issuecomment-7631084799)）**：五项退出判据逐条 ✓——DAO ✅（49）；RepositoryImpl **26/80 ✅**（波 1 +8、波 2 +9，越过 ≥25 门槛；分母 80 为 ls-tree 实测，官方记 82 待 #121 对账）；UseCase ✅（34，W1b 后口径归 #121）；case 全绿 ✓（64/64 @2d41e96 + 2 条新 case 待攒批并入口径：bookshelf-manage-cache-counts #146、repoimpl-wave1 golden #150/#154）；reach 0 ✅（@80326bc 双零，波 2 装配链一轮归零 #154→#156）。
- **M1 未尽项（不阻塞已达标判定，按 backlog 推进）**：① RepositoryImpl 按接口同名配对口径剩 **54/80**（22 已同名配对 + 4 本端自有端口不计入；58 未实现中 root 52/manga 3/manga/translation 2/ai 1）——backlog；② 导出执行面（#155 在途）；③ ReaderKit C 类偏差双路径语义真机点检（设备攒批待用户令）。（`Long`/`Int`/`List` 边界），必须逐仓库建 case 而非一把梭。

### M2 书架与主页闭环

- 目标：书架从"能看"到"能管"：分组、排序、批量、删除、搜索、刷新、导入、跳详情。
- **UI 设计规范真源（2026-12-13 用户登记）**：新 UI 设计裁决一律引华为官方 ux-design 三件（设计理念 / 设计原则 / 底部页签，URL 与登记见 `arkts-three-layer-spec.md` 文首 + issue #183 评论【UI 设计规范真源登记】），不自造规格。
- 退出：【2026-12-13 口径变更】**书架屏新 UI 完成 + 功能全接线**（功能点按新 UI 自有清单勾选，不再按上游功能点清单对账）+ 3 条 case（分组聚合、排序规则、批量删除）+ 模拟器点按。
- 依赖：M1 的书架相关仓库。

#### M2 前端面：本轮 UI 统一化结论（2026-12-01 增补；上面三行历史行文保留不动）

- **设备级结论见 `docs/facts/device-shelf-check.md`（书架 8 功能点，`uitest dumpLayout` + `sqlite3` + `persistent_storage` 取证，不用坐标点击）；UI 统一化见 `docs/facts/ui-unification.md`。**
- 书架按上游骨架重做（提交 `10a8601` / `2fbfb28`）：点击=阅读器（按类型分派 READ_BOOK/READ_MANGA/READ_ALOUD）、长按=详情（原实现反了）、补编辑模式入口、顶栏常态只留搜索+⋮ 两图标、分组条改左对齐可横滑（去掉居中下划线 Tabs）、网格 8×8、封面 5:7、书名居中 2 行。
- 修的真 bug：①**书架恒空态**真因是 `@State` 对象引用不换（页面持 ViewModel 同一 state 实例，原地改字段不触发重渲染），**不是分组过滤**，修法 `@State sources + snapshotState()` 换新实例；②底栏选中态——上游没有 16×3 下划线横条（`FloatingBottomBar.kt:177` 是自绘胶囊底块 `Color.Black/White alpha 0.1` + `ContinuousCapsule`），本端删自绘横条与 3 个 hex 方法；③23 条 `HosColors` 漏 import + 6 条 `ResourceColor` 类型不匹配（**reach 对这类错误 fail-open，只有 hvigor 能抓**）。
- UI 令牌：硬编码色 **1,862 行 / 80 文件 → 15 值 / 5 行 / 13 种**（=基线，`node scripts/check-ui-tokens.mjs` PASS / exit 0），唯一真源 `ui/theme/HosTokens.ets`，契约见 `docs/ui-token-contract.md`；字号 131 处、圆角 46 处、间距 178 处仍在基线上，已纳入棘轮门禁（只降不升），**不把「纳入门禁」当「已统一」**。
- 未验（不许当结论）：深色模式（`param set` 成功但界面未变）、大字体、底栏 TAB 走查、其余 40+ 页面只做令牌迁移未逐屏点检；逐条见 `docs/facts/ui-unification.md` §8。

### M3 阅读器文字链路

- 复刻面（1:1，可 diff）：`ReadBook` 2,197 + `ReadBookViewModel` 2,776 + `ReadBookContract` 2,113 = **7,086 行**。【2026-12-13 口径变更】其中 `ReadBookViewModel`/`ReadBookContract` 属控制层·控制，**不再要求 1:1**（模型对齐 + 按新 UI 自由组织，#183 用户令）；本行行数仅作历史规模参考。
- 前端面（鸿蒙组件，不产 golden）：`ReadBookController` 3,457 + `ReaderCanvasSurface` 3,932 = **7,389 行**；其中分页/断行/测量这类纯计算**归前端面**（2026-12-02 裁定），按功能点 + 点检 + 有位置类算法时给可断言读数，不并入数据面、不再要求 oracle。
- 退出：7 条既有 case 保持绿；新增 ≥6 条（翻页边界、章节切换、进度保存、朗读联动、书签落点、目录跳转）；模拟器全链路点检。
- 风险：翻页与手势是"算位置"的渲染核心。**2026-11-28 修订：第三层不再要求 1:1，也不再要求整文件 golden**；
  改为「重写 + 功能点 + 点检 + 有位置类算法时给可断言读数（页数/首尾偏移/断行下标）」（2026-12-02 裁定后不再要求不变量 oracle 抽样）。代价是像素级回归没有自动证据，这些读数只证明位置类算法**本端内部自洽**、不证明与上游逐页一致，
  一项读数都没有的算法一律记为未验证。

#### M3 前端面：UI 统一化与未验项（2026-12-01 增补；上面历史行文保留不动）

- 阅读器相关页面本轮**只做令牌迁移**（颜色/字号/圆角/间距改走 `HosTokens`，不再写 hex），未做设备级逐屏点检；分页/断行/测量这类纯计算与渲染核心**不在本轮范围**，M3 的证据要求不因此放宽（该项已改为功能点 + 点检 + 位置类读数，2026-12-02 裁定）。
- 书架侧前端面点检结论见 `docs/facts/device-shelf-check.md`；本轮 UI 统一化（起点/终点数字、门禁、例外登记）见 `docs/facts/ui-unification.md`。
- 未验：深色模式（`param set` 成功但界面未变）、大字体、底栏 TAB 走查；正文页在大字体/深色下的排版均无设备读数。

### M4 书籍信息 / 目录 / 编辑

- 退出：详情页新 UI 完成 + 功能全接线（功能点按新 UI 自有清单，【2026-12-13 口径变更】不再对上游功能点对账）、目录增删改查、换源、导出 txt/md/json、≥4 条 case。

### M5 内容生态与服务

- 范围：RSS、漫画阅读器、朗读服务（AudioPlay/TTS）、后台服务、Web 服务与备份、设置与主题。
- 退出：每域 1 条端到端可点路径 + 1 条 case；后台服务可启停。

## 4. 每个里程碑的收口动作（固定四步）

1. release 门禁：`bash scripts/test-tier.sh l1 --no-cache` + `l2`。
2. 设备点检：L3（模拟器冷启动 + 该里程碑关键路径点按）。
3. 证据刷新：`bash docs/facts/conversion-progress.repro.sh`，并更新 `facts/gate-matrix.md` 的 case 数与日期。
4. 合并：`harmony/feat-<m>` → `ohos7`，提交信息写清门禁数字与未验证项。

## 5. 复算命令

```bash
# 1. 结构配对（同名文件）+ 按功能域分类
cd harmony && node .tmp-work/domain-progress5.mjs      # 本轮用的脚本（.tmp-work 不入库）
# 2. 等价覆盖
node scripts/gate-harmony-slice.mjs --refs .tmp-work/refs --no-cache --json --report .tmp-work/reports/release-slice.json
# 3. 可达性
node scripts/gate-harmony-reach.mjs --product-tree --json --report .tmp-work/reports/reach.json
# 4. 单条切片
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/<id>" --refs "$PWD/.tmp-work/refs" --json
```

## 6. 风险与未决

1. **签名**：本机缺 `auto_ohos_*_harmony_io.legato.kazusa.p7b`，L3 设备点检当前走 `sign-hap` 绕行；长期应由 DevEco 重新生成。
2. **legado 全仓验收 case** 依赖工具内部 `scripts/stage-case.mjs`，全局安装包不含该脚本 → 该 case 暂不可跑，不计入切片门禁。
3. **结构配对会高估**：同名只转一部分也算"有对应物"。里程碑退出判据一律以 case + 点检为准，不以配对率验收。
4. **漫画/渲染/服务** 属高行为风险平台能力，先建契约与 case 再动手。
