# 书架重建盘点（ui/main/bookshelf）

上游：`app/src/main/java/io/legado/app/ui/main/bookshelf/`，**12 个文件 7,635 行**。
本端现状：`BookshelfScreen.ets` + `BookshelfViewModel.ets` + `BookshelfContract.ets`（P1 重建已上线），
旧宿主 `BookshelfRouteScreen.ets`/`BookshelfManagePanel.ets`/`view/BookshelfView.ets` 已于 2026-12-01 删除；
另有 `ui/book/manage/`（书架管理，另一波次）871 行。基线提交 cac41d19d。

## 1. 上游文件构成与归属

| 上游文件 | 行数 | 职责 | 本端现状 | 重建归属 |
| --- | --- | --- | --- | --- |
| BookshelfScreen.kt | 1,889 | 页面主体：顶栏、分组条、网格/列表、长按菜单、多选、下拉刷新、空态 | BookshelfRouteScreen 413（壳） | **P1 页面** |
| BookshelfViewModel.kt | 1,436 | 页面 VM：分组过滤/排序/刷新/多选/私密/封面预取触发 | 无（逻辑散在旧 page 与壳里） | **P1 契约 + VM** |
| BookItem.kt | 1,104 | 书架条目：网格项、列表项、封面、进度、状态角标、菜单 | 无（旧 view/BookshelfView 自带一份简陋版） | **P1 条目组件** |
| BookshelfConfigSheet.kt | 784 | 书架设置弹层（显示项、排序、分组行为、封面） | 无 | P2 弹层 |
| GroupManageSheet.kt | 378 | 分组管理弹层（增删改排序、批量移入） | 部分（旧的 groupEditor 面板 ~60 行） | P2 弹层 |
| BookshelfCoverPreloader.kt | 342 | 封面预取（滚动前预加载、内存缓存） | 无 | P3 性能 |
| BookshelfUiState.kt | 186 | 状态契约：BookshelfGroupSelectorState / BookshelfOverlay / BookshelfIntent | 无 | **P1 契约** |
| BookShelfItem.kt | 136 | 条目数据模型（BookUiItem）、isLocked 判定 | 无 | **P1 契约** |
| BookGroupUi.kt | 27 | 分组 UI 模型（BookGroup → 带计数/封面的 UI 投影） | 无 | **P1 契约** |
| autoGroup/AiAutoGroupSheet.kt | 734 | AI 自动分组弹层 | 无 | ✋ AI 波次 |
| autoGroup/AiAutoGroupViewModel.kt | 500 | AI 自动分组的 VM | 无 | ✋ AI 波次 |
| autoGroup/AiAutoGroupContract.kt | 119 | AI 自动分组契约 | 无 | ✋ AI 波次 |

按块汇总：
- **页面 + 状态 + 条目（P1）**：1,889 + 1,436 + 1,104 + 186 + 136 + 27 = **4,778 行**（62.6%）
- **弹层（P2）**：784 + 378 = **1,162 行**（15.2%）
- **性能（P3）**：342 行（4.5%）
- **AI 自动分组（不属本波次）**：1,353 行（17.7%）

## 2. 重建时的文件划分（建议）

    ui/main/bookshelf/
      BookshelfContract.ets      // 对应 BookshelfUiState.kt：UiState / Intent / Overlay / GroupSelectorState
      BookshelfModels.ets        // 对应 BookShelfItem.kt + BookGroupUi.kt：BookUiItem / 分组 UI 投影 / isLocked
      BookshelfViewModel.ets     // 对应 BookshelfViewModel.kt（P1 部分；AI/私密接线留空并标注）
      BookshelfScreen.ets        // 对应 BookshelfScreen.kt 的页面骨架
      BookItem.ets               // 对应 BookItem.kt：BookshelfGridItem / BookshelfListItem
      GroupManageSheet.ets       // P2
      BookshelfConfigSheet.ets   // P2
      BookshelfRouteScreen.ets   // 现有壳保留，内部换成新 Screen

依赖的方向：`ui/main/bookshelf → ui/widget`（组件库）、`→ data/repository`（书/分组/进度）。
**不引入** `view/BookshelfView.ets`（1.0 老实现，重建完成后删除）。

## 3. 可直接复用的本端组件（已有）

| 上游用途 | 本端组件 |
| --- | --- |
| 分组 chip/列表卡 | `ActionChip` / `GlassCard` / `NormalCard` |
| 封面 | `BookCoverView`（网络/本地/色块三段回退） |
| 顶栏 | `GlassMediumFlexibleTopAppBar` + `TopBarNavigationButton/ActionButton` |
| 搜索 / 排序 | `SearchBar` / `CompactSearchField` / `AppTabRow` |
| 空态 | `EmptyMessage` |
| 下拉/长按菜单 | `roundMenuElements` → 原生 `bindMenu` |
| 加载中 / 错误 / 到底 | `LoadMoreFooter`（含 autoLoad） |
| 多选（列表页） | `AppCheckbox` + `ListScaffold`（多选底部条待 SelectionBottomBar，尚未移植） |
| 弹层 | `AppModalBottomSheet` / `AppAlertDialog` |
| 设置行（设置弹层） | `Compact*` / `SettingItem` / `SwitchSettingItem` |

## 4. 契约草案（对应 BookshelfUiState.kt）

    export class BookUiItem {          // 上游 BookShelfItem.kt 的 BookUiItem
      bookUrl: string; name: string; author: string; kind: string;
      coverPath: string; durChapterTitle: string; durChapterPos: number;
      isRead: boolean; isLocal: boolean; isUpdateError: boolean; isAudio: boolean;
      groupId: number; latestChapterTitle: string; readTime: number;
    }
    export class BookshelfGroupUi {    // 上游 BookGroupUi.kt
      groupId: number; groupName: string; bookCount: number; show: boolean;
    }
    export class BookshelfUiState {    // 对应 BookshelfUiState.kt 的 P1 字段
      items: BookUiItem[]; groups: BookshelfGroupUi[]; groupSelector: BookshelfGroupSelectorState;
      overlay: number;               // 枚举替代 BookshelfOverlay（NONE/GROUP_MENU/...）
      isLoading: boolean; isMultiSelect: boolean; selectedIds: string[];
      isRefreshing: boolean; refreshingText: string; emptyText: ResourceStr;
    }
    export enum BookshelfIntentKind { LOAD, SELECT_GROUP, TOGGLE_LAYOUT, CHANGE_SORT,
      REFRESH_ALL, OPEN_BOOK, OPEN_BOOK_MENU, TOGGLE_MULTI_SELECT, ... }
    export class BookshelfIntent { kind: BookshelfIntentKind; groupId: number; bookUrl: string; sort: number; }

