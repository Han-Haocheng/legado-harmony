# ui/reader/PORTING.md — 阅读器壳（W2 车道）

issue #172（Goal）UI 重设计规格 v1 §4.5「阅读器（W2 外壳级，渲染核心不动）」。
用户裁决 3（2026-12-12）：先壳后芯——本批只换壳（标题栏/菜单/SnackBar=HDS），翻页/排版核心保持现状，深改单独立项。

## 上游对应

上游 MainRouteReadBook → ui/book/read/ReadBookActivity（导航宿主职责：接路由参数、开书、退出回流）。

## 本批完成（壳）

| 功能点 | 实现 | 接线 |
|---|---|---|
| 阅读页路由挂载 | ReaderShell.ets（HdsNavDestination MINI） | MainNavGraph.ets ROUTE_READ_BOOK 分支（Lead 裁定归本车道的两处：import 行 + 分支 7 行内） |
| 打开书（bookUrl/chapterIndex） | AppModule.settings.loadReadConfig + AppModule.books.getBook（接线层保留，与旧壳逐字一致） | chapterIndex>=0 覆盖 durChapterIndex |
| 退出回书架 | onBackPressed → onExit → MainNavGraph.back() | 旧壳 onExit 语义保持 |
| 退出刷新书架 | MainNavigator.requestShelfRefresh()（aboutToDisappear） | 与旧壳一致 |
| 加载态 | MINI 标题栏「正在打开…」+ LoadingProgress（HDS 内置样式，不写死颜色） | — |
| 错误态 | MINI 标题栏「阅读」+ 文案态 | 旧壳该分支是 showToast+自动退出；新壳停留 + 返回键出栈（见等价性声明） |
| 正文就绪 | hideTitleBar(true) 全屏让位渲染核心 | ReaderView 挂载点原样保留 |
| 组件预览 | @Preview 组件 2 个（加载态/错误态，@Builder 静态骨架，不依赖 AppModule 运行时） | DevEco 预览器直接查看 |

## 同 PR 删除（替换即删除）

- entry/src/main/ets/ui/main/routes/ReadBookRouteScreen.ets（88 行旧壳，被 ReaderShell.ets 整体替代；唯一引用点 MainNavGraph.ets:121 同步换 import）。

## 零触碰边界（并行车道互斥，本 PR 未 import 未修改）

- entry/src/main/ets/view/ReaderView.ets（2084 行：topBar/bottomBar/bindSheet/翻页/分页/测量）
- entry/src/main/ets/view/ReaderImageLoader.ets
- entry/src/main/ets/feature/reader/core/**（ReaderPaginator / ChineseLineBreaker / ReaderLayoutMath / ReaderTextShaper 等）
- entry/src/main/ets/service/ReaderContentBlockLayout.ets
- entry/src/main/ets/service/TextLayoutService.ets
- entry/src/main/ets/help/config/ReadBookConfig.ets

## 等价性声明

- 与上游不逐像素/不逐语义等价（本车道=壳级重设计，用户令「重新设计 UI 架构」）：旧壳「书不在架上 → showToast+自动退出」改为「错误态停留 + 手动返回」，操作结果相同（离开阅读页回书架），过程不同，属壳级重设计范围。可证范围：打开书/退出/刷新书架三条接线与旧壳逐字一致（接线层）；失效范围：错误分支的自动退出时机不再自动触发。
- 渲染核心（分页/断行/测量）不属本车道，其验收判据见 feature/reader/core/PORTING.md。

## 未做清单（芯批次，单独立项）

- 阅读菜单 HDS 化：ReaderView.bindSheet（:2052）按规格 §4.5「保留为唯一 sheet」；菜单位置在芯内，动它必须改 ReaderView（芯批）。
- 朗读控制 HdsActionBar（上一章/播放/下一章）：**HdsActionBarButton 无 onClick/action 事件面**——SDK @hms.hds.HdsActionBar.d.ets :315-430 实证，字段仅 width/backgroundColor/shadowStyle/enabled/baseIcon/altIcon/iconFillColor/iconSize/两个 SymbolGlyphModifier/无障碍文本；唯一 builder 逃生口 primaryButtonBuilder（:40-41）为主按钮专用，startButtons/endButtons（:56-72）纯数据按钮。批 B 结论复核成立；芯批底栏若需事件面，用 ArkUI Button+HDS 样式兜底并登记缺口。
- HdsSnackBar 反馈收编：ReaderView 内 20 处 AppToast（:967-:1508 grep 实测）在芯内，随芯批清。
