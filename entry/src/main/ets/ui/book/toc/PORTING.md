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
| `TocHierarchy.kt` `filterCollapsedToc` | `TocHierarchy.ets` `filterCollapsed` | ✅ #325 补回（2026-12-15）：两种折户口径逐行对应（① 扁平 TXT 分卷按 `isVolume` 定界 ② 多层级目录用祖先层级栈），消费方 = `ui/common/TocSheet` 卷行折叠头 |
| `TocHierarchy.kt` `reverseTocHierarchy` | `TocHierarchy.ets` `reverse` | ✅ 按 tocLevel 重建树、每层内反转兄弟、父在子前（底栏两宿主共用） |
| `DownloadState.kt` | — | 删除登记（2026-12-13 集成波）：缓存下载服务未移植，目录页删除后无消费方 |
| `TocViewModel.TocDomainItem` / `TocItemUi` | — | 删除登记（2026-12-13 集成波）：展示行模型归 `ui/common/TocSheet.ets` 的 `TocSheetRow` |
| `TocScreen` 目录页 + 顶栏 + 搜索 | `ui/common/TocSheet.ets`（2026-12-13 集成波替换，两入口拉起：阅读菜单 TOC / 详情页 TOC_CLICK） | ✅ 章节列表 / 当前章定位 / 正序倒序 / 搜索 / 跳转收进共享目录底栏；全屏目录页 BookTocScreen + BookTocRouteScreen + ROUTE_TOC 路由链已整链删除 |
| 书签页 `TocBookmarkItemUi` + 导出 md | — | 未做（依赖 BookmarkDao 的目录侧联动 + 导出） |
| 笔记页 `TocMarkingItemUi` | — | 未做（依赖 BookMarkingDao） |
| 批量选择 / 缓存下载 / 加书签 / 删配音 | — | 未做（依赖缓存下载服务与配音数据） |
| 更新目录（`updateToc`：LocalBook / WebBook 解析） | ReaderView.refreshTocAction / BookInfoViewModel.refreshBook | ✅ 重分章链：parseChapters / scheduler.toc → chapters 落库 → 重开当前章（底栏 onRefresh 出参接线，feat/toc-sheet-integrate） |
| 标题替换（`getTitleReplaceRules`） | — | TODO：本端 `ContentProcessor` 没有该入口，`displayTitle` 现只做去换行 + 简繁（`chineseConverterType`） |

## 3. 行为口径（照上游，别改）

- **折叠**（2026-12-15 #325 补回）：卷行 = 上游 `CollapsibleHeader`（`TocScreen.kt:771-793`）的可点折叠头，点击切换折叠态；折叠集合是 `chapter.index` 集合（上游 `collapsedVolumes: Set<Int>`），过滤走 `TocHierarchy.filterCollapsed`。
- **搜索**：底栏内本地过滤，「章节标题包含关键字」（忽略大小写），不是拼音/模糊。
- **倒序**：不是把数组倒过来，而是按 tocLevel 重建树后**每层内**反转，保证父节点仍在子节点前（`TocHierarchy.reverse`）。
- **当前章**：`chapter.index === book.durChapterIndex`（宿主传 durIndex，底栏高亮 + 顶栏进度行）。
- **跳转**：底栏回调是展示序下标，宿主经数组映射到 `chapter.index` 后跳章；倒序/过滤后行下标与章节下标不再一致。
- **卷不可跳正文**：点卷无操作。

## 3.1 HDS 选型与 notPorted 登记（#325，2026-12-15）

### 3.1.1 采纳的 HDS 组件（@kit.UIDesignKit，SDK = HarmonySDK/26.0.1）

| 位置 | 组件 | 依据 |
| --- | --- | --- |
| 章节行 / 卷行 | `HdsListItemCard`（官方列表行卡片，本仓设置行同款） | 用户令「能用 Hds* 就必须用」；`HdsListItemCardOptions` 真源 `@hms.hds.hdsBaseComponent.d.ets:4819` |
| 行主文本样式 | `TextModifier`（`@kit.ArkUI`）→ `TextOptions.modifier` | HDS `TextOptions` 只有 `text`/`modifier` 两字段（`hdsBaseComponent.d.ets:3571`），字号/字重/字色无独立字段 |
| 卷行展开箭头 | `SuffixIcon` + `SymbolGlyphOptions` | `SuffixIconOptions.iconValue: PrefixIconType = ImageOptions \| SymbolGlyphOptions`（`:2894`/`:3689`/`:4565`） |

### 3.1.2 无可复用 HDS 件（逐条登记，禁止静默丢）