文本一律 `ResourceStr`（资源已就位）；数据直连 `AppModule.books/bookGroups`（与 ui/main 现有页面一致）。

## 5. 依赖与冲突

- **等 agent-4**：它正在改 `view/BookshelfView.ets`（4 处小改，加书架管理入口）。重建不碰该文件，
  但它改完后新页面才接（避免同一入口两处实现同时变）。
- **与 ui/book/manage 的边界**：管理页（批量选择、分组管理、删除）已经在 agent-4 那边实现，
  重建的书架页只保留「入口」，不重复实现管理功能。
- **不移植（本轮）**：封面预取（P3，等 ArkUI 图片缓存方案）、AI 自动分组（AI 波次）、
  私密书籍解锁（PrivateAccessGateway 未移植，先按非私密渲染并在文件头标注）。

## 6. 前端面骨架对齐（2026-12-01 重做，口径 docs/ui-spec-bookshelf.md A 部分 + docs/ui-hds-guidelines.md §9）

现网书架从 `view/BookshelfView.ets`（手绘 Column+Row 标题栏与圆角 chip）切到 `ui/main/bookshelf/BookshelfScreen.ets`。
开发期开关 `MainScreen.USE_NEW_BOOKSHELF` 已于 2026-12-01 与新屏一起收口，旧宿主 `BookshelfRouteScreen.ets`、
`BookshelfManagePanel.ets` 与 `view/BookshelfView.ets` 同批删除（可达图证据见 `scripts/deadcode-reachability.mjs`）。

### 6.1 骨架（按规格 A1 的三段式）

| 区块 | 上游 | 本端实现 |
|---|---|---|
| 顶栏标题 | `TopAppBar` 标题（分组名 / 书架）+ 编辑态副标题 | 壳层 HdsNavigation titleBar（pages/Index.ets 渲染）：常态 = 当前分组名（0 → 「书架」）；编辑态 = 不改写（issue #303：计数迁入页内 SelectionTopBar 动作行，标题保持上次常态值） |
| 顶栏动作 | 搜索 + ⋮（2 个）；编辑态 6 个批量图标 | 常态 = 壳层 2 图标（magnifyingglass / ellipsis_circle）；编辑态 = 页内共用 SelectionTopBar（issue #303 统一版式：✕/已选择N项/弹性空白/全选/反选/标签处理/删除，§7.7；旧「移动到分组」等入口已随 2026-12-13 用户令③删） |
| 顶栏下沿 | 搜索框（上）+ 分组条（下） | 内容区首两行：`Search`（仅内联筛选态）+ `AppTabRow` |
| 分组条 | `AppTabRow.kt`（左对齐纯文字、可横滑、无数量） | `AppTabRow`（同源组件）——**不带数量**；标签整块用 `Button` 承载以进 tab 序 |
| 分页 | `HorizontalPager` | `Swiper`（`loop(false)` / `indicator(false)`），左右滑切分组 |
| 书籍区 | `LazyVerticalGrid` | `Refresh` + `Grid/GridItem` + `LazyForEach`（key = bookUrl，按宽度断点切列数） |
| 列表态 | `LazyColumn` | `List/ListItem + LazyForEach` |
| 选择模式功能栏 | 顶部居中摘要卡 + 批量操作 | 2026-12-13 用户令①动作上顶栏：`SelectionActionBar` 整体退役删除（§7.7）；issue #303 起 = 页内共用 `SelectionTopBar`（与发现页同一组件）；标签处理仍 SelectionTagSheet bindSheet |
| 弹层 | `ModalBottomSheet` | 单个 `bindSheet` + `sheetMode`（排序 / 新建分组 / 标签规则 / 标签设置 / 选择模式标签处理；旧「移到分组」面已删） |
| 空态 | 两种文案（书架空 / 搜索无结果） | `EmptyMessage`：书架空 =「书架还空着，先去搜索书籍或从发现里添加吧！」；搜索无结果 =「没有书籍，尝试全局搜索」+ 按钮 |

### 6.2 操作习惯核对（ui-baseline §5 + 规格 A8）

- [x] 点击书卡 → **进阅读器**（`onOpenBook(bookUrl, bookType)`；宿主按类型分派 阅读页 / 漫画页 / 朗读页）
- [x] 长按书卡 → **进入选择模式并选中该书**（P4 拍板；详情入口 = 卡片角标信息钮 `onOpenInfo(bookUrl)` → 宿主 MainShell 就地 bindSheet 拉起共享 `BookSheet`（默认落「书籍信息」标签），不入导航栈；#324）
- [x] 搜索图标：点击 = 全局搜索二级页（ROUTE_SEARCH 路由 push，NavDestination 官方默认转场；2026-12-13 L2 用户令：全屏浮层退役）；长按 = 展开/收起内联筛选条
- [x] 内联搜索框回车 = 全局搜索二级页（带词，SearchParam.key）
- [x] 长按书卡 = 进选择模式（2026-12-13 用户令）；⋮ 菜单 = 导入 / 标签管理 / 批量管理（键面瘦身 3 键口径）
- [x] 选择模式：首行动作行 = 共用 SelectionTopBar（issue #303 统一版式：✕ 退出 + 「已选择N项」计数（自壳层标题迁入）+ 弹性空白 + 全选 / 反选 / 标签处理 / 删除；#262 定稿：功能项只在顶部动作行，不落底部浮动条；动作行在页面 Column 首位、紧贴壳层标题栏下方）
- [x] 标签处理 → 单层 bindSheet 全部自定义标签（groupId > 0）复选列表：初始勾选 = 选中书籍标签并集（books.group 位或）；勾 = 批量加、取消 = 批量移除（位掩码口径同 TagGroupRuleApplier / BookshelfQuery）
- [x] 删除 → 确认弹窗（文案含选中数量）→ 整本下架：先删章节行、再删书行（上游 DeleteBooksUseCase 顺序；deleteOriginal 删源文件与书源 onDeleteFromShelf 回调端口未接线，见 BookshelfViewModel 注释登记）
- [x] 返回 → 交给 `Navigation` 栈（本页是一级目的地，`hideBackButton(true)`）
- [x] 空态 → 文案 + 下一步动作（全局搜索）
- [x] 加载/失败态 → 读取失败 / 导入失败 toast
- [x] 触控热区 → 顶栏图标 40×40vp（HDS §2.3 下限），整卡 `Button` 承载
- [x] 下拉刷新 → `Refresh`（重读本地书架）；「检查更新」= ⋮ 单入口，2026-12-15 issue #352 已接上游「更新目录」链路（`domain/usecase/RefreshTocUseCase.ets`）
- [x] 外部刷新信号 → `@StorageProp('shelfRefreshTick') @Watch`（`MainNavigator.requestShelfRefresh`）

