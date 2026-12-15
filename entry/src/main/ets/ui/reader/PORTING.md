# ui/reader/PORTING.md — 书籍阅读页（reader-complete 车道，Goal #183）

本批 = 阅读页功能点补齐（菜单/设置/动作接线）+ 两项 P0 修复 + 版式整理（官方数值）。
上一批（W2 壳）的壳级成果保留：HdsNavDestination MINI / 加载错误态 / 路由挂载。

## 上游对应（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）

ReadBookActivity → ReadBookScreen.kt（1020 行，menuBar）+ ReadBookMenuBarBottom.kt + ReadBookController.kt（窗口面/音量键）+ ReadConfigUpdateDelegate.kt。

## 功能点清单（上游 → 本端落点 → 断言）

| # | 功能点 | 上游 | 本端落点 | 操作结果断言 |
|---|---|---|---|---|
| 1 | 正文中央点击开/关菜单 | ReadBookControllerTapAction.toggleMenu | view/ReaderView.ets 分页点击区中央 Column.onClick → onChromeToggle → 壳 ReaderShell.toggleChrome()（chromeVisible 翻转；#432 C4 上游 toggleMenu 的迁移形态） | ReaderChrome 上下栏显隐翻转（chromeVisible 下行：栏高度归零 / 标题栏隐藏，dumpLayout 可判） |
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
目录面板 2026-12-13 集成波替换为共享底栏（SHEET_TOC 分支挂载，常量名沿用），
2026-12-14 issue #284 起该分支挂统一书籍底栏 ui/common/BookSheet 四标签（目录/书籍信息/书签/笔记）：
书签/笔记标签吸收原 view/BookmarkSheet.ets、view/MarkingSheet.ets（两文件同 PR 删除），
快捷行 书签/划线 与菜单 书签/划线 动作都改走 openBookSheet(tab) 直落对应标签；
菜单动作经 openMenuPanel(actionId) 直达同一 sheetType，没有第二套面板。

## P0-1 半屏（阅读页正文内容只显示一半）

- 状态：**已修复（2026-12-14 设备打点定根因）**。根因在测量适配层 `service/TextLayoutService.ets`（该文件 2026-12-15 #366 W1 已整文件删除，其 charWidth 逐字测量迁至 `feature/reader/core/layout/ParagraphMeasurer.ets`），不在视口、不在 model/** 分页算法。
- 归层判定表（1280×2832 屏、density=3.38、本地 TXT 40 章）：
  | 指标 | 打点读数 | 判定 |
  |---|---|---|
  | onAreaChange px | 1224×2103（raw vp 362.7×623.1 × density 3.38） | 视口口径正确（≈4206 假设被证伪） |
  | 分页 p0 | elements=95 / maxY≈2029 / rows=24 | elements 满视口，但 page.text 只剩 96 字符 |
  | 渲染 | renderParas paras=2；正文 Text 底边 y≈1052（容器 2103） | 渲染按 page.text，半屏=page.text 丢段 |
  | 行宽 | 84 字段渲染 6 行（14 字/行），分页排 23 行（3.65 字/行），比值≈density | 逐字测量宽度放大 density 倍 |
- 根因：charWidth 把 UIContext.measureText 的**返回值当 vp 再乘 densityPx**，而官方口径返回已是 px（UIContext.d.ts「Unit: px」；MeasureOptions.fontSize 数字入参才是 vp，@ohos.measure.d.ts）——字宽双重放大 density 倍，分页每行只装 1/density 的字数，每页只塞得下 1/density 的内容，下半留白。
- 修复：`service/TextLayoutService.ets`（现 `feature/reader/core/layout/ParagraphMeasurer.ets`）charWidth 不再把返回值乘 density（fallback 才用 fontSizeVp×density）。分页器/渲染两端零改动。
- 复测读数（同书同章第 1 章，打点提交见上）：pages 13→4；p0 elements 95→356（=标题 11+3×88+81 字符，与渲染逐字一致）；maxY 2045 ≤ contentBottom 2083；正文四段 Text bounds [566,1052]/[1068,1554]/[1570,2056]/[2072,2477]，2103px 容器全高填满、首末行完整、y≈1200 截断消失。
- 附带成果：[ReaderPerf] 视口/分页/每页 maxY/config/行数/渲染段数打点在前两棒铺完，本轮依此归层；tipFontSize 钳制与 onAreaChange 官方口径固化保留。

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

