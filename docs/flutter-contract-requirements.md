# Flutter 前端车道 · 剩余未迁屏 bus 契约需求全景表

- 基线：`origin/main` = `e1b5372`（2027-01-03，Merge PR #783；状态/统计读数基线）；方法清单盘点基线 `b1970dd3dda3ae5d0115d84f77b19765e4e516d2`（2026-12-25T23:50:30Z，Merge PR #568）；盘点日期 2026-12-27（Asia/Shanghai）
- 状态：**实测**（读数全部来自 `git show origin/main:<file>` 与 grep 现算；出处逐行标注；本盘点只读，未改 entry/**、flutter_module/**、scripts/**，未构建、未联网）
- 交付现状（截至 `origin/main` @`d680933`（#792/#795 merge 后），2027-01-03；#790 本批 +3、#793 本批 +2）：registry **144** 点（`gen-flutter-bus.mjs --check` OK registry=144 methods；#790 本批新增 `debug.rss.start` / `debug.rss.stop` / `debug.rss.reset` 3 点，复用 `debug.event`，无新 topic；#793 新增 `reader.highlightRules.list` / `reader.chapter.styles` 2 点，`reader.style.get/set` 扩 10 字段，无新 topic）——批 1a/1b/1c 的 a 类 37 条（PR #578/#584/#589，a16+15+6）+ 批 2 的 b 类 11 条（PR #602）+ 批 3a 的 c 类 22 条（PR #617）+ 批 3b 的 c 类 17 条（PR #625）+ 批 3c 的 c 类 9 条（PR #636）+ 批 4a 的 c 类 4 条与 2 个事件 topic（PR #653：`debug.book.start` / `search.book.run` / `searchContent.run` / `explore.books`；Refs #571）+ 批 4b 的 c 类 6 条（PR #667：`book.importLocal` / `book.export` / `multitts.import` / `backup.export` / `backup.import` / `search.book.addShelf`；Refs #571）+ 批 4c 的 c 类 3 条与 2 个事件 topic（PR #692：`readaloud.control` / `audio.control` / `backup.restore` + `readaloud.state` / `audio.state`；Refs #571）+ 批 4d 的 c 类 1 条与 1 个事件 topic（PR #700：`ai.chat.send` + `ai.stream`；Refs #571）已落；已交付合计 **110** 条 = a 37 + b 11 + c 62（c 62 = 批 3a 22 + 批 3b 17 + 批 3c 9 + 批 4a 4 + 批 4b 6 + 批 4c 3 + 批 4d 1）；需求表共 116 方法（a 37 + b 11 + c 68），剩余 **c 类 6 条**（116 − 37 − 11 − 62 = 6 = `source.login` / `cast.recognize.run` / `ttsCache.list` / `book.importRemote` / `cache.enqueue` / `file.browse`）；逐条对 registry 144 与需求表 116 方法交叉核对：110 命中 / 6 未命中（registry 另含 34 条表外方法，含 #790 新增 `debug.rss.*` 3 点、#793 新增 `reader.highlightRules.list` / `reader.chapter.styles` 2 点）；未落地项（剩余 c 类 + a 类投影扩展 + 表漏方法）见 issue #599。
- 批 5 冻结（2027-01-02，本批只写文档、不注册/不实现）：预留契约 `source.login` / `file.browse` / `ttsCache.list` / `cache.enqueue` 与预留事件 `cache.progress` 已冻结签名（见「批 5 预留契约冻结签名」节），registry 仍 **139**（`gen-flutter-bus.mjs --check` OK registry=139 methods），四条方法与事件均未进注册表/未实现。
- Flutter 屏落地备注（`origin/main` @`e1b5372`，2027-01-03）：PR #702 朗读主屏 `/book/readaloud`（消费 `readaloud.control` / `readaloud.capability` / `readaloud.voice.list` / `cast.role.list` / `settings.readAloud.get` / `settings.readAloud.update` + `readaloud.state` 事件；均在 registry 139 内，不新增点）；PR #714 书源编辑屏 `/source/book/edit`（消费 `source.get` / `source.save` / `source.delete` / `source.import`；均在 registry 139 内，不新增点）；PR #717 AI 助手屏 `/ai/chat`（消费 `ai.conversation.list/get/create/rename/delete` / `ai.message.list/save` / `ai.branch.count/select` / `ai.profile.providers/models` / `ai.model.default` / `ai.reasoning.set` + 批 4d `ai.chat.send` 与 `ai.stream` 事件；均在 registry 139 内，不新增点）；PR #721 书籍信息编辑屏 `/book/info/edit`（消费 `shelf.getBook` / `shelf.updateBook`）与书架管理屏 `/book/manage`（消费 `shelf.listBooks` / `shelf.groups.list` / `shelf.groups.assign` / `shelf.removeBooks` / `bookGroup.countByGroup` / `settings.read` + `notifyMain` / `sourceChanged` 事件；均在 registry 139 内，不新增点）；PR #700 批 4d `ai.chat.send` + `ai.stream` 已按 registry 计交付；PR #729 评审跟进清理批 3（backup_page / book_source_edit_page / pending_page 注释与提示文案修正、pending_page 增 3 项禁用说明；无新增页面/路由，registry 139 不变）；PR #723 文档登记批 3（`docs/facts/reuse-index.json` 新增 5 个 Flutter 屏族 `flutterAiChatPage` / `flutterBookInfoEditPage` / `flutterBookManagePage` / `flutterBookSourceEditPage` / `flutterReadaloudPage`，需求表刷新；无新增页面/路由）；PR #779 评审跟进清理批 3b（`/cache` 别名路由 → `BookManagePage`：`MainNavKey.ets:41` ROUTE_CACHE='cache' 计入已迁、无 push 参数 → 缺省 groupId=-1，与 `ROUTE_BOOK_MANAGE` 同挂 `BookshelfManageRouteScreen`，对应 `MainNavGraph.ets:396-402`；`book_manage_page.dart` 分组切换改经 `_switchGroup` 重读 `shelf.listBooks`（对应 ArkTS `changeGroup → observeBooks`）；`book_info_edit_page.dart` 头注改符号引用；无新增页面文件）；PR #780 修复替换规则列表新增/行点击不跳转（#646，`replace_rules_page.dart` 的 `pushNamed<bool>` cast 修复；无新增页面文件）；PR #786 文档同步（#599：`docs/flutter-contract-requirements.md` 已迁/未迁口径同步至 42/11（含 `/cache` 路由）；仅文档，无新增页面/路由）；PR #781 消费收口（#733：`book_page.dart` / `global_search_page.dart` / `readaloud_page.dart` / `reader_page.dart` / `shelf_page.dart` 改动（听书入口/陈旧文案/朗读 idle 定时兜底）；无新增页面/路由）；PR #783 修复阅读屏分页 root-isolate（#608：`reader_page.dart` 的 TextPainter 移出 isolate，无新增页面/路由）。
- 路由全集口径：`entry/src/main/ets/ui/main/MainNavKey.ets` 的 `ROUTE_*` 常量**实测 53 条**（`grep -c "export const ROUTE_"` = 53，常量位于 :13-:298）。交接口径「79 条」与实测不符、差额 26 条无出处可引，**以实测 53 为准**。
- 已迁屏（Flutter 已承载，本次不盘点）：按 merge 后 `flutter_module/lib/main.dart` routes 表对 `MainNavKey.ets` 53 条实测复核（merge 后实读 `origin/main` @`e1b5372`，2027-01-03）= **已迁 42 / 未迁 11**（53 − 42）；已迁 42 条 = `main`（`/`→书架）、`settings`（`/settings`）、`settings/read`、`settings/theme`、`settings/other`、`book/info`（`/book` 详情）、`book/read`（Flutter 仅文本 `/reader`）、`read_record`（`/read_record`，#611 新增）、`about`（`/about`）、`about/crashReport`（`/about/crashReport`）、`debug/widget_gallery`（`/debug/widget_gallery`）、`rss/subscription`（`/rss/subscription`，ROUTE_RULE_SUB）、`replace/rules`（`/replace/rules`）、`replace/edit`（`/replace/edit`）、`txt/toc/rule`（`/txt/toc/rule`）、`txt/toc/rule/preview`（`/txt/toc/rule/preview`）、`dict/rule`（`/dict/rule`）、`highlight/tag/rule`（`/highlight/tag/rule`）、`book/readaloud/cast/roles`（`/book/readaloud/cast/roles`）、`book/readaloud/cast/voices`（`/book/readaloud/cast/voices`）、`book/readaloud/cast/regex`（`/book/readaloud/cast/regex`）、`book/readaloud/cast/effects`（`/book/readaloud/cast/effects`）、`book/readaloud/cast/capsule_style`（`/book/readaloud/cast/capsule_style`，#643 新增）、`book/readaloud/cloudtts`（`/book/readaloud/cloudtts`）、`book/cache/manage`（`/book/cache/manage`）、`book/cache/maintenance`（`/book/cache/maintenance`）、`import/remote`（`/import/remote`，#647 新增）、`book/knowledge`（`/book/knowledge`，#654 新增）、`book/searchContent`（`/book/searchContent`，#659 新增）、`search`（`/search`，#666 新增）、`explore/show`（`/explore/show`，ROUTE_EXPLORE_SHOW，#660 新增）、`source/book/debug`（`/source/book/debug`，ROUTE_BOOK_SOURCE_DEBUG，#673 新增）、`settings/backup`（`/settings/backup`，ROUTE_SETTINGS_BACKUP，#689 新增）、`import/local`（`/import/local`，ROUTE_IMPORT_LOCAL，#691 新增）、`book/readaloud/multitts/import`（`/book/readaloud/multitts/import`，ROUTE_MULTITTS_IMPORT，#695 新增）、`book/audio/play`（`/book/audio/play`，ROUTE_AUDIO_PLAY，#699 新增）、`book/readaloud`（`/book/readaloud`，ROUTE_READ_ALOUD，#702 新增）、`source/book/edit`（`/source/book/edit`，ROUTE_BOOK_SOURCE_EDIT，#714 新增）、`book/info/edit`（`/book/info/edit`，ROUTE_BOOK_INFO_EDIT，#721 新增）、`book/manage`（`/book/manage`，ROUTE_BOOK_MANAGE，#721 新增）、`cache`（`/cache` 别名路由 → `BookManagePage`，ROUTE_CACHE，#779 新增）、`ai/chat`（`/ai/chat`，ROUTE_AI_CHAT，#717 新增）；`/pending` 是清单承载页不是 MainNavKey 路由。计数口径：逐条比对 `main.dart` routes 表 43 个命名路由键与 `MainNavKey.ets` 53 条 `ROUTE_*` 值（`main`→`/`、`book/info`→`/book`、`book/read`→`/reader` 三条按既有口径映射；`/pending` 不计，实计 42 个键），命中 42 条。`pending_page.dart` 现有 6 条迁移中清单项（覆盖 7 条路由：`source/book/edit`、`source/rss/manage`、`source/rss/edit`、`rss/source/debug`、`book/read/manga`、`book/read/video`、`web/view`）：`source/book/edit` 条目（:22-25）自注编辑页已迁 Flutter `/source/book/edit`（#714；消费 `source.get`/`source.save`/`source.delete`/`source.import`，仅契约投影字段；规则字段 66 项 + 3 开关与发现页书源管理仍走 ArkTS；自动补全/复制书源/粘贴书源 3 项禁用：ArkTS 已实现，Flutter 因仅 7 字段投影 / 整源 JSON 无契约无法接），`ai/chat` 已随 #717 迁出清单；其余 6 条路由（`source/rss/manage`、`source/rss/edit`、`rss/source/debug`、`book/read/manga`、`book/read/video`、`web/view`）仍属未迁（`book/read/manga`、`book/read/video` 见 :29-30）；盘点基线 `b1970dd` 口径为已迁 4 / 未迁 49（53 − 4），`87bce1d` 口径为已迁 10 / 未迁 43（无 `read_record`），`ad75248` 口径为已迁 11 / 未迁 42，`6e8671d` 口径为已迁 25 / 未迁 28（未含 `book/readaloud/cast/capsule_style`、`import/remote`），`453acc1` 口径为已迁 30 / 未迁 23（含 `book/knowledge`、`book/searchContent`、`search`），`8899ecb` 口径为已迁 35 / 未迁 18（含 `explore/show`、`source/book/debug`、`settings/backup`、`import/local`、`book/readaloud/multitts/import`），`b565955` 口径为已迁 36 / 未迁 17（含 `book/audio/play`），`17e415b` 口径为已迁 38 / 未迁 15（含 `book/readaloud`、`source/book/edit`），`3ff0fd6` 口径为已迁 41 / 未迁 12（含 `ai/chat`、`book/info/edit`、`book/manage`），`80bbe84` 口径为已迁 41 / 未迁 12（同 3ff0fd6；main 新增 55 族均为逻辑/帮助批，无新增 Flutter 路由），`4f29948` 口径为已迁 41 / 未迁 12（同 80bbe84；main 仅 #777 gate COPY_SKIP 与 #778 ExportBookService 修复，无新增 Flutter 路由；reuse-index 205 族 + 本分支 5 个 Flutter 屏族 = 210 族），`6af5471` 口径为已迁 41 / 未迁 12（同 4f29948；main 含 PR #729 评审跟进清理——backup_page/book_source_edit_page/pending_page 注释与提示文案修正、pending_page 增 3 项禁用说明，无新增 Flutter 路由；reuse-index 仍 205 族 + 本分支 5 个 Flutter 屏族 = 210 族），`ff39ce1` 口径为已迁 42 / 未迁 11（#779 评审跟进清理批 3b：`main.dart` 增 `/cache` 别名路由（ROUTE_CACHE='cache'，MainNavKey.ets:41）→ BookManagePage，已迁 +1；`book_manage_page.dart` 分组切换 `_switchGroup` 重读 `shelf.listBooks`、`book_info_edit_page.dart` 头注符号引用；无新增页面文件；reuse-index 210 族（#723 的 5 个 Flutter 屏族已在 main）），`bc420c0` 口径为已迁 42 / 未迁 11（同 ff39ce1；main 含 PR #780 修复替换规则列表新增/行点击不跳转（#646，`replace_rules_page.dart` pushNamed<bool> cast），无新增 Flutter 路由；reuse-index 仍 210 族），`690ffd4` 口径为已迁 42 / 未迁 11（PR #786 文档同步 `docs/flutter-contract-requirements.md` 至 42/11（#599，含 `cache` `/cache`），仅文档，无新增 Flutter 路由；reuse-index 仍 210 族），`0bdd238` 口径为已迁 42 / 未迁 11（同 690ffd4；PR #781 消费收口（#733）改 book_page / global_search_page / readaloud_page / reader_page / shelf_page，无新增页面文件、无新增 Flutter 路由；reuse-index 仍 210 族），`e1b5372` 口径为已迁 42 / 未迁 11（同 0bdd238；PR #783 修复阅读屏分页 root-isolate（#608，`reader_page.dart` TextPainter 移出 isolate），无新增页面文件、无新增 Flutter 路由；reuse-index 仍 210 族）。下表仍按 `b1970dd` 47 条盘点面列示（未含 manga/video 两条）。
- 现有 bus 面（盘点基线 `b1970dd`）：**28 点** = bus 4 + app 1 + shelf 8 + settings 10 + reader 5（#793 后 reader 7 点，表外；`entry/src/main/ets/bridge/methods/*.ets`，与 `scripts/gen-flutter-bus.mjs` 解析的注册表同一数组）；当前 registry 144 见上「交付现状」。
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

剩余路由 11 条（按最新 main 口径，`origin/main` @`e1b5372`；下表为 `b1970dd` 盘点面 47 条，其中 38 条已迁：`settings/read`、`settings/theme`、`settings/other`、`read_record`、`replace/rules`、`replace/edit`、`txt/toc/rule`、`txt/toc/rule/preview`、`dict/rule`、`highlight/tag/rule`、`rss/subscription`、`about`、`about/crashReport`、`debug/widget_gallery`、`book/readaloud/cast/roles`、`book/readaloud/cast/voices`、`book/readaloud/cast/regex`、`book/readaloud/cast/effects`、`book/readaloud/cast/capsule_style`、`book/readaloud/cloudtts`、`book/cache/manage`、`book/cache/maintenance`、`import/remote`、`book/knowledge`、`book/searchContent`、`search`、`explore/show`、`source/book/debug`、`settings/backup`、`import/local`、`book/readaloud/multitts/import`、`book/audio/play`、`book/readaloud`、`source/book/edit`、`ai/chat`、`book/info/edit`、`book/manage`、`cache`；另 2 条 `book/read/manga`、`book/read/video` 未迁未列；表外 6 条中 4 条已迁：`main`、`settings`、`book/info`、`book/read`）、归并 17 个功能域。以下逐域列契约方法需求。

### 书源管理/编辑/调试

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `source.list` | filter:object?（enabled 分组过滤） | BookSource[]（**#788 全投影**：实体 33 字段键名照 `BookSource.ets`/`BookSource.kt` + 兼容别名 `sourceUrl`/`name`/`group`/`type`（同 `bookSourceUrl`/`bookSourceName`/`bookSourceGroup`/`bookSourceType`，共 37 键）；规则子对象 `ruleExplore`/`ruleSearch`/`ruleBookInfo`/`ruleToc`/`ruleContent`/`ruleReview` 缺失为 `null`，存在时全字段（11/11/13/10/11/10）） | a | AppModule.bookSourceDao（ui/debug/DebugInterfaceScreen.ets:236 allCount；ui/book/source/debug/BookSourceDebugScreen.ets:77 getBookSource 同 DAO 面）；投影实现 SourceMethods.ets#sourceRow |
| `source.get` | sourceUrl:string | BookSource|null（行投影同 `source.list`） | a | BookSourceDebugScreen.ets:77/:122；BookSourceEditModel.ets:143-160（load 面） |
| `source.save` | patch:object（含 sourceUrl） | object(sourceUrl,saved) | c | BookSourceEditModel.ets:143-160（校验→补 lastUpdateTime→改 URL 删旧行→upsert） |
| `source.delete` | sourceUrl:string | object(removed) | c | BookSourceEditModel.ets:160（repo.delete） |
| `source.import` | text:string（书源 JSON） | object(added,updated) | c | ui/debug/DebugInterfaceScreen.ets:23（service/BookSourceImport） |
| `source.login` | action:string, params?:object（批 5 冻结：12 值状态机，见「批 5 预留契约冻结签名」§1） | object(loading,title,mode,rows,values,webUrl,headers,webProgress,checkingCookie,activeSheet,loginHeader,effects) | c（预留） | 上游 ui/login/SourceLoginViewModel.kt + SourceLoginContract.kt（冻结见 §1）；本端 MainNavGraph.ets:729-736/:745-746 占位、ui/login/** 与 BaseSource 登录方法全缺，见 §1 |
| `debug.book.start` | sourceUrl:string, key:string, type?:string(absUrl/::/++/--，缺省=搜索) | object(sessionId)（RPC 快返；事件走 `debug.event`，初始快照补发，Error/Completed/stop 补终帧） | c | BookSourceDebugScreen.ets:14-17/:86/:117-126（Debug.startDebugBook 前缀分派 + session.subscribe + 初始事件快照）；model/Debug.ets:129 |
| `debug.book.stop` | sessionId:string | object(stopped) | b | BookSourceDebugScreen.ets:17（session.cancel = Debug.cancelSession） |
| `debug.book.reset` | 无 | object(cleared) | b | BookSourceDebugScreen.ets:18（清条目 + Debug.reset） |
| `debug.rss.start` | sourceUrl:string, key?:string（key 缺省/空白=列表页整页解析；非空=按 key 解析，分派交给 Debug） | object(sessionId)（RPC 快返；事件走 `debug.event`，初始快照补发，Error/Completed/stop/被替换补终帧） | c | RssSourceDebugScreen.ets:99-155（Debug.startDebugRss / startDebugRssWithKey + session.subscribe + 初始事件快照）；model/Debug.ets:312/:321；DebugMethods.ets（`debug.rss.start`） |
| `debug.rss.stop` | sessionId:string | object(stopped) | b | RssSourceDebugScreen.ets:177-191（session.cancel = Debug.cancelSession） |
| `debug.rss.reset` | 无 | object(cleared) | b | RssSourceDebugScreen.ets:193-197（清条目 + Debug.reset；桥覆盖缓冲半边） |

### RSS 源 / 订阅 / 发现文章

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `rssSource.list` | filter:object? | RssSource[]（**#788 全投影**：实体 45 字段键名照 `RssSource.ets`/`RssSource.kt` + 兼容别名 `name`/`group`（同 `sourceName`/`sourceGroup`；`sourceUrl`/`enabled` 与实体同名），共 47 键） | a | ui/rss/source/RssSourceModel.ets（dao.flowAll / flowGroupsUnProcessed）；投影实现 RssMethods.ets#rssSourceRow |
| `rssSource.get` | sourceUrl:string | RssSource|null（行投影同 `rssSource.list`） | a | ui/rss/source/debug/RssSourceDebugScreen.ets:69/:83；ui/rss/source/edit/RssSourceEditView.ets:100 |
| `rssSource.save` | patch:object | object(sourceUrl,saved) | c | RssSourceEditView.ets:213-217（getByKey 判重 → insert/update） |
| `rssSource.delete` | sourceUrl:string | object(removed) | c | RssSourceEditView.ets:249（deleteByUrl） |
| `rssSource.import` | text:string（订阅源 JSON） | object(count) | c | ui/rss/source/RssSourceImport.ets:6（parseImportSources/rssSourcesToJson） |
| `rssRuleSub.list` | 无 | RuleSub[] | a | ui/rss/subscription/RuleSubScreen.ets:79（ruleSubscriptionRepository.all） |
| `rssRuleSub.save` | rule:object | RuleSub | c | RuleSubScreen.ets:167/:169/:227/:249（update/insert） |
| `rssRuleSub.delete` | id:number | object(removed) | c | RuleSubScreen.ets:190/:206 |
| `rss.article.listByOrigin` | origin:string, sort?:string | RssArticle[]（**#788 全投影**：实体 14 字段键名照 `RssArticle.ets`/`BaseRssArticle.ets`，含补入的 `content`/`type`/`variable`/`durPos`） | a | ui/main/search/GlobalSearchScreen.ets:265（RssModule.articles.flowByOriginSort）；投影实现 RssMethods.ets#rssArticleRow |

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
| `ttsCache.list` | limit?:int, cursor?:string（批 5 冻结；原表 bookUrl?:string 无上游依据已删，见 §3） | object(items:TtsCacheFile[],total,nextCursor,totalSizeBytes)（TtsCacheFile={name,text,sizeBytes,lastModified}） | c（预留） | 上游 ui/book/readaloud/cache/TtsCacheViewModel.kt:28-35/:80-114/:145-163；本端 TtsCacheScreen.ets:16-20/:92-93 标不可用、known-deviations.md:192，见 §3 |
| `audio.control` | action:string（init/refresh/togglePlay/play/pause/stop/prevChapter/nextChapter/selectChapter/seek/setSpeed/setPlayMode/setTimer/setOpenCredits/setCloseCredits/setAudioGain/cycleBgMode/setCoverRatio/sourceEdited）, bookUrl:string, params?:object（selectChapter→chapterIndex；seek→positionMs；setSpeed→speed；setTimer→minutes；setOpenCredits/setCloseCredits→seconds；setAudioGain→gainMb；setCoverRatio→coverRatio；init→inBookshelf?） | object(status,position,duration,bookUrl,chapterIndex,chapterTitle,playMode,speed,timerMinutes,isLoading,canPrevious,canNext) | c | AudioPlayScreen.ets:40-42（feature/audio/AudioPlayViewModel；PlayMode）；批 4c：bridge 单例 AudioPlayViewModel（AppModule.buildAudioPlayViewModel → audioPlayBookLookup.setBook + vm.ensureBook），动作走 onIntent；状态经 `audio.state` topic 上行；已知缺口：AudioPlay.durPlayUrl 无生产、AudioPlayService.handleProgress/setListener 无调用者（起播不出声、position/duration 恒 0，另卡） |
| `audio.playlist.get` | bookUrl:string | object(chapters,urls) | b | AudioPlayScreen.ets:41（AudioPlayViewModel 组装播放列表） |

### 缓存管理

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `cache.overview` | filter:object?{searchKey?,bookUrl?}, limit?,cursor? | object(items:object(bookUrl,name,author,chapterCount,cachedCount,cachedFileCount,cacheBytes)[],total,nextCursor) | b | ui/book/cache/manage/BookCacheManageScreen.ets:112/:132-135（book.all + getChapterCount + countCachedChapters + `.nb` 文件数 + bookCacheBytes 组合）；上游 `BookCacheManageViewModel.kt:439-481`（`author` `:465`、`cachedCount` `:467`、`cachedFileCount` `:468`）；#785-b 投影扩展（issue #789，Flutter `cache_manage_page.dart:30,768` 记缺字段） |
| `cache.chapters` | bookUrl:string, limit?,cursor? | object(items:object(url,title,isVolume,index,cached,bytes)[],total,nextCursor) | a | BookCacheManageScreen.ets:180-192（bookCacheManageRepository.getChapterCacheInfo + `maintenance.isChapterContentCached`/`bookCacheBytes` 派生）；上游 `BookChapterCacheInfo.kt:3-8` 四字段 + `BookCacheManageViewModel.kt:491-515`（buildChapterItems：卷恒已缓存），#785-b 投影扩展（issue #789）：`cached` = `info.isVolume || isChapterContentCached(book, chapter)`、`bytes` = `chapterCacheBytes(book, chapter)`（本端平台补充，单章已缓存正文文件字节；卷/未缓存为 0；Flutter `cache_manage_page.dart:32,768` 记缺标记/大小） |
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
| `cache.enqueue` | bookUrl:string, chapterIndexes?:number[]（批 5 冻结；缺省=整本，见 §4） | object(bookUrl,queued) | c（预留） | 上游 domain/usecase/CacheBookChaptersUseCase.kt:12-35 + data/repository/CacheBookDownloadRepository.kt:25-41 + model/CacheBook.kt:304-338；本端 CacheBook.ets:93-103/:167-195 仅区间、CacheBookDownloadRepository.ets:46-49 startByIndices TODO，见 §4 |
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
| `backup.import` | 无（ArkTS 侧统一 picker 选 .json/.zip，按扩展名分派） | object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt,restorePayload)（统一 projection；format=zip/json，counts 九项整数计数含 readConfig 0/1；json 的 files/skipped/unsupportedFiles 为 []；#804 新增向后兼容字段 restorePayload：RestorePayload 形状 books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig + presentFiles:string[]，取消时 null，zip 的 presentFiles=实际解析成功的包内条目 `files`，json 的 presentFiles=bookmark.json/replaceRule.json/readConfig.json，可直接作 backup.restore 的 payload） | c | BackupRouteScreen.ets:71（readAndroidZip）/:130/:135（importFromFile + parse）；批 4b：BackupService.pickBackupFile 统一 picker → json: importFromFile+parse / zip: readAndroidZip；不复制第二套解析，坏文件/未知扩展名 fail-closed；#804：restorePayload 为加法字段（既有字段/语义不变），实体经 JSON 往返转 BusMap/数组（不手写第二份字段表），registry 142 不变（未新增/改名方法、returns 串不变，`gen-flutter-bus --check` 通过） |
| `backup.restore` | payload:object（RestorePayload 形状：books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig + presentFiles:string[] 必填；可直接用 backup.import 回传的 restorePayload） | object(files,skipped,unsupported,books,bookmarks,markings,groups,bookSources,rssSources,replaceRules,txtTocRules,readConfigApplied,bookSourceResult)（RestoreResult 投影） | c | BackupRouteScreen.ets:83-98（help/storage/Restore.apply canonical 执行面，上游 Restore.kt:131-416）；批 4c：payload 经 RestoreDataParser 归一 → Restore.apply（事务）；presentFiles 缺键/坏类型 fail-closed；不调 ArkTS UI 刷新（readConfigApplied 交调用方）；#804：接收 backup.import 回传的归一 RestorePayload，restore 自身校验/落库语义不变 |
| `bookmark.list` | 无 | Bookmark[] | a | BackupRouteScreen.ets:48（bookmarks.flowAll） |

### 文件管理 / 调试接口 / 关于

| 方法 | 参数 | 返回 | 深度 | 依据（origin/main 文件:行） |
|---|---|---|---|---|
| `file.browse` | path?:string, limit?:int, cursor?:string（批 5 冻结；缺省/空串=默认根 filesDir，见 §2） | object(items:FileEntry[],total,nextCursor)（FileEntry={name,path,isDir,size}） | c（预留） | 上游 ui/file/FileManageViewModel.kt:11/:17-40 + FileManageActivity.kt:47-52/:158-198；本端 FileManageRouteScreen.ets:12-24/:63/:119-169（逻辑内嵌 UI、根 filesDir），见 §2 |
| `debug.stats` | 无 | object(books,bookSources,rssSources,bookmarks,markings,durChapterCount) | b | ui/debug/DebugInterfaceScreen.ets:230-274（六处计数组合；book.flowAllBookShelfCount:230/bookSourceDao.allCount:236/rssSources.flowAll:242/bookmarks.flowAll:248/markings.getAll:254/chapters.getChapterCount:274） |
| `app.info` | 无 | object(versionName,versionCode,bundleName) | a（可选） | ui/main/routes/AboutRouteScreen.ets:1/:56-67（bundleManager；无库数据依赖，可由宿主直读，bus 化为可选）；#785-b（issue #789）补 `bundleName` = `bundleInfo.name`（SDK `bundleManager/BundleInfo.d.ts:35-45`：`name` 即 app.json5 的 bundleName；同 AboutRouteScreen.ets:61）；Flutter `about_page.dart:13-14`（不硬编码包名） |

## 事件 topic 需求（ArkTS → Dart，EventChannel `legado/bus/events`）

帧形状（批 4a 扩展，向后兼容）：`{topic, seq, payload, done:boolean, error:string|null}`；bridge 原生 topic（`reader.progress` / `debug.event` / `search.progress` / `readaloud.state` / `audio.state`（批 4c）/ `ai.stream`（批 4d））恒带 done/error（缺省 false/null；两个 state topic 为持续状态推送，恒 done=false/error=null），旧 AppEventBus 帧可缺两字段，Dart `BusEvent` 默认 done=false/error=null。整 run 结束发帧级 done=true，失败时 error 填可读串（不替代 RPC err 信封）；多 run 用 payload.runId / sessionId 区分。

| topic | 触发 | payload 字段 | 深度 | 依据 |
|---|---|---|---|---|
| `reader.progress` | 已有（reader.progress.up 落库后） | bookUrl/chapterIndex/chapterPos/…/source | 已有 | bridge/methods/ReaderMethods.ets（READER_PROGRESS_TOPIC） |
| `debug.event` | debug.book.start / debug.rss.start 会话期间逐事件下行（批 4a 已落；#790 起 RSS 调试复用同一 topic，不新增 topic、不新增会话类型字段——`Debug` 全局单活跃会话，Flutter 按 start 回包的 `sessionId` 过滤） | {sessionId, kind(DebugEventKind), payload:{message,timestamp,elapsedMillis}}；帧级 done/error 终帧（Error/Completed；stop 或被新 start 替换时桥补 Completed 终帧） | c | model/Debug.ets:34-68（DebugEventKind/DebugEvent）；BookSourceDebugScreen.ets:14-17/:117-126；RssSourceDebugScreen.ets:91-97/:165-175 |
| `search.progress` | search.book.run 逐源完成即推 + 整 run 终帧（批 4a 已落） | 逐源：{runId,keyword,page,sourceUrl,sourceName,processedSources,totalSources,done:true,error,books}；终帧：{runId,keyword,page,totalSources,processedSources,succeededSources,failedSources,error} + 帧级 done=true | c | ui/book/search/BookSearchModel.ets:15/:432-488（per-source Promise 每源 publish 一次）；bridge/methods/SearchMethods.ets |
| `ai.stream` | ai.chat.send 生成增量 + 整 run 终帧（批 4d 已落） | 增量帧（frame.done=false/error=null）：payload `{runId, conversationId, delta}`；delta `{kind:'text'|'reasoning'|'toolCall', text（text/reasoning）, toolCallId/toolName/argumentsDelta（toolCall）}`；终帧（frame.done=true）：payload `{runId, conversationId, partsJson, error}`（成功 partsJson=assistant partsJson、error=null；失败 partsJson=null、error 与 frame.error 同可读串）；bridge 不落库（Flutter 用 ai.message.save 落库，无 assistantMessageId）；多 run 用 payload.runId 区分 | c | ui/ai/AiChatRouteScreen.ets:46（AiGenerationPort 生成链）；bridge/methods/AiMethods.ets + bridge/BusSubscriptions.ets（AI_STREAM_TOPIC） |
| `readaloud.state` | 朗读会话状态/段落推进（批 4c 已落；readAloudSessionStore.subscribe 变化即推，帧 done=false/error=null） | {status, chapterIndex, chapterPosition, paragraphText, chapterTitle, chapterLength, timerMinutes, timerChapters, followReadAloudPosition} | c | ui/book/readaloud/ReadAloudRouteScreen.ets:79-81/:336-355（Intent→状态机）；bridge/BusStateEvents.ets + BusSubscriptions.READALOUD_STATE_TOPIC |
| `audio.state` | 听书播放状态/进度（批 4c 已落；单一 AudioPlayViewModel.subscribeState 变化即推，连续同值去重，帧 done=false/error=null） | {status, position, duration, bookUrl, chapterIndex, chapterTitle, playMode, speed, timerMinutes, isLoading, canPrevious, canNext} | c | ui/book/audio/AudioPlayScreen.ets:40-42（AudioPlayViewModel）；bridge/methods/ControlMethods.ets + BusSubscriptions.AUDIO_STATE_TOPIC；已知缺口：position/duration 恒 0（进度链未接） |
| `cache.progress` | 下载队列状态（预留；批 5 冻结见 §5；发布=入队/章节开始·成功·失败/remove·stop，帧 done=false/error=null） | {bookUrl,done,failed,running,waiting,total,finished,failureMessage}（按书全量快照；total=done+failed+running+waiting） | c（预留） | 上游 model/CacheBook.kt:161-181（downloadStateFlow/cacheSuccessFlow/queueChangedFlow）+ model/cache/CacheDownloadModels.kt:54-63（CacheBookDownloadState）；本端 CacheBook.ets:123-125 单回调被 BookshelfManageController.ets:743-762 占用，见 §5 |

## 批 5 预留契约冻结签名（4 方法 + 1 事件；仅冻结，不注册/不实现）

- 冻结基线：`origin/main` = `b565955`（PR #700 批 4d 合并后，2027-01-02）；`node scripts/gen-flutter-bus.mjs --check` 实测 **registry=139 methods**。本批只写本文件：不改 `bridge/**`、`flutter_module/**`、`cases/**`、`scripts/**`，不写 handler、不进注册表、不生成 Dart typed client；事件 `cache.progress` 同样不进 `BUS_TOPICS` / `isBridgeNativeTopic` / Dart `kBusTopics`。冻结后 `--check` 仍为 139。
- 相邻既有注册点（139 条内已有，不重复新增）：`cache.overview` / `cache.chapters` / `cache.deleteChapters` / `cache.clearBook` / `cache.maintenance.run`（`bridge/methods/CacheMethods.ets:373-379`）、`source.list/get/save/delete/import`（`SourceMethods.ets:205-209`）、`readaloud.control` / `audio.control`（`ControlMethods.ets`）、`book.importLocal` / `book.export` / `remoteServer.*`（`BookMethods.ets`）、`backup.export/import/restore`（`BackupMethods.ets`）、`settings.readAloud.get/update`（`SettingsMethods.ets`）。在 `entry/src/main/ets/bridge/` 内 grep 四个方法名与 `cache.progress` 均 **0 命中**（未先占位）。
- 通用信封（复用批 1–4，不另立）：call `{kind:'call', id, method, params}` → 回包 ok `{kind:'ok', id, payload}` / err `{kind:'err', id, arktsCode, message, details}`（`bridge/BusSpec.ets:3-14`）；`arktsCode` 原样带 `BusinessError.code`，取不到回 `ARKTS_ERROR`（`BusSpec.ets:47-49/:172-177`）；bus 级 `BUS_BAD_ENVELOPE`（argument 非 Map，`BusChannels.ets:64-67`）与 `BUS_UNKNOWN_METHOD`（未注册，`CapabilityBus.ets:111-115`）不变。
- 失败一律 err 信封（fail-closed，不静默空值/0/截断数据）：handler 层 **`BUS_BAD_REQUEST`** = `object` 入参不是 Map（`err('BUS_BAD_REQUEST', …, null)`，同 `BackupMethods.ets:399` / `ControlMethods.ets:279`）；**`ARKTS_ERROR`** = 其余参数缺失/类型不符/枚举非法/坏 cursor/业务与 IO 失败（handler 抛 Error）；真实平台 `BusinessError` 原样透传其数值 code。
- 列表信封统一走 `BusPage.ets`：`{items, total, nextCursor}`；`limit` 缺省 50、上限 200（≤0 走缺省、>200 截 200）；`cursor` 为不透明串 `offset:<n>`（Dart 原样回传；缺省/空串=首页；坏 cursor → `ARKTS_ERROR`）；`nextCursor=null` 到末页。
- 字段名 camelCase；可空字段显式返回 `null`；对象返回不省略下面冻结的字段。

### 1 `source.login`（预留：书源登录状态机，单方法）

原表粗略形态 `sourceUrl:string → object(ok,cookies?)` 无法承载上游两态登录（Form/Web，`SourceLoginContract.kt:20`）与表单/WebView 交互；按批 4c 同类控制口径（`action:string, params?:object`，同 `readaloud.control` / `audio.control`）冻结为下述状态机，原形态作废。

- **冻结签名**：`source.login(action:string, params?:object) → object(loading,title,mode,rows,values,webUrl,headers,webProgress,checkingCookie,activeSheet,loginHeader,effects)`（对象信封，非分页）。
- **入参**：

| 字段 | 类型 | 必填 | 可空/默认 | 口径 |
|---|---|---|---|---|
| `action` | string | 是 | 无 | 枚举（12 值，大小写敏感）：`initialize` / `setValue` / `runAction` / `webProgressChanged` / `webPageStarted` / `webPageFinished` / `confirm` / `showLoginHeader` / `deleteLoginHeader` / `showLog` / `dismissSheet` / `back`；空/未知 → `ARKTS_ERROR` |
| `params` | object | 否 | 缺省/null=`{}` | 动作参数；非 Map → `BUS_BAD_REQUEST`；未列字段忽略 |
| `params.sourceKey` | string | `initialize` 必填（`ReadingBook`/`AudioBook` 可用 `bookUrl` 替代） | 不可空 | BookSource/RssSource 用源 URL；HttpTts 用 `id` 的十进制串；非空 |
| `params.type` | string | 否（仅 `initialize` 读） | 缺省 `'BookSource'` | 枚举 `'BookSource'` / `'RssSource'` / `'HttpTts'` / `'ReadingBook'` / `'AudioBook'`（上游 `SourceLoginType`，`SourceLoginContract.kt:12-18`） |
| `params.bookUrl` | string | 否 | 缺省 `null` | 当前书 url；`ReadingBook`/`AudioBook` 取不到当前上下文时用它；其余类型只作 JS `book` 绑定上下文（上游 `SourceLoginViewModel.kt:199-205`） |
| `params.key` | string | `setValue`/`runAction` 必填 | 不可空 | 表单行 `name` |
| `params.value` | string | `setValue` 必填 | 可空串 | 新值（写入 `values[key]`） |
| `params.longClick` | boolean | 否 | 缺省 `false` | `runAction` 的 `isLongClick` 绑定 |
| `params.progress` | int | `webProgressChanged` 必填 | 0..100 | 页面进度 |
| `params.url` | string | `webPageStarted`/`webPageFinished` 必填 | 不可空 | 页面 URL（用于取 Cookie） |

- **返回对象**（每次动作都返回完整快照）：

| 字段 | 类型 | 口径 |
|---|---|---|
| `loading` | boolean | 初始化中 true；初始化完成/失败后 false（源不存在路径为 `loading=true` + effects，上游 `:134-138` 不置 false） |
| `title` | string | 登录页标题（上游 `R.string.login_source` 格式化源 tag，`SourceLoginViewModel.kt:154`） |
| `mode` | string | `'Form'`（`loginUi` 非空）或 `'Web'`（`loginUi` 为 null 或空白，`SourceLoginViewModel.kt:155`） |
| `rows` | object[] | 表单行；每行 `{key:string, title:string, kind:'text'\|'select'\|'button'\|'toggle', action:string\|null, password:boolean, options:string[], valueOnStart:boolean}`；`password` 仅 text 且 `RowUi.Type.password` 为 true；`options` = `chars` 过滤 null（select/toggle，其它 `[]`）；`valueOnStart` 仅 toggle 为 true（上游 `RowUi.toUi` `SourceLoginViewModel.kt:338-363`）；布局字段（flex）不冻结，Flutter 按新 UI 自由布局 |
| `values` | object | `{[key:string]: string}`，当前 `loginInfo`（所有行默认值 + 已改值） |
| `webUrl` | string\|null | Web 模式登录地址：`NetworkUtils.getAbsoluteURL(source.getKey(), loginUrl)`（`SourceLoginViewModel.kt:148-150`）；Form/无 loginUrl 为 null |
| `headers` | object | `{[key:string]: string}`：`getHeaderMap(userAgent, true)` 结果（含 UA 与登录头，`BaseSource.kt:102-131`、`SourceLoginViewModel.kt:140-147`） |
| `webProgress` | int | 缺省 0 |
| `checkingCookie` | boolean | Web 模式点 `confirm` 后为 true，收到 `webPageFinished` 发 finish |
| `activeSheet` | string\|null | `'Form'` / `'LoginHeader'` / `'Log'` / `null`（上游 `SourceLoginSheet` 全集） |
| `loginHeader` | string | `source.getLoginHeader() ?? ''`（`BaseSource.kt:136-139`）；`activeSheet='LoginHeader'` 时 Flutter 展示并本地复制（`CopyLoginHeader` 不单独设 action） |
| `effects` | object[] | 本次调用一次性效果（按产生顺序）：`{kind:'finish'}` / `{kind:'message', text:string}` / `{kind:'openExternalUrl', url:string}` / `{kind:'copyText', text:string}`；无则 `[]`；Flutter 消费后不持久化 |

- **语义边界**：
  - 会话：bridge 只持**一个**活动登录会话（上游单例路由 `MainActivity.hasActiveSourceLoginRoute` + `SourceLoginViewModel.kt:53-62` 的 `source/rows/loginInfo/hasChanges/submitted/mode/jsExtensions`）；`initialize` 创建或重置；其它 action 在无会话时 → `ARKTS_ERROR`；应答 `effects` 含 `finish` 时，本应答返回后清空会话；`initialize` 的 `params.sourceKey`/`type` 变化即重置。
  - `initialize`：按 `type` 取源（BookSource→`bookSourceRepository.getBookSource`；RssSource→`rssRepository.getByKey`；HttpTts→`httpTtsRepository.findById(id)`；ReadingBook→当前阅读源；AudioBook→当前听书源，`SourceLoginViewModel.kt:175-206`）；取不到源 → 返回当前状态 + `effects=[{kind:'message',text:'未找到书源'},{kind:'finish'}]`（不抛 err，上游 `:134-138`）；`values` 取 `getLoginInfoMap()`（无缓存时按 `loginUi` 求值过滤 button 并写回，`BaseSource.kt:185-213`）；Form 模式 `loginUi` 若以 `@js:` / `<js>` 开头先 evalJS 再 `RowUi` 数组解析（`SourceLoginViewModel.kt:208-236`）；规则解析失败 → 空 `rows`（上游 `getOrElse { emptyList() }` `:216-219`，只记 AppLog）。
  - `showLoginHeader`：`activeSheet='LoginHeader'`，`loginHeader=source.getLoginHeader() ?? ''`；`deleteLoginHeader`：`source.removeLoginHeader()`（不改 activeSheet）；`showLog`：`activeSheet='Log'`；`dismissSheet`：`activeSheet = mode==='Form' ? 'Form' : null`；`back`：`finish(saveDraft=true)`——`hasChanges && !submitted` 时把当前 `values` 持久化（空 → `removeLoginInfo`，否则 `putLoginInfo(JSON.stringify(values))`），`effects=[{kind:'finish'}]`（上游 `:318-326`）。
  - `setValue`：`values[key]=value`、`hasChanges=true`（`:67-73`）。
  - `runAction`：取 `rows` 中 `key` 匹配行；无 `action` → 原样返回、无 effect；`action` 是绝对 URL → `effects=[{kind:'openExternalUrl', url:action}]`；否则执行 `source.getLoginJs() + '\n' + action`（JS bindings：`java`=登录扩展对象、`result`=values、`book`、`chapter`、`isLongClick`，`SourceLoginViewModel.kt:246-267`）；JS 失败按上游只写 AppLog、不抛 err；JS 通过 `java.upLoginData/reLoginView` 回写 values / 重建 rows 后返回最新快照（`SourceLoginJsExtensions.kt:31-43`）。
  - `webProgressChanged`：写 `webProgress`。
  - `webPageStarted(url)` / `webPageFinished(url)`：都执行 `saveCookie`——`CookieStore.setCookie(source.getKey(), CookieManager.getCookie(url))`（`SourceLoginViewModel.kt:80-84/:328-335`）；`webPageFinished` 且 `checkingCookie===true` 时 `effects=[{kind:'finish'}]`。
  - `confirm`：`mode==='Web'` → `checkingCookie=true`，无其它 effect（等下一次 `webPageFinished` 收尾，`:284-288`）；`mode==='Form'` → values 空则 `removeLoginInfo()`，否则 `putLoginInfo(JSON.stringify(values))` 成功后再执行 `source.getLoginJs() + '\n' + "if (typeof login=='function'){ login.apply(this); } else { throw('Function login not implements!!!') }"`；成功 → `effects=[{kind:'message',text:'成功'},{kind:'finish'}]`；失败（持久化返回 false 或 JS 抛错）→ `effects=[{kind:'message',text:'登录出错\n'+msg}]`、不 finish（上游 `:289-315`）。
  - 持久化口径：`putLoginInfo` AES 加密落 `CacheManager` 键 `userInfo_<sourceKey>`，`getLoginInfo` 解密；`getLoginInfoMap` 无缓存时按 `loginUi` 生成并写回（`BaseSource.kt:168-234`）；`getLoginHeader/putLoginHeader/removeLoginHeader` 走 `loginHeader_<key>` 与 `CookieStore`（`BaseSource.kt:136-161`）。
  - 不在本契约：`copyLoginHeader`（见 `loginHeader`）；`SourceLoginJsExtensions.showBrowser/clearTtsCache/refresh*` 等扩展方法（登录表单 JS 可调用到的 `open/login` 行为随扩展移植再定，见阻塞）；`loginCheckJs` 校验留给上游 `evalJS` 请求链，不在此面。

- **错误信封（fail-closed 列表）**：

| 触发 | arktsCode |
|---|---|
| `params` 存在且不是 Map | `BUS_BAD_REQUEST` |
| `action` 缺失/空/不在 12 值枚举 | `ARKTS_ERROR` |
| `initialize` 缺 `sourceKey` 且 `type` 为 BookSource/RssSource/HttpTts 或 `sourceKey` 为空串；`type` 不在枚举 | `ARKTS_ERROR` |
| `setValue`/`runAction` 缺 `key`；`setValue` 缺 `value`；`webProgressChanged` 缺 `progress` 或非数字；`webPageStarted`/`webPageFinished` 缺 `url` | `ARKTS_ERROR` |
| 非 `initialize` 而无活动会话 | `ARKTS_ERROR` |
| 源存在但 `initialize` 的 header/loginInfo 求值结构性抛错、JS 扩展抛错、`putLoginInfo` 抛错 | `ARKTS_ERROR`（除下面明确走 effects 的路径） |

（源不存在、`runAction` JS 失败、Form `confirm` 业务失败按上游语义走 `effects` 的 `message`/`finish`，**不**改判 err——这是上游 `runCatching` 的既有行为边界；结构/入参/会话错误一律 err，不静默成功。）

- **上游依据**（pin `2e2c63c`）：`ui/login/SourceLoginViewModel.kt:64-106`（intent 分派）、`:126-173`（initialize）、`:175-206`（loadSource）、`:208-236`（buildForm/loginUi 解析）、`:246-267`（runRowAction）、`:284-316`（confirm）、`:318-326`（finish/草稿）、`:328-335`（saveCookie）、`:338-363`（RowUi→LoginRowUi）；`ui/login/SourceLoginContract.kt:12-18/:20/:76-88/:90-110/:112-117`；`ui/login/SourceLoginRoute.kt:14-60`；`ui/login/SourceLoginJsExtensions.kt:24-113`；`ui/login/SourceLoginSheets.kt:63-110`；`data/entities/BaseSource.kt:70-78/:84-97/:102-131/:136-161/:168-234`；`ui/main/MainNavGraph.kt:405-423`。
- **本端现状 / 阻塞（实测 @`b565955`）**：
  1. 承载屏与 ViewModel 未移植：仓内无 `entry/src/main/ets/ui/login/` 目录；`ui/main/MainNavGraph.ets:729-736` 将 `source/login` 落入 `UnimplementedRouteScreen`（上游归属 `:745-746` 写 `ui/login/SourceLoginActivity`，路由常量 `MainNavKey.ets:14-15`）；Flutter `main.dart` 无 `/source/login` 路由。
  2. 登录数据面全缺：`data/entities/BaseSource.ets:42-73` 的 `login/getHeaderMap/getLoginHeader/getLoginHeaderMap/putLoginHeader/removeLoginHeader/getLoginInfo/getLoginInfoMap/putLoginInfo/removeLoginInfo` 全是 TODO 声明；`BookSource.ets:88`（以及 `RssSource`/`HttpTTS` 实体）**未 implements BaseSource**、无这些方法实现；仅有纯函数 `baseSourceLoginJs`（`BaseSource.ets:118-130`）与 `RowUi` 实体（`data/entities/rule/RowUi.ets:15-42`）。`CacheManager`/`CookieStore` 已存在（`help/CacheManager.ets`、`help/http/CookieStore.ets:72`），但 AES 用户信息存储依赖 `SymmetricCryptoAndroid`/`AppConst.androidId` 无本端实现（`BaseSource.ets:13/:62-73`）。
  3. JS 扩展/绑定未移植：无 `SourceLoginJsExtensions`（`java.upLoginData/reLoginView/open/refresh*/copyText/clearTtsCache/showBrowser` 等，`SourceLoginJsExtensions.kt:24-113`）；`evalJS` 宿主面虽有（`BaseSource.ets:105-108`、`AnalyzeRule.ets:117-123`、`service/jsengine`），但 `login()` 包装脚本与 `java` 扩展对象未接。
  4. WebView/Cookie 登录态未打通：`ui/browser/WebViewRouteScreen.ets:18-20` 自述 Cookie 同步桥不可用（`help/http/WebViewCookieBridge.ets:11-29` 只有接口与 `installWebViewCookieBridge`，全仓 **无调用方**；`help/http/CookieManager.ets:197-206` 无桥即跳过）、`:26` 脚本注入/JS 桥不可用；WebView 无登录 headers/页面生命周期回传；Flutter `web/view` 仍属未迁（`flutter_module/lib/pages/pending_page.dart:31`「内置浏览器」迁移中）。
  5. 登录上下文：`SourceLoginType.ReadingBook`（`SourceLoginViewModel.kt:177-182`）依赖阅读态单例，本仓**无 `model/ReadBook.ets`**（只有 ReadBookConfig/风格仓储）；`AudioBook` 的 `AudioPlay` 已存在且带 `book/bookSource`（`model/audio/AudioPlay.ets:118-128`）。
- **解冻前置**：(a) 定 Flutter 侧承载：Flutter 渲染 Form 行/WebView（需平台 WebView 或由 ArkTS WebView 回调页面事件），或先 Port `SourceLoginViewModel+Contract+Route/Sheets` 作为唯一控制面，再决定 ArkTS/Flutter 谁持 WebView；(b) 落 `BaseSource` 登录方法（`getLoginJs` 已有纯函数 `baseSourceLoginJs`；补 `getLoginInfoMap/putLoginInfo/removeLoginInfo/getLoginHeader/putLoginHeader/getLoginHeaderMap/removeLoginHeader/getHeaderMap`，含 AES 用户信息存储与 `CacheManager`/`CookieStore` 适配）；(c) 落 `SourceLoginJsExtensions` + `java` 绑定；(d) 落 ArkWeb 的 `WebViewCookieBridge` 实现（`installWebViewCookieBridge` 装配）、headers/页面开始·完成·进度回调、JS 注入；(e) `ReadingBook` 需先有阅读态模型（或先支持 BookSource/RssSource/HttpTts/AudioBook 四类并收窄 `type` 枚举，需按冻结口径更新本节）；(f) 解冻后注册 `source.login` 并补 Dart typed client（`--check` 计数 +1 走正常批流程）。
- **解冻后归属批**：批 4（长会话/WebView 控制面；与批 4c 的 `action+params` 状态机同型，建议作为批 4e 新片；与 `readaloud.control`/`audio.control` 同一验证口径）。

### 2 `file.browse`（预留：文件管理页目录浏览）

- **冻结签名**：`file.browse(path?:string, limit?:int, cursor?:string) → object(items:FileEntry[], total:int, nextCursor:string|null)`（BusPage 分页信封）；`FileEntry = {name:string, path:string, isDir:boolean, size:int}`。
- **入参**：

| 字段 | 类型 | 必填 | 可空/默认 | 口径 |
|---|---|---|---|---|
| `path` | string | 否 | 缺省 `''` | `''` = 默认根；否则必须是以默认根为前缀的**绝对目录路径**（规范化后仍在根内）；接受末尾 `/` 归一；拒绝相对路径、`..` 段、URI（`file://`/`datashare://` 等）与根外路径 → `ARKTS_ERROR` |
| `limit` | int | 否 | 缺省 50，上限 200 | 同 BusPage（≤0 走缺省，>200 截 200） |
| `cursor` | string | 否 | 缺省首页 | `offset:<n>` 不透明串；坏 cursor → `ARKTS_ERROR` |