### 6.3 尺寸口径

| 项 | 值 | 出处 |
|---|---|---|
| 网格行/列间距 | 8 / 8 | 上游 `BookshelfScreen.kt:1789-1790`（用户任务书第 7 条） |
| 内容区左右留白 | 8 | 上游 `BookshelfScreen.kt:1785` |
| 封面比例 | 5:7 | 上游 `BookItem.kt:286` |
| 封面内边距 / 圆角 | 4 / 4 | 上游 `BookItem.kt:284` / `:288` |
| 书名 | 封面下方、居中、2 行 | 上游 `BookItem.kt:139-150` |
| 顶栏图标 / 热区 | 24 / 40 | `ui-hds-guidelines.md` §2.4 / §2.3（SDK sysResource.js 实测） |

> 与 `ui-hds-guidelines.md` §9 的**已知冲突**：该文档建议页面边距 20vp、卡片间距 12vp；本页按用户任务书第 7 条取上游的 8/8/8。
> 冲突已上报 Lead 裁决，未擅自改动。

### 6.4 分组过滤规则（`data/repository/BookshelfQuery.ets`）

| 情形 | groupId 入参 | 判据 | 结果 |
|---|---|---|---|
| 全部 | `GROUP_ALL = 0` | `groupId === 0` → 恒真 | 不过滤，返回所有书（含未分组） |
| 具体分组 | 分组的位掩码值 | `(book.groupId & gid) !== 0` | 命中该分组的书（一本书可属多组） |
| 未分组 | 无独立入口 | `book.groupId === 0` 且按具体分组过滤时 `0 & gid === 0` | 只在「全部」出现 |

### 6.5 已知坑：书架恒显示空态（2026-12-01 修）

- 现象：设备上 `books` 表有行、同进程其它读取路径正常，书架页始终空态；切分组 / 下拉刷新 / 切 tab 都不变。
- 真因（**不是**分组位掩码）：页面首帧在 `load()` 的 `await` 之前渲染（必然空），之后 ViewModel 原地改
  自己那份 `BookshelfUiState`，页面执行 `this.state = this.viewModel.state` 赋的是**同一引用**，
  `@State` 先做 `===` 比较判定未变化 → 不重渲染；同时 `sources` 是普通字段，赋值也不产生通知。
- 修法：`sources` 提升为 `@State`（每次重建赋新 Map）；`onChanged` 里用 `snapshotState()` 换**新实例**。
- 新增 `BookshelfUiState` 字段时必须同步加进 `snapshotState()`，否则该字段对应的界面会停在初值。

### 6.6 自检数字（2026-12-01，m1int 工作树，本批改动后）

```
grep -cE '^\s+(List|Grid|Search|Tabs|SegmentButton|SymbolGlyph|Refresh)\b' ui/main/bookshelf/BookshelfScreen.ets  # 12
grep -cE '^\s{12,}(Row|Column)\('                          ui/main/bookshelf/BookshelfScreen.ets  # 0
grep -cE '^\s+(List|Grid|Search|Tabs|SegmentButton|SymbolGlyph|Refresh)\b' ui/main/bookshelf/BookItem.ets      # 0（条目本身只摆 Image/Text/Stack）
grep -cE '^\s{12,}(Row|Column)\('                          ui/main/bookshelf/BookItem.ets      # 2（列表项 Row→Column→Text，见下）
grep -cE '#[0-9A-Fa-f]{6,8}'                                 ui/main/bookshelf/BookshelfScreen.ets  # 0
grep -cE '#[0-9A-Fa-f]{6,8}'                                 ui/main/bookshelf/BookItem.ets      # 0
```

- `BookItem.ets` 的 2 处深嵌套是列表项的 `Row → Column → Text`，属"系统没有对应组件"的普通排版，
  按 ui-baseline §2 允许（偶发 1–2 处，需注明原因）。

### 6.7 未完成（本批不做）

- 下拉刷新只重读本地库；「更新目录」网络刷新走 ⋮「检查更新」（issue #352 已接，见 §7.4）。
- 封面预取、**AI 自动分组**、私密解锁仍未移植（私密图标按上游门控，`privateEnabled` 恒 false → 不显示）。
  AI 自动分组本轮裁定**不接**：端上连 AI 配置面都没有（`ConfigHost.ets:110` 落占位、`ConfigNav.ets:86` implemented=false、
  `AiChatPorts.ets:44 AiProfilePort` 只有接口、`AiProfileRepository` 无构造点），`resolvePreset()` 必然空 → 接上去是「点了必失败」的入口。
  **离线替代（标签分组规则）已落地**，见 §6.9。
- 编辑态「下载」入口在，但 `DOWNLOAD_BOOKS` 意图未在 ViewModel 承接（点了是「该功能尚未移植」toast）。
- 网格书卡的「未读角标 / 更新圆点 / 左下类型标签」的**渲染**未做；数据面 2026-12-15 issue #352 已就位（`BookshelfModels.ets` 的 `BookUiItem.totalChapterNum/lastCheckCount` + `isNew()/getUnreadChapterNum()`）。
- 分组样式 3 档（标签 / 隐藏标签 / 文件夹）未做，恒为「标签」。
- 视频书没有独立播放页路由，按阅读页打开（偏差）。
- 管理页（`ui/book/manage`）仍用自己的 `BookshelfSortMode`（0/1/2）与设置存储，与本页 7 档排序未合并。
- 旧书架路径（`BookshelfRouteScreen` / `BookshelfManagePanel` / `view/BookshelfView`）已于 2026-12-01 删除：删掉 `MainScreen` 的 `USE_NEW_BOOKSHELF` 开关与 else 分支后可达图证明三者全不可达（`BookshelfView` 的唯一 importer 是 `BookshelfRouteScreen`），无新增类型错误。

### 6.8 设备实测三处修正（2026-12-01 第二轮）

**① 顶栏标题贴边、字被裁**

- 根因：`Navigation.title(CustomBuilder)` 的自定义 builder **不带任何左侧 inset**，内容从导航栏内容区 x=0 起排，
  加上外层没有安全区/边距，标题第一个字被裁掉左半。
- 修法：给两种形态（常态 / 编辑态）的标题根容器都加 `.padding({ left: TITLE_PAD_LEFT, right: 8 })`，
  `TITLE_PAD_LEFT = 20`（HDS 页面边距，`docs/ui-hds-guidelines.md` §2.1）。
  位置：`BookshelfScreen.ets:80`（常量）、`:530`（编辑态分支）、`:546`（常态分支）。
