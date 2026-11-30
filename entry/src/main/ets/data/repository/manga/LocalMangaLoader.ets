import { fileIo as fs } from '@kit.CoreFileKit';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { MangaChapterContent, MangaPageContent } from '../../../domain/model/manga/MangaReaderSessionModels';
import { NoStackTraceException } from '../../../service/localBook/import/Models';
import { compareAlphanum, endsWithIgnoreCase } from '../../../service/localBook/import/Utils';
import { FileUtils } from '../../../utils/FileUtils';
import { md5Encode16 } from '../../../utils/MD5Utils';
import { ZipUtils } from '../../../utils/ZipUtils';
import { LocalBookSource } from '../../../model/localBook/LocalBookSource';

/**
 * LocalMangaLoader —— 上游 data/repository/manga/LocalMangaLoader.kt（130 行）逐项复刻。
 *
 * 成员顺序与上游一致：supports / chapters / load / imageGroups / archiveImages / extract /
 * localDirectory / directoryImages / documentImages / commonParent / close + IMAGE_EXTENSIONS + ImageEntry。
 *
 * ## 形态差异（不是语义差异）
 *
 * | 项 | 上游 | 本端 | 理由 |
 * |---|---|---|---|
 * | cacheRoot | `java.io.File` | 沙箱绝对路径 `string` | ArkTS 无 File 值对象；本仓统一用路径串 |
 * | extractedRoots | `linkedSetOf<File>` | `Set<string>` | 同上 |
 * | extractedBooks | `mutableMapOf<String, File>` | `Map<string, string>` | 同上 |
 * | walkTopDown() | `File.walkTopDown()` | 私有 `walkFiles(root)` 递归 `fs.listFileSync` | 鸿蒙没有 File 树遍历；**目录列举只用 listFileSync（无 readdirSync）** |
 * | `File.toURI().toString()` | `file:///abs` | `toFileUrl(path)` = `'file://' + path` | 绝对路径带前导 /，拼出的就是 `file:///abs`，与上游同形 |
 * | `relativeTo(root).invariantSeparatorsPath` | 相对路径 | `relativePath(root, path)` | 单一实现，见下方「纯函数」段 |
 * | 同步 → 异步 | `ArchiveUtils.deCompress` 同步 | `ZipUtils.unZipToPath` 是 `Promise` | 鸿蒙 zlib 只有异步接口（utils/ZipUtils.ets 头已取证），故 supports 之外的方法提升为 async；supports 只用 statSync，保持同步 |
 *
 * ## 纯函数（单一实现，供不变量对拍）
 *
 * 上游把 `relativeTo` / `invariantSeparatorsPath` / `substringBeforeLast` / `commonParent` 写在表达式里，
 * 本端抽成 static 纯函数并**由生产代码直接调用**（不是第二份实现）：extensionOf / isImageEntry /
 * relativePath / toFileUrl / groupKeyOf / commonParentOf / subjectOf，外加从 imageGroups 剥出的
 * groupAndSort（排序+分组的纯核心）。它们能脱离文件系统独立对拍。
 *
 * ## TODO（依赖缺口，逐条写清缺哪个方法；不造空实现）
 *
 * 1. TODO(ArchiveUtils)：上游 `ArchiveUtils.deCompress(bookUrl, path) { 条目名 -> 是否图片 }` **带条目过滤**；
 *    ZipUtils 只有 `unZipToPath(zipFilePath, destDirPath): Promise<string[]>`（无 filter 参数，见其文件头
 *    「TODO(缺 filter)」）。本端改为整包解压后再按扩展名筛，产物文件集等价，**代价是非图片条目也会落盘**。
 * 2. TODO(zlib 扩展名约束)：鸿蒙 `decompressFile` 要求 inFile 以 .zip 结尾（ZipUtils 头取证）。上游 .cbz/.ZIP
 *    直接交给 ArchiveUtils；本端先落到 `cacheRoot/<md5(bookUrl)>.zip` 再解压（`archivePathFor`）。
 * 3. TODO(SAF DocumentFile)：上游 `localDirectory` 的 `content://` 分支用
 *    `DocumentFile.fromTreeUri(appCtx, uri)?.takeIf { it.isDirectory }`，本端无 SAF 替身。该分支显式抛
 *    NoStackTraceException 并在消息里标 TODO；本仓本地导入产生的 bookUrl 都是沙箱路径或 file:// URI，
 *    因此不会静默走到错分支。对应地 `documentImages(directory, prefix)` 只保留上游签名 + TODO。
 * 4. TODO(LocalBook.getChapterList)：不在本文件（调用方 MangaReaderDataRepository 的 else 分支），
 *    见那边的「依赖缺口」段。
 */