- **返回**：`items` 为该目录下当前页条目；每项：`name`（条目名，不含路径）、`path`（绝对路径，可直接回传作下一次 `path`）、`isDir`（boolean）、`size`（int，字节；目录为 0）。`total` = 目录内条目总数（分页前）；`nextCursor` = 下一页游标或 `null`。不含 `..` 父目录伪条目（Flutter 用路径栈渲染「上一级」）；不按关键字过滤（Flutter 本地过滤或后续另加，本契约不冻结 `keyword`）。
- **排序**：目录在前、文件在后（`isDir=true` 先），同类按 `name` 升序（与上游 `compareBy({ it.isFile }, { it.name })` 同口径，`FileManageViewModel.kt:21-22`；**注意**本端现屏用 `localeCompare`，`FileManageRouteScreen.ets:152-153`，实现按此冻结改为码点序或先在 known-deviations 登记差异）。分页稳定依赖此顺序。
- **语义边界**：只读列举，不含删除/重命名/复制/打开文件/搜索/创建目录（上游 `delFile`/`openFileUri` 不在本方法）；单条目 `stat` 失败按 `isDir=false,size=0` 降级（同现屏 `FileManageRouteScreen.ets:141-145`）；`path` 不存在/非目录/根外 → err（不返回空列表）；空目录 → `{items:[],total:0,nextCursor:null}`；不过滤隐藏文件（上游 `listFiles()`/本端 `listFileSync` 均返回全部条目）。
- **错误信封**：

