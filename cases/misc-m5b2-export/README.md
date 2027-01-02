# misc-m5b2-export —— 其余逻辑根批 M-5b-2：ExportBookService（纯逻辑子集 + 端口注入）

来源：任务卡 #768（父卡 #750）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-768-misc-m5b2`，基线 `origin/main @ eea7a0e`（2027-01-02）。上游源码前缀
`app/src/main/java/io/legado/app/`，产品落点前缀 `entry/src/main/ets/`。

## 被测面与切分决定（纯逻辑子集 + 端口注入）

| 项 | 上游 | 行 | 产品 | 处理 |
|---|---|---:|---|---|
| 1 | `service/ExportBookService.kt` | 1,027 | `service/ExportBookService.ets` | 纯逻辑 1:1 转写 + 端口注入 |
| 2 | `help/book/BookExtensions.kt:635-707` `getExportFileName` 两个重载 | 73 | 同文件导出 `getExportFileName` + `ExportBookService.getEpisodeExportFileName` | 逐字抽取片段入闭包对拍（见下） |
| 3 | `constant/AppPattern.kt` | 76 | `constant/AppPattern.ets`（真身） | imgPattern 复用产品件 |
| 4 | `service/ExportBookService.kt` 的 epublib 写侧 / FileDoc / WebDAV / Glide / BookHelp / ContentProcessor / MixedContentSegments / LocalBook / ReadBook / appDb / TranslationCache / MangaExportGateway / Koin 网关 | 依赖 | `ExportBookPorts`（host/data/settings/translation/content/files/epub/cover/webdav/manga） | 一律端口注入；未注入 fail-closed；不伪造响应、不写假字节 |

**转写面（1:1 纯逻辑，逐行对齐）**：`ExportConfig`/`ContentSource`/`ExportChapter`/`SrcData` 数据形；`onStartCommand`（start 队列入队与重复 bookUrl 防抖、stop 取消通知与 stopSelf、runCatching→toast）；`onDestroy` 清表并逐本通知；`startForegroundNotification`/`upExportNotification`（通知字段与 action）；`export()` 队列主循环（FIFO 取首、进度置 0、移除队列、currentX 四行、书缺失抛 `获取<url>书籍出错`、失败回滚与 finally 清理、继续下一本、队列空「导出完成」+ stopSelf）；`refreshChapterList`（isLocalModified 门 + LocalBook 取目录→删章→插章→book.update→ReadBook 回调，异常吞掉）；`hasAnyTranslatedChapter` 短路；`getAllContents`（useReplace、ContentProcessor.get、头部三行、逐章 notify/progress/append）；`getExportData`（原文/译文取源、isVip=false、内容回退卷章空串/普通降级「null」、`\n\n` 前缀、exportPictureFile 图片 srcList 与 getAbsoluteURL）；`exportTxt`（译文文件名、旧文件删除、createFileIfNotExist、bufferedWriter(charset)、图片写盘路径 `<index>-<md5>.jpg` 子目录 `<name>_<author>/images/<章标题>`、WebDAV）；`exportEpub`（metadata/assets/public sections/cover/setEpubContent 卷嵌套与锁符清理/fixPic 逐行改写与 Lazy 图片/写出）；`setAssetsExternal`（Text 目录排序与 chapter.html/xhtml 模板、html 公共资源 section、其余资源）；`CustomExporter`（parseScope 区间/单值/left>right 报错、paresNumOfEpub、createEpubs 集号文件名与旧文件删除、分片 setEpubContent、save2Drive 回调与进度数学、耗时 AppLog）；`getTranslatedFileName`、`getEpisodeExportFileName`。

**端口注入（不证字节/不证响应）**：epub 写侧只断言端口被调用、参数与顺序正确；txt 写由文件端口承载并对拍上游产出的文件内容与字节数；WebDAV/漫画/封面只断言端口调用参数；文件 IO 走 `ExportFilePort`/`ExportFileDoc`。

**与旧实现关系**：旧 `service/bookexport/BookExportService.ets` 同 PR 改薄适配（保留 `BookExportPlan`、`BookExportService`、`planExport/assembleTxt/assembleEpub/setTempRoot` 公开 API，内部构造 canonical `ExportBookService` 并注入内存文件树/旧式 epub 写出器端口）；本卡不碰 `di/AppModule.ets`、`bridge/**`、`ui/**`；迁移债登记 `docs/facts/no-dup-migration.md` 与 `docs/known-deviations.md`「其余逻辑根批 M-5b-2 四档登记」。

