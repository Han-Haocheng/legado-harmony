# 上游 UI 三层分类与 KMP 可行性盘点

> 范围：`app/src/main/java/io/legado/app/ui/**`（803 文件 / 213,726 行）+ `feature/reader/**`（100 文件 / 18,717 行）。
> 方法：脚本按路径与代码特征打标（ViewModel/Contract/Intent/UiState → 第一层；Canvas/DrawScope/pointerInput/PathMeasure/Paginator/LineBreaker/transition 等 → 第三层；其余 → 第二层），再对阅读器与重点文件人工复核。
> 口径：启发式分类，边界文件有 ±5% 误差；行数含注释与空行。

## 1. 三层总表（ui/）

| 层 | 文件 | 行数 | 占比 | 直接编译 | 要平台适配 | 必须重写 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 第一层 功能侧 | 171 | 47,509 | 22% | 3,519 | 42,822 | 1,168 |
| 第二层 视图侧 | 602 | 150,424 | 70% | 56,201 | 65,169 | 29,054 |
| 第三层 渲染核心 | 30 | 15,793 | 7% | 2,844 | 7,337 | 5,612 |
| **合计** | **803** | **213,726** | 100% | 62,564 | 115,328 | 35,834 |

读法：`直接编译` = import 里没有 android/androidx 平台类型（Compose、kotlin/kotlinx 不算），理论上可直接进 KMP commonMain；`要平台适配` = 用了 Context/Uri/Bitmap/Activity/lifecycle 等；`必须重写` = View 体系、Rhino、WebView、原生媒体等。

## 2. 阅读器（关键）

阅读器**不在 `ui/book/read` 里**，渲染核心在 `feature/reader/`：

| 位置 | 文件 | 行数 | L1 | L2 | L3 | L3 占比 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `ui/book/read/**` | 116 | 44,851 | 5,120 | 35,913 | 3,818 | 9% |
| `feature/reader/**` | 100 | 18,717 | 83 | 5,859 | 12,775 | 68% |
| **阅读器合计** | 216 | 63,568 | 5,203 | 41,772 | 16,593 | 26% |

### feature/reader 的第三层文件（渲染核心，按行数）

| 行数 | KMP 可行性 | 文件 |
| ---: | --- | --- |
| 3,932 | 要平台适配 | `feature/reader/ReaderCanvasSurface.kt` |
| 1,076 | 直接编译 | `feature/reader/core/layout/ReaderPaginator.kt` |
| 817 | 直接编译 | `feature/reader/core/layout/ReaderChapterBlockMeasurer.kt` |
| 518 | 直接编译 | `feature/reader/core/transition/ioscurl/control/CurlControl.kt` |
| 405 | 直接编译 | `feature/reader/legacy/LegacyReaderChapterPaginator.kt` |
| 392 | 必须重写 | `feature/reader/platform/ioscurl/IosCurlRenderer.kt` |
| 354 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/PenumbraBuilder.kt` |
| 306 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/CurlProjectionBuilder.kt` |
| 284 | 直接编译 | `feature/reader/core/layout/ChineseLineBreaker.kt` |
| 284 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/PageSurfaceBuilder.kt` |
| 280 | 直接编译 | `feature/reader/core/transition/ReaderPageTransition.kt` |
| 274 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/ShadowBuilder.kt` |
| 244 | 直接编译 | `feature/reader/core/transition/PageCurlGeometry.kt` |
| 244 | 直接编译 | `feature/reader/core/transition/ioscurl/gesture/CurlPan.kt` |
| 223 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/CurveSampling.kt` |
| 210 | 要平台适配 | `feature/reader/components/ioscurl/IosCurlPageStack.kt` |
| 195 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/VertexBuffer.kt` |
| 193 | 直接编译 | `feature/reader/components/ioscurl/IosCurlTurn.kt` |
| 167 | 直接编译 | `feature/reader/core/transition/ioscurl/mesh/generation/MeshBuildContext.kt` |
| 167 | 必须重写 | `feature/reader/platform/ReaderPageDecorationDrawCache.kt` |
| 166 | 直接编译 | `feature/reader/core/transition/ioscurl/layout/CurlLayout.kt` |
| 141 | 直接编译 | `feature/reader/core/transition/ioscurl/model/CurlModel.kt` |

