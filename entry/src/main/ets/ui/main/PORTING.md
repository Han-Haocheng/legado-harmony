# ui/main 接线检查清单（PORTING）

> 目的：把「路由接线对不对」变成可复述的检查，而不是靠记忆。
> 来源：2026-11-21 集成复核一次抓到 3 个「接了等于没接」的错误（知识页 onBack 没传、
> 阅读记录点书只 back、upstreamOwnerOf 留了已实现路由的陈旧项）——三者都被下面的第 2、4 条命中。
> 上游对照文件：`app/src/main/java/io/legado/app/ui/main/MainNavGraph.kt`（entryProvider）、`MainNavKey.kt`（data class）。

## 新增 / 修改一条路由时必查

1. **参数类字段 vs 上游 route data class**
   - 本端 `*Param`（MainNavKey.ets）逐字段对照上游 `MainRouteXxx`：一个不漏、不多。
   - 上游里属于 Android Activity 请求簿记的字段（`inBookshelf`/`chapterChanged`/`openRequestId`/
     `sharedCoverKey` 之类）如果本端页面不消费，要么按页面契约裁剪，要么在参数类注释里写明理由 ——
     不要留永远读不到的死字段。
   - 反向也要查：本端页面声明了入参而上游没有（例如 `ReadBookParam.chapterIndex`），必须在注释里标「鸿蒙侧补充」。

2. **每个 @Prop 回调是否真的传了**
   - `@Component` 的回调属性有默认空实现（`= () => {}`），**不传也不报错，编译完全绿**。
     这是本清单存在的主要原因：逐条比对「页面声明了哪些回调」与「graph 传了哪些回调」。
   - 做法：打开目标 RouteScreen/Screen，把所有 `on[A-Z][A-Za-z]*:` 属性抄成一列，再对 graph 的分支逐行打勾。
   - 反例：`ROUTE_BOOK_KNOWLEDGE` 分支漏了 `onBack` → 页面返回按钮点了没反应。

3. **目标页声明的入参是否全部满足**
   - `@Prop theme/bookUrl/chapterIndex` 这类数据入参有没有传、默认值是否会静默掩盖问题
     （例如 `chapterIndex = -1` 表示「按进度」，漏传时表现是「总是跳第一章」，很容易当成上游行为）。
   - 需要 AppStorage 的（`readTheme`）确认宿主层确实有 `@StorageProp` 或已在 `pages/Index.ets` 注册。

4. **upstreamOwnerOf 里的占位项是否还成立**
   - 路由一旦真正接上页面，就把它从 `upstreamOwnerOf` 删掉，否则留下不可达代码，
     下一次读代码的人会以为它还是占位。
   - 新增占位项时写清上游归属（Activity/Screen 全路径），不要写「TODO」。

## 已验证的接线速查（2026-11-21，agent-4）

