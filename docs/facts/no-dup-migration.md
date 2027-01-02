# 替换即删除 · 迁移中清单与删除路线图

树 sha：`ea22a04`（工作树 `.dsh-ops/worktrees/uikit`，分支 `feat/facts-migration`）｜日期：2026-12-03｜
状态：**实测**（读数由 `node scripts/check-no-dup.mjs` 现算；全表 `结果: PASS（29 族均未上涨）`、rc=0）｜依据：`AGENTS.md` §5.1（规则只在那里写一份，本页不复述）。

## 1. 清单真源在哪

- **族表 / canonical / 上游依据 / 豁免判据 / allowedList**：`docs/facts/reuse-index.json`（唯一真源，查询用 `node scripts/find-reuse.mjs <能力>`）。
- **当前副本数（棘轮上限）**：`scripts/no-dup-baseline.json`（由 `--write-baseline` 生成，只许降）。
- 本页**不复制**上面两份数据；只登记「迁移中清单」的批次、顺序与前置条件——这是 §5.1 例外②要求的登记处。
- **判据一律用检测器** `node scripts/check-no-dup.mjs --json --family <id>`，读 `count` / `baseline` / `redundant` 三个字段。**不要拿 reuse-index 里 `cmdKind: grep` 的那条命令当判据**：2026-12-03 实测两处已与检测器漂移——`uiBackKey` 的 `rg -l 'Text(‹'` 给 3（命中的全是注释），检测器给 **0**；`toast` 的 `rg -c 'private (showToast|toast)\('` 给 0，检测器给 **1**（`MainScreen.dismissToast` 函数名不含 toast，但 body 调 `showToast`，检测器按 `needBody` 命中）。

## 2. 已完成收口（每行必须落在下面的判据块里；没有读数的「已完成」不验收）

| 条目 | 判据（读数为 2026-12-03 实测） | 提交 |
|---|---|---|
| 返回键 5 屏收进 `ui/common/scaffold/AppBar.ets`（实现是 `AppBar.backSlot()`，经 `ui/common/index.ets` 导出） | `uiBackKey`：`count 0`、`redundant 0`；被替换的 5 屏见旧基线文件表（AiChatScreen / BookSearchScreen / BookTocScreen / ConfigNavScreen / ExploreShowScreen） | d37d2aa（PR #85） |
| 设置组件族整删 −833 行（B2c + B3-widget） | `git ls-files` 里 `SettingItems.ets` 精确基名 **0**；numstat `0 652` + `0 181` = 833 行；替代实现在 `ui/common/settings/` 10 个文件 | 10ed18d + a4ed50d（PR #72） |
| 两个死码删除（`ui/config/ConfigTag.ets`、`ui/theme/FadingEdge.ets`） | `git ls-files` 命中 **0**；定性：ConfigTag 无字符串 tag 需求（ArkUI 走 `NavDestination` 路由名）、FadingEdge 上游 0 调用者 | d37d2aa（PR #85） |

判据原文（可整段复制执行，注释是期望读数）：

```bash
node scripts/check-no-dup.mjs --json --family uiBackKey   # count 0 / redundant 0 / baseline 5（未收紧，见下行提醒）
git ls-files | grep -cE '/SettingItems\.ets$'             # 0（CompactSettingItems/TinySettingItems 是上游不同组件，不算）
git show 10ed18d --numstat --format='' -- entry/src/main/ets/ui/config/components/SettingItems.ets   # 0  652
git show a4ed50d --numstat --format='' -- entry/src/main/ets/ui/widget/components/SettingItems.ets   # 0  181
git ls-files | grep -cE 'ui/config/ConfigTag\.ets|ui/theme/FadingEdge\.ets'                              # 0
```

- **收尾提醒（不阻塞上面三行）**：`uiBackKey` 的**基线仍是 5**（检测 0，属「降」不判红）。要把它锁死成 0，跑 `node scripts/check-no-dup.mjs --write-baseline` 收紧；不收紧的话，日后重新引入手拼返回键不会被拦。
- **登记漂移待修（改 `reuse-index` 不在本页写域，交 Lead）**：该族 canonical 仍写 `entry/src/main/ets/ui/common/AppBar.ets#BackKey`——实际文件在 `ui/common/scaffold/AppBar.ets`，且**没有** `BackKey` 这个符号（返回键实现是 `AppBar.backSlot()`）；门禁对 `mergeTargetExists=false` 只作事实披露、不判红，所以一直没暴露。

## 3. 未闭环：toast 车道还剩 1 处（**不许写「已清零」**）

