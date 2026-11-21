# 书架重建盘点（ui/main/bookshelf）

上游：`app/src/main/java/io/legado/app/ui/main/bookshelf/`，**12 个文件 7,635 行**。
本端现状：`BookshelfRouteScreen.ets` 413 行（只是包裹 `view/BookshelfView.ets` 的宿主壳），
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
