# model-m3-localbook —— model 批 M-3：本地书解析 + 图片提取（5 文件 / 979 行）

来源：任务卡 #664（侦察 #632 `.tmp-work/model-inventory.md` §2.3 / §2.6 / §4 M-3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`
（HapeLee/legado-with-MD3）。产品落点分支 `feat/issue-664-model-m3`；上游路径前缀
`app/src/main/java/io/legado/app/model/`，产品路径前缀 `entry/src/main/ets/model/`。

## 被测面（5 文件 / 979 行）

| 上游文件 | 行 | 产品 `.ets` | 档 | 覆盖要点 |
|---|---:|---|---|---|
| `localBook/BaseLocalBookParse.kt` | 21 | `model/localBook/BaseLocalBookParse.ets` | A | 接口 4 方法形状（反射 vs 源码解析）；`InputStream` → `Uint8Array`/`Promise` 替身 |
| `localBook/UmdFile.kt` | 122 | `model/localBook/UmdFile.ets` | B | upBookInfo（标题/作者/类型/封面/导入异常）、getChapterList、getContent、getImage=null、fastCheck 不重写封面、单例按 bookUrl 切换 |
| `localBook/PdfFile.kt` | 228 | `model/localBook/PdfFile.ets` | B | 分章 ceil(pageCount/10)、页号标签正文、upBookInfo 封面/回填、getImage 页流、content:// 分支、越界/非法页号 |
| `localBook/MobiFile.kt` | 351 | `model/localBook/MobiFile.ets` | B | KF6/KF8 目录（卷/嵌套/`skip:`/`nextUrl` 变量）、正文拼接（title/hidden 去除、recindex 图、filepos 补零）、getImage、upBookInfo metadata/封面/name 回退 |
| `model/ImageProvider.kt` | 257 | `model/ImageProvider.ets` | B | cacheSize 口径、BitmapLruCache 计数/淘汰/扩容、put/get/remove、cacheImage（EPUB/PDF/MOBI/网络四支）、refreshImage（气泡/本地/网络）、getImageSize（bounds/SVG/不支持/气泡）、getImage（空白替换/气泡/缓存命中/解码失败占位/SVG 回退） |

## 场景表（27 场景 / 162 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_base_interface` | 4 | 接口 4 方法名/参数量/返回类型（Kotlin 反射 vs 产品源码解析；非行为证据） |
| `s02_umd_info` | 6 | upBookInfo 写 name/author/kind、intro=null、封面 basename=md5-16、封面字节 |
| `s03_umd_chapters` | 4 | 3 章 title/url/index/bookUrl |
| `s04_umd_content` | 3 | index 0/1/2 正文 |
| `s05_umd_image` | 1 | getImage 恒 null |
| `s06_umd_fastcheck` | 1 | 已有封面文件时构造期 fastCheck 不覆盖 |
| `s07_umd_bad` | 4 | 夹具头非法：intro=书籍导入异常、name 不变、0 章、content=null |
| `s08_pdf_chapters` | 32 | pageCount 0/1/9/10/11/20/1334：章数、首末章、ctx0/ctxLast |
| `s09_pdf_info` | 4 | upBookInfo：name 回填、intro=null、封面 basename、封面落盘非空 |
| `s11_pdf_image` | 4 | 页 2 字节、非法页号/x、越界 9、负页 -1 → null |
| `s12_pdf_content` | 4 | 11 页 2 章：ch0/ch1 页标签、越界章 index=2 → 空串 |
| `s13_pdf_content_scheme` | 2 | content:// 来源：1 章 + 分段_0 |
| `s14_mobi_kf6_chapters` | 6 | 卷首 + toc 嵌套目录 url/vol/nextUrl |
| `s15_mobi_kf6_content` | 5 | 卷首 null、跨节拼接+Go 链接、skip 卷 ""、多节拼接、单节 |
| `s16_mobi_kf8_chapters` | 5 | 卷首 + 卷二 skip + nextUrl |
| `s17_mobi_kf8_content` | 4 | 卷首 null、fid/nextPos 跨节、skip 卷 ""、空 next 段 |
| `s18_mobi_image` | 2 | recindex 资源字节、缺失资源 null |
| `s19_mobi_book_info` | 7 | metadata 书名/作者/简介、封面 compress 字节、title 空回退 originName 去后缀 |
| `s20_mobi_unavailable` | 2 | 无 PFD：intro=书籍导入异常、name 不变 |
| `s21_cache_size` | 7 | bitmapCacheSize 50/1/2047/0/2048/-1/100 → in 1..<2048 × M，否则 50M |
| `s22_lru` | 12 | 40M+20M 触发放大（lruSize + byteCount*1.3）、计数、remove、evictAll |
| `s23_recycled` | 8 | put 替换、remove、recycled get 清缓存 |
| `s24_cache_image` | 6 | EPUB 分支写盘/第二次存在/isImageExist；TXT 网络分支 saveImage 调用 |
| `s25_refresh_image` | 8 | 气泡前缀清缓存、本地格式删除重取、网络 refreshImageCopies 清缓存 |
| `s26_get_image_size` | 5 | decode bounds、SVG getSize、不支持→错误图尺寸+putDebug、气泡 getSize |
| `s27_get_image` | 15 | 空白 src 替换规则+toast、气泡渲染与缓存、解码成功缓存、失败占位缓存、SVG 回退、气泡失败→错误图、isErrorBitmap |
| `s28_clear` | 1 | clear 后 cache.size()=0 |