export class MangaImageEntry {
  /** 相对根目录的路径（上游 ImageEntry.path = relativeTo(root).invariantSeparatorsPath） */
  readonly path: string;
  /** 可直接加载的地址（上游 ImageEntry.url = File.toURI().toString()） */
  readonly url: string;

  constructor(path: string, url: string) {
    this.path = path;
    this.url = url;
  }
}

export class LocalMangaLoader {
  /** 上游 companion：IMAGE_EXTENSIONS = setOf("jpg", "jpeg", "png", "webp", "gif", "avif", "bmp") */
  static readonly IMAGE_EXTENSIONS: string[] = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif', 'bmp'];

  private readonly cacheRoot: string;
  private readonly extractedRoots: Set<string> = new Set<string>();
  private readonly extractedBooks: Map<string, string> = new Map<string, string>();

  constructor(cacheRoot: string) {
    this.cacheRoot = cacheRoot;
  }

  // ---------------- 纯函数（上游内联表达式抽出，生产代码直接调用） ----------------

  /**
   * 上游 `it.extension.lowercase()`：**只对文件名部分**取最后一段扩展名（Kotlin `File.extension` =
   * `name.substringAfterLast('.', "")`），没有点号返回空串。目录名里的点不参与判定。
   */
  static extensionOf(path: string): string {
    const slash: number = path.lastIndexOf('/');
    const name: string = slash >= 0 ? path.substring(slash + 1) : path;
    const dot: number = name.lastIndexOf('.');
    if (dot < 0) {
      return '';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  /** 上游 `it.extension.lowercase() in IMAGE_EXTENSIONS`（archiveImages / directoryImages / documentImages 三处同一判据） */
  static isImageEntry(path: string): boolean {
    return LocalMangaLoader.IMAGE_EXTENSIONS.indexOf(LocalMangaLoader.extensionOf(path)) >= 0;
  }

  /**
   * 上游 `it.relativeTo(root).invariantSeparatorsPath`：
   * root 前缀命中则切除（并去掉紧随的一个 '/'），否则原样返回（Kotlin relativeTo 对非子路径的行为未定义，
   * 本端选「原样返回」，因为调用点只用 root 的子孙，正常路径不会走到这里）。
   */
  static relativePath(root: string, path: string): string {
    if (root.length > 0 && path.indexOf(root + '/') === 0) {
      return path.substring(root.length + 1);
    }
    if (root.length > 0 && path === root) {
      return '';
    }
    return path;
  }

  /** 上游 `File.toURI().toString()`：File.toURI() 给 file:/abs，toString 补成 file:///abs */
  static toFileUrl(path: string): string {
    return 'file://' + path;
  }

  /**
   * 上游分组键 `image.path.substringBeforeLast('/', "").takeIf { it.isNotBlank() } ?: book.name`：
   * 取父目录相对路径；无父目录（顶层文件）或空白时退回书名。
   * substringBeforeLast(分隔符, 缺失值)：没有分隔符返回缺失值 ""。
   */
  static groupKeyOf(relative: string, bookName: string): string {
    const slash: number = relative.lastIndexOf('/');
    const parent: string = slash >= 0 ? relative.substring(0, slash) : '';
    return parent.length > 0 && parent.trim().length > 0 ? parent : bookName;
  }

  /**
   * 上游 `commonParent(first, second)`：
   * `while (candidate != null && !second.toPath().startsWith(candidate.toPath())) candidate = candidate.parentFile`
   * 然后 `candidate ?: first`。到根（parentFile == null）仍未命中时返回 first。
   */
  static commonParentOf(first: string, second: string): string {
    let candidate: string = first;
    while (candidate.length > 0 && second.indexOf(candidate) !== 0) {
      candidate = LocalMangaLoader.parentPathOf(candidate);
    }
    return candidate.length > 0 ? candidate : first;
  }

  /** 上游 `chapter.getFileName().substringBeforeLast('.')`：getFileName() 恒带后缀，故切点必然存在 */
  static subjectOf(chapter: BookChapter): string {
    const name: string = chapter.getFileName();
    const dot: number = name.lastIndexOf('.');
    return dot >= 0 ? name.substring(0, dot) : name;
  }

  /** 上游 `File.parentFile`：无父目录（根 / 相对名）返回空串，对应 Kotlin 的 null */
  static parentPathOf(path: string): string {
    const slash: number = path.lastIndexOf('/');
    // Kotlin：File("/").parentFile == null（本端空串）；File("/a").parentFile == File("/")
    if (path === '/') {
      return '';
    }
    if (slash < 0) {
      return '';
    }
    if (slash === 0) {
      return '/';
    }
    const parent: string = path.substring(0, slash);
    return parent.length > 0 ? parent : '/';
  }

  /** 上游 `File.isDirectory`（statSync 探测，读不到即 false） */
  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (err) {
      return false;
    }
  }

  /** 上游 `File.isFile` */
  private static isFile(path: string): boolean {
    try {
      return fs.statSync(path).isFile();
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 `File.walkTopDown()`：先序深度优先列出全部**文件**（不含目录本身）。
   * 目录列举只用 fs.listFileSync（鸿蒙没有 fs.readdirSync）；读不到的子项跳过（对应 File.listFiles() == null）。
   */
  private static walkFiles(root: string): string[] {
    const out: string[] = [];
    if (!LocalMangaLoader.isDirectory(root)) {
      return out;
    }
    let names: string[] = [];
    try {
      names = fs.listFileSync(root);
    } catch (err) {
      return out;
    }
    for (let i: number = 0; i < names.length; i++) {
      const child: string = root + '/' + names[i];
      if (LocalMangaLoader.isDirectory(child)) {
        const nested: string[] = LocalMangaLoader.walkFiles(child);
        for (let j: number = 0; j < nested.length; j++) {
          out.push(nested[j]);
        }
      } else if (LocalMangaLoader.isFile(child)) {
        out.push(child);
      }
    }
    return out;
  }

  // ---------------- 上游成员 ----------------

  /** 上游 fun supports(book: Book): Boolean */
  supports(book: Book): boolean {
    return endsWithIgnoreCase(book.originName, '.cbz') ||
      endsWithIgnoreCase(book.originName, '.zip') || this.localDirectory(book) !== null;
  }

  /** 上游 fun chapters(book: Book): List<BookChapter> */
  async chapters(book: Book): Promise<BookChapter[]> {
    const groups: Map<string, MangaImageEntry[]> = await this.imageGroups(book);
    const titles: string[] = Array.from(groups.keys());
    const chapters: BookChapter[] = [];
    for (let index: number = 0; index < titles.length; index++) {
      const chapter: BookChapter = new BookChapter();
      chapter.url = 'local-manga://chapter/' + index.toString();
      chapter.title = titles[index];
      chapter.bookUrl = book.bookUrl;
      chapter.index = index;
      chapters.push(chapter);
    }
    return chapters;
  }

  /** 上游 fun load(book: Book, chapter: BookChapter): MangaChapterContent */
  async load(book: Book, chapter: BookChapter): Promise<MangaChapterContent> {
    const groups: Map<string, MangaImageEntry[]> = await this.imageGroups(book);
    const titles: string[] = Array.from(groups.keys());
    const entry: MangaImageEntry[] | undefined =
      chapter.index >= 0 && chapter.index < titles.length ? groups.get(titles[chapter.index]) : undefined;
    if (entry === undefined) {
      throw new NoStackTraceException('Local comic chapter is missing');
    }
    const urls: string[] = entry.map((image: MangaImageEntry): string => image.url);
    const pages: MangaPageContent[] = urls.map((url: string, index: number): MangaPageContent =>
      new MangaPageContent(url, index, urls.length));
    return new MangaChapterContent(chapter.index, chapter.title, chapter.url, pages, false,
      LocalMangaLoader.subjectOf(chapter));
  }

  /** 上游 private fun imageGroups(book: Book): Map<String, List<ImageEntry>>（LinkedHashMap 顺序） */
  private async imageGroups(book: Book): Promise<Map<string, MangaImageEntry[]>> {
    const directory: string | null = this.localDirectory(book);
    const images: MangaImageEntry[] = directory !== null
      ? this.directoryImages(directory) : await this.archiveImages(book);
    if (images.length === 0) {
      throw new NoStackTraceException('Local comic contains no images');
    }
    return LocalMangaLoader.groupAndSort(images, book.name);
  }

  /**
   * 上游 imageGroups 的排序 + 分组段（已从 fs 取数里剥出，供不变量对拍；生产代码也只有这一份）：
   * `images.sortedWith(compareBy(AlphanumComparator) { it.path }).groupBy { 父目录 or 书名 }`，
   * groupBy 保持键的**首次出现顺序**（Kotlin LinkedHashMap 口径）。
   */
  static groupAndSort(images: MangaImageEntry[], bookName: string): Map<string, MangaImageEntry[]> {
    const sorted: MangaImageEntry[] = images.slice();
    sorted.sort((a: MangaImageEntry, b: MangaImageEntry): number => compareAlphanum(a.path, b.path));
    const grouped: Map<string, MangaImageEntry[]> = new Map<string, MangaImageEntry[]>();
    for (let i: number = 0; i < sorted.length; i++) {
      const image: MangaImageEntry = sorted[i];
      const key: string = LocalMangaLoader.groupKeyOf(image.path, bookName);
      const bucket: MangaImageEntry[] | undefined = grouped.get(key);
      if (bucket === undefined) {
        grouped.set(key, [image]);
      } else {
        bucket.push(image);
      }
    }
    return grouped;
  }

  /** 上游 private fun archiveImages(book: Book): List<ImageEntry> */
  private async archiveImages(book: Book): Promise<MangaImageEntry[]> {
    const root: string = await this.extractedRoot(book);
    const files: string[] = LocalMangaLoader.walkFiles(root)
      .filter((path: string): boolean => LocalMangaLoader.isImageEntry(path));
    return files.map((path: string): MangaImageEntry =>
      new MangaImageEntry(LocalMangaLoader.relativePath(root, path), LocalMangaLoader.toFileUrl(path)));
  }

  /** 上游 `extractedBooks.getOrPut(book.bookUrl) { extract(book) }` */
  private async extractedRoot(book: Book): Promise<string> {
    const known: string | undefined = this.extractedBooks.get(book.bookUrl);
    if (known !== undefined) {
      return known;
    }
    const root: string = await this.extract(book);
    this.extractedBooks.set(book.bookUrl, root);
    return root;
  }

  /** 上游 private fun extract(book: Book): File（返回图片文件的公共父目录，退化为 base） */
  private async extract(book: Book): Promise<string> {
    const base: string = this.cacheRoot + '/' + md5Encode16(book.bookUrl);
    FileUtils.createFolderIfNotExist(base);
    this.extractedRoots.add(base);
    // TODO(ArchiveUtils/zlib)：见文件头 TODO 1、2 —— 无条目过滤 + inFile 必须以 .zip 结尾
    const archive: string = this.archivePathFor(book);
    await ZipUtils.unZipToPath(archive, base);
    const files: string[] = LocalMangaLoader.walkFiles(base)
      .filter((path: string): boolean => LocalMangaLoader.isImageEntry(path));
    const parents: string[] = files.map((path: string): string => LocalMangaLoader.parentPathOf(path))
      .filter((path: string): boolean => path.length > 0);
    if (parents.length === 0) {
      return base;
    }
    let common: string = parents[0];
    for (let i: number = 1; i < parents.length; i++) {
      common = LocalMangaLoader.commonParentOf(common, parents[i]);
    }
    return common;
  }

  /**
   * 上游把 `book.bookUrl` 直接交给 ArchiveUtils.deCompress（java.util.zip 不看扩展名）；
   * 鸿蒙 zlib 的 decompressFile 要求 inFile 以 .zip 结尾（utils/ZipUtils.ets 头取证），
   * 故非 .zip 后缀（典型 .cbz）先按 md5 落到 cacheRoot 下的 .zip 副本。
   */
  private archivePathFor(book: Book): string {
    const path: string = LocalBookSource.pathOf(book.bookUrl);
    if (LocalMangaLoader.extensionOf(path) === 'zip') {
      return path;
    }
    FileUtils.createFolderIfNotExist(this.cacheRoot);
    const copy: string = this.cacheRoot + '/' + md5Encode16(book.bookUrl) + '.zip';
    if (!FileUtils.exist(copy)) {
      FileUtils.copyTo(path, copy);
    }
    return copy;
  }

  /**
   * 上游 private fun localDirectory(book: Book): Any?（File 或 DocumentFile）
   *
   * 本端只有路径形态：content:// 需要 SAF DocumentFile，未移植（TODO 3，显式抛错不静默）。
   * file: 前缀用 LocalBookSource.pathOf 换算（与上游 `java.net.URI(book.bookUrl).path` 同形，复用既有换算）。
   */
  private localDirectory(book: Book): string | null {
    if (book.bookUrl.indexOf('content://') === 0) {
      // TODO(SAF DocumentFile)：见文件头 TODO 3
      throw new NoStackTraceException(
        'LocalMangaLoader.localDirectory: content:// 目录漫画需要 SAF DocumentFile 替身，尚未移植');
    }
    const path: string = book.bookUrl.indexOf('file:') === 0
      ? LocalBookSource.pathOf(book.bookUrl) : book.bookUrl;
    return LocalMangaLoader.isDirectory(path) ? path : null;
  }

  /** 上游 private fun directoryImages(root: Any): List<ImageEntry> 的 File 分支 */
  private directoryImages(root: string): MangaImageEntry[] {
    const files: string[] = LocalMangaLoader.walkFiles(root)
      .filter((path: string): boolean => LocalMangaLoader.isImageEntry(path));
    return files.map((path: string): MangaImageEntry =>
      new MangaImageEntry(LocalMangaLoader.relativePath(root, path), LocalMangaLoader.toFileUrl(path)));
  }

  /**
   * 上游 private fun documentImages(directory: DocumentFile, prefix: String): List<ImageEntry>。
   *
   * TODO(SAF DocumentFile)：DocumentFile.listFiles()/name/isDirectory/isFile 在鸿蒙无替身
   * （ContentResolver + SAF 树 URI 整条通道未移植，见文件头 TODO 3）。**保留签名，不造空实现**：
   * 一旦被调用就抛错并指名缺什么；content:// 分支已在 localDirectory 提前抛出，正常流程到不了这里。
   */
  private documentImages(directory: string, prefix: string): MangaImageEntry[] {
    throw new NoStackTraceException(
      'LocalMangaLoader.documentImages(' + directory + ', ' + prefix +
        '): 缺 DocumentFile.listFiles/name/isDirectory/isFile（SAF 通道未移植）');
  }

  /** 上游 override fun close()：删除本次解压产物并清空两张表 */
  close(): void {
    const roots: string[] = Array.from(this.extractedRoots.values());
    for (let i: number = 0; i < roots.length; i++) {
      FileUtils.deleteByPath(roots[i]);
    }
    this.extractedRoots.clear();
    this.extractedBooks.clear();
  }
}