- 判据：`node scripts/check-no-dup.mjs --json --family toast` → `count 1`、`allowedTotal 1`、`redundant 0`；`--family toastDirect` → `count 0`。
- 历史：基线 `caff5d4` 记 `toast=72`；T0–T3（提交 `73480e8` / `84d977f` / `c5ed882` / `4261f0d`，PR #76 / #78 / #79）删掉 71 处后为 1。
- 残留：`entry/src/main/ets/ui/main/MainScreen.ets:86` 的 `private dismissToast(message: string)`，body 直调 `this.getUIContext().getPromptAction().showToast(...)`（:87）。
- 收尾条件（两条一起才算完成）：① 该处改走 `ui/common/feedback/AppToast.ets#AppToast.show`（全仓已有 67 个文件 import 它：`rg -l 'AppToast' entry/src/main/ets -g '*.ets' | wc -l` → 67）；② `node scripts/check-no-dup.mjs --write-baseline` 把 `toast` 由 1 收到 0，之后 `--family toast` 应 `count 0`。**在此之前 toast 不进 §2。**

## 4. orphanUiFiles：3 个是「合法保留」，不是待清理

判据：`node scripts/check-no-dup.mjs --json --family orphanUiFiles` → `count 3`、`baseline 5`、`redundant 3`、`allowedTotal 0`。

| 文件 | 定性 | 上游依据（可复核） | 接线前置条件 |
|---|---|---|---|
| `ui/ai/AiTaskResultSheet.ets` | 待接线（漏引用） | 上游 `ui/ai/AiTaskResultSheet.kt`；调用点 `ui/book/knowledge/BookCharacterListScreen.kt:179`（`git -C <UPSTREAM_ROOT> grep -n 'AiTaskResultSheet(' 2e2c63c -- app/src`） | AI 角色入口接线（`ui/ai/BookCharacterScreens.ets` 的 AI 入口）；接线前不许删 |
| `ui/book/manga/MangaPageSpread.ets` | 待接线（漏引用） | 上游 `ui/book/manga/MangaPageSpread.kt`（98 行）；上游消费点 `ui/book/manga/MangaReaderScreen.kt:1193`（`reconciledSpreads`）；本端 `MangaReaderView.ets` 文件头「未实现」自述：横屏双页的 spread 渲染留到下一批 | 横屏双页渲染批次；接线前不许删 |
| `ui/theme/ColorSchemeData.ets` | 数据面证据产物（合法保留，非死码） | 被 `cases/color-scheme-presets/`（`run.mjs` + `README.md`）与 `scripts/gen-color-scheme.mjs` 消费（`rg -l 'ColorSchemeData' cases scripts`） | 主题引擎/产品接线另卡；该卡落地前不许当死码删 |

- 门禁现状：默认棘轮下这 3 个**不判红**（基线 5 → 现 3，算「降」）；只有 `--enforce-target` 才把它们算「多余 3」。
- 若要按现有机制登记成白名单（让 `--enforce-target` 也认「合法保留」）：在 `docs/facts/reuse-index.json` 的 `orphanUiFiles` 族加 `allowedList`（上表 3 个路径 + 各自理由/上游依据）并把 `allowedTotal` 设为 3；门禁的 `stale-allowed` 会在文件被接线或删除后判红，逼着同步下调。**这是门禁口径变更，由 Lead 拍板，本页只给机制、不擅自改。**

## 5. 迁移中批次（每批 PR 只能让本表变短）

