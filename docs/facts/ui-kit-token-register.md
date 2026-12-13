# 2B-1（ui/** + pages）令牌迁移：读数与留档清单

日期：2026-12-05｜分支 `feat/arkui-kit-sync`（工作树 `.dsh-ops/worktrees/uikit-b2`）｜状态：**实测**
## 0. 命名约定（2026-12-05 Lead 裁定，全仓统一）

本仓旧 `entry/src/main/ets/view/Theme.ets` 也导出 `AppTheme`，与 kit 的 `AppTheme` **同名**，同文件同时引用会 `Duplicate identifier 'AppTheme'`，
或让编译器解析到旧类而报 `Property 'spacing'/'scheme'/'radius' does not exist on type 'typeof AppTheme'`（实测 2B-1 首轮 260 条错误全此一根因）。

**迁移期一律用别名**：`import { AppTheme as KitTheme } from '@arkui-kit/md3';`，调用写 `KitTheme.spacing.md` / `KitTheme.scheme(this.kitRevision).background` / `KitTheme.radius.md`。
旧 `view/Theme.ets#AppTheme` **本批不动**（随 2C `view/**` 一起收）；2C 删掉旧类后可选择性回正名，回正时连同删除日期一起记在此处。

判据：`node scripts/check-ui-kit.mjs`、`node scripts/check-no-dup.mjs`、`git diff --check` 全绿；**构建与安装由 Lead 执行**（本轮不做模拟器/真机验证）。原判据首项 `node scripts/migrate-ui-tokens.mjs`（映射表在脚本里）已随 md3 包移除（issue #184）+ W4-v2 收口批（issue #183，2026-12-13）删除：迁移器输入面归零后不保留死脚本。

## 1. 迁了什么（只改取值表达式，不改布局）

| 旧引用 | 新写法 | 依据（kit 源 `kit/src/main/ets/theme/AppTheme.ets`） |
|---|---|---|
旧类 import 有两种相对写法：`'/…/view/Theme'`（跨目录）与 `'./Theme'`（`view/**` 同目录）。迁移器**两种都必须认**，否则会把旧类独有的 `AppTheme.colorsOf` 误改成 `KitTheme.colorsOf`（2B-2 首轮实测 2 条 `Property 'colorsOf' does not exist`，即此因；`./Theme` 形态当时未被识别）。
| `HosColors.<槽>` | `AppTheme.scheme(this.kitRevision).<kit 角色>`（并给所在 struct 补 `@StorageProp('md3.revision') kitRevision`） | `KitColorScheme` 47 角色 |
| `HosSpacing.xs/sm/md/lg` | `AppTheme.spacing.xs/sm/md/lg` | `SPACING={xs4,sm8,md12,lg16,xl24,xxl32}`，四档值相等 |
| `HosRadius.lg/grid/icon` | `AppTheme.radius.lg/md/sm` | `RADIUS={none0,xs4,sm8,md12,lg16,xl28,full9999}` |
| `.margin(4)` / `.borderRadius(4)` | `AppTheme.spacing.xs` / `AppTheme.radius.xs` | 同上（4vp） |

**不迁**：`HosType.*`（kit 字号是固定 vp，不随系统字体缩放；迁了等于关掉无障碍缩放——留给字号策略单独定案）、`WidgetColors.of`（小组件调色板语义），以及 kit 无同值/同语义档的槽位（见 §3）。

## 2. 波次读数

| 波次 | 文件 | HosColors→scheme | Spacing→spacing | Radius→radius |
|---|---|---|---|---|
| `ui/main` | 14 | 48 | 22 | 5 |
| `ui/book` | 39 | 440 | 271 | 28 |
| `ui/config` | 6 | 2 | 21 | 4 |
| `ui/rss` | 8 | 43 | 57 | 5 |
| `ui/widget` | 12 | 14 | 39 | 5 |
| `ui/ai` | 8 | 4 | 16 | 0 |
| `ui/theme` | 2 | 1 | 0 | 0 |
| **合计** | **107** | **552** | **426** | **47** |

门禁：`check-ui-kit` → hex 108 / dimen 287 / colorEnum 2 / radius 54（4 族均未上涨）；`check-no-dup` → PASS（29 族）；`git diff --stat` → 107 files changed。

## 3. hex 为什么没降（不是漏做）