| 触发 | arktsCode |
|---|---|
| `path` 越出默认根/含 `..`/URI/相对路径；目录不存在或不是目录；枚举/`stat` 读取失败 | `ARKTS_ERROR`（`fileIo` 的 `BusinessError` 按 BusSpec 原样透传其 code） |
| 坏 `cursor`（非 `offset:<n>`） | `ARKTS_ERROR` |
| 无 `object` 入参，不产生 `BUS_BAD_REQUEST`（bus 级 `BUS_BAD_ENVELOPE`/`BUS_UNKNOWN_METHOD` 不变） | — |

- **上游依据**：`ui/file/FileManageViewModel.kt:11`（`rootDoc = getExternalFilesDir(null)?.parentFile`）、`:17-40`（`upFiles`：排序 + 非根时父目录入列表）、`:42-50`（`delFile`，不在本方法）；`ui/file/FileManageActivity.kt:47-52`（初始化根）、`:86-96`（搜索过滤，UI 侧）、`:158-198`（目录/文件行点击、目录进栈、文件 `openFileUri`）。**本端根映射**：`ui/main/routes/FileManageRouteScreen.ets:12-24`（上游 external file dir 无鸿蒙等价 → 根取 `filesDir`，已登记平台替身口径）、`:63`（`rootPath = host.filesDir`）、`:119-169`（`openDir`：`listFileSync`/`statSync` + 排序 + 过滤都在 UI 组件内）、`:141-145`（单条 stat 失败降级）。
- **本端现状 / 阻塞（实测 @`b565955`）**：
  1. 列表逻辑**内嵌在 UI 组件**：`FileManageRouteScreen.ets:119-169` 直接 `fileIo.listFileSync/statSync` + 排序 + 过滤，无独立 service/repository；bridge 没有可复用的 canonical 数据面（按 AGENTS §5.1 必须抽出单源，不能复制第二套）。
  2. 根范围/URI 权限：上游根是 `getExternalFilesDir(null)?.parentFile`（`FileManageViewModel.kt:11`），鸿蒙无该目录，现屏映射为沙箱 `filesDir`（`FileManageRouteScreen.ets:14-15`）。若要浏览用户选定/沙箱外目录（picker 目录 URI），需 `picker.DocumentViewPicker` + URI 授权持久化；本仓只有文件多选 picker（`ui/book/import/ImportBookScreen.ets:117`），且 `known-deviations.md:613` 记「真机 uri 能否被 `fileIo.statSync` 当目录列出」**未验证**；本冻结先限定默认根=沙箱 `filesDir`，不把 picker URI 纳入 `path`（picker 面扩张属另案，须先补 URI 权限登记）。
  3. 上游行点击的「打开文件」依赖 `FileProvider.getUriForFile` + `openFileUri`（`FileManageActivity.kt:178-184`），本端无 FileProvider 等价物——不在 `file.browse` 范围，但文件管理屏迁移到 Flutter 时仍需决策（只读浏览可先行）。
  4. Flutter 侧无 `/file/manage` 路由/页面（`main.dart` routes 无、`pending_page.dart` 未列文件管理）；ArkTS `MainNavGraph.ets:668-670` 已挂真实屏。
