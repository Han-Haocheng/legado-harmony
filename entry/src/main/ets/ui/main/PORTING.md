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
| ROUTE_AI_CHAT | `MainRouteAiChat` | 我的 → AI 对话 | **页已交付但数据层无实现者，仍走占位** |

## 已知跨域约定

- 页面入口如果落在别人的域，**只加回调、不改对方 UI**，并在两边代码里都写「集成接线（agent-4）：…」，
  方便 owner 复核；本次 4 处跨域改动都按这个约定做的。
- `view/BookshelfView.ets` 早期注释写过「只可 import 不可改」，那是「003 波次不重写 View 层」的历史约束，
  不是硬规则：小的入口补充（回调 + 菜单项）允许，改结构/重写仍应等它归位到 ui/main/bookshelf/。
| ROUTE_AI_CHAT | `MainRouteAiChat` | 我的 → AI 对话 | 已接（页已交付：ui/ai/AiChatRouteScreen.ets；数据层无 AiChatPort 实现者，页内自报缺端口） |
| ROUTE_ABOUT | `MainRouteAbout` | 我的 → 关于 | 已接（新页，系统标题栏） |
| ROUTE_ALL_BOOKMARK | `MainRouteAllBookmark` | 我的 → 书签与笔记 | 已接（新页，真实书签/笔记数据） |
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
| `ROUTE_ALL_BOOKMARK` | `ui/book/bookmark/AllBookmarkScreen.kt` + VM | `ui/main/routes/AllBookmarkRouteScreen.ets`（新） | 部分 | 导出（txt/markdown，需系统目录选择器）未做；无 UI 侧新增 DAO |
| `ROUTE_FILE_MANAGE` | `ui/file/FileManageActivity.kt` + VM | `ui/main/routes/FileManageRouteScreen.ets`（新） | 部分 | 删除文件未做（上游有确认框 + delFile）；根目录取 filesDir（鸿蒙无外部私有目录层） |
| `ROUTE_BOOK_CACHE_MANAGE` | `ui/book/cache/manage/BookCacheManageScreen.kt` + VM | `ui/main/routes/FeatureUnavailableScreen.ets` | 明示不可用 | 无 `BookCacheDownloadPort` 实现、章节无缓存标记、`getChapterCacheInfoList` 已退化为目录投影 |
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

**`ROUTE_ALL_BOOKMARK`（上游 AllBookmarkScreen）**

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