## #249 详情页目录点章进阅读，进度不落库（2026-12-14 修复）

- 现象：详情页 TocSheet 点第 N 章进阅读页，返回后 books 表 dur_chapter_index 停 0（裁决留证 .tmp-work/adjudication/，DB 快照 5 份 + 读数 index=0/time=0）。
- 根因（已裁定，直接修）：ReaderShell.openBook 对目录带章入口（ReadBookParam.chapterIndex>=0，鸿蒙侧补充字段）只做内存覆盖 book.durChapterIndex，不落库；ReaderView.initReader 读内存值不写库，仅翻页/跳章/菜单退出（exitReader）时经 BookRepository.upReadProgress 落库，返回键路径不触发。
- 修法：openBook 内存覆盖后调既有 BookRepository.upReadProgress(bookUrl, chapterIndex, 0)（SQL 同写 dur_chapter_index/pos/time=now，BookRepositoryImpl:64），对齐书架点书路径「动作即落库」语义；不新造存储路径。chapterIndex<0（书架续读入口）不进该分支，续读语义零改动。失败仅日志，不阻塞进阅读页。
- 断言（hdc DB 读数）：①点第 N 章→返回→dur_chapter_index=N 且 dur_chapter_time 变；②书架点书续读读数不回归；③连续点两章取第二次值。

## #253 目录点章后书卡进度行仍显 latest 章名（2026-12-14 修复）

- 现象：#249 落库后 dur_chapter_title 未同步，books 表 title 停上次值 → 书架书卡进度行显示的不是所点章名（书卡进度行读 dur_chapter_title，SQL_FLOW_BOOK_SHELF* 全列含该列）。
- 根因：ReaderShell.openBook（#252 修复引入的 upReadProgress 调用点）走 repository 包装 SQL，只写 index/pos/time；上游 BookDao.upReadProgress（BookDao.kt:893-895）本就不写 title，带 title 的是 upReadAloudProgress（朗读动作语义，不可挪用）。
- 修法：repository 包装层 upReadProgress 追加可选 chapterTitle 参数，非空时走 SQL_UPDATE_PROGRESS_TITLE（进度列同款 + dur_chapter_title，列序对齐建表语句）；调用点 ReaderShell.openBook 落库前经既有 AppModule.chapters.getChapter(bookUrl, index)（BookChapterDaoImpl SQL_QUERY_BY_INDEX 单行查询）取目标章 title。上游 BookRepository.kt 无 upReadProgress 对应物，本扩展不触 DAO 1:1 面；ReaderView.saveProgress / MangaReaderModel 既有 3 参调用走原 SQL，title 列零触碰（续读语义不变）。
- 断言：①详情页点第 2 章 → books.dur_chapter_title=所点章名（db+wal+shm 三件套读数）；②书架书卡进度行显示所点章名；③书架续读路径（chapterIndex<0）不进该分支，dur_title 按上次保存语义不回归。
- VM 实测（2026-12-14，ADJTEST-VF3 @ 127.0.0.1:5555，包 3.26.58/c7f89af+本修，hdc file recv 三件套 + python sqlite3）：①详情页 TocSheet 点第 4 章 → `dur_chapter_index=3, dur_chapter_title='第4章 半屏修复验证4', dur_chapter_time=1797200446785`；③书架点卡续读→返回 → title 不变、`dur_chapter_time=1797201009357` 刷新、read_time 增加，续读语义零回归。②未过：书卡进度行仍显「第40章…」——ui/main/bookshelf/BookItem.ets chapterText()（:55-64）「latestChapterTime > readTime 时显 latest 章名」是本端自造回退且拿时长毫秒对比纪元毫秒恒真；上游 BookItem.kt:884 desc 槽无条件显 durChapterTitle、:967 latest 是独立设置槽，本文件写域不含 BookItem，登记待裁定。

## #277 阅读页整体重设计：排版专项 + 页面结构（2026-12-14）

上游对照基线 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；分页/断行/测量核心（ReaderPaginator / ChineseLineBreaker / TextLayoutService 逐字测量）一行未动。

### 排版语义对照表

| 排版项 | 上游语义（pin 树 · 文件:行） | 本端实现（#277 前 → 后） | 官方依据 |
|---|---|---|---|
| 段落缩进 | ContentProcessor 文本前置（ContentProcessor.kt:189 indent = paragraphIndent ?: 默认）；分页 indentCharacters 只在段内未带缩进字符时补（ReaderChapterBlockMeasurer.kt:310-315） | 已 1:1（ContentProcessor.ets:224 文本前置），无改动 | — |
| 段间距 | paragraphSpacingPx = 正文行高 × paragraphSpacing / 10（LegacyReaderChapterPaginator.kt:289） | 已 1:1（ReaderView.paginateChapter:1683 同式） | — |
| 行间距 | lineSpacingExtra 以 1/10 倍数存储，lineHeightPx = fontSizePx × lineSpacingExtra/10（ReadBookConfig.kt:595 + LegacyReaderChapterPaginator.kt:289） | 已 1:1（lineHeightVp/paginateChapter 同式） | — |
| 字距 | letterSpacingPx = bodyPaint.letterSpacing × textSize（LegacyReaderChapterPaginator.kt:292）；渲染 paint.letterSpacing = em × textSize（PaintExtensions.kt:28） | **断链修复**：分页 letterSpacingPx = config.letterSpacing × fontSizePx 接进 ReaderPaginationConfig；渲染 Text.letterSpacing(config.letterSpacing) 接 3 处（正文段/图片页文本/滚动兜底） | SDK text.d.ts:747 letterSpacing 单位 fp，数字入参即 em 值直接传 config 值 |
| 对齐 | textFullJustify（ReadSettings.kt:16 默认 true）→ bodyAlignment = JUSTIFY（LegacyReaderChapterPaginator.kt:316）；分页器按 residualWidth 整行两端对齐（ReaderPaginator.kt:757） | **断链修复**：测量链 buildBlocks/buildTitleParagraph 增加 alignment 参数（TextLayoutService/ReaderContentBlockLayout 透传），bodyAlignment = textFullJustify ? JUSTIFY : START；渲染 .textAlign(bodyTextAlign()) 同一布尔源 | SDK enums.d.ts:2815 TextAlign.JUSTIFY（@since 10，两端对齐） |
| 首行处理 | 缩进前置只进每段首行（ContentProcessor 前置）；分页 firstLineWidthPx = contentWidth − indentWidth（ReaderPaginator.kt:612） | 已 1:1（分页器移植完整），无改动 | — |
| 标点悬挂/断行 | ChineseLineBreaker 对称引号角色 + PULL_PREVIOUS/REWIND/HANG 四模式 | 已 1:1 逐行转写（ChineseLineBreaker.ets），无改动 | — |
| 章节标题样式 | titleBold（resolveWeight 1→BOLD/2→细/100..900 直取，LegacyReaderPaginationStyleFactory.kt:113）；titleColor/DayNight（0=跟随正文色，ReadBookConfig.kt:602）；titleMode==1 居中（LegacyReaderChapterPaginator.kt:319） | **断链修复**：渲染侧硬编码 FontWeight.Bold + 正文色 + 左对齐 → titleWeight()（resolveWeight 同式）+ titleColorHex()（白天/夜间 0=跟随正文）+ titleTextAlign()（titleMode==1 → Center）；测量侧 buildTitleParagraph 字重/对齐同源 | — |
| 页眉页脚信息行 | 三槽（左/中/右）+ 分隔线 + 内边距 + tip 颜色（ReaderTipRowLayout 语义）；showHeaderLine/showFooterLine 开关（ReadBookConfig.kt:385-389） | 三槽结构已 1:1（ReaderView.tipRow）；#277 让位机制保留，**#432 C4 起让位判据 = chrome 显隐（chromeVisible）**，不再是「菜单开合」 | — |

