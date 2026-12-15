# 书籍详情页移植清单（ui/book/info）

上游目录：`app/src/main/java/io/legado/app/ui/book/info/`，共 **11 个文件 6,935 行**。
本目录（2026-12-13 补全批，树 @ feat/ui-bookinfo-complete 自 origin/main 18c5104）：合同/VM/用例 3 件保留 +
屏壳 7 件（detail/ 6 件 + 屏本体），面板集扩为 6 sheet + 冲突面板（DetailSheets.ets）。
基线提交 cac41d19d（上游对齐基准不变）。

## 1. 上游文件 · 角色 · 落点

| 上游文件 | 行数 | 角色 | 本端落点 | 状态 |
| --- | --- | --- | --- | --- |
| BookInfoContract.kt | 397 | UiState / Intent / Effect / Sheet / Dialog / MenuAction | BookInfoContract.ets | 移植（字段按能力裁剪，逐条注明） |
| BookInfoScreen.kt | 2,551 | 页面：顶栏 / 封面 / 头部 / 操作栏 / 摘要 / 简介 / 面板 / 弹窗 / AI 区块 | BookInfoScreen.ets（HDS 壳重写版）+ detail/ 六件 | 壳重写（见 §2）；AI 区块与简介 WebView 未移植 |
| BookInfoViewModel.kt | 2,163 | 页面状态与全部动作 | BookInfoViewModel.ets | 核心移植；依赖未落地能力的动作返回「未移植」提示 |
| BookInfoRouteScreen.kt | 348 | 宿主：initData / effects 分派 / 生命周期 | BookInfoRouteScreen.ets（BookInfoDetailHost） | 移植 + BackGate/SnackBar/相关书籍跳转接线 |
| BookInfoSheets.kt | 297 | 分组 / 换封面 / 换源 / 网页文件面板 | detail/DetailSheets.ets（面板集） | 分组=移植；换封面=简化；换源=重做（见 §4） |
| ShelfDeleteSheet.kt | 182 | 已入架删除面板 | detail/DetailSheets.ets（DetailShelfDeleteSheet） | 移植（副本切换并入冲突面板候选列表） |
| BookInfoReadRecordSheet.kt | 167 | 阅读记录时间线 | detail/DetailSheets.ets（DetailReadRecordSheet） | **移植（本批）** |
| BookInfoBackdropStyle.kt | 30 | 封面取色背景 | 并入 DetailHead 封面色块（未做取色渐变） | 合并实现 |
| BookInfoCoverSizing.kt | 20 | 封面尺寸常量 | 并入 DetailHead（108×158） | 合并实现 |
| edit/BookInfoEditScreen.kt | 579 | 编辑书籍信息页 | edit/BookInfoEditScreen.ets | 已移植（路由 ROUTE_BOOK_INFO_EDIT） |
| edit/BookInfoEditViewModel.kt | 201 | 编辑页 VM | edit/ 侧 | 已移植 |

另承接（上游在 ui/widget/components/，功能点归本屏菜单）：
`conflict/BookshelfConflictSheet.kt` → DetailConflictSheet（**本批移植**）；
`variable/VariableEditorSheet.kt` → DetailVariableSheet（**本批移植**）。

## 2. 功能点清单（视图四原则之「功能一样」，逐条勾选）

### 2.1 顶栏动作（上游 TopBarActions + OverflowMenu :892-1156）

- [x] 更多菜单键面 = 上游条件位逐条对齐（DetailMenuKeys.visible）：
  自定义按钮(源有)/编辑(入架)/刷新/阅读记录/独立关闭阅读记录(入架)/重新同步远程(本地)/
  上传 WebDav(本地)/登录(源有)/设置源变量/设置书籍变量/拷贝书籍URL/拷贝目录URL(有源)/
  置顶/允许更新(非本地)/拆分超长章节(本地文本)/删除提醒/清理缓存/日志/标记(取消)私密