ui + pages 里剩下的 hex 全是**运行时色**，kit 没有对应语义：封面取色（`BookInfoScreen`）、图像遮罩白/黑半透明（`MangaReaderView`）、封面占位 6 色轮转（`ExploreShowScreen`）、EYE 护眼 8 色（`WidgetTheme`）、颜色选择器用户自选（`ColorPalette`/`ColorPickerSheet`）。按纪律「不许硬套」，全部留档（见下表）。

## 留档清单（按 slot 分组，可整段并入 `docs/known-deviations.md`）

### WidgetColors.of（70 处）

为什么没有对应档：小组件调色板访问器（WidgetTheme 的 EYE/明暗档），kit 无小组件语义

位置：`ui/common/theme/icons/HosIcon.ets:9`、`ui/main/bookshelf/BookItem.ets:50`、`ui/main/bookshelf/BookItem.ets:165`、`ui/main/bookshelf/BookshelfScreen.ets:46`、`ui/main/bookshelf/BookshelfScreen.ets:217`、`ui/main/explore/ExploreRouteScreen.ets:68`、`ui/main/explore/ExploreShowScreen.ets:68`、`ui/main/home/HomeRouteScreen.ets:84`、`ui/main/my/MyScreen.ets:71`、`ui/main/routes/AboutRouteScreen.ets:42`、`ui/main/routes/AllBookmarkRouteScreen.ets:79`、`ui/main/routes/BackupRouteScreen.ets:180`、`ui/main/routes/FeatureUnavailableScreen.ets:33`、`ui/main/routes/FileManageRouteScreen.ets:74`、`ui/theme/HosTokens.ets:18`、`ui/widget/components/AppAlertDialog.ets:49`、`ui/widget/components/AppCheckbox.ets:33`、`ui/widget/components/AppCheckbox.ets:79`、`ui/widget/components/AppFloatingActionButton.ets:34`、`ui/widget/components/AppIcon.ets:50`、`ui/widget/components/AppModalBottomSheet.ets:51`、`ui/widget/components/AppScaffold.ets:40`、`ui/widget/components/AppTabRow.ets:19`、`ui/widget/components/AppText.ets:39`、`ui/widget/components/AppTextField.ets:29`、`ui/widget/components/Buttons.ets:38`、`ui/widget/components/Buttons.ets:78`、`ui/widget/components/Buttons.ets:119`、`ui/widget/components/Buttons.ets:159`、`ui/widget/components/Buttons.ets:198`、`ui/widget/components/Buttons.ets:238`、`ui/widget/components/Buttons.ets:268`、`ui/widget/components/Cards.ets:39`、`ui/widget/components/Cards.ets:75`、`ui/widget/components/Cards.ets:105`、`ui/widget/components/Cards.ets:144`、`ui/widget/components/CompactSettingItems.ets:32`、`ui/widget/components/CompactSettingItems.ets:96`、`ui/widget/components/CompactSettingItems.ets:158`、`ui/widget/components/CompactSettingItems.ets:260`、`ui/widget/components/EmptyMessage.ets:22`、`ui/widget/components/ListScaffold.ets:88`、`ui/widget/components/LoadMoreFooter.ets:48`、`ui/widget/components/ProgressIndicators.ets:29`、`ui/widget/components/ProgressIndicators.ets:54`、`ui/widget/components/ProgressIndicators.ets:72`、`ui/widget/components/RoundDropdownMenu.ets:77`、`ui/widget/components/RoundDropdownMenu.ets:123`、`ui/widget/components/SearchableSetting.ets:92`、`ui/widget/components/SearchableSetting.ets:196`、`ui/widget/components/SearchBars.ets:40`、`ui/widget/components/SearchBars.ets:130`、`ui/widget/components/SearchBars.ets:179`、`ui/widget/components/SectionBits.ets:22`、`ui/widget/components/SectionBits.ets:46`、`ui/widget/components/SettingRows.ets:36`、`ui/widget/components/SettingRows.ets:144`、`ui/widget/components/SettingRows.ets:238`、`ui/widget/components/SplicedColumnGroup.ets:31`、`ui/widget/components/SplicedColumnGroup.ets:62`、`ui/widget/components/TinySettingItems.ets:51`、`ui/widget/components/TinySettingItems.ets:141`、`ui/widget/components/TinySettingItems.ets:204`、`ui/widget/components/TinySettingItems.ets:267`、`ui/widget/components/TinySettingItems.ets:364`、`ui/widget/components/TinySettingItems.ets:437`、`ui/widget/components/TopBar.ets:25`、`ui/widget/components/TopBar.ets:53`、`ui/widget/components/TopBar.ets:83`、`ui/widget/components/TopBar.ets:132`

