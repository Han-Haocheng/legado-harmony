# PORTING —— 书架管理页（ui/book/manage）

上游：ui/book/manage/BookshelfManageScreen.kt（1,803 行）+ BookshelfManageScreenViewModel.kt（1,128 行）
pin @2e2c63c3。控制层（Controller 44 动作 dispatch）已由 issue #140/#164 收口，本文件只记视图面。

## 功能点清单（视图面，2026-12-12 Goal #162 批次核对）

| # | 上游功能点 | 上游 pin | 本端落点 | 状态 |
|---|---|---|---|---|
| 1 | 返回 | ListScaffold onBackClick | header 返回按钮 | ✅ |
| 2 | 顶栏搜索（书名/作者/书源/分组筛选） | :196-197, :467-472, :504 | header searchMode + Search + visibleBooks() | ✅ |
| 3 | 顶栏分组筛选菜单（组列表非空显示） | topBarActions :484-514 | groupFilterMenu()（恒显入口，组列表空时菜单为空） | ✅ |
| 4 | 更多菜单：Download all（运行中=停止） | :517-523 | moreMenu() + onDownloadAllClicked()（isDownloadRunning → STOP_DOWNLOAD / DOWNLOAD_BOOKS） | ✅ |
| 5 | 更多菜单：Export all | :525-527 | moreMenu() + openExportSheet(books) | ✅ |
| 6 | 更多菜单：Log（AppLogSheet） | :528-536 | moreMenu() + logSheet()（Logger 环形缓冲 200 条 + 清空） | ✅ |
| 7 | 行内选中/反选切换 | :560+（行点击） | bookRow onClick → toggleBookSelection | ✅ |
| 8 | 行内元信息：书源名 / 缓存章数 / 下载失败文案 | :547-560 | bookRow originText/cacheCountText/downloadFailureText | ✅ |
| 9 | 行菜单：书籍信息 | :826 | bookMenu（长按 → OPEN_BOOK_INFO_PREVIEW） | ✅ |
| 10 | 行菜单：缓存/停止缓存 | :677 | bookMenu（TOGGLE_BOOK_DOWNLOAD） | ✅ |
| 11 | 行菜单：删除下载任务 | dispatch :245 | bookMenu（DELETE_BOOK_DOWNLOAD） | ✅ |
| 12 | 全选 / 反选 / 清除选择 | fabItems :374-395 / onClearSelection | selectionBar 三按钮 | ✅ |
| 13 | 底栏：移入分组 | :811 附近 | bottomBar → groupSheet → MOVE_BOOKS_TO_GROUP | ✅ |
| 14 | 底栏：删除 | :812 | bottomBar → confirmDelete → DELETE_BOOKS | ✅ |
| 15 | 底栏：导出（选中） | :813 | bottomBar → openExportSheet(selected) | ✅ |
| 16 | 底栏：缓存选中 | fabItems :385-395 | bottomBar 缓存 → confirmCacheSelected → DOWNLOAD_BOOKS(全部章节) | ✅ |
| 17 | 底栏：换源 | :811 | bottomBar → changeSourceSheet → BATCH_CHANGE_BOOK_SOURCE | ✅ |
| 18 | 书源管理入口 | MainRouteSourceManage（书架菜单） | bottomBar「书源」→ onOpenSourceManage → ROUTE_BOOK_SOURCE_MANAGE | ✅ |
| 19 | 导出面板：导出类型下拉（txt/epub） | :1043-1060 | exportSheet DropdownRow → SET_EXPORT_TYPE | ✅ |
| 20 | 导出面板：字符集下拉（6 项） | :1061-1072 | exportSheet DropdownRow → SET_EXPORT_CHARSET | ✅ |
| 21 | 导出面板：自定义字符集弹层（空串回退 UTF-8） | :1073-1081, :1238-1300 | exportCharsetDialog → SET_EXPORT_CHARSET | ✅ |
| 22 | 导出面板：导出目录（picker 选位） | :1057-1064, :1092-1100 | pickExportFolder（DocumentViewPicker.select） | ✅（展示态，无 ACache 持久化——见未验证项） |
| 23 | 导出面板：文件名模板弹层 | :1083-1091, :1220-1236 | exportFileNameDialog → SET_BOOK_EXPORT_FILE_NAME | ✅ |
| 24 | 导出面板：替换净化开关 | :1101-1110 | SwitchRow → SET_EXPORT_USE_REPLACE | ✅ |
| 25 | 导出面板：自定义导出开关 | :1111-1120 | SwitchRow → SET_ENABLE_CUSTOM_EXPORT | ✅ |
| 26 | 导出面板：导出包含章节名开关 | :1121-1130 | SwitchRow → SET_EXPORT_NO_CHAPTER_NAME（checked 取反） | ✅ |
| 27 | 导出面板：导出到 WebDav 开关 | :1131-1140 | SwitchRow → SET_EXPORT_TO_WEB_DAV | ✅ |
| 28 | 导出面板：导出插图文件开关 | :1141-1150 | SwitchRow → SET_EXPORT_PICTURE_FILE | ✅ |
| 29 | 导出面板：并行导出开关 | :1151-1160 | SwitchRow → SET_PARALLEL_EXPORT_BOOK | ✅ |
| 30 | 导出面板：漫画分支（格式下拉 folder/cbz + 导出清单） | :1164-1232 | exportSheet 漫画分支（isImage 判定走 Book.isImage） | ⚠️ 见未实现 |

## 未实现 / 降级（C 类登记候选）

- **漫画导出执行**：面板可看可选（格式下拉、清单），但 Controller.planExportOrNull 只组装
  txt/epub，漫画书导出会跳过并提示 0 本成功——执行面等数据面 B3 波（manga 导出组装缺位）。
- **导出目录持久化**：上游 ACache exportBookPathKey 记忆目录；本端 picker 选位仅面板内展示，
  不持久化（#155 逐本 save 的选位不受影响）。
- **拖拽排序（MoveBookOrder）**：上游 sort=3 时可拖拽；本端无拖拽（既有登记，非本批引入）。
- **候选预览弹层（BatchChangeSourcePreview）**：控制层在位，视图入口待后续批次。

## 与上游不逐像素/不逐语义等价的声明

- 顶栏/底栏/弹层用 ArkUI 组件重排（Button/Menu/bindSheet/AlertDialog），信息区块与触控位置
  与上游「大致一致」，不逐像素；搜索/筛选/菜单交互形态按上游语义承接。
- 日志缓冲容量 200 条（上游 LogUtils 默认 500 行、按 tag 分组）——展示形态降级为纯文本行。
- bindMenu 菜单（分组筛选/更多菜单）是点击即开形态，无上游 RoundDropdownMenu 的展开态动画。
