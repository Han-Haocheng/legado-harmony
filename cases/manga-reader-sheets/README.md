# manga-reader-sheets —— 漫画换源 / 缓存两个 sheet（控制层，issue #353 PR2）

被测链路（顶栏两个入口到可断言副作用）：

```text
ui/book/manga/MangaReaderView.ets（顶栏「换源」「缓存」两个入口）
  -> MangaReaderModel.openSourceActions / openCacheActions   （上游 MangaReaderIntent.OpenSourceActions / OpenCacheActions）
    -> MangaSourceActionsView.ets（上游 MangaReaderSheets.kt:69 MangaReaderSourceActionsSheet）
         换源：ChangeSourceUseCase.findCandidate -> AppModule.mangaReaderActionRepository.changeSource
               （删旧书 / 插新书 / 插章节目录 / 广播 SourceChangedEvent）
    -> MangaCacheActionsView.ets（上游 MangaReaderSheets.kt:315 MangaReaderCacheActionsSheet）
         缓存：MangaCacheRangePolicy.mangaCacheRangeOf -> AppModule.cacheBookDownload.startByRange
               （CacheBookDownloadRepository 造 Range 请求 -> start -> CacheBook.startAll）
```

上游对照（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，本机工作副本 /mnt/d/Project/legado-with-MD3）：

- ui/book/manga/MangaReaderSheets.kt:69 —— MangaReaderSourceActionsSheet：动作集是自定义按钮 / 换源 / 刷新章节 / 登录 / 付费 / 编辑源 / 禁用源，本卡只做「换源 + 刷新章节」，其余四项出界另卡；
- ui/book/manga/MangaReaderSheets.kt:315 —— MangaReaderCacheActionsSheet：CURRENT / FOLLOWING / ALL 三个动作方块；
- ui/book/manga/MangaReaderViewModel.kt:1078-1107 —— cacheChapters(selection)：chapterCount 守卫 + FOLLOWING 末章提示「没有下一章」后 return，再按 selection 入队当前章 / 后续区间 / 全部区间；
- data/repository/manga/MangaReaderActionRepository.kt —— suspend fun changeSource(currentBookUrl, book, toc)；
- data/repository/CacheBookDownloadRepository.kt —— start(bookUrl, startIndex, endIndex) 造 Range 请求并入队。

## 本 case 的证据边界

断言的是**接线事实与区间纯函数的取值**：入口是否走模型 Intent、换源是否真的走到落库（删旧书 / 插新书 / 插目录 / 广播）、
缓存是否真的造出入队请求、区间算法在三档与三条守卫上的取值。这些都是**源级可复算读数 + Node 重放读数**。

它**不证明**与原 Android 实现的运行时等价：真机上的书源搜索往返、数据库最终状态、下载队列推进、失败弹层表现都不在证据范围内
（那是设备点检面）。本 case 不产 golden、不声明 fidelity，控制层口径见 AGENTS.md §2。
重放读的是把 .ets 原样落成 .ts 后的 Node 语义，不等于 ArkTS 运行时语义（PIPELINE 硬性规则 8）。

## 复现命令

```bash
node cases/manga-reader-sheets/verify.mjs --stage all --json
node cases/manga-reader-sheets/verify.mjs --stage s4
node scripts/gate-harmony-slice.mjs --case manga-reader-sheets --json
```

判据：pass=true 且 totalItems=37（NO_ITEMS 不算通过）；证据落 out/manga-reader-sheets/evidence.json。

## 阶段与判据

| 阶段 | 断言对象 | 判据 |
| --- | --- | --- |
| s1 | 契约枚举 | MangaReaderSheet 六档位且值互不重号：SOURCE_ACTIONS=4、CACHE_ACTIONS=5 |
| s2 | 模型入口 | openSourceActions / openCacheActions 各打开对应档位，openSheet 写 activeSheet |
| s3 | 视图接线 | 两个入口走模型 Intent，两个面板已渲染，书源列表走官方列表行组件，面板回调接进 changeSourceTo / cacheChapters |
| s4 | 换源落库链 | 找书 -> changeSource：删旧书 + 插新书 + 插章节目录 + 广播，且全仓只有一份 changeSource 定义 |
| s5 | 缓存请求链 + 区间重放 | 模型调 startByRange、仓储造 Range 请求并 start -> CacheBook.startAll；区间算法 12 行重放全等 |

## 固定产物（sha256）

| 文件 | sha256 | 作用 |
| --- | --- | --- |
| entry/src/main/ets/ui/book/manga/MangaCacheRangePolicy.ets | `2239b9d226bfc3d42e2c635676d7689e92bf1787b66cad7109137a174f01fecf` | 缓存区间算法唯一实现；verify.mjs 的 s5 复算该哈希，漂移即判红 |

## 未覆盖面（不在本 case）

- 书源登录 WebView、付费链路、编辑源路由、禁用源：上游 SourceActions 的另外四项动作，出界另卡；
- PageActions（存图 / 分享）与 ClickActions（九宫格点击动作）：出界另卡；
- 换源后的下载队列推进、数据库最终行状态、失败弹层：设备点检面。
