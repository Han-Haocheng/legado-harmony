# manga 阅读/导出 6 件移植台账（2026-11-30）

上游目录：`app/src/main/java/io/legado/app/data/repository/manga/`（6 件 / 1,386 行）。
本端目录：`entry/src/main/ets/data/repository/manga/`。判层按 `docs/arkts-three-layer-spec.md`：**数据面 1:1**，吃像素/Canvas/原生流的算 B 类（只留签名 + 依赖清单）。

| # | 上游文件 | 行 | 判类 | 状态 |
|---|---|---|---|---|
| 1 | `DefaultMangaReaderSession.kt` | 447 | A（协程状态机，无像素） | **已移植**：`DefaultMangaReaderSession.ets`（516 行） |
| 2 | `MangaReaderDataRepository.kt` | 268 | A（网关实现，依赖多） | 未移植，见 §2 |
| 3 | `MangaReaderActionRepository.kt` | 259 | **B（Bitmap + coil3）** | 只留签名，见 §3 |
| 4 | `MangaExportWriter.kt` | 142 | B→方案 B（目录+整目录压缩） | **已移植**：`MangaExportWriter.ets`（155）+ 纯逻辑 `utils/MangaExportNaming.ets`（147），见 §4 |
| 5 | `MangaExportRepository.kt` | 135 | A（文件系统 + 网关） | 未移植，见 §5 |
| 6 | `LocalMangaLoader.kt` | 130 | **C/B（DocumentFile + ArchiveUtils + MD5）** | 只留签名，见 §6 |

## 1. DefaultMangaReaderSession（已移植）

形态映射写在文件头（Channel→串行 Promise 链、StateFlow→快照、SharedFlow→容量 16 的事件数组、Job 取消→代际计数、delay→定时器）。
端口 `domain/gateway/MangaReaderSession.ets` 只有 4 个成员，本端 `implements` 通过。
已知行为差异 2 条（都写在文件头，不是遗漏）：`observeBookPresentation` 上游是持续 Flow、本端网关只有快照所以只投递一次；`events()` 是拉取不是订阅。
TODO 2 条：`R.string.manga_reader_action_failed` 无资源表（先内联中文串）；presentation 订阅待网关补监听接口。

## 2. MangaReaderDataRepository（A，待移植，依赖最重）

它**就是** `MangaReaderDataGateway` 的实现（11 个方法全在这里），产品侧目前 `grep 'implements MangaReaderDataGateway'` = 0 命中。

依赖清单（缺一件就不能整体编过）：

- `data/AppDatabase` + `BookDao` + `ReadRecordSession` + `ReadRecordRepository`（本端已有 `ReadRecordRepositoryImpl`）
- `domain/usecase/GetReadingProgressUseCase`、`UploadReadingProgressUseCase`（需确认本端是否已有同名实现）
- `domain/gateway/BackupSettingsGateway`、`BookCacheDownloadGateway`
- `help/book/BookHelp`、`isLocal`、`isLocalModified`、`readSimulating`
- `exception/NoStackTraceException`、`constant/BookType`、`R`（字符串）

私有成员：`findNewerProgress(book)`、`syncOrUpload(book)`、`compareProgress(a,b)`、`Book.toProgressState()`、`localBookExists(book)`。
建议顺序：先补 4 个 usecase/gateway 的空实现（或确认已存在），再整体移植；**不要**先写一半方法让类处于半实现状态（`implements` 会直接报缺方法）。

## 3. MangaReaderActionRepository（B：Bitmap + coil3）

依赖：`android.graphics.Bitmap`、`coil3.ImageLoader/ImageRequest/allowHardware/toBitmap`、`help/coil/CoverExtras`、`EventBus`。
核心是**图片解码 + 横向拼接 + 落盘**，属显示侧/渲染核心，按三层划分不 1:1，走鸿蒙侧重设计（`@ohos.multimedia.image` + `drawing`）。

签名清单（17 个成员，供重设计时对齐功能点）：

```text
class MangaReaderActionRepository(
  getBook(bookUrl: String): Book?
  refreshSource(sourceOrigin: String?)
  getSourceCustomButtonPayload(...)
  disableSource(sourceOrigin: String?)
  changeSource(currentBookUrl: String, book: Book, toc: List<BookChapter>)
  removeTemporaryBook(bookUrl: String)
  addCurrentBookToShelf(bookUrl: String)
  addToShelf(book: Book, toc: List<BookChapter>)
  persistOnShelf(book, toc)            // private
  updateReadConfig(bookUrl: String, update: ReadConfig.() -> Unit)
  invalidateChapter(bookUrl: String, chapterIndex: Int)
  saveImage(...)
  prepareImageFile(...)
  saveImages(urls, bookUrl, sourceOrigin): Boolean
  setBookCover(bookUrl: String, imageUrl: String)
  loadBitmap(url, bookUrl, sourceOrigin): Bitmap      // private
  combineHorizontally(bitmaps: List<Bitmap>): Bitmap  // private
  payCurrentChapter(...)
```

## 4. MangaExportWriter（已按方案 B 移植，2026-11-30 裁定）

**裁定**：不自研 zip entry 流写入（要自己管中央目录/CRC32/压缩方法，几百行且易错）；改为**先落真实文件树，再 `@ohos.zlib` 整目录压缩**。消费者只解压，不依赖 entry 顺序。

拆成两个文件：

| 文件 | 行 | 内容 | 判类 |
|---|---|---|---|
| `utils/MangaExportNaming.ets` | 147 | `safeName` / `uniqueName` / `imageExtension` 魔数表 / 补齐宽度 / 条目路径拼接 | **数据面 1:1**（可单独做 golden） |
| `data/repository/manga/MangaExportWriter.ets` | 155 | `prepare` / `writeFolder` / `writeCbz`（方案 B） | C 类偏差，文件头写死「可证范围」 |