## 场景 / 项（11 场景 / 534 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_queue_txt_basic` | 25 | onCreate 前台通知快照；start 入队→notify/flow；头部与逐章 processor 参数（isVip 置 false、includeTitle/useReplace=true、chineseConvert/reSegment=false）；旧 txt 被删除重写；译文探测两章；导出完成通知 + stopSelf；state.progress 清空、state.msg=export success |
| `s02_multi_book_fifo_and_finish` | 45 | 两本书顺序导出；模板 `{name}\|{author}\|{source}\|{remark}\|{group}\|{unknown}\|tail`（remark=null 回落字面量 remark、unknown 保字面量）；`exportNoChapterName=true`；两轮头部/正文/文件树 |
| `s03_translation_txt` | 43 | `hasAnyTranslatedChapter` 短路（#0 false、#1 true 即停）；原文 txt 与译文件 `<name>.<lang>.txt`；译文 null 章走 `null` 回退；3 章 readTranslation 与第二条导出 |
| `s04_epub_basic` | 48 | epub 内置模板：epub.new/version/metadata（标题/作者/zh/E_DATE/Legado/简介）、glide.load+cover、三内置资产 resource、封面/简介 publicResource+section、卷章嵌套 sectionUnder、章标题锁符 ∈ 两端处理、fixPic 同图重复匹配与相对 ../Images 改写、LazyResource 参数、EpubWriter start/end、译文探测 |
| `s05_epub_assets_external_and_cover_fail` | 46 | 预置 `/export/Asset` 树：Text 排序（cnCompare）、chapter.html 作正文模板、aaa.xhtml/zzz.html 生成公共资源 section、note.txt 与 Covers/c.jpg、root.bin 资源、子目录跳过；Glide 封面抛错 → AppLog 文案「获取书籍封面出错\ncover fail」 |
| `s06_custom_exporter_scope_split` | 107 | scoped epub：parseScope `2-4,6,7,9-7,1`（9-7 报错 `Error expression : 9-7; left > right`）、过滤 <6；paresNum=3；集号文件名 `epubIndex` → 1.epub/2.epub/3.epub；每本 createEpubs 元数据/封面/资产；分片章节切片与进度回调（内存 += 6/5/2、写盘 += 6/3/2/2，progress 逐次读数）；WebDAV 3 次；耗时 AppLog |
| `s07_failure_and_rollback` | 71 | 缺书→`获取missing书籍出错`+AppLog+flow；openOutputStream 失败→msg=open fail；refreshChapterList 成功（localBook.getLastModified/getChapterList+db 删插更新+ReadBook）与失败吞掉仍导出；state.msg 累计与文件树 |
| `s08_filename_matrix` | 31 | getExportFileName 19 组模板（null/空/空白默认、大小写令牌、group 数字、未知 token、嵌套/未闭合/尾括号、空 remark 字面量）；集号文件名 8 组（blank/null 默认、name/author/name+author/epubIndex、throw 回落默认+AppLog、非法字符 normalize） |
| `s09_manga_export` | 20 | 图片书（image\|local 位）跳过 refresh；manga.export 参数（bookUrl/destination/format=cbz/template）；两次 onProgress 回调后 exportProgress/exportMsg 读数与 flow；终态成功 |
| `s10_txt_picture_and_webdav` | 28 | exportPictureFile：原始正文按行抽 imgPattern（同图重复、行索引 0/1、getAbsoluteURL）；getImage 存在/不存在；图片文件 `<index>-<md5>.jpg` 落盘于 `<name>_<author>/images/<章标题>/`；txt 内容；WebDAV 参数 |
| `s11_epub_translated` | 70 | 译文书：原文 epub 后 `hasAnyTranslatedChapter` 命中 #0 短路；译文 epub 文件名 `.zh.epub`；译文分支跳过 fixPic；null 章回退 `null`；metadata/assets/section/write 全套重复一次 |

## 期望数字（2027-01-02 本分支实测）

