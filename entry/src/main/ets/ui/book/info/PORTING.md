# 书籍详情页移植清单（ui/book/info）

上游目录：`app/src/main/java/io/legado/app/ui/book/info/`，共 **11 个文件 6,935 行**。
本目录（W2-D 壳重写后，树 @ feat/w2-detail-b）：合同/VM/用例 3 件保留 + 屏壳 7 件（detail/ 6 件 + 屏本体）。
基线提交 cac41d19d（上游对齐基准不变）。

## 1. 上游文件 · 角色 · 落点

| 上游文件 | 行数 | 角色 | 本端落点 | 状态 |
| --- | --- | --- | --- | --- |
| BookInfoContract.kt | 397 | UiState / Intent / Effect / Sheet / Dialog / MenuAction | BookInfoContract.ets | 移植（状态字段按能力裁剪，逐条注明） |
| BookInfoScreen.kt | 2,551 | 页面：顶栏 / 封面 / 头部 / 操作栏 / 摘要 / 简介 / 面板 / 弹窗 / AI 区块 | BookInfoScreen.ets（HDS 壳重写版）+ detail/ 六件 | 壳重写（见 §2）；AI 区块与简介 WebView 未移植 |
| BookInfoViewModel.kt | 2,163 | 页面状态与全部动作 | BookInfoViewModel.ets | 核心移植；依赖未落地能力的动作返回「未移植」提示 |
| BookInfoRouteScreen.kt | 348 | 宿主：initData / effects 分派 / 生命周期 | BookInfoRouteScreen.ets（BookInfoDetailHost） | 移植 + BackGate/SnackBar 接线 |
| BookInfoSheets.kt | 297 | 分组 / 换封面 / 换源 / 网页文件面板 | detail/DetailSheets.ets（四面板） | 分组=移植；换封面=简化；换源=重做（见 §4） |
| ShelfDeleteSheet.kt | 182 | 已入架删除面板（含其他副本） | detail/DetailSheets.ets（DetailShelfDeleteSheet） | 简化（副本列表依赖冲突用例，未移植） |
| BookInfoReadRecordSheet.kt | 167 | 阅读记录时间线 | — | 未移植（无阅读记录仓库） |
| BookInfoBackdropStyle.kt | 30 | 封面取色背景 | 并入 DetailHead 封面色块（未做取色渐变） | 合并实现 |
| BookInfoCoverSizing.kt | 20 | 封面尺寸常量 | 并入 DetailHead（108×158） | 合并实现 |
| edit/BookInfoEditScreen.kt | 579 | 编辑书籍信息页 | — | 未移植（宿主已留 onOpenBookInfoEdit 回调） |
| edit/BookInfoEditViewModel.kt | 201 | 编辑页 VM | — | 未移植 |

换源用例另取自（不属于 ui/book/info，但这条链必须一起看）：
`domain/usecase/ChangeBookSourceUseCase.kt`(249) + `domain/usecase/BookMigration.kt`(117)
→ 本目录 `ChangeSourceUseCase.ets`。上游这两份属 domain 用例层，鸿蒙侧 domain/ 暂无 usecase 目录，
先放在页面域里，文件头写明搬回 domain 时要对照的位置。

## 2. HDS 壳结构（issue #172 规格v1 §4.4，W2-D）

| 区块 | 组件 | 令牌 | 接线动作 |
| --- | --- | --- | --- |
| 顶栏 | HdsNavDestination.titleBar MINI（pages/Index.ets 壳承载）+ menu「更多操作」 | HDS 内置 | 菜单旗标 → 屏内 bindMenu 14 项（键序=上游 books 菜单逐字对齐） |
| 头部信息 | detail/DetailHead.ets（封面 108×158 / 书名 / 作者·载体 / 书源 / 进度 / 章节数） | DetailTheme（HosTokens 过渡，裁决 4） | COVER_CLICK；目录加载中 LoadingProgress |
| 动作区 | 阅读按钮（屏内 Button）+ HdsActionBar primary 槽 | HDS 内置 + DetailTheme | READ_CLICK（ROUTE_READ_BOOK 由 MainNavGraph 既有分支接） |
| 菜单栏 | 屏内 menuAction 行（目录/加入书架/换源/分组，sys.symbol 图标） | DetailTheme | TOC/SHELF/CHANGE_SOURCE/GROUP_CLICK |
| 元信息 | detail/DetailMetaCard.ets（章节/分组/来源/备注四格） | DetailTheme | 无 |
| 简介/备注 | detail/DetailIntro.ets（简介 + 编辑备注入口） | DetailTheme | REMARK_CLICK |
| 操作面板 | detail/DetailSheets.ets（单层 bindSheet：分组/封面/换源/删除） | DetailTheme | BookInfoSheetKind 既有分派（控制面不动） |
| 弹窗 | detail/DetailOverlays.ets（备注编辑浮层） | DetailTheme | UPDATE_REMARK / DISMISS_DIALOG |
| 反馈 | ShellFeedback.show（HdsSnackBar；取不到 UIContext 退 AppToast） | HDS 内置 | SHOW_MESSAGE effect |

