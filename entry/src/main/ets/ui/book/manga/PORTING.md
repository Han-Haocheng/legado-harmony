# 漫画阅读器（ui/book/manga）移植说明

上游：`app/src/main/java/io/legado/app/ui/book/manga/`（15 文件 / 7,859 行）。
本端：`harmony/entry/src/main/ets/ui/book/manga/`。
分支：`harmony/ohos7`。本文件同时是这批交付的验收依据：能力边界、逐文件对照、未实现项与原因。

> **⚠ 验证状态（显著提示）：本批只通过「隔离探针编译层」验证（531 模块 / 0 error / 0 warn）。**
> **手势（捏合/平移/双击/点击分区）、网络图片加载、自动阅读计时、进度条拖动与落库均未在真机验证。**
> 后续装包冒烟前，请勿把这份交付当成「功能已验证」；真机问题按反馈回改。

---

## 1. 上游盘点（7,859 行）

| 文件 | 行数 | 职责 | 本端口径 |
| --- | ---: | --- | --- |
| MangaReaderScreen.kt | 2,493 | 阅读器主体：单页/条漫/双页/缩放/点击区域/边色背景/颜色矩阵/预取 | 部分移植（见 §4） |
| MangaReaderViewModel.kt | 1,515 | 会话状态机：初始化、章节页加载、翻页、进度、设置写回、弹层 | 部分移植（§4） |
| MangaSettingsPanel.kt | 909 | 5 类设置面板 | 移植（§4，咖啡占位项见 §5） |
| MangaReaderOverlays.kt | 793 | 顶栏/底栏/父布局/弹层容器 | 弹层容器与面板合并进 MangaReaderView；**顶栏/底栏自绘已随 #433 C5 删除**（并入统一阅读壳） |
| MangaReaderSheets.kt | 484 | 目录/换源/书源操作/缓存 4 个 sheet | 目录 / 源操作（换源 + 刷新章）/ 缓存三档已移植；PageActions 与源操作其余四项出界另卡 |
| MangaReaderContract.kt | 420 | UiState / Intent / Effect / Settings / Sheet | 状态形状移植（Intent 折叠为模型方法） |
| MangaReaderInteraction.kt | 376 | 点击动作、九宫格、手势命中 | 部分（左右翻页+中间菜单） |
| MangaReaderRouteScreen.kt | 350 | Activity Result、生命周期、Intent 参数 | **入口并入统一阅读壳**（#433 C5：路由 → ReaderShell；`MangaReaderRouteScreen.ets` 已删除）；Activity Result / Intent 面仍未实现（§5） |
| MangaBookSnapshot.kt | 181 | 换源快照 | 换源入口已接（#353 PR2），快照面走 MangaReaderActionRepository.migrateTo |
| MangaWebtoonRow.kt | 143 | 条漫行槽位/高度上限（BitsNeedForSize 防护） | 未做（ArkUI 无 Compose 约束位限制） |
| MangaPageSpread.kt | 98 | 双页拼版/宽页拆分/定位 | **已移植**（MangaPageSpread.ets） |
| MangaCoilTransformations.kt | 33 | Coil 变换 | 未做（Coil 不存在） |
| config/MangaPageConfig.kt | 30 | 滚动模式/缩放/宽页/双页枚举 | **已移植**（config/MangaReaderConfig.ets） |
| config/MangaColorFilterConfig.kt | 23 | 按书滤镜 JSON | **已移植** |
| config/MangaScrollMode.kt | 11 | 滚动模式常量 | **已移植** |

---

## 2. 能力边界（先探能力，再动手）

### 2.1 探测方法

- 优先 MCP `harmonyos_developer_knowledge`：**两次调用均返回 server is disconnected**（本会话），
  无法用知识库作答；该项作为环境限制登记，不代表平台结论。
- 退化为**本地 SDK 类型声明 + 上游依赖清单**取证：
  - SDK：`.ohos-sdk/linux/26.0.0/ets/{api,kits,component}`
  - 上游依赖：`app/build.gradle.kts` 的 `comicImplementation` 与 `app/src/main/assets/manga-inpaint` 内容。