C 类偏差登记（文件头同款）：

- **可证**：解压后条目名与字节内容一致（路径由 1:1 的 `entryPath` 生成；字节是 `copyFile` 直拷，不解码）。
- **不可证**：zip 内 entry 排列顺序、压缩方法与参数（上游 ZipOutputStream 逐 entry + Deflater 默认，本端 zlib 默认）。
- **待实测**：zlib 对目录打包时是否包含顶层目录名、空目录是否保留 → 已留 TODO，接入时把结论补回文件头表格。
- **硬要求已落实**：`writeCbz` 的临时目录在 `finally` 里递归删除，成功/失败/抛错三路径都删。

原 B 类签名清单保留在上一版 §4（已由本次实现取代），此节为当前状态。

依赖：`java.util.zip.ZipOutputStream/ZipEntry/Deflater`、`java.io.InputStream/OutputStream`。
鸿蒙 `@ohos.zlib` 只提供「整文件/整目录压缩解压」，**没有**「往任意 OutputStream 里逐个 entry 写」的能力，所以这不是替换 API 能解决的，属 B 类。

签名清单（8 个成员）：

```text
class MangaExportWriter(
  prepare(pages: List<MangaExportPage>): List<PreparedMangaExportPage>
  writeFolder(...)
  writeCbz(...)
  copyPage(...)        // private
  copy(input, output)  // private
  imageExtension(input: InputStream): String   // private（按魔数判 png/jpeg/webp/gif）
  safeName(value: String): String
  uniqueName(base, suffix, existing: Set<String>): String
```

可复刻的纯逻辑只有两个静态工具：`safeName`（文件名安全化）与 `uniqueName`（重名加序号），与流无关，建议单独抽到 `utils/` 并按 1:1 移植；`imageExtension` 的魔数表也可以照抄（不依赖 stream 语义，只需前 12 字节）。

## 5. MangaExportRepository（A，待移植）

依赖：`FileDoc`（本端有 `utils/FileDoc` 等价物？需确认）、`createFileIfNotExist/createFolderIfNotExist/delete/list/openOutputStream`、`BookHelp`、`getExportFileName`、`isImage`、`isLocal`、`MangaExportGateway`、`MangaExportFormat`。
私有：`createTarget(directory, base, format): FileDoc`（同一 base 重名时按格式加序号，含 CBZ/文件夹两种形态）。
这段是**纯文件系统编排**，可 1:1；阻塞点是 `FileDoc`（SAF 语义）在本端的替身是否已有 `list/openOutputStream`。

## 6. LocalMangaLoader（C/B：SAF + 压缩包 + MD5）

依赖：`androidx.documentfile.provider.DocumentFile`、`utils.ArchiveUtils`（解 cbz/zip）、`utils/MD5Utils`、`utils/AlphanumComparator`、`java.io.File`、`splitties.init.appCtx`。

签名清单（10 个成员）：

```text
class LocalMangaLoader(
  supports(book: Book): Boolean          // originName 以 .cbz/.zip 结尾等
  chapters(book: Book): List<BookChapter>
  load(book: Book, chapter: BookChapter): MangaChapterContent
  imageGroups(book): Map<String, List<ImageEntry>>   // private
  archiveImages(book): List<ImageEntry>              // private
  extract(book): File                                // private
  localDirectory(book): Any?                         // private
  directoryImages(root: Any): List<ImageEntry>       // private
  documentImages(dir: DocumentFile, prefix): List<ImageEntry>  // private
  commonParent(first: File, second: File): File      // private
```

关键语义（重设计时必须保留）：`imageGroups` 按「章节目录名 → 图片列表」分组，`AlphanumComparator` 决定页序（`p1,p2,p10` 而不是字典序）；`commonParent` 用来把两个路径收敛到共同父目录（上游用它判断目录归属）。

## 7. 本端文件系统 API 口径（Lead 2026-11-30 定，踩过的坑写死）

`#5`/`#6` 要的 SAF 能力，鸿蒙都有直接对应，**不要造 SAF 替身**：

| 上游（SAF） | 本端（`@kit.CoreFileKit` 的 `fileIo`） | 坑 |
|---|---|---|
| `DocumentFile.listFiles()` | `fs.listFileSync(dir)` | **不要用 `fs.readdirSync`，鸿蒙没有这个 API**（已踩过）；需要 stat 就对每项 `fs.statSync(path)` |
| `DocumentFile.createFile(...).openOutputStream()` | `fs.openSync(path, fs.OpenMode.CREATE \| fs.OpenMode.READ_WRITE \| fs.OpenMode.TRUNC)` + `fs.closeSync(fd)` | **`WRITE` 不是合法 OpenMode**（已踩过）；必须 `CREATE\|READ_WRITE\|TRUNC` 三合一，否则写出来是空文件或直接抛 |

**C 类偏差（SAF → 沙箱路径）**，写进每个用到它的文件头：

- **可证范围**：目录列举结果一致、写入字节内容一致。
- **失效范围**：SAF 的 URI 授权模型——用户在其他 App 的目录里选的文件（`content://`），本端只能处理沙箱内路径；跨应用授权的场景不支持，且不得声称等价。

## 8. 下一步与阻塞

- 可立即继续：#5 `MangaExportRepository`（先确认 `FileDoc` 替身能力），再 #2（需先落 4 个 usecase/gateway）。
- 需先决策的：`MangaExportWriter.writeCbz` 的鸿蒙实现路径（`@ohos.zlib` 整目录压缩 vs 自研 zip writer），这决定 #4 是「只留签名」还是「可 1:1 补上」。
- 本文件只做台账，不含构建或 reach 证据；每个已移植文件另在自身文件头写映射与差异。