| 上游功能点 | 上游位置 | 本端处置 | 理由 |
| --- | --- | --- | --- |
| 搜索框 | `TocScreen.kt:425` | 用系统 `Search` 组件 | UIDesignKit 26.0.1 导出清单（`@kit.UIDesignKit.d.ts:20`）无搜索类组件；`docs/ui-baseline.md` §3.5 明确搜索用 `Search`、禁 `TextInput` 手搭 |
| 卷行层级圆点 `leadingContent` | `TocScreen.kt:781-790` | notPorted：层级改用缩进表达（`tocIndent` 口径） | `HdsListItemCardOptions.prefixItem` 只收 `Prefix*` 官方项（Image/Icon/Badge/Switch/ToggleButton/Button），无自定义圆点渲染位 |
| FAB「到顶 / 到底 / 缓存全部」 | `TocScreen.kt:313-322` | notPorted：只保「定位当前章」独立钮 | 缓存下载服务未移植（`DownloadState` 已删除登记）；到顶/到底需宿主滚动回调，本卡写域外 |
| 菜单「使用替换规则」 | `TocScreen.kt:430-437` | 菜单项在场 + `enabled:false` | 本端 `ContentProcessor` 无 `getTitleReplaceRules` 入口（§2 已登记 TODO），无状态可切 |
| 菜单「替换规则标题 / 添加替换规则」 | `TocScreen.kt:461-485` | 菜单项在场 + `enabled:false` | `ReplaceEditRoute` 编辑链未移植，目录底栏写域内无路由出口 |
| 菜单〔本地书〕「本地目录规则 / 拆分超长章节」 | `TocScreen.kt:486-502` | 按 `isLocal` 条件在场 + `enabled:false` | TXT 目录规则编辑入口在 `ui/main/view/TxtTocRuleView`、宿主接线不在本卡写域；`isSplitLongChapter` 无对应实现。宿主未传 `isLocal`（默认 false）时该分组不出现 |
| 章节状态图标 `ChapterStatusIcons` | `TocScreen.kt:962-998` | notPorted | 依赖 `downloadState`/`hasCastAssignment`/`hasAudioDownload`/`isVip`，本端目录行模型未接入 |
| 顶栏进度行 | `topBarSubtitle` | 保留既有 `progressRow`（非 HDS 件） | HDS 标题栏属 `HdsNavDestination`，`bindSheet` 底栏内无对应件；进度行是本端底栏既有头部约定 |

## 4. 与阅读页目录弹层的关系（2026-12-13 集成波收口）

阅读页原自建目录面板（`TocItem`/`TocDataSource`/`buildTocItems`/`tocLevelOf`）已随「目录入口统一」用户令删除，
目录弹层统一为 `ui/common/TocSheet` 共享底栏；倒序口径沿用本目录 `TocHierarchy.reverse`（上游 reverseTocHierarchy）。
本文件保留 `TocHierarchy`（纯计算，供两处底栏宿主复用）；全屏目录页不复活。

## 5. 验证

```bash
bash scripts/build.sh          # RC=0 硬门（push 前）
node scripts/check-ui.mjs      # RC=0
node scripts/check-no-dup.mjs  # RC=0
```

2026-12-13 集成波自验：三道 RC=0（读数见 PR 描述）；旧目录面板符号（TocDataSource/TocItem/DownloadState/visiblePositions/expandAll/collapseAll/normalizeReadableIndex）全仓 0 残留。

2026-12-15 #325 自验：`bash scripts/build.sh` RC=0（BUILD SUCCESSFUL，产物 HAP 已出）；阳性对照（把 `$r('sys.symbol.scope')` 改成不存在的 `sys.symbol.zzz_positive_control_not_a_symbol`）构建红：`10903329 Unknown resource name`，ERROR:2，RC=255——证明本文件其余 `sys.symbol.*` 名字都过了资源名校验。TocSheet 内 `AppIcons`/`HosIcon` 字符图标用法 0（`AppIcons` 仍被 27 个文件消费，未删）。

## 6. 需要真机验证的交互

0. TXT 规则管理页（#183）：拖拽排序落位动画与 serialNumber 落库；开关/删除/导入后行数与 toast 读数一致；预览页试算章数与实际分章一致。
1. 上千章目录在 `ui/common/TocSheet` 底栏（`LazyForEach`）滚动是否流畅。
2. 「倒序目录」后层级是否仍正确（父在子前、缩进不乱，TocHierarchy.reverse 口径）；卷行折叠/展开后可见行数变化与折叠箭头方向（`sys.symbol.chevron_down` / `chevron_right`）。
3. 底栏搜索（官方 `Search` 组件）：关键字、大小写、空结果；点组件自带清除按钮后恢复全量（`$$this.query` 双向绑定）。
4. 点章节回调带展示序下标，宿主映射 `chapter.index` 后跳章落点正确（阅读菜单 TOC / 详情页 TOC_CLICK 两入口同断言）。