- 分组条同步对齐：`STRIP_PAD_LEFT = TITLE_PAD_LEFT - 12 = 8`（标签自身还有 12vp 文字内边距），
  让第一个标签的**文字**左边缘与标题文字左边缘对齐（`:82`、`:735`）。
- 未验证：`NavigationTitleMode.Mini` 是否会在自定义 builder 上再叠加一层内边距（需设备复测）。

**② 分组条选中态「蓝色下划线」**

- 先排除残留：`grep -n 'SubTabBarStyle\|barMode\|TabContent\|Tabs(' ui/main/bookshelf/*.ets` → **0 命中**，
  不是没删干净的 `Tabs` 指示器，是本端 `AppTabRow` 自己画的选中态。
- 上游形态（查证）：`AppTabRow.kt:41-58` 在 Material/Mochi 引擎下用 **Material3 `PrimaryScrollableTabRow`**
  （`edgePadding = 0.dp`、`divider = {}`、`minTabWidth = 0.dp`），其内置 `PrimaryIndicator` 是
  **与整个 tab 等宽、3dp 厚、贴在 tab 底边的细线**，颜色 = 主题 primary；**不是**背景胶囊
  （胶囊是 Miuix 引擎的 `TabRowWithContour`，见 `AppTabRow.kt:29-40`）。
- 结论：下划线本身是**对的**（蓝 = 主题 primary，本端 `WidgetColors.accent` 现在映射
  `sys.color.ohos_id_color_emphasize`），错的是几何：原来固定 `width(20) / height(2)`，比 tab 窄。
- 修法：删掉自绘 `Row`，改用 **按钮底边 border** 表达指示器（`AppTabRow.ets:41-49`）：
  `.border({ width: { bottom: 3 }, color: { bottom: selected ? accent : Color.Transparent } })`。
  用 border 而不是 `Row().width('100%')`，是因为后者在 `Scroll` 里会被解析成整屏宽（每个 tab 撑满一屏）；
  border 宽度随按钮内容自适应，天然等于 tab 宽。未选中时同宽透明，选中/未选中布局不跳动。
- 字重按上游 `labelLargeEmphasized` 统一为 Medium（`AppTabRow.kt:93`），选中态只靠颜色 + 指示器区分。

**③ 顶栏第二个图标形态（⋮ vs 四点）**

- 查证（`sysResource.js` symbol 段 3383–7410，逐名 grep）：
  - `ellipsis` —— **不存在**（这是「没查过」的权宜名，已从代码中移除）；
  - `more` —— 存在（id 125831425 / 码位 0xF0570），但设备截图实测渲染为**2×2 四点**；
  - `dot_grid_2x2` 同款四点；`dot_grid_1x2` / `dot_grid_2x1` 只有**两点**；
  - `ellipsis_circle` —— 存在（id 125833751 / 码位 0xF096C），三点 + 外圆环。
- **本 SDK 没有「裸三点竖排 ⋮」符号**。取最接近的 `ellipsis_circle`（三点语义在，多一圈圆环），
  位置 `BookshelfScreen.ets:585`。
- 回退方式：若评审认为圆环不可接受，把 `:585` 换回 `sys.symbol.more`（四点）或
  `sys.symbol.line_3_horizontal`（汉堡线），一行即可；本 SDK 内没有第四种选择。

**④ 书卡副标题「第5章(54)」（数据层，不在本卡域）**

- UI 侧只负责显示：网格卡 = 书名（2 行居中，主信息）+ 最近章节（1 行，次要信息），
  章节行**不是**唯一信息，符合「别让它成为唯一信息」的要求。
- 章名本身是 `第N章(N)` 是 TXT 分章规则没取到真实标题（数据层），本卡不改。

### 6.9 离线标签分组（2026-12-01 第三轮；替代 AI 自动分组）

- **上游链路**：`help/book/BookExtensions.kt:431/445 applyTagGroupRules`（纯本地正则 + 分组位或，无网络无 AI）
  + `data/repository/TagGroupRuleApplier.kt:6-15`；UI 入口在上游 `GroupManageSheet.kt:172-183`（`tag_group_sync`）。
- **本端功能点**（逐条对上游，入口都挂在现有 `SHEET_GROUP`，不新造 group-manage 覆盖层）：
  1. 「应用标签分组规则」——规则正则命中书的显示标签（`kind` + `customTag` 切分去重）→ `books.group_id |= 分组 id`，**只加不减**；
     规则表为空时按钮置灰并给说明（不静默成功）。
  2. 「管理标签规则」→ 独立 sheet：`List`+`ListItem` 列出规则、`TextInput`（正则 + 分组名）+`Button` 新增、行内删除。
     分组名除手打外，还有「已有分组」`bindMenu`（数据源 `BookGroupRepository.flowAll()` 里 `groupId > 0` 的组名）。
     这是**精简版**（上游是 `ui/tagGroupRule/` 整页：还有拖拽排序、导入导出、搜索、正则试匹配），本轮不做。
     **前端面交互改进（不是 1:1）**：上游 `TagGroupRuleEditSheet`（pin `2e2c63c` 该文件 `:123-131`）分组名是**纯输入框**，
     没有下拉；本端加下拉是为少造空组（手打错字 → `getByName`→新建 → 多一个空组），不改数据语义。
- **实现位置**：`BookshelfScreen.ets:62`（SHEET_RULES）、`:465-517`（open/load/add/delete/选分组菜单）、`:1103-1142`（应用 + 入口）、
  `:1185-1273`（rulesSheet）、`:1295`（dispatch）；ViewModel `:374-470`（含 `bookGroupNames`）；引擎 `help/book/BookExtensions.ets:168-278`。
- **可断言**（sqlite3 -readonly）：规则 `select id,pattern,groupName,"order" from tag_group_rules;`；
  归组 `select book_url,kind,custom_tag,group_id from books`（命中 = 旧值|组 id，未命中不变）；幂等重跑不变。
- **分组 id 与旧库**：分组 id 必须是 2 的幂（位掩码）。`BookGroupDaoImpl.insert` 已改为显式写 `group_id`；
  `getUnusedId` 再加一层 `getByID` 复核（**A 类偏差**，故意不复制上游「只靠 SUM 位运算」的缺陷，登记见
  `docs/known-deviations.md`「分组 id 分配（A 类）」）。复核层兜住旧库的连号 id、改选更靠后的位，
  但**不会自动迁移旧 id**。检测：
  `select group_id from book_groups where group_id > 0 and (group_id & (group_id-1)) != 0;`（非空 = 旧库中招）。

## 7. W2-v2 书架改造（2026-12-13，issue #183 规格 v2 书架节）

