# ui/common PORTING（组件移植清单）

> 本目录组件的「上游功能点 → 本端实现」对照。全目录组件的写域口径见 AGENTS.md §2/§5.1；
> 组件唯一性登记在 docs/facts/reuse-index.json，本文件只写功能点与点检，不复制登记条目。

## TocSheet.ets（目录底栏共享组件）

上游参照（对照基线 UPSTREAM.lock pin）：
- ui/book/read/sheet/ReaderBookSheet.kt#ReaderBookTocPage（L653-798）：阅读抽屉目录页
  （章节列表 / 正倒序 / 搜索 / 跳章 / 当前章自动定位）；
- ui/book/info/BookInfoScreen 目录预览的操作面（继续阅读 / 跳转）。

承载形态（官方 bindSheet，数值全部官方档位、禁自算）：
- SheetOptions.detents = [SheetSize.MEDIUM, SheetSize.LARGE]
  （ux-design「半模态面板/半模态比例与显示布局_1」直板机三档中的 Size-Medium=60% 窗高、
  Size-Regular=默认最大；API 参考 ts-universal-attributes-sheet-transition SheetSize 枚举）；
- dragBar: true（多挡位时官方默认显示拖拽条）、showClose: true；
- 组件自身不调 bindSheet：宿主拉起时挂本组件（见 TocSheet.ets 头部注释宿主用法）。

功能点清单（上游 → 本端，勾选即完成）：
- [x] 章节列表：List + LazyForEach 官方形态；卷行用次级面底色区分（ReaderSheetChapterList
      卷行/章节行两种 contentType 的等价形态；底栏共享版不承载卷折叠——折叠属全屏目录页职责）
- [x] 当前章高亮 + 进度行（章号 1 基 + 标题）：ReaderSheetChapterList 的 isDur 行等价形态
- [x] 章节搜索过滤：本地 title 大小写不敏感匹配（上游 TocIntent.SetSearchQuery 的
      displayTitle contains 口径；底栏版不做替换规则——标题替换属全屏目录页职责）
- [x] 正序/倒序切换：按钮出参 onReverse()，宿主翻数组（上游 TocIntent.ReverseToc）
- [x] 跳章：行点击出参 onChapterClick(position)（position = 传入 chapters 下标 = chapter.index，
      上游 onChapterClick(index) 同口径）
- [x] 刷新目录/重分章：按钮出参 onRefresh()，宿主接既有重分章链
      （toc-rule-complete / reader-complete 车道的准备数据动作位）
- [x] 进度定位：按钮出参 onLocate()（上游 LaunchedEffect 自动滚到当前章的手动版）
- [x] 空态：chapters 空时显示「目录为空」占位（官方列表规范空态，不做第二套加载态）
- [x] 版式 L1–L4（#424 §四 final / issue #446）：搜索框独占一行（官方 Search）；「显示字数」
      「正序/倒序」自菜单下移为同排切换钮；功能菜单钮保留行尾；「回到当前章」定位钮下移进菜单
      （M1，不新增按钮，沿用自动滚动到当前章语义）
- [x] 功能菜单 M1–M8：回到当前章（M1）/ 一键缓存（M2 新增，三宿主已接 CacheBook 整本入队）/
      展开所有卷（M3，新增，纯 UI 态）/ 折叠所有卷（M4，新增，纯 UI 态）/ 更新目录（M5，保留）/
      TXT 目录规则（M6，并族原「本地目录规则」占位，三宿主已接）/ 拆分超长章节（M7，经
      DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER 单源分派，三宿主 infoHost 已接线）/ 替换规则 3 项
      （M8，保留禁用态，接线归替换规则域单独裁定）

数据面边界（零生产依赖，@Preview 可 mock）：
- chapters / durIndex / durTitle 全部 props 传入；组件内不触 DB / AppModule / 网络生产依赖；
  AppStorage 仅 @StorageProp('appFontScale') 字号订阅（HosTokens 同键，全局既有机制）。