| 批次 | 内容 | 族（id 见 reuse-index） | 前置 / 判据（读数 2026-12-03） |
|---|---|---|---|
| 2 | 颜色与体积格式化收敛到 `utils/Color.ets`、`utils/Format.ets` | formatSize / hexToArgb / argbToHex / withAlpha | 多余：formatSize 1、withAlpha 1；hexToArgb 0、argbToHex 0。三个 HEX→ARGB 已行为分叉，合并前先定「以哪份为准」并补断言 |
| 3 | 路径与 file URI 收敛到 `utils/FileUtils.ets` | fileUrl / parentOf | 多余 4 / 5；`data/` 那份属上游 1:1（见 reuse-index 的 upstream），只删 `ui/`、`feature/` 侧 |
| 4 | 阅读设置仓储同名双类收敛 | readSettingsRepo | `count 2`、`redundant 1`；**先查 golden 钉的是哪一份再删**（§6） |
| 5 | 前端结构收敛到 `ui/common`（手拼版式 / 同名 struct） | uiHandcraftLayout / uiDupStruct | **uiHandcraftLayout 0（allowed 1，多余 0，本行已清零）**；uiDupStruct 0。手拼版式第 4 批（#92）把最后 4 处抽成 `@Builder` 后归零，基线由 14 收紧到 0（2026-12-03），见 §2 / §4 |
| 6 | case 入口收敛到 `cases/_shared/` | caseRunEntry / caseReplayEntry / caseAssertHelper / caseGoldenBlock | 多余 10 / 5 / 12 / 8；只抽「读 golden + 比对 + 出 verdict」，**不抽期望值来源**（见豁免族）。2026-12-11 波 2（PR #146）新增 runner 入口 1 个（`cases/bookshelf-manage-cache-counts/run.mjs`，数据面 golden 判据 ④），基线经 `--write-baseline --allow-increase` 记为 12；canonical `cases/_shared/runner.mjs` 落地时与既有入口同批收敛 |
| 7 | 门禁脚本收敛到 `scripts/_*.mjs` | gateArgParse / gateExitCodes / gateApk2hapResolve / gateJsonEnvelope / gateHelpText / gateBaselineRatchet / gateAnsiStrip | 多余 13 / 5 / 3 / **0** / 16 / 1 / 0；参数解析要带 `unknown` 策略开关（`ui-assert` 静默忽略、其余 exit 2）。gateJsonEnvelope 2026-12-15 #402 收口（只降不升）：canonical `scripts/_report.mjs` 落地 + 探测口径收紧到族能力（旧口径 6 个假阳）→ count 1 / allowed 1 / 多余 0 |
| 设置组件族 | 旧 `SettingItems` 已删（§2），但**检测族尚未建**——`reuse-index` 的 `settingRow` 段自述「检测族（check-no-dup）尚未建」 | settingRow | 建族前用文件级判据（见 §2 判据块第 2 行）；建族后在 §2 换成分族检测读数 |

## 6. ReadSettingsRepository：不许盲删

两份同名类各 ~97 个 setter（`data/ReadSettingsRepository.ets` 与 `data/repository/ReadSettingsRepository.ets`，
`di/AppModule.ets` 靠 import 别名共存）。删之前**必须**先确认 golden / fidelity 钉的是哪一份：

- 查哪些 case 引用了它：`grep -rln "ReadSettingsRepository" cases/ entry/src/main/ets/di/`
- 查 golden 里的字段来源：在命中的 case 里核对 `case.json` 的 `upstream.paths` 与 `README.md` 的「转写面」；
- 判据：golden 覆盖的那份留作 canonical，另一份删；**删完必须让该 case 仍 PASS**，否则说明钉的是被删的那份，回去改。
- 现行检测：`node scripts/check-no-dup.mjs --json --family readSettingsRepo` → `count 2`、`baseline 2`、`redundant 1`。

## 7. 豁免族（不该合，判据在 reuse-index 的 exempt 段）

`prepare.mjs` 样板、harness 改写表、golden 期望值来源、`ui-assert` 像素基线、`HERE` 自推、`docs/facts/*.md` 快照、
`fidelityPct` 字段——它们**不进棘轮**，查 `node scripts/find-reuse.mjs --exempt`。

## 8. 基线怎么滚

1. 删完一批 → `node scripts/check-no-dup.mjs` 该族应显示「降」；
2. `node scripts/check-no-dup.mjs --write-baseline` 收紧（若某族比基线**变松**会拒绝写入，需 `--allow-increase` 显式放行）；
3. 收紧后把 §5 对应批次行删掉——**批次表只许变短**；§2 的判据表只许增（每收口一项补一行带读数），**不许出现没有读数的「已完成」**。

## 2026-12-12 W1 全局壳（issue #172）

- 过渡并行项：ui/theme/HosTokens.ets（令牌过渡层，用户裁决 4 现值沿用）——待 HDS sys.* 映射实测后收口删除。每批 W2/W3 屏接入后本清单只许变短。
- W1 新增孤立壳文件（有意为之，登记入 orphanUiFiles 白名单）：ui/shell/ShellFeedback.ets（W3 收编 71 处 toast 后变短）、ui/shell/ShellActionBar.ets（W2 详情/阅读屏接入后变短）。


## 2026-12-12 W2-D 书籍详情屏壳（issue #172）

- 过渡并行项（裁决 4，沿 W1 行）：detail/theme/detailTheme.ets 是 HosTokens 的别名视图（HDS sys.* 映射实测定死后整层替换收口）——每批接入后本清单只许变短。
- orphanUiFiles 收口：ui/shell/ShellActionBar.ets 本批由详情屏接入（HdsActionBar 槽位约定转发），W1 登记的孤立项变短 1；ShellFeedback.ets 已由宿主 SHOW_MESSAGE 接线，仍待 W3 收编 71 处 AppToast 后清尾。
- 本批删除：ui/book/info/BookInfoSheets.ets（475 行，实现迁 detail/DetailSheets.ets）；BookInfoScreen.ets / BookInfoRouteScreen.ets 原地重写非并行件，不登记。

