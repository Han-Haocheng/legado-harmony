# 逻辑层完成情况与缺口（只读盘点）

- **快照树**：`origin/main @ be0df3c`（2026-12-11 全域口径复核实测）。本版数字由 issue #121（真源）按全域口径复核取代旧 7 目录口径；上一版快照为 `line/help-a @ 063dd7e`（写在 `m1int` 树 `d8f63f6`，2026-12-06）。
- **上游基线**：`UPSTREAM.lock` pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。上游读数一律取 **pin**（`git -C <upstream> grep -c '' <pin> -- <dirs>`），不取本地 checkout HEAD（`e210a2a`=portTip）。
- **状态**：实测。数字按 §6 可复算。
- **范围**：只逻辑层 `entry/src/main/ets/{domain,help,service,lib,utils,web,constant}`；`data/**`、`model/**`、`ui/**`、`di/**` 不在本页。

## 0 口径

- 配对：按 **basename（去 .kt/.java/.ets）全局配对**，不要求同子目录；跨子域放置算已配对，另记 `moved`。
- 死码：扫 `entry/src/main/ets` 全部 `.ets` 的 `from '...'`，specifier 末段与文件名比对（`index.ets` 用目录名）；零个其它文件引用 = 死码。
- 动态加载排查：`grep -rn 'import(' entry/src/main/ets --include='*.ets' | wc -l` = **3**，`grep -rn 'require('` = **38**；逐条查看**全是注释或方法名**（`MangaCloudOcr.ets:150` 上游 require 注释、`ImportBookshelfUseCase.ets:84` 方法名 import），本仓无动态模块加载，静态扫描不漏。
- 疑似只转一部分：两文件都在、行数差 >40% 记可疑，实测 **150** 条；**行数受 ArkTS 类型标注/中文注释影响，只作提示不作结论**，本页不展开。
- 已知局限：basename 配对会被「合并进大文件」干扰（本仓 402 文件 / 71,431 行 = 178 行/文件；上游 636 / 84,704 = 133 行/文件）。

### 与任务书数字的差异（如实列）

| 目录 | 任务书 | 实测 | 说明 |
|---|---|---|---|
| domain | 178 / 21,699 | 178 / 21,699 | 一致 |
| help | 100 / 21,310 | **108 / 23,522** | +8 文件 / +2,212 行 = 本批 8 个 `help/config` 新文件（RuleComplete、AtomicTextFileStore、BubbleDirectoryTransaction、PackageResource、BubbleSvgPolicy、BubblePackageArchive、BubblePackageManager、BubbleSettings），逐文件行数相加吻合 |
| service | 52 / 14,242 | **52 / 14,177** | 文件数一致，行数 **-65**，原因未查明（不推断） |
| lib | 35 / 7,422 | 35 / 7,422 | 一致 |
| utils | 21 / 3,285 | 21 / 3,285 | 一致 |
| web | 1 / 603 | 1 / 603 | 一致 |

## 1 总览