### HosRadius.card（65 处）

为什么没有对应档：系统 $r(corner_radius_card)=24vp，kit 无 24 档（md16/xl28）

位置：`ui/ai/chat/AiChatScreen.ets:114`、`ui/book/audio/AudioPlayScreen.ets:386`、`ui/book/cache/manage/BookCacheManageScreen.ets:301`、`ui/book/cache/manage/BookCacheManageScreen.ets:390`、`ui/book/cache/manage/BookCacheManageScreen.ets:396`、`ui/book/import/RemoteBookScreen.ets:199`、`ui/book/info/BookInfoScreen.ets:536`、`ui/book/info/BookInfoScreen.ets:605`、`ui/book/info/BookInfoScreen.ets:659`、`ui/book/info/BookInfoScreen.ets:682`、`ui/book/info/BookInfoScreen.ets:725`、`ui/book/info/BookInfoScreen.ets:808`、`ui/book/knowledge/BookCharacterScreens.ets:194`、`ui/book/knowledge/BookCharacterScreens.ets:835`、`ui/book/knowledge/BookEventScreens.ets:127`、`ui/book/knowledge/BookKnowledgeScreens.ets:128`、`ui/book/knowledge/KnowledgeSharedComponents.ets:35`、`ui/book/manga/MangaSettingsView.ets:407`、`ui/book/readaloud/cast/CastEffectBgmScreen.ets:240`、`ui/book/readaloud/cast/CastEffectBgmScreen.ets:286`、`ui/book/readaloud/cast/CastRoleListScreen.ets:345`、`ui/book/readaloud/cast/CastRoleListScreen.ets:437`、`ui/book/readaloud/cast/CastVoicePoolScreen.ets:294`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:277`、`ui/book/readaloud/cast/RegexCastRuleScreen.ets:244`、`ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets:241`、`ui/book/readaloud/ReadAloudRouteScreen.ets:371`、`ui/book/readaloud/ReadAloudRouteScreen.ets:423`、`ui/book/readaloud/ReadAloudRouteScreen.ets:454`、`ui/book/readaloud/ReadAloudRouteScreen.ets:485`、`ui/book/readaloud/ReadAloudRouteScreen.ets:525`、`ui/book/readaloud/ReadAloudRouteScreen.ets:681`、`ui/book/readaloud/ReadAloudRouteScreen.ets:734`、`ui/book/readRecord/ReadRecordCharts.ets:58`、`ui/book/readRecord/ReadRecordCharts.ets:163`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:245`、`ui/book/readRecord/ReadRecordScreen.ets:381`、`ui/book/search/BookSearchScreen.ets:199`、`ui/book/search/BookSearchScreen.ets:484`、`ui/book/source/edit/BookSourceEditView.ets:340`、`ui/book/source/edit/BookSourceEditView.ets:553`、`ui/book/source/manage/BookSourceManageView.ets:1202`、`ui/main/bookshelf/BookshelfScreen.ets:894`、`ui/main/explore/ExploreRouteScreen.ets:313`、`ui/main/home/HomeRouteScreen.ets:214`、`ui/main/home/HomeRouteScreen.ets:268`、`ui/main/home/HomeRouteScreen.ets:301`、`ui/main/home/HomeRouteScreen.ets:414`、`ui/main/my/MyScreen.ets:149`、`ui/main/my/MyScreen.ets:204`、`ui/main/my/MyScreen.ets:268`、`ui/main/routes/BackupRouteScreen.ets:254`、`ui/main/routes/FeatureUnavailableScreen.ets:72`、`ui/main/routes/FeatureUnavailableScreen.ets:104`、`ui/rss/favorites/RssFavoritesView.ets:477`、`ui/widget/components/AppCheckbox.ets:114`、`ui/widget/components/Buttons.ets:276`、`ui/widget/components/TinySettingItems.ets:116`、`ui/widget/components/TinySettingItems.ets:179`、`ui/widget/components/TinySettingItems.ets:240`、`ui/widget/components/TinySettingItems.ets:340`、`ui/widget/components/TinySettingItems.ets:412`、`ui/widget/components/TinySettingItems.ets:477`、`ui/widget/WidgetGalleryScreen.ets:544`、`ui/widget/WidgetTheme.ets:127`

### HosColors.componentNormal（57 处）

为什么没有对应档：kit 47 角色无「组件常态底」；surfaceContainerHigh 属容器层级，语义不同