## 2026-12-13 md3 主题包移除（issue #184）

- 删除：`entry/oh-package.json5` 的 `"@arkui-kit/md3": "file:../libs/md3.har"` 依赖行（commit 6963b24）+ `libs/md3.har` 实体（libs/ 在 .gitignore，HAR 从未入库，物理删）；99 文件 / 100 处 `import { AppTheme as KitTheme } from '@arkui-kit/md3'` 三批收口（090afbb about+ai / 185f679 book / ef206c4 其余）。
- 替代物：`HosSpacing` / `HosRadius` / `HosColors`（`entry/src/main/ets/ui/theme/HosTokens.ets`，系统资源令牌）——KitTheme.* 消费面全量收进，**不留 shim**；`view/Theme.ets` 桥（ThemeColors 改 ResourceColor）与 `ui/main/UnimplementedRouteScreen.ets` 试点屏（Kit* 组件改原生 ArkUI）同批收口。
- 值不等近似档（spacing xl→xxl、radius xs/sm/md→icon/grid）登记 `docs/known-deviations.md`「产品树 · UI 令牌」节。
- `docs/facts/ui-kit-token-register.md` 的 2B 迁移表（HosTokens→kit 方向）随包失效，仅作历史留档，不再维护。
- `scripts/migrate-ui-tokens.mjs`（HosTokens→kit 迁移器）已在 W4-v2 收口批删除（issue #183，2026-12-13）：@arkui-kit/md3 import 全仓 0 后输入面归零，`check-no-dup --check-cmd-drift` 对死脚本报 unknown command 挂 CI（cheap-checks fail-closed），按替换即删除收口；`scripts/check-ui-kit.mjs` 保留（现役门禁），其 md3 计数注释属工具自身字样，非产品依赖。
- 门禁读数：`check-ui-kit` hex 族 FAIL 为迁移前已存在（BubblePackageManager/DetailHead，0→2/0→6），本批 0 新增；`check-ui-tokens` PASS（hex21/fontSize80/radius37/spacing155 与基线持平，只降不升）；`check-no-dup` PASS（29 族均未上涨）。

## 2026-12-12 W1-v2 IA 重构批（issue #183）

- 本批删除（替换即删除，同 PR 内零并行）：ui/main/home/HomeRouteScreen.ets（547 行，阅读记录内容迁 ui/main/my/ContinueReadingCards.ets——**同族合并，非并行**）、ui/main/routes/ShelfSearchRouteScreen.ets（47 行，搜索并入 ROUTE_SEARCH 全局搜索页）。ui/main/home/ 目录随之清空删除。
- 本批无新增孤立文件：ContinueReadingCards.ets 落地即被 MyScreen.ets 引用（进可达图）。
- 过渡并行项沿 W1/W2-D 行不变：HosTokens 过渡层仍待 sys.* 映射收口。

## 2026-12-13 W2-v2 书架改造（issue #183）

- 本批替换即删除（同 PR）：BookshelfScreen 旧分组条 AppTabRow 引用与旧 groupStrip builder（→ TagStrip.ets chip 形态）、旧「长按=详情」语义（→ P4 长按=批量 + 角标信息钮）、ShellMenuController 旧 12 键顶栏菜单表（→ BAR 3 键 + MORE 11 键两表）、pages/Index.ets 旧 ShellMenuTitles 文案表（→ ShellMenuController.menuTitle 单源）。
- AppTabRow.ets 组件本体保留：仍有 AllBookmarkRouteScreen / CastCapsuleStyleScreen / CacheMaintenanceScreen / WidgetGalleryScreen 4 个消费方，非书架旧实现（迁移中清单不新增）。
- 新增分组管理 3 方法（renameGroup/swapGroupOrder/deleteGroup）走既有 BookGroupDao 面，无第二份仓储实现。

## 2026-12-13 W3-v2 全局搜索三域合并批（issue #183）