## 期望数字（本分支实测）

- `apk2hap gen-golden`：exit 0、`runs=2`、`stable=true`；golden sha256 `6b03ac6f123c3a6210f02a0c8a879a2623c1a70f899d41ba896a90f7005559c0`。
- `apk2hap verify-fidelity`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=162/totalItems=162`、`sameScenarios=27/27`。
- `apk2hap case --case cases/model-m3-localbook --refs refs`：prepare / replay / fidelity 三 stage PASS、fail 0 / skip 0。

## 归位 / 删除清单（§5.1 替换即删除）

- 新增 canonical：`model/localBook/BaseLocalBookParse.ets`、`UmdFile.ets`、`PdfFile.ets`、`MobiFile.ets`、`model/ImageProvider.ets`。
- 旧实现删除（同 PR，逻辑全部移入 model）：
  - `service/PdfBookParser.ets`：13,331 B 实现 → 54 行薄适配器（`BookParser` 契约 + 既有静态面全部委托 `PdfFile`）。
  - `lib/umd/UmdBookParser.ets`：8,227 B 实现 → 42 行薄适配器（`BookParser` 契约委托 `UmdFile`）。
  - `model/localBook/LocalBook.ets`：补 `getBookInputStream` / `getBookPFD` / `getCoverPath` / `setCacheRoot`（上游 LocalBook.kt / BookHelp 的平台口收口，原分散在 PdfBookParser/UmdBookParser 的 cacheRoot 注入与封面拼装并入）。
  - `model/localBook/LocalBookSemanticHtml.ets`：补 `sanitizeImage`（上游 kt:125-138，MobiFile 正文图片净化依赖）。

## 平台替身登记（B 档，四档口径）

| 替身 | 可证范围 | 失效范围 |
|---|---|---|
| `InputStream` → `Uint8Array` / `Promise<Uint8Array | null>`（BaseLocalBookParse.getImage） | 取图字节内容、null 语义；PDF 页 JPEG 与 MOBI 资源字节逐字节回放 | Android 流式/随机读与描述符生命周期 |
| `PdfRenderer`/`ParcelFileDescriptor` → `@kit.PDFKit` via `service/PdfPageCount.ets` | 分章/正文/页数/页字节/封面的产品侧调用链（golden 用注入页数/字节对拍） | 平台真页数/渲染/加密 PDF（loadDocument 非 PARSE_SUCCESS → -1）；`pdfRenderer == null` 分支在完整上游里不可达（open 返回 null 时上游 getter 自递归），golden 未覆盖，见「未覆盖面」 |
| `BitmapFactory.decodeByteArray` + `Bitmap.compress(JPEG,90)` → `@kit.ImageKit`（MobiFile 封面） | 封面解码→JPEG90→落盘的端到端调用与失败分支（golden 桩输出 `IMG|8x8|JPEG|90`） | Android Bitmap 像素语义与真实编解码质量 |
| `android.graphics.Bitmap`/`Size`/`LruCache` → `ImageProvider.ets` 内置 `Bitmap`/`Size`/`BitmapLruCache` | LRU 记账/淘汰/扩容、缓存命中/回收位、错误图占位、尺寸回退（golden 与产品重放同口径） | Android 位图内存回收（`recycle`）与像素解码；`LruCache.snapshot()` 全量 Map 只提供 keys 语义 |
| `ParagraphBubbleRenderer` → `ParagraphBubblePort`（M-5 未落，注入接口） | 气泡分支读写/缓存键/渲染失败回退错误图 | M-5 落地前无产品实现；端口未注入时 `ImageProvider.install` 缺省即抛错（fail-closed） |
| `BookHelp.getImage/isImageExist/saveImage/refreshImageCopies/refreshImageCopies` + `File` 操作 + `EpubFile.getImage` → `ImageFilePort` | 文件存在/删除/写盘、refresh 三条分支、EPUB 图片字节 | 真实缓存目录布局、网络下载、EPUB 图片提取实现（EpubFile.ets 既有部分未含 getImage） |
| `DownloadCacheSettingsGateway`/`OtherSettingsGateway` → `ImageSettingsPort` | bitmapCacheSize（1..<2048 规则）与 replaceEnableDefault 两读口 | Koin 装配与设置持久化 |
| `me.ag2s.umdlib` → `lib/umd/UmdStore`（UmdReader 夹具文本格式） | UmdFile 自身的缓存/元数据/目录/正文/封面逻辑 | 真实 UMD 二进制解析（UmdStore 已由 `cases/umd-reader` 覆盖，本 case 不重复） |
| `lib/mobi` 读方向模型（KF6Book/KF8Book/MobiBook/MobiReader/TOC）→ case stub 夹具；org.jsoup → 极简 DOM 桩 | MobiFile 的目录/正文/图片/元信息/封面编排逻辑 | 真实 MOBI 字节解析（lib/mobi 由 `cases/mobi-b5/b6` 覆盖）；jsoup 完整 HTML5 树构建/CSS 选择器 |

## 证据边界（必读）

- golden 由 pin commit 的 5 个上游 Kotlin 文件 + case 自带 32 个边界 stub 经 kotlinc 编译执行产出；**golden 基于这些 stub，不等于与原 Android 实现等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（prepare 只改扩展名与 import 到 `__replay__/stubs.ts`，Node `--experimental-strip-types`）；证明 ETS 语义与本案 stub 语义一致，**不是 ArkTS 运行时等价**（ArkTS 编译由 Lead 统一验证）。
- 产品侧与 Kotlin 桩一一对齐的夹具语义（如 PDF 页数/页字节、UmdReader 文本格式、Mobi 夹具、ImageProvider 端口）只证明产品文件在这组桩上的行为；平台 API 的真实行为仍是设备面。

## 未覆盖面 / 缺口（不宣称有 golden 覆盖）

1. **PdfFile**：`pdfRenderer == null` 的 `书籍导入异常` 分支在完整上游里不可达（`readPdf` 返回 getter，open 失败时 getter 自递归）——golden 未覆盖；既有 `cases/pdf-book-parser` 用注入 renderer 覆盖了该分支的切片数据面。跨页渲染尺寸（`SystemUtils.screenWidthPx × page.height / page.width`）在 golden 中由桩固定 300×600，产品 `@kit.PDFKit` 实际尺寸不证；加密/损坏 PDF（-1）路径由产品实现保留，golden 未覆盖（`pdf-book-parser`/`pdf-pixel-chain` 覆盖）。
2. **MobiFile 的 presentation 面**：上游 `getPresentation` / `presentationHtml`（CSS 内联 `LocalBookSemanticHtml.inlineDocumentCssSemantics` + `ReaderLocalPresentationResolver`）依赖未移植面，本批不转；普通 `getContent` 链路完整转写并覆盖。`lib/mobi` 真实解析不在本 case（见 mobi-b5/b6）。
3. **ImageProvider**：段评气泡依赖 `ParagraphBubbleRenderer`（M-5 未落，端口占位）；`AppCompat`/`R.drawable.image_loading_error` 真实资源、concurrent coroutine 调度（改为 async/Promise）、真实 `LruCache` 线程安全不覆盖。产品侧端口需后续接线卡通过 `ImageProvider.install` 注入（本批无产品消费者）。
4. **BaseLocalBookParse**：纯接口，golden 仅做方法形状（反射 vs 源码解析），无行为面。
5. **UmdFile**：`umdBook` 懒 getter 的「解析失败后重试」语义在 golden 中只走了 null 分支一次；`LocalBook.getBookInputStream` 抛错（文件缺失）路径按产品口径捕获为 null，不覆盖上游向上抛的异常面。

## 转写面（重要）

- `BaseLocalBookParse`：`ArrayList<BookChapter>` → `BookChapter[]`；`InputStream?` → `Promise<Uint8Array | null>`（平台取图异步）。
- `UmdFile`：companion object → static 方法 + static `uFile`；`UmdReader` → 本地 lib/umd/UmdStore；封面落点 `LocalBook.getCoverPath` = `cacheRoot/covers/<md5-16>.jpg`（与 EPUB/PDF 同处）；`DebugLog.d` 调试日志不搬；`readUmd` 捕获异常记 warn 返回 null（落入上游既有 `umdBook == null` 分支）。
- `PdfFile`：companion → static；`PdfRenderer`/`ParcelFileDescriptor` → `PdfPageCount`（页数/页字节）；封面/`pdfRenderer == null` 分支见缺口；`upBookCover` 在鸿蒙侧异步（构造期 Promise/`upBookInfo` fire-and-forget，形态差异延续 #388 登记）。
- `MobiFile`：companion → static；`ParcelFileDescriptor` → `LocalBook.getBookPFD` 路径；`BookHelp.getBookPFD` → `LocalBook.getBookPFD`；`BitmapFactory`/`Bitmap.compress` → `@kit.ImageKit`（`encodeCoverJpeg`）；jsoup 类式 API → `lib/jsoup/Dom` 函数式 DOM（`parseHtml/selectInDocument/outerHtmlOf/textOf/attrOf` + 本地 `removeNodes/removeAttrOf/setAttrOf` 等价改写）；`LocalBookSemanticHtml.sanitizeImage` 补入既有文件；presentation 面不转。
- `ImageProvider`：object → `ImageProvider` static；嵌套 `BitmapLruCache` → 顶层 `BitmapLruCache`（访问序 Map + 计数）；`Bitmap`/`Size` 为类内数据面替身；Koin/appCtx/BookHelp/coroutines 全部收进 4 个端口接口（`ImageBitmapPort`/`ParagraphBubblePort`/`ImageFilePort`/`ImageSettingsPort`），`install(...)` 注入；`withContext(IO)` → async/Promise；`File` → string 路径。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
node cases/model-m3-localbook/src/prepare.mjs --refs refs
"$APK2HAP_BIN" gen-golden --lang jvm --src refs/model-m3-localbook/closure \
  --main refs/model-m3-localbook/closure/Main.kt --out out/case/model-m3-localbook/golden --json
node --experimental-strip-types cases/model-m3-localbook/src/scenarios.ts > out/case/model-m3-localbook/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/model-m3-localbook/golden.json \
  --actual out/case/model-m3-localbook/actual.json --json
"$APK2HAP_BIN" case --case cases/model-m3-localbook --refs refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/model-m3-localbook/golden.json` | `6b03ac6f123c3a6210f02a0c8a879a2623c1a70f899d41ba896a90f7005559c0` |