第三层合计 12,775 行 / 49 文件；其中 `直接编译` 7,896 行、`要平台适配` 4,142 行、`必须重写` 737 行。

**结论**：阅读器渲染核心 ≈ **1.3 万行**（不是 3.7 万）；纯算法（mesh/curl/geometry/paginator）约 7.9k 行是 Kotlin 通用代码，接 Canvas 的 `ReaderCanvasSurface`(3.9k) 需要平台适配，`IosCurlRenderer`(0.4k) 必须重写。

## 3. ui/widget（我们已完成一部分）

上游 `ui/widget` 共 221 文件 / 37,116 行（直接编译 19,939 / 适配 7,945 / 重写 9,232）；我们 ArkTS 侧已写 `harmony/entry/src/main/ets/ui/widget/**` 29 个组件 / 4,948 行。

| 子目录 | 行数 | L2 | L3 | 直接编译 | 要平台适配 | 必须重写 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `widget/components` | 28,298 | 24,872 | 3,016 | 19,776 | 7,754 | 768 |
| `widget/recycler` | 2,128 | 2,128 | 0 | 163 | 16 | 1,949 |
| `widget/image` | 1,897 | 1,756 | 141 | 0 | 20 | 1,877 |
| `widget/text` | 1,352 | 1,000 | 352 | 0 | 85 | 1,267 |
| `widget/dialog` | 1,171 | 1,171 | 0 | 0 | 0 | 1,171 |
| `(root)` | 1,026 | 1,026 | 0 | 0 | 41 | 985 |
| `widget/seekbar` | 550 | 550 | 0 | 0 | 0 | 550 |
| `widget/code` | 472 | 472 | 0 | 0 | 0 | 472 |
| `widget/dynamiclayout` | 222 | 222 | 0 | 0 | 29 | 193 |

组件族覆盖估计（按名字匹配，含重叠）：

| 组件族 | 上游文件 | 上游行数 | 我们的对应组件 |
| --- | ---: | ---: | --- |
| dialog/sheet | 26 | 5,111 | AppAlertDialog / AppModalBottomSheet |
| button/fab | 23 | 2,851 | Buttons / AppFloatingActionButton |
| text/field | 14 | 2,245 | AppText / AppTextField |
| card/cover | 13 | 2,460 | Cards / BookCoverView |
| scaffold/list | 17 | 2,095 | AppScaffold / ListScaffold |
| bar/tab | 21 | 4,045 | AppTabRow |
| search | 6 | 1,109 | SearchBars / SearchableSetting |
| setting | 10 | 2,205 | CompactSettingItems / SearchableSetting |
| progress/loading | 6 | 658 | ProgressIndicators / LoadMoreFooter |
| menu/dropdown | 9 | 1,010 | RoundDropdownMenu |
| empty/placeholder | 2 | 198 | EmptyMessage |
| icon | 8 | 1,062 | AppIcon |

## 4. ui/main

共 63 文件 / 24,561 行：L1 5,413 / L2 17,504 / L3 1,644；直接编译 4,941 / 适配 17,663 / 重写 1,957。