位置：`ui/book/cache/manage/BookCacheManageScreen.ets:349`、`ui/book/cache/manage/BookCacheManageScreen.ets:376`、`ui/book/cache/manage/BookCacheManageScreen.ets:406`、`ui/book/cache/manage/BookCacheManageScreen.ets:420`、`ui/book/cache/manage/BookCacheManageScreen.ets:428`、`ui/book/import/ImportBookScreen.ets:384`、`ui/book/info/BookInfoScreen.ets:535`、`ui/book/info/BookInfoScreen.ets:708`、`ui/book/info/BookInfoSheets.ets:156`、`ui/book/info/BookInfoSheets.ets:402`、`ui/book/info/BookInfoSheets.ets:456`、`ui/book/knowledge/BookCharacterScreens.ets:121`、`ui/book/knowledge/BookCharacterScreens.ets:136`、`ui/book/knowledge/BookCharacterScreens.ets:142`、`ui/book/knowledge/BookCharacterScreens.ets:418`、`ui/book/knowledge/BookCharacterScreens.ets:431`、`ui/book/knowledge/BookCharacterScreens.ets:444`、`ui/book/knowledge/BookCharacterScreens.ets:505`、`ui/book/knowledge/BookCharacterScreens.ets:699`、`ui/book/knowledge/BookEventScreens.ets:307`、`ui/book/knowledge/BookKnowledgeRouteScreen.ets:51`、`ui/book/knowledge/BookKnowledgeRouteScreen.ets:61`、`ui/book/knowledge/BookKnowledgeRouteScreen.ets:71`、`ui/book/knowledge/BookKnowledgeScreens.ets:91`、`ui/book/knowledge/BookKnowledgeScreens.ets:330`、`ui/book/knowledge/KnowledgeSharedComponents.ets:34`、`ui/book/knowledge/KnowledgeSharedComponents.ets:191`、`ui/book/manage/BookshelfManageScreen.ets:204`、`ui/book/manage/BookshelfManageScreen.ets:224`、`ui/book/manage/BookshelfManageScreen.ets:241`、`ui/book/manage/BookshelfManageScreen.ets:251`、`ui/book/manage/BookshelfManageScreen.ets:261`、`ui/book/manage/BookshelfManageScreen.ets:354`、`ui/book/manage/BookshelfManageScreen.ets:364`、`ui/book/manage/BookshelfManageScreen.ets:497`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:276`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:322`、`ui/book/readRecord/ReadRecordCharts.ets:133`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:111`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:152`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:166`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:181`、`ui/book/readRecord/ReadRecordScreen.ets:289`、`ui/book/readRecord/ReadRecordScreen.ets:309`、`ui/book/readRecord/ReadRecordScreen.ets:338`、`ui/book/source/debug/BookSourceDebugScreen.ets:242`、`ui/book/source/debug/BookSourceDebugScreen.ets:394`、`ui/book/source/debug/BookSourceDebugScreen.ets:405`、`ui/book/video/VideoPlayerScreen.ets:243`、`ui/browser/WebViewRouteScreen.ets:160`、`ui/main/explore/ExploreRouteScreen.ets:227`、`ui/main/my/MyScreen.ets:126`、`ui/main/my/MyScreen.ets:135`、`ui/main/routes/BackupRouteScreen.ets:224`、`ui/rss/source/debug/RssSourceDebugScreen.ets:349`、`ui/rss/source/debug/RssSourceDebugScreen.ets:360`、`ui/rss/subscription/RuleSubScreen.ets:327`

