# 控制层·控制与产品功能面缺口（2026-12-06 快照）

| 项 | 值 |
|---|---|
| 本仓读数树 | `feat/layer-def-recut @ 7775866`（`uikit` 工作树）；上游 pin 见 `UPSTREAM.lock`（本次用本机 `/mnt/d/Project/legado-with-MD3`，即 legado-with-MD3） |
| 日期 | 2026-12-06 |
| 状态 | 文件数/行数/引用数 = **实测**；「缺哪个动作」= 名称差集 + 两处源码自述，属**候选**，落地前需逐条对语义 |
| 判据 | `AGENTS.md` §2：控制层**只要求逻辑一致**（状态、动作、分支条件、调用顺序），**不要求逐字、不拿行数当完成度** |

**复算命令**：

```bash
U=entry/src/main/ets; P=/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app
for n in ViewModel Controller Contract; do echo "$n $(find $P -name "*$n.kt" | wc -l) $(cat $(find $P -name "*$n.kt") | wc -l)"; done
find $U -name '*ViewModel.ets' -o -name '*Controller.ets' -o -name '*Contract.ets' | wc -l   # 17
find $U/feature -name '*.ets' | wc -l; cat $(find $U/feature -name '*.ets') | wc -l           # 38 / 10134
```

## 1 控制层总览

| 面 | 上游 | 本仓 | 覆盖 |
|---|---|---|---|
| `*ViewModel` | **109 文件 / 40,034 行** | **7 / 3,346 行** | 6.4%（按文件） |
| `*Controller` | **7 / 4,748** | **1 / 274** | 14% |
| `*Contract` | **66 / 8,165** | **9 / 2,075** | 13.6% |
| 合计 | **182 文件 / 52,947 行** | **17 文件 / 5,695 行** | 9.3% |

本仓 17 个文件（`find` 实测）：

| 文件 | 行 | 被引用 | 判定 |
|---|---|---|---|
| `ui/book/info/BookInfoViewModel.ets` | 1,132 | 7（ui 内 6） | 有对应，缺动作 |
| `ui/main/bookshelf/BookshelfViewModel.ets` | 503 | 7（ui 内 4） | 有对应，缺动作 |
| `ui/book/readaloud/ReadAloudViewModel.ets` | 534 | 2 | 有对应（上游无同名文件，见 §2） |
| `ui/main/my/MyViewModel.ets` | 180 | 2 | 有对应 |
| `ui/main/MainViewModel.ets` | 142 | 1 | 有对应（引用最薄） |
| `ui/book/readRecord/ReadRecordViewModel.ets` | 406 | 4 | 有对应 |
| `feature/audio/AudioPlayViewModel.ets` | 338 | 2（ui 内 0） | 有对应，缺动作（自述） |
| `ui/book/manage/BookshelfManageController.ets` | 274 | 4 | 有对应，缺动作最多 |
| `ui/ai/chat/AiChatContract.ets` | 379 | 19 | 契约 |
| `ui/book/search/SearchContract.ets` | 380 | 8 | 契约 |
| `ui/book/info/BookInfoContract.ets` | 314 | 3 | 契约 |
| `feature/audio/AudioPlayContract.ets` | 282 | 3 | 契约 |
| `ui/main/bookshelf/BookshelfContract.ets` | 232 | 1 | 契约（引用最薄） |
| `ui/book/manga/MangaReaderContract.ets` | 203 | 3 | 契约 |
| `ui/book/readaloud/ReadAloudContract.ets` | 173 | 3 | 契约 |
| `feature/reader/core/semantic/ReaderSemanticContract.ets` | 117 | 2 | 契约（渲染面，不属控制） |
| `ui/main/MainContract.ets` | 106 | 3 | 契约 |

**死码判定**：`grep -rl "\b<导出符号>\b"` 对 17 个文件逐个跑，**全部 ≥1 个外部引用 → 死码 0 个**；最薄三处：`MainViewModel`（1）、`BookshelfContract`（1）、`AudioPlayViewModel`/`ReaderSemanticContract`（2，其中 `AudioPlayViewModel` 在 `ui/` 内 **0 引用**，靠 `feature/audio/AudioPlayWiring.ets` 接线，属「接了但不在 UI 层」）。