| 行数 | 层 | KMP 可行性 | 文件 |
| ---: | ---: | --- | --- |
| 2,267 | L2 | 要平台适配 | `main/MainNavGraph.kt` |
| 1,890 | L2 | 要平台适配 | `main/bookshelf/BookshelfScreen.kt` |
| 1,437 | L1 | 要平台适配 | `main/bookshelf/BookshelfViewModel.kt` |
| 1,434 | L3 | 要平台适配 | `main/home/HomeScreen.kt` |
| 1,346 | L2 | 必须重写 | `main/MainActivity.kt` |
| 1,198 | L1 | 要平台适配 | `main/homepage/HomepageViewModel.kt` |
| 1,105 | L2 | 直接编译 | `main/bookshelf/BookItem.kt` |
| 987 | L2 | 要平台适配 | `main/MainScreen.kt` |
| 785 | L2 | 要平台适配 | `main/bookshelf/BookshelfConfigSheet.kt` |
| 735 | L2 | 要平台适配 | `main/bookshelf/autoGroup/AiAutoGroupSheet.kt` |
| 691 | L2 | 要平台适配 | `main/MainNavigator.kt` |
| 586 | L2 | 要平台适配 | `main/homepage/HomepageModuleFeed.kt` |
| 534 | L2 | 要平台适配 | `main/homepage/HomepageModuleManageSheet.kt` |
| 501 | L1 | 要平台适配 | `main/bookshelf/autoGroup/AiAutoGroupViewModel.kt` |
| 485 | L2 | 要平台适配 | `main/explore/ExploreScreen.kt` |
| 426 | L2 | 要平台适配 | `main/MainNavKey.kt` |

## 5. 其余模块（按行数）

| 模块 | 文件 | 行数 | L1 | L2 | L3 | 直接编译 | 要平台适配 | 必须重写 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `config` | 87 | 16,256 | 5,339 | 10,513 | 404 | 4,578 | 10,942 | 736 |
| `rss` | 27 | 6,023 | 1,792 | 4,231 | 0 | 263 | 3,754 | 2,006 |
| `theme` | 39 | 4,080 | 0 | 3,959 | 121 | 3,320 | 760 | 0 |
| `ai` | 10 | 3,286 | 900 | 2,135 | 251 | 1,432 | 1,854 | 0 |
| `association` | 22 | 2,987 | 1,018 | 1,969 | 0 | 0 | 1,529 | 1,458 |
| `replace` | 7 | 1,922 | 916 | 1,006 | 0 | 65 | 1,857 | 0 |
| `about` | 8 | 1,544 | 315 | 702 | 527 | 992 | 452 | 100 |
| `dict` | 7 | 1,331 | 522 | 809 | 0 | 44 | 910 | 377 |
| `login` | 5 | 1,064 | 482 | 582 | 0 | 118 | 181 | 765 |
| `highlightTagRule` | 4 | 848 | 292 | 556 | 0 | 247 | 601 | 0 |
| `browser` | 2 | 491 | 150 | 341 | 0 | 0 | 0 | 491 |
| `tagGroupRule` | 3 | 456 | 304 | 152 | 0 | 217 | 239 | 0 |
| `file` | 2 | 284 | 52 | 232 | 0 | 0 | 52 | 232 |
| `util` | 2 | 258 | 0 | 175 | 83 | 258 | 0 | 0 |
| `animation` | 2 | 256 | 0 | 143 | 113 | 143 | 113 | 0 |
| `qrcode` | 4 | 122 | 0 | 122 | 0 | 42 | 23 | 57 |
| `welcome` | 1 | 25 | 0 | 25 | 0 | 25 | 0 | 0 |

## 6. 两条路线成本对照（仅 UI 部分）

| 层 | 行数 | ArkTS 路线 | KMP 路线 |
| --- | ---: | --- | --- |
| 第一层 | 47,509 | 逐行翻译 | 直接编译 3,519 + 适配 42,822 + 重写 1,168 |
| 第二层 | 150,424 | 组件重建（省约 53%） | 直接编译 56,201（约 37%）+ 适配 65,169 + 重写 29,054 |
| 第三层 | 15,793 | 逐行 + golden | 直接编译 2,844 + 适配 7,337 + 重写 5,612 |

## 7. 局限

- 分类是静态特征判定，未做 AST 级依赖分析；`直接编译` 只保证 import 层面干净，真实编译仍需实测。
- `ui/book/read/ReadBookController.kt`(3,457) 与 `ReadBookViewModel.kt`(2,776) 是本模块最大的两个文件，前者判为「必须重写」（含 View 交互），后者「要平台适配」，M5 排期时要单独复核。
- 行数统计含注释与空行，与此前按 wc -l 的口径一致。
