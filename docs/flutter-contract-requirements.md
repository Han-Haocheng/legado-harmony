# Flutter 前端车道 · 剩余未迁屏 bus 契约需求全景表

- 基线：`origin/main` = `94b60ad`（2027-01-02，Merge PR #714；状态/统计读数基线）；方法清单盘点基线 `b1970dd3dda3ae5d0115d84f77b19765e4e516d2`（2026-12-25T23:50:30Z，Merge PR #568）；盘点日期 2026-12-27（Asia/Shanghai）
- 状态：**实测**（读数全部来自 `git show origin/main:<file>` 与 grep 现算；出处逐行标注；本盘点只读，未改 entry/**、flutter_module/**、scripts/**，未构建、未联网）
- 交付现状（截至 `origin/main` @`94b60ad`（merge 后），2027-01-02）：registry **139** 点（`gen-flutter-bus.mjs --check` OK registry=139 methods）——批 1a/1b/1c 的 a 类 37 条（PR #578/#584/#589，a16+15+6）+ 批 2 的 b 类 11 条（PR #602）+ 批 3a 的 c 类 22 条（PR #617）+ 批 3b 的 c 类 17 条（PR #625）+ 批 3c 的 c 类 9 条（PR #636）+ 批 4a 的 c 类 4 条与 2 个事件 topic（PR #653：`debug.book.start` / `search.book.run` / `searchContent.run` / `explore.books`；Refs #571）+ 批 4b 的 c 类 6 条（PR #667：`book.importLocal` / `book.export` / `multitts.import` / `backup.export` / `backup.import` / `search.book.addShelf`；Refs #571）+ 批 4c 的 c 类 3 条与 2 个事件 topic（PR #692：`readaloud.control` / `audio.control` / `backup.restore` + `readaloud.state` / `audio.state`；Refs #571）+ 批 4d 的 c 类 1 条与 1 个事件 topic（PR #700：`ai.chat.send` + `ai.stream`；Refs #571）已落；已交付合计 **110** 条 = a 37 + b 11 + c 62（c 62 = 批 3a 22 + 批 3b 17 + 批 3c 9 + 批 4a 4 + 批 4b 6 + 批 4c 3 + 批 4d 1）；需求表共 116 方法（a 37 + b 11 + c 68），剩余 **c 类 6 条**（116 − 37 − 11 − 62 = 6 = `source.login` / `cast.recognize.run` / `ttsCache.list` / `book.importRemote` / `cache.enqueue` / `file.browse`）；逐条对 registry 139 与需求表 116 方法交叉核对：110 命中 / 6 未命中；未落地项（剩余 c 类 + a 类投影扩展 + 表漏方法）见 issue #599。
- Flutter 屏落地备注（`origin/main` @`94b60ad`，2027-01-02）：PR #702 朗读主屏 `/book/readaloud`（消费 `readaloud.control` / `readaloud.capability` / `readaloud.voice.list` / `cast.role.list` / `settings.readAloud.get` / `settings.readAloud.update` + `readaloud.state` 事件；均在 registry 139 内，不新增点）；PR #714 书源编辑屏 `/source/book/edit`（消费 `source.get` / `source.save` / `source.delete` / `source.import`；均在 registry 139 内，不新增点）；PR #700 批 4d `ai.chat.send` + `ai.stream` 事件已按 registry 计交付，Flutter AI 聊天屏尚未合入 main（`pending_page.dart`:28 仍列 `ai/chat` 未迁）。
- 路由全集口径：`entry/src/main/ets/ui/main/MainNavKey.ets` 的 `ROUTE_*` 常量**实测 53 条**（`grep -c "export const ROUTE_"` = 53，常量位于 :13-:298）。交接口径「79 条」与实测不符、差额 26 条无出处可引，**以实测 53 为准**。
- 已迁屏（Flutter 已承载，本次不盘点）：按 merge 后 `flutter_module/lib/main.dart` routes 表对 `MainNavKey.ets` 53 条实测复核（merge 后实读 `origin/main` @`94b60ad`，2027-01-02）= **已迁 38 / 未迁 15**（53 − 38）；已迁 38 条 = `main`（`/`→书架）、`settings`（`/settings`）、`settings/read`、`settings/theme`、`settings/other`、`book/info`（`/book` 详情）、`book/read`（Flutter 仅文本 `/reader`）、`read_record`（`/read_record`，#611 新增）、`about`（`/about`）、`about/crashReport`（`/about/crashReport`）、`debug/widget_gallery`（`/debug/widget_gallery`）、`rss/subscription`（`/rss/subscription`，ROUTE_RULE_SUB）、`replace/rules`（`/replace/rules`）、`replace/edit`（`/replace/edit`）、`txt/toc/rule`（`/txt/toc/rule`）、`txt/toc/rule/preview`（`/txt/toc/rule/preview`）、`dict/rule`（`/dict/rule`）、`highlight/tag/rule`（`/highlight/tag/rule`）、`book/readaloud/cast/roles`（`/book/readaloud/cast/roles`）、`book/readaloud/cast/voices`（`/book/readaloud/cast/voices`）、`book/readaloud/cast/regex`（`/book/readaloud/cast/regex`）、`book/readaloud/cast/effects`（`/book/readaloud/cast/effects`）、`book/readaloud/cast/capsule_style`（`/book/readaloud/cast/capsule_style`，#643 新增）、`book/readaloud/cloudtts`（`/book/readaloud/cloudtts`）、`book/cache/manage`（`/book/cache/manage`）、`book/cache/maintenance`（`/book/cache/maintenance`）、`import/remote`（`/import/remote`，#647 新增）、`book/knowledge`（`/book/knowledge`，#654 新增）、`book/searchContent`（`/book/searchContent`，#659 新增）、`search`（`/search`，#666 新增）、`explore/show`（`/explore/show`，ROUTE_EXPLORE_SHOW，#660 新增）、`source/book/debug`（`/source/book/debug`，ROUTE_BOOK_SOURCE_DEBUG，#673 新增）、`settings/backup`（`/settings/backup`，ROUTE_SETTINGS_BACKUP，#689 新增）、`import/local`（`/import/local`，ROUTE_IMPORT_LOCAL，#691 新增）、`book/readaloud/multitts/import`（`/book/readaloud/multitts/import`，ROUTE_MULTITTS_IMPORT，#695 新增）、`book/audio/play`（`/book/audio/play`，ROUTE_AUDIO_PLAY，#699 新增）、`book/readaloud`（`/book/readaloud`，ROUTE_READ_ALOUD，#702 新增）、`source/book/edit`（`/source/book/edit`，ROUTE_BOOK_SOURCE_EDIT，#714 新增）；`/pending` 是清单承载页不是 MainNavKey 路由。计数口径：逐条比对 `main.dart` routes 表 39 个命名路由键与 `MainNavKey.ets` 53 条 `ROUTE_*` 值（`main`→`/`、`book/info`→`/book`、`book/read`→`/reader` 三条按既有口径映射；`/pending` 不计，实计 38 个键，含 `/`→`main`），命中 38 条。`pending_page.dart` 现有 7 条迁移中清单项（覆盖 8 条路由：`source/book/edit`、`source/rss/manage`、`source/rss/edit`、`rss/source/debug`、`ai/chat`、`book/read/manga`、`book/read/video`、`web/view`）：`source/book/edit` 条目（:22-24）自注编辑页已迁 Flutter `/source/book/edit`（#714；规则字段与发现页书源管理仍走 ArkTS），其余 7 条路由仍属未迁（`book/read/manga`、`book/read/video` 见 :29-30）；盘点基线 `b1970dd` 口径为已迁 4 / 未迁 49（53 − 4），`87bce1d` 口径为已迁 10 / 未迁 43（无 `read_record`），`ad75248` 口径为已迁 11 / 未迁 42，`6e8671d` 口径为已迁 25 / 未迁 28（未含 `book/readaloud/cast/capsule_style`、`import/remote`），`453acc1` 口径为已迁 30 / 未迁 23（含 `book/knowledge`、`book/searchContent`、`search`），`8899ecb` 口径为已迁 35 / 未迁 18（含 `explore/show`、`source/book/debug`、`settings/backup`、`import/local`、`book/readaloud/multitts/import`），`b565955` 口径为已迁 36 / 未迁 17（含 `book/audio/play`），`94b60ad` 口径为已迁 38 / 未迁 15（含 `book/readaloud`、`source/book/edit`）。下表仍按 `b1970dd` 47 条盘点面列示（未含 manga/video 两条）。
- 现有 bus 面（盘点基线 `b1970dd`）：**28 点** = bus 4 + app 1 + shelf 8 + settings 10 + reader 5（`entry/src/main/ets/bridge/methods/*.ets`，与 `scripts/gen-flutter-bus.mjs` 解析的注册表同一数组）；当前 registry 139 见上「交付现状」。
- 依赖深度：**a** = 纯投影（现有 Repository/DAO 单调用投影即可）；**b** = 需组合（多 Repository/多表编排，纯读）；**c** = 需新写路径（持久化写 / 文件 / 网络流式 / webview / 长连接会话）。写类（insert/update/delete）按任务书口径一律 c。
- 命名风格：沿用 reader 域的点分小写（`域.对象.动作`）；参数/返回只列契约字段，BusMap 信封与三态错误复用 B0 既有规范（`docs/facts/flutter-bus-b0.md`）。

## 屏清单（功能域 → 路由 → ArkTS 承载 → 状态）

| 功能域 | 路由（ROUTE_* 值） | ArkTS 承载（origin/main） | 状态 |
|---|---|---|---|
| 书源管理/编辑/调试 | source/book/edit | ui/main/routes/BookSourceEditRouteScreen.ets → ui/book/source/edit/BookSourceEditView.ets | 真实屏 |
| 书源管理/编辑/调试 | source/book/debug | ui/book/source/debug/BookSourceDebugScreen.ets | 真实屏 |
| 书源管理/编辑/调试 | source/login | MainNavGraph.ets:743-744 → UnimplementedRouteScreen（上游 ui/login/SourceLoginActivity） | 占位（契约预留） |
| RSS 源管理/编辑/调试/订阅 | source/rss/manage | MainNavGraph.ets:749-750 → UnimplementedRouteScreen（上游 RssSourceManageActivity） | 占位（契约预留） |
| RSS 源管理/编辑/调试/订阅 | source/rss/edit | MainNavGraph.ets:752-753 → UnimplementedRouteScreen（上游 RssSourceEditActivity） | 占位（契约预留） |
| RSS 源管理/编辑/调试/订阅 | rss/source/debug | ui/rss/source/debug/RssSourceDebugScreen.ets | 真实屏 |
| RSS 源管理/编辑/调试/订阅 | rss/subscription | ui/rss/subscription/RuleSubScreen.ets | 真实屏 |
| 搜索 | search | ui/main/routes/SearchRouteScreen.ets → ui/main/search/GlobalSearchScreen.ets（内嵌 book/search/BookSearchRouteScreen） | 真实屏 |
| 搜索 | book/searchContent | ui/book/searchContent/SearchContentScreen.ets | 真实屏 |
| 发现 | explore/show | ui/main/explore/ExploreSourcePage.ets | 真实屏 |
| AI 聊天 | ai/chat | ui/ai/AiChatRouteScreen.ets → ui/ai/chat/AiChatScreen.ets + AiChatModel.ets | 真实屏 |
| 朗读家族 | book/readaloud | ui/book/readaloud/ReadAloudRouteScreen.ets | 真实屏 |
| 朗读家族 | book/audio/play | ui/book/audio/AudioPlayScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/roles | ui/book/readaloud/cast/CastRoleListScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/voices | ui/book/readaloud/cast/CastVoicePoolScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/regex | ui/book/readaloud/cast/RegexCastRuleScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/recognition | ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/effects | ui/book/readaloud/cast/CastEffectBgmScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cast/capsule_style | ui/book/readaloud/cast/CastCapsuleStyleScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/cache | ui/book/readaloud/cache/TtsCacheScreen.ets（缓存面未移植，页内标注） | 真实屏（数据面预留） |
| 朗读家族 | book/readaloud/cloudtts | ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets | 真实屏 |
| 朗读家族 | book/readaloud/multitts/import | ui/book/readaloud/multitts/MultiTtsImportScreen.ets | 真实屏 |
| 缓存管理 | book/cache/manage | ui/book/cache/manage/BookCacheManageScreen.ets | 真实屏 |
| 缓存管理 | book/cache/maintenance | ui/book/cache/manage/CacheMaintenanceScreen.ets | 真实屏 |
| 书籍管理/导入 | book/manage | ui/book/manage/BookshelfManageRouteScreen.ets → BookshelfManageScreen.ets | 真实屏 |
| 书籍管理/导入 | cache | MainNavGraph.ets:396-402 —— 与 book/manage 同页（groupId=-1 兜底） | 复用页 |
| 书籍管理/导入 | import/local | ui/book/import/ImportBookScreen.ets | 真实屏 |
| 书籍管理/导入 | import/remote | ui/book/import/RemoteBookScreen.ets | 真实屏 |
| 书籍管理/导入 | book/info/edit | ui/book/info/edit/BookInfoEditScreen.ets | 真实屏 |
| 知识（人物/事件/大纲） | book/knowledge | ui/book/knowledge/BookKnowledgeRouteScreen.ets → BookKnowledgeScreens 等 | 真实屏 |
| 阅读记录 | read_record | ui/book/readRecord/ReadRecordRouteScreen.ets → ReadRecordScreen.ets | 真实屏 |
| 替换规则 | replace/rules | ui/main/routes/ReplaceRulesRouteScreen.ets | 真实屏 |
| 替换规则 | replace/edit | ui/replace/edit/ReplaceEditScreen.ets | 真实屏 |
| TXT-TOC 规则 | txt/toc/rule | ui/main/routes/TxtTocRuleRouteScreen.ets | 真实屏 |
| TXT-TOC 规则 | txt/toc/rule/preview | ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets | 真实屏 |
| 字典 | dict/rule | ui/dict/rule/DictRuleScreen.ets | 真实屏 |
| 高亮标签 | highlight/tag/rule | ui/highlightTagRule/HighlightTagRuleScreen.ets | 真实屏 |
| 主题/设置子页 | settings/read、settings/theme、settings/other | ui/main/routes/SettingsRouteScreen.ets → ui/config/ConfigHost/ConfigSectionScreen | 真实屏（settings.* 复用） |
| 主题/设置子页 | settings/backup | ui/main/routes/BackupRouteScreen.ets | 真实屏 |
| 浏览器/webview | web/view | ui/browser/WebViewRouteScreen.ets（纯 ArkWeb，无 AppModule 数据访问） | 真实屏（无契约需求） |
| 文件管理 | file/manage | ui/main/routes/FileManageRouteScreen.ets（fileIo + ListDataSource） | 真实屏（契约预留） |
| 调试接口 | debug/interface | ui/debug/DebugInterfaceScreen.ets | 真实屏 |
| 关于/崩溃 | about、about/crashReport | ui/main/routes/AboutRouteScreen.ets；ui/about/CrashReportScreen.ets（errorText 直传） | 真实屏（无/可选契约） |
| 组件自检 | debug/widget_gallery | ui/widget/WidgetGalleryScreen.ets（鸿蒙独有自检页，MainNavKey.ets:245-248 注明正式版应移除） | 无契约需求 |

剩余路由 15 条（按最新 main 口径，`origin/main` @`94b60ad`；下表为 `b1970dd` 盘点面 47 条，其中 34 条已迁：`settings/read`、`settings/theme`、`settings/other`、`read_record`、`replace/rules`、`replace/edit`、`txt/toc/rule`、`txt/toc/rule/preview`、`dict/rule`、`highlight/tag/rule`、`rss/subscription`、`about`、`about/crashReport`、`debug/widget_gallery`、`book/readaloud/cast/roles`、`book/readaloud/cast/voices`、`book/readaloud/cast/regex`、`book/readaloud/cast/effects`、`book/readaloud/cast/capsule_style`、`book/readaloud/cloudtts`、`book/cache/manage`、`book/cache/maintenance`、`import/remote`、`book/knowledge`、`book/searchContent`、`search`、`explore/show`、`source/book/debug`、`settings/backup`、`import/local`、`book/readaloud/multitts/import`、`book/audio/play`、`book/readaloud`、`source/book/edit`；另 2 条 `book/read/manga`、`book/read/video` 未迁未列；表外 6 条中 4 条已迁：`main`、`settings`、`book/info`、`book/read`）、归并 17 个功能域。以下逐域列契约方法需求。

### 书源管理/编辑/调试

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `source.list` | filter:object?（enabled 分组过滤） | BookSource[]（name/sourceUrl/enabled 投影） | a | AppModule.bookSourceDao（ui/debug/DebugInterfaceScreen.ets:236 allCount；ui/book/source/debug/BookSourceDebugScreen.ets:77 getBookSource 同 DAO 面） |
| `source.get` | sourceUrl:string | BookSource|null | a | BookSourceDebugScreen.ets:77/:122；BookSourceEditModel.ets:143-160（load 面） |
| `source.save` | patch:object（含 sourceUrl） | object(sourceUrl,saved) | c | BookSourceEditModel.ets:143-160（校验→补 lastUpdateTime→改 URL 删旧行→upsert） |
| `source.delete` | sourceUrl:string | object(removed) | c | BookSourceEditModel.ets:160（repo.delete） |
| `source.import` | text:string（书源 JSON） | object(added,updated) | c | ui/debug/DebugInterfaceScreen.ets:23（service/BookSourceImport） |
| `source.login` | sourceUrl:string | object(ok,cookies?) | c（预留） | MainNavGraph.ets:743-744（上游 SourceLoginActivity；本端 UnimplementedRouteScreen 占位，需 webview/网络会话） |
| `debug.book.start` | sourceUrl:string, key:string, type?:string(absUrl/::/++/--，缺省=搜索) | object(sessionId)（RPC 快返；事件走 `debug.event`，初始快照补发，Error/Completed/stop 补终帧） | c | BookSourceDebugScreen.ets:14-17/:86/:117-126（Debug.startDebugBook 前缀分派 + session.subscribe + 初始事件快照）；model/Debug.ets:129 |
| `debug.book.stop` | sessionId:string | object(stopped) | b | BookSourceDebugScreen.ets:17（session.cancel = Debug.cancelSession） |
| `debug.book.reset` | 无 | object(cleared) | b | BookSourceDebugScreen.ets:18（清条目 + Debug.reset） |

### RSS 源 / 订阅 / 发现文章

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `rssSource.list` | filter:object? | RssSource[] | a | ui/rss/source/RssSourceModel.ets（dao.flowAll / flowGroupsUnProcessed） |
| `rssSource.get` | sourceUrl:string | RssSource|null | a | ui/rss/source/debug/RssSourceDebugScreen.ets:69/:83；ui/rss/source/edit/RssSourceEditView.ets:100 |
| `rssSource.save` | patch:object | object(sourceUrl,saved) | c | RssSourceEditView.ets:213-217（getByKey 判重 → insert/update） |
| `rssSource.delete` | sourceUrl:string | object(removed) | c | RssSourceEditView.ets:249（deleteByUrl） |
| `rssSource.import` | text:string（订阅源 JSON） | object(count) | c | ui/rss/source/RssSourceImport.ets:6（parseImportSources/rssSourcesToJson） |
| `rssRuleSub.list` | 无 | RuleSub[] | a | ui/rss/subscription/RuleSubScreen.ets:79（ruleSubscriptionRepository.all） |
| `rssRuleSub.save` | rule:object | RuleSub | c | RuleSubScreen.ets:167/:169/:227/:249（update/insert） |
| `rssRuleSub.delete` | id:number | object(removed) | c | RuleSubScreen.ets:190/:206 |
| `rss.article.listByOrigin` | origin:string, sort?:string | RssArticle[] | a | ui/main/search/GlobalSearchScreen.ets:265（RssModule.articles.flowByOriginSort） |

### 搜索（全局搜索 / 书内搜索）

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `search.history.list` | 无 | SearchKeyword[] | a | GlobalSearchScreen.ets:137/:204（SearchHistoryStore(AppModule.searchRepository)） |
| `search.history.save` | word:string | SearchKeyword[] | c | GlobalSearchScreen.ets:204（historyStore.save） |
| `search.history.delete` | word:string | SearchKeyword[] | c | GlobalSearchScreen.ets:295（deleteHistory） |
| `search.scope.groups` | 无 | BookGroup[]（含勾选态） | a | ui/book/search/BookSearchModel.ets:217（searchRepository.enabledGroups） |
| `search.scope.sources` | 无 | BookSourcePart[] | a | BookSearchModel.ets:221-224（enabledSources + getBookSource） |
| `search.book.run` | keyword:string, page?:int, scope?:string[]（源 URL 或分组名） | RPC 快返 `{runId}`；事件 `search.progress` 逐源一条（payload {runId,keyword,page,sourceUrl,sourceName,processedSources,totalSources,done,error,books}）+ 整 run 终帧（帧级 done=true） | c | BookSearchModel.ets:15/:432-488（SourceScheduler.search 逐源流式，每源完成即 publish）；SearchBooksUseCase.kt:1-398 |
| `search.book.addShelf` | book:object（SearchBook 投影：10 字段同 search.progress.books；lastChapter 缺失回落 latestChapterTitle 兼容 explore.books 实体投影） | object(bookUrl,added,status)（status=added/exists） | c | BookSearchModel.ets:602/:628（books.getBook 查重 → books.insert 全实体；与 shelf.addBook 三字段语义不同，需整实体写）；批 4b 抽取 canonical `service/BookShelfAdd.ets`（BookSearchModel#addToShelf 与桥共用同一 canonical，旧查重+insert 已删） |
| `searchContent.run` | bookUrl:string, keyword:string | 单次 RPC 返回最终数组：[{chapterIndex,chapterTitle,resultText,queryIndexInChapter}]（非流式；现有管线静态单飞；批 4a 口径） | c | ui/book/searchContent/SearchContentScreen.ets:44/:116-135（service/BookSearchService，字段按 SearchHit） |
| `searchContent.history.list` | bookUrl:string? | SearchContentHistory[] | a | SearchContentScreen.ets:104-105/:150 |
| `searchContent.history.save` | bookUrl:string, keyword:string | SearchContentHistory | c | SearchContentScreen.ets:154（insert） |
| `searchContent.history.delete` | id?:number, bookUrl?:string, all?:boolean | object(removed) | c | SearchContentScreen.ets:187/:198-200（delete/deleteByBook/deleteAll） |

### 发现

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `explore.kinds` | bookSourceUrl:string | ExploreKind[] | a | ui/main/explore/ExploreSourcePage.ets:208（ExploreRepositoryImpl.getSourceExploreKinds） |
| `explore.books` | bookSourceUrl:string, kindUrl:string, page?:int | 单次 RPC 按 page 分页返回 SearchBook[]（非流式；命中写 searchBooks 缓存；批 4a 口径） | c | ExploreSourcePage.ets:18-21/:193-196/:238（ExploreBooksUseCase → WebBook.exploreBookSuspend → searchBookDao.insert 唯一写） |

### AI 聊天

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `ai.conversation.list` | 无 | AiChatConversation[] | a | ui/ai/chat/AiChatModel.ets:86（chatPort.listConversations） |
| `ai.conversation.get` | id:string | AiChatConversation|null | a | AiChatModel.ets:171 |
| `ai.conversation.create` | title:string | AiChatConversation | c | AiChatModel.ets:164/:239 |
| `ai.conversation.delete` | id:string | object(removed) | c | AiChatModel.ets:344 |
| `ai.conversation.rename` | id:string, title:string | AiChatConversation | c | AiChatModel.ets:363 |
| `ai.message.list` | conversationId:string | AiChatMessage[]（createdAt 升序） | a | AiChatModel.ets:190 |
| `ai.message.save` | conversationId, role:string, partsJson:string, parentMessageId?:string, thinkingDuration?:number | AiChatMessage | c | AiChatModel.ets:246/:284；AiChatPorts.ets（saveMessage 签名） |
| `ai.branch.select` | messageId:string | object(selected) | c | AiChatModel.ets:324 |
| `ai.branch.count` | parentMessageId:string | object(count) | a | AiChatModel.ets:199（countBranches） |
| `ai.reasoning.set` | conversationId:string, level:string | AiChatConversation | c | AiChatModel.ets:337（updateReasoningLevel，level 为存储值） |
| `ai.profile.providers` | 无 | AiProviderProfile[] | a | domain/gateway/ai/AiChatPorts.ets（AiProfilePort.listProviders） |
| `ai.profile.models` | providerId:string | AiModelProfile[] | a | AiChatPorts.ets（AiProfilePort.listModels） |
| `ai.model.default` | 无 | AiModelSelection|null | a | AiChatModel.ets:70（profilePort.defaultModel，未配置返回 null） |
| `ai.chat.send` | conversationId:string, content:string, reasoningLevel?:string, bookName?:string, chapterTitle?:string | RPC 快返 `{runId}`；增量/终帧走事件 `ai.stream`（增量 payload `{runId,conversationId,delta}`；终帧 frame.done=true：成功 payload `{runId,conversationId,partsJson,error:null}` / 失败 payload `{runId,conversationId,partsJson:null,error}` 且 frame.error 可读串） | c | ui/ai/AiChatRouteScreen.ets:46（AppModule.aiChatPortOrNull / AiGenerationPort 生成链）；批 4d：bridge 复用 canonical `AiChatGenerationAdapter`（AiGenerationPort 实现）→ `AiChatGenerationUseCase` + `AiProviderRegistry`/三协议 handler；不落库（终帧回传 partsJson，由 Flutter 调 `ai.message.save` 落库，无 assistantMessageId）；同会话已有活动 run 时 err 信封（带活动 runId），不同会话可并发多 run 用 runId 区分；无 ai.chat.stop（4a 裁定） |

### 朗读家族（播放器/听书/角色/音色/特效/胶囊/云 TTS/MultiTTS/TTS 缓存）

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `readaloud.capability` | 无 | object(ready,engines) | a | ui/book/readaloud/ReadAloudRouteScreen.ets:13（ReadAloud.capability，help/audio/TtsEnginePort） |
| `readaloud.control` | action:string（load/togglePlay/play/pause/resume/stop/prevParagraph/nextParagraph/prevChapter/nextChapter/selectChapter/setSpeechRate/setFollowSystemRate/setTimerMinutes/setTimerChapters/selectVoice/bindCastVoice）, bookUrl?:string, params?:object（setSpeechRate/setTimerMinutes/setTimerChapters→value；setFollowSystemRate→flag；selectVoice→voiceId；bindCastVoice→roleId+voiceId；selectChapter→chapterIndex） | object(status,bookUrl,chapterIndex,chapterPosition,chapterLength,chapterTitle,paragraphText,timerMinutes,timerChapters,followReadAloudPosition,speechRate,followSystemRate,engineType,selectedVoiceId,effects,bound) | c | ReadAloudRouteScreen.ets:79-81/:336-355/:396/:413/:512（ReadAloudIntentKind 全集）；批 4c：复用 ReadAloudViewModel.dispatch + ReadAloud 门面，状态取 readAloudSessionStore.state；bindCastVoice 复用 cast.role.bind canonical（bridge/CastRoleBinding.ets）；状态经 `readaloud.state` topic 上行；系统 TTS 无平台实现（既有缺口，走 HTTP TTS 源点检） |
| `readaloud.voice.list` | bookUrl?:string | ReadAloudVoice[]（enabled/available/excluded 三态） | a | ui/book/readaloud/cast/CastVoicePoolScreen.ets:45-53（ReadAloudVoiceDao.getVoices） |
| `readaloud.voice.save` | patch:object（含 id） | ReadAloudVoice | c | CastVoicePoolScreen.ets:97（dao 写） |
| `cast.role.list` | bookUrl:string | CastCharacter[] | a | ui/book/readaloud/cast/CastRoleListScreen.ets:60-70（CastCharacterDao.getByBook） |
| `cast.role.bind` | bookUrl:string, roleId:number, voiceId:string | object(bound) | c | ReadAloudRouteScreen.ets:512（BindCastVoice intent；写 cast 绑定） |
| `cast.regex.list` | 无 | RegexCastRule[]（含分组） | a | ui/book/readaloud/cast/RegexCastRuleScreen.ets:53/:73（AppModule.regexCastRules） |
| `cast.regex.save` | rule:object | RegexCastRule | c | RegexCastRuleScreen（RegexCastRuleDao 写面） |
| `cast.regex.delete` | id:number | object(removed) | c | RegexCastRuleScreen.ets:99（dao.delete） |
| `cast.recognize.run` | bookUrl:string, chapterIndex?:number | object(roles,bindings)（识别结果） | c | ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:24（feature/reader/core/cast/CastSyntaxStore） |
| `cast.syntax.check` | text:string（规则语法） | object(errors) | b | MultiRoleRecognitionScreen.ets:24（CastSyntaxStore + ValidationError） |
| `voiceEffect.list` | 无 | VoiceEffectPreset[] | a | ui/book/readaloud/cast/CastEffectBgmScreen.ets:50-56（VoiceEffectDao） |
| `voiceEffect.save` | patch:object | VoiceEffectPreset | c | CastEffectBgmScreen.ets:50-56（VoiceEffectDao 写面） |
| `bgmScene.list` | bookUrl?:string | BgmSceneMark[] | a | CastEffectBgmScreen.ets:51-56（BgmSceneDao） |
| `bgmScene.save` | patch:object | BgmSceneMark | c | CastEffectBgmScreen.ets:51-56（BgmSceneDao 写面） |
| `capsuleStyle.get` | 无 | CastCapsuleStyle | a | ui/book/readaloud/cast/CastCapsuleStyleScreen.ets:25-26（CastCapsuleStyleStore） |
| `capsuleStyle.set` | patch:object | CastCapsuleStyle | c | CastCapsuleStyleScreen.ets:25-26（Store 写面） |
| `cloudTts.list` | 无 | CloudTtsEngine[] | a | ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets:44/:67-69（AppModule.cloudTtsEngineRepository） |
| `cloudTts.save` | patch:object | CloudTtsEngine | c | CloudTtsEngineScreen.ets:83/:97（repo 写面） |
| `cloudTts.delete` | id:number | object(removed) | c | CloudTtsEngineScreen.ets:83/:97 |
| `multitts.inspect` | filePath:string | MultiTtsImportInspection（将导入源/未支持引擎/重复数） | b | ui/book/readaloud/multitts/MultiTtsImportScreen.ets:7/:23-24（MultiTtsVoicePackImporter.inspectFrom） |
| `multitts.import` | filePath:string（zip 路径/uri 或目录 uri） | object(inserted,skippedExisting,speakerCount,unsupported,unmappedVars)（即 MultiTtsImportReport；unsupported 行 {engineCode,name,type,reason}） | c | MultiTtsImportScreen.ets:8（importFrom → HttpTtsRepository.importWithCatalogs 唯一出口）；批 4b：finally release(filePath) 清 cacheDir/multitts-* 临时目录；doc 原 {imported,catalogs} 按实际报告字段校正 |
| `ttsCache.list` | bookUrl?:string | object(files,bytes) | c（预留） | ui/book/readaloud/cache/TtsCacheScreen.ets:25-26（只读 ReadAloudSettings；缓存面未移植，页内如实标注） |
| `audio.control` | action:string（init/refresh/togglePlay/play/pause/stop/prevChapter/nextChapter/selectChapter/seek/setSpeed/setPlayMode/setTimer/setOpenCredits/setCloseCredits/setAudioGain/cycleBgMode/setCoverRatio/sourceEdited）, bookUrl:string, params?:object（selectChapter→chapterIndex；seek→positionMs；setSpeed→speed；setTimer→minutes；setOpenCredits/setCloseCredits→seconds；setAudioGain→gainMb；setCoverRatio→coverRatio；init→inBookshelf?） | object(status,position,duration,bookUrl,chapterIndex,chapterTitle,playMode,speed,timerMinutes,isLoading,canPrevious,canNext) | c | AudioPlayScreen.ets:40-42（feature/audio/AudioPlayViewModel；PlayMode）；批 4c：bridge 单例 AudioPlayViewModel（AppModule.buildAudioPlayViewModel → audioPlayBookLookup.setBook + vm.ensureBook），动作走 onIntent；状态经 `audio.state` topic 上行；已知缺口：AudioPlay.durPlayUrl 无生产、AudioPlayService.handleProgress/setListener 无调用者（起播不出声、position/duration 恒 0，另卡） |
| `audio.playlist.get` | bookUrl:string | object(chapters,urls) | b | AudioPlayScreen.ets:41（AudioPlayViewModel 组装播放列表） |

### 缓存管理

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `cache.overview` | filter:object? | [{bookUrl,name,chapterCount,cacheBytes}] | b | ui/book/cache/manage/BookCacheManageScreen.ets:112/:132/:135（book.all + getChapterCount + bookCacheBytes 组合） |
| `cache.chapters` | bookUrl:string | BookChapterCacheInfo[] | a | BookCacheManageScreen.ets:180（bookCacheManageRepository.getChapterCacheInfo） |
| `cache.deleteChapters` | bookUrl:string, indexes:number[] | object(deleted) | c | BookCacheManageScreen.ets:228-229（上游 deleteChapterCache → BookHelp.delContent） |
| `cache.clearBook` | bookUrl:string | object(bytes) | c | BookCacheManageScreen.ets:87（ClearBookCacheUseCase(AppModule.bookCacheCleanupRepository)） |
| `cache.maintenance.run` | action:string（维护动作面） | object(result) | c | ui/book/cache/manage/CacheMaintenanceScreen.ets:33/:73（bookCacheMaintenanceRepository） |

### 书籍管理 / 导入 / 详情编辑

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `book.importLocal` | uris?:string[]（既有 picker URI/路径；省略或空 → ImportService 既有 picker 入口 importLocalBooks） | Book[]（9 字段行投影，同 shelf.listBooks） | c | ui/book/import/ImportBookScreen.ets:236-238（AppModule.importer.importGivenFiles → ImportService 流水线，与书架导入同一入口）；批 4b：uris 缺省走 AppModule.importer.importLocalBooks() |
| `book.importRemote` | server:object, options:object | 流式/Book[] | c | ui/book/import/RemoteBookScreen.ets（选中 server 后拉书；RemoteBookRepository 面） |
| `remoteServer.list` | 无 | Server[] | a | RemoteBookScreen.ets:67（remoteBookRepository.flowServers） |
| `remoteServer.save` | server:object | Server | c | RemoteBookScreen.ets:118（saveServer） |
| `remoteServer.delete` | server:object | object(removed) | c | RemoteBookScreen.ets:129（deleteServer） |
| `cache.enqueue` | bookUrl:string, chapterIndexes?:number[] | object(queued) | c（预留） | ui/book/manage/BookshelfManageController.ets:9（model/CacheBook：CacheBook/CacheQueueEntry；下载/排队面未移植，BookCacheManageScreen.ets 顶部提示条同口径） |
| `book.export` | bookUrl:string, format:string(txt/epub), uri?:string（缺省 → DocumentSave 保存框） | object(cancelled,uri,fileName,format,bytes) | c | ui/book/manage/BookshelfManageScreen.ets:4（help/config/settings/BookExportSettings）；批 4b：BookExportService.planExport/assembleTxt/assembleEpub + 保存（uri 优先/缺省 picker）；仅本地 txt/epub，在线/图片书 fail-closed；保存框取消 cancelled=true；不写 books 表 |

### 知识（人物/事件/大纲/知识点）

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `knowledge.list` | bookUrl:string, kind:string(knowledge/character/event), limit?:number | BookKnowledgeEntry[] / BookCharacterProfile[] / BookCharacterEvent[]（按 kind 投影） | a | ui/book/knowledge/KnowledgeDataSource.ets:1-8（BookKnowledgeRepository 五实体面） |
| `knowledge.save` | entry:object（含 kind） | object(saved) | c | KnowledgeDataSource.ets:1-8（repo 写面） |
| `knowledge.delete` | kind:string, id:string | object(removed) | c | KnowledgeDataSource.ets:1-8 |

### 阅读记录

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `record.overview` | range?:object | [{bookUrl,name,totalMs,lastRead}]（每本书一条） | b | ui/book/readRecord/ReadRecordDataSource.ets:16-23（readRecord/readRecordDetail/readRecordSession 三表 + books.getAll:139/:213/:230 组合） |
| `record.detail` | date:string | ReadRecordDetail[] | b | ReadRecordDataSource.ets:16-23（按日明细表） |
| `record.sessions` | date:string | ReadRecordSession[] | b | ReadRecordDataSource.ets:16-23（阅读时段表） |

### 规则族（替换/TXT-TOC/字典/高亮标签/分组）

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `replaceRule.list` | 无 | ReplaceRule[] | a | ui/main/routes/ReplaceRulesRouteScreen.ets:28（replaceRuleRepository.flowAll） |
| `replaceRule.get` | ruleId:number | ReplaceRule|null | a | ui/replace/edit/ReplaceEditScreen.ets:61（findById） |
| `replaceRule.save` | rule:object | ReplaceRule | c | ReplaceEditScreen.ets:103/:117/:119（getNextOrder → insert/update） |
| `replaceRule.delete` | ruleId:number | object(removed) | c | ReplaceEditScreen.ets:136；ReplaceRulesRouteScreen.ets:47 |
| `replaceRule.setEnabled` | id:number, enabled:boolean | ReplaceRule | c | ReplaceRulesRouteScreen.ets:37 |
| `txtTocRule.list` | 无 | TxtTocRule[] | a | ui/main/routes/TxtTocRuleRouteScreen.ets:46（flowAll） |
| `txtTocRule.save` | rule:object | TxtTocRule | c | TxtTocRuleRouteScreen.ets:91/:93；ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets:289-293 |
| `txtTocRule.delete` | ids:number[] | object(removed) | c | TxtTocRuleRouteScreen.ets:78（deleteByIds） |
| `txtTocRule.enable` | ids:number[], enable:boolean | object(updated) | c | TxtTocRuleRouteScreen.ets:66（enableByIds） |
| `toc.preview` | bookUrl:string, ruleId?:number | object(chapters:[{title,url}])（规则现算，不落库） | b | TxtTocRulePreviewScreen.ets:111/:122-126（book.getBook + txtTocRuleRepository.all/insert 默认规则 + 正文套规则） |
| `dictRule.list` | keyword?:string | DictRule[] | a | ui/dict/rule/DictRuleScreen.ets:55-56（getAll/flowSearch） |
| `dictRule.save` | rule:object | DictRule | c | DictRuleScreen.ets:71/:127/:131/:143-145（update/insert/replacePrimaryKey） |
| `dictRule.delete` | id:number | object(removed) | c | DictRuleScreen.ets:80 |
| `highlightRule.list` | 无 | HighlightTagRule[] | a | ui/highlightTagRule/HighlightTagRuleScreen.ets:132（flowAll） |
| `highlightRule.save` | rule:object | HighlightTagRule | c | HighlightTagRuleScreen.ets:264/:331-345（update/insert） |
| `highlightRule.delete` | id:number | object(removed) | c | HighlightTagRuleScreen.ets:378 |
| `highlightRule.enable` | ids:number[], enable:boolean | object(updated) | c | HighlightTagRuleScreen.ets:294/:296（enableByIds/disableByIds） |
| `highlightRule.moveOrder` | ids:number[]（新顺序） | object(moved) | c | HighlightTagRuleScreen.ets:403（moveOrder） |
| `bookGroup.countByGroup` | 无 | [{groupId,count}] | a | HighlightTagRuleScreen.ets:119（bookGroups.countByGroup） |
| `bookGroup.save` | group:object | BookGroup | c | HighlightTagRuleScreen.ets:201/:204/:208（insert/getByID/update） |
| `bookGroup.delete` | groupId:number | object(removed) | c | HighlightTagRuleScreen.ets:245 |

### 设置子页 / 备份

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `backup.export` | 无（**冻结为全量备份**，不提供 bookmarks/rules/config 三开关） | object(cancelled,uri,fileName,bytes,writtenFiles,skippedEmptyFiles,unsupportedFiles) | c | ui/main/routes/BackupRouteScreen.ets:52（BackupService.build/exportToFile；源数据 bookmarks.flowAll:48 + replaceRules.getAll:49）；批 4b：bytes 由落盘 uri 的 fileIo.stat 如实取；保存框取消 cancelled=true；BackupExporter.collect 恒读全量 |
| `backup.import` | 无（ArkTS 侧统一 picker 选 .json/.zip，按扩展名分派） | object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt)（统一 projection；format=zip/json，counts 九项整数计数含 readConfig 0/1；json 的 files/skipped/unsupportedFiles 为 []） | c | BackupRouteScreen.ets:71（readAndroidZip）/:130/:135（importFromFile + parse）；批 4b：BackupService.pickBackupFile 统一 picker → json: importFromFile+parse / zip: readAndroidZip；不复制第二套解析，坏文件/未知扩展名 fail-closed |
| `backup.restore` | payload:object（RestorePayload 形状：books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig + presentFiles:string[] 必填） | object(files,skipped,unsupported,books,bookmarks,markings,groups,bookSources,rssSources,replaceRules,txtTocRules,readConfigApplied,bookSourceResult)（RestoreResult 投影） | c | BackupRouteScreen.ets:83-98（help/storage/Restore.apply canonical 执行面，上游 Restore.kt:131-416）；批 4c：payload 经 RestoreDataParser 归一 → Restore.apply（事务）；presentFiles 缺键/坏类型 fail-closed；不调 ArkTS UI 刷新（readConfigApplied 交调用方） |
| `bookmark.list` | 无 | Bookmark[] | a | BackupRouteScreen.ets:48（bookmarks.flowAll） |

### 文件管理 / 调试接口 / 关于

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `file.browse` | path:string | FileEntry[]（名称/类型/大小） | c（预留） | ui/main/routes/FileManageRouteScreen.ets:1-7（fileIo + ListDataSource；上游 FileManageActivity 独立 Activity） |
| `debug.stats` | 无 | object(books,bookSources,rssSources,bookmarks,markings,durChapterCount) | b | ui/debug/DebugInterfaceScreen.ets:230-274（六处计数组合；book.flowAllBookShelfCount:230/bookSourceDao.allCount:236/rssSources.flowAll:242/bookmarks.flowAll:248/markings.getAll:254/chapters.getChapterCount:274） |
| `app.info` | 无 | object(versionName,versionCode) | a（可选） | ui/main/routes/AboutRouteScreen.ets:1（bundleManager；无库数据依赖，可由宿主直读，bus 化为可选） |

## 事件 topic 需求（ArkTS → Dart，EventChannel `legado/bus/events`）

帧形状（批 4a 扩展，向后兼容）：`{topic, seq, payload, done:boolean, error:string|null}`；bridge 原生 topic（`reader.progress` / `debug.event` / `search.progress` / `readaloud.state` / `audio.state`（批 4c）/ `ai.stream`（批 4d））恒带 done/error（缺省 false/null；两个 state topic 为持续状态推送，恒 done=false/error=null），旧 AppEventBus 帧可缺两字段，Dart `BusEvent` 默认 done=false/error=null。整 run 结束发帧级 done=true，失败时 error 填可读串（不替代 RPC err 信封）；多 run 用 payload.runId / sessionId 区分。

| topic | 触发 | payload 字段 | 深度 | 依据 |
|---|---|---|---|---|
| `reader.progress` | 已有（reader.progress.up 落库后） | bookUrl/chapterIndex/chapterPos/…/source | 已有 | bridge/methods/ReaderMethods.ets（READER_PROGRESS_TOPIC） |
| `debug.event` | debug.book.start 会话期间逐事件下行（批 4a 已落） | {sessionId, kind(DebugEventKind), payload:{message,timestamp,elapsedMillis}}；帧级 done/error 终帧（Error/Completed；stop 或被新 start 替换时桥补 Completed 终帧） | c | model/Debug.ets:34-68（DebugEventKind/DebugEvent）；BookSourceDebugScreen.ets:14-17/:117-126 |
| `search.progress` | search.book.run 逐源完成即推 + 整 run 终帧（批 4a 已落） | 逐源：{runId,keyword,page,sourceUrl,sourceName,processedSources,totalSources,done:true,error,books}；终帧：{runId,keyword,page,totalSources,processedSources,succeededSources,failedSources,error} + 帧级 done=true | c | ui/book/search/BookSearchModel.ets:15/:432-488（per-source Promise 每源 publish 一次）；bridge/methods/SearchMethods.ets |
| `ai.stream` | ai.chat.send 生成增量 + 整 run 终帧（批 4d 已落） | 增量帧（frame.done=false/error=null）：payload `{runId, conversationId, delta}`；delta `{kind:'text'|'reasoning'|'toolCall', text（text/reasoning）, toolCallId/toolName/argumentsDelta（toolCall）}`；终帧（frame.done=true）：payload `{runId, conversationId, partsJson, error}`（成功 partsJson=assistant partsJson、error=null；失败 partsJson=null、error 与 frame.error 同可读串）；bridge 不落库（Flutter 用 ai.message.save 落库，无 assistantMessageId）；多 run 用 payload.runId 区分 | c | ui/ai/AiChatRouteScreen.ets:46（AiGenerationPort 生成链）；bridge/methods/AiMethods.ets + bridge/BusSubscriptions.ets（AI_STREAM_TOPIC） |
| `readaloud.state` | 朗读会话状态/段落推进（批 4c 已落；readAloudSessionStore.subscribe 变化即推，帧 done=false/error=null） | {status, chapterIndex, chapterPosition, paragraphText, chapterTitle, chapterLength, timerMinutes, timerChapters, followReadAloudPosition} | c | ui/book/readaloud/ReadAloudRouteScreen.ets:79-81/:336-355（Intent→状态机）；bridge/BusStateEvents.ets + BusSubscriptions.READALOUD_STATE_TOPIC |
| `audio.state` | 听书播放状态/进度（批 4c 已落；单一 AudioPlayViewModel.subscribeState 变化即推，连续同值去重，帧 done=false/error=null） | {status, position, duration, bookUrl, chapterIndex, chapterTitle, playMode, speed, timerMinutes, isLoading, canPrevious, canNext} | c | ui/book/audio/AudioPlayScreen.ets:40-42（AudioPlayViewModel）；bridge/methods/ControlMethods.ets + BusSubscriptions.AUDIO_STATE_TOPIC；已知缺口：position/duration 恒 0（进度链未接） |
| `cache.progress` | 下载队列推进（预留） | bookUrl/done/total | c（预留） | ui/book/manage/BookshelfManageController.ets:9（CacheBook/CacheQueueEntry，下载面未移植） |

## 与现有 28 点的复用对照

| 现有点 | 被这些剩余屏复用 |
|---|---|
| `shelf.listBooks` | debug.stats、cache.overview、BookshelfManageScreen 列表面 |
| `shelf.getBook` | BookInfoEditScreen.ets:92、TxtTocRulePreviewScreen.ets:111、SearchContentScreen.ets:79（AppModule.book.getBook 同 DAO 槽位） |
| `shelf.updateBook` | BookInfoEditScreen.ets:257、TxtTocRulePreviewScreen.ets:264（book.update） |
| `shelf.removeBooks` | BookshelfManageScreen 批删（BookshelfManageController） |
| `shelf.groups.list` | HighlightTagRuleScreen.ets:111（bookGroupRepository.flowAll） |
| `shelf.addBook` | search.book.addShelf 的浅表场景（仅 name/author/bookUrl 时可复用；整实体入库仍需新点，见表） |
| `settings.read / settings.update` | ImportBookScreen.ets:82/:91 与 RemoteBookScreen.ets:69/:85（importBookSettings）、TtsCacheScreen.ets:25-26（ReadAloudSettings 经 settings.readAloud）、settings/read、settings/theme、settings/other 子页与 web 服务开关（AppConfigStore 实体泛化） |
| `settings.readAloud.get/update` | ReadAloudRouteScreen、TtsCacheScreen |
| `settings.manga.get/update` | 漫画档设置（ReaderShell manga 形态） |
| `reader.chapters.list` | SearchContentScreen.ets:81、cache.chapters 面（getChapterCount 配套点 reader.chapters.list 返回已含 count） |
| `reader.chapter.content` | toc.preview 的正文来源（processed 链既有 canonical） |
| `reader.progress.get` | 书架续读卡片（ContinueReadingCards）与 record 域起始读数 |
| `bus.subscribe / 事件通道` | 上表全部新 topic 的下行通道（单 EventSink + topic 复用机制既有） |

## 统计

- 需求方法总数：**116 条**（不含事件 topic 6 条新增/预留、不含复用行）。
- 依赖深度分布：**a = 37 条；b = 11 条；c = 68 条**。c 占多数的构成：全部持久化写（规则/配置/会话管理 CRUD）+ 流式网络（search/debug/explore/generation/下载）+ 文件与播放长会话；与任务书口径一致（写类一律 c）。
- 交付进度（截至 `origin/main` @`94b60ad`（merge 后），2027-01-02）：已交付 **110 条** = a 类 37 + b 类 11 + c 类 62（c 62 = 批 3a 22 + 批 3b 17 + 批 3c 9 + 批 4a 4 + 批 4b 6 + 批 4c 3 + 批 4d 1）；剩余 **c 类 6 条**（116 − 37 − 11 − 62 = 6 = `source.login` / `cast.recognize.run` / `ttsCache.list` / `book.importRemote` / `cache.enqueue` / `file.browse`）。本表深度列为 `b1970dd` 盘点原注（a = 37 / b = 11 / c = 68，含 `c（预留）` 4 条），交付分类按契约批次口径（PR #578/#584/#589/#602/#617/#625/#636/#571）列示，不改表内深度列。
- 复用判定：上表 **13 行复用映射**全部落在现有 28 点内，零新点；新增需求集中在「写路径 + 流式 + 域对象 CRUD」。

## 未验证项 / 口径备注

1. 交接口径「79 条 ROUTE_*」与实测 53 条不符；本表以 `git show origin/main` 现算为准，差额未在 origin/main 找到出处（未验证项，交契约统筹会话裁定）。
2. `source.login`、`file.browse`、`ttsCache.list`、`cache.enqueue` 四条为**预留契约**（承载屏或数据面未移植），进批次决策时建议单列、不与可立即实现的 a/b 混批。
3. `web/view`、`about/crashReport`、`debug/widget_gallery` 无新契约需求（纯参数直传/开发自检页）；`about` 的 app.info 为可选。
4. `web 服务`开关无独立路由，属 settings/other 子页内容，走 `settings.read/update` 实体泛化（未在 ArkTS 侧找到独立屏，未验证项已标注）。
5. 所有依据行号均实测自 `origin/main` 树（b1970dd）；`ui/rss/source/RssSourceModel.ets` 未逐行定位，仅引文件级出处。

[![](https://img.shields.io/badge/powered_by_dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)