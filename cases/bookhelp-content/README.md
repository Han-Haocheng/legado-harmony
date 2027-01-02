# bookhelp-content（逻辑层 1:1 · 卡 B / #775：BookHelp 内容/图片缓存批 + BookContent 落库接线）

来源：任务卡 #775（父分析 #772，`.tmp-work/refs/cachebook-wire/plan.md` 卡 B）；上游 pin
`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）；产品分支
`feat/issue-775-bookhelp-content`。上游路径前缀 `app/src/main/java/io/legado/app/`，产品路径前缀
`entry/src/main/ets/`。

## 被测面（上游 BookHelp.kt 内容/图片缓存块 :229-985）

| 上游（BookHelp.kt） | 行 | 产品 `.ets` | 行为 |
|---|---:|---|---|
| `saveContent` / `saveText` | 229-279 | `help/book/BookHelp.ets` | 落 .nb、语义缓存失效、在线 txt 按可读字数回写 wordCount、saveContent 事件 |
| `saveToLocalTxt` | 287-350 | 同上 | 本地 TXT 源文件原位替换、尾部换行保留、后续章节偏移平移、DAO update/updateOffsets |
| `flowImages` / `countImagesInContent` / `hasExplicitImageContent` | 352-381 | 同上 | imgPattern 抽图（相对 URL 绝对化）、计数、显式下载覆盖判定 |
| `saveImages` / `saveImage` / `saveImageFile` / `imageInputStream` | 383-495, 532-542 | 同上 | 并发参数、进度回调、失败数、data: 本地解码、imageFiles 有效复用、显式下载索引、解码/跳过解码、在线 + WiFi 限制 |
| `isChapterImageCacheComplete` ×2 | 608-621 | 同上 + `help/book/ChapterImageCache.ets` | 纯函数矩阵 + (book, chapter, failures) 组合 |
| 路径 helpers（getChapterContentDir / getChapterContentFile / legacy / cached / getImage ×2 / chapterImageFile / getImageFile / bookImageDir / chapterImageDir ×2 / writeImage ×2 / isImageExist ×2 / getImageSuffix） | 624-712 | 同上 | 新老布局、章节子目录图片定位、locatedChapterImages 缓存、后缀合法性 |
| `getChapterFiles` / `countCachedChapters` / `isChapterCacheComplete` / `hasContent` / `hasImageFilesCached` / `hasImageContent` / `forEachImageSrc` ×2 / `consumeImageSrcMatches` / `trimImageScanBuffer` / `checkImage` | 751-901 | 同上 + `help/book/BookImageFileStore.ets` | 文件清点、章数统计、存在/位图校验、8KB 流式扫图、SVG/BMP 宽高判定 |
| `getContent` / `getCachedContentLength` / `getCachedContentInfo` / `CachedContentInfo` / `delContent` | 904-985 | 同上 + `model/localBook/LocalBook.ets` | 空缓存自愈、本地 TXT/EPUB 分支（EPUB 落缓存不通知）、1024 前缀、删新/旧正文与空章节目录 |
| `HtmlFormatter.countReadableTextLength` | 233-244 | `utils/HtmlFormatter.ets` | 去媒体块/未闭合 svg/空媒体标签/Markdown/XML 声明/data URI 后按纯文本计字（6 正则逐字） |
| `UrlUtil.getSuffix` | 155-173 | `utils/UrlUtil.ets` | `getImageSuffix` 的 canonical 依赖 |
| 依赖补齐（接口面） | — | `model/webBook/BookContent.ets`、`data/dao/BookChapterDao.ets` + `data/BookChapterDaoImpl.ets`、`help/book/ContentProcessor.ets`、`model/localBook/LocalBook.ets`、`service/EpubBookParser.ets`、`data/repository/BookContentProcessRepositoryImpl.ets` | nextChapterUrl 注入式 DAO 查询 + saveContent 接线；BookChapterDao.update/updateOffsets；语义缓存修订号；LocalBook.getContent；EPUB 同步取章 |

## 场景 / 项（17 场景 / 64 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_save_content_basic` | 5 | 路径 `book_cache/<书>/<章>/<章>.nb`、写盘读回一致、wordCount 回写、偏移 0、语义失效 1 次、saveContent 事件 1 次 |
| `s02_save_text_empty_noop` | 3 | 空串不落盘/不更新/不失效但仍发 saveContent 事件；空白串照常落盘并失效 |
| `s03_save_text_notify_false_and_toc_off` | 3 | notifyContentChange=false 不失效；tocCountWords=false 不回写；image 书不回写 |
| `s04_readable_text_length_matrix` | 1 | 13 组正文（普通/实体/data URI 图/SVG/未闭合 SVG/script/Markdown/XML 声明/数字实体/全角空白/标签/10005/12500）→ wordCount：`1万字`/`1.2万字` 等 |
| `s05_path_helpers` | 6 | 新布局正文/后缀文件路径；8 组 getImageSuffix；writeImage；writeImage(章)；当前章图/历史布局/回退路径 |
| `s06_has_content_variants` | 4 | 在线空书 7 态 false/null；本地 TXT hasContent/complete 为真且 chapterFiles 空；卷章 hasContent 恒真；saveText 后 hasContent/getContent |
| `s07_get_content_cache_and_del` | 5 | 空缓存读出即删并回落 null；1500 字缓存 len/prefixLen=1024/getContent；delContent 删文件+空目录+失效；目录非空不误删；历史文件可读可删 |
| `s08_get_content_local_and_epub` | 4 | 本地 TXT 走 LocalBook 且不落缓存；本地 EPUB 落缓存且 inval/updates 为 0；LocalBook 返回 null；脏空缓存删除后回落本地源 |
| `s09_flow_and_count_images` | 2 | 4 个 img（含空 src/相对路径/data:）→ flow 3 条（相对 URL 绝对化、data: 原样），count=3 |
| `s10_has_image_content_and_files_cached` | 7 | 无内容/仅正文/缺一图均 false；BMP+SVG 全有效 true；损坏图 filesCached=true 但 imageContent=false；viewBox SVG true；本地书 complete=hasContent |
| `s11_save_images_data_uri_and_reuse` | 3 | 3 data URI（BMP 有效/BAD/有效 SVG）→ failures=1、进度 0/3..3/3、落盘 true,false,true、网络请求 0；二次复用仍 failures=1 且不重取；explicitDownload=true → 落盘+index+hasExplicitImageContent=true、index 去注释后 `chapter.0.<md5>=explicit|version=1` |
| `s12_save_image_http_decode_matrix` | 5 | 解码路径（decode 输出 BMP:7x7）+ fetches=2；复用不重取；skipDecode 写原始字节；decode null 失败不落盘；解码出坏图写入失败不落盘（fetches 2→5、onDownload 0→3） |
| `s13_save_image_online_only_wifi` | 5 | 无 WiFi 非 data 失败（onDownload=1/fetch=0）；有 WiFi 成功且 .online 标记；data URI 无视 WiFi；在线复用不走网络；非在线复用清 .online |
| `s14_is_chapter_image_cache_complete` | 2 | 纯函数 (0,true)=true 等 4 组；章节组合：有效=true/failures=1 false/无内容 false |
| `s15_get_chapter_files_and_count_cached` | 3 | getChapterFiles 并集（含子目录文件与 `images` 目录名，排序）；本地 TXT 空；countCachedChapters=2（卷 + 有正文） |
| `s16_legacy_and_located_image` | 3 | getImage(book,src) 无图回落历史布局；章节子目录存在时定位并命中缓存；仅历史布局时 getImage(chapter) 回退历史 + 两个 isImageExist |
| `s17_save_to_local_txt` | 3 | 中文前后文替换：文件内容、diff=10、end=32、offsets=BOOK#1#10、update=1、.nb 落盘；尾换行 gap 保留（diff=1）；start/end=null 不改源但写 .nb |