- **解冻前置**：(a) 把 `openDir` 抽成 canonical `FileBrowseService`（排序/根校验/分页/单条 stat 降级/错误语义齐备），并让 `FileManageRouteScreen` 改用它（替换即删除）；(b) Flutter `file/manage` 屏迁移批启动（只读浏览版可只接 `file.browse`）；(c) 若要扩到 picker/外部目录，先补 URI 权限方案与真机验证（`known-deviations.md:613`）并先改本冻结口径；(d) 解冻注册 `file.browse`。
- **解冻后归属批**：批 4b（文件面：与 `book.importLocal` / `book.export` / `backup.export/import` 同片，picker/文件 IO 同型）。

### 3 `ttsCache.list`（预留：TTS 缓存文件列表）

- **冻结签名**：`ttsCache.list(limit?:int, cursor?:string) → object(items:TtsCacheFile[], total:int, nextCursor:string|null, totalSizeBytes:int)`（BusPage 分页信封 + 合计字节）；`TtsCacheFile = {name:string, text:string, sizeBytes:int, lastModified:int}`。
- **入参**：

| 字段 | 类型 | 必填 | 可空/默认 | 口径 |
|---|---|---|---|---|
| `limit` | int | 否 | 缺省 50，上限 200 | 同 BusPage |
| `cursor` | string | 否 | 缺省首页 | `offset:<n>`；坏 cursor → `ARKTS_ERROR` |