### HosColors.warning（39 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：pages/Index.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`pages/Index.ets:121`、`ui/book/cache/manage/BookCacheManageScreen.ets:288`、`ui/book/import/RemoteBookScreen.ets:190`、`ui/book/import/RemoteBookScreen.ets:325`、`ui/book/info/BookInfoScreen.ets:592`、`ui/book/info/BookInfoSheets.ets:302`、`ui/book/info/BookInfoSheets.ets:464`、`ui/book/knowledge/BookCharacterScreens.ets:513`、`ui/book/knowledge/BookCharacterScreens.ets:709`、`ui/book/knowledge/BookKnowledgeScreens.ets:315`、`ui/book/knowledge/BookKnowledgeScreens.ets:441`、`ui/book/manage/BookshelfManageScreen.ets:159`、`ui/book/manage/BookshelfManageScreen.ets:346`、`ui/book/readaloud/cast/CastRoleListScreen.ets:420`、`ui/book/readaloud/cast/CastVoicePoolScreen.ets:254`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:297`、`ui/book/readaloud/cast/RegexCastRuleScreen.ets:216`、`ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets:213`、`ui/book/readRecord/ReadRecordScreen.ets:223`、`ui/book/readRecord/ReadRecordScreen.ets:299`、`ui/book/readRecord/ReadRecordScreen.ets:648`、`ui/book/search/BookSearchRouteScreen.ets:133`、`ui/book/search/BookSearchScreen.ets:27`、`ui/book/search/InBookSearchSheet.ets:133`、`ui/book/source/debug/BookSourceDebugScreen.ets:258`、`ui/book/source/manage/BookSourceManageView.ets:59`、`ui/book/source/manage/BookSourceManageView.ets:915`、`ui/common/theme/SettingsTheme.ets:69`、`ui/config/ai/AiProviderEditScreen.ets:487`、`ui/dict/rule/DictRuleScreen.ets:250`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:232`、`ui/main/routes/AllBookmarkRouteScreen.ets:350`、`ui/rss/favorites/RssFavoritesView.ets:23`、`ui/rss/source/debug/RssSourceDebugScreen.ets:233`、`ui/rss/source/edit/RssSourceEditView.ets:21`、`ui/rss/source/RssSourceView.ets:25`、`ui/rss/subscription/RuleSubScreen.ets:405`、`ui/rss/subscription/RuleSubScreen.ets:485`、`ui/widget/WidgetTheme.ets:41`

### HosRadius.button（34 处）

为什么没有对应档：系统 20vp，kit 无 20 档

位置：`ui/about/CrashReportScreen.ets:106`、`ui/about/CrashReportScreen.ets:117`、`ui/ai/AiTaskResultSheet.ets:61`、`ui/book/audio/AudioPlayScreen.ets:470`、`ui/book/import/ImportBookScreen.ets:385`、`ui/book/import/ImportBookScreen.ets:443`、`ui/book/info/edit/BookInfoEditScreen.ets:458`、`ui/book/info/edit/BookInfoEditScreen.ets:470`、`ui/book/knowledge/BookCharacterScreens.ets:134`、`ui/book/knowledge/BookCharacterScreens.ets:141`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:311`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:323`、`ui/book/search/BookSearchScreen.ets:132`、`ui/book/search/BookSearchScreen.ets:145`、`ui/book/search/InBookSearchSheet.ets:96`、`ui/book/search/InBookSearchSheet.ets:109`、`ui/book/searchContent/SearchContentScreen.ets:386`、`ui/book/source/debug/BookSourceDebugScreen.ets:395`、`ui/book/source/debug/BookSourceDebugScreen.ets:406`、`ui/book/source/edit/BookSourceEditView.ets:607`、`ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets:491`、`ui/book/video/VideoPlayerScreen.ets:229`、`ui/main/explore/ExploreShowScreen.ets:196`、`ui/main/explore/ExploreShowScreen.ets:216`、`ui/rss/source/debug/RssSourceDebugScreen.ets:350`、`ui/rss/source/debug/RssSourceDebugScreen.ets:361`、`ui/widget/components/AppAlertDialog.ets:97`、`ui/widget/components/AppAlertDialog.ets:119`、`ui/widget/components/SearchBars.ets:59`、`ui/widget/components/SearchBars.ets:98`、`ui/widget/components/SearchBars.ets:165`、`ui/widget/components/TopBar.ets:35`、`ui/widget/components/TopBar.ets:63`、`ui/widget/WidgetTheme.ets:128`

### HosColors.textFieldBackground（21 处）

为什么没有对应档：kit 无输入框专用底（surfaceContainerHighest 属容器层级）

位置：`ui/book/import/ImportBookScreen.ets:361`、`ui/book/import/RemoteBookScreen.ets:227`、`ui/book/import/RemoteBookScreen.ets:237`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:196`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:215`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:234`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:253`、`ui/book/source/debug/BookSourceDebugScreen.ets:338`、`ui/dict/rule/DictRuleScreen.ets:174`、`ui/dict/rule/DictRuleScreen.ets:183`、`ui/dict/rule/DictRuleScreen.ets:192`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:156`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:165`、`ui/replace/edit/ReplaceEditScreen.ets:177`、`ui/replace/edit/ReplaceEditScreen.ets:187`、`ui/replace/edit/ReplaceEditScreen.ets:197`、`ui/replace/edit/ReplaceEditScreen.ets:207`、`ui/rss/source/debug/RssSourceDebugScreen.ets:302`、`ui/rss/subscription/RuleSubScreen.ets:306`、`ui/rss/subscription/RuleSubScreen.ets:316`、`ui/rss/subscription/RuleSubScreen.ets:469`