| 路由 | 上游 | 入口 | 状态 |
| --- | --- | --- | --- |
| ROUTE_BOOK_KNOWLEDGE | `MainRouteBookKnowledgeList` | 书籍详情菜单「书籍知识」 | 已接 |
| ROUTE_READ_RECORD | `MainRouteReadRecord` | 我的 → 阅读记录 | 已接（总览收在页内 page 0/1） |
| ROUTE_BOOK_MANAGE / ROUTE_CACHE | `MainRouteCache` | 书架 → 更多 → 书架管理 | 已接（'cache' 与 BOOK_MANAGE 同页） |
| ROUTE_READ_MANGA | `MainRouteReadManga` | 待详情页 owner 补 | 路由已通，入口待补 |
| ROUTE_CAST_EFFECTS | 上游阅读页内分区 | 朗读 → 变声器与背景音乐 | 已接（带 chapterIndex） |
| ROUTE_READ_VIDEO | MainNavGraph.kt:1247 VideoPlayerScreen | 书籍打开分派（MainScreen.openShelfBook，video 位最前） | 已接（VideoPlayerParam.bookUrl；字幕/弹幕/小窗/投屏不可用） |
| ROUTE_TTS_CACHE | book/readaloud/cache/TtsCacheScreen.kt | 音色池 → TTS 缓存 | 页已交付：清理时长真实读写；缓存文件/日志两页如实标不可用（无落盘缓存与 TTS 日志面） |
| ROUTE_REPLACE_EDIT | ui/replace/edit/ReplaceEditScreen.kt | 替换净化 → 规则行编辑/新建 | 已接（ReplaceEditParam.ruleId；粘贴规则不可用） |
| ROUTE_DICT_RULE | ui/dict/rule/DictRuleScreen.kt | 我的 → 词典规则 | 已接（列表/搜索/开关/增删；在线导入不可用） |
| ROUTE_HIGHLIGHT_TAG_RULE | ui/highlightTagRule/HighlightTagRuleScreen.kt | 我的 → 标签规则 | 已接（列表/开关/编辑/删除/批量启停；导入导出与拖拽不可用） |
| ROUTE_WEB_VIEW | ui/browser/WebViewRouteScreen.kt | 待入口（上游在阅读页/书源动作里，属 view/**） | 页已交付（Web 组件 + 刷新/复制/系统浏览器/后退）；保存下载链路与 cookie 桥不可用 |
| ROUTE_AI_CHAT | `MainRouteAiChat` | 我的 → AI 对话 | **页已交付但数据层无实现者，仍走占位** |

## 已知跨域约定

- 页面入口如果落在别人的域，**只加回调、不改对方 UI**，并在两边代码里都写「集成接线（agent-4）：…」，
  方便 owner 复核；本次 4 处跨域改动都按这个约定做的。
- `view/BookshelfView.ets` 早期注释写过「只可 import 不可改」，那是「003 波次不重写 View 层」的历史约束，
  不是硬规则：小的入口补充（回调 + 菜单项）允许，改结构/重写仍应等它归位到 ui/main/bookshelf/。

## W2 批 B：发现/订阅/我的页签 HDS 壳（issue #172，2026-12-12）

- 发现 = `ui/main/explore/FindScreen.ets`（新），替代已删除的 `ExploreRouteScreen.ets`：
  顶栏/菜单上收 HdsNavigation.titleBar（`ShellMenuController.FIND_MENU_KEYS` + Index.ets 菜单分发），
  页内不再自绘标题行；行卡 HdsListItemCard。
  数据面零改动（AppModule.bookSources.getAllEnabled → ROUTE_EXPLORE_SHOW）。
  2026-12-13 用户复测反馈重写（issue #183）：正文区搜索框删除（顶栏已有搜索入口，正文不再放搜索框）；
  布局改「侧栏（源分组）+ 主体（当前分组中的源列表）」——SideBarContainer Embed（API 8+，显式
  showSideBar(true) 防手机窄窗自动隐藏，sideBarWidth '30%' / min 120 / max 240），侧栏 = 全部/分组/未分组，
  分组名来自 book_sources 表 book_source_group 列的派生投影 allGroups()（拆串语义唯一实现在
  BookSourceRepositoryImpl，不新增表），分组成员判定 BookSource.hasGroup（1:1 面）；
  源卡片 = PrefixIcon 图标 + 名称 + 分组 + 发现可用状态 suffix；@Preview 更新为侧栏+主体形态。
- 订阅 = `ui/main/rss/SubscribeScreen.ets`（新），替代已删除的 `RssRouteScreen.ets` + `RssHomeView.ets`
  + `ui/rss/source/RssSourceView.ets`：页栈状态机（源→分类→文章→阅读/收藏/编辑）搬进页签组件本体，
  加订阅 = 顶栏菜单「新建订阅源/导入订阅源」（用户裁决 2：语境化入口，不加全局「+」），
  toast 走 ShellFeedback；RssSourceModel/RssModule 数据面零改动。
- 我的 = `ui/main/my/MyScreen.ets` 整体重写：行卡 HdsListItemCard（PrefixSwitch=Web 服务开关，
  SuffixArrow=导航行），三组层级照旧（Web 服务/规则/其它），动作面 PrefClickEvent 零改动。
- 接线点（本车道范围）：MainShell.ets import/publishShellState/destinationContent 三处；
  ShellMenuController.ets 加 FIND/SUBSCRIBE 菜单键与 handler；pages/Index.ets 菜单标题与分发。
- 预览：三屏各附 @Preview 静态预览入口（产品代码分节，mock 数据不依赖运行时）。
- 未验证项（超本车道写域）：设置首页/设置子页（ui/config/**）未动；
  RssSourceView 的分组过滤条（全部/已启用/未分组…）未迁入 SubscribeScreen（等 W3 统一过滤面）。
| ROUTE_AI_CHAT | `MainRouteAiChat` | 我的 → AI 对话 | 已接（页已交付：ui/ai/AiChatRouteScreen.ets；数据层无 AiChatPort 实现者，页内自报缺端口） |
| ROUTE_ABOUT | `MainRouteAbout` | 我的 → 关于 | 已接（新页，系统标题栏） |
| ROUTE_ALL_BOOKMARK | `MainRouteAllBookmark` | 我的 → 书签与笔记 | **已删（issue #284，2026-12-14）**：独立页整页删除，书签/笔记读删收进统一书籍底栏 `ui/common/BookSheet.ets`（书签/笔记标签，读删走 bookmarks/markings 仓储）；偏差登记 known-deviations「统一书籍底栏四标签」节 |
| ROUTE_FILE_MANAGE | 独立 `ui/file/FileManageActivity` | 我的 → 文件管理 | 已接（新页，沙箱目录浏览） |

## 视图侧第二层：功能点清单 + 目的地映射（2026-11-28，nav-wire）

口径：视图侧按 `arkts-three-layer-spec.md` **用 ArkUI 重设计**（不复刻上游结构），验收看下面的功能点清单
与「端上是否真实可点」，不看行数、不计入翻译完成度。三态定义：

- **完整**：上游该页的主要功能点在端上有真实数据支撑并可用；
- **部分**：能点进去、有真实内容，但上游部分功能点未做（逐条列在「未做」栏）；
- **明示不可用**：数据/服务能力缺失，页面如实写明缺什么、差哪一步（不是空壳、不填 mock）。

### 目的地级映射

| 目的地（路由常量） | 上游页面 | 端上文件 | 状态 | 依赖缺口 |
| --- | --- | --- | --- | --- |
| `ROUTE_AI_CHAT` | `ui/ai/chat/AiChatRouteScreen` + `AiChatScreen.kt` | `ui/ai/AiChatRouteScreen.ets`（既有） | 部分 | 无 `AiChatPort`/`AiProfilePort` 实现者（`AiChatDaoImpl` 未适配成端口、`AppModule` 未注册），页内自报 |
| `ROUTE_ABOUT` | `ui/about/AboutScreen.kt` + `AboutViewModel.kt` | `ui/main/routes/AboutRouteScreen.ets`（新） | 部分 | 许可/隐私/免责 md 未打包进 HAP（上游读 assets）；更新检查、第三方许可页未做 |
| `ROUTE_ALL_BOOKMARK` | `ui/book/bookmark/AllBookmarkScreen.kt` + VM | **已删（issue #284，2026-12-14）** | — | 独立页整页删除（书→明细两层+双Tab 那套迁移进底栏后删净旧页）；其功能点清单（下方）随页归档；书签/笔记在底栏按书读删 |
| `ROUTE_FILE_MANAGE` | `ui/file/FileManageActivity.kt` + VM | `ui/main/routes/FileManageRouteScreen.ets`（新） | 部分 | 删除文件未做（上游有确认框 + delFile）；根目录取 filesDir（鸿蒙无外部私有目录层） |
| `ROUTE_BOOK_CACHE_MANAGE` | `ui/book/cache/manage/BookCacheManageScreen.kt` + VM | `ui/book/cache/manage/BookCacheManageScreen.ets`（新） | 部分 | 下载/排队/暂停/全部下载未做（无 `BookCacheDownloadPort` 实现）；章节「已缓存」按正文文件判（`isChapterCacheComplete` 的图片缓存面未移植）；缓存维护页入口未做 |
| `ROUTE_DICT_RULE` | `ui/dict/rule/DictRuleScreen.kt` + VM | `ui/main/routes/FeatureUnavailableScreen.ets` | 明示不可用 | 表 `dictRules` 与实体在，缺 `DictRuleDao` 与 `AppModule` 注册 |
| `ROUTE_HIGHLIGHT_TAG_RULE` | `ui/highlightTagRule/HighlightTagRuleScreen.kt` + VM | `ui/main/routes/FeatureUnavailableScreen.ets` | 明示不可用 | 表 `highlight_tag_rules` 与实体在，缺 `HighlightTagRuleDao` 与 `AppModule` 注册；阅读渲染未消费规则 |

### 功能点清单（逐页勾选）

**`ROUTE_ABOUT`（上游 AboutScreen）**

- [x] 应用名 / 版本名 / 版本号 / 包名（`bundleManager.getBundleInfoForSelfSync` 实时读，读失败把原因显示出来）
- [x] 上游项目主页可点开（`UIAbilityContext.openLink`）
- [x] 许可 / 隐私 / 免责入口写明「本端未打包文档资源」（不摆空正文）
- [ ] 检查更新（`AboutIntent.CheckUpdate` + `Download.start`）
- [ ] 第三方许可页（`MainRouteThirdPartyLicenses`）
- 组件映射：`List`+`ListItem`（上游 `LazyColumn`+`SettingItem`）；标题/返回由宿主 `NavDestination` 承担

**`ROUTE_ALL_BOOKMARK`（上游 AllBookmarkScreen）—— 已随 issue #284 整页删除（2026-12-14），以下清单归档**

- [x] 总览：按书名 + 作者聚合并显示条数（`AppModule.bookmarks.queryAll` / `AppModule.markings.getAll`）
- [x] 书签 / 笔记两个 Tab（`Tabs`+`TabContent`，上游 `AppTabRow`）
- [x] 明细：章节名 + 摘录/备注 + 时间
- [x] 搜索（书名/作者，明细内为章节/内容）
- [x] 删除单条书签（`promptAction.showDialog` 确认，上游 `AppAlertDialog`）
- [ ] 导出 txt / markdown（需系统目录选择器）
- [ ] 批量选择、按书删除整本
- 组件映射：`Search`+`Tabs`/`TabContent`+`List`+`ListItem`+`LazyForEach`+`LoadingProgress`；

**`ROUTE_FILE_MANAGE`（上游 FileManageActivity）**

- [x] 列目录（目录在前、同类型按名称排序）+ 进目录 + 回上级（系统返回由 `MainNavBackGate` 接管一次）
- [x] 文件大小自适应 B/KB/MB/GB；点文件显示完整路径
- [x] 按文件名过滤（上游 `SearchView`）
- [x] 空目录 / 读取失败有明确文案
- [ ] 删除文件（上游 `delFile` + 确认框）
- 组件映射：`Search`+`List`+`ListItem`+`LazyForEach`+`LoadingProgress`

**`ROUTE_BOOK_CACHE_MANAGE` / `ROUTE_DICT_RULE` / `ROUTE_HIGHLIGHT_TAG_RULE`**

- [x] 明确说明缺哪一环（表/DAO/服务/网关，带文件与行号级线索）与落地顺序
- [ ] 三页的正文功能一律未做——等数据层补齐后再开切片（届时逐条按上游功能点勾选）

### 标题栏与返回（2026-11-28 定）

- 唯一 Navigation 宿主：`pages/Index.ets`；标题表 `MainNavGraph.routeTitleOf`。
- 由系统标题栏承载标题的只有上面 6 条重设计目的地（`routeUsesSystemTitleBar`）；其余既有页面仍自带顶栏，
  继续 `hideTitleBar(true)`，避免双标题栏与返回双入口。
- 页内层级（文件管理回上级目录、书签回总览）通过 `MainNavBackGate` 接管一次系统返回；页面不持有 `NavPathStack`。

### 首页（Tab 目的地 `home`，上游 `ui/main/home/HomeScreen.kt`）——**裁定移除（2026-12-12，#183 总账 8）**

> 用户裁定 2026-12-12 移除（#183 总账 8）：上游 HomeScreen.kt 1,434 行不在移植范围。移除 ≠ 缺口，不进 known-deviations。
> 可用内容三向归位：最近在读/统计两格 → 我的页阅读记录区（`ui/main/my/ContinueReadingCards.ets`）；WebDAV → 我的页已有服务卡（Web 服务）与备份入口；阅读时长/阅读目标、区块开关 Sheet 两块明示不可用内容**不迁移**。
> 下表为移除前的实现记录（保留作口径档案；功能已随 `HomeRouteScreen.ets` 删除）。

端上文件：~~`ui/main/home/HomeRouteScreen.ets`（Tab 页 body，不挂 NavDestination）~~（已删）
组件映射：`List`+`ListItem`+`LazyForEach`（LazyColumn）、`List.listDirection(Axis.Horizontal)`（LazyRow）、
`Refresh`（下拉刷新）、`bindSheet`（区块设置）、`Progress`、`LoadingProgress`。

| # | 上游区块 | 端上实现 | 数据来源 / 状态 |
| --- | --- | --- | --- |
| 1 | `RecentBookCard` | 最近阅读卡（书名/作者/当前章/进度条/时间，点按续读） | `AppModule.books.getAll()` 按 `durChapterTime` 倒序取 1 —— **实时真数据** |
| 2 | `StatisticCard`（TotalReadBooks / TotalReadTime） | 两格：书架书籍 / 已读完（卡片注明「端上口径」） | 真数据但**口径不同**：上游是阅读记录累计，端上无该统计；阅读时长见 #4 |
| 3 | `RecentBooksRow` | 横向卡片列（最多 8 本，点按续读） | `books` 按 `durChapterTime` 倒序 —— **实时真数据** |
| 4 | `ReadingGoalCard`+`SemiCircleProgress`（今日时长/目标） | 明示不可用卡 + 原因 | 缺 `readRecordSession` 时段统计与每日目标设置；不显示 0 小时假数据 |
| 5 | `WebDavBackupCard` | 明示不可用卡 + 「备份与恢复」按钮（真实可用） | 缺 WebDAV 客户端；`ROUTE_SETTINGS_BACKUP` 已通 |
| 6 | `HomeDashboardSettingsSheet`（区块开关） | `bindSheet` + `PersistentStorage('homeHiddenSections')` | **实现**（无数据依赖） |
| 7 | 顶部公告/搜索动作 | 未做 | 上游首页顶部动作未迁移 |

计数：7 条 —— 实现 5（#1/#2/#3/#6 + 下拉刷新）、明示不可用 2（#4/#5）；空态 3 处（无阅读进度 / 无最近在读 / 书架读取失败）。

### 发现（Tab 目的地 `explore`，上游 `ui/main/explore/ExploreScreen.kt`）

端上文件：`ui/main/explore/ExploreSourcePage.ets`（书源发现二级页，路由 `ROUTE_EXPLORE_SHOW`；2026-12-13 按 #183 用户令重生长——ExploreRouteScreen 已于 #176 删，旧 List 版书单页 ExploreShowScreen 由本 PR 替换删除）
组件映射：`Search`、`List`+`ListItem`+`LazyForEach`、`bindSheet`（来源详情）、`LoadingProgress`。

| # | 上游区块 | 端上实现 | 数据来源 / 状态 |
| --- | --- | --- | --- |
| 1 | `ExploreSourceHeader` 来源列表 | 已启用书源列表（名称/分组/有无发现规则/是否启用发现） | `AppModule.bookSources.getAllEnabled()` —— **实时真数据** |
| 2 | 来源展开（explore kinds） | `bindSheet` 只用于「无规则 / 发现已关闭」的来源，显示 `exploreUrl` 规则原文；有规则且开启的来源点按直接进书单 | 配置**真数据**；分类由 `BookSource.exploreKinds()` 本地解析，只渲染 `type=url` 分类（text/button/toggle/select 需要 JS，不渲染） |
| 3 | 点来源进入 `ExploreShow` | **实现**：`ROUTE_EXPLORE_SHOW` → `ExploreSourcePage`（页签=`exploreKinds` 标题，`Grid`+`LazyForEach` 书籍网格+`Refresh`，点书进 `ROUTE_BOOK_INFO`） | `ExploreBooksUseCase` → `ExploreRepositoryImpl.exploreBooks` → `WebBook` → `AnalyzeUrl`（`{{page}}/``{{key}}`）→ `BookList` 真实抓取，命中落 `searchBooks` |
| 4 | 来源快捷操作（置顶/编辑/搜索/登录/启停/刷新/删除） | 卡片 ⋮ 七项页内实现（#267 三修订 + #281 启停；「书源管理」入口已随 #281 页面移除删除） | 全部真数据（repo.moveToTop/setEnabled/deleteMany 复用；登录为 ROUTE_SOURCE_LOGIN 占位路由） |
| 5 | 来源搜索 | `Search` 按名称/分组过滤 | **实现** |
| 6 | 空态 `explore_empty` | 「还没有任何书源」说明文案（书源管理页已移除，#281 不摆入口按钮；导入走备份恢复链路） | **实现**（文案口径 #281） |

计数：6 条 —— 实现 4（#1/#3/#5/#6）、部分 2（#2 分类只支持 `type=url`、#4 置顶/登录未做）；空态 2 处（无启用书源 / 无匹配）+ 书单页空态 3 处（取书单失败 / 分类无书 / 无可用规则）。

> 口径提醒：首页 #2 与上游统计卡**不是同一指标**，卡片与本文都标注「书架口径」；后续接入阅读记录统计时应换成上游口径并同步改这里，不要两套口径并存。

### 发现源二级页重生长（issue #183，2026-12-13，worktree ui-explore-l2）

`ROUTE_EXPLORE_SHOW`（上游 `MainRouteExploreShow`，键与参数不变：只带 `bookSourceUrl`）的目的地由旧书单页 `ExploreShowScreen.ets`（List 版，本 PR 删除）换成 `ExploreSourcePage.ets`：页签=`exploreKinds` 标题（`Tabs`+`TabContent`，全部分类都给页签），内容=`Grid`+`LazyForEach` 书籍网格（封面+书名/作者，书架同构 3 列，复用 `ui/main/routes/ListDataSource`），点书复用 `ROUTE_BOOK_INFO` 链路；顶栏=页内 `AppBar`（返回键+源名左对齐——本路由不在 `routeUsesSystemTitleBar` 白名单：该表标题取静态 `routeTitleOf`，带不了动态源名）。

已知限制：① 规则 `@js:`/`<js>` 与 `exploreUrl` 的 `<js>` 生成显式报错进错误态（文案+重试按钮），js-subsystem 车道落地前持续如此（issue #183 已知登记）；② `type≠url` 分类（text/button/toggle/select）页签在、内容明示不可用，不摆假内容；③ 分类切换共用一份 books 状态、切页签即重取第 1 页（旧书单页同行为），无每分类缓存；④ 封面加载失败露出首字母色块占位，无独立错误图。

## W4-v2 收口核对（issue #183，2026-12-13，worktree uiv2-w4 @b90504b）

- **四分组行项路由审计**：规则组 5 行（书源管理/替换净化/TXT 目录规则/字典规则/标签规则）与其他组 7 行（AI 对话/书签/缓存管理/文件管理/组件自检/退出/关于）全部有 NavDestination 分支（`grep -o 'this.routeName === ROUTE_*' MainNavGraph.ets` 48 分支逐条比对）；阅读组「阅读记录」、主题组「备份恢复」已接。**缺口 2 条**：「阅读偏好」（ROUTE_SETTINGS_READ）与「主题外观」（ROUTE_SETTINGS_THEME）无目的地分支，点击落 `UnimplementedRouteScreen` 占位页（C 类登记见 `docs/known-deviations.md`「UI-v2 收口批」节）。
- **行右侧当前值摘要**（规格 §2.4 行摘要的落地项）：「主题外观」行 secondaryText 显当前深浅色模式（浅色/深色/跟随系统），数据链 `SettingsGateways.appShell.currentSettings.themeMode`（同 `ui/common/theme/SettingsTheme.isDark` 取值口径：'1' 浅色 / '2' 深色 / 其它跟随系统），AppConfigStore 未初始化时给空串不摆假值；设置子页改值后经页签重挂载（aboutToAppear→refreshStatus）刷新。其余行项无对应可读当前值（阅读偏好/备份恢复的设置项属 ui/config/** 车道，不在本批写域）。
- **HosTokens 过渡层评估**（任务书任务 2，结论：**不转正、不删头注释，映射方案进 issue #183 评论**）：消费面 119 文件（import 计数）；10 个高频语义键在 SDK 26.0.1 全部可用（编译期表 sysResource.js + 运行时值 resources.txt 双证：background、text_primary/secondary/tertiary、list_separator、corner_radius_default_m 4vp 与 _l 24vp、text_size_body1 16fp 与 body2 14fp、divider_color）；但 `HosColors.background/emphasize` 两条因设备实测偏差已绑 `app.color.*`（HosTokens.ets 文件头「已知例外」：sys 色表深色解析异常），映射面非纯换名。sys.* 映射属下一 Goal，本批不动 `ui/theme/HosTokens.ets`。
- **死工具收口**：`scripts/migrate-ui-tokens.mjs` 删除（md3 输入面归零 + `check-no-dup --check-cmd-drift` fail-closed 挂 CI），判据行修正见 `docs/facts/archive/ui-kit-token-register.md` 与 `docs/facts/no-dup-migration.md`。

## 壳 v2 四项核对（UI 设计指令 2026-12-13，worktree ui-shell-v2）

- **① 底栏页签元素**：上图+文字组合（官方 BottomTabBar 形态）——`MainShell.tabContents` 的 `.tabBar({ icon, text })` 自 W1-v2 起即为该形态（图标上/文字下，跟随 HdsTabs 默认样式），本批核对无改；`labelVisibilityMode==='unlabeled'` 档为上游字段保留（上游 AppShellSettings 默认 auto）。
- **② 滚动收敛**：官方通道两级——顶栏级 `HdsNavDestination.dynamicHideTitleBar(DynamicHideParams{ mode: SCROLL_UP, hideBottomBuilder: true })`（hdsBaseComponent.d.ets:2736/:2075，HideMode.d.ets:917：内容下滑收 bottomBuilder/一行顶栏，上滑恢复；hideTitleArea=false 标题行常驻）；底栏级 `HdsTabsController.bindScroller(index, ShellScroller.scroller)`（d.ets:5819，逐页签绑定，滚动场景动画由 HDS 内部触发 d.ets:5853 SCROLL_ANIMATION）。页面侧约定：各页签内容 List 用 `ShellScroller.scroller` 单例即全链路生效；未接线页不联动（官方通道需要滚动容器引用，本批不算偏移不判坐标）。底栏完全收下的视觉由 HDS 滚动联动动画承载（官方「滑动跟手隐藏」能力，悬浮式页签_5）。
- **③ 沉浸光感开关**：设置键 `shellImmersiveMaterial`（boolean，默认 false，`pages/Index.ets:172` PersistentStorage 注册）；壳读取：MainShell `@StorageProp` → FloatingTabBar `materialEnabled` → `shellMaterialEffect()` 三条件 AND（`getSystemMaterialTypes()` 含 IMMERSIVE @since 6.1.0(23) + 设置开 + 传 IMMERSIVE）→ 开：`HdsTabsFloatingStyle.systemMaterialEffect`（底部 TabBar）与 `TitleBarStyleOptions.systemMaterialEffect`（NavDestination 标题栏）双挂；关：不传字段（=NONE 默认），属性层实色背板回落（不留半透明中间态）。**外观页 UI 控件归设置重写车道**：写入 `AppStorage.setOrCreate('shellImmersiveMaterial', …)` 即全壳响应，无需其它接线。
- **④ 二级页顶栏**：`ShellNavPage` 非 SHELL_HOME_ROUTE 分支改用 `destinationTitleBarOptions()`（页名=`routeTitleOf(route)`，无齿轮无搜索行）；标题左对齐=MINI 官方默认（hdsBaseComponent.d.ets:864，@since 6.0.0(20)；d.ets 无标题对齐配置字段，2026-12-13 核对），返回按钮=MINI 自带（首页 `hideBackButton(true)` 不变）。
- **验证**：build RC=0（41 tasks，3.26.50 HAP）；check-ui RC=0（violations=[]）；check-no-dup PASS（29 族未上涨）。

## 搜索页布局指令落账（2026-12-13 布局指令，feat/ui-search-layout2，Goal #183）

- **转场机制选择（官方能力二选一，选 a）**：三页签全局搜索入口改 `bindContentCover` 全屏浮层，
  `ModalTransition.DEFAULT`（common.d.ts:7551 官方注释「Upward animation when entering and downward
  animation when exiting」= 自下而上覆盖，@since 10，SDK 26.0.1 实查）。b（NavDestination 自定义转场）
  不可行于本车道：`NavDestination` 无自下而上系统转场档（nav_destination.d.ts 仅 NavigationSystemTransitionType
  默认左右/淡入档），自下而上必须 `Navigation.customNavContentTransition`（navigation.d.ts:2793，页面级宿主），
  宿主 `HdsNavigation` 在 pages/Index.ets（车道外禁碰）。理由：官方全屏模态能力 + 改动面最小
  （四个组件文件 + 两份 PORTING，不触导航宿主）。**等价性声明：浮层非上游语义，上游 ROUTE_SEARCH 是
  Activity push（左→右）；本端信息架构本就是鸿蒙侧合并（规格 v2 冻结口径），转场形态属视图面重设计
  （非数据面偏差，C 类不适用）。**
- **顶行三件一行**（GlobalSearchScreen build 顶行重写，三分区 pane 不动）：返回（左，AppIcons.BACK + HosIcon）+
  Search 框（中，layoutWeight(1)）+ 搜索类型 Select（右，书籍/发现/订阅；`selected(this.domain)` 控制
  默认聚焦域）。三段 SegmentedButton 域切换条删除（被下拉取代）；历史条仅在书籍/订阅域显示（原样）。
  入口默认聚焦域 = `initialDomain`（书架=书籍 / 发现=发现 / 订阅=订阅；带 scopeRaw 的发现入口仍强制挂发现域）。
- **入口接线（ROUTE_SEARCH push → 浮层）**：
  - BookshelfScreen：顶栏搜索图标（runMenuKey 'open_shelf_search'）、内联筛选条 onSubmit（带词）、
    空态 EmptyMessage「全局搜索」按钮（带词）、runMenuKey 'open_source_search'（聚焦发现域）→ `openSearchCover(...)`。
  - FindScreen：主体顶部新增搜索入口行（点击 → 浮层，聚焦发现域）。
  - SubscribeScreen：sourcesPage 顶部新增搜索入口行（点击 → 浮层，聚焦订阅域）。
  - MainShell.ets:287-293/314-316（onOpenShelfSearch/onOpenGlobalSearch/onOpenSourceSearch 的 ROUTE_SEARCH push）
    仍在但不再被页内触达（车道禁碰 MainShell/FloatingTabBar，合同回调保留）；MainNavGraph.ets ROUTE_SEARCH
    分支保留（书籍详情 onOpenSearch / 阅读记录按名找书回退仍走路由，上游 MainRouteSearch 语义）。
- **@Preview**：GlobalSearchScreen 预览头注释标注顶行三件一行；预览组件不依赖 AppModule（降级态展示）。
- **删除清单（本批）**：GlobalSearchScreen.domainSegment 三段按钮条（17 行 @Builder 整体删除，替换即删除；
  旧「域间切换按钮」由顶行 Select 取代）。

## 悬浮底栏官方形态重写（#183 复测 round-3，2026-12-13，worktree bar-float-v3）

用户复测（3.26.57）症状「底栏无边框、背板不透明（通栏白条感）」，#223 已删 barBackgroundColor
仍不达标。根因四条（对照 OpenViking 资源库官方文档逐字段核对，非推测）：

1. **悬浮形态被条件取消**：旧 `floatingStyle()` 在材质关闭时传空对象——官方 `barFloatingStyle`
   「设置 undefined 时取消悬浮样式，恢复默认样式」（ts-container-tabs 属性/barFloatingStyle），
   空对象使胶囊形态整体消失，只剩平铺 bar 背板。
2. **「通栏白条」真身**：平铺背板是 HdsTabs `barBackgroundStyle` 默认 STANDARD+MATERIAL 毛玻璃
   + 上边 1px 分割线 + 渐变蒙层（蒙层浅色 #CCF1F3F5、高度=bar 高+16vp；模糊材质.md「默认情况下，
   模糊背板上边缘带有一条 1 px 的分割线」）——官方默认规格，不是缺陷；缺陷是悬浮胶囊形态没起来。
3. **圆角/描边无字段**：HdsTabsFloatingStyle 全字段=barWidth/barSideMargin/barBottomMargin/
   gradientMask/miniBar/adaptToHandedness/lightColor/barOpacity/thermoCtrl/systemMaterialEffect/
   barBackgroundColor（起始版本 26.0.1），无任何圆角、描边字段——胶囊几何是官方组件内部固定规格，
   本仓没有也不该有可调面。
4. **自管 Stack 层与垫层**：旧 tabContents(true) 用 Stack+FloatingBarInset（56vp 让位带）抬高内容
   避让胶囊；官方示例零自管层（capabilities ui-design-hds-tabs-bar-floating 开发步骤：HdsTabs 直挂
   + barOverlap(true)）。

改动（写域=FloatingTabBar.ets / MainShell.ets + 本文两段）：

- `FloatingTabBar.ets`：`floatingStyle()` 常态返回默认悬浮对象（悬浮形态永不取消）；材质开启且
  设备支持时增挂 `systemMaterialEffect(IMMERSIVE, ADAPTIVE)`，关闭时字段留空=官方默认背板（含官方
  1px 分割线与渐变蒙层），不留半透明中间态。删除 `FloatingBarInset` 组件（唯一消费方在本车道，
  替换即删除）。
- `MainShell.ets`：`tabContents(withInset)` 收敛为 `tabContents()`，删 Stack+FloatingBarInset 垫层
  分支；调用点 `tabContents(true)` → `tabContents()`。普通底栏回落分支原样（HosColors.surface）。
- 冻结不动：图上文下四页签（BottomTabBarStyle，round-2 已修）；shellTabTitle/shellMenuKeys 广播
  键名（Index.ets 消费方）；API<23 桶普通底栏回落分支。

数值纪律：胶囊宽度（4 页签 ≤328vp、断点分档）、sideMargin（16/24/32vp）、蒙层色（#CCF1F3F5 /
#99000000）、分割线（1px）、默认高 56vp 全部为官方默认规格（HdsTabsFloatingStyle_2 字段表、
模糊材质.md、如何使用_1），本批零自造数字；本批未新增任何数字字面量。

## 悬浮底栏点按穿透修复（#183 复测 round-4，2026-12-13，feat/floating-bar-official 重建）

用户复测反馈：悬浮 bar 点按穿透——点 bar 的动作落到下层内容上。取证链：#223 dumpLayout 实测
TabBar 层 hitTestBehavior=Transparent；#228 删 FloatingBarInset 垫层后内容直达胶囊下方，
Transparent 的「放行兄弟」语义显形为穿透。

**官方枚举语义（SDK 26.0.1 真源 component/enums.d.ts HitTestMode，2026-12-13 实读）：**
- `Transparent`：自身与子节点响应命中测试，**不阻塞兄弟与祖先**（注释原文 "do not block the
  hit test of sibling nodes and ancestor nodes"）——bar 与 TabContent 是 HdsTabs 内部 Stack 的
  重叠兄弟，Transparent 即放行下层内容命中。
- `Default`：自身与子节点响应命中测试，**阻塞兄弟节点**、不影响祖先（注释原文 "the node itself
  and its child nodes respond ... but block the hit test of sibling nodes"）。
- Stack 重叠命中官方规则（ts-universal-attributes-hit-test-behavior「触摸测试控制」）：上层节点
  未设 Transparent 时，默认只对最上层节点做触摸测试；上层设 Transparent 才轮到下层。
- 官方「新增节点设置根节点 HitTestMode 即可」规则（同页说明）：多层级新增节点仅需根节点设置。

**改动（仅 FloatingTabBar.ets 根层一行 + 本节）**：HdsTabs 根层显式 `.hitTestBehavior(HitTestMode.Default)`。
子项页签命中在前（子节点响应不回退），兄弟内容层被根层 Default 阻断，穿透消失；命中仲裁全部走
官方 hitTestBehavior 语义，无垫层/禁带/自算（#192/#207 教训），#228 官方胶囊视觉不动。

**未验证项**：设备行为点检（bar 点击不再落内容、页签切换不回归、滚动联动正常）归用户/验证车道。

## 带内拦截遮罩 + bar 材质默认启用（#183 复测 round-5，2026-12-13，feat/floating-bar-official）

用户复测两缺陷（均明确反馈）：

### 缺陷1：命中穿透仍未修复（#234 Default 只挡胶囊自身）

#234 的 `HitTestMode.Default` 只覆盖胶囊自身几何；胶囊两侧与下方带内点按仍落到 TabContent
（悬浮布局内容铺到 bar 带下）。用户明确指令「还是在其下方叠一层透明的拦截遮罩吧」——
**用户授权落地，覆盖此前禁垫层纪律**（round-4 Default 保留，两者叠加：胶囊自身 Default +
带内遮罩 Block）。

- 新组件 `FloatingBarHitShield.ets`（单一共享组件，4 个 TabContent 复用同一实现，
  reuse-index 登记族 `floatingBarHitShield`）：透明背板 + `HitTestMode.Block`（enums.d.ts：
  自身响应并阻塞兄弟与祖先，只吞点按）+ 高度取官方悬浮底页签默认高 56vp（bottomtab
  「如何使用_1」；`HosSizes.topBarHeight` 同源档位），不自算。
- 挂载：MainShell `tabContents` 内容流末尾（同栈低层）——命中顺序天然 bar 优先，不挡
  bar 自身；内容视觉零变化（透明、不加 inset、不改滚动、ShellScroller 四屏消费不变）。
- 普通底栏回落分支（API<23）同样挂载遮罩（#299 已核事实：tabContents 两分支共用同一
  Builder）：平铺 bar 不与内容重叠、无穿透面，遮罩仅按内容流原位占 56vp 高（观感定稿项）。
  原稿「不挂遮罩」为过时说法，2026-12-14 #300 修正。
- 替换即删除：无旧实现（#199 的 FloatingBarInset 已在 round-3 删除，本遮罩是用户授权的
  新拦截层，非其复刻——区别=不抬高内容、不占布局空间、只拦命中）。

### 缺陷2：胶囊透明（#228 材质挂开关，关态无背板）

用户口径「悬浮bar为啥是透明的？应该是白色半透明的沉浸光效」。悬浮形态的胶囊背板 =
`systemMaterialEffect` 沉浸光感材质（bottomtab「如何使用_1」：悬浮式底部页签适配沉浸
光感材质）；#228 把材质挂在设置键 `shellImmersiveMaterial`（PersistentStorage 默认 false，
pages/Index.ets:258 注册）上，关态胶囊无背板呈透明。

- 修复：bar 材质默认启用——`barMaterialEffect()` 设备支持（getSystemMaterialTypes 含
  IMMERSIVE，@since 6.1.0(23)）即挂官方示例同参 `IMMERSIVE/ADAPTIVE`，与外观开关解耦。
- **取舍（PR 正文同步）**：外观开关保留但语义收窄为「标题栏沉浸光效」——pages/Index.ets
  仍消费 `shellMaterialEffect(enabled)`（禁碰不改其默认），底栏材质不再随开关关闭。
- C 类登记（emulator floatingBarSupported()/材质不支持桶）：替身 = 无材质胶囊（官方默认
  背板），可证范围 = 胶囊形态/蒙层/分割线仍官方默认；失效范围 = 无白色半透明沉浸光感；
  真机（IMMERSIVE 支持桶）预期白色半透明。known-deviations.md 归 Lead/审查车道补登记
  （本车道写域外）。
- 不留半透明中间态：材质关闭桶不叠自造背板色（barBackgroundColor 26.0.1 与材质的叠加
  行为官方未定义，不摆假材质）。
-------

## 2026-12-13 搜索页二级页化（feat/search-l2-page，Goal: #183）

用户令（2026-12-13）：搜索页应该使用二级页面——全局搜索从 bindContentCover 全屏浮层改为
NavDestination L2（ROUTE_SEARCH），转场用 NavDestination 官方默认，不自管自下而上动画。

形态与真源：

- 路由注册链零改动：ROUTE_SEARCH → SearchRouteScreen → GlobalSearchScreen（MainNavGraph /
  MainNavKey / SearchParam 合同不动，入口可达性由既有 graph 分支保证）。
- 标题栏 = 页内一行「返回 + 搜索框 + 类型选择」（ux-design search-0000001956852741
  「搜索栏与标题栏合一」§如何使用_5 + titlebar-0000001929628982 二级页标题；返回钮 48vp 热区 /
  24vp 图标、栏最小高 56vp、内边距全官方令牌，Search / Select 组件默认样式，零自造数值）。
  骨架扩展受阻证据（2026-12-13 build.sh 实测）：SecondaryPage 已有一个 @BuilderParam（content），
  再加第二个槽触发 ArkTS 硬规则「In the trailing lambda case, 'SecondaryPage' must have one and
  only one property decorated with '@BuilderParam'」，命中 ui/config 22 个 trailing-lambda 存量
  调用点（禁碰写域，无法改造为具名传参）——标题内容槽加不进共享骨架，本行形态留在页内并在此登记。
- 聚焦域透传：页签入口写一次性 AppStorage 键 `searchEntryDomain`（GlobalSearchScreen 读后即
  复位 0）；带词入口沿用 SearchParam.key（上游 MainRouteSearch 语义）；带 scopeRaw 仍自动挂
  发现域（原逻辑不动）。

替换即删除（删除清单）：

- `pages/Index.ets`：壳级 cover 宿主删除（@StorageProp shellSearchCoverRequestTick + @Watch、
  @State searchCoverOpen、onSearchCoverRequest、searchCoverContent @Builder、aboutToAppear 三键
  注册、HdsNavigation.bindContentCover）；GlobalSearchScreen / ShellFeedback import 随删。
- `ui/main/bookshelf/BookshelfScreen.ets`：openSearchCover（写 shellSearchCover 三键）→
  openSearchPage（push ROUTE_SEARCH + SearchParam + searchEntryDomain）；4 个调用点

  （顶栏键 / 搜书键 / 内联回车 / 空态按钮）迁移。
- `ui/main/explore/FindScreen.ets`、`ui/main/rss/SubscribeScreen.ets`：searchCoverOpen /
  openSearchCover / searchCoverContent / bindContentCover 全删 → openSearchPage 路由 push。
- `ui/shell/ShellMenuController.ets`：浮层触发路径注释收口为路由 push（invoke* 分发链保留，
  非搜索键不受影响）。

预览：GlobalSearchScreen @Preview 组件签名零变化，样板段未动。

## 书源管理页移除核对（issue #281，2026-12-14，worktree dsm3 @91a204e）

- 上文「四分组行项路由审计」中「规则组 5 行」自本批起为 **4 行**：书源管理行与
  `ROUTE_BOOK_SOURCE_MANAGE` 目的地已删（`routeTitleOf` 的「书源管理」分支同步删），
  其余 4 行路由不变。
- `ROUTE_BOOK_SOURCE_EDIT` 保留：`BookSourceEditRouteScreen` 直接宿主 `BookSourceEditView`
  （旧页面栈宿主 `BookSourceRouteScreen` 已删，管理↔编辑栈随管理页一并移除）。
- MainShell 对书架 `BookshelfScreen` 的 `onOpenSourceManage` 接线删除；书架屏自身在禁碰域，
  其同名回调保留默认 no-op（死合同，见 #183 登记口径）。