- 交互语义与上游差异（显式登记，非「不逐像素等价」项）：
  ① 卷行折叠：底栏版支持逐卷点击折叠（toggleVolume）与「展开/折叠所有卷」菜单（#446 M3/M4，
     纯 UI 态）；早版「底栏共享版不承载卷折叠」的口径已随实现作废；
  ② 批量选择 / 书签 / 笔记不在底栏（上游 FAB 菜单整组属全屏目录页功能面）；一键缓存（M2）与
     TXT 目录规则（M6）已接线（fix/issue-446-wiring，2026-12-15）：三宿主（ReaderView /
     BookInfoRouteScreen / MainShell）收底栏后分别 CacheBook.start 整本入队（0 → total-1，
     本地书不缓存同 toggleBookDownload 判据）/ MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE)。

预览：文件尾 @Preview 专段（ui-preview 族样板），mock 20 条章节（1 卷 + 19 章），
不依赖 AppModule（viking://resources/huawei/references/ts-universal-component-previewer.md
组件预览口径：预览路径禁生产依赖）。

点检记录：无（组件未接线宿主，运行时点检随入口集成波做；本卡只做编译与门禁自验）。

## BookSheet.ets（统一书籍底栏共享组件，issue #284 / #324）

上游参照（UPSTREAM.lock pin）：`ui/book/read/sheet/ReaderBookSheet.kt#ReaderBookSheetTab`（L115-120 四页签）
与 `ReaderBookInformation`（L320-322 只读信息页）、`InformationRow`（L540-560）。

#324 起「书籍信息」标签的真源下沉 `ui/book/info/detail/**`（`DetailHead` + `DetailInfoRow`×4 +
`DetailBookText` 文案派生 + `DetailOverlays` 键面「更多」菜单 + `NavRow` 整页升格入口）；
三个宿主（阅读页 ReaderView / 书架 MainShell / 详情整页 BookInfoRouteScreen）共用同一组件与
同一模型 `BookInfoBookUi`，禁止第二份面板实现。功能点、notPorted 与已知缺口登记在
`ui/book/info/PORTING.md` §9（单源，不在此复制）。

承载形态：宿主 bindSheet 拉起（组件自身不调 bindSheet；阅读页 detents [MEDIUM, LARGE]，
书架宿主 SheetSize.LARGE）。

#446（2026-12-15 版式令）信息页 L1–L11 / 目录页 M1–M8 / 书签页 L1–L4 落地（#424 §四 final）：
- [x] L1–L2 封面/书名：DetailHead 共享件原样（与详情整页同件，禁第二套头实现）
- [x] L3 进度徽标（新增）：自研 Text + radius(ohos_id_corner_radius_icon=8vp) +
      border(ohos_id_color_list_separator) + 内边距 h8/v4（HosSpacing.sm/xs）+ 底
      ohos_id_color_sub_background；文案 = durIndex+1 / total（chapterCount 优先，0 退
      bookInfo.totalChapterNum；total<=0 显示 '--'；上游 ReaderBookSheet.kt:378-379/:439 口径）。
      durIndex 为宿主实时传入的当前章（ReaderView:2503 durIndex=this.chapterIndex），换章即刷新。
      DetailHead 为三宿主共享件（本卡写域 ui/common 外），徽标按头部块第三元素落位在 DetailHead 之下
- [x] L5–L9 信息行重排：作者 / 书源+行内「更换」（SuffixButton 官方槽位，动作复用
      onInfoChangeSource 单源，禁第二套换源实现）/ 简介 / 标签（L8 新增，@Prop customTag ←
      Book.customTag）/ 备注（下移不删）
- [x] L10 动作行 7 钮（下移不删）+ L11「整页」升格入口（下移不删，保留 NavRow）
- [x] 书签页 L1–L4：搜索框改官方 Search（与目录页同源，消除同文件两种搜索做法）；功能按钮
      占位·禁用态（裁决 8a，enabled(false)+opacity 0.4）；列表+空态保留；添加书签下移并入占位旁
- [x] 笔记页：noteTab 整页保留不动（裁决 5，本卡不新增/不删除笔记实现）
- 已接线（fix/issue-446-wiring，2026-12-15）：① 标签行数据——BookInfoBookUi.customTag 字段 +
      ReaderView.buildSheetInfo / BookInfoViewModel.toBookUi / MainShell.shelfInfoUi 各 +1 行映射；
      ② M2/M6——ReaderView / BookInfoRouteScreen / MainShell 的 BookSheet 调用点接
      onCacheAll（CacheBook.start 整本入队）/ onTxtTocRule（ROUTE_TXT_TOC_RULE）
