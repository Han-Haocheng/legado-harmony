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

数据面边界（零生产依赖，@Preview 可 mock）：
- chapters / durIndex / durTitle 全部 props 传入；组件内不触 DB / AppModule / 网络生产依赖；
  AppStorage 仅 @StorageProp('appFontScale') 字号订阅（HosTokens 同键，全局既有机制）。
- 交互语义与上游差异（显式登记，非「不逐像素等价」项）：
  ① 卷行不折叠（只展示，点击无操作）——上游抽屉版卷行可折叠，底栏共享版把折叠留给全屏目录页；
  ② 批量选择 / 缓存下载 / 书签 / 笔记不在底栏（上游 FAB 菜单整组属全屏目录页功能面）。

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