**完全缺屏**：109 个上游 ViewModel 中，只有 8 个在命名/语义上与我们 17 个文件对得上（见 §2），**其余 101 个 VM 无任何对应文件**，按族分布（`find ... -name '*ViewModel.kt' | sed 's|/[^/]*$||' | sort | uniq -c`）：

| 上游族目录 | 无对应 VM 数 | 其中代表 |
|---|---|---|
| `ui/config/**` | 18 | `ThemeConfigViewModel(25KB)`、`AiProviderEditViewModel(21KB)`、`OtherConfigViewModel(15KB)` |
| `ui/association/**` | 10 | 导入字典/替换/目录规则、文件关联、验证码 |
| `ui/book/knowledge/**` | 7 | 人物/事件/知识三屏 + 网络图 |
| `ui/book/readaloud/cast/**` | 5 | `BgmPool(24KB)`、`MultiRoleRule(27KB)`、`VoiceEffect`、`RegexCastRule` |
| `ui/config/ai/**` | 3 | Provider/Model/Prompt/Summary |
| `ui/book/import/remote/**` | 3 | `RemoteBookViewModel(21KB)`、`ServersViewModel` |
| `ui/rss/**` | 8 | `RssReadWebController(21KB)`、`ReadRssViewModel` |
| 其余（`ui/book/cache`、`ui/replace`、`ui/dict`、`ui/tagGroupRule`、`ui/book/video`…） | 47 | `BookCacheManageViewModel(36KB)`、`ReplaceRuleViewModel(21KB)`、`DictViewModel` |

**口径提醒**：109 vs 7 是**文件数**比例，不是完成度——上游一个 `ReadBookViewModel.kt` 123 KB 涵盖我们 `feature/reader/**`（34 文件 9,104 行）+ `view/ReaderView.ets`（2,084 行）的一部分。本节只用于**定位缺口位置**。

## 2 逐屏差异表

口径（三个数都是**机械计数**，用于定位而不用于判分）：
- 状态：本仓 = 类字段声明 `^  (private )?name?: Type = `；上游 = `mutableStateOf(` + `MutableStateFlow`。两边口径不同（上游状态多在 `data class *UiState`），**数字不可横向比**。
- 动作：本仓 = `^  (private|static|async)* name(` 方法定义；上游 = `^\s*(private|suspend|inline)* fun `。
- 分支：本仓 `if (`/`switch (`；上游 `if (`/`when (`。

| 屏 | 状态 本仓/上游 | 动作 本仓/上游 | 分支 本仓/上游 | 缺什么（证据） |
|---|---|---|---|---|
| 书籍详情 `BookInfo` | 10 / 4 | 43 / 96 | 124 / 101 | 名称差集交集仅 **15/90**；上游有而我们无（候选）：`changeToLocalBook`、`clearCache`、`clearReadRecordObserve`、`getArchiveFilesName`、`handleWebFileSelection`、`delBook`。分支数我们更多是因为把跳转/弹层逻辑内联了 |
| 书架管理 `BookshelfManage` | 2 / 2 | 20 / 44 | 8 / 45 | 交集仅 **3/44**；候选缺口：`clearCacheForBook(s)`、`changeBookSource`、`batchChangeBookSource`、`downloadBooks`、`applySelection`、`calculateCacheCount`。**上游 1,128 行 vs 我们 274 行**，这是控制层差距最大的一屏 |
| 书架 `Bookshelf` | 5 / 19 | 31 / 58 | 39 / 63 | 交集 **2/56**；候选缺口：`addBookByUrl`、`cacheBook`、`changeGroup`、`completeRefreshIfIdle`、`computeHiddenGroupIds`、`clearDragState`；**AI 自动分组整块无对应**（`AiAutoGroupSheet` 28KB + `AiAutoGroupViewModel` 19KB） |
| 主页 `Main` | 1 / 2 | 6 / 7 | 16 / 4 | 动作覆盖接近（6/7）；分支多说明把导航决策内联 |
| 我的 `My` | 6 / 2 | 10 / 1 | 7 / 5 | 动作多于上游（10 vs 1）——上游把逻辑放在别处；待核是否重复实现 |
| 听书 `AudioPlay` | — / 2 | — / 17 | — / 15 | **本文件自述「未落」三项**（`feature/audio/AudioPlayViewModel.ets:17-19`）：`lyricCache`（LRC 整篇缓存）、`changeTo/migrateTo`（书籍切换用例）、`collectMediaButton` 自动订阅。另有 4 处平台替身（C 类）已登记 |
| 阅读记录 `ReadRecord` | 4 / 5 | 30 / 21 | 13 / 6 | 动作多于上游；分支 13 vs 6，需核「上游在 VM 里做的事是否被搬到 View」 |
| 朗读 `ReadAloud` | — / — | — / — | — / — | **上游无 `ReadAloudViewModel.kt`**：朗读逻辑分散在 `ui/book/readaloud/{player,cache,cast,casting,cloudtts}` 共 9 个 VM（`ReadAloudPlayerViewModel 335`、`CloudTtsViewModel 1324`、`MultiRoleRuleViewModel 649`、`BgmPoolViewModel 606`…）。我们只有 1 个 534 行的 `ReadAloudViewModel` + `readaloud/{cache,cast,cloudtts,config}` 子目录 → **对应关系是 1:N，不是缺一个文件** |