- [x] 编辑 → OPEN_BOOK_INFO_EDIT → ROUTE_BOOK_INFO_EDIT（可断言：路由名）
- [x] 刷新 → refreshBook（目录重载，isTocLoading 翻转）
- [x] 分享 → 系统分享面板 systemShare.ShareController（本批；不可达退剪贴板复制）
- [x] 拷贝书籍/目录 URL → 剪贴板 + SHOW_MESSAGE（可断言：剪贴板内容）
- [x] 清除缓存 → ClearBookCacheUseCase（可断言：缓存任务行清零）
- [x] 登录 → OPEN_SOURCE_LOGIN（书源登录页路由）
- [x] 允许/禁止更新目录 → book.canUpdate 翻转 + 落库（可断言：books 表字段）
- [x] 独立关闭/开启阅读记录 → book.disableReadRecord 翻转 + 落库（可断言：books 表字段）
- [x] 删除前提醒开关 → state.deleteAlertEnabled 翻转（控制删除是否直删）
- [x] 置顶 → book.order 顶到最小 order − 1 + 落库（可断言：books.order）
- [x] 拆分超长章节 → book.setSplitLongChapter + 目录重载（本批接线进菜单；条件位=本地文本）
- [x] 变量编辑 → VARIABLE sheet（DetailVariableSheet；源变量/书籍变量保存走 setVariable 分流，可断言：重新打开面板回显）
- [x] 自定义按钮 / WebDAV 上传同步 / 日志 / 私密标记 → 「未移植（上游：…）」提示，不做静默失败

### 2.2 动作区（上游 BookInfoActions :1432-1533 四卡）

- [x] 阅读按钮（primary）：READ_CLICK → OPEN_READER（本地缺文件时拦截 + 提示）
- [x] 目录卡：TOC_CLICK → OPEN_TOC → 就地拉起统一书籍底栏 ui/common/BookSheet（2026-12-13 集成波挂 TocSheet；2026-12-14 issue #284 扩为四标签：目录/书籍信息/书签/笔记；不再跳 ROUTE_TOC 目录页，该路由链已删；底栏 onRefresh 在架书重读 chapters 表、未入架走 REFRESH_BOOK 重分章链；点章节经 onOpenChapter 带章进阅读页；信息标签交互态=阅读/换源/编辑备注三动作（迁移面裁剪，编辑书籍信息/分组/分享留在本页本体），书签/笔记标签 showAddActions=false 无「当前章」语义，读删走 AppModule.bookmarks/markings）
- [x] 书架卡：已入架 → 删除面板（提醒开）或直删（提醒关）；未入架 → 加入书架
- [x] 换源卡：CHANGE_SOURCE_CLICK → SOURCE_PICKER sheet
- [x] 分组卡：GROUP_CLICK → GROUP_PICKER sheet（上游=长按书架卡，交互位本 Goal 授权面）
- [x] 分享卡（本批）：systemShare 分享面板

### 2.3 面板与弹窗（单层 bindSheet，规格 §3.3）

- [x] 分组：DetailGroupSheet（单选 + 确定 → SELECT_GROUP；未入架选自定义分组顺带入架）
- [x] 封面：DetailCoverSheet（恢复书源封面 / 手填地址；跨源搜书网格未移植，面板内注明）
- [x] 换源：DetailSourceSheet（单源按需搜索 → 选条目 → 8 项迁移开关 → 替换/新增）
- [x] 删除：DetailShelfDeleteSheet（deleteOriginal 载荷 → SHELF_DELETE_CONFIRM）
- [x] 阅读记录：DetailReadRecordSheet（总时长卡 + 按天时间线；**本批**）
- [x] 变量：DetailVariableSheet（title/value/comment 四件套；**本批**）
- [x] 冲突：DetailConflictSheet（候选列表/单选/打开/共存/迁移；**本批**；作为 bindSheet 内容体呈现）
- [x] 备注编辑：DetailRemarkOverlay（页内浮层，UPDATE_REMARK 落库可断言）

### 2.4 正文区块