原表 `bookUrl?:string` 无上游依据（`TtsCacheViewModel`/`TtsCacheFileUi`/路由均无书维度，`TtsCacheContract.kt:23-28`、`TtsCacheViewModel.kt:28-35`），冻结时删除；缓存目录为全局 `httpTTS/`。

- **返回**：`items` 每项：`name` = 文件名去扩展名（上游 `file.nameWithoutExtension`，`TtsCacheViewModel.kt:94`，即 `.mp3` 去掉）；`text` = `tts_cache_index.json` 中该 name 的文本，缺失/坏索引为 `''`；`sizeBytes` = 文件长度；`lastModified` = 毫秒时间戳。`total` = `.mp3` 文件总数；`totalSizeBytes` = 全部 `.mp3` 的 `sizeBytes` 合计（不分页）；`nextCursor` 同 BusPage。排序：`lastModified` 降序（上游 `:92`），同值按 `name` 升序（本端为分页确定性补 tie-break）。
- **语义边界**：
  - 目录：`<cacheBase>/httpTTS`，`cacheBase = context.cacheDir`（上游 `appCtx.externalCacheDir ?: appCtx.cacheDir`，`TtsCacheViewModel.kt:30`；鸿蒙无 `externalCacheDir` 对应，本端 `ReadAloudDeps.ets:30-31/:54` 已用 `context.cacheDir`）。目录不存在 → `{items:[],total:0,nextCursor:null,totalSizeBytes:0}`（**不是 err**，上游 `:82-88`）；只收普通文件且以 `.mp3` 结尾（`:91`），不递归子目录。
  - 索引：`httpTTS/tts_cache_index.json`（`TtsCacheViewModel.kt:34-35/:145-163`）；解析语义照上游正则 `"([^"]+)":"([^"]*)"` → 反转义 `\n`/`\"`/`\\`；坏 JSON/缺文件 → 空 map（各 `text=''`，不抛错）。
  - 只读：不含删除单条/清空缓存（上游 `DeleteFile`/`ClearAll`，`TtsCacheViewModel.kt:165-188`）与日志页签（`loadLogs`，`:116-143`）；这些未在 116 方法清单，另议。