### 页面结构（#261 教训吸收）

- 上下栏已迁统一壳槽位：**上栏 = HdsNavDestination 标题栏**（`ReaderShell.titleBarOf`，#430 起承载返回/书名/章节名/尾入口）、**下栏 = 壳尾槽 `ReaderBottomBar`**（`ReaderChrome` bottomSlot，#431 起两行命令栏）；#430/#432 已删除芯内自绘 topBar/bottomBar，正文区常驻全屏，阅读态屏幕只有正文 + 页眉/页脚提示行。#433 C5 起漫画芯、#434 C6 起视频芯同用该壳（视频档暂无上栏尾菜单，原因见 `ReaderShell.titleBarOf` 注释）。
- 上下栏在场时（chromeVisible=true，与 C4 前的「菜单打开」同态）：页眉提示行隐藏、页脚提示行整行让位（复用 #261 同款机制；#432 C4 起判据由菜单开合改为 chrome 显隐），正文测量面积不变、分页零重排。
- 菜单四动作 目录/界面/亮度/朗读 保持（ReaderMenuPanel bottomActions 顺序 = 上游 MenuBottomBar）；界面/目录经 openMenuPanel 直达同一 sheetType，菜单本体无第二套面板。

### 功能点保持清单（零回退）

| 功能点 | 断言 |
|---|---|
| 书籍底栏（ui/common/BookSheet 四标签，SHEET_TOC；#284） | sheetContent SHEET_TOC 分支挂 BookSheet；目录标签点章 jumpTo、倒序 tocReversed、刷新 refreshTocAction、定位 jumpTo(chapterIndex) 全保持；书签标签=jumpToBookmark/deleteBookmark/addBookmark（原 BookmarkSheet 语义），笔记标签=jumpToMarking/deleteMarking/addChapterMarking（原 MarkingSheet 语义）；标签记忆 AppConfigStore `book_sheet_last_tab`，默认=目录 |
| 刷新目录（重分章） | onMenuAction REFRESH_TOC → refreshTocAction 未动 |
| 音量键翻页 | onKeyEvent KEYCODE_VOLUME_UP/DOWN + volumeKeyPage/volumeKeyPageOnPlay 门未动 |
| 进度落库 | saveProgress / exitReader / ReaderShell.openBook #249/#253 落库链未动 |
| 正文中央点击开/关菜单 | 分页点击区中央 onClick → onChromeToggle → 壳 ReaderShell.toggleChrome()（chromeVisible 翻转，上游 toggleMenu 迁移形态；#432 C4 判据由 menuVisible 改为 chromeVisible）；菜单层叠关系随 #277 重排 |
| 亮度/常亮/朗读/自动翻页 | wireReadingMenu + ReaderMenuPanel 回调链未动 |
| 分页/断行/测量核心 | ReaderPaginator.ets / ChineseLineBreaker.ets / TextLayoutService.charWidth(#250 修复) 一行未动；分页断言 = 页数/边界读数（[ReaderPerf] paginate* 日志）待 VM 回归补 |

### 验证读数（2026-12-14，feat/reader-redesign @ 8815d3d+1）

- reachability-probe（--files view/ReaderView.ets + service/TextLayoutService.ets + service/ReaderContentBlockLayout.ets 闭包，--include-oh-modules）：arktsErrors=0，hvigorExitCode=0，pass=true（SDK 路径经 .tmp-work/sdk-shim/26.0.0 → HarmonySDK/26.0.1/openharmony 软链，apk2hap 0.2.1 硬编码 <sdk>/26.0.0/ets 布局）。
- scripts/build.sh：BUILD SUCCESSFUL 46s379ms，43 tasks，产物 entry-default-unsigned.hap + out/legado-3.26.60-main-8815d3d.hap，RC=0。
- 模拟器全灭批次：静态+build 证据如上；VM 断言列 PR 正文「未验证项待设备回归」（页数/边界读数、缩进/字距/对齐渲染点检），按既有设备回归补测队列机制回归后补。