> 本节按 #183【用户拍板落账】P4 + 规格书架节逐条落账；替换即删除，同 PR 删旧实现（见 §7.5）。

### 7.1 功能点清单（规格 → 实现）

| # | 规格条目 | 实现 | 状态 |
|---|---|---|---|
| 1 | 顶栏键序（搜索/布局/下载→缓存管理） | `BOOKSHELF_BAR_KEYS` 三键经 `publishShellState` 发布；issue #200 裁定第三键 `open_cache_manage` 直达缓存管理页（「下载」入口），`open_check_updates` 单入口在 ⋮ 去双入口 | 已做 |
| 2 | 标签条 = 上游分组改名标签 | `TagStrip.ets`（Scroll+chip 行）；数据=BookshelfViewModel groups；`CHANGE_GROUP` intent 分派不变；DB 字段 groupName/groupId/order **不动** | 已做 |
| 3 | 「+」固定右侧不随滚动、右侧 padding 防遮挡 | `TagStrip` 行尾 `plus` 钮在 Scroll 之外；容器右 padding 4vp | 已做 |
| 4 | 长按标签 = 设置 Sheet（重命名/删除/排序，单层 bindSheet） | `TagSettingsSheet.ets`（SHEET_TAG_SETTINGS）；ViewModel 补 `renameGroup`/`swapGroupOrder`/`deleteGroup`（上游 GroupManageSheet 对应物） | 已做 |
| 5 | 短按书卡 = 进阅读器（分派不变） | `onTap` → `onOpenBook` → 宿主 `openShelfBook`，未动 | 已做 |
| 6 | **长按书卡 = 进批量选择模式**（P4 拍板） | `onLongPress` 常态 = `TOGGLE_EDIT_MODE` + 选中该书；批量态顶栏 =「已选X本 · 共Y本」 | 已做 |
| 7 | 详情入口 = 卡片角标信息钮（新落点） | `BookItem` 网格/列表项新增 `info_circle` 角标钮 → `onInfo` → `onOpenInfo` → 宿主 `MainShell.openShelfBookInfo` 就地 bindSheet 拉起 `ui/common/BookSheet`（默认「书籍信息」标签）；整页详情只从面板底部「整页」升格入口进（#324 替换即删除旧 push） | 已做 |
| 8 | 更多菜单下沉第二栏行尾 ⋮ | `TagStrip` 行尾 `ellipsis` bindMenu（`BOOKSHELF_MORE_KEYS` 12 键，dispatch 面零缩） | 已做 |
| 9 | 批量模式顶栏变化 | 编辑态 `shellMenuKeys=[]`（顶栏无图标），批量操作行在第二栏位置（全选/反选/下载/移动/私密/删除） | 已做 |
| 10 | 布局二态开关（Persist） | `shelfLayout` `@StorageLink` + `PersistentStorage.persistProp`（Index.ets 既有注册）不动 | 已做 |
| 11 | 下载 = 缓存管理入口（issue #200） | 顶栏第三键 `open_cache_manage` → `MainNavigator.navigateToRoute(ROUTE_BOOK_CACHE_MANAGE)` 直达（屏内直连，FindScreen 同款）；批量模式下载动作本体保留（EDIT_DOWNLOAD）；上游同语义项 = ⋮ bookshelf_management → onNavigateToCache（BookshelfScreen.kt:745-755） | 已做 |
| 12 | 占位首项取消 → 空态引导 | `emptyArea`：整架无书 = 全屏空态 + 「添加书籍」按钮；标签下无书 = 标签空态；有书无占位 | 已做 |
| 13 | 下拉 = 轻刷新（重动作「检查更新」进 ⋮） | `Refresh.onRefreshing` = `REFRESH_ALL` 重读库；「检查更新」= ⋮ 单入口（issue #200 去双入口：BAR/MORE 不再同键）→ `BookshelfViewModel.checkUpdateAll`（并发取目录/落库/汇报，issue #352） | 已做 |
| 14 | 标签管理入口 | ⋮ 菜单「标签管理」（`open_manage` → 既有 ROUTE_BOOK_MANAGE 接线不变） | 已做 |

### 7.2 替换即删除（本批删除清单）

| 删除项 | 位置 | 替代物 |
|---|---|---|
| 旧分组条 `AppTabRow` 引用 | `BookshelfScreen.ets`（原 :5 import / :33 注释 / :671-696 groupStrip builder） | `TagStrip.ets`（chip 形态，规格指定） |
| 旧「长按=详情」语义 | `BookshelfScreen.ets onLongPress`（原 :449-456） | P4：长按=批量；详情=角标信息钮 |
| 旧顶栏 12 键菜单表 `BOOKSHELF_MENU_KEYS` | `ShellMenuController.ets`（原 :13-17） | `BOOKSHELF_BAR_KEYS`（3：搜索/布局/缓存管理）+ `BOOKSHELF_MORE_KEYS`（12：旧 12 键 − toggle_layout + 检查更新） |
| 旧 `ShellMenuTitles()` 文案表 | `pages/Index.ets`（原 :109-130） | `ShellMenuController.menuTitle`（单源） |
| 旧「检查更新」下拉占位 | 无（原下拉=纯重读库） | 顶栏第三图标 + ⋮ 单入口；后端链路 2026-12-15 issue #352 已接（旧 toast 占位同 PR 删除） |

`AppTabRow.ets` 组件本体**不删**：仍有 3 个消费方（CastCapsuleStyleScreen / CacheMaintenanceScreen / WidgetGalleryScreen 自检页；AllBookmarkRouteScreen 已随 issue #284 于 2026-12-14 整页删除），非本页旧实现。

### 7.3 数据面（分组=标签，DB 零改动）

- UI 文案「分组」→「标签」只在本页/组件字符串与无障碍文本；`BookGroup`/`BookGroupDao`/`BookshelfQuery` 的字段与 SQL 零改动。
- ViewModel 新增 3 方法（`renameGroup`/`swapGroupOrder`/`deleteGroup`）走既有 `AppModule.bookGroups` DAO 面（`update`/`updateAll`/`delete(groupId)`/`moveBook(url,groupId)`），控制逻辑对齐上游 GroupManageSheet。
- `deleteGroup` 语义：组内书 `moveBook(url, 0)` 回「全部」→ `delete(groupId)` 删组（不迁书到别的组，与上游 delete(vararg) 一致）。

### 7.4 缺口与未验证（如实登记）