## 期望读数（本分支实测，2027-01-03）

- `apk2hap gen-golden`：exit 0、`runs=2`、`stable=true`；golden sha256 `42a12e5d4ac6889209c449ce0fb96ac7240160bf57b8c3c2912399924213045f`（17 场景 / 64 项）。
- `apk2hap verify-fidelity`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=64/totalItems=64`、`sameScenarios=17/17`。
- `apk2hap case --case cases/bookhelp-content --json`：prepare / replay / fidelity 三 stage PASS（fail 0 / skip 0）。
- 产品依赖钉：`src/prepare.mjs` 21 条（含本批修改的 BookHelp.ets / HtmlFormatter.ets）；pin-drift `--changed` PASS。

## 平台替身与证据边界（四档登记见 `docs/known-deviations.md`「卡 B：BookHelp 内容/图片缓存批 四档登记」）

**golden 侧（Kotlin，pin 抽取 + manual-extractions.json 注入）**

- 闭包干净：`BookHelp.kt` 只含逐字抽取片段（行区间 75-83,88,90,229-274,287-350,352-380,382-495,532-542,608-621,624-712,751-985）与裁剪后的 import；`HtmlFormatter.kt` 只含 19-36 与 233-244；`UrlUtil.kt` 只含 155-173；另 3 个上游真身文件。
- 边界 stub（27 个文件，全部只经 `manual-extractions.json`）：appDb.bookChapterDao（update/updateOffsets 记录 + getChapterList 夹具）、ContentProcessor.invalidateSemanticContent（仅记录调用；修订号表不在此 case）、LocalBook.getContent（夹具）、AnalyzeUrl（data: 本地解码 / http 走 fixtures 注册表并计 fetch）、ImageUtils（skipDecode/decode 夹具）、BookImageFileStore 真身 + kotlinx.coroutines 同步桩（Mutex 直通、Flow 顺序、runBlocking 驱动）、Android BitmapFactory（`BMP:<w>x<h>` 文本前缀判定）/ SvgUtils（width/height/viewBox 解析）/ ParcelFileDescriptor + Os（RandomAccessFile 承载）/ LruCache、Jsoup.parse(...).text()（去注释/script/style、剥标签、常见实体解码、空白折叠）、StringUtils.wordCountFormat（DecimalFormat "#.#"）、MD5Utils（MessageDigest）、NetworkUtils.getAbsoluteURL（上游同实现）、FileUtils 路径面、Book/BookChapter/BookSource 与 BookExtensions/BookType 最小实体面、AppLog/EventBus、Koin 两个设置 gateway、GlobalContext。
- **golden 基于 stub，不等于真实 Android 运行时等价。**

**重放侧（产品 `.ets` → `.ts`）**

- 真实产品真身（21 个，全部 sha 钉）：BookHelp.ets、BookImageFileStore.ets、ChapterImageCache.ets、AppPattern.ets、HtmlFormatter.ets、TextProjectionExtensions.ets、HtmlEntities.ets、TextProjection.ets、HtmlFormatterDependencies.ets、StringExtensions.ets、KtText.ets、Charsets.ets、EncoderUtils.ets、StringUtils.ets、Zlib.ets、MD5Utils.ets、UrlUtil.ets、CustomUrl.ets、FileUtils.ets、NetworkUtils.ets、AppLog.ets。
- 同形边界替身（`replay-stubs/`）：Book/BookChapter/BookSource 最小实体、BookExtensions 四个判定、ContentProcessor（记录调用）、LocalBook（夹具）、AnalyzeUrl（fixtures + 计 fetch）、ImageUtils（夹具）、StrResponse 类型占位；`@kit.*` 垫片：CoreFileKit→node:fs 同步面、NetworkKit→wifi 开关、ImageKit→`BMP:<w>x<h>` 判定、PerformanceAnalysisKit→空 hilog、ArkTS→Node TextDecoder。
- 重放只证**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

**未验证 / 不承诺**

- 真 RDB 的 BookChapterDao.update/updateOffsets 落库行与 SQL 口径（由 DAO case 承担）；本 case 只断言调用参数与顺序。
- ContentProcessor 语义修订号推进/合并（本 case 只记录 invalidate 调用次数与键）；真实 UI 读取修订号未覆盖。
- TextFile.clear()：上游 saveText 在 saveToLocalTxt 后调用；产品无 TextFile 静态缓存（TxtFileAdapter 持单实例），本批按平台差异不调用，行内不断言该项（登记见 known-deviations）。
- 本地 TXT 非 UTF-8 编码写回：产品显式抛错（CharsetCodec 无 GBK 编码器），本 case 只覆盖 UTF-8。
- 真实 BitmapFactory/ImageKit 解码、SVG 真实解析、真实网络/AnalyzeUrl 响应、并发线程交错（桩为顺序执行）、Android 文件系统错误码。
- BookContent 的 nextChapterUrl DAO 注入（`setChapterLookup`）与 BookHelp.cachePath/sinks 在 `di/AppModule` 的组合根接线：按 issue 范围留待卡 C，本 case 只证 BookContent 接线点与 BookHelp 注入面存在且行为可测。

## 转写面（重要）

- `BookHelp.kt` 全文 1147 行：本批覆盖 :229-985 内容/图片缓存块（上表）；批次 1（:1011-1145）此前已落。
- **本批未转写、也不声称有 golden 覆盖**的上游方法：`clearCache` / `updateCacheFolder`（产品保留 sink 注入，批 1 已接）、`clearInvalidCache` / `clearComicCache` / `clearChapterImageCache`、`saveChapterTitle`、`refreshImageCopies` / `acquireReadingImage` / `openCachedImage` / `pinImageFile`、`getEpubFile` / `getBookPFD`、`setRemoveSameTitle` / `removeSameTitle`。
- `HtmlFormatter.kt` 其余函数与 `UrlUtil.kt` 其余方法未入闭包（产品侧既有真身由各自 case/后续批覆盖）。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/bookhelp-content --refs .tmp-work/refs --json --timeout 240000
node scripts/gate-harmony-slice.mjs --case bookhelp-content --no-cache --json

# 单步（仓根执行；上游工作副本 /mnt/d/Project/legado-with-MD3 且 pin 可读）
node cases/bookhelp-content/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/bookhelp-content/src/scenarios.ts
apk2hap verify-fidelity --golden cases/bookhelp-content/golden.json --actual out/case/bookhelp-content/actual.json --json

# golden 重生成（闭包 → .src-manual → 编译两次 → golden.json）
apk2hap gen-golden --lang jvm --src .tmp-work/refs/bookhelp-content/closure \
  --main .tmp-work/refs/bookhelp-content/closure/Main.kt \
  --manual-extractions cases/bookhelp-content/manual-extractions.json \
  --out out/case/bookhelp-content/golden-out --logs out/logs/case-bookhelp-content-gen --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `case.json` | `5b8a66d9a3daae5a2924167d2bb609af21e3329d3d85ac308c12c7bca1df568d` |
| `golden.json` | `42a12e5d4ac6889209c449ce0fb96ac7240160bf57b8c3c2912399924213045f` |
| `actual.json` | `d1fa6048fe8431a5b15e6277092b7607fb0f665fed0e425c0b6cbe1d0a9eaa11` |
| `src/prepare.mjs` | `d03533ee40edb23f2ca237cd76e3beeb257c8e3a154f673537d13f177cacb359` |
| `src/scenarios.ts` | `ab0bed1aaa0fe54a30350477021b5414d0308f1b58e82fe5fbf559b9c17f6603` |
| `harness/Main.kt` | `3d427332350b43fad5421ed2be25d5ae6649a9ef87e8786324f2c8e045dd34a4` |
| `manual-extractions.json` | `57cce8fe00ca4b79ab7e43dc19924d4416fe8b2dd546791fab4dcbdb4cb98bcf` |
