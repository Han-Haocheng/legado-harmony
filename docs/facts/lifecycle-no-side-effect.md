# 生命周期「只开不收」登记面（#54）

代码快照：`origin/main @ c72dc447`（HEAD `c72dc447d0e5d66d0b1cc3e3708f09a0aafec0b3`，tree `38e5e5054e696a19939e5b70d06b19484a48ffd9`）｜日期：2026-12-15（Asia/Shanghai）｜状态：**实测**（本页读数与逐文件判定均为本轮实跑/实读；**未做**设备或运行时验证）

## 0. 判据、口径与复算命令

卡面 #54 判据（原文）：**补完后 `comm -23` 的结果应只剩「已记无副作用」的文件**。

口径 = **文件级**：某 `.ets` 文件出现 `aboutToAppear` 字样但无 `aboutToDisappear` 字样即进 `comm -23`；
判定看该文件 `aboutToAppear`（及其**同步直接调用链**）里开了什么，按 `docs/lifecycle-mapping.md` §3 副作用表逐项对。

复算命令（仓根执行）：

```bash
git grep -l aboutToAppear    -- '*.ets' | sort > /tmp/lc_open.txt
git grep -l aboutToDisappear -- '*.ets' | sort > /tmp/lc_close.txt
comm -23 /tmp/lc_open.txt /tmp/lc_close.txt | wc -l    # → 76
```

读数（@c72dc447）：`aboutToAppear`=**96** 文件、`aboutToDisappear`=**22** 文件、`comm -23`=**76** 文件。

**2026-12-16 更新（B 桶三修后，分支 `fix/issue-54-bbucket`，基线 `origin/main d88a879`）**：基线读数 `aboutToAppear`=**97**、`aboutToDisappear`=**22**、`comm -23`=**77**（比本页 `c72dc447` 登记时多 1 个新文件 `ui/book/video/VideoSettingsPanel.ets`，本轮同步判定并补登记在 §1 末行）。修后：`aboutToDisappear`=**24**、`comm -23`=**75** = A 桶 **74** + `ui/debug/CmpPilotScreen.ets`（已收，非 `aboutToDisappear`）。① ② 补齐 `aboutToDisappear` 后离开 `comm -23`；③ 按 SDK `d.ts` 求证「公开面无显式释放成员」，收口仍为 `onPageHide`（登记 `entry/src/main/ets/ui/debug/PORTING.md`）。

- 卡面正文的 **58** 是 2026-12-02 旧读数（68/11，本轮 `docs/lifecycle-mapping.md` §4 仍留着该快照）；#54 开卡后新增页面把 68→96，故本次复核数为 **76**，旧 58 不再引用。
- 不限后缀时 `git grep -l aboutToAppear`=104、`aboutToDisappear`=24、`comm -23`=83：多出的 7 条是纯文本提及（2 个 `docs/*.md` + 5 个 `PORTING.md`），**不是组件**，不计入本案。

本页把 `comm -23` 的 76 个文件拆成两桶，**未分类 = 0** 才算登记面成立：

- **A 桶 = 无副作用（登记）**：`aboutToAppear` 链上不注册任何需要显式解除的资源（定时器 / 事件与连接监听 / observer 订阅 / WebSocket / worker·taskpool / 动画循环 / 系统栏 / 锁与资源句柄），也没有需要清理的组件外可变状态；只有组件内 `@State` 赋值、数据加载、读配置、AppStorage 键写入。
- **B 桶 = 有副作用（待修清单）**：逐项给副作用类型 + 建议收口点；**本批不改产品代码**，留给后续卡。

### 0.1 副作用关键词全量筛（避免只看 body）

22 词表（`setInterval|setTimeout|requestAnimationFrame|animateTo|animator|EventHub|emitter|commonEventManager|WebSocket|webSocket|connection.on|addObserver|registerObserver|observe(|onPageHide|setWindowSystemBarEnable|keepScreenOn|acquireWakeLock|dispose|release(|unsubscribe|.off(|.on(|worker|taskpool`）全仓 `*.ets` 扫描：74 个文件命中，**落在本案 76 文件里的只有 4 个**——`probe/LayoutMeasureProbe.ets`、`ui/main/bookshelf/BookshelfViewModel.ets`、`ui/debug/CmpPilotScreen.ets`、`ui/widget/components/SearchableSetting.ets`，逐条复核结论见 §1/§2 对应行（2026-12-16 新增的 `ui/book/video/VideoSettingsPanel.ets` 同筛 0 命中，见 §1 末行）。