> **2026-12-11 全域口径复核**（基线 `origin/main @ be0df3c`，上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`）：本页 §1 及 §2.1/§2.2/§3/§4/§6 中的旧口径计数（配对 266/636 = 41.8%、缺 370/46,185、死码 79 文件/12,742 行、多写 132 条）已由 **issue #121（真源）** 的全域口径复核取代；**口径定义与全部复算命令见 issue #121**，本节只留新旧对照。下文 1.1/1.2 两表为旧 7 目录口径的历史快照（带原快照日期），勿再据其引用当前配对率/死码数。
>
> | 指标 | 旧 §1（7 目录口径，2026-12-06 快照） | 全域重算（origin/main @ be0df3c，2026-12-11，issue #121） |
> |---|---|---|
> | 上游分母 | 636 文件 / 84,704 行 | **778 文件 / 105,516 行**（+142：base/core/di/receiver/exception + modules/book·rhino） |
> | 本端配对域 | 402 文件 / 71,431 行（7 目录） | **1,079 文件 / 221,651 行（全域）** |
> | 已配对 | 266 文件 = **41.8%**（行覆盖 84.3%） | **271 文件 = 34.8%**（行覆盖 36.0%） |
> | 缺 1:1 面（逻辑层） | 370 文件 / 46,185 行 | **509 文件 / 68,205 行** |
> | 扩展 1:1 面（数据+逻辑+模型） | 未统计 | 分母 1,133 文件 / 160,845 行，配对 **565 = 49.9%**（行 50.4%）；**缺 568 文件 / 79,827 行** |
> | 死码（零引用） | 79 文件 / 12,742 行（7 目录） | **159 文件 / 25,955 行（全域）**；BFS 不可达 **266 文件 / 48,453 行**（813 可达） |
> | 多写（待裁定） | 132 条（域内 extra） | 全量 803 条：440 条跨层放置（上游全仓同名/符号证据）、**严格无同名 363 文件 / 87,743 行**待裁定 |
> | 真断链 | 初版 7 条 | **2 条**（§2.3 修正后维持：help/book BookContent 数据类、constant/Theme 枚举） |
>
> 死码名单本身未变：旧 79 条全域复核 **79/79 维持**（仍零引用、仍不可达），新增 80 条全部来自域外目录（data 46 / feature 23 / model 6 / ui 4 / lib 3 / utils 2 / service 4 / entryability 1 / pages 1 / workers 1 / exception 1）；另 3 条旧「零引用」假阳性已按种子/worker 边修正移出（pages/Index、workers/JsEngineWorker、entryability/EntryAbility）。

### 1.1 按目录（旧 7 目录口径历史快照，2026-12-06）

| 目录 | 上游文件 | 上游行 | 本仓文件 | 本仓行 | 已配对 | 缺失 | 死码 |
|---|---|---|---|---|---|---|---|
| domain | 209 | 15,137 | 178 | 21,699 | 189 | 20 | 46 |
| help | 188 | 35,137 | 108 | 23,522 | 47 | 141 | 8 |
| service | 18 | 9,862 | 52 | 14,177 | 5 | 13 | 4 |
| lib | 106 | 11,223 | 35 | 7,422 | 12 | 94 | 15 |
| utils | 95 | 11,717 | 21 | 3,285 | 8 | 87 | 5 |
| web | 6 | 518 | 1 | 603 | 0 | 6 | 0 |
| constant | 14 | 1,110 | 7 | 723 | 5 | 9 | 1 |
| **合计** | **636** | **84,704** | **402** | **71,431** | **266** | **370** | **79** |

- 配对率 **266 / 636 = 41.8%**；行数覆盖 **84.3%**。两个数不许合并：行数接近而文件配对低，说明大量上游小文件被并进本仓大文件（例 `service/EpubBookParser.ets` 905 行、`service/epub/EpubBookAssembler.ets` 860 行 ← 上游 `help/epublib/*` 多个文件）。
- **service 最弱**：上游 18 文件只配对 5（27.8%）；本仓 52 文件里 47 个无上游同名（合并/改名，见 §4）。
- **moved=42**：上游文件在本仓被放到别的子域（例上游 `help/readaloud/**` → 本仓 `service/audio/**`、`help/audio/**`）。

### 1.2 子域明细（按上游行数降序，前 44 组；旧 7 目录口径历史快照）

| 子域 | 上游文件/行 | 本仓文件/行 | 缺 | 死 |
|---|---|---|---|---|
| utils/(root) | 88 / 10,758 | 18 / 3,099 | 81 | 3 |
| help/readaloud | 53 / 10,541 | 0 / 0 | 46 | 0 |
| service/(root) | 15 / 9,124 | 18 / 4,233 | 10 | 0 |
| domain/usecase | 55 / 7,520 | 53 / 9,670 | 3 | 31 |
| domain/model | 81 / 6,053 | 56 / 7,737 | 10 | 11 |
| help/config | 21 / 5,409 | 38 / 8,809 | 9 | 0 |
| help/(root) | 26 / 4,796 | 3 / 1,084 | 22 | 0 |
| help/book | 11 / 3,478 | 6 / 2,320 | 5 | 3 |
| lib/icu4j | 8 / 3,088 | 10 / 2,184 | 0 | 0 |
| help/http | 16 / 2,846 | 38 / 6,171 | 3 | 1 |
| help/storage | 8 / 2,297 | 5 / 2,204 | 3 | 2 |
| lib/mobi | 34 / 1,650 | 0 / 0 | 34 | 0 |
| help/coil | 12 / 1,658 | 0 / 0 | 12 | 0 |
| lib/theme | 17 / 1,604 | 0 / 0 | 17 | 0 |
| domain/gateway | 71 / 1,498 | 64 / 1,998 | 7 | 4 |
| lib/prefs | 14 / 1,536 | 0 / 0 | 14 | 0 |
| lib/cronet | 11 / 1,497 | 0 / 0 | 11 | 0 |
| constant/(root) | 14 / 1,110 | 7 / 723 | 9 | 1 |
| help/glide | 14 / 853 | 0 / 0 | 14 | 0 |
| utils/compress | 2 / 771 | 0 / 0 | 1 | 0 |
| lib/permission | 11 / 681 | 0 / 0 | 10 | 0 |
| help/webView | 2 / 597 | 0 / 0 | 2 | 0 |
| lib/webdav | 4 / 584 | 0 / 0 | 1 | 0 |
| help/update | 4 / 572 | 0 / 0 | 4 | 0 |
| service/readaloud | 2 / 574 | 0 / 0 | 2 | 0 |
| lib/dialogs | 5 / 566 | 0 / 0 | 5 | 0 |
| help/source | 5 / 533 | 0 / 0 | 5 | 0 |
| help/security | 3 / 477 | 0 / 0 | 3 | 0 |
| help/crypto | 5 / 385 | 0 / 0 | 5 | 0 |
| help/coroutine | 4 / 365 | 0 / 0 | 4 | 0 |
| web/socket | 3 / 245 | 0 / 0 | 3 | 0 |
| help/exoplayer | 2 / 234 | 0 / 0 | 2 | 0 |
| web/(root) | 2 / 229 | 1 / 603 | 2 | 0 |
| service/playback | 1 / 164 | 0 / 0 | 1 | 0 |
| utils/viewbindingdelegate | 3 / 133 | 0 / 0 | 3 | 0 |
| utils/eventBus | 2 / 55 | 0 / 0 | 2 | 0 |
| domain/reader | 1 / 51 | 4 / 2,256 | 0 | 0 |
| help/bookmark | 1 / 50 | 0 / 0 | 1 | 0 |
| help/rhino | 1 / 46 | 0 / 0 | 1 | 0 |
| web/utils | 1 / 44 | 0 / 0 | 1 | 0 |
| domain/repository | 1 / 15 | 1 / 38 | 0 | 0 |
| lib/aliyun | 1 / 10 | 0 / 0 | 1 | 0 |
| lib/(root) | 1 / 7 | 0 / 0 | 1 | 0 |

> 注意 `help/readaloud` 一行的「本仓 0」只表示**没有这个子目录**：本仓的朗读代码放在 `help/audio/readaloud/`、`domain/model/readaloud/`、`ui/book/readaloud/` 下（实测路径含 readaloud 的 `.ets` 共 **36 文件 / 8,087 行**），即上面的 moved。同理 `lib/mobi` 是真 0（`find entry/src/main/ets -iname '*mobi*'` 无结果）。

其余 14 组全是**上游无对应子域、本仓独有**的目录（`help/webdav`、`lib/epublib`、`lib/jsoup`、`lib/quick`、`lib/umd`、`service/audio`、`service/backup`、`service/epub`、`service/jsengine`、`service/localBook`、`service/search`、`service/source`、`service/web`、`utils/kt`），合计 **66 文件 / 15,673 行**，来源是跨子域放置（上面的 moved）。

## 2 缺口清单（按影响排序）

370 个缺失文件，合计 **46,185 行**上游代码（逐文件求和）。排序依据：上游行数 + 是否被本仓现有代码 import。

### 2.1 直接影响功能可用性（前 11 组）

| # | 缺口 | 文件/行 | 会导致什么不可用 |
|---|---|---|---|
| 1 | `help/readaloud/**` | 46 / 9,784 | 朗读/听书整块：cast 投屏、语音池、AI 语音分配、TTS 目录同步不可用。本仓朗读代码已有 36 文件 / 8,087 行（分散在 `help/audio/readaloud`、`domain/model/readaloud`、`ui/book/readaloud`，且多数是死码），真正缺的是 cast/语音池那 46 个文件 |
| 2 | `lib/mobi/**` | 34 / 1,650 | 本仓**完全没有** MOBI/AZW 解析（0 文件）→ 本地书 MOBI 导入不可用 |
| 3 | `help/coil`(12) + `help/glide`(14) + `lib/cronet`(11) | 37 / 4,008 | 图片加载替换层（Coil/Glide）与 Cronet 网络引擎缺失 → 封面/插图异步加载、部分网络栈能力不可用；本仓是否有替代实现**未确认**，需人工核 |
| 4 | `lib/theme`(17) + `lib/prefs`(14) + `lib/permission`(10) + `lib/dialogs`(5) | 46 / 4,162 | 主题选择器/颜色偏好/权限申请/对话框基类，**视图面依赖**：本仓大概率用 ArkUI 原生能力替代（C 类候选），不能直接算 1:1 缺口 |
| 5 | `help/(root)` | 22 / 3,997 | 顶层工具：`JsExtensions`(1,220)、`JsEncodeUtils`(528)、`WebDavManager`(354)、`CrashHandler`(234)、`ConcurrentRateLimiter` → 书源 JS 扩展、JS 编解码、WebDAV、崩溃上报不可用 |
| 6 | `utils/(root)` | 81 / 9,699 | 通用工具（`ACache`783、`ContextExtensions`495、`QRCodeUtils`479、`StringUtils`388、`NetworkUtils`304、`LogUtils`…）→ 覆盖面最广的隐性缺失，被 data/ui 直接调用 |
| 7 | `service/(root)` | 10 / 5,447 | `ExportBookService`(1,027)、`CacheBookService`(636)、`DownloadService`(279)、`BookSourceCheckService`、`VideoPlayService` → 导出、缓存书、下载、书源校验不可用 |
| 8 | `help/config` | 9 / 1,168 | 设置读侧门面（`ReadSettingsGateway` 之外的消费面）→ 部分设置面板取不到值 |
| 9 | `help/http` | 3 / 1,616 | `ObsoleteUrlFactory`(1,200) 等 → 旧式 URL 构造兼容 |
| 10 | `domain/model` | 10 / 776 | 缺 `CacheableBook` 等 10 个；`ReadSettings`/`ThemeSettings`/`AppShellSettings` 本仓已放 `help/config/settings`（跨子域，已配对） |
| 11 | `web/socket`(3) + `web/KtorServer`(1) + `web/utils`(1) | 5 / 334 | Web 服务端（书源调试、局域网分享） |

### 2.2 全量缺失名单（按子域；括号为上游行数）

- **help/readaloud**（46 个 / 9784 行）：AiCastAssignUseCase(751)、AiCastPresetStore(702)、VoicePoolTransfer(564)、CastMemoryMirror(529)、VoicePoolStore(525)、CastSpeechOverlay(471)、BgmPoolStore(425)、CastAssignmentStore(418)、BgmPoolTransfer(406)、BookCastStore(371)、RegexCastRuleStore(317)、RegexCastTransfer(315)、ReadAloudBgmPlayer(308)、AiSceneAssignUseCase(279)、BgmSceneStore(243)、VoiceEffectStore(233)、SystemTtsFileSynthesizer(186)、CastCapsuleStyleStore(180)、HttpTtsCatalogParser(163)、RegexCastSplitter(152)、AwsPollyCloudTtsProvider(149)、VoiceEffectAudio(147)、CastVoicePicker(124)、LocalCharacterSpeakerResolver(108)、CastSyntaxStore(105)、CastRenderOptions(104)、ReadAloudEffectPlayer(104)、CloudTtsAudioSynthesizer(98)、AzureSpeechCloudTtsProvider(96)、AiCastProgress(95)、AlibabaCloudTtsProvider(95)、GeminiCloudTtsProvider(94)、CloudTtsEmotionMapper(93)、CastAvatarCache(90)、MimoCloudTtsProvider(89)、VolcengineCloudTtsProvider(86)、CloudTtsProvider(73)、OpenAiCloudTtsProvider(73)、VoiceAudition(71)、CastPoolModels(67)、CastProfileMirror(67)、AiSpeechAtomizer(65)、CharacterPerformanceInstructionBuilder(52)、AiCastDialogStats(44)、HttpTtsCatalogExporter(37)、CloudTtsRoleInstructionMapper(20)
- **utils/(root)**（81 个 / 9379 行）：ACache(783)、ContextExtensions(495)、QRCodeUtils(479)、FileDocExtensions(439)、StringUtils(388)、UriExtensions(360)、BitmapUtils(338)、NetworkUtils(304)、ConstraintModify(298)、BatteryOptimizationUtils(285)、ViewExtensions(277)、FlowExtensions(265)、GsonExtensions(234)、ActivityExtensions(210)、StringExtensions(209)、RealPathUtil(185)、UrlUtil(175)、Snackbars(169)、LogUtils(148)、ConvertExtensions(131)、Debounce(129)、SvgUtils(128)、ColorUtils(119)、RegexExtensions(116)、ToastUtils(114)、ArchiveUtils(110)、MenuExtensions(108)、PreferencesExtensions(108)、EventBusExtensions(98)、FileExtensions(88)、AlphanumComparator(81)、DialogExtensions(80)、ParcelFileDescriptorChannel(80)、JsoupExtensions(78)、FragmentExtensions(77)、ActivityResultContracts(75)、ImageUtils(74)、JsonExtensions(68)、DrawableUtils(67)、CollectionExtensions(66)、RandomColor(61)、WebSettingsExtensions(61)、ImageSaveUtils(58)、InfoMap(55)、DebugLog(54)、EncoderUtils(51)、HandlerUtils(50)、ActivityResult(47)、DocumentUtils(46)、ByteArrayExtensions(45)、PaintExtensions(43)、FirebaseManager(42)、JsURL(42)、NavigationViewUtils(42)、TimeUtils(39)、Utf8BomUtils(38)、ConflateLiveData(37)、CoroutineExtensions(37)、ToolbarUtils(37)、SystemUtils(35)、CustomExportUtils(32)、MapExtensions(32)、IntentType(31)、RecyclerViewExtensions(30)、RequestManagerExtensions(30)、InputStreamExtensions(25)、SyncedRenderer(25)、CookieManagerExtensions(22)、IntentExtensions(21)、AnimationExtensions(19)、SvgBitmapSizePolicy(19)、ThrowableExtensions(19)、AsyncFileHandler(18)、TTSCacheUtils(16)、Throttle(16)、ConfigurationExtensions(14)、MutableLiveDataExtensions(13)、ReadRecordTimeFormatter(13)、UuidExtensions(11)、WindowInsetsExtensions(9)、BookChapterExtensions(8)
- **help/(root)**（22 个 / 3923 行）：JsExtensions(1220)、JsEncodeUtils(528)、WebDavManager(354)、CrashHandler(234)、CacheManager(205)、FontLoader(196)、RuleBigDataHelp(146)、ConcurrentRateLimiter(140)、LifecycleHelp(135)、DirectLinkUpload(116)、LocalNetworkAccess(98)、AppFreezeMonitor(92)、LayoutManager(73)、MediaHelp(70)、LauncherIconHelp(69)、DispatchersMonitor(62)、IntentHelp(50)、EventMessage(49)、ReplaceAnalyzer(47)、IntentData(32)、ExecutorService(6)、README.md(1)
- **service/(root)**（10 个 / 2793 行）：ExportBookService(1027)、CacheBookService(636)、DownloadService(279)、VideoPlayService(235)、BookSourceCheckService(205)、VideoFloatingWindow(181)、WebTileService(99)、SystemTtsSpeechWindow(85)、OverlayViewOwner(38)、README.md(8)
- **help/coil**（12 个 / 1658 行）：MangaWebtoonTiles(322)、CoverFetcher(264)、CoverInterceptor(236)、MangaAndroidRegionDecoder(166)、CoverFileCache(134)、MangaPrefetchRequests(97)、MangaImageFileOwner(94)、MangaZoomableImageSource(88)、MangaImageDimensions(81)、MangaPreviewCache(66)、CoverExtras(60)、RecoveringRegionImageSource(50)
- **lib/mobi**（34 个 / 1650 行）：MobiBook(446)、KF8Book(289)、MobiReader(232)、KF6Book(140)、HuffcdicDecompressor(133)、ByteBufferExtensions(72)、PDBFile(49)、Lz77Decompressor(49)、MobiHeader(22)、IndxHeader(16)、KF8Section(14)、NCX(14)、MobiMetadata(13)、KF6Section(10)、PlainDecompressor(9)、Fragment(9)、IndexEntry(9)、KF8Header(9)、Skeleton(9)、IndexData(8)、MobiEntryHeaders(8)、PalmDocHeader(8)、Ptagx(8)、TagxTag(8)、Decompressor(7)、ExthRecordType(7)、KF8Resource(7)、TOC(7)、TagxHeader(7)、BitwiseExtensions(7)、CDICData(6)、FdstHeader(6)、IndexTag(6)、KF8Pos(6)
- **help/http**（3 个 / 1616 行）：ObsoleteUrlFactory(1200)、BackstageWebView(398)、WebViewRenderProcessGuard(18)
- **lib/theme**（17 个 / 1604 行）：TintHelper(487)、Selector(450)、ThemeStore(254)、ThemeRadioNoButton(78)、ThemeSlider(54)、ThemeUtils(44)、ViewUtils(43)、ThemeStoreInterface(40)、ThemeBottomNavigationVIew(31)、ThemeStorePrefKeys(22)、ThemeEditText(21)、ThemeSwitch(20)、ThemeRadioButton(16)、ThemeCheckBox(15)、ThemeProgressBar(15)、MaterialValueHelper(11)、ThemeModel(3)
- **lib/prefs**（14 个 / 1536 行）：ColorPreference(449)、IconListPreference(211)、ThemeCardPreference(173)、Preference(133)、ThemeModePreference(89)、MultiSelectListPreferenceDialog(71)、ListPreferenceDialog(69)、EditTextPreferenceDialog(66)、SwitchPreference(57)、PreferenceCategory(56)、ImagePreviewPreference(52)、NameListPreference(42)、EditTextPreference(34)、TipPreference(34)
- **lib/cronet**（11 个 / 1497 行）：AbsCallBack(509)、CronetLoader(375)、CronetCoroutineInterceptor(121)、CronetHelper(121)、CronetInterceptor(97)、LargeBodyUploadProvider(75)、BodyUploadProvider(67)、OldCallback(59)、NewCallBack(53)、CallbackResult(12)、CallbackStep(8)
- **help/config**（9 个 / 1168 行）：ThemeConfigStore(308)、ReadStyleResolver(199)、LocalConfig(179)、AppConfig(125)、PreferencesDsCompat(108)、PackageSvgResourceResolver(101)、CustomTipPlaceholder(70)、SourceConfig(45)、TagColorGenerator(33)
- **help/glide**（14 个 / 853 行）：OkHttpStreamFetcher(209)、ImageLoader(109)、ProgressManager(107)、LegadoDataUrlLoader(106)、ProgressResponseBody(70)、FilePathLoader(57)、LegadoGlideModule(53)、BlurTransformation(30)、OkHttpModelLoader(29)、AsyncRecycleBitmapPool(25)、DownloadProgress(24)、OkHttpModeLoaderFactory(20)、GlideHeaders(11)、OnProgressListener(3)
- **domain/model**（10 个 / 776 行）：ReadAloudSpeechModels(235)、BookContentProcessEngine(209)、BookSearchScope(181)、BookshelfConflict(37)、HttpTtsCatalogDraft(34)、ReadAloudStartPosition(26)、SpeechEmotion(18)、ReadAloudSessionState(16)、CacheableBook(10)、MatchMode(10)
- **help/webView**（2 个 / 597 行）：WebJsExtensions(523)、WebViewDataCleaner(74)
- **domain/usecase**（3 个 / 594 行）：AiTextFactoryUseCase(410)、GetReadRecordOverviewUseCase(176)、BookSourceCheckUseCases(8)
- **service/readaloud**（2 个 / 574 行）：ReadAloudOverlayWindow(294)、ReadAloudBookSession(280)
- **help/update**（4 个 / 572 行）：AppUpdateGitHub(361)、AppReleaseInfo(140)、AppUpdateEndpoint(46)、AppUpdate(25)
- **lib/dialogs**（5 个 / 566 行）：AndroidDialogs(186)、AndroidAlertBuilder(171)、AlertBuilder(106)、AndroidSelectors(90)、SelectItem(13)
- **help/source**（5 个 / 533 行）：SourceHelp(175)、SourceVerificationHelp(144)、BookSourceExtensions(136)、RssSourceExtensions(57)、BaseSourceExtensions(21)
- **help/security**（3 个 / 477 行）：PrivatePasswordCipher(239)、BiometricUnlockLauncher(147)、BiometricEnvelopeWriter(91)
- **lib/permission**（10 个 / 456 行）：PermissionActivity(160)、Permissions(90)、PermissionsCompat(72)、RequestManager(72)、RequestPlugins(20)、OnPermissionsResultCallback(11)、OnRequestPermissionsResultCallback(10)、OnErrorCallback(7)、OnPermissionsDeniedCallback(7)、OnPermissionsGrantedCallback(7)
- **help/storage**（3 个 / 395 行）：ImportOldData(370)、BackupRestoreLock(15)、BackupAES(10)
- **help/crypto**（5 个 / 385 行）：AsymmetricCrypto(135)、SymmetricCryptoAndroid(109)、Sign(70)、CryptoUtils(55)、README.md(16)
- **utils/compress**（1 个 / 372 行）：LibArchiveUtils(372)
- **help/coroutine**（4 个 / 365 行）：Coroutine(254)、CompositeCoroutine(84)、CoroutineContainer(15)、ActivelyCancelException(12)
- **help/book**（5 个 / 327 行）：BookImageFileStore(223)、VideoBookPreloader(60)、BookContent(19)、BookChapterExtensions(16)、ChapterImageCache(9)
- **constant/(root)**（9 个 / 317 行）：AppConst(107)、EventBus(44)、IntentAction(43)、PageAnim(37)、ReadTipType(36)、NotificationId(22)、SourceType(16)、Status(7)、Theme(5)
- **web/socket**（3 个 / 245 行）：BookSearchWebSocket(124)、BookSourceDebugWebSocket(63)、RssSourceDebugWebSocket(58)
- **help/exoplayer**（2 个 / 234 行）：ExoPlayerHelper(148)、InputStreamDataSource(86)
- **web/(root)**（2 个 / 229 行）：KtorServer(225)、ReadMe.md(4)
- **domain/gateway**（7 个 / 172 行）：TranslationCacheGateway(70)、ReadAloudVoiceGateway(28)、ChapterSpeechGateway(22)、ExploreBooksGateway(15)、WebDavBackupGateway(14)、BookSearchGateway(12)、DictionaryGateway(11)
- **service/playback**（1 个 / 164 行）：PlaybackCapsuleGatewayAdapter(164)
- **utils/viewbindingdelegate**（3 个 / 133 行）：ViewBindingProperty(57)、FragmentViewBindings(54)、ActivityViewBindings(22)
- **utils/eventBus**（2 个 / 55 行）：FlowEventBus(33)、FlowEventBusExt(22)
- **help/bookmark**（1 个 / 50 行）：BookmarkExporter(50)
- **help/rhino**（1 个 / 46 行）：NativeBaseSource(46)
- **web/utils**（1 个 / 44 行）：AssetsWeb(44)
- **lib/webdav**（1 个 / 29 行）：WebDavFile(29)
- **lib/aliyun**（1 个 / 10 行）：ALiYun(10)
- **lib/(root)**（1 个 / 7 行）：README.md(7)

### 2.3 真断链（名字被 import、但全局配对找不到本地文件）：2 条（2026-12-11 复核修正）

> **2026-12-11 复核修正**：初版 7 条经逐条复核（证据页 `.tmp-work/reports/2026-12-10-logic-broken-links.md`，基线 main@7db61ad / 上游 pin 2e2c63c3），5 条不成立——本端对应物在快照树 `d8f63f6` 上已存在（`git cat-file -e d8f63f6:<对应物>` 7 行全 PRESENT，报告 §1），移出断链改标如下；**维持真断链 2 条**：`BookContent`（help/book 数据类）、`Theme`（constant 枚举）。

**移出断链（5 条，均「已接线」或「替身 + 已接线」）**：

| 名字 | 上游位置 | 本端对应物（main@7db61ad） | 判定 | 证据（引用数 / import 可达点） |
|---|---|---|---|---|
| `CastCapsuleStyleStore` | help/readaloud/cast/CastCapsuleStyleStore.kt:25（180 行） | feature/reader/core/cast/CastCapsuleStyleStore.ets:44（275 行；落地 bffca48 2026-12-03） | 已接线 | 64 处 / 6 文件；import 2 点全可达（di/AppModule.ets、ui/book/readaloud/cast/CastCapsuleStyleScreen.ets） |
| `ColorUtils` | utils/ColorUtils.kt:14（15 fun / 119 行） | ui/common/theme/ColorUtils.ets:24（94 行；落地 a9dc549 2026-12-03） | 替身 + 已接线 | 34 处 / 8 文件；import 6 点全可达；仅 5/15 函数（normalize/parseArgb/toHex/withAlpha/applyAlphaHex），失效范围=上游 15 个整数色运算本端 0 对应 |
| `CastSyntaxStore` | help/readaloud/cast/CastSyntaxStore.kt:16（105 行） | feature/reader/core/cast/CastSyntaxStore.ets:46（244 行；落地 365dec4 2026-12-03） | 已接线 | 57 处 / 5 文件；import 2 点全可达（entryability/EntryAbility.ets、ui/book/readaloud/cast/MultiRoleRecognitionScreen.ets） |
| `RssSourceExtensions` | help/source/RssSourceExtensions.kt:19（57 行） | model/rss/RssSourceExtensions.ets:42（90 行；落地 c984e0a 2026-11-21） | 替身 + 已接线 | 5 处 / 4 文件；import 3 点全可达（model/Debug.ets、ui/rss/article/RssSortModel.ets、ui/rss/article/RssSortView.ets）；替身：ACache→进程内 Map（重启失效）、JS 求值仅 L2 |
| `CacheableBook` | domain/model/CacheableBook.kt:3（6 字段） | data/entities/CacheableBook.ets:11（19 行；落地 ed3f92c 2026-11-21） | 已接线 | 23 处 / 6 文件；import 4 点中 2 可达（data/BookDaoImpl.ets、data/dao/BookDao.ets），另 2 处文件自身属既有死码域（data/repository/BookDomainRepositoryImpl.ets、domain/repository/BookDomainRepository.ets），不算本条死码 |

逐条复算命令（取自报告原文，cwd=/mnt/d/Project/legado-harmony；引用数=grep 行数，文件数=去重命中文件）：

```bash
grep -rnE '\bCastCapsuleStyleStore\b' entry/src/main/ets --include='*.ets' | wc -l   # = 64（6 文件）
grep -rnE '\bColorUtils\b' entry/src/main/ets --include='*.ets' | wc -l              # = 34（8 文件）
grep -rnE 'isColorLight|shiftColor|darkenColor|lightenColor|stripAlpha|intToString' entry/src/main/ets --include='*.ets' | wc -l  # = 0（ColorUtils 失效范围）
grep -rnE '\bCastSyntaxStore\b' entry/src/main/ets --include='*.ets' | wc -l         # = 57（5 文件）
grep -rnE '\bRssSourceExtensions\b' entry/src/main/ets --include='*.ets' | wc -l     # = 5（4 文件）
grep -rnE '\bCacheableBook\b' entry/src/main/ets --include='*.ets' | wc -l           # = 23（6 文件）
grep -rnE 'Theme\.(Dark|Light|Auto)|toolBarTheme' entry/src/main/ets --include='*.ets' | wc -l  # = 0（Theme 维持断链的同名异物验证）
for f in entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyleStore.ets \
         entry/src/main/ets/ui/common/theme/ColorUtils.ets \
         entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ets \
         entry/src/main/ets/model/rss/RssSourceExtensions.ets \
         entry/src/main/ets/data/entities/CacheableBook.ets; do git cat-file -e d8f63f6:$f && echo "PRESENT $f"; done
```

**维持真断链（2 条）**：

| 名字 | 上游位置 | 本端现状（main@7db61ad） | 可能的后果 |
|---|---|---|---|
| `BookContent`（help/book 数据类） | help/book/BookContent.kt:6（19 行，5 字段 + toString） | 无数据类；字段以裸接口散在 help/book/ContentProcessor.ets:44-46，缺 effectiveContentProcesses（:327 自述）；同名异物干扰=model/webBook/BookContent.ets:33（上游 model/webBook/BookContent.kt 的 1:1，非本符号，30 处引用全命中后者） | 上游分页链消费方（LegacyReaderChapterPaginator.kt:30、ReaderChapterInput.kt:7）尚未成为接线目标 |
| `Theme`（constant 枚举） | constant/Theme.kt:3（Dark/Light/Auto，5 行） | 无枚举；view/Theme.ets:6 是同名异物（自造色板类，36 文件 import、35 可达），顶掉 constant/Theme 这个名字；Dark/Light 由 ReadTheme 枚举（common/Constants.ets:16）+ ColorSchemeMode 承载，**Auto 分支未见对应实现** | pin 上 44 文件消费（git grep 复算） |

**口径说明（漏判根因与 §1 数字待复核）**：本页 §1 配对率与 §3 死码数字由配对脚本按逻辑层 7 目录（`entry/src/main/ets/{domain,help,service,lib,utils,web,constant}`）扫描生成；上述 5 个被误判符号的本端对应物 6 个落在域外目录（feature/、model/、data/、ui/、view/），basename 全局配对只在域内找，于是给出「找不到本地文件」的假断链。**§1 配对率与 §3 死码数字同为该口径生成、未按全域重算，待复核**（逐条证据与复算命令见 `.tmp-work/reports/2026-12-10-logic-broken-links.md`）。

> 注：断链判据是「import 里的末段名字在本地找不到同名文件」。ArkTS 编译会先报 `Cannot find module`；若构建绿，说明命中在注释/字符串里，需人工复核，**不要直接当运行期崩溃**。

> 本次实测的中间产物（脚本与逐条清单）留在 `line/help-a` 工作树的 `out/gap*`（gitignored 草稿，不入库）；本 md 是唯一入库产出。
## 3 死码清单（已写但未接线：79 文件 / 12,742 行）

口径：零个其它 .ets 通过 from 引用（index.ets 按目录名）。**全部 79 条都是零引用，不存在「只被另一个死文件引用」的链**（实测 chain=0）。

| 子域 | 条数 | 文件（行数） | 应接在哪（建议接点，需人工确认） |
|---|---|---|---|
| domain/usecase | 31 | CacheBookChaptersUseCase(101), HomeDashboardUseCase(82), IdentifyBookCharactersUseCase(450), ImportBookshelfUseCase(170), RefineSpeechWithAiUseCase(711), RefreshTocUseCase(162), RelocateMarkingTargetUseCase(94), RemoveBookGroupAssignmentUseCase(22), SaveBookContentProcessUseCase(112), SaveSearchBooksUseCase(30), ShrinkDatabaseUseCase(22), StartBookSourceCheckUseCase(22), SyncHttpTtsCatalogUseCase(65), TranslateChapterUseCase(650), UpdateBooksGroupUseCase(48), VerifyBookmarkTargetUseCase(54), AddBookUseCase(155), AiChatGenerationUseCase(217), AiTaskManager(299), AiToolAwareGenerationUseCase(215), ApplyBookshelfAutoGroupPlanUseCase(102), AppStartupMaintenanceUseCase(20), BackupRestoreUseCase(26), ChangeSourceSearchUseCase(378), CleanSelectedTextUseCase(322), CoverAlbumUseCase(70), DeleteBooksUseCase(65), ExploreKindUiUseCase(149), ExportBookshelfUseCase(86), FindBookshelfConflictUseCase(89), GenerateBookshelfAutoGroupPlanUseCase(602) | 对应 ui/** 页面的 ViewModel/事件处理（书架导入导出、换源、AI、目录刷新、字符识别）；接线前需先有该页 |
| lib/quick | 13 | TransType(47), BasicDictionary(114), DictionaryContainer(132), DictionaryFactory(112), DictionaryResources(75), SecondParserDictionary(38), Io(135), S2TDict(115), T2HKDict(10), T2SDict(29), T2TWDict(11), Trie(79), TrieNode(80) | 汉字转换链：接在 utils/TextProjectionExtensions（也在死码里）→ 正文渲染/搜索的繁简入口 |
| domain/model | 11 | MangaSettingsRelevance(201), CloudTtsVoiceConfig(57), ReadAloudContentSplit(247), SpeechVoiceRouter(84), SystemTtsVoiceConfig(17), VoicePool(86), TextProjection(357), AiModelRegistry(96), BookContentProcessModels(186), BookShelfState(10), ContentQuality(62) | 被 domain/usecase 与 help/** 消费；当前消费方本身也死，接点随 usecase 同步 |
| domain/gateway | 4 | MangaReaderSessionFactory(12), OtherConfigAuxiliaryGateways(50), PrivateContentGateway(28), ReadAloudSettingsGateway(24) | di/AppModule 组合根注册 + 对应 Repository 实现 |
| help/book | 3 | ContentHelp(891), MixedContentSegments(118), SemanticChapterBridge(20) | 正文处理入口（ContentProcessor / BookContent 调用点） |
| utils/(root) | 3 | ReplaceRuleEngine(132), T2sExcludeWords(120), TextProjectionExtensions(601) | 正文繁简/替换规则链，接点同上 |
| help/audio | 2 | SystemTtsVoiceCatalog(101), TTS(208) | 朗读播放（service/audio 或 help/readaloud 消费） |
| help/storage | 2 | BookRestorePlanner(440), RestoreConfigNormalizer(111) | 备份恢复流程（service/BackupService / BackupRestoreUseCase） |
| service/epub | 2 | EpubFragmentText(224), HtmlFormatterDependencies(195) | EPUB 解析（service/EpubBookParser） |
| lib/jsoup | 2 | HtmlEntities(277), JsoupShim(436) | 接在 help/book/ContentHelp(891，也死) → 正文 HTML 解析链 |
| utils/kt | 2 | KtErrors(22), KtRegex(91) | Kotlin 语义工具（require/正则行为），被上层工具引用 |
| help/http | 1 | OkhttpUncaughtExceptionHandler(26) | 全局异常注册（App.ets 启动段） |
| service/backup | 1 | ConfigXml(242) | 备份 XML 编解码（备份服务） |
| service/localBook | 1 | ImportBookListPlanner(389) | 本地书批量导入（service/localBook/import） |
| constant/(root) | 1 | AppPattern(14) | 正则常量，被 KtRegex/utils 引用 |

**结论级提示**：死码集中在 domain/usecase(31) + domain/model(11) = 42 条，占 79 条的 53%。这批是按上游先写了、UI/装配还没接，**不是转错**；按 AGENTS §5.1 要么被消费、要么登记迁移中清单，不能长期两套并存。
## 4 多写清单（本仓有、上游无同名：132 条）

按「上游全仓（pin）是否有同名文件」自动分：**上游别处有同名 1 条**（`help/http/Cookie.ets`，上游有 `Cookie.kt` 不在同名目录）；**上游完全没有 131 条**。131 条需人工裁定，抽样分类如下（行数为本仓）：

| 类别 | 例子 | 判断 |
|---|---|---|
| 平台替身（上游用第三方库，本仓自写） | `help/http/OkHttpClient`(288)、`HttpUrl`(528)、`HttpFetcher`(515)、`Zlib`(438)、`SseClient`(320)、`RequestBody`(336)、`lib/jsoup/JsoupShim`(436)、`lib/jsoup/Dom`(674)、`lib/icu4j/Tables`(522)、`utils/AppEventBus`(356) | **C 类候选**：okhttp/jsoup/icu/EventBus 的鸿蒙替身。上游无同名属预期，但必须在 `known-deviations` 登记替身可证/失效范围 |
| 服务端/工具类自建 | `web/HttpServer`(603)、`lib/epublib/Epublib`(383)、`lib/umd/UmdStore`(687)、`help/config/ConfigPrefs`(290)、`help/config/ThemeExportDataJson`(416) | 上游对应实现名字不同（如 epublib 用 `EpubBook`），需按 pin 反查确认 |
| 合并大文件（上游多文件并一个） | `service/EpubBookParser`(905)、`service/epub/EpubBookAssembler`(860)、`service/BookContentAdapter`(270)、`service/ImportService`(300)、`service/localBook/import/ImportArchive`(375)、`service/BackupService`(364)、`service/source/schedule/SourceScheduler`(672) | **不是多写**，是上游多文件合并；basename 配对会误判，需人工给「上游 1..n 文件」映射 |
| 本仓结构新增 | `service/jsengine/JsPurePrelude`(1,079)、`JsHostBridge`(361)、`help/audio/readaloud/playback/ReadAloudAudioPlayer`(307)、`domain/reader/MangaTextCanvas`(795)、`MangaPixelBuffer`(682)、`MangaImageCodec`(632) | 需确认是上游同名逻辑搬运还是新能力；Manga* 在本仓放 `domain/reader`，上游分散在别处 |

> 132 条不能一概算浪费：至少 3 类合法（平台替身、合并、跨层放置）。本页**只给分类线索、不给最终裁定**；裁定要逐个对照上游 pin，属下一步工作。

## 5 结论：还剩多少、按什么顺序

- **配对 266 / 636 = 41.8%**；**缺 370 文件 / 46,185 行**；**死码 79 文件 / 12,742 行**；**多写 132 条待裁定**。
- 行数覆盖 84.3% ≠ 完成度：合并大文件让行数看起来接近，但缺的 370 个里大量是**被直接调用的公共工具**（`utils/(root)` 81 个、`help/(root)` 22 个）。
- **剩余量下界**：370 文件 / 46,185 行；但 `lib/theme|prefs|permission|dialogs` 46 文件（4,162 行）大概率走 C 类替身，不应按 1:1 计；扣除后**仍需 1:1 补约 324 文件 / 42,023 行**（推算，须先确认替身清单）。
- **建议顺序**（依据：调用方多少 + 是否阻塞其它车道）：
  1. **先清死码接点**（79 条，尤其 `domain/usecase` 31 + `domain/model` 11）：代码已存在，接线成本最低；接完 `help/book/ContentHelp`(891)、`utils/TextProjectionExtensions`(601)、`lib/quick`(13 件 1,071 行) 一起进可达面。
  2. **核实 7 条真断链**（§2.3）：量小、风险高，先确认是不是构建期没暴露。
  3. **补高频工具层** `utils/(root)` 81 个（`ACache`、`StringUtils`、`NetworkUtils`、`LogUtils`…）：全仓公共依赖，缺一个挡一片。
  4. **补 `help/readaloud` 46 个 / 9,784 行**（投屏朗读、语音池、AI 配音分配）：功能整块，量大，可独立排批。
  5. **补 `lib/mobi` 34 个（MOBI 支持）与图片加载三组 coil/glide/cronet 37 个**：明确的功能缺口（格式支持、图片加载）。
  6. 最后处理 `lib/theme|prefs|permission|dialogs`、`help/coroutine` 等**平台替身候选**：先出替身裁定与 C 类登记，再决定是否补 1:1。

## 6 复算命令

```bash
# 1) 本仓明细（文件数 + 行数）
find entry/src/main/ets/{domain,help,service,lib,utils,web,constant} -name '*.ets' -type f -exec wc -l {} + \
  | sed 's|^ *||' | grep -vE '^(总计|total)' > out/local.txt

# 2) 上游同批目录明细（取 pin，不取 checkout HEAD）
UP=/mnt/d/Project/legado-with-MD3; PIN=2e2c63c3a7d2786719919fd0b11a197af9cf29bd
git -C "$UP" grep -c '' $PIN -- 'app/src/main/java/io/legado/app/domain' \
  'app/src/main/java/io/legado/app/help' 'app/src/main/java/io/legado/app/service' \
  'app/src/main/java/io/legado/app/lib' 'app/src/main/java/io/legado/app/utils' \
  'app/src/main/java/io/legado/app/web' 'app/src/main/java/io/legado/app/constant' \
  | sed "s|^$PIN:||" > out/up.txt

# 3) 配对 + 死码（一次性算完，输出总数与逐条 DEAD）
node - <<'JS'
const fs = require('fs');
const stem = p => p.split('/').pop().replace(/\.(kt|java|ets)$/, '');
const up = fs.readFileSync('out/up.txt', 'utf8').trim().split('\n')
  .map(l => { const i = l.lastIndexOf(':'); return { path: l.slice(0, i), lines: +l.slice(i + 1) }; });
const local = fs.readFileSync('out/local.txt', 'utf8').trim().split('\n')
  .map(l => { const m = l.match(/^(\d+)\s+(\S.*)$/); return m ? { lines: +m[1], path: m[2] } : null; })
  .filter(x => x && x.path.startsWith('entry/'));
const lo = new Set(local.map(x => stem(x.path))), upSet = new Set(up.map(x => stem(x.path)));
console.log('paired', up.filter(x => lo.has(stem(x.path))).length,
  'missing', up.filter(x => !lo.has(stem(x.path))).length,
  'extra', local.filter(x => !upSet.has(stem(x.path))).length);
const all = [];
const walk = d => { for (const n of fs.readdirSync(d)) { const p = d + '/' + n; const s = fs.statSync(p);
  if (s.isDirectory()) walk(p); else if (p.endsWith('.ets')) all.push(p); } };
walk('entry/src/main/ets');
const imports = new Map();
for (const f of all) for (const m of fs.readFileSync(f, 'utf8').matchAll(/from\s+'([^']+)'/g)) {
  const seg = m[1].split('/').filter(Boolean).pop();
  if (!imports.has(seg)) imports.set(seg, new Set());
  imports.get(seg).add(f);
}
for (const l of local) {
  const st = stem(l.path); const set = imports.get(st);
  const others = set ? [...set].filter(x => x !== l.path) : [];
  if (others.length === 0) console.log('DEAD', l.lines, l.path);
}
JS
```