- 本批删除（替换即删除）：`entry/src/main/ets/view/ShelfSearchView.ets`（357 行，W1-v2 删壳后遗留的死组件，零 import 点——语义并入 ROUTE_SEARCH 合并页书籍域，BookshelfQuery.matchesSearchKey 为唯一本地检索实现）。
- 本批新增 `ui/main/search/GlobalSearchScreen.ets`（三域合并页，规格 v2 §2.5）：发现域经本页复用 `BookSearchRouteScreen`（BookSearchModel 链零改动，非第二实现）；订阅域检索复用 `RssArticleDao.flowByOriginSort`（只读，C 类登记 known-deviations）。

## 2026-12-14 书籍底栏四标签（issue #284，feat/book-bottom-merge2）

- 新增族：`bookSheet`（canonical `entry/src/main/ets/ui/common/BookSheet.ets#BookSheet`）；族 `tocSheet` 的 TocSheet 转为其目录标签内容组件（canonical 不变，callers 语义见族 note）。
- 同 PR 删除：`view/BookmarkSheet.ets`（205 行）、`view/MarkingSheet.ets`（241 行）——行模型迁入 BookSheet 书签/笔记标签；`ui/main/routes/AllBookmarkRouteScreen.ets`（531 行，上游 AllBookmarkScreen.kt 的独立书签/笔记页）——issue #284 用户令迁移删除。
- 判据：`node scripts/check-no-dup.mjs --json --family bookSheet` 与 `--family tocSheet`；基线随本批 `--write-baseline` 收紧。

## 2026-12-13 二级页骨架统一（#183 车道 2，feat/secondary-page-unify）

- 新增唯一 canonical：`ui/common/SecondaryPage.ets`（族 `secondaryPage`，reuse-index 已登记，upstream = ux-design「标题栏/组件构成/二级页标题」节）。
- 本批收口（替换即删除）：ui/config/** 21 文件直切 SecondaryPage（20 子页屏 + ConfigNavScreen 内占位子页）；`SettingsPage` 58 行壳实现删除、降级为签名兼容壳（build 委托 SecondaryPage，零布局实现）——**过渡并行项**：其 9 个 ui/config 外消费屏（about/CrashReportScreen、book/cache/manage/CacheMaintenanceScreen、book/info/edit/BookInfoEditScreen、book/readaloud/cache/TtsCacheScreen、book/readaloud/cast/CastCapsuleStyleScreen、book/readaloud/cast/MultiRoleRuleScreen、book/searchContent/SearchContentScreen、book/toc/rule/preview/TxtTocRulePreviewScreen、replace/edit/ReplaceEditScreen）不在本车道写域，第二波逐屏换用 SecondaryPage 后整文件删除。
- 待第二波（用户令 2026-12-13）：rss/**、explore/**、bookshelf 相关二级页（MainShell/FloatingTabBar/FindScreen/SubscribeScreen/BookshelfScreen 在飞车道，禁碰）；ConfigNavScreen 设置主页 AppBar 直用（带搜索动作，属「标题栏 + 右侧动作区」形态，待动作形态统一后收口）。本清单只许变短。
- reuse-index 登记 `globalSearch` 族（canonical=GlobalSearchScreen.ets）；门禁读数：check-ui-kit PASS（基线随删净收紧：hex 108→85、dimen 288→258、radius 57→47，ShelfSearchView 残留条目清零）、check-ui-tokens PASS（间距 150 低于基线 -5）、check-no-dup PASS（29 族未上涨）。

## 2027-01-02 misc M-5b-2 导出服务 canonical 化（issue #768）

- 新增 canonical：`entry/src/main/ets/service/ExportBookService.ets`（族 `exportBookService`，reuse-index 已登记），纯逻辑 1:1 转写 + `ExportBookPorts` 端口注入；上游 `service/ExportBookService.kt`（pin 2e2c63c3）与 `help/book/BookExtensions.kt:635-707` 的 getExportFileName。
- 迁移中（本表只许变短）：旧 `entry/src/main/ets/service/bookexport/BookExportService.ets` 保留公开 API（`BookExportPlan`、`BookExportService`、`planExport/assembleTxt/assembleEpub/setTempRoot`）为薄适配，内部委托 canonical；其内存文件树与旧式 epub 排版写出器作为端口实现暂留旧文件。迁移债：`di/AppModule.ets`、`bridge/methods/BookMethods.ets`、`ui/book/manage/BookshelfManageController.ets` 三处调用点仍只认旧类名（本卡不碰 AppModule），接线卡将调用点改引 canonical `ExportBookService` 后整文件删除旧适配。
- 判据：`node scripts/find-reuse.mjs exportBookService` 命中登记；`apk2hap case --case cases/misc-m5b2-export --refs .tmp-work/refs --json` 三 stage PASS（fidelity 534/534）；`node scripts/check-no-dup.mjs` 见 PR 证据。
