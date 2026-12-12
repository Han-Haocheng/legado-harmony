# ui/book/manage —— 书架管理（上游 ui/book/manage/ 2,931 行）

> 上游路径：`app/src/main/java/io/legado/app/ui/book/manage/`
> 本目录职责：书架批量管理（跨分组多选、移入分组、删除、导出设置、换源入口）。

## 1. 上游结构（逐文件行数）

| 上游文件 | 行数 | 本端对应 | 状态 |
|---|---|---|---|
| `BookshelfManageScreen.kt` | 1,803 | `BookshelfManageScreen.ets` | 已移植主流程（选择栏 + 列表 + 批量条 + 分组/导出弹层） |
| `BookshelfManageScreenViewModel.kt` | 1,128 | `BookshelfManageController.ets`（可支撑部分）+ Screen | 部分：见第 3 节能力表 |

上游两个文件合计 2,931 行。

## 2. 本端文件

| 文件 | 职责 |
|---|---|
| `BookshelfManageModels.ets` | UiState、选择集合运算（全选/反选只作用于可见集合）、排序 |
| `BookshelfManageController.ets` | 载入书籍/分组、选择解析、移入分组、删除、导出设置读写、未移植能力的统一提示 |
| `BookshelfManageScreen.ets` | 页面（列表 + 选择 + 批量操作条 + 两个弹层） |
| `BookshelfManageRouteScreen.ets` | 路由宿主（带初始分组） |

## 3. 能力表（真实状态）

| 上游能力 | 本端 | 依据 |
|---|---|---|
| 跨分组多选（选中集合只按 bookUrl） | ✅ | `selectionOfSelectVisible/InvertVisible` 逐行移植 |
| 分组筛选 / 切换 | ✅ | `BookGroupDao.queryAll` |
| 移入分组 | ✅ | `BookGroupDao.moveBook` 逐本调用 |
| 删除书籍（含章节缓存） | ✅ | `BookRepository.delete` + `BookChapterDao.delByBook` |
| 导出设置（替换净化 / 编码 / 文件名模板 / 并行） | ✅ | `SettingsGateways.bookExport`（与上游同一 Gateway 语义） |
| 排序显示 | ✅ | `BookshelfSettings.bookshelfSort/bookshelfSortOrder` |
| 删除源文件 | ❌ | LocalConfig / SAF 未移植；开关不写入，避免给出假能力 |
| 缓存 / 一键缓存 / 下载状态 | ❌ | CacheBook 服务未移植 |
| 批量换源（选目标书源 → 逐本换源） | ✅ | domain/usecase/ChangeBookSourceUseCase.batchChangeTo（装配见 ui/book/info/ChangeSourcePorts.ets） |
| dispatch（Intent 唯一入口） | ✅ 波 1 | `BookshelfManageController.dispatch`（上游 :231 when 的已承接 14 分支） |
| 组名刷新 refreshGroupName | ✅ 波 1 | `BookGroupRepository.getByID`（上游 :577） |
| 分组/书籍订阅 observeGroups/observeBooks | ⚠️ 波 1 改写 | 一次性读替代 Flow 订阅（见文件头「一次性读改写」节） |
| 预览纯控制 skip/select/update/remove | ✅ 波 1 | 上游 :917/:931/:951/:1017，`batchChangePreviewItems` 不可变更新 |
| 预览跳详情 openBookInfoPreview | ✅ 波 1 | 未入架先落搜索表（上游 :1006 saveSearchBooks）→ OpenBookInfo |
| 变更回传 emitBook(s)Changed | ✅ 波 1 | cacheVersion + NotifyBookChanged；批量回传补 NOTIFY_BOOKS_CHANGED（上游靠 Flow） |
| 章数缓存族 getCacheCount/loadCacheCounts/calculateCacheCount | ✅ 波 2 | BookCacheMaintenance.getCachedFileNames + getChapterCount/getVolumeCount（min(.nb+卷,总章)，上游 :653） |
| 批量/单本清缓存 clearCachesForBooks/clearCacheForBook | ✅ 波 2 | BookCacheCleanupRepository.clear（上游 ClearBookCacheUseCase 网关） |
| 拖拽排序 moveBookOrder | ✅ 波 2 | order 重算（升序 1..n/降序 n..1）+ BookRepository.updateAll（上游 :752） |
| 单本换源 changeBookSource | ✅ 波 2 | ChangeSourceWorkflow.changeTo（上游 :797，与详情页同一实现） |
| 预览执行 migrate/addToShelf（单本+全量） | ✅ 波 2 | loadCandidateChapters + changeTo/insert + insertChapters（上游 :889/:982/:1028/:1069） |
| 下载执行 startDownloadForVisibleBooks/toggleBookDownload/downloadBooks | ✅ 波 3 | model/CacheBook 等价物（书籍级 FIFO + 并发章节 + .nb 落盘）；上游 :663/:677/:776 |
| dispatch 覆盖完整化（StopDownload/DeleteBookDownload/Dismiss×2/SetExport×11） | ✅ 本批（Goal #162） | 上游 when :243-:358 全 39 分支对齐；SetExport* 走既有 saveExportSettings（导出面板 Toggle 改单一入口） |
| 下载状态读面 isBookDownloading 等 4 条 | ✅ 波 3 | CacheBook 内存态 + 1s flush（上游 :400/:406/:410/:571/:616/:623/:482） |
| 下载常驻通知 / 前台 Service / 长时任务 | ⚠️ 波 3 C 类 | 无 Service 形态；应用存活期内前台下载可用，后台/进程被杀恢复未实现（见 PR 未验证项） |
| 导出执行（DocumentViewPicker 保存 + epub 组装） | ✅ issue #155 | service/bookexport/BookExportService：picker 逐本选位 + txt/epub 组装 + fileIo 落盘；C 类偏差（picker 逐本弹窗、epub 手写 2.0 打包、在线书缓存读取缺口）见该文件头 |
| 批量换源候选预览弹层（prepareBatchChange） | ❌ | 用例方法已可用，弹层（上游 ChangeSourceMigrationOptionsSheet + 预览列表）未接 |
| 导出执行（普通/漫画、章节范围） | ❌ | ExportBookService 未移植 |
| 分组内手动排序（MoveBookOrder） | ❌ | `BookRepository` 只有整本 update，缺 order 写回接口，避免写坏排序 |

未移植能力都在界面上保留入口，点击给出「xxx 尚未移植」的明确提示，不静默失败、不伪造数据。

## 4. 与上游的差异

- 上游用 MVI（Intent + UiState + Effect）；本端按仓库现有 ArkUI 页面风格（组件持有状态 + Controller 收逻辑），
  状态字段与上游 UiState 一一对应；
- 上游底部批量条含「缓存」与「换源」两组更多操作，本端保留换源入口，缓存入口并入提示。

## 5. 遗留

- BookRepository 需要补 `updateBookOrder(bookUrls, orders)`（或 order 级 SQL）才能做分组内拖拽排序；
- 导出/cache 两个服务由数据层与 service 波次负责，接线后本页把 `controller.unavailable()` 换成真实调用即可；
- 批量换源已接 `ChangeBookSourceUseCase.batchChangeTo`，但**只接了一条实现**：详情页单本换源仍走产品版
  `ui/book/info/ChangeSourceUseCase.ets`，两套实现并存是已知债务（上游只有一个 ChangeBookSourceUseCase）；
- 批量换源的「候选预览」（`prepareBatchChange`）未接弹层，当前是「选源 → 直接逐本换」。