- **检查更新后端链路已接（issue #352，2026-12-15）**：上游锚点（W4-v2 更正，pin `2e2c63c` 直验）= `BookshelfScreen.kt:704-710` 菜单项 `BookshelfIntent.RefreshToc(uiState.items)` → `domain/usecase/RefreshTocUseCase.kt`（63 行）；`BookshelfViewModel.kt` 内无 `checkUpdate` 方法，W2 批登记的旧锚名有误、就地更正。本端落地 = `domain/usecase/RefreshTocUseCase.ets`（端口化 1:1）+ `ui/main/bookshelf/RefreshTocPorts.ets`（装配）+ `BookshelfViewModel.checkUpdateAll`（worker 池，并发 = `downloadCacheSettings.threadCount` 收敛 1..9，结束后按「成功本数/新增章数/失败本数」汇报）。旧 toast 占位同 PR 删除。证据 = `cases/refresh-toc-usecase/README.md`（步骤序 diff + 行为重放；无 golden：闭包命中 3c/3d）。
- 设备点检（长按批量、角标信息钮、标签设置 Sheet、行尾菜单防遮挡）留用户（任务书禁设备交互）。
- `@Preview` 3 处（TagStrip / TagSettingsSheet / BookshelfScreen）只在预览器渲染，未上设备。
- 【issue #200 裁定已落地（2026-12-13）】第三键改 `open_cache_manage`：顶栏键序 = 搜索/布局/缓存管理（下载直达），`open_check_updates` 单入口在 ⋮（BAR/MORE 不再双列）；#187 正文「⋮ 11 键 = 12 键删三键 +检查更新」与「第三图标=下载」两处对账失真，以本清单行 1/8/11/13 与 docs/known-deviations.md「书架键面对账勘误」节为准勘误。

### 7.5 复测反馈键面重写（2026-12-13，3.26.50，Goal #183）

> 用户复测 3.26.49 三条反馈直接重写（视图纪律：不分析、禁坐标计算）；本节与 §7.1 键面行冲突处以本节为准。

| 用户反馈 | 实现 | 状态 |
|---|---|---|
| 1. 书架顶栏改回图标形态（搜索 + ⋮ 2 图标） | `pages/Index.ets` homeTitleBarOptions：按页签键面渲染菜单图标（`shell_my_settings`=gearshape / `open_shelf_search`=magnifyingglass / `open_shelf_menu`=ellipsis_circle）；W1-v2 顶栏下沿 Search 行（bottomBuilder+shelfSearchRow）整体删除，主页避让 112→56vp（HDS MINI 标题栏规格高，具名常量 TITLE_BAR_HEIGHT_VP） | 已做 |
| 2. ⋮ 菜单瘦身为 3 项（导入含本地/远程、标签管理、批量管理） | `ShellMenuController.BOOKSHELF_MORE_KEYS` 12 键 → 4 键：`open_import_local`/`open_import_remote`/`open_manage`/`toggle_edit_mode`（导入按上游语义拆本地/远程两项）；菜单渲染迁 `pages/Index.ets` shelfMoreMenuContent（HDS 官方模式：菜单图标 componentId + promptAction.openMenu，ui-design-hdsnavigation §图标上绑定自定义menu） | 已做 |
| 3. 顶栏搜索按钮 = 开全局搜索浮层 | `runMenuKey('open_shelf_search')` → `openSearchCover('', DOMAIN_BOOKS)`（ModalTransition.DEFAULT 自下而上；2026-12-13 布局指令，原 ROUTE_SEARCH push 由浮层取代；内联筛选条提交/空态「全局搜索」/搜书入口同步改浮层）。2026-12-13 缺陷②复测点击无呈现 → 浮层宿主上收壳级 `pages/Index.ets`（见 §7.6） | 已做（宿主已迁壳） |

删除清单（本批）：

| 删除项 | 位置 | 去向 |
|---|---|---|
| 顶栏下沿搜索行 builder | `pages/Index.ets` shelfSearchRow + bottomBuilder（W1-v2 加） | 删除（顶栏回图标形态） |
| 旧 3 键顶栏键面 `toggle_layout`/`open_cache_manage` | `ShellMenuController.BOOKSHELF_BAR_KEYS` | 移出键面（dispatch/menuTitle 保留供其它屏复用） |
| 行尾 ⋮ 更多菜单 12 键 | `TagStrip.ets` moreButton/moreMenuItems | 上收顶栏 ⋮（键面 4 键；TagStrip 只留「+」） |
| 旧键 `open_group_sheet`/`open_sort_sheet`/`open_backup`/`open_replace_rules`/`open_txt_toc_rule`/`open_source_search`/`open_source_manage`/`open_web_service`/`open_check_updates` | `ShellMenuController.BOOKSHELF_MORE_KEYS` | 移出书架键面（dispatch 分支保留，供其它屏/后续登记复用） |

> 键面常量口径：BAR=2（搜索/⋮）、MORE=4（导入本地/导入远程/标签管理/批量管理）；`open_shelf_menu` 为新键名，`menuTitle` 单源补文案「更多功能」。

### 7.6 设备缺陷两处修复（2026-12-13 复测反馈，Goal #183）

> 视图纪律①：直接重写，不跑分析流水线。链路取证：⋮→导入中间页能打开 ⇒ Index 标题栏 action /
> ShellMenuController / runMenuKey 全活，两症状死点分别收敛如下。

1. **症状① 导入打开中间页 → 内联化**：`runMenuKey('open_import_local')` 由 `onOpenImportBooks()`
   （MainShell push `ROUTE_IMPORT_LOCAL` → ImportBookScreen）改派既有意图
   `BookshelfIntentKind.IMPORT_LOCAL_BOOKS`（`BookshelfViewModel.importLocalBooks` =
   `@kit.CoreFileKit` DocumentViewPicker 直拉 + importGivenFiles + 重读 + toast；空态「添加书籍」按钮同链路）。
   **替换即删除尾款（不在本车道写域，Lead 协调删除）**：`ui/book/import/ImportBookScreen.ets`（整文件）、
   `MainNavGraph.ets` :38/:99/:644-656/:788/:955-963、`MainNavKey.ets` :38-41/:286（ROUTE_IMPORT_LOCAL/
   ImportBookParam）、`MainShell.ets:306-308`（onOpenImportBooks 接线；删后 BookshelfScreen :83 死合同声明随删）。
2. **症状② 搜索图标点击无效 → 浮层宿主上收壳级**：旧绑定在 BookshelfScreen 根（HdsTabs/TabContent
   内嵌层）的 `bindContentCover($$searchCoverOpen)` 设备复测无呈现。现浮层唯一宿主 = `pages/Index.ets`
   ShellNavPage（HdsNavigation 根链）；页签屏 `openSearchCover(keyword, domain)` 只写
   `shellSearchCoverKeyword`/`shellSearchCoverDomain` 两键 + `shellSearchCoverRequestTick` 单调递增，
   壳侧 `@StorageProp @Watch` 消费 tick 开 `@State searchCoverOpen`（$$ 官方支持面 = @State，不依赖
   @StorageLink 两向）。本页浮层状态/builder/bindContentCover 三件已删（唯一宿主=壳，无并行两套）。
   发现/订阅屏内浮层归 disc-sub-topbar 车道，本车道未碰。