- [x] 头部：DetailHead（封面 108×158 / 书名 / 作者·载体 / 书源 / 进度 / 章节数 / 目录加载中）
- [x] 元信息：DetailMetaCard（章节/分组/来源/备注四格）
- [x] 简介：DetailIntro（纯文本去标签；上游 WebView 简介未移植）
- [x] 阅读记录摘要行（**本批**：累计时长 + 查看入口；有数据才显示）
- [x] 关联书籍横排（**本批**：RelatedBooksBanner 等价物；点书跳详情、More 跳发现页）
- [x] 本地文件缺失提示卡

## 3. 页面骨架对应表

| 上游 composable | 本端 |
| --- | --- |
| BookInfoTransparentTopAppBar / TopBarActions / OverflowMenu | pages/Index.ets titleBar「更多操作」+ 屏内 bindMenu menuItems() |
| BookInfoBackdrop | DetailHead 封面色块（未做取色渐变） |
| BookInfoHeader | detail/DetailHead.ets |
| BookInfoActions | detailMenuRow()（目录/书架/换源/分组/分享）+ 阅读按钮 |
| BookInfoSummary | DetailMetaCard + readRecordRow（阅读记录摘要） |
| BookInfoIntro | detail/DetailIntro.ets（纯文本；上游含 JS 的简介走 WebView） |
| RelatedBooksBanner | relatedBooksRow()（横排封面卡） |
| BookInfoSheets / ShelfDeleteSheet / ReadRecordSheet / VariableEditorSheet | 单层 bindSheet 内容体（DetailSheets 六面板） |
| BookshelfConflictSheet | bindSheet 内容体 DetailConflictSheet（UiState.shelfConflict 非空时） |
| BookInfoDialogs | 备注浮层（DetailOverlays） |

## 4. 与上游的差异（能力边界，不是遗忘）

1. **换源**：上游是共享组件 ChangeSourceSheet.kt(27KB)：全部启用书源并发流式搜索、结果按源分组、
   迁移选项持久化。本端按「单源按需搜索 → 选条目 → 8 项迁移开关 → 替换本书 / 作为新书加入」重做。
2. **changeTo 无事务**：上游在 Room 事务里「删旧书 / 插新书 / 换目录 / 改挂阅读会话」；鸿蒙 RDB 无跨表
   事务封装，逐条执行，失败留下中间态；阅读会话改挂（reassignBookReadSessions）无对应仓库。
3. **迁移动画的目录标题**：上游走 ContentProcessor 的标题净化 + 简繁转换，本端直接取章节标题。
4. **换封面**：上游用启用书源搜同名书拼封面网格；本端先给「恢复书源封面 / 手填地址」两条路径。
5. **简介**：上游对含 `<button>`/`<img>`/`<js>` 的简介用 WebView + 书源 JS；本端按纯文本渲染并去标签。
6. **AI / 私密 / 网页书文件 / 压缩包 / 变量注释编辑 / 应用日志 / WebDAV 上传同步**：对应网关与仓库未移植，
   菜单项点击给出「未移植（上游：…）」提示，不做静默失败。
7. **冲突面板**：上游为独立 modalBottomSheet + 迁移开关子面板；本端作为 bindSheet 内容体呈现
   （两层制规格），迁移开关用默认全量（逐项开关在换源面板本体）。
8. **动作行形态**：上游 4 等分卡（书架/目录/换源/阅读记录，分组=长按书架卡）；本端图标行
   （目录/书架/换源/分组/分享）+ 阅读记录摘要行进正文（有数据才显示）。交互重设计属本 Goal 授权面。

## 5. 替换即删除（本 PR）

