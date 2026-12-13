# ui/reader/PORTING.md — 书籍阅读页（reader-complete 车道，Goal #183）

本批 = 阅读页功能点补齐（菜单/设置/动作接线）+ 两项 P0 修复 + 版式整理（官方数值）。
上一批（W2 壳）的壳级成果保留：HdsNavDestination MINI / 加载错误态 / 路由挂载。

## 上游对应（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）

ReadBookActivity → ReadBookScreen.kt（1020 行，menuBar）+ ReadBookMenuBarBottom.kt + ReadBookController.kt（窗口面/音量键）+ ReadConfigUpdateDelegate.kt。

## 功能点清单（上游 → 本端落点 → 断言）

| # | 功能点 | 上游 | 本端落点 | 操作结果断言 |
|---|---|---|---|---|
| 1 | 正文中央点击开/关菜单 | ReadBookControllerTapAction.toggleMenu | view/ReaderView.ets 分页点击区中央 Column.onClick → menuVisible | bindContentCover 弹出 ReaderMenuPanel（dumpLayout 可见菜单行） |
| 2 | 阅读菜单：目录/界面/亮度/朗读（底栏四动作） | ReadBookMenuBarBottom.kt | ui/reader/ReaderMenu.ets bottomActions() | 目录/界面 → sheetType 翻转（sheetVisible） |
| 3 | 菜单更多行：刷新目录/替换净化/编辑书源/夜间/更多设置 | ReadBookMenuBar* 更多面板 | ReaderMenu.ets moreActions() | 路由断言见下 |
| 4 | 刷新目录（重分章） | BookController.refreshToc（api/controller:137） | ReaderView.refreshTocAction：parserOf(book).parseChapters → chapters.delByBook+insert → reloadAfterTocRefresh | TXT 改规则后 getChapterList 条数变化（chapters 表行数） |
| 5 | 替换净化入口 | OpenReplaceRule | ReaderView.onMenuAction → MainNavigator.navigateToRoute(ROUTE_REPLACE_RULES) | NavDestination 目的地 replace/rules |
| 6 | 编辑书源入口 | OpenSourceEdit | onMenuAction → navigateToRoute(ROUTE_BOOK_SOURCE_EDIT, BookSourceEditParam{sourceUrl=book.origin}) | 目的地 source/book/edit + 参数 sourceUrl |
| 7 | 夜间切换 | ToggleDayNight | onMenuAction NIGHT → ReadBookConfig.theme 切换 + saveReadConfig | readConfig JSON theme 字段翻转 |
| 8 | 亮度滑杆 + 自动亮度 | BrightnessBar（1..100） | ReaderMenu.ets brightnessRow → window.setWindowBrightness(value/100)；auto=-1 还给系统 | readConfig brightnessAuto/readBrightness 落库；窗口亮度实测 |
| 9 | 自动翻页 + 速度档 | autoReadSpeed | ReaderMenu.ets autoReadRow → 定时器驱动 ReaderView.nextPage；速度档 1..10 | ReadSettings.autoReadSpeed 落库（AppConfigStore.preferences） |
| 10 | 音量键翻页 + 朗读时不翻 | volumeKeyPage / volumeKeyPageOnPlay（ReadBookController:2884） | ReaderView onKeyEvent（KEYCODE_VOLUME_UP/DOWN） | ReadSettings.volumeKeyPage/volumeKeyPageOnPlay 落库；按键消耗返回 true |
| 11 | 屏幕常亮 | keepScreenOn / keepLight | ReaderView.wireReadingMenu → window.setWindowKeepScreenOn(keepLight!=='0') | keepLight 落库；窗口标志实测 |
| 12 | 朗读链路接线 | ReadAloud / ToggleReadAloud | onMenuAction READ_ALOUD → ReadAloud.shared() play/pause/resume；readAloudSessionStore 订阅镜像 aloudRunning/Paused | ReadAloudSessionStore.status 变化（Playing/Paused/Idle） |
| 13 | 朗读能力缺失显式呈现 | TtsCapability | ReaderMenu.ets aloudRow：aloudAvailable=false 时显示原因、按钮不出现 | 面板文案 =「朗读不可用：」+ reason（SDK 26 无 TTS API 时） |
| 14 | 章节上下文同步（菜单标题/进度） | menuBar 章节名 | ReaderView.notifyChapterContext（initReader/jump*/goChapter 五出口） | menuChapterTitle/ProgressText @State 与当前章一致 |
| 15 | 跨章性能打点 | —（视图面观测） | ReaderView.perfMark（goChapter.loadChapter 毫秒） | hilog [ReaderPerf] 可检索 |

不重不漏声明：书签/笔记/书内搜索/阅读设置四个半模态面板沿用 W2 既有实现（芯内只有一套）；
目录面板 2026-12-13 集成波替换为 ui/common/TocSheet 共享底栏（SHEET_TOC 分支挂 TocSheet，常量名沿用），
菜单动作经 openMenuPanel(actionId) 直达同一 sheetType，没有第二套面板。