3. **死合同（MainShell 车道禁碰，回报 Lead）**：BookshelfScreen `onOpenShelfSearch`/`onOpenGlobalSearch`/
   `onOpenSourceSearch`/`onOpenImportBooks` 四回调页内零触发；对应 MainShell.ets :288-294/:306-308/:315-317
   旧 push 接线待 bar-float-v3 车道删除后，四处声明随删。
4. 顺带发现未改（超范围）：`BookshelfScreen.onShelfRefreshTick`（:316-319）连调两次 `viewModel.load()`，疑为重复行。

### 7.7 批量选择模式重设计（2026-12-13 用户令，Goal #183）

> 视图纪律：直接重写不跑分析；一切尺寸/图标/间距取官方推荐值（HDS 令牌 + 组件默认值 + ux-design 规范，
> 真源 viking://resources/huawei/ux-design/）。

**① 动作上顶栏（用户令①）**

| 项 | 实现 | 官方依据 |
|---|---|---|
| 顶栏动作组 | `editActionRow`：全选 / 反选 / 标签处理 / 删除 / ✕ 退出；符号 = `sys.symbol.checkmark_circle` / `swap` / `folder` / `trash` / `xmark` | Symbol 官方符号集（SDK sysResource.js 实证 trash/checkmark_circle/xmark 在库；swap 仓内既有用法） |
| 热区 | 40×40vp | 官方推荐最小可点面积 |
| 计数 | 壳层标题「已选X本 · 共Y本」（publishShellState 既有链） | titlebar（titlebar-0000001929628982）官方 title 形态 |
| 选中态 | 书卡角标勾选（BookItem editMode 分支，既有） | hmi-scenes-selection-0000001957005521 选中形态 |
| 底部动作条 | `SelectionActionBar.ets` 整体删除（替换即删除，本 PR 同批） | AGENTS §5.1 |
| 标签处理 | `SelectionTagSheet` 保留复用（bindSheet 拉起） | 用户令① |

**② 交互设计（用户令②，按 hmi-scenes-selection 官方规范设计）**

| 交互点 | 实现 | 出处 |
|---|---|---|
| 进入 | ⋮ 菜单「批量管理」→ TOGGLE_EDIT_MODE；长按书卡进入并选中该书 | P4 既有拍板口径 |
| 退出 | 顶栏 ✕（EDIT_EXIT）；返回键/返回手势 → MainNavBackGate（sheet 开先收 sheet，编辑态先退出选择模式） | titlebar 编辑态「左叉」定式（EditableTitleBar onCancel 语义） |
| 计数呈现 | 标题区「已选X本 · 共Y本」，动作后即时变 | titlebar 官方计数 title 形态 |
| 选中态视觉 | 书卡角标勾选框 | hmi-scenes-selection 选中形态 |
| 操作反馈 | ShellFeedback toast + VM notify 同帧刷新计数；动作后不自动退出编辑态，仅全清（CLEAR_SELECTION）随退出 | 用户令② |
| 空选保护 | 标签/删除钮 0 选置灰（subText 色）+ runEditAction 兜底 toast「先选择书籍再操作」 | 用户令② |

**③ 选择态生命周期（Lead 补充令：切换页面后刷新不残留）**

| 触发面 | 机制 | 断言 |
|---|---|---|
| 底栏页签切换（HdsTabs） | 根 Column `onVisibleAreaChange([0,1])`：isVisible=false 且 ratio<=0 → `resetSelection()` | 离开时 editMode=false 且 selectedBookUrls.length===0 |
| 进详情/阅读器/二级页（NavDestination 覆盖推送） | `UIObserver.on('navDestinationUpdate')`：ON_HIDDEN → `resetSelection()`（同层覆盖下 onVisibleAreaChange 不保证触发，官方事件兜底） | 同上 |
| 应用退后台 | `ApplicationContext.on('applicationStateChange')` onApplicationBackground → `resetSelection()` | 同上 |
| 返回键 | MainNavBackGate（编辑态先退出选择模式；闸门单槽，重新可见时 reArmBackGate 重挂） | 退出后 selectedBookUrls.length===0 |

三机制全部走 `BookshelfViewModel.resetSelection()` 单一出口（与 EXIT_EDIT_MODE 同语义），无第二套广播。

**④ 标签过滤持久化（Lead 补充令：选中标签跨启动保留）**

- 机制：AppStorage+PersistentStorage 同一条链（与 shelfLayout/shelfSortCode 同机制），键 `shelfGroupFilter`；
  `BookshelfViewModel.ensureGroupFilterPersistence()`（官方 persistProp 时序 = UI 实例初始化后，aboutToAppear 调用满足）注册。
- 写：点选标签（CHANGE_GROUP）→ `persistGroupFilter` 即存；读：aboutToAppear → `restoreGroupFilter` 恢复选中 +
  TagStrip.initialScrollIndex 经 Scroller.scrollToIndex 定位（Scroll 官方控制器接口）。
- 失效：持久化 groupId 不在可见分组（标签被删）→ `clearSavedGroupFilter` 回落「全部」。
- 偏离登记：persistProp 注册点在 BookshelfViewModel（组件期）而非 pages/Index.ets 既有 persistProp 块——
  Index.ets 在本车道禁碰清单，机制同一（AppStorage+PersistentStorage），仅注册位置不同。

**⑤ 自验读数（2026-12-13，本车道工作树）**

- `node scripts/check-ui.mjs --json` → violations=[]（hex 21/21、colorEnum 0/0）
- `node scripts/check-no-dup.mjs` → PASS（29 族均未上涨）
- `git diff --check` → rc 0
- SelectionActionBar 代码引用：全仓 .ets 0 处（仅本节退役登记与 §6.1 历史行）

### 7.8 ⋮ 菜单键面修复：双分区页可达（2026-12-14 路由缺口，Goal #183）

> verify-wave2 快扫缺陷：HighlightTagRuleScreen.ets（#242 重写，tags+rules 双分区页）全仓扫描
> 只见 Preview 自引用。实测修正：路由注册链完好，间接入口经「我的」页签存在（见②）；
> 本节修的是书架 ⋮ 键面缺口。

**① 缺口与修法**