### HosRadius.textField（21 处）

为什么没有对应档：系统 20vp，kit 无 20 档

位置：`ui/book/import/ImportBookScreen.ets:362`、`ui/book/import/RemoteBookScreen.ets:228`、`ui/book/import/RemoteBookScreen.ets:238`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:197`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:216`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:235`、`ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets:254`、`ui/book/source/debug/BookSourceDebugScreen.ets:339`、`ui/dict/rule/DictRuleScreen.ets:175`、`ui/dict/rule/DictRuleScreen.ets:184`、`ui/dict/rule/DictRuleScreen.ets:193`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:157`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:166`、`ui/replace/edit/ReplaceEditScreen.ets:178`、`ui/replace/edit/ReplaceEditScreen.ets:188`、`ui/replace/edit/ReplaceEditScreen.ets:198`、`ui/replace/edit/ReplaceEditScreen.ets:208`、`ui/rss/source/debug/RssSourceDebugScreen.ets:303`、`ui/rss/subscription/RuleSubScreen.ets:307`、`ui/rss/subscription/RuleSubScreen.ets:317`、`ui/rss/subscription/RuleSubScreen.ets:470`

### HosColors.maskLight（18 处）

为什么没有对应档：半透明遮罩（色值带 alpha），kit 角色均为不透明

位置：`ui/book/cache/manage/BookCacheManageScreen.ets:479`、`ui/book/info/BookInfoScreen.ets:730`、`ui/book/knowledge/BookCharacterScreens.ets:737`、`ui/book/manage/BookshelfManageScreen.ets:560`、`ui/book/readRecord/ReadRecordOverviewScreen.ets:286`、`ui/book/readRecord/ReadRecordScreen.ets:721`、`ui/book/source/edit/BookSourceEditView.ets:625`、`ui/book/source/manage/BookSourceManageView.ets:1373`、`ui/book/source/manage/BookSourceManageView.ets:1382`、`ui/book/source/manage/BookSourceManageView.ets:1391`、`ui/book/source/manage/BookSourceManageView.ets:1400`、`ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets:448`、`ui/config/coverConfig/CoverAlbumManageScreen.ets:524`、`ui/main/routes/BackupRouteScreen.ets:277`、`ui/rss/favorites/RssFavoritesView.ets:525`、`ui/theme/ColorPickerSheet.ets:128`、`ui/widget/components/AppAlertDialog.ets:58`、`ui/widget/components/AppModalBottomSheet.ets:61`

### HosColors.transparent（14 处）

为什么没有对应档：Color.Transparent 直用，不是主题色

位置：`ui/book/readaloud/ReadAloudRouteScreen.ets:380`、`ui/book/readaloud/ReadAloudRouteScreen.ets:717`、`ui/book/readaloud/ReadAloudRouteScreen.ets:855`、`ui/common/settings/ColorRow.ets:43`、`ui/config/ai/AiPromptConfigScreen.ets:156`、`ui/config/ai/AiProviderEditScreen.ets:488`、`ui/theme/HosTokens.ets:38`、`ui/theme/HosTokens.ets:127`、`ui/widget/components/AppCheckbox.ets:42`、`ui/widget/components/ListScaffold.ets:101`、`ui/widget/components/SearchableSetting.ets:118`、`ui/widget/components/SearchBars.ets:79`、`ui/widget/components/SearchBars.ets:142`、`ui/widget/components/SplicedColumnGroup.ets:48`

### HosRadius.smallButton（9 处）

为什么没有对应档：系统 14vp，kit 无 14 档

位置：`ui/book/search/BookSearchScreen.ets:277`、`ui/book/source/debug/BookSourceDebugScreen.ets:243`、`ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets:442`、`ui/book/video/VideoPlayerScreen.ets:244`、`ui/config/coverConfig/CoverAlbumManageScreen.ets:379`、`ui/config/coverConfig/CoverAlbumManageScreen.ets:518`、`ui/config/themeManage/ThemeManageScreen.ets:626`、`ui/main/bookshelf/BookshelfScreen.ets:867`、`ui/rss/subscription/RuleSubScreen.ets:328`

### HosSpacing.rowVertical（6 处）

为什么没有对应档：行上下内边距=14vp，kit 无 14 档（md12/lg16）

位置：`ui/common/settings/ColorRow.ets:101`、`ui/common/settings/ColorRow.ets:102`、`ui/common/settings/SliderRow.ets:93`、`ui/common/settings/SliderRow.ets:94`、`ui/common/settings/SwitchRow.ets:73`、`ui/common/settings/SwitchRow.ets:74`

### HosColors.emphasize（5 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：pages/Index.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`pages/Index.ets:114`、`ui/common/theme/SettingsTheme.ets:82`、`ui/common/theme/SettingsTheme.ets:84`、`ui/theme/HosTokens.ets:40`、`ui/widget/WidgetTheme.ets:39`

### HosColors.background（5 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：pages/Index.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`pages/Index.ets:129`、`pages/Index.ets:135`、`ui/common/theme/SettingsTheme.ets:44`、`ui/common/theme/SettingsTheme.ets:49`、`ui/widget/WidgetTheme.ets:34`

### HosColors.textSecondary（3 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：pages/Index.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`pages/Index.ets:117`、`ui/common/theme/SettingsTheme.ets:79`、`ui/widget/WidgetTheme.ets:38`

### HosColors.maskThick（3 处）

为什么没有对应档：半透明遮罩（色值带 alpha）

位置：`ui/book/manga/MangaReaderView.ets:684`、`ui/book/manga/MangaReaderView.ets:762`、`ui/config/coverConfig/CoverAlbumManageScreen.ets:458`

### HosColors.textPrimary（3 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/common/theme/SettingsTheme.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/common/theme/SettingsTheme.ets:74`、`ui/theme/HosTokens.ets:21`、`ui/widget/WidgetTheme.ets:37`