- **错误信封**：

| 触发 | arktsCode |
|---|---|
| 坏 `cursor`；`httpTTS` 目录读取/stat 失败（目录不存在按空集除外） | `ARKTS_ERROR`（`fileIo` BusinessError 透传 code） |
| 无 `object` 入参，不产生 `BUS_BAD_REQUEST` | — |

- **上游依据**（pin `2e2c63c`）：`ui/book/readaloud/cache/TtsCacheContract.kt:22-28`（`TtsCacheFileUi` 四字段）、`:10-20`（UiState：files/totalSizeBytes/logs）；`ui/book/readaloud/cache/TtsCacheViewModel.kt:28-35`（`ttsCacheDir`/`textIndexFile`）、`:80-114`（loadCache：过滤 `.mp3`、`sortedByDescending(lastModified)`、`TtsCacheFileUi` 构造、`sumOf sizeBytes`）、`:145-163`（loadTextIndex 正则解析）；写入侧 `service/HttpReadAloudService.kt:340-352`（`httpTTS` 路径与 128MB SimpleCache）、`:1248-1285`（`writeTextIndexEntry`：短文本 200 字符 + `…`、索引上限 2000）、`:1287-1299`（`buildIndexJson`）。
- **本端现状 / 阻塞（实测 @`b565955`）**：
  1. **缓存落盘面与上游不同构**：本端 HTTP TTS 合成器把音频写到 `context.cacheDir` 根（`ReadAloudDeps.ets:30-31/:54/:80-81` → `model/audio/ReadAloud.ets:127-129/:445-447` → `service/audio/HttpReadAloudService.ets:64-66`），文件名 `sentenceFileName(...) + '.audio'`（`help/audio/readaloud/playback/HttpTtsAudioSynthesizer.ets:81-82`），**无 `httpTTS/` 子目录、无 `.mp3`、无 `tts_cache_index.json` 写入**（全仓 grep `tts_cache_index` = 0）；与 `TtsCacheViewModel.kt:28-35/:80-114` 的 `httpTTS/*.mp3 + 索引` 布局不兼容。
  2. 列表/索引读取面未移植：`ui/book/readaloud/cache/TtsCacheScreen.ets:16-20` 逐条标不可用，`:92-93/:105` 页内文字直说无分章落盘缓存/无日志缓冲；`docs/known-deviations.md:192` 已登记 C 类能力缺口（仅 `audioCacheCleanTime` 接真数据）。
  3. 清理面半成品：`utils/TTSCacheUtils.ets:25-41` 按上游删 `httpTTS` 与 `httpTTS_cache` 两目录，但 `registerTtsCacheDirs` **全仓无调用方**（仅定义），当前 writer 也不写这两个目录；`known-deviations.md:192` 记「只能整库清」。
  4. 另有下载区 `help/audio/readaloud/playback/ReadAloudAudioStore.ets:1-6/:129-143`（`filesDir/readAloudAudio/<md5(bookUrl)>/*.mp3` + `read_aloud_audio_downloads` 表）——那是**听书下载**，不是上游 `httpTTS/` 缓存面，不得拿来冒充本契约数据源。
- **解冻前置**：(a) 先统一 HTTP TTS 合成缓存落盘布局到上游 `cacheDir/httpTTS/*.mp3` + `writeTextIndexEntry`（`HttpReadAloudService.kt:1248-1285`），或明确采用新 canonical 布局并在 `known-deviations.md` 登记替代口径、同时更新本冻结；(b) 移植 `TtsCacheViewModel` 的 `loadCache/loadTextIndex` 读取面（含坏索引/缺目录容错）并抽成可复用 service（屏幕与 bridge 共用）；(c) `registerTtsCacheDirs`/`TTSCacheUtils` 与清缓存动作接上 canonical 目录；(d) Flutter `book/readaloud/cache` 屏迁移批启动（`TtsCacheScreen` 目前仅 ArkTS 承载）；(e) 解冻注册 `ttsCache.list`。
- **解冻后归属批**：批 4c（朗读家族片，与 `readaloud.control` / `readaloud.voice.list` 同域；只读列表可随该片补点）。

### 4 `cache.enqueue`（预留：缓存下载入队）

- **冻结签名**：`cache.enqueue(bookUrl:string, chapterIndexes?:number[]) → object(bookUrl:string, queued:int)`。
- **入参**：

| 字段 | 类型 | 必填 | 可空/默认 | 口径 |
|---|---|---|---|---|
| `bookUrl` | string | 是 | 不可空 | 书 url；空串或缺失 → `ARKTS_ERROR` |
| `chapterIndexes` | number[] | 否 | 缺省/`null` = 整本 | `null`/缺省 → 全书区间 `[0, totalChapterNum-1]`（`BookshelfManageScreenViewModel.kt:689` 的 `executeRange(bookUrl, 0, lastChapterIndex)`）；给数组 → 离散章节（去重、按首次出现顺序，`CacheBookChaptersUseCase.kt:13-20`）；空数组 → 不入队、`queued=0`；数组非 number[] → `BUS_BAD_REQUEST`；元素非整数/越界（`<0` 或 `>= totalChapterNum`）→ `ARKTS_ERROR`（整次拒绝、不入队） |