- 断点：`open_manage` 键被 `BookshelfScreen.runMenuKey` 分发到 `onOpenBookshelfManage`
  → ROUTE_BOOK_MANAGE（BookshelfManageRouteScreen = 批量管理屏），书架 ⋮ 键面无键接
  ROUTE_HIGHLIGHT_TAG_RULE，双分区页从书架不可达。
- 修法（键面最小改动）：`ShellMenuController.BOOKSHELF_MORE_KEYS` 4 键 → 5 键
  （`open_import_local` / `open_import_remote` / `open_tag_rules`(新) / `open_manage` /
  `toggle_edit_mode`）；`open_tag_rules`「标签管理」→ `MainNavigator.navigateToRoute(
  ROUTE_HIGHLIGHT_TAG_RULE)`（HighlightTagRuleScreen 双分区页，Tabs 两分区，MainNavGraph.ets:703）；
  `open_manage` 键语义迁移 = 批量管理（#183 用户设计账，上游 MenuAction.manage 语义按本仓
  设计账既有行采用：本文件 :120/:314/:326，上游真身文件未另读），仍接 BookshelfManageScreen，
  groupId 传递不变；`menuTitle` 同步（open_tag_rules=标签管理 / open_manage=批量管理）。
- 未动（写域外）：HighlightTagRuleScreen.ets 本体（#242 产物）、MainNavKey.ets / MainNavGraph.ets /
  MainShell.ets（注册链与历史入口本就完好，无需恢复）、pages/Index.ets（键序单源渲染自动跟随）。

**② 入口事实修正（对任务书「全仓无路由入口」的实测更正）**

- 双分区页修复前并非绝对不可达：「我的」页签 → 规则组「标签规则」行（MyScreen.ets:289）→
  PrefClickKind.OPEN_HIGHLIGHT_TAG_RULE（MyViewModel.ets:32）→ MainViewModel.ets:131 →
  MainShell.ets:171 push ROUTE_HIGHLIGHT_TAG_RULE。该链 4 跳间接（不在本车道写域，保留不动）；
  「书架 ⋮ → 标签管理」直入口仍缺，本节补上。注册链核验：MainNavKey.ets:121 /
  MainNavGraph.ets:703-711（渲染）/:799/:933 / MainShell.ets:171，均未被历次删改误删。

**③ 键面断言**

| 断言 | 实现点 | 证据 |
| --- | --- | --- |
| ⋮ → 标签管理 → 双分区页可达 | open_tag_rules → ROUTE_HIGHLIGHT_TAG_RULE push；MainNavGraph.ets:703 渲染 HighlightTagRuleScreen，:727-735 Tabs 两 TabContent 可切换 | 源码接线 + ④自验 |
| ⋮ → 批量管理 → BookshelfManageScreen 可达 | open_manage 保留原分发 → ROUTE_BOOK_MANAGE（MainNavGraph.ets:414 渲染 BookshelfManageRouteScreen） | dispatch 行为不变，仅 menuTitle 文案变更 |
| #242 即时反映链不回归 | HighlightTagRuleScreen 本体零改动；标签落库广播 shelfRefreshTick（HighlightTagRuleScreen.ets:212）→ 书架 @StorageProp+@Watch（BookshelfScreen.ets:118）重载 | 机制两端本次均未触碰该链 |

**④ 自验读数（2026-12-14，本车道工作树）**

- `node scripts/check-ui.mjs --json` → violations=[]
- `node scripts/check-no-dup.mjs` → PASS（29 族均未上涨）
- `git diff --check` → rc 0
- 触达文件仅 2：BookshelfScreen.ets（import + 2 分支 + 头注）、ShellMenuController.ets（键表 + 文案）；
  build.sh 硬门由 Lead 在 push 前收口跑（任务书流程）。

### 7.9 书卡进度行章名修复（2026-12-14，card-progress-title 车道遗留待定项，Lead 裁定=修）

> 视图纪律：直接重写不跑分析。缺陷 = 网格书卡进度行显错误章名（永远显「最新章节」而非「正在读」）。

**① 根因（card-progress-title 车道实锤证据，直接采用）**

- `BookItem.ets` 网格项 `chapterText()`：`latestChapterTime > readTime` 时显 latest 章名。
  **毫秒对比恒真**：`latestChapterTime` 是纪元毫秒（如 1,797,186,090,000 ≈ 2026-12-09），`readTime` 是阅读
  时长毫秒（如 1,413,607 ≈ 23 分钟）——两者不是同一量纲，恒 `latestChapterTime > readTime` → 永远显 latest。
- 上游 `BookItem.kt:884`：`desc = if (locked) "" else book.durChapterTitle ?: ""` —— desc 槽**无条件**显
  dur_chapter_title，无 latest 回退；`:967` 的 latest 是 `settings.bookshelfShowLatestChapter` 门控的独立
  extra 槽（`:956-974`）。「有更新显 latest」是本端自造回退，上游无此物。

**② 修法（按上游 desc 语义重写，替换即删除）**

- 删除 `hasNewChapter()`（毫秒对比 + latest 分支整体移除，全仓唯一调用点即 `chapterText()`）；
  `chapterText()` 改为无条件返回 `item.durChapterTitle`。
- 空态兜底照搬上游：上游 `:251-257` `desc?.let { AppText(...) }` —— 空串该行**不渲染**，无「latest/未读」
  文案兜底；本端既有 `if (this.chapterText().length > 0)`（`BookItem.ets`）已同语义，不新增假兜底文案。
- 上游 `:967` 的 latest 独立槽（含 `showLastUpdateTime` 的 toTimeAgo）：本端无 `bookshelfShowLatestChapter`
  对应设置项，**不补**（不摆假开关），差异登记见下表。
- 列表项 `BookshelfListItem` 一直直接显 `item.durChapterTitle`（无 latest 回退），无病不动。

**③ 与上游残余差异（登记）**

| 项 | 上游 | 本端 |
|---|---|---|
| 网格项进度行 | 网格无 desc 行（只有书名，`:139-150`） | 保留本端网格进度行（文件头差异注 4 既有扩展），行文案改为上游 desc 语义 |
| latest 独立槽 | `settings.bookshelfShowLatestChapter` 门控（`:956-974`，含更新时间 toTimeAgo） | 未移植：本端无该设置项，不摆假开关 |

**④ 自验读数（2026-12-14，本车道工作树）**

- `node scripts/check-ui.mjs --json` → violations=[]
- `node scripts/check-no-dup.mjs` → PASS（净删除，无新增重复族）
- `git diff --check` → rc 0
- 断言（设备点检留用户，本车道无设备）：点第 4 章后书架书卡进度行 =「第4章…」（dumpLayout 读数）；
  未读书卡进度行 = 空（该行不渲染，上游 `desc?.let` 语义）；网格/列表两形态都核对。