### HosSpacing.xxl（2 处）

为什么没有对应档：HosSpacing.xxl=24vp，kit.xxl=32vp

位置：`ui/book/audio/AudioPlayScreen.ets:468`、`ui/book/import/RemoteBookScreen.ets:332`

### HosColors.maskRegular（2 处）

为什么没有对应档：半透明遮罩（色值带 alpha）

位置：`ui/book/manga/MangaReaderView.ets:840`、`ui/book/manga/MangaReaderView.ets:866`

### HosColors.surface（2 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/common/theme/SettingsTheme.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/common/theme/SettingsTheme.ets:54`、`ui/widget/WidgetTheme.ets:35`

### HosColors.surfaceContainerLow（2 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/common/theme/SettingsTheme.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/common/theme/SettingsTheme.ets:59`、`ui/widget/WidgetTheme.ets:36`

### HosColors.separator（2 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/common/theme/SettingsTheme.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/common/theme/SettingsTheme.ets:64`、`ui/widget/WidgetTheme.ets:40`

### HosSpacing.xl（2 处）

为什么没有对应档：HosSpacing.xl=20vp，kit.xl=24vp，值不等

位置：`ui/dict/rule/DictRuleScreen.ets:218`、`ui/highlightTagRule/HighlightTagRuleScreen.ets:191`

### HosColors.success（2 处）

为什么没有对应档：kit 色板无 success 角色

位置：`ui/main/explore/ExploreRouteScreen.ets:179`、`ui/theme/HosTokens.ets:36`

### HosSpacing.sectionGap（1 处）

为什么没有对应档：组间距=12vp（与 kit.md 同值但语义是组间距，暂按留档复核）

位置：`ui/common/scaffold/PageScaffold.ets:72`

### HosColors.mask（1 处）