- **返回**：`bookUrl` 原样回传；`queued` = 本次实际入队的章节数（int）：整本 = `totalChapterNum`（`totalChapterNum<=0` 时 `0`）；离散 = 去重后有效章节数（空数组 `0`）；**不是**下载成功数（成功数走 `cache.progress`）。
- **语义边界**：
  - 语义 = 上游 `CacheBookChaptersUseCase.execute`（`chapterIndices` 给定）/ `executeRange`（缺省整本）+ `CacheBookDownloadRepository.start(bookUrl, chapterIndices)/startRange` 的合流：`CacheDownloadRequest` 的 `source = CacheDownloadSource.Manual`、`selection = ChapterSelection.Indices(distinct)` 或 `ChapterSelection.Range(0, totalChapterNum-1)`（`CacheBookChaptersUseCase.kt:16-20/:27-32`、`CacheBookDownloadRepository.kt:25-41`）。
  - 增量入队：不清空/不暂停/不替换已有下载队列，也不移除已有同书任务；同一章重复入队按上游队列/模型去重语义处理（`CacheDownloadQueue` canonical）。不改 `Book` 表/进度，不返回书籍实体。
  - 拒绝本地书/视频书：`ARKTS_ERROR`（上游 `BatchCacheDownloadUseCase.kt:33-34` 跳过、`CacheBook.kt:326-327` `isLocal` 早退；桥面按 fail-closed 改显式 err，不静默 0）；书不存在 → `ARKTS_ERROR`（上游 `CacheBookDownloadRepository.kt:16` 静默返回，桥面 fail-closed 显式 err）。
  - 不涉及暂停/恢复/停止/删除任务（`CacheBook.pause/resume/stop/remove` 未在 116 方法清单，另议）；不定义 `action` 参数。
- **错误信封**：

| 触发 | arktsCode |
|---|---|
| `chapterIndexes` 存在但非数组（字符串/对象/数字） | `BUS_BAD_REQUEST`（同 `RuleMethods.ets:950-962` 的数组参数 handler 口径） |
| `bookUrl` 缺失/空；书不存在；本地书或视频书 | `ARKTS_ERROR` |
| `chapterIndexes` 元素非整数/非有限数/越界（`<0` 或 `>= totalChapterNum`） | `ARKTS_ERROR`（整次拒绝，不入队） |

- **上游依据**（pin `2e2c63c`）：`domain/usecase/CacheBookChaptersUseCase.kt:12-23`（execute：distinct、空返回 0、Manual、Indices）、`:25-35`（executeRange）、`data/repository/CacheBookDownloadRepository.kt:15-41`（4 个 start，含 `start(bookUrl, chapterIndices)` / `start(bookUrl, startIndex, endIndex)`）、`model/CacheBook.kt:304-324`（`start(book, selectedIndices)` / `start(book, startIndex, endIndex)`）、`:326-338`（`start(request)`：local/无效 selection 早退、Manual 清暂停、落 service）、`ui/book/manage/BookshelfManageScreenViewModel.kt:677-706`（`toggleBookDownload`：`executeRange(bookUrl, 0, lastChapterIndex)`）、`:663-675`（批量下载）、`domain/usecase/BatchCacheDownloadUseCase.kt:28-43`（整书区间与本地/视频跳过）。
- **本端现状 / 阻塞（实测 @`b565955`）**：
  1. **产品调度器只有连续区间，没有离散章节**：`model/CacheBook.ets:93-103` 的 `CacheQueueEntry` / `:42-50` 的 `AdmissionRequest` 都是 `(book, startIndex, endIndex)`；`start/startAll`（`:167-194`）只入 Range；`CacheBook.ets:295-300` 在 `runBook` 里展开 `start..end` 连续下标。**入队 Model 层已有离散能力但未接线**：`model/cache/CacheDownloadModels.ets:46-53` 有 `ChapterSelectionIndices`，`model/cache/CacheDownloadQueue.ets` 支持 Indices，`model/CacheBookModel.ets:585-592` 有 `addDownloads(indices)`，`domain/usecase/CacheBookChaptersUseCase.ets:32-66` 已按 `CacheDownloadModels` 写好 `execute/executeRange`——但产品 `CacheBook`/`AppModule` 没有装配 `CacheBookModel`（grep：`CacheBookModel`/`CacheDownloadQueue`/`CacheDownloadStateStore` 仅在 `model/cache/**` 与 `model/CacheBookModel.ets` 自身，`AppModule` 未引用）；`data/repository/CacheBookDownloadRepository.ets:46-49` 的 `startByIndices` 是 TODO 空壳，且该仓储仍绑定旧 `BatchCacheDownloadUseCase.CacheDownloadRequest`（selection 只有 `{startIndex,endIndex}`，`domain/usecase/BatchCacheDownloadUseCase.ets:14-27`），`CacheBookChaptersUseCase` 的 `CacheBookChaptersDownloadPort`（`:27-30`）无实现接入。
  2. 现有产品入口只有整书区间入队：`BookshelfManageController.downloadBooks/startDownloadForVisibleBooks/toggleBookDownload`（`ui/book/manage/BookshelfManageController.ets:816-895`）按 `CacheQueueEntry(book, start, end)` 调 `CacheBook.startAll/start`；无法表达 `chapterIndexes` 离散集合。
  3. 队列通知面单回调：`CacheBook.onCacheSuccess/onQueueChanged/onStateChange` 是静态单槽（`model/CacheBook.ets:123-125`），被 `BookshelfManageController.startObservers()` 独占（`ui/book/manage/BookshelfManageController.ets:743-762`）；`cache.enqueue` 的进度若将来配 `cache.progress`，需先解多播（见 §5）。
  4. Flutter 侧当前无 enqueue 入口：`flutter_module/lib/pages/cache_manage_page.dart:28-29/:755-763` 仍写「下载/排队/暂停未移植（端上无下载引擎 CacheBook / BookCacheDownloadPort 无实现）」——该备注已落后于 ArkTS 现状（`model/CacheBook.ets` 波 3 已有下载调度与 `BookshelfManageController` 入口）；真实缺口是上列离散章节/网关接线与多播通知。Flutter 该页只有 `cache.overview/chapters/deleteChapters/clearBook`（`cache_manage_page.dart:7-12`）。
- **解冻前置**：(a) 统一网关/模型：把 `data/repository/CacheBookDownloadRepository.ets` 与 `BookCacheDownloadGateway` 迁到 canonical `CacheDownloadModels` 请求形状（删除旧 `ChapterRange` 版本），实现 `startByIndices`（Indices）与 `startByRange`；(b) 二选一接线（单源，禁并行两套）：把产品 `CacheBook` 切到已移植的 `CacheBookModel`/`CacheDownloadQueue`/`CacheDownloadStateStore`（支持 Indices），或给 `CacheBook.ets` 增加离散下标队列并删除旧 `CacheQueueEntry` Range-only 口径；(c) 把 `CacheBookChaptersUseCase` 端口接入 `AppModule`（按 canonical 形状）供 `cache.enqueue` 与 `BookshelfManageController` 共用；(d) 与 `cache.progress` 一起做 `CacheBook` 通知多播（§5）；(e) 解冻注册 `cache.enqueue`。
- **解冻后归属批**：批 3（cache 写路径片，与 `cache.deleteChapters` / `cache.clearBook` 同片）；模型接线/多播若先做可并入批 4 的队列事件改造。

### 5 事件 `cache.progress`（预留：缓存下载队列进度，ArkTS → Dart）

- **冻结态**：预留 topic，**当前不注册**——不进 `bridge/BusSubscriptions.ets` 的 `BUS_TOPICS` / `isBridgeNativeTopic`，不进 Dart `flutter_module/lib/bus/bus_hub.dart` 的 `kBusTopics`；`bus.subscribe(['cache.progress'])` 现在返回 `known` 不含它（被忽略）。解冻时同时补 ArkTS 两处 + Dart `kBusTopics`（已知 topic 20→21）并更新本表。
- **帧形状**（复用批 4a 扩展，向后兼容）：`{topic:'cache.progress', seq, payload, done:false, error:null}`；`seq` 走 `BusSubscriptions` 全局序号；它是**持续状态推送** topic（同 `readaloud.state`/`audio.state`），无 run 终帧，帧级 `done` 恒 `false`、`error` 恒 `null`（失败在 payload 的 `failed`/`failureMessage` 内，不改帧级）。
- **payload（每帧为该书全量快照，按 `bookUrl` 覆盖；非增量）**：

| 字段 | 类型 | 口径 |
|---|---|---|
| `bookUrl` | string | 书 url（key） |
| `done` | int | 已成功缓存章数（`CacheBookState.successCount` / 上游 `CacheBookModel` successCount） |
| `failed` | int | 下载失败章数（`failedIndices.length`） |
| `running` | int | 正在下载章数（`runningIndices.length`） |
| `waiting` | int | 等待下载章数（尚未开始/排队，含待准入） |
| `total` | int | 本轮该书章节总数，恒等于 `done + failed + running + waiting` |
| `finished` | boolean | 该书队列是否已结束：`waiting===0 && running===0` 且已不在 `pendingAdmission`（remove/stop 的收尾帧也为 `true`） |
| `failureMessage` | string\|null | 该书最近失败文案（`CacheBookState.failureMessage`）；无则 `null` |

- **发布条件**（实现冻结；均在该书状态变化后发，连续同值快照按 `bookUrl` 去重）：
  1. 入队成功（`cache.enqueue` / `CacheBook.start` / `CacheBook.startAll` 的等价路径，`BookshelfManageController` 的 `downloadBooks`/`toggleBookDownload` 走同一 CacheBook）→ 每本受影响书一帧，`finished=false`（若该书无任何待处理章则 `finished=true` 的收尾帧）。
  2. 章节开始下载（`waiting→running`）、章节成功（`running→done`，上游 `cacheSuccessFlow` / `onCacheSuccess`）、章节失败（`running→failed`）以及重试/暂停恢复等改变四计数之一的转移 → 每书一帧。
  3. 任务结束（`runQueue`/`CacheBookModel` 对某书处理完，仍可能保留状态）→ 一帧 `finished=true`（保留最终 `done/failed/total`）。
  4. `CacheBook.remove(bookUrl)` / `CacheBook.removeAwait` 替换路径 → 对该书发一帧收尾：`waiting=0,running=0,total=done+failed,finished=true`（保留 `done/failed/failureMessage`）。
  5. `CacheBook.stop()` → 对队列中每本受影响书各发一帧收尾（同上）。
  - 投递口径：`BusSubscriptions.publishTopic('cache.progress', payload)`（`bridge/BusSubscriptions.ets:164-176` 帧构造；`topic` 须在 `BUS_TOPICS` 才被 `bus.subscribe` 接受，`bus.capabilities` 不含事件）；仅 EventSink 已挂载时发送，无 sink 丢弃、无重放（同既有 topic）；bridge 侧订阅 `CacheBook` 状态变化是**幂等**的（同 `BusStateEvents.ensureAttached` / `ControlMethods` 的 `audio.state` 挂法），由 `BusChannels.attach` 或首次 `cache.enqueue` 装配。