**方法名差集的已知噪声**：两边命名风格不同（上游 `changeBookSource` / 我们可能叫 `switchSource`），差集会**高估**缺口。本表的「缺什么」列只作**候选清单**，落地前必须逐条读实现确认；唯一无需复核的是 `AudioPlayViewModel.ets` 文件头自述的三项「未落」。

## 3 产品功能族缺口表

上游入口 = `*Screen.kt`（共 99 个）；本仓入口 = `ui/**` 目录 + `ui/main/routes/*RouteScreen.ets`（我们是单页 `pages/Index` + Navigation 路由，`main_pages.json` 只有 1 条）。

| 族 | 状态 | 上游入口（Screen 数 / 文件行数） | 本仓入口 | 缺的关键功能点（3–5） |
|---|---|---|---|---|
| 书源（导入/编辑/调试/JS 规则） | 部分可用 | `ui/book/source/{manage,edit,debug}` 3 Screen / 13 文件 3,647 行 | `ui/book/source/{manage,edit,debug}` 7 文件 3,448 行 | ① 书源**调试**结果面板（`BookSourceDebugViewModel 151 行` 有 VM 无对应屏幕?）② 批量校验/失效源清理 ③ JS 规则语法高亮的完整覆盖 ④ 源分享/导入二维码 |
| 书架（分组/排序/布局/封面） | 部分可用 | `ui/main/bookshelf` 1 Screen / 12 文件 7,635 行 | `ui/main/bookshelf` 5 文件 2,436 行 | ① **AI 自动分组**（`AiAutoGroupSheet 28KB`+`VM 19KB`）② 分组管理 Sheet（`GroupManageSheet 15KB`）③ 封面预加载（`BookshelfCoverPreloader 13KB`）④ 书架配置 Sheet（`BookshelfConfigSheet 37KB`）⑤ 拖拽分组落位 |
| 阅读（翻页/分页/字体/背景/护眼） | 部分可用 | `ui/book/read` 3 Screen / **116 文件 44,735 行** | `feature/reader` 34 文件 9,104 行 + `view/ReaderView.ets` 2,084 | ① 分页引擎的仿真翻页（上游 `ReadBookController 162KB`）② 章节缓存状态 ③ 划词高亮规则编辑（`HighlightRuleEditSheet 68KB`）④ AI 朗读对话框（`AiCastDialogSheet 61KB`）⑤ 阅读菜单栏体系（`ReadBookMenuBar 48KB`） |
| 朗读 TTS | 部分可用 | `ui/book/readaloud` **11 Screen** / 45 文件 15,869 行 | `ui/book/readaloud/{cache,cast,cloudtts,config}` 19 文件 6,005 行 | ① **云端 TTS**（`CloudTtsScreen 62KB`+`VM 61KB`）② BGM 池（`BgmPoolScreen 30KB`）③ 多角色规则（`MultiRoleRuleViewModel 27KB`）④ 音色/语速效果（`VoiceEffect`）⑤ 语音缓存管理（`TtsCacheScreen`） |
| 听书/播放器 | 部分可用 | `ui/book/audio` 1 Screen / 4 文件 1,641 行 | `feature/audio` 4 文件 1,030 行 | ① 书籍切换（`changeTo/migrateTo`，源文件自述未落）② 歌词缓存（`lyricCache`，自述未落）③ 媒体键自动订阅（自述未落） |
| 本地导入（TXT/EPUB/PDF/漫画/压缩包） | 部分可用 | `ui/book/import/{local,remote}` 2 Screen / 8 文件 2,826 行 | `ui/book/import` 2 文件 822 行 | ① 远程书源服务器管理（`ServersViewModel`/`ServerConfigViewModel`）② `RemoteBookViewModel 21KB` 的完整流程 ③ 导入时的元数据编辑 ④ 压缩包内多文件选择 |
| 字典与划词 | **不可用** | `ui/dict` 1 Screen / 7 文件 1,324 行 | `ui/dict` **1 文件 338 行**（只有规则页）+ `ui/highlightTagRule` 1 文件 328 | ① 划词弹层（`DictSheet 13KB`）② 词典查询（`DictViewModel`）③ 多词典切换 ④ 划线高亮标签管理 |
| RSS | 部分可用 | `ui/rss` 8 Screen / 27 文件 5,996 行 | `ui/rss/{article,favorites,read,source,subscription}` 16 文件 4,990 行 | ① RSS 阅读用 Web 控制器（`RssReadWebController 21KB`）② `RssReadRouteScreen 29KB` 的完整阅读流 ③ 文章列表卡片组合（`RssArticlesCompose 20KB`）④ RSS 排序屏 |
| 替换规则 | 部分可用 | `ui/replace` 2 Screen / 7 文件 1,915 行 | `ui/replace/edit` 1 文件 289 行 + `ui/main/routes/ReplaceRulesRouteScreen.ets` | ① 规则列表屏（`ReplaceRuleScreen 19KB`）② 规则 VM（`ReplaceRuleViewModel 21KB`）③ 正则测试/校验 ④ 规则导入导出 |
| 搜索（书架内/书源聚合） | 可用 | `ui/book/search` 1 Screen / 6 文件 3,026 行 | `ui/book/search` 12 文件 3,533 行 + `searchContent` | ① 搜索页整体（`SearchScreen 52KB`）虽有 RouteScreen，需核结果分组交互 ② 书源聚合的去重合并（`SearchResultMerge` 有）③ 搜索历史管理 |
| 缓存与离线下载 | 部分可用 | `ui/book/cache` 2 Screen / 6 文件 2,238 行 | `ui/book/cache/manage` 2 文件 1,012 行 | ① 缓存管理 VM（`BookCacheManageViewModel 36KB`）② 缓存维护（`CacheMaintenanceScreen`）③ 章节缓存状态标记 |
| WebDAV/备份恢复 | 部分可用 | `ui/config/backupConfig` 1 Screen（`BackupConfigViewModel 17KB`）；数据面 `data/repository/WebDavBackupRepository.kt` | `ui/config/backupConfig` 1 文件 181 行 + `data/repository/WebDavBackupRepository.ets` + `WebDavReadingProgressRepository.ets` | ① WebDAV 配置 UI（服务器/路径/账号）② 备份设备/书籍的勾选与进度 ③ 自动备份触发（上游 `AutoBackupService`）④ 恢复时的合并策略 |
| 主题与壁纸 | 部分可用 | `ui/config/{customTheme,coverConfig,theme}` 26 Screen / 87 文件 16,169 行（含全部 config） | `ui/theme` + `ui/config/{customTheme,coverConfig}` 12 文件 4,281 行 | ① 主题管理（`ThemeManageViewModel 11KB`）② 主题编辑（`EditThemeSheet 18KB`）③ 阅读配置（`ReadConfigViewModel 11KB`）④ 上下栏设置（`TopBottomBarSettingsSheet`） |
| AI 助手 | 部分可用 | `ui/config/ai` 3 Screen / 15 文件 2,830 行 | `ui/ai` + `ui/config/ai` 19 文件 3,642 行 | ① Provider 编辑（`AiProviderEditViewModel 21KB`）② 提示词配置（`AiPromptConfigViewModel 10KB`）③ 模型编辑（`AiModelEditViewModel 7KB`）④ 摘要配置（`AiSummaryConfigViewModel`） |
| 关联/规则导入（其他） | **不可用** | `ui/association` 0 Screen / **22 文件 2,965 行**（10 个 VM） | **无 `ui/association`** | ① 导入替换规则（`ImportReplaceRuleDialog`）② 导入词典规则（`ImportDictRuleDialog`）③ 导入目录规则（`ImportTxtTocRuleDialog`）④ 文件关联（`FileAssociationActivity`）⑤ 在线导入/验证码 |
| 知识/角色 | 部分可用 | `ui/book/knowledge` 7 Screen / 22 文件 4,568 行 | `ui/book/knowledge` 7 文件 2,650 行（含 `verify` 子目录） | ① 人物详情/列表/关系网络三屏的 VM ② 事件详情 ③ 知识库导出 |