为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/theme/HosTokens.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/theme/HosTokens.ets:33`

### HosRadius.dialog（1 处）

---

## 4. 2B-2（`view/**` + `pages/**`）增补

### 4.1 迁了什么

| 位置 | 原写法 | 新写法 | 依据 |
|---|---|---|---|
| `view/Theme.ets` 明/暗两档（10 处 hex） | `#F5F5F3 / #1B1B1B / #8A8A8A / #FFFFFF / #C0633F`（及暗色 5 色） | `KitTheme.scheme(rev).background / onSurface / onSurfaceVariant / surface / primary` | kit `KitColorScheme` 角色同义（见 §0：kit import 走 `KitTheme` 别名） |
| `view/ReplaceRuleView.ets:374`、`view/SettingsSheet.ets:732` | `'#FFFFFF'`（强调色/选中 chip 上的文字） | `KitTheme.scheme(this.kitRevision).onPrimary` | 底色即 `primary/accent`，文字角色是 onPrimary |
| `view/**` 的 `.padding(N)` / `.margin(N)` / `.borderRadius(N)` | 12/16/24/8/4 与 0/4/8/12/16 字面量 | `KitTheme.spacing.*` / `KitTheme.radius.*` | 值相等才换（kit `SPACING={4,8,12,16,24,32}`、`RADIUS={0,4,8,12,16,28,9999}`） |

**没删 `view/Theme.ets`**：它是撞名旧类，2C 才删；本批只改它自己的取色来源。
静态类拿不到 `@StorageProp`，所以 `colorsOf()` 里读的是 `AppStorage.get('md3.revision')` 快照（非响应式），已在文件头注明，随 2C 删除消失。

### 4.2 读数（2B-2 单独 / 与 2B-1 累计）

| 指标 | 2B-2 前 | 2B-2 后 |
|---|---|---|
| `check-ui-kit` hex | 108 | **96** |
| `check-ui-kit` dimen | 287 | **282** |
| `check-ui-kit` colorEnum | 2 | 2（无变化） |
| `check-ui-kit` radius | 52 | **49** |
| `KitTheme.scheme(` | 659 | **663** |
| `KitTheme.spacing.` | 639 | **644** |
| `KitTheme.radius.` | 52 | **55** |

`pages/Index.ets` 的 4 处 `HosColors` 已在 2B-1 顺带迁完（PR 正文记「2B-1 提前落一半」），本批只留下 `:123 HosColors.warning`（warning 无 kit 角色，见 §3）。

### 4.3 2B-2 留档（为什么 hex 没有清零）

| 位置 | 现值 | 为什么没有对应档 |
|---|---|---|
| `view/SettingsSheet.ets:89-118`（21 处） | `#F5F5F3 #EEEEEE #EEE8D5 #CCE8CF #DCE3EA #E8E3DA` / `#000000 #121212 #1E1E1E #1A1B26 #10221C` / `#3E3D3B #000000 #2B3A2B #5C4B37 #13386B` / `#ADADAD #E4E4E4 #8C8C8C #BFCBAD #C9A86A` | 阅读器的**底色主题包**（纸张/护眼/暗色正文色预设，用户可选的阅读配色），是产品配置数据不是主题取色；kit 47 角色只有一组语义色，没有「阅读主题包」概念 |
| `view/Theme.ets:37-41`（5 处） | `#CCE8CF #2B3A2B #5F6E5F #DBEFDE #4C7A4C` | 护眼档（`ReadTheme.EYE`），kit 无色觉友好/护眼语义 |
| `view/{BookmarkSheet:7, MarkingSheet:8, ReplaceRuleView:11, TxtTocRuleView:8}`（4 处） | `#D33A3A` | kit 无 warning 角色（与 `HosColors.warning` 同一判据，见 §3） |
| `view/ReplaceRuleView.ets:9` | `#D8D5D0` | 禁用态底色；MD3 用 `onSurface` 38% 透明表达，值不等 |
| `view/ReaderView.ets:2061-2062` | `#FFFFFF` / `#CC000000` | toast 浮层：半透明黑底 + 白字，kit 角色均为不透明；视觉上属「反色浮层」，但换 `inverseSurface` 会由半透明变实心 |
| `view/ReplaceRuleView.ets:215` | `#1AC0633F` / `#14000000` | 强调色 10% 与黑色 8% 的染色底，kit 无 alpha 档 |
| `view/ShelfSearchView.ets:192` | `#26FFFFFF` / `#1A000000` | 搜索结果封面遮罩，随明暗切换的 alpha 值，kit 无 alpha 档 |
| `view/ShelfSearchView.ets:13, :275` | 6 色轮转 `#C0633F #4A7C8C #7A6BAE #5C8C5C #B2833F #A3556E` + `#FFFFFF` | 无封面时的占位色轮转，属数据（与 `ExploreShowScreen` 同源） |
| `view/**.ets` 的 `.fontSize(N)`（78 处：14×22、15×17、12×16、11×8、16×5、13×5、17×2、10×2、18×1） | 数字 | 与 `HosType`（941 处）同一判据：kit 字号是**固定 vp、不随系统字体缩放**，迁了等于关掉无障碍缩放；等字号策略定案后与 `HosType` 一并处理（2C 删除 `HosTokens` 的前置条件） |
| `view/**` 的 `.borderRadius(10/14/15/18)`（7 处） | 数字 | kit 圆角只有 0/4/8/12/16/28/9999 七档，10/14/15/18 无同值档 |


为什么没有对应档：定义/门面文件（非组件，读不到 this.kitRevision）：ui/widget/WidgetTheme.ets 是旧令牌层/小组件/设置门面，随 2C 删除或并入 kit 时统一处理

位置：`ui/widget/WidgetTheme.ets:129`