- **本端现状 / 阻塞（实测 @`b565955`）**：
  1. **单回调被抢占**：`model/CacheBook.ets:123-125` 三个通知面是静态**单函数槽** `onCacheSuccess` / `onQueueChanged` / `onStateChange`；`ui/book/manage/BookshelfManageController.ets:743-762` 的 `startObservers()` 直接把三个槽**赋值占用**（用于缓存章数刷新与下载状态刷新；`stopObservers` `:764-773` 只清 timer，不还槽）。若 bridge 再赋值会顶掉书架管理屏的刷新；书架管理屏稍后启动又会顶掉 bridge 发布器——无多播/订阅集合。**必须先改为多播**（例如 `subscribe(listener): () => void` 的监听器集合，或切到 `model/cache/CacheDownloadStateStore.ets:37-55` 已有的 `subscribe()` 多播接口；同 PR 把 `BookshelfManageController` 改为订阅/退订，删掉旧单槽，遵守 AGENTS §5.1 单源）。
  2. **状态/事件不足**：产品 `CacheBook` 只有成功回调（`onCacheSuccess`，`:328`）、队列变更与笼统 `onStateChange`（`:176/:191/:208/:215/:251/:267/:313`），**无失败章节事件**，且没有按书持久化的 `total`；`waitingCount` 在 `runBook` 里设为整段 `indices.length`（`:295-300`），`pendingAdmission` 同时保留到 worker 结束（`:336`），两处相加会重复计数；`CacheBookState`（`:28-39`）无 `total`/`done` 字段命名对账。要实现冻结的 `total = done+failed+running+waiting` 与每章转移发布，需把 `CacheBook` 接到 canonical `CacheBookModel`/`CacheDownloadStateStore`（已有 success/failed/waiting/running 与 `subscribe`），或在 `CacheBook` 内统一计数并作为唯一发布源（不得屏幕与 bridge 各算一套）。
  3. **注册面未接**：`bridge/BusSubscriptions.ets:51-72` 的 `BUS_TOPICS` 与 `:185-189` 的 `isBridgeNativeTopic` 没有 `cache.progress`；Dart `flutter_module/lib/bus/bus_hub.dart:14-37` 的 `kBusTopics` 20 项也没有它（Flutter `cache_manage_page.dart:28-29/:755-763` 当前不消费任何进度）。
  4. `CacheBookModel`/`CacheDownloadStateStore` 虽已按 model 批落地（`model/CacheBookModel.ets:1-40`、`model/cache/CacheDownloadStateStore.ets:37-55`），但**未接入产品**（`AppModule` 无引用；产品仍走 `model/CacheBook.ets`）。
- **解冻前置**：(a) `CacheBook` 通知面改多播 + `BookshelfManageController` 同步改订阅（替换即删除，单源）；(b) 计数/状态源统一（推荐切到 `CacheBookModel`+`CacheDownloadStateStore`，含逐章成功/失败/进度事件），确保 `total = done+failed+running+waiting` 与 `finished` 可核算；(c) 注册 `BusSubscriptions` 的 `CACHE_PROGRESS_TOPIC`（`BUS_TOPICS` + `isBridgeNativeTopic`）+ bridge 侧幂等订阅发布（按上述发布条件）；(d) Dart `kBusTopics` 加 `cache.progress` + 消费页（`cache_manage_page.dart` 的下载/排队按钮与进度）迁移；(e) `cache.enqueue` 解冻（同依赖，见 §4）后一起验收。
- **解冻后归属批**：批 4（事件 topic 片；与 `readaloud.state`/`audio.state` 同型；可与 `cache.enqueue` 分属批 3/4 协同）。

## 与现有 28 点的复用对照

| 现有点 | 被这些剩余屏复用 |
|---|---|
| `shelf.listBooks` | debug.stats、cache.overview、BookshelfManageScreen 列表面；#785-b 投影扩展（issue #789）：`bookRow` 12 字段（+`customCoverUrl`/`totalChapterNum`/`lastCheckCount`，unblocks #377 书架角标） |
| `shelf.getBook` | BookInfoEditScreen.ets:92、TxtTocRulePreviewScreen.ets:111、SearchContentScreen.ets:79（AppModule.book.getBook 同 DAO 槽位）；#785-b：行投影同 `shelf.listBooks` 12 字段 |
| `shelf.updateBook` | BookInfoEditScreen.ets:257、TxtTocRulePreviewScreen.ets:264（book.update）；#785-b：`applyBookPatch` 补 `customCoverUrl` 写入，回包行投影同 12 字段（Flutter `book_info_edit_page.dart:5-7,32-48,74-76`） |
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

## 阅读器契约扩展（#784 / #793）

| 方法 | 入参 | 出参 | 深度 | 上游依据 / 本仓 canonical | Flutter 消费点 |
|---|---|---|---|---|---|
| `reader.highlightRules.list`（#793 新增，表外） | `configName?:string`（缺省 `ReadBookConfig.durConfig().name`） | `object(configName,count,rules:HighlightRuleRow[])`（`HighlightRuleRow` 36 字段同名 `HighlightRule`，null 原样；仅 enabled + pattern 非空 + configName 匹配，position ASC） | a | 上游 `data/repository/HighlightRuleRepository.kt loadEnabled(configName)` + `data/entities/HighlightRule.kt:9-67`；本仓 `AppModule.highlightRuleRepository.loadEnabled`；与 `highlightRule.*`（`HighlightTagRule`）严格区分 | `flutter_module/lib/pages/reader_page.dart`（#350 阅读器接入；本卡不碰 `flutter_module` 手写） |
| `reader.chapter.styles`（#793 新增，表外） | `bookUrl:string, index:int, densityPx?:number, scaledDensityPx?:number` | `object(bookUrl,index,configName,titleText,bodyText,intervals:[{target,start,endExclusive,style}])`；坐标基准 = `semanticTitle`/`semanticContent`；`style` 为 `ReaderCharacterStyle` 16 字段投影（`underline` 10 子字段、`backgroundImage` 14 子字段） | b | 上游 `ReaderChapterSource.kt:93/:103/:87` + `LegacyReaderChapterPaginator.kt:161-165`（`withTitleVisibility`）+ `LegacyReaderPaginationStyleFactory.kt:103-108`（`ReaderTitleSegmentation`）+ `LegacyReaderStyleRangeMapper.kt:43-70`（map）+ `ReaderCharacterStyleResolver.compile`；本仓与 `reader.chapter.content(processed=true)` 共用 processed helper → `parseChapterSource(..., htmlToReaderText)` → `withTitleVisibility` → `ReadStyleHighlightProducer.produce` → `ReaderCompiledStyleRanges.intervals()` 只读投影；不暴露页面 run、不复制正则/优先级 | 同上 |
| `reader.style.get/set`（#793 扩 10 字段，不新增方法） | 同既有（set 的 patch 可写面扩 10 字段） | 原 22 字段 + `underline,underlineHeight,underlinePadding,underlineExtend,underlineColor,underlineColorNight,dottedLine,dottedBase,dottedRatio,bgAlpha`（raw 值同 `ReadBookConfig` 同名） | a / c（既有口径不变） | 上游 `ReadBookConfig.kt` `Config.underline*/dotted* :612-620`、`Config.bgAlpha :560`（本地 `ReadBookConfig.ets:261-277/:125`）；与规则级 `HighlightRule.underlineMode` 是两套 | 同上 |

- 坐标口径：`titleText`/`bodyText` 即上游语义文本（`semanticTitle`/`semanticContent`）；`reader.chapter.content(processed=true)` 的 `content` 是段落 `\n` 连接，在含 `<img>` / `<usehtml>` / `[newpage]` 的章节与语义正文不同，本表不把 styles 并入 content（不改既有出参）。
- 密度缺省：`densityPx` 缺省取 `ReaderParagraphStyleFactory.densityPx()`（`display.getDefaultDisplaySync().densityPixels`，失败退化 1）；`scaledDensityPx` 缺省同 `densityPx`（fontScale=1）；Flutter 侧可按自身 devicePixelRatio / textScaleFactor 传入。
- 统计口径：#784 属 #350 新契约（表外方法），116 方法清单口径不变。

## 统计

- 需求方法总数：**116 条**（不含事件 topic 6 条新增/预留、不含复用行）。
- 依赖深度分布：**a = 37 条；b = 11 条；c = 68 条**。c 占多数的构成：全部持久化写（规则/配置/会话管理 CRUD）+ 流式网络（search/debug/explore/generation/下载）+ 文件与播放长会话；与任务书口径一致（写类一律 c）。
- 交付进度（截至 `origin/main` @`e1b5372`（merge 后），2027-01-03）：已交付 **110 条** = a 类 37 + b 类 11 + c 类 62（c 62 = 批 3a 22 + 批 3b 17 + 批 3c 9 + 批 4a 4 + 批 4b 6 + 批 4c 3 + 批 4d 1）；剩余 **c 类 6 条**（116 − 37 − 11 − 62 = 6 = `source.login` / `cast.recognize.run` / `ttsCache.list` / `book.importRemote` / `cache.enqueue` / `file.browse`）。本表深度列为 `b1970dd` 盘点原注（a = 37 / b = 11 / c = 68，含 `c（预留）` 4 条），交付分类按契约批次口径（PR #578/#584/#589/#602/#617/#625/#636/#571）列示，不改表内深度列。
- 批 5（2027-01-02，仅文档）：4 条预留契约（`source.login` / `file.browse` / `ttsCache.list` / `cache.enqueue`）与事件 `cache.progress` 冻结签名（见「批 5 预留契约冻结签名」节）；不注册、不实现，registry 仍 **139**；116 方法/剩余 **c 类 6 条**口径不变（4 条预留 + `book.importRemote` + `cast.recognize.run`）。
- 投影扩展（#785-b / issue #789，2027-01-03）：`shelf.getBook`/`shelf.listBooks`/`shelf.updateBook` 行投影扩至 12 字段（+`customCoverUrl`/`totalChapterNum`/`lastCheckCount`，unblocks #377）且 `updateBook` 补 `customCoverUrl` 写入；`app.info` 补 `bundleName`；`cache.chapters` 补 `cached`/`bytes`；`cache.overview` 补 `author`/`cachedCount`/`cachedFileCount`（待确认项并入，见缓存管理表）。只扩既有方法的出参字段与补丁字段，不新增方法，registry 仍 **139**。
- 复用判定：上表 **13 行复用映射**全部落在现有 28 点内，零新点；新增需求集中在「写路径 + 流式 + 域对象 CRUD」。
- 阅读器契约扩展（#784 / #793，2027-01-03）：新增 `reader.highlightRules.list` / `reader.chapter.styles` 2 点（表外，registry 142→144）；`reader.style.get/set` 扩 10 字段（不新增方法）；116 方法 / 剩余 c 类口径不变。

## 未验证项 / 口径备注

1. 交接口径「79 条 ROUTE_*」与实测 53 条不符；本表以 `git show origin/main` 现算为准，差额未在 origin/main 找到出处（未验证项，交契约统筹会话裁定）。
2. `source.login`、`file.browse`、`ttsCache.list`、`cache.enqueue` 四条为**预留契约**（承载屏或数据面未移植）；批 5 已冻结签名与解冻前置（见「批 5 预留契约冻结签名」§1–§4），仍未注册/未实现，解冻时按冻结口径实现不再改口径。
3. `web/view`、`about/crashReport`、`debug/widget_gallery` 无新契约需求（纯参数直传/开发自检页）；`about` 的 app.info 为可选。
4. `web 服务`开关无独立路由，属 settings/other 子页内容，走 `settings.read/update` 实体泛化（未在 ArkTS 侧找到独立屏，未验证项已标注）。
5. 所有依据行号均实测自 `origin/main` 树（b1970dd）；`ui/rss/source/RssSourceModel.ets` 未逐行定位，仅引文件级出处。

[![](https://img.shields.io/badge/powered_by_dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)