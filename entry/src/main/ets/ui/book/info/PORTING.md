# 书籍详情页移植清单（ui/book/info）

上游目录：`app/src/main/java/io/legado/app/ui/book/info/`，共 **11 个文件 6,935 行**。
本目录：6 个文件 2,924 行。基线提交 cac41d19d。

## 1. 上游文件 · 角色 · 落点

| 上游文件 | 行数 | 角色 | 本端落点 | 状态 |
| --- | --- | --- | --- | --- |
| BookInfoContract.kt | 397 | UiState / Intent / Effect / Sheet / Dialog / MenuAction | BookInfoContract.ets（289） | 移植（状态字段按能力裁剪，逐条注明） |
| BookInfoScreen.kt | 2,551 | 页面：顶栏 / 封面 / 头部 / 操作栏 / 摘要 / 简介 / 面板 / 弹窗 / AI 区块 | BookInfoScreen.ets（739） | 核心移植；AI 区块与简介 WebView 未移植 |
| BookInfoViewModel.kt | 2,163 | 页面状态与全部动作 | BookInfoViewModel.ets（1,005） | 核心移植；依赖未落地能力的动作返回「未移植」提示 |
| BookInfoRouteScreen.kt | 348 | 宿主：initData / effects 分派 / 生命周期 | BookInfoRouteScreen.ets（154，结构体 BookInfoDetailHost） | 移植（文件选择器 / 生物验证未移植） |
| BookInfoSheets.kt | 297 | 分组 / 换封面 / 换源 / 网页文件面板 | BookInfoSheets.ets（469，三个面板） | 分组=移植；换封面=简化；换源=重做（见 §3） |
| ShelfDeleteSheet.kt | 182 | 已入架删除面板（含其他副本） | BookInfoSheets.ets（BookInfoShelfDeleteSheet） | 简化（副本列表依赖冲突用例，未移植） |
| BookInfoReadRecordSheet.kt | 167 | 阅读记录时间线 | — | 未移植（无阅读记录仓库） |
| BookInfoBackdropStyle.kt | 30 | 封面取色背景 | 并入 BookInfoScreen 背景/封面色块 | 合并实现 |
| BookInfoCoverSizing.kt | 20 | 封面尺寸常量 | 并入 BookInfoScreen（104×146） | 合并实现 |
| edit/BookInfoEditScreen.kt | 579 | 编辑书籍信息页 | — | 未移植（宿主已留 onOpenBookInfoEdit 回调） |
| edit/BookInfoEditViewModel.kt | 201 | 编辑页 VM | — | 未移植 |

换源用例另取自（不属于 ui/book/info，但这条链必须一起看）：
`domain/usecase/ChangeBookSourceUseCase.kt`(249) + `domain/usecase/BookMigration.kt`(117)
→ 本目录 `ChangeSourceUseCase.ets`(268)。上游这两份属 domain 用例层，鸿蒙侧 domain/ 暂无 usecase 目录，
先放在页面域里，文件头写明搬回 domain 时要对照的位置。

## 2. 页面骨架对应表

| 上游 composable | 本端 |
| --- | --- |
| BookInfoTransparentTopAppBar / TopBarActions / OverflowMenu | `topBar()` + `menuItems()`（MenuElement） |
| BookInfoBackdrop | `bgColor()` + 封面色块（未做取色渐变） |
| BookInfoHeader | `detailHeader()`（封面 104×146 / 书名 / 作者·类型 / 书源 / 进度） |
| BookInfoActions | `detailActions()`（阅读 / 加入书架 / 目录 / 换源 / 分组） |
| BookInfoSummary | `detailSummary()`（章节 / 分组 / 来源 / 备注） |
| BookInfoIntro | `detailIntro()`（纯文本；上游含 JS 的简介走 WebView） |
| BookInfoSheets / Dialogs | 单个 bindSheet + 备注浮层 + 删除面板 |

## 3. 与上游的差异（能力边界，不是遗忘）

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
7. **目录入口**：本端 `onOpenToc` 回调已接，但目录页路由（上游 MainRouteToc）尚未在导航图登记。
8. **动作行形态**：上游 `BookInfoActions`（BookInfoScreen.kt:1477-1533）是单行 4 个等分卡
   （书架 / 目录 / 换源 / 阅读记录），**分组靠长按书架卡**（:1503 `onLongClick = onGroupClick`）。
   本端把阅读、分组各提成一个独立动作，共 5 个，单行等分在 360vp 屏上会把 4 字标签压成 1 字/行，
   因此用 `Flex({ wrap: FlexWrap.Wrap })` 保留「单行优先、不滚动」，字体放大后折行；
   2026-12-01 设备实测修复了原「单行 Row 固定 5 chip」溢出裁切（第 5 个按钮被右边界裁掉且点不到）。
   若要完全对齐上游，需把分组改回长按、阅读入口收到封面/头部——属交互语义变更，待 Lead 裁定。

## 4. 导航接线（给 Lead）

`ui/main/routes/BookInfoRouteScreen.ets` 里已有一个同名 `struct BookInfoRouteScreen`，ArkUI 的
@Component 按名字全局注册，同名会撞（表现为难查的 `CustomComponent` 基类属性不兼容报错）。
因此本目录的结构体叫 **`BookInfoDetailHost`**；切换注册后请删除旧的过渡文件。

```ts
// ui/main/MainNavGraph.ets 的 ROUTE_BOOK_INFO 分支
BookInfoDetailHost({
  bookUrl: this.bookInfoParam().bookUrl,
  name: this.bookInfoParam().name,
  author: this.bookInfoParam().author,
  origin: this.bookInfoParam().origin,
  coverPath: this.bookInfoParam().coverPath,
  onBack: () => { this.back(); },
  onOpenReader: (bookUrl: string) => {
    MainNavigator.navigateToRoute(ROUTE_READ_BOOK, RouteParams.readBook(bookUrl, -1));
  },
  onOpenToc: (bookUrl: string) => { /* ROUTE_TOC 待登记 */ },
  onOpenBookInfoEdit: (bookUrl: string) => { /* 编辑页未移植 */ },
  onOpenSourceLogin: (sourceUrl: string) => { /* 书源登录页未移植 */ },
  onOpenSearch: (keyword: string) => { MainNavigator.navigateToRoute(ROUTE_SEARCH, new Object()); },
  onShelfChanged: () => { MainNavigator.requestShelfRefresh(); }
})
```