### 2.2 结论表

| 能力 | 上游实现 | 本 SDK 证据 | 结论 |
| --- | --- | --- | --- |
| 图片解码/显示 | Coil + Bitmap | `@ohos.multimedia.image`：`createImageSource(uri/fd/buf)`、`ImageSource.createPixelMapSync`、`PixelMap.readPixels`；`Image` 组件支持网络/文件 URI | **支持**。本端直接 `Image(uri)`，不经 Coil；本地字节走 `ReaderImageLoader` 同款 `image.createImageSource` 路径 |
| 手势/缩放/翻页 | Compose Canvas + 手势 | `PinchGestureHandler` / `PanGestureHandler` / `TapGestureHandler`（component/gesture.d.ts），`Swiper.vertical/disableSwipe` | **支持**。捏合 1–4x、放大平移、双击、左右点击、Swiper 横向/纵向 |
| 色彩滤镜 | ColorMatrix | `@ohos.graphics.drawing`：`ColorFilter.createMatrixColorFilter(matrix: number[])`；`Image.colorFilter` 接受 drawing.ColorFilter | **支持**。灰度/墨水屏/红绿蓝透明矩阵按上游公式生效 |
| 本地推理（气泡遮罩/修复） | ONNX Runtime Android + `assets/manga-inpaint` | SDK `api/` 无 onnx/onnxruntime 模块；`@ohos.ai.mindSporeLite` 存在（可加载 `.ms`，file/buffer/fd），但：①上游模型是 ONNX 管线；②仓库 `assets/manga-inpaint` 只有 LaMa/MI-GAN 许可证与 NOTICE，**没有模型文件**；③环境无 MindSpore Lite 转换工具链 | **不支持**。MindSpore Lite 只是「平台有通用推理运行时」，不能等价为「上游推理可跑」 |
| OCR（文字识别） | Google ML Kit text-recognition（中/日/韩） | SDK 无 mlkit 模块（Android-only） | **不支持** |
| 翻译/叠加层排版 | Paddle 检测 + MLKit OCR + 翻译 + 排版 | 依赖上面两项 + 云端翻译配置 | **不支持** |
| 渲染层是否还有别的替代 | — | 无 ONNX、无 MLKit、无 Paddle；MindSpore Lite 需模型转换（离线） | **无可行替代**，按「本 SDK 不支持」呈现 |

形态结论：漫画阅读器（翻页/缩放/进度/目录/设置）**可做**；翻译/气泡遮罩/OCR **不做**，
设置面板「自动阅读」页底部以禁用行 + 原因呈现（`MangaSettingsView.autoReadContent`）。

---

## 3. 产物（本端 13 文件）

| 文件 | 行数 | 对应上游 |
| --- | ---: | --- |
| config/MangaReaderConfig.ets | 182 | config/ 三个文件 |
| MangaReaderContract.ets | 224 | MangaReaderContract.kt（状态子集） |
| MangaReaderModel.ets | 697 | MangaReaderViewModel.kt（可做部分，含 #353 PR1 数据链接线 + PR2 换源/缓存动作） |
| MangaChapterPageLoader.ets | 141 | data/repository/manga/MangaChapterPageLoader.kt + BookHelp.flowImages（**只被 data/repository/manga/MangaReaderDataRepository 调用**；#353 PR1 后 UI 侧不再直接使用） |
| MangaPageSpread.ets | 182 | MangaPageSpread.kt（逐函数） |
| MangaColorMatrix.ets | 60 | MangaReaderScreen.kt:2448 mangaColorMatrix |
| MangaCatalogView.ets | 106 | MangaReaderSheets.kt Catalog |
| MangaSourceActionsView.ets | 165 | MangaReaderSheets.kt:69 SourceActions（换源 + 刷新章） |
| MangaCacheActionsView.ets | 96 | MangaReaderSheets.kt:315 CacheActions（当前/后续/全部） |
| MangaCacheRangePolicy.ets | 56 | MangaReaderViewModel.kt:1078-1107 cacheChapters 区间算法 |
| MangaSettingsView.ets | 445 | MangaSettingsPanel.kt（可做项） |
| MangaReaderView.ets | 893 | MangaReaderScreen.kt + Overlays + Interaction（含 PR2 两个面板；#433 C5 起上下栏并入统一阅读壳） |

合计 **3247 行**（表内 12 行之和；上游 7,859 行；未移植部分见 §4.2，主要是翻译/OCR 推理链、Coil 管线、跨章预合成）。

---

## 4. 逐项对照

### 4.1 已实现且生效

- 滚动模式：左到右 / 右到左（数组倒序+索引映射）/ 上到下（Swiper 纵向）/ 条漫 / 条漫有空隙；
- 缩放：双指 1–4x、放大平移（夹取）、双击 1x/2.5x、缩放时禁 Swiper 滑动；
- 点击区域：左 1/3 上一页、右 1/3 下一页、中间菜单；首/末页翻章；`disableClickScroll` 生效；
- 章节加载：`AppModule.parserOf(book).loadChapterContent` → `imgPattern`（逐字照抄上游）→ `getAbsoluteURL`；
- 进度：`BookRepository.upReadProgress(bookUrl, chapterIndex, pageIndex)`；启动按 `durChapterIndex/durChapterPos` 续读；
- 目录：全章列表（卷显示、点击卷跳卷内首章）、当前章高亮、跳转；
- 设置：滚动模式/页面缩放/缩放起点/宽页模式/双页（含封面单页/反转/错位）/禁用缩放/禁用动画/禁用淡入/禁点击滚动/长按/自动背景/侧边距；页脚 4 开关（存 `footerConfig` JSON，跨会话/跨重启保持，见 §4.4）；菜单隐藏书名；滤镜（灰度/墨水屏阈值/红绿蓝透明/亮度落库）；自动阅读速度；
- 设置写回：滚动模式/背景/滤镜 → `Book.readConfig.mangaScrollMode / mangaBackground / mangaColorFilter`（上游 Book.ReadConfig 嵌套类，本端同构）；页脚 → `MangaSettings.footerConfig`（`MangaFooterConfig` JSON，`PreferKey.mangaFooterConfig`）；其余 → `SettingsGateways.manga.update`；
- 自动阅读：按速度定时翻页，章末自动下一章；
- 错误态：整章失败可重试；单页失败可重试（重建 Image）。

### 4.2 未实现及原因

| 项 | 原因 |
| --- | --- |
| 翻译 / OCR / 气泡遮罩修复 / 修复后叠加层 | §2.2：ONNX Runtime、MLKit、Paddle 模型均不具备 |
| 横屏双页 spread 渲染 | `buildMangaSpreads` 纯函数已移植，但 Swiper 的按 spread 索引/宽页拆分渲染未接；当前双页设置只影响设置值，不改变渲染。**处置方式：入口保留但明确标注不可用**——设置面板「双页显示」行描述写明「本批仅落配置，渲染未接，见 PORTING.md D1」，用户能看到功能、看到限制条件，见差异 D1 |
| Coil 渐进加载/边色采样/自动背景真实取色 | ArkUI Image 无下载进度与边色读取；自动背景简化为黑 |
| 跨章预合成（ChapterTransition/ChapterEdge 状态机） | 上游按可见范围拼相邻章页；本端按章加载，边界用翻章动作 |
| 源操作 sheet 的其余四项（登录 / 付费 / 编辑源 / 禁用源）与独立 ChangeSourceSheet | #353 PR2 只落「换源 + 刷新章节」与缓存三档；登录依赖书源 WebView 登录态、付费走 payAction、编辑源与禁用源各有独立入口，均出界另卡 |
| 保存图片/分享（PageActions sheet） | 依赖系统分享/文件选择器，须平台替身；单独拆卡 |
| 音量键翻页 | ArkUI 组件无按键事件，需 EntryAbility 转发，未接 |
| 九宫格点击动作编辑 | 位置命中未实现；当前固定左右翻页/中间菜单 |
| 条漫行槽位高度上限（BitsNeedForSize 防护） | ArkUI 无 Compose 约束位限制，不需要 |
| MangaBookSnapshot / 换源快照 | 上游 `changeSource` 的迁移面已落地（`MangaReaderActionRepository.changeSource` :370 + `migrateTo` 字段搬运）；#353 PR2 已接 UI 入口，快照模型本体仍未单列 |

### 4.2a 数据链接线（#353 PR1，2026-12-15）

**上游锚点**：`ui/book/manga/MangaReaderViewModel.kt` 的章节页加载走 `MangaReaderDataGateway.loadChapter`，
实现是 `data/repository/manga/MangaReaderDataRepository.kt`（内部 `MangaChapterPageLoader`，本地书另走 `LocalMangaLoader`）。

**改动前**：`MangaReaderModel.ets` 自带 `MangaChapterPageLoader`，直接 `AppModule.parserOf(book).loadChapterContent`；
`AppModule.mangaReaderDataRepository` 已装配但**产品树零调用点**，`LocalMangaLoader` 也随之不可达（CBZ/zip 走不到）。

**改动后**：模型只持有 `MangaReaderDataGateway`，`openChapter` 调 `dataGateway.loadChapter(book.bookUrl, chapterIndex)`，
`dispose()` 调 `dataGateway.releaseAllChapterResources()`。

| 读数 | 改动前 | 改动后 |
| --- | ---: | ---: |
| `MangaReaderModel.ets` 直连 `this.loader` 处 | 2 | 0 |
| UI 侧 `MangaReaderDataGateway` 注入点 | 0 | 1（`MangaReaderView.aboutToAppear` → `AppModule.mangaReaderDataRepository`） |
| `MangaReaderDataRepository` 产品树调用点 | 0 | 1 |
| `LocalMangaLoader.supports/chapters/load` 可达路径 | 无（`:175/:253` 永不执行） | 经 `loadChapter` 直达 |

**未新写第二份图源解析**：canonical 仍是 `MangaChapterPageLoader.extractImageUrls`（`cases/manga-page-source-extract` 钉住 sha256，本 PR 未动该文件）。

**未验证项（设备）**：监听是本地 CBZ 打开后 `loadChapter` 落到 `LocalMangaLoader.load`、章节页序按 `compareAlphanum`；本 PR 只做静态与构建验证。

### 4.2b 换源 / 缓存两个 sheet（#353 PR2，2026-12-15）

上游两个 sheet 的锚点：`MangaReaderSheets.kt:69` `MangaReaderSourceActionsSheet`（自定义按钮 / 换源 / 刷新章节 / 登录 / 付费 / 编辑源 / 禁用源）与 `:315` `MangaReaderCacheActionsSheet`（CURRENT / FOLLOWING / ALL 三个动作方块）。

本批只落前者的「换源 + 刷新章节」与后者三档，其余动作出界（见 §4.2）：

| 环节 | 上游 | 本端 |
| --- | --- | --- |
| 入口 | 顶栏菜单项 → `MangaReaderIntent.OpenSourceActions` / `OpenCacheActions` | **#433 C5 起迁统一壳上栏尾入口**（「换源」「缓存」两项，`ReaderShell.titleBarOf` 尾菜单）→ `MangaReaderModel.openSourceActions` / `openCacheActions`（`MangaReaderView.ets`） |
| 换源 | 独立 `ChangeSourceSheet` 选源 → `MangaReaderActionRepository.changeSource(currentBookUrl, book, toc)` | 同一 sheet 内展开书源列表（官方列表行组件）→ `ChangeSourceUseCase.findCandidate` → 同一动作仓储；形态差异见 D9 |
| 刷新章 | `RefreshChapter`：先 invalidate 当前章再重取 | `MangaReaderModel.refreshChapter`：`invalidateChapter` + `retainChapterResources(空集)` + `reloadContent` |
| 缓存 | `cacheChapters(selection)` → `execute(listOf(index))` / `executeRange(...)` | `MangaCacheRangePolicy.mangaCacheRangeOf` → `AppModule.cacheBookDownload.startByRange` |

**区间算法单源**：`MangaCacheRangePolicy.ets` 是唯一实现（CURRENT 取 `[i,i]`；FOLLOWING 取 `[i+1,count-1]` 且当前已是末章返回 null；ALL 取 `[0,count-1]`），由 `cases/manga-reader-sheets` 以 12 行重放 + 文件 sha256 钉住。

**未新写第二份**：换源复用 `ui/book/info/ChangeSourceUseCase`（与书详情选源同一入口）；图源解析仍归 `MangaChapterPageLoader.extractImageUrls`，本批未动该文件。

**未验证项（设备）**：真实书源上的搜索往返是否命中同名书、换源后数据库最终状态与续读位置、下载队列是否真推进、失败提示的展示形态。本批只做静态、构建与编译面验证。

### 4.3 页脚配置持久化（2026-12-01 接线）

上游把页脚 4 开关存进 `MangaSettings.footerConfig`（GSON 序列化的 `MangaFooterConfig`），读在
`MangaReaderViewModel.kt:1429`（readSettings），写在 `MangaReaderViewModel.kt:1040-1060`（updateFooterSetting），
落盘键 `PreferKey.mangaFooterConfig`（`MangaSettingsRepository.kt:43/93`）。本端 2026-12-01 接上同一条通路：

| 环节 | 上游 | 本端 |
| --- | --- | --- |
| 序列化 | GSON `toJson/fromJsonObject` | `data/model/MangaFooterConfig.ets` 的 `toJson/fromJson`（9 字段、声明序；空串/坏 JSON 回退默认） |
| 读 | `readSettings` 反序列化后填 `MangaReaderSettings` | `MangaReaderSettings.from`（`MangaReaderContract.ets`） |
| 写 | `updateFooterSetting` → `settings.copy(footerConfig = GSON.toJson(config))` | `MangaReaderModel.persistFooterBool` → `SettingsGateways.manga.update` 改 `MangaSettings.footerConfig` |

C 类偏差：坏 JSON 上游抛异常，本端回退默认值（避免一条坏配置让阅读器打不开）；可证范围「合法 JSON 往返逐字段一致」，
失效范围「上游抛异常这一行为未复刻」。

### 4.4 差异（与上游行为不同的地方，逐条登记）

- **D1 双页渲染未接**：`buildMangaSpreads` 已移植但视图只用单页；双页设置会落库并在设置页回显。处置方式是**保留入口并写明「本批仅落配置，渲染未接」**（可发现 + 原因 + 条件），不是隐藏入口。下一批接 spread 渲染时无需改设置/接口。
- **D2 自动背景**：上游按图片边缘色动态取背景（提取边色→亮度判定）；本端固定黑，`autoBackground` 开关只决定黑/主题背景。
- **D3 滤镜亮度项**：上游矩阵不使用 `filterLight`（只落配置）；本端照抄（矩阵不用它），但 `MangaColorFilterConfig.toJson` 会写回，避免丢失用户配置。
- **D4 双页反转**：上游在 spread 渲染时交换左右页；本端未接渲染，设置值仅落库。
- **D5 页面缩放类型**：上游 FIT_WIDTH/FIT_HEIGHT 由 Compose ContentScale 精确布局；本端映射到 ArkUI ImageFit（Contain/Fill/None/Auto），FIT_WIDTH/FIT_HEIGHT 退化为 Contain，见 §4.2。
- **D6 章数展示**：底栏「章 N/M」通过章节标题反查目录下标（模型未单独暴露 chapterIndex）；重名章节可能定位到第一个同名。
- **D7 进度条拖动**：拖动时逐帧 `setCurrentPage` 并落库（上游有节流）；ArkTS `onChange` 频率低于 Compose，未额外加节流。
- **D8 图片错误态**：Image onError 后仅重试当前图（重建节点），不自动降级占位图（上游有占位/重试策略）。
- **D9 换源面板形态**：上游 SourceActions 的「换源」格子弹独立 `ChangeSourceSheet`；本端把书源列表展开在同一个 sheet 内（控制层按新 UI 自由组织，AGENTS.md §2）。可证范围「选源后走 changeSource 同一条落库链」；失效范围「上游两个 sheet 之间的转场与返回栈未复刻」。
- **D10 两个面板的动作方块自建**：源操作/缓存面板的方块是 `Column + Text` 自建，非 HDS 组件。依据与证据同 `ui/book/info/PORTING.md` §9.1：UIDesignKit 26.0.1 的 `HdsActionBar` 的 `ActionBarButtonOptions` 只有图标档（`baseIcon`/`altIcon`/`iconSize`），无文案方块、无 `HdsButton`；书源列表行已改用官方 `HdsListItemCard`。