- 旧 `BookInfoScreen.ets`（907 行，页内 topBar + Stack 叠层）→ 重写为 HDS 壳；
- 旧 `BookInfoSheets.ets`（475 行）→ 删除，实现迁 detail/DetailSheets.ets（已删，见 W2-D 批）；
- 旧 `DetailOverlays.ets` 14 项固定菜单（含不可见键）→ 22 键面 + 条件位单源（本批收口）；
- 本批 DetailSheets.ets 面板从 4 → 7 个（补阅读记录/变量/冲突），detail/ 内不再有第二套面板实现；
- 旧 `ui/shell/ShellActionBar.ets`（29 行）→ 删除：屏底 ActionBar 槽随顶栏菜单收口退役，
  其唯一 import 点（本屏）本批移除后成 0-import 孤儿（check-no-dup orphanUiFiles 判红项，
  替换即删除：功能已由「开始阅读」按钮 + 顶栏动作面承接）。
- （#324，本批）`ui/common/BookSheet.ets` 自绘书籍信息区（旧 `infoTab()` 130 行）→ 删除，
  改由 detail/ 共享件组装（见 §9）；同批删除 `BookSheetBookInfo`（第二份模型），三宿主改用 `BookInfoBookUi`。

## 6. 预览（@Preview 专段）

屏与面板各文件尾带 @Preview 静态预览（phone/1080×2340/light，mock 数据不依赖 AppModule，
ui-preview 族口径见 docs/facts/reuse-index.json）：
BookInfoScreen / DetailHead / DetailMetaCard / DetailIntro / DetailRemarkOverlay /
DetailGroupSheet / DetailCoverSheet / DetailSourceSheet / DetailShelfDeleteSheet /
DetailReadRecordSheet / DetailVariableSheet / DetailConflictSheet 共 12 个。

## 7. 导航接线（给 Lead）

`ui/main/MainNavGraph.ets` ROUTE_BOOK_INFO 分支新增两回调（本批）：
onOpenBookInfo（相关书籍/冲突副本 → ROUTE_BOOK_INFO）与 onOpenExploreShow（More → ROUTE_EXPLORE_SHOW）；
pages/Index.ets 壳仅保留 ROUTE_BOOK_INFO 的 titleBar 菜单挂点分支（预授权面）；
返回语义 = MainNavBackGate（sheet/dialog 先收、再弹栈）。

## 8. 断言锚点（数据化验收口径）

| 动作 | 断言 |
| --- | --- |
| 加入书架/移出 | AppModule.books 表行数 / inBookshelf 翻转 |
| 允许更新/阅读记录开关/拆分超长章节 | books 行 canUpdate / disableReadRecord / splitLongChapter 字段 |
| 置顶 | books.order = min(order) − 1 |
| 改分组 | books.group 位翻转 + groupNames 快照 |
| 改备注 | books.remark 字段 |
| 清缓存 | 章节缓存行清零 |

## 9. 底栏「书籍信息」标签（#324，真源下沉 detail/**）