- `gen-golden`：exit 0、`runs=2`、`stable=true`；golden sha256 `6f097dc951c27aa277f08e581fce87bc8e77a4499436aa5cfac73d080c63f223`（534 项 / 11 场景）。
- `verify-fidelity`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=534/totalItems=534`、`sameScenarios=11/11`。
- `apk2hap case --case cases/misc-m5b2-export --refs .tmp-work/refs --json`：prepare / replay / fidelity 三 stage PASS（counts pass=3 fail=0 skip=0）。

## 同 PR 收口与复用核对（§5.1）

- `node scripts/find-reuse.mjs exportBookService`：命中新登记族 `exportBookService`（canonical `entry/src/main/ets/service/ExportBookService.ets#ExportBookService`，upstream `service/ExportBookService.kt` + `BookExtensions.kt:635-707`）。
- 新增：canonical `service/ExportBookService.ets`；改旧：`service/bookexport/BookExportService.ets` 改薄适配（公开 API 保留，重写为委托 canonical；旧私有 `exportFileName/templateField` 副本删除，文件名统一走 canonical `getExportFileName`；旧 `{group}` 输出字面量改按上游输出数值）。
- 复用（不另写第二份）：`constant/AppPattern.ets`（imgPattern 真身）、`help/config/settings/BookExportSettings`、实体 `Book/BookChapter/ReplaceRule`、`utils/Md5Utils` 等仅作为端口实现侧引用；本卡未改 AppModule/bridge/ui。
- 未碰：`di/AppModule.ets`（三处旧调用点仍引旧类名，接线卡处理）、`bridge/**`、`flutter_module/**`、`.github/**`、别人 case。

## 四档登记（完整表见 `docs/known-deviations.md`「其余逻辑根批 M-5b-2 四档登记」）

| 文件 | 替身 | 可证范围（golden） | 失效范围（未证/不承诺） |
|---|---|---|---|
| `service/ExportBookService.ets` | 平台/依赖端口化（ExportBookPorts）；协程顺序化；`BaseService` 生命周期等价行；AppPattern 复用 | s01–s11 共 534 项：队列/文件名/txt 组装/epub 编排/CustomExporter/失败回滚/进度 | 真实并发；epub 字节；真实 IO/通知/前台/WebDAV/Glide；toPlainText/HtmlFormatter 真实净化；时钟 elapsed 恒 0 |
| `service/bookexport/BookExportService.ets` | 旧 API 薄适配：内存文件树 + 旧式 epub 写出器（zlib）作为端口实现暂留；txt 头保留旧中文标签 | 仅经旧 API 调用路径间接可证（无独立 golden） | epub 仍不含封面/内置 CSS；接线卡改调用点后整文件删除（迁移债） |
| case `cases/misc-m5b2-export` | 见证据边界 | 11 场景 / 534 项 | — |

## 证据边界

- golden 由 pin `2e2c63c3` 的 `service/ExportBookService.kt` 真身 + `constant/AppPattern.kt` 真身 + `help/book/BookExtensions.kt` 逐字抽取的 `getExportFileName` 两个重载（635-707 行，生成 `BookExtensionsExport.kt`，sha256 `17e1cf6eba5425d8b2087cffb0e2d7e3af11e65473b472b73065969119304ff9` 钉住）经 kotlinc 编译执行产出；边界 stub 只在 `manual-extractions.json` + `cases/misc-m5b2-export/stubs/`（54 文件）与 `replay-stubs/`（3 文件）。
- `BookExtensions.kt` 其余 675 行未入闭包（依赖 451 符号的无关面）；`getExportFileName` 之外的文件名逻辑（`tryParesExportFileName` 等）不声称覆盖。
- manual-extractions 含 `System.currentTimeMillis→TestScheduler.currentTime` 与 `ConcurrentHashMap→LinkedHashMap` 机械替换（顺序兼容单线程 Map）。
- **golden 基于 stub，不等于真实 Android 运行时等价；replay 只证本矩阵逐项同值，不是 ArkTS 运行时等价；epub 字节等价未证明（只证端口调用/参数/顺序）。**
- 未入 golden 的面：并行导出线程数（`parallelExportBook` 仅顺序执行）；epub 真实字节与 `LazyResourceProvider` 读图；真实通知/前台服务/WebDAV/漫画导出/Glide；`evalEpisodeExportFileName` 除 stub 规则外的真实 Rhino 求值；`BookExtensions` 的其它扩展；旧适配 `assembleEpub` 端口实现产出的字节。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m5b2-export --refs .tmp-work/refs --json --timeout 240000
node scripts/gate-harmony-slice.mjs --case misc-m5b2-export --no-cache --json

# 单步（在仓根执行；上游工作副本 /mnt/d/Project/legado-with-MD3 且 pin 可读）
node cases/misc-m5b2-export/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m5b2-export/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m5b2-export/golden.json --actual out/case/misc-m5b2-export/actual.json --json

# golden 重生成
node cases/misc-m5b2-export/src/prepare.mjs --refs .tmp-work/refs --closure-only
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m5b2-export/closure --main .tmp-work/refs/misc-m5b2-export/closure/Main.kt --manual-extractions cases/misc-m5b2-export/manual-extractions.json --out .tmp-work/misc-m5b2-export/gen-golden --json
```