---

## 5. 平台占位（入口保留 + 明确标注不可用，不隐藏）

- 设置 → 菜单：顶部/底部液态玻璃、底栏浮动/模糊/紧凑、菜单配色（7 种）——需 Material3 动态取色与模糊管线；
- 设置 → 菜单：九宫格点击动作（9 项）——位置命中未实现；
- 设置 → 自动阅读页底部：漫画翻译 / OCR / 气泡遮罩修复 —— §2.2。

以上全部以 `disabledRow`（灰显 + 原因文案 + 无障碍名）渲染：**入口保留、原因可读、条件可查**。这不是「隐藏」，也不是「点了没反应的假入口」——用户能看到功能存在、为什么不可用、需要什么条件才能用。

---

## 6. 集成（#433 C5 起并入统一阅读壳，本目录不再有独立入口屏）

```ts
// ui/main/MainNavGraph：漫画与文本同一个壳，形态在壳内按书类型位判定
ReaderShell({
  bookUrl: this.mangaParam().bookUrl,
  chapterIndex: this.mangaParam().chapterIndex,
  onExit: () => { /* 宿主导航返回 */ }
})
```

- 挂载链：`MainShell.openShelfBook`（`BookType.image` 位）→ `MainNavigator.navigateToRoute(ROUTE_READ_MANGA, MangaReaderParam)`
  → `ui/main/MainNavGraph.ets`（ROUTE_READ_MANGA 分支）→ `ui/reader/ReaderShell.ets`（`openBook` 取 `contentFormOf(book.type)` 定形态）
  → 壳 bodySlot `MangaReaderView`（本目录）+ 壳尾槽 `ui/reader/ReaderBottomBar.ets`（manga 形态）。
- `MangaReaderRouteScreen.ets`（33 行薄壳）已随 #433 C5 删除（AGENTS.md §5.1 替换即删除）；上栏 = 壳的 HdsNavDestination 标题栏
  （书名/章节名 + 尾入口 自动/换源/缓存），下栏 = 壳尾槽 manga 形态（行1 翻页 / 行2 目录·缩放·设置）。
- 上下栏显隐 = 壳 `chromeVisible`（主体中央点按上行 `onChromeToggle`）；壳→芯命令走 `ReaderBottomActionJump` 单槽 +
  `bottomActionSeq`（本组件 `onBottomActionSeqChange` 消费，定式同 `ReaderView`）。
- 上游 RouteScreen 的 Activity Result / 生命周期 / Intent 参数三面仍未实现，此后无独立文件承载（见 §5 与 §4.2）。
- 本组件不写导航、不碰 `ui/main/**`（路由改动只落在 `MainNavGraph` 一处）。

---

## 7. 验证

- 隔离探针（HEAD 干净树 + 只叠加本域 10 文件 + 移除 HEAD 遗留 `ui/_probe_tmp_contract.ets`）：
  **531 模块 / 0 error / 0 warn / PASS**（命令与书源批次相同：`reachability-probe.ts`，SDK 26.0.0，hvigor 取 .ohos-tools）；
- 未跑 assembleHap（Lead 统一构建）；
- 未做真机手势/图片加载实测：翻页/缩放/进度条只在探针（编译）层验证，真机行为需设备测试。

---

## 8. 已知上游行为（照抄，不修）

- `AppPattern.imgPattern` 只匹配双引号 `src="..."`，单引号/无引号图片会被跳过（上游既有局限，照抄）；
- 章节无图片且非卷 → 直接报「章节内容为空」（上游 MangaChapterPageLoader 同样抛错）。
