# 目录页移植清单（W2 新域 ui/book/toc/）

上游：`app/src/main/java/io/legado/app/ui/book/toc/`
本端：`harmony/entry/src/main/ets/ui/book/toc/`

## 1. 上游盘点（4,062 行）

| 上游文件 | 行数 | 归属 | 本卡 |
| --- | --- | --- | --- |
| `TocScreen.kt` | 1259 | 目录页 UI（3 页 pager：目录 / 书签 / 笔记 + 顶栏 + 搜索 + 批量选择 + FAB 菜单 + 缓存下载） | 只做「目录」页 |
| `TocViewModel.kt` | 1141 | 取数、条目构建、折叠/搜索过滤、书签与笔记流、批量选择、缓存下载、更新目录、标题替换缓存 | 做取数/条目/折叠/搜索/反转；其余留给后续卡 |
| `TocHierarchy.kt` | 86 | `filterCollapsedToc`（两种折户口径）+ `reverseTocHierarchy`（按层级反转） | ✅ 逐行对照 |
| `DownloadState.kt` | 8 | 下载状态枚举 | ✅ |
| `rule/TxtRuleScreen.kt` | 472 | TXT 目录规则编辑页 | 未做（独立功能） |
| `rule/TxtTocRuleContract.kt` | 65 | 同上契约 | 未做 |
| `rule/TxtTocRuleViewModel.kt` | 215 | 同上逻辑 | 未做 |
| `rule/preview/TxtTocRulePreviewScreen.kt` | 483 | 目录规则预览页（正则试跑） | 未做 |
| `rule/preview/TxtTocRulePreviewContract.kt` | 60 | 同上契约 | 未做 |
| `rule/preview/TxtTocRulePreviewViewModel.kt` | 273 | 同上逻辑 | 未做 |

拆分口径：**目录页本体 2,494 行**（TocScreen + TocViewModel + TocHierarchy + DownloadState）；
**TXT 目录规则 1,568 行**（rule/ 6 个文件）是另一条功能线，和目录页只通过「更新目录」交叉，建议单独一张卡。

## 2. 上游 → 本端 对照

| 上游 | 本端 | 状态 |
| --- | --- | --- |
| `TocHierarchy.kt` `filterCollapsedToc` | `TocHierarchy.ets` `visiblePositions` | ✅ 两种口径逐行对照（扁平 TXT 分卷按 isVolume 定边界；多层级用折叠祖先层级栈） |
| `TocHierarchy.kt` `reverseTocHierarchy` | `TocHierarchy.ets` `reverse` | ✅ 按 tocLevel 重建树、每层内反转兄弟、父在子前 |
| `DownloadState.kt` | `TocHierarchy.ets` `DownloadState` | ✅ 常量一致（NONE/DOWNLOADING/SUCCESS/ERROR/LOCAL） |
| `TocViewModel.TocDomainItem` / `TocItemUi` | `TocHierarchy.ets` `TocItem` | 展示子集（displayTitle/downloadState/isDur/collapsed/level/position） |
| `TocScreen` 目录页 + 顶栏 + 搜索 | `BookTocScreen.ets` | ✅ 章节列表 / 卷折叠 / 当前章定位 / 正序倒序 / 搜索 / 跳转 |
| `TocScreen` 的 `TocRouteScreen` | `BookTocRouteScreen.ets` | ✅ 只收参回传（bookUrl / onBack / onOpenChapter），导航由宿主接 |
| 书签页 `TocBookmarkItemUi` + 导出 md | — | 未做（依赖 BookmarkDao 的目录侧联动 + 导出） |
| 笔记页 `TocMarkingItemUi` | — | 未做（依赖 BookMarkingDao） |
| 批量选择 / 缓存下载 / 加书签 / 删配音 | — | 未做（依赖缓存下载服务与配音数据） |
| 更新目录（`updateToc`：LocalBook / WebBook 解析） | — | 未做（依赖本地/在线解析器的目录拉取入口） |
| 标题替换（`getTitleReplaceRules`） | — | TODO：本端 `ContentProcessor` 没有该入口，`displayTitle` 现只做去换行 + 简繁（`chineseConverterType`） |

## 3. 行为口径（照上游，别改）

- **折叠**：无层级（全 tocLevel 0）时靠 `isVolume` 定卷边界；有层级时用「被折叠祖先层级栈」，栈非空跳过更深层子项。
- **搜索**：搜索态**忽略折叠**；`volume` 行恒显示；匹配是「展示标题包含关键字」（忽略大小写），不是拼音/模糊。
- **倒序**：不是把数组倒过来，而是按 tocLevel 重建树后**每层内**反转，保证父节点仍在子节点前。
- **当前章**：`chapter.index === book.durChapterIndex`；落点若是卷，用 `normalizeReadableIndex` 收敛到卷内第一章（与阅读页同一口径）。
- **跳转**：传 `chapter.index`（不是可见行下标）；折叠/搜索后行下标与章节下标不再一致。
- **卷不可跳正文**：点卷只折叠/展开。

## 4. 与既有 `view/ReaderView.ets` 目录面板的关系

阅读页里的目录面板已有一套等价逻辑（`TocItem`/`TocDataSource`/`buildTocItems`/`tocLevelOf`），本卡**没有改它**，
而是把这套口径抽到 `ui/book/toc/TocHierarchy.ets`。后续可以把 ReaderView 的面板改为复用本文件（一张清理卡），
本卡按分工不碰 `view/`。

## 5. 验证

```bash
node tools/arkts-port/cli/reachability-probe.ts --project harmony --sdk .ohos-sdk/linux --hvigor .ohos-tools/node_modules
```

最近一次：`ui/book/toc/**` **0 条 ArkTS 错误**（全项目余 8 条均在别的域）。

## 6. 需要真机验证的交互

1. 上千章目录滚动（`LazyForEach` + `TocDataSource`）是否流畅、折叠后重设数据是否跳动。
2. 进页自动定位当前章（`setTimeout` 后 `scrollToIndex`）在首帧是否准；「定位当前章」在章节被折叠/被搜索过滤时是否先清条件再定位。
3. 卷行点开/收起；「折叠全部 / 展开全部」后列表与当前章位置是否合理。
4. 「倒序目录」后层级是否仍正确（父在子前、缩进不乱）。
5. 搜索：关键字、大小写、空结果、卷行是否恒显示；清空后是否回到折叠态。
6. 点章节回调是否带对 `chapter.index`（宿主进阅读页是否落在该章）。