## P0-1 半屏（阅读页正文内容只显示一半）

- 归层判据（数据化）：渲染字符数/页数 vs 章节内容长度（chapters/content 读数）。设备复测受当前书架数据所限（JS 源目录拉取失败、本地书文件缺失 → 无 pages → 无法触发分页路径），本批静态面已做三件：
  1. 视口口径固化：onAreaChange 官方 vp 口径 × densityPx() 转 px（分页器/逐字测量全 px），注释写死单位推导——**回退过一次错误改法**（曾误去掉乘法，那会把视口缩小 density 倍、正是「下半空白」形态）；单位口径 = 官方文档 + feature/reader/core 的 px 测量链。
  2. 提示行字号钳制：tipFontSize 钳到视口 1/4（防异常 config 撑爆页眉页脚把正文挤没）。
  3. [ReaderPerf] 打点：跨章毫秒数落 hilog，复测时先按 ①渲染字符数=章节字符数 ②分页视口=内容 Stack 实测高 两条归层，再定修法。
- 未定死项如实登记：半屏形态需在书架有可读书的数据上复现取数，本批不宣称已修复根因。

## P0-2 跨章翻页卡顿

- 归层判据：goChapter.loadChapter 毫秒（[ReaderPerf]）分段=内容获取(解析器)/解析(Processor)/分页(measuredBlocks+paginate)。
- 视图面本批动作：打点先行（见上）；预加载数据链调用位=AppModule.parserOf(book).loadChapterContent（已确认存在，本批未在无打点数据前盲接——等第一次实测毫秒数决定是否预加载/异步化）。
- 内容获取/解析段卡 → 归逻辑车道（ContentProcessor/BookHelp），本车道不写。

## 版式整理（官方数值）

- 菜单几何只取 HosTokens（HosSpacing/HosRadius/HosType）与 ReaderMenuDefs 常量（48 行高/24 边距/16 圆角=HosRadius.lg/40 触控目标=HosSizes.touchTarget）。
- 颜色走 AppTheme.colorsOf(config.theme) + HosColors 系统令牌；check-ui 基线 21 处 hex 未上涨（PASS 实测）。

## @Preview（#233 官方定式）

- ui/reader/ReaderMenu.ets：ReaderMenuPanelPreview（@Preview deviceType/width/height/colorMode 全参 + 静态 mock，零 AppModule 依赖）。
- ui/reader/ReaderShell.ets：ReaderShellLoadingPreview / ReaderShellFailedPreview 补齐官方参数（原只差参数）。
- 视图预览两硬条件：预览宽度/落点由鸿蒙侧自算，与正文排版不同源；预览与正文一致性无法由本清单判据发现。

## 同 PR 变更

- 新增 entry/src/main/ets/ui/reader/ReaderMenu.ets（菜单面板 + Preview）；2026-12-13 集成波：菜单 TOC 动作改拉 ui/common/TocSheet 目录底栏（ReaderView 自建目录面板整段删除）。
- 新增 entry/src/main/ets/ui/reader/ReaderMenuDefs.ets（动作 ID/文案/几何常量，reuse-index 登记 reader-menu-defs canonical）。
- 改 entry/src/main/ets/view/ReaderView.ets（菜单接线/打点/refreshToc/音量键/亮度常亮/朗读订阅）。
- 改 entry/src/main/ets/ui/reader/ReaderShell.ets（壳回调面最小化 + Preview 参数补齐）。
- docs/facts/reuse-index.json：登记 reader-menu-defs。

## 验证读数（2026-12-13，分支 feat/reader-complete @ 18c5104+1）

- reachability-probe（--files 四文件全闭包，--include-oh-modules）：arktsErrors=0，hvigorExitCode=0（首轮 6 错：ReadAloudSessionState 导入源错 / UI KeyEvent type-keyCode 字段 / sys.symbol.ellipsis 不存在——均已修，错误清单在探针日志）。
- scripts/build.sh：BUILD SUCCESSFUL 35s858ms，产物 entry-default-unsigned.hap（rc=0）。
- check-ui：PASS（hex 21/21 基线未涨）。check-no-dup：PASS（29 族未涨）。git diff --check：OK。
- 设备（127.0.0.1:5555）：HAP 装机 + 应用启动成功；书架现有两本测试书内容链路断（JS 规则源不支持/本地文件缺失），菜单面板与翻页路径的真机点检待可读书数据，本批不宣称。

## 已知缺口（如实登记，不伪造）

- sys.symbol 菜单图标：ReaderMenuDefs 未收 26.0.1 未验证符号（ellipsis 不在 SDK symbol 表，实测报 Unknown resource name），菜单按钮当前全文字标签——与上游 menuIconShowText=true 的文字形态一致。
- 跨章预加载：loadChapterContent 数据链已定位，是否预接等待 P0-2 打点数据。
- 自动翻页周期档位换算 (11-档位)×3s 是本端口径（上游 autoReadSpeed 语义未逐行对上），登记 C 类替身可证范围=菜单滑杆与落库一致；失效范围=翻页节奏与上游不逐秒等价。
