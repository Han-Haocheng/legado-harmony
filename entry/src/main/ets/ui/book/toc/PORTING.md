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
| `rule/TxtRuleScreen.kt` | 472 | TXT 目录规则编辑页 | ✅ `ui/main/view/TxtTocRuleView.ets`（#183 重写；上游已 Compose 化，功能点对齐） |
| `rule/TxtTocRuleContract.kt` | 65 | 同上契约 | ✅ 意图面分散进 View 回调 + RouteScreen 落库（控制层逻辑一致口径） |
| `rule/TxtTocRuleViewModel.kt` | 215 | 同上逻辑 | ✅ 同上（flowAll 过滤/开关/保存/删除/排序/导入/恢复默认逐条对应） |
| `rule/preview/TxtTocRulePreviewScreen.kt` | 483 | 目录规则预览页（正则试跑） | ✅ `rule/preview/TxtTocRulePreviewScreen.ets`（#183 重写） |
| `rule/preview/TxtTocRulePreviewContract.kt` | 60 | 同上契约 | ✅ 同上 |
| `rule/preview/TxtTocRulePreviewViewModel.kt` | 273 | 同上逻辑 | ✅ 同上（试算/布局切换/搜索/应用/编辑重算逐条对应） |

### TXT 目录规则功能点勾选（2026-12-13 #183 视图纪律重写；判据 = 功能点 + 数据化断言）

管理页（TxtTocRuleView + TxtTocRuleRouteScreen，上游 TxtRuleScreen 472 行 + VM 215 行）：

| 上游功能点 | 本端落点 | 断言 |
| --- | --- | --- |
| flowAll 列表（serialNumber 升序） | RouteScreen.loadRules → View.rules | `flowAll()` 读数 = 行数；toast 共 N 条 |
| 按名过滤（filterData contains ignoreCase） | View.filtered() | 输入关键字后行数 = name contains 计数 |
| 行内启用开关（SetRuleEnabled） | HdsListItemCard + SuffixSwitch → enableByIds | `txt_toc_rules.enable` 位翻转，toast 启用数 |
| 新建/编辑（SaveRule：name/rule/example/volumeRule 校验可编译） | bindSheet 编辑表单 → insert/update | 表行数字段回读（name/chapter_rule） |
| 删除（DeleteRule，确认弹窗） | 行菜单「删除」→ AlertDialog 确认 → deleteByIds | 行数减 1，toast 剩 N 条 |
| 拖拽排序（MoveItem + SaveSortOrder） | ForEach.onMove（官方拖拽）→ saveOrder | serial_number = 下标+1 回读 |
| 常用模板（上游 TocRegexDialog 的候选 = DB 全量；「恢复默认」= importDefaultTocRules） | 编辑表单模板条（DefaultData.txtTocRules 单源）+「恢复默认」按钮（27 条 INSERT OR REPLACE） | count() = 27，serialNumber 0..25/99 |
| 导入规则（ImportSource：JSON / URL） | bindSheet 文本导入（JSON 数组 / 旧版 rule 字段 / TSV `rule\|name`） | insert 后行数增量，toast 导入 N 条 |
| 规则测试（RuleEditSheet onTest 逐行 matched） | 编辑表单「测试」区（TextArea 样本 + 逐行高亮） | 命中行变色（视觉点检；逻辑与上游区间求交同式） |
| 搜索模式（SetSearchMode/UpdateSearchQuery） | AppBar 搜索键 + TextInput 行 | 关键字命中行数 |
| 选择模式回传（pickForBookUrl → TxtTocRuleChosen） | 平台替身：行菜单「应用到本书」跳 ROUTE_TXT_TOC_RULE_PREVIEW 带 currentTocRegex | 跳转目的地断言（预览页高亮该规则） |
| [-] 多选批量启用/禁用/删除/导出文件（DraggableSelectionHandler + FilePickerSheet） | 本批不做（量力登记）：行内开关 + 单条删除覆盖日常；批量导出走备份通道 | — |

预览页（rule/preview/TxtTocRulePreviewScreen.ets，上游 preview 三件套 816 行）：

| 上游功能点 | 本端落点 | 断言 |
| --- | --- | --- |
| 列出全部规则 + 占位（totalCount=-1 未算） | items 置 -1 占位后逐条试算回填 | 卡片章数徽标从「…」变 N 章 |
| 逐条试算（computeChaptersLazy，编译失败=0） | previewOf（compileRuleRegex + exec 扫描） | 命中章节数 = exec 计数；首章名 = titles[0] |
| 网格/列表切换（isGridLayout） | Grid/List 双区切换 | 布局键文案互换 |
| 搜索过滤（filterRules name/rule/example） | filtered() | 命中行数 |
| 点击卡片开章节弹层（OpenSheet） | bindSheet 章节列表（上限 500 标题，计数不设限） | 标题条数 = min(命中, 500)，首章名 |
| 应用规则（ApplyRule：book.tocUrl 落库） | applyRule → BookDao.update | books.toc_url 回读 = 规则串；重分章数据动作就绪，菜单侧接线由 reader-complete 承接 |
| 编辑规则 upsert + 重算（saveRuleAndRefresh） | bindSheet 编辑 → findById 判新旧 → insert/update + 本条重算 | 表字段回读 + 卡片章数刷新 |
| 当前规则标记（selectedRule 高亮） | 描边 HosColors.emphasize | 高亮规则 = currentTocRegex ‖ book.tocUrl |
| [-] 全文件流式扫描（512KB 块） | 本批不做（量力登记）：一次性读入上限 32MB，超限提示且章数可能偏小 | — |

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

0. TXT 规则管理页（#183）：拖拽排序落位动画与 serialNumber 落库；开关/删除/导入后行数与 toast 读数一致；预览页试算章数与实际分章一致。
1. 上千章目录滚动（`LazyForEach` + `TocDataSource`）是否流畅、折叠后重设数据是否跳动。
2. 进页自动定位当前章（`setTimeout` 后 `scrollToIndex`）在首帧是否准；「定位当前章」在章节被折叠/被搜索过滤时是否先清条件再定位。
3. 卷行点开/收起；「折叠全部 / 展开全部」后列表与当前章位置是否合理。
4. 「倒序目录」后层级是否仍正确（父在子前、缩进不乱）。
5. 搜索：关键字、大小写、空结果、卷行是否恒显示；清空后是否回到折叠态。
6. 点章节回调是否带对 `chapter.index`（宿主进阅读页是否落在该章）。