`ui/common/BookSheet.ets` 的书籍信息标签不再自绘，改由本目录 detail/** 组装；三宿主
（阅读页 `view/ReaderView.ets`、书架 `ui/main/MainShell.ets`、详情整页 `BookInfoRouteScreen.ets`）
共用同一批件与同一模型 `BookInfoBookUi`（`BookInfoContract.ets:24`，旧 `BookSheetBookInfo` 已删）：

| 区块 | 承载件（真源） | 上游参照 |
| --- | --- | --- |
| 块首（封面/书名/作者·载体/书源/进度/章节数） | `detail/DetailHead.ets` | BookInfoScreen.kt BookInfoHeader |
| 只读信息行 4 条（作者/书源/备注/简介） | `detail/DetailInfoRow.ets`（HdsListItemCard） | ReaderBookSheet.kt:523-537 InformationRow |
| 文案派生（作者/书源/进度/简介/备注） | `detail/DetailBookText.ets`（DetailHead 同源） | ReaderBookSheet.kt:540-560 |
| 「更多」菜单（键面/条件位/文案/动作） | `detail/DetailOverlays.ets`（DetailMenuKeys 22 键 + visible + detailMenuIntentOf） | BookInfoScreen.kt BookInfoOverflowMenu :1048-1156 |
| 底部「整页」升格入口 | `ui/common/settings/NavRow.ets`（HDS 导航行，复用） | 本端面的升格入口（无上游对应物） |

### 9.1 notPorted（查到无 Hds 对应物，逐条登记）

| 区块 | 查到什么 | 结论 |
| --- | --- | --- |
| 7 钮动作行（阅读/目录/换源/分组/编辑信息/分享/更多） | `@kit.UIDesignKit` 的 `HdsActionBar` 存在，但 `ActionBarButtonOptions` 只有 `baseIcon`/`altIcon`/`iconSize`（图标型，无文案钮）；本 SDK 无 `HdsButton` | 自建：`Scroll(Horizontal) + Row + Button(Capsule)`，横向可滚（7 钮超手机宽度） |
| 底栏「更多」菜单 | HDS 无独立溢出菜单件（`HdsNavigationMenuContentOptions` 属 HdsNavigation 挂点） | 复用系统 `bindMenu` + DetailOverlays 键面（键/条件位/文案/动作全单源，不写第二套） |

### 9.2 已知缺口（随本批登记，未设备验证）

- ~~阅读页宿主（ReaderView）与书架宿主（MainShell）没有详情控制机能~~ **issue #337 已消除**：
  BookInfoViewModel 与分组/换源等面板装配进两宿主，且实现单源（见 §10）；两宿主的面板内
  换源/分组/编辑信息/分享/「更多」不再落「整页」升格入口（该入口保留为完整详情目的地）。
- 底栏「简介」行取 `book.intro` 原文（详情整页列表用 `state.introText` 去标签版）；统一清洗口径待后续批次。
- 书架宿主的面板不供目录/书签/笔记数据，三标签在该宿主**显式登记为空态**（书架无阅读上下文）：
  目录 = 不传 `chapters`（空章节列表）；书签 = `listEmpty('还没有书签')`（`ui/common/BookSheet.ets:547`）；
  笔记 = `listEmpty('还没有划线笔记')`（`ui/common/BookSheet.ets:589`）。组件与阅读页宿主同一个（禁第二份面板）。
| 换源 | books.sourceUrl（origin）字段变化 + SOURCE_CHANGED 事件触发重读本页 |
| 阅读记录 | UiState.readRecordTotalTime / readRecordTimelineDays（VM observeReadRecordIfNeeded） |
| 变量 | 源变量 setVariable / 书籍变量 putCustomVariable（面板重开回显） |
| 冲突 | UiState.shelfConflict 建立/清除；共存/迁移后书架行数与 order 变化 |

## 10. 两宿主详情动作真接线（issue #337，方案 B）

一份实现、三宿主共用（禁第二套面板与第二套 effects 分派）：

| 件 | 角色 | 消费方 |
| --- | --- | --- |
| `BookInfoActionHost.ets`（`BookInfoActionHost` + `BookInfoActionSinks`） | 意图 -> 副作用分派单源（`runEffects` 逐条 1:1 上游 BookInfoRouteScreen.kt）+ 幂等装书 `load` + 版本号 | BookInfoRouteScreen / ReaderView / MainShell |
| `BookInfoPanels.ets`（`BookInfoPanels`） | 单层 bindSheet 内容体（分组/封面/换源/删除/阅读记录/变量/冲突）+ 备注浮层 | BookInfoScreen / ReaderView / MainShell |
| `BookInfoShare.ets`（`shareBookInfo`） | 系统分享（ShareKit；不可达退剪贴板） | BookInfoScreen 动作行 / 两宿主 BookSheet「分享」钮 |

两宿主的「更多」菜单键 -> 动作仍走 `detail/DetailOverlays.ets` 单源（`detailMenuIntentOf`）；
菜单项数 = `DetailMenuKeys.ALL`（22 键）过 `visible(条件位)` 的可见键数，本地书额外可见
SYNC_REMOTE / UPLOAD（+2）。两宿主的 BookSheet 条件位入参取 `BookInfoActionHost.snapshot()`
（与详情页同源），不在宿主各写一份条件判断。