**ActionBar 机制结论（PR 登记缺口）**：HdsActionBarButton 在本机 SDK 26.0.1
`@hms.hds.HdsActionBar.d.ets` 类本体（:316）无 onClick 字段；构造选项接口
ActionBarButtonOptions.onClick?: Callback<void>（:175）传入后编译报 not assignable（实测）。
据此「开始阅读」primary 动作以屏内 ArkUI Button 承载（HDS 兜底口径），HdsActionBar
primary 槽仍挂同图标按钮占位；guide 页面为 JS 渲染无法取到用法示例，此结论以 d.ets 实读为准。

**层级两层制（规格 §3.3）**：页内不再有 Stack 叠层顶栏；bindSheet 仅一层（面板内不再弹层）；
备注是弹窗语义用页内浮层；旧 BookInfoSheets.ets 已删（见 §5）。

## 3. 页面骨架对应表

| 上游 composable | 本端 |
| --- | --- |
| BookInfoTransparentTopAppBar / TopBarActions / OverflowMenu | pages/Index.ets titleBar「更多操作」+ 屏内 bindMenu menuItems() |
| BookInfoBackdrop | DetailHead 封面色块（未做取色渐变） |
| BookInfoHeader | detail/DetailHead.ets |
| BookInfoActions | 阅读按钮（primary）+ detailMenuRow()（目录/加入书架/换源/分组） |
| BookInfoSummary | detail/DetailMetaCard.ets（章节 / 分组 / 来源 / 备注） |
| BookInfoIntro | detail/DetailIntro.ets（纯文本；上游含 JS 的简介走 WebView） |
| BookInfoSheets / Dialogs | 单层 bindSheet（DetailSheets）+ 备注浮层（DetailOverlays） |

## 4. 与上游的差异（能力边界，不是遗忘）

1. **换源**：上游是共享组件 `ui/widget/components/changeSource/ChangeSourceSheet.kt`(27KB)：全部启用书源
   并发流式搜索、结果按源分组、迁移选项持久化。本端按「单源按需搜索 → 选条目 → 8 项迁移开关 →
   替换本书 / 作为新书加入」重做；迁移开关已接进 ChangeSourceMigrationOptions。
2. **changeTo 无事务**：上游在 Room 事务里「删旧书 / 插新书 / 换目录 / 改挂阅读会话」；鸿蒙 RDB 无跨表
   事务封装，逐条执行，失败留下中间态；阅读会话改挂（reassignBookReadSessions）无对应仓库。
3. **迁移动画的目录标题**：上游走 ContentProcessor 的标题净化 + 简繁转换，本端直接取章节标题。
4. **换封面**：上游用启用书源搜同名书拼封面网格；本端先给「恢复书源封面 / 手填地址」两条路径。
5. **简介**：上游对含 `<button>`/`<img>`/`<js>` 的简介用 WebView + 书源 JS；本端按纯文本渲染并去标签。
6. **AI / 私密 / 网页书文件 / 压缩包 / 变量编辑 / 应用日志 / WebDAV 上传同步**：对应网关与仓库未移植，
   菜单项点击给出「未移植（上游：…）」提示，不做静默失败。
7. **目录入口**：本端 `onOpenToc` 回调已接，目录页路由（ROUTE_TOC）在 MainNavGraph 既有分支接。
8. **动作行形态**：上游 `BookInfoActions`（BookInfoScreen.kt:1477-1533）是单行 4 个等分卡
   （书架 / 目录 / 换源 / 阅读记录），**分组靠长按书架卡**（:1503 `onLongClick = onGroupClick`）。
   本端 HDS 重生长把「开始阅读」提为 primary、目录/加入书架/换源/分组收进图标菜单栏（规格 §4.4
   动作区行）；分组不再是长按，入口在菜单栏第四位——交互重设计属本 Goal 授权面（规格 v1 §4.4）。

## 5. 替换即删除（本 PR）

- 旧 `BookInfoScreen.ets`（907 行，页内 topBar + Stack 叠层）→ 重写为 HDS 壳（427 行）；
- 旧 `BookInfoSheets.ets`（475 行）→ 删除，实现迁 detail/DetailSheets.ets（537 行，含面板与预览）；
- 旧 `BookInfoRouteScreen.ets`（200 行）→ 重写（BackGate/ShellFeedback 接线）；
- detail/ 新增 6 件：theme/detailTheme（HosTokens 过渡别名层）/ DetailHead / DetailMetaCard /
  DetailIntro / DetailSheets / DetailOverlays；
- 迁移期登记：docs/facts/no-dup-migration.md 收窄（BookInfoSheets 行删除）。

## 6. 预览（@Preview 专段）

屏与面板各文件尾带 @Preview 静态预览（参数 phone/1080×2340/light，mock 数据不依赖 AppModule）：
BookInfoScreen / DetailHead / DetailMetaCard / DetailIntro / DetailRemarkOverlay /
DetailGroupSheet / DetailCoverSheet / DetailSourceSheet / DetailShelfDeleteSheet 共 9 个。

## 7. 导航接线（给 Lead）

`ui/main/MainNavGraph.ets` 的 ROUTE_BOOK_INFO 分支零改动（结构体名 BookInfoDetailHost 保持）；
pages/Index.ets 壳仅新增 ROUTE_BOOK_INFO 的 titleBar 菜单挂点分支（预授权面，约 20 行）；
返回语义 = MainNavBackGate（sheet/dialog 先收、再弹栈）。