**状态判定规则**（本页自定，写清以免复用错）：`可用` = 入口在且主流程动作集合基本齐（搜索）；`部分可用` = 入口在但缺 3+ 关键功能点；`不可用` = 无入口或只有规则页/数据层（字典、关联）。

## 4 结论

**控制层缺口**（按「用户感知 ÷ 工作量」排序，前 5）：

1. **书架管理屏（`BookshelfManageController` 274 行 vs 上游 1,128 行，动作交集 3/44）**——用户每次整理书架都会撞上：批量换源、批量清缓存、批量下载、选择应用都没有。工作量：单屏补齐，约 1 个 PR。
2. **书架 AI 自动分组（上游 28KB Sheet + 19KB VM，本仓 0）**——用户可见度极高，且上游已有完整交互可参考。工作量：Sheet + VM，1–2 个 PR。
3. **关联/规则导入族（`ui/association` 22 文件 2,965 行，本仓 0）**——「导入别人的替换规则/词典/目录规则」是 legado 用户的核心用法，现在完全没入口。工作量：5–6 个对话框 + 1 个 VM，中等。
4. **朗读云端 TTS + BGM 池（上游 2 Screen 5 VM ≈ 2,700 行，本仓只有目录骨架）**——朗读已有基础（`ReadAloudViewModel` 534 行），补这两块能立刻让「听书」可用。工作量：中等（依赖 TTS 引擎接入）。
5. **书籍详情缺动作（交集 15/90：`changeToLocalBook`/`clearCache`/`delBook` 等）**——详情页是高频页，补齐动作的工作量最小（单文件 + 调用点）。**优先级最高的低垂果实**。