另补扫 `subscribe|listener|register|observer.`，本案 76 文件里只有 2 个命中：`ui/book/source/edit/BookSourceEditView.ets`（2 行命中是书源字段名 `'eventListener'`）、`ui/common/TocSheet.ets`（命中是 LazyForEach `IDataSource` 的 `register/unregisterDataChangeListener` 协议，框架自管且 `unregister` 已实现）。

`@Watch` / `@StorageProp @Watch` 声明式绑定共 8 处（`common/TocSheet.ets:84`、`ui/debug/DebugInterfaceScreen.ets:132`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:68`、`ui/main/my/ContinueReadingCards.ets:121`、`ui/theme/ColorPalette.ets:150/:483/:485/:487`、`ui/widget/components/SearchableSetting.ets:65`）：由框架随组件创建/销毁，**不经 `aboutToAppear` 打开、无显式解除 API**，不计入 B 桶。

## 1. A 桶｜无副作用（73 文件，登记）

| 文件 | 判定依据（本轮逐文件实读 `aboutToAppear` body + 全文件关键词筛） |
|---|---|
| `entry/src/main/ets/probe/LayoutMeasureProbe.ets` | aboutToAppear: `buildGroups()` + 组件内 `TextController` 列表（探针用途）；文件内 `setTimeout`/`taskpool` 全在交互方法（:113/:295/:302/:308/:364），不经本钩子打开 |
| `entry/src/main/ets/ui/book/cache/manage/BookCacheManageScreen.ets` | `new ClearBookCacheUseCase(...)` + `reload()`：组件内对象 + 数据加载 |
| `entry/src/main/ets/ui/book/import/ImportBookScreen.ets` | `loadSortMode()`：读排序偏好 |
| `entry/src/main/ets/ui/book/import/RemoteBookScreen.ets` | `load()`：数据加载 |
| `entry/src/main/ets/ui/book/info/detail/DetailOverlays.ets` | `draft = initialRemark`：@State 赋值 |
| `entry/src/main/ets/ui/book/info/detail/DetailSheets.ets` | 4 处（:35/:110/:203/:604）`draft`/`selected`/`keyword` = 入参快照：@State 赋值 |
| `entry/src/main/ets/ui/book/info/edit/BookInfoEditScreen.ets` | `load()`：数据加载 |
| `entry/src/main/ets/ui/book/knowledge/BookCharacterScreens.ets` | 3 处 `uiState` 赋值 + `load()`/`reload()`：数据加载 |
| `entry/src/main/ets/ui/book/knowledge/BookEventScreens.ets` | 2 处 `uiState.bookUrl` 赋值 + `reload()`（DAO 读）：数据加载 |
| `entry/src/main/ets/ui/book/knowledge/BookKnowledgeScreens.ets` | 2 处 `uiState` 赋值 + `load()`/`reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cache/TtsCacheScreen.ets` | 读 `SettingsGateways.readAloud.currentSettings`（try/catch）：读配置 |
| `entry/src/main/ets/ui/book/readaloud/cast/CastCapsuleStyleScreen.ets` | 从 `CastCapsuleStyleStore` 取 raw 组装 `drafts`：组件内赋值 |
| `entry/src/main/ets/ui/book/readaloud/cast/CastEffectBgmScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cast/CastRoleListScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cast/CastVoicePoolScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets` | `reloadFromStore()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cast/RegexCastRuleScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets` | 读 `SettingsGateways.readAloud` + `loadEngines()`（引擎清单异步读，无订阅） |
| `entry/src/main/ets/ui/book/readRecord/ReadRecordOverviewScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/book/searchContent/SearchContentScreen.ets` | `init()`：DAO 读书/章节 + 历史；用 `token` 作废代数（无定时器、无订阅） |
| `entry/src/main/ets/ui/book/source/edit/BookSourceEditView.ets` | `new BookSourceEditModel(状态回调)` + `load()`；模型与视图全文件无 `subscribe/register/.on(`（:422 命中的 `'eventListener'` 是书源配置字段名） |
| `entry/src/main/ets/ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets` | `load()`：数据加载 |
| `entry/src/main/ets/ui/browser/WebViewRouteScreen.ets` | `currentUrl = url`：@State 赋值 |
| `entry/src/main/ets/ui/common/TocSheet.ets` | `rebuildRows()`；:427-450 的 `register/unregisterDataChangeListener` 是 LazyForEach `IDataSource` 协议（框架调用、`unregister` 已实现） |
| `entry/src/main/ets/ui/config/ai/AiConfigScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/ai/AiModelEditScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/ai/AiPromptConfigScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/ai/AiProviderEditScreen.ets` | `savedProviderId` 快照 + `reload()` |
| `entry/src/main/ets/ui/config/ai/AiSummaryConfigScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/bubbleConfig/BubbleConfigScreen.ets` | `reload()` + `loadBubblePackages()`：数据加载 |
| `entry/src/main/ets/ui/config/ConfigHost.ets` | `SettingsTheme.setSystemDark(读宿主 colorMode)` + 条件 `ConfigNav.reset()`：全局标志/AppStorage 键写入，无句柄 |
| `entry/src/main/ets/ui/config/ConfigSectionScreen.ets` | `ConfigNav.reset()+push()`：AppStorage 路由键写入；对偶 = 关闭整屏设置时 `ConfigNav.reset()`（`ConfigHost.ets:54-56`） |
| `entry/src/main/ets/ui/config/customTheme/CustomThemeScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/downloadCacheConfig/DownloadCacheConfigScreen.ets` | 读 `SettingsGateways.downloadCache`：读配置 |
| `entry/src/main/ets/ui/config/labConfig/LabConfigScreen.ets` | 读 `SettingsGateways.lab`：读配置 |
| `entry/src/main/ets/ui/config/mangaConfig/MangaConfigScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/otherConfig/OtherConfigScreen.ets` | 读 other/readAloud 配置 + `AppConfigStore.preferences`：读配置 |
| `entry/src/main/ets/ui/config/privateConfig/PrivateConfigScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/config/readConfig/ReadConfigScreen.ets` | 读 read + lab（护眼）配置：读配置 |
| `entry/src/main/ets/ui/config/search/SettingsSearchScreen.ets` | `SettingsSearchCatalog.entries(UIContext)` + `SettingsSearchMatcher.search`：纯计算 |
| `entry/src/main/ets/ui/config/themeManage/ThemeManageScreen.ets` | `refresh()`：读盘上主题目录（`ThemePackageStore.list()/legacyFiles()`） |
| `entry/src/main/ets/ui/config/translation/TranslationConfigScreen.ets` | 读 `SettingsGateways.translation`：读配置 |
| `entry/src/main/ets/ui/debug/DebugInterfaceScreen.ets` | `loadEnv/refreshPrefs/refreshLog/prepareImportPath` + `loadDataWhenReady`（未就绪只置 pending，靠 `@StorageProp @Watch('onBootedChanged')` 事件驱动；无轮询、无订阅） |
| `entry/src/main/ets/ui/dict/rule/DictRuleScreen.ets` | `reload()`：数据加载 |
| `entry/src/main/ets/ui/highlightTagRule/HighlightTagRuleScreen.ets` | `reloadTags()/reloadRules()`：数据加载；`@StorageProp @Watch('onShelfRefreshTick')`（:68）是声明式状态绑定 |
| `entry/src/main/ets/ui/main/bookshelf/BookshelfViewModel.ets` | **仅注释提及**（:328/:347），无实体；`PersistentStorage.persistProp('shelfGroupFilter', 0)`（:353）由书架页调用，持久键无释放语义 |
| `entry/src/main/ets/ui/main/bookshelf/SelectionTagSheet.ets` | 2 处按 `initialCheckedMask` 算 `checked`：组件内赋值 |
| `entry/src/main/ets/ui/main/bookshelf/TagSettingsSheet.ets` | 2 处 `draft = tagName`：@State 赋值 |
| `entry/src/main/ets/ui/main/bookshelf/TagStrip.ets` | 2 处 `scroller.scrollToIndex`（组件内 Scroller） |
| `entry/src/main/ets/ui/main/explore/ExploreSourcePage.ets` | `init()`：DAO/use case 数据加载 |
| `entry/src/main/ets/ui/main/MainNavigator.ets` | **仅注释提及**（:13），无 `aboutToAppear` 实体；静态 `NavPathStack` 有 `bind/unbind` 对偶（:38/:42） |
| `entry/src/main/ets/ui/main/MainShell.ets` | 快照 + `publishShellState()`：AppStorage 标题/菜单键写入 |
| `entry/src/main/ets/ui/main/my/ContinueReadingCards.ets` | `itemsOverride` 快照或 `load()`；`@Prop @Watch('onRefreshTick')`（:121）声明式绑定 |
| `entry/src/main/ets/ui/main/my/MyScreen.ets` | 读 `appProvisionType` 门控调试入口 + `refreshStatus()`（viewModel 读） |
| `entry/src/main/ets/ui/main/routes/AboutRouteScreen.ets` | `loadInfo()`：bundleManager 读 |
| `entry/src/main/ets/ui/main/routes/ReplaceRulesRouteScreen.ets` | `loadRules()`：数据加载 |
| `entry/src/main/ets/ui/main/routes/SettingsRouteScreen.ets` | `ConfigNav.reset()`：AppStorage 路由键写入（对偶同 `ConfigSectionScreen`） |
| `entry/src/main/ets/ui/main/routes/TxtTocRuleRouteScreen.ets` | `MainNavigator.routeParam` 读 + `loadRules()` |
| `entry/src/main/ets/ui/main/search/GlobalSearchScreen.ets` | `AppStorage('searchEntryDomain')` 一次性键读写（:156 立即复位）+ 数据加载 |
| `entry/src/main/ets/ui/replace/edit/ReplaceEditScreen.ets` | `load()`：数据加载 |
| `entry/src/main/ets/ui/rss/article/RssArticlesView.ets` | `new RssArticlesModel(状态回调)` + `init/reload/refreshArticles`；`RssArticlesModel.ets` 无 `subscribe/register/.on(` |
| `entry/src/main/ets/ui/rss/article/RssSortView.ets` | `new RssSortModel(...)` + `initDataSource()`；无订阅 |
| `entry/src/main/ets/ui/rss/favorites/RssFavoritesView.ets` | `ensure()` + `new RssFavoritesModel(状态回调)` + `refresh()`；无订阅 |
| `entry/src/main/ets/ui/rss/read/RssReadView.ets` | `ensure()` + `new RssReadModel(状态回调)` + `init(args)`；无订阅 |
| `entry/src/main/ets/ui/rss/RssModule.ets` | **仅注释提及**（:12），无实体；`ensure()` 幂等装配静态单例（:35-45），无释放语义 |
| `entry/src/main/ets/ui/rss/source/edit/RssSourceEditView.ets` | `loadSource()`：数据加载 |
| `entry/src/main/ets/ui/rss/subscription/RuleSubScreen.ets` | `load()`：数据加载 |
| `entry/src/main/ets/ui/theme/ColorPalette.ets` | `syncFromColor()` + `@Prop @Watch('onColorPropChange'/'onBrushChanged')` 声明式同步：组件内赋值 |
| `entry/src/main/ets/ui/theme/ColorPickerSheet.ets` | `resetFromInitial()`：@State 赋值 |
| `entry/src/main/ets/ui/widget/components/CompactSettingItems.ets` | `dragValue = value`：@State 赋值 |
| `entry/src/main/ets/ui/widget/components/LoadMoreFooter.ets` | `maybeAutoLoad()` → `onLoadMore()` 回调：无定时器 |
| `entry/src/main/ets/ui/widget/components/SettingRows.ets` | `dragValue = value`：@State 赋值 |
| `entry/src/main/ets/ui/book/video/VideoSettingsPanel.ets` | `aboutToAppear`(:136-148) 只读偏好（speedIndex/autoPlay/startFull/danmakuShow/floatingEnabled）；全文件副作用关键词 0 命中。**2026-12-16 补登记**（main 新增文件，不在原 76 名单内） |

## 2. B 桶｜有副作用清单（3 文件；① ② 已修、③ 已收）

| 文件 | 副作用类型 | 现状 | 建议收口点 | 依据（实测） |
|---|---|---|---|---|
| `entry/src/main/ets/ui/main/FloatingTabBar.ets` | 控制器↔共享 Scroller 绑定 | **已修**（2026-12-16） | 已补 `aboutToDisappear`：`this.controller.unbindScroller(ShellScroller.scroller)`（`FloatingTabBar.ets:109-120`，与 `bound` 标记同源判定） | 原依据：`aboutToAppear`(:105) → `tryBindScroller()`(:124) 循环 `controller.bindScroller(i, ShellScroller.scroller)`；SDK `@hms.hds.hdsBaseComponent.d.ets:5825` 定义 `bindScroller`、`:5835` 定义 `unbindScroller(scroller)`，`:5823` 注释原文 `@see unbindScroller should be called afterwards to unbind scroller` |
| `entry/src/main/ets/ui/widget/components/SearchableSetting.ets` | 一次性定时器（高亮复位） | **已修**（2026-12-16） | 已存 timer id（`SearchableSetting.ets:72-73`）并在 `aboutToDisappear` `clearTimeout`（`:87-93`）；`tryLocate` 挂新表前先清旧 id（`:115-122`） | 原依据：`aboutToAppear`(:83) → `tryLocate()` → `setTimeout(..., highlightMs)`（改前 :105）：id 未保存、无清除路径 |
| `entry/src/main/ets/ui/debug/CmpPilotScreen.ets` | 原生控制器句柄（NAPI） | **已收**（非 `aboutToDisappear`；2026-12-16 按 SDK d.ts 求证） | `onPageHide`（`CmpPilotScreen.ets:45-47`）；**SDK 无显式释放**：公开接口 `ArkUIViewController` 无 release/dispose/close，`aboutToDisappear`/`onSurfaceDestroyed` 属 `InternalArkUIViewController`（非工厂返回类型）→ 调用方无显式释放可调 | 建：`CmpPilotScreen.ets:19`；类型链：`entry/src/main/cpp/types/libentry/Index.d.ts:3` → `cmp/ohpm/@cpf-kmp-cmp/compose/src/main/cpp/types/libcompose_arkui_utils/Index.d.ts:18-42`（公开）/ `:44-134`（Internal）；登记：`entry/src/main/ets/ui/debug/PORTING.md` |

B 桶按类型小计：绑定型 **1**（`FloatingTabBar`）、定时器型 **1**（`SearchableSetting`）、原生句柄型 **1**（`CmpPilotScreen`，已收）。

## 3. 复算收口判据

- **2026-12-16 收口后（当前）**：`comm -23`（**75** 文件）= A 桶 **74** + `ui/debug/CmpPilotScreen.ets`（已收，非 `aboutToDisappear`），**未分类 = 0**（下方自检 exit 0）。① ② 补 `aboutToDisappear` 后已离开 `comm -23`；新出现的 `VideoSettingsPanel` 已判定入 A 桶。
- **若要卡面字面判据（`comm -23` 只剩 A 桶）**：需给 `CmpPilotScreen` 补 `aboutToDisappear`——但 SDK 公开面无释放成员、该钩子不在工厂返回类型上，**该补法无 SDK 依据**；本页不代裁。
- 机械自检（仓根执行；`node ≥18`）：

```bash
node -e '
const {spawnSync}=require("child_process"), fs=require("fs");
const g=a=>spawnSync("git",["grep","-l",a,"--","*.ets"],{encoding:"utf8"}).stdout.trim().split("\n").filter(Boolean).sort();
const onlyOpen=g("aboutToAppear").filter(f=>!g("aboutToDisappear").includes(f));
const reg=[...fs.readFileSync("docs/facts/lifecycle-no-side-effect.md","utf8").matchAll(/^\| `([^`]+)`/gm)].map(m=>m[1]).sort();
const un=onlyOpen.filter(f=>!reg.includes(f));
console.log("onlyOpen="+onlyOpen.length+" registered="+reg.length+" unclassified="+un.length);
if(un.length||onlyOpen.length!==75){console.error(un.join("\n"));process.exit(1);}
}'
```

## 4. 未解决项

1. B 桶 ① ② 已修（2026-12-16，`fix/issue-54-bbucket`）：`FloatingTabBar.ets:109-120` 解绑、`SearchableSetting.ets:87-93` 清定时器；③ `CmpPilotScreen` 按 SDK d.ts 求证为「SDK 无显式释放，`onPageHide` 收口已足」（登记 `entry/src/main/ets/ui/debug/PORTING.md`）。另：基线 `d88a879` 比登记时多 1 个新文件（`VideoSettingsPanel`），已补判定入 A 桶（§1 末行）；③ 的注释刻意不写钩子字面名，避免注释本身把文件「算成」有销毁钩子。
2. `CmpPilotScreen` 的原生控制器是否需要在设备上进一步释放：**本轮只做静态 d.ts 求证，未做设备点检**。
3. 卡面点名的 `view/ReaderView.ets` 缺口**已不复现**：该文件现有 `aboutToDisappear`（`view/ReaderView.ets:420`），故不在 `comm -23` 中；其收尾内容（存进度/停自动翻页）本轮未复核。
4. 判定面是「`aboutToAppear` 的同步直接调用链」，**异步续跑**（`await` 之后的注册）不在本轮口径内；若后续要做运行时口径，需另开卡。
5. `docs/lifecycle-mapping.md` §4 的 68/11/58 是 2026-12-02 快照，本页不改它（只加指针）；最新读数以本页为准。