**功能面缺口**（同排序，前 5）：

6. **字典与划词（1 文件 338 行 vs 7 文件 1,324 行）**——阅读时划词查词是刚需，现在只有规则页。
7. **缓存管理（1,012 行 vs 2,238 行，缺 36KB 的 VM）**——用户清理缓存/离线下载的直接入口。
8. **本地导入的远程服务器管理（`ServersViewModel`/`ServerConfigViewModel` 全缺）**——没有它，远程书库导入走不通。
9. **替换规则列表屏（`ReplaceRuleScreen 19KB` + `VM 21KB`）**——我们现在只有编辑页，用户看不到/管不了规则列表。
10. **RSS 阅读 Web 控制器（`RssReadWebController 21KB`）**——RSS 已是 16 文件 4,990 行的完成度，缺这一块会让「全文 RSS 阅读」断链，属**投入小、补齐收益大**。

**不建议现在动的**：`ui/config/**` 的 18 个 VM（主题/其他配置）与 `ui/book/knowledge`——用户感知低于上面 10 项，且配置类改动容易被「套模板重做 UI」的决议推翻（见 `docs/facts/arkui-kit-adoption.md` §7）。

**已知口径风险**：① §2 的名称差集会高估缺口（改名即判缺）；② 本仓 UI 是单页 + Navigation 路由，`ui/**` 目录计数会漏掉 `ui/main/routes/*RouteScreen.ets`（如 `ReplaceRulesRouteScreen`、`BackupRouteScreen`），族级行数因此**偏低**；③ 上游 `ReadBookController.kt` 162KB 是单文件巨类，我们对应到 `feature/reader/**` 34 文件，**文件数不可直接比**。
