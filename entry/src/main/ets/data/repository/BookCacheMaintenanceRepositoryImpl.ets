import { fileIo as fs } from '@kit.CoreFileKit';
import { BookCacheMaintenanceRepository } from './BookCacheMaintenanceRepository';
import { BookDao } from '../dao/BookDao';
import { BookChapterDao } from '../dao/BookChapterDao';
import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { getBookFolderNameNoCache, isLocal, isLocalTxt, isOnLineTxt } from '../../help/book/BookExtensions';
import { CacheMaintenanceRules } from '../../domain/model/CacheMaintenanceRules';
import {
  DeletedChapterCache,
  OrphanedChapterGroup,
  RecountOutcome,
  WordCountRecountTarget,
} from '../../domain/model/CacheMaintenanceIssue';
import { BookCacheMaintenanceGateway } from '../../domain/gateway/BookCacheMaintenanceGateway';
import { FileUtils } from '../../utils/FileUtils';
import { StringUtils } from '../../utils/StringUtils';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { Logger } from '../../utils/AppLog';

/**
 * BookCacheMaintenanceRepository —— 上游 data/repository/BookCacheMaintenanceRepository.kt（248 行，4 个方法）
 * 逐项复刻：4 个 gateway 方法、6 个私有助手、2 个私有 data class，方法顺序与上游一致。
 *
 * 形态映射（平台差异，逐条）：
 *   1) suspend + withContext(Dispatchers.IO) -> async（本端 fileIo 同步 API 直接调用，由调用方保证不在 UI 线程
 *      做大批量遍历；与上游「切到 IO 线程」同义）。
 *   2) coroutineContext.ensureActive() -> 去掉：Promise 没有协作式取消点，取消由调用方的 Promise 承担
 *      （与 model/webBook/BookList.ets 的既有口径一致）。
 *   3) java.io.File -> 路径字符串 + @kit.CoreFileKit（本端既有写法见 TranslationCacheRepositoryImpl.ets）。
 *      File.listFiles() 的 null（目录不存在/不可读）对应 listEntries() 返回 null。
 *   4) 回调参数 (scanned: Int, total: Int) -> Unit -> 可选函数类型；上游带默认值，本端 onProgress? 不传即不回调。
 *   5) 上游 data class RecountResult / RecountStats -> 带只读字段的私有类（同 CacheMaintenanceIssue.ets 口径）。
 *
 * 缓存根目录（C 类偏差，必须登记）：上游 bookDir = File(BookHelp.cachePath, book.getFolderName())，
 * 而 BookHelp.kt:79/90 的 cachePath = FileUtils.getPath(appCtx.externalFiles, "book_cache")，即
 * **Android getExternalFilesDir(null)/book_cache**（持久化目录，不是 getCacheDir()）。
 * 鸿蒙端没有 externalFilesDir 对应物，取 app 沙箱的持久化目录：
 *   书缓存根 = context.filesDir + '/book_cache'
 * 与 data/repository/CoverAlbumRepository.ets:87-88 对 (getExternalFilesDir(null) ?: filesDir) 的映射同口径。
 * 替身可证范围：目录持久性、私有性、按书散列的子目录布局与上游一致；不随系统低存储清理。
 * 替身失效范围：上游 externalFilesDir 在「应用被卸载但外部存储保留」时可残留（本端随应用数据一起清除）；
 * 且上游 cachePath 是 object 级全局量，本端由装配方注入，注入值必须与阅读链路写缓存的根一致，否则扫不到同一批目录。
 * 本类不内联该路径：构造参数 bookCacheRoot 传的就是「book_cache 这一级的绝对路径」，与
 * TranslationCacheRepositoryImpl(cacheDirPath) 的注入形态一致，避免两处各自硬编一份布局。
 *
 * 依赖缺口（显式抛错，不造空实现；见各方法上方 TODO）：
 *   - BugCacheMaintenanceGap.HtmlFormatter.countReadableTextLength：recountWordCounts 的叶子。
 *   - BugCacheMaintenanceGap.BookChapterDao.upWordCount：recountWordCounts 回写章节字数的叶子。
 *   - BugCacheMaintenanceGap.LocalBook.getContent：BookHelp.getContent 的本地书分支（本仓库只对在线书调用，不可达）。
 *   - CacheBook.downloadStateFlow / ReadBook.book（busyBookUrls）：走静态 provider 边界，默认空集合（C 类偏差）。
 */

/** 缓存目录下的一个条目（上游 java.io.File 的只读投影：name / 绝对路径 / 是否目录 / 文件字节数） */
interface CacheEntry {
  readonly name: string;
  readonly path: string;
  readonly isDirectory: boolean;
  readonly size: number;
}

/** 上游 private data class RecountResult(recounted, unsolved, bookUpdated) */
class RecountResult {
  readonly recounted: number;
  readonly unsolved: number;
  readonly bookUpdated: boolean;

  constructor(recounted: number, unsolved: number, bookUpdated: boolean) {
    this.recounted = recounted;
    this.unsolved = unsolved;
    this.bookUpdated = bookUpdated;
  }
}

/** 上游 private data class RecountStats(recountable, unsolved) */
class RecountStats {
  readonly recountable: number;
  readonly unsolved: number;

  constructor(recountable: number, unsolved: number) {
    this.recountable = recountable;
    this.unsolved = unsolved;
  }
}

/** 依赖缺口编号（抛错消息里带上，便于按缺口检索） */
class CacheMaintenanceGap {
  static readonly CONTENT_LENGTH: string = 'BMC-GAP-1';
  static readonly CHAPTER_UP_WORD_COUNT: string = 'BMC-GAP-2';
  static readonly LOCAL_BOOK_CONTENT: string = 'BMC-GAP-3';
}

export class BookCacheMaintenanceRepositoryImpl implements BookCacheMaintenanceRepository, BookCacheMaintenanceGateway {
  /** 与 BookHelp 里的 cacheImageFolderName 一致：书级图片根目录不隶属任何单章。 */
  private static readonly BOOK_IMAGE_FOLDER_NAME: string = 'images';
  private static readonly CHAPTER_CONTENT_SUFFIX: string = '.nb';
  /**
   * 边界（C 类偏差）：上游 busyBookUrls() = CacheBook.downloadStateFlow.value.books 里
   * waiting/running/paused/failed 任一非空的书 + ReadBook.book。两者在产品都不存在
   * （CacheBookDownloadRepository 的 4 个 start 全是 TODO 壳，无 ReadBook 模型），
   * 故这里留成可注入的「忙碌书 url 集合」provider：
   *   - 替身可证范围：产品当前没有任何写缓存目录的并发方，空集合与上游「无忙碌书」等价；
   *   - 替身失效范围：CacheBook / ReadBook 落地后必须接线，否则扫描会把正在下载的书当孤儿、删除会撞上并发写。
   * 上游的过滤条件（waitingCount>0 / runningIndices / pausedIndices / failedIndices 任一非空）
   * 由 provider 实现方负责，本端 seam 直接交出「忙碌书 url 集合」。
   */
  private static busyBookUrlsProvider: () => Set<string> = (): Set<string> => new Set<string>();

  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;
  /** 上游 BookHelp.cachePath（= <externalFiles>/book_cache，见类注释「缓存根目录」） */
  private readonly bookCacheRoot: string;

  constructor(bookDao: BookDao, bookChapterDao: BookChapterDao, bookCacheRoot: string) {
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
    this.bookCacheRoot = bookCacheRoot;
  }

  /** 接线点：CacheBook / ReadBook 落地后注入忙碌书集合（见 busyBookUrlsProvider 注释） */
  static setBusyBookUrlsProvider(provider: () => Set<string>): void {
    BookCacheMaintenanceRepositoryImpl.busyBookUrlsProvider = provider;
  }

  /** 上游 override suspend fun scanOrphanedChapters(onProgress): List<OrphanedChapterGroup>（只读，不删） */
  async scanOrphanedChapters(
    onProgress?: (scanned: number, total: number) => void): Promise<OrphanedChapterGroup[]> {
    const allBooks: Book[] = await this.bookDao.all();
    const books: Book[] = allBooks.filter((book: Book): boolean => !isLocalTxt(book));
    const busyUrls: Set<string> = BookCacheMaintenanceRepositoryImpl.busyBookUrls();
    const groups: OrphanedChapterGroup[] = [];
    const total: number = books.length;
    for (let index: number = 0; index < books.length; index++) {
      const book: Book = books[index];
      if (onProgress !== undefined) {
        onProgress(index + 1, total);
      }
      // 缓存目录可能正被下载/阅读并发写入，这本书这次不扫。
      if (busyUrls.has(book.bookUrl)) {
        continue;
      }
      const orphans: CacheEntry[] | null = await this.collectOrphanEntries(book);
      if (orphans === null || orphans.length === 0) {
        continue;
      }
      const entryNames: string[] = [];
      let bytes: number = 0;
      let containsImages: boolean = false;
      for (const entry of orphans) {
        entryNames.push(entry.name);
        bytes += BookCacheMaintenanceRepositoryImpl.lengthOf(entry);
        if (!containsImages
          && BookCacheMaintenanceRepositoryImpl.exists(entry.path + '/' + BookCacheMaintenanceRepositoryImpl.BOOK_IMAGE_FOLDER_NAME)) {
          containsImages = true;
        }
      }
      groups.push(new OrphanedChapterGroup(book.bookUrl, book.name, entryNames, bytes, containsImages));
    }
    return groups;
  }

  /** 上游 override suspend fun deleteOrphanedChapters(bookUrl, entryNames): DeletedChapterCache */
  async deleteOrphanedChapters(bookUrl: string, entryNames: Set<string>): Promise<DeletedChapterCache> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return new DeletedChapterCache(0, 0);
    }
    if (BookCacheMaintenanceRepositoryImpl.busyBookUrls().has(book.bookUrl)) {
      // 缓存目录可能正在被下载/阅读并发写入，这本书这次不删。
      return new DeletedChapterCache(0, 0, 1);
    }
    // 扫描与执行之间可能隔很久，章节列表随时会变；删除不可逆，
    // 所以按当前目录重新判定一次，只删此刻仍然是孤儿的条目。
    const currentOrphans: CacheEntry[] | null = await this.collectOrphanEntries(book);
    if (currentOrphans === null) {
      return new DeletedChapterCache(0, 0, 1);
    }
    const currentNames: Set<string> = new Set<string>();
    for (const entry of currentOrphans) {
      currentNames.add(entry.name);
    }
    // 上游 entryNames.intersect(currentOrphans.mapTo(hashSetOf()) { it.name })：结果按 entryNames 的迭代顺序
    const safeNames: string[] = [];
    entryNames.forEach((name: string): void => {
      if (currentNames.has(name)) {
        safeNames.push(name);
      }
    });
    if (safeNames.length === 0) {
      return new DeletedChapterCache(0, 0);
    }
    const bookDir: string = this.bookDir(book);
    let deleted: number = 0;
    let freed: number = 0;
    for (const name of safeNames) {
      // 上游 File(bookDir, name)：name 来自目录列表，不会有分隔符
      const entryPath: string = bookDir + '/' + name;
      const entry: CacheEntry | null = BookCacheMaintenanceRepositoryImpl.entryAt(entryPath);
      if (entry === null || !BookCacheMaintenanceRepositoryImpl.exists(entryPath)) {
        continue;
      }
      const size: number = BookCacheMaintenanceRepositoryImpl.lengthOf(entry);
      if (FileUtils.delete(entryPath, true)) {
        deleted++;
        freed += size;
      }
    }
    return new DeletedChapterCache(deleted, freed);
  }

  /** 上游 override suspend fun scanRecountTargets(onProgress): List<WordCountRecountTarget>（只读） */
  async scanRecountTargets(
    onProgress?: (scanned: number, total: number) => void): Promise<WordCountRecountTarget[]> {
    const allBooks: Book[] = await this.bookDao.all();
    const books: Book[] = allBooks.filter((book: Book): boolean =>
      isOnLineTxt(book) && BookCacheMaintenanceRepositoryImpl.isNullOrBlank(book.wordCount));
    const targets: WordCountRecountTarget[] = [];
    const total: number = books.length;
    for (let index: number = 0; index < books.length; index++) {
      const book: Book = books[index];
      if (onProgress !== undefined) {
        onProgress(index + 1, total);
      }
      const stats: RecountStats = await this.surveyWordCounts(book);
      if (stats.recountable > 0) {
        targets.push(new WordCountRecountTarget(book.bookUrl, book.name, stats.recountable, stats.unsolved));
      }
    }
    return targets;
  }

  /**
   * 上游 override suspend fun recountWordCounts(bookUrls, onProgress): RecountOutcome
   *
   * TODO(依赖缺口)：编排（进度、跳过本地书、三项计数、整书字数只在「全部可解」时回写）已 1:1；
   *   叶子 countReadableTextLength / upChapterWordCount 抛 CacheMaintenanceGap（见各自注释）。
   *   依赖补齐后无需改本方法。
   */
  async recountWordCounts(bookUrls: Set<string>,
    onProgress?: (scanned: number, total: number) => void): Promise<RecountOutcome> {
    const urls: string[] = [];
    bookUrls.forEach((bookUrl: string): void => {
      urls.push(bookUrl);
    });
    let updatedChapters: number = 0;
    let updatedBooks: number = 0;
    let skippedChapters: number = 0;
    const total: number = urls.length;
    for (let index: number = 0; index < urls.length; index++) {
      if (onProgress !== undefined) {
        onProgress(index + 1, total);
      }
      const book: Book | null = await this.bookDao.getBook(urls[index]);
      if (book === null) {
        continue;
      }
      if (!isOnLineTxt(book)) {
        continue;
      }
      const result: RecountResult = await this.recountBook(book);
      updatedChapters += result.recounted;
      skippedChapters += result.unsolved;
      if (result.bookUpdated) {
        updatedBooks++;
      }
    }
    return new RecountOutcome(updatedChapters, updatedBooks, skippedChapters);
  }

  /**
   * 一章一节地补字数。
   *
   * 只有在该书**每个**非卷章节都拿到了可信字数时才回写整书字数，否则缓存没覆盖到的部分会让
   * 合计系统性偏小，那样比保持为空更糟。
   */
  private async recountBook(book: Book): Promise<RecountResult> {
    const chapterList: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
    const chapters: BookChapter[] = chapterList.filter((chapter: BookChapter): boolean => !chapter.isVolume);
    const resolved: Map<string, number> = new Map<string, number>();
    let recounted: number = 0;
    let unsolved: number = 0;
    for (const chapter of chapters) {
      const stored: number | null = CacheMaintenanceRules.parseStoredWordCount(chapter.wordCount);
      if (stored !== null && stored > 0) {
        resolved.set(chapter.url, stored);
        continue;
      }
      const content: string | null = await this.getChapterContent(book, chapter);
      const length: number = BookCacheMaintenanceRepositoryImpl.countReadableTextLength(content);
      if (length <= 0) {
        unsolved++;
        continue;
      }
      await this.upChapterWordCount(book.bookUrl, chapter.url, StringUtils.wordCountFormat(length));
      resolved.set(chapter.url, length);
      recounted++;
    }
    const bookUpdated: boolean = recounted > 0 && unsolved === 0;
    if (bookUpdated) {
      const values: number[] = [];
      resolved.forEach((length: number): void => {
        values.push(length);
      });
      const total: number = CacheMaintenanceRules.sumWordCounts(values);
      await this.bookDao.upWordCount(book.bookUrl, StringUtils.wordCountFormat(total));
    }
    return new RecountResult(recounted, unsolved, bookUpdated);
  }

  /** [recountable] 待重算的章节数，[unsolved] 拿不到字数的章节数。 */
  private async surveyWordCounts(book: Book): Promise<RecountStats> {
    const chapterList: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
    const chapters: BookChapter[] = chapterList.filter((chapter: BookChapter): boolean => !chapter.isVolume);
    let recountable: number = 0;
    let unsolved: number = 0;
    for (const chapter of chapters) {
      const stored: number | null = CacheMaintenanceRules.parseStoredWordCount(chapter.wordCount);
      if (stored !== null && stored > 0) {
        continue;
      }
      if (this.hasChapterContent(book, chapter)) {
        recountable++;
      } else {
        unsolved++;
      }
    }
    return new RecountStats(recountable, unsolved);
  }

  /**
   * 取出该书缓存目录下查无对应章节的条目。
   *
   * 返回 null 表示这本书应当跳过（报不出章节列表）；空的 List 表示没有孤儿。
   *
   * 照抄上游的一个行为（不许「修好」）：候选是「目录 或 *.nb 文件」，但
   * CacheMaintenanceRules.findOrphanSubjects 给出的孤儿名是「去掉 .nb 后的主体名」，
   * 回到 entries 里按**条目名**查找时，历史布局的 *.nb 文件永远查不到 → 被 mapNotNull 丢弃。
   * 也就是说：新布局的章节目录能被识别并清理，历史 *.nb 正文文件永远不会被本类删掉。
   */
  private async collectOrphanEntries(book: Book): Promise<CacheEntry[] | null> {
    let legalSubjects: Set<string>;
    try {
      const chapters: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
      legalSubjects = new Set<string>();
      for (const chapter of chapters) {
        legalSubjects.add(BookCacheMaintenanceRepositoryImpl.substringBeforeLast(chapter.getFileName(), '.'));
      }
    } catch (error) {
      Logger.error('扫描孤立章节缓存失败，跳过该书: ' + book.name + ' ' + (error as Error).message);
      return null;
    }
    const bookDir: string = this.bookDir(book);
    const entries: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(bookDir);
    if (entries === null) {
      return null;
    }
    const candidates: CacheEntry[] = entries.filter((entry: CacheEntry): boolean =>
      entry.isDirectory || entry.name.endsWith(BookCacheMaintenanceRepositoryImpl.CHAPTER_CONTENT_SUFFIX));
    const candidateNames: string[] = candidates.map((entry: CacheEntry): string => entry.name);
    const orphanNames: string[] = CacheMaintenanceRules.findOrphanSubjects(candidateNames, legalSubjects,
      BookCacheMaintenanceRepositoryImpl.BOOK_IMAGE_FOLDER_NAME);
    if (orphanNames.length === 0) {
      return [];
    }
    const nameToEntry: Map<string, CacheEntry> = new Map<string, CacheEntry>();
    for (const entry of entries) {
      nameToEntry.set(entry.name, entry);
    }
    const resolved: CacheEntry[] = [];
    for (const name of orphanNames) {
      const hit: CacheEntry | undefined = nameToEntry.get(name);
      if (hit !== undefined) {
        resolved.push(hit);
      }
    }
    return resolved;
  }

  /**
   * 正在下载或正在阅读的书。这些书的缓存目录可能被并发写入，
   * 既不能在扫描时把它们识别成孤儿，也不能在执行阶段删除。
   *
   * 上游：CacheBook.downloadStateFlow.value.books 过滤 + ReadBook.book。
   * 本端：见 busyBookUrlsProvider 的 C 类偏差说明（两者都未转写，默认空集合）。
   */
  private static busyBookUrls(): Set<string> {
    return BookCacheMaintenanceRepositoryImpl.busyBookUrlsProvider();
  }

  /** 上游 private fun bookDir(book: Book): File = File(BookHelp.cachePath, book.getFolderName()) */
  private bookDir(book: Book): string {
    return this.bookCacheRoot + '/' + getBookFolderNameNoCache(book);
  }

  /** 上游 private fun lengthOf(entry: File): Long（文件取字节数，目录递归求和） */
  private static lengthOf(entry: CacheEntry): number {
    if (!entry.isDirectory) {
      return entry.size;
    }
    const children: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(entry.path);
    if (children === null) {
      return 0;
    }
    let total: number = 0;
    for (const child of children) {
      total += BookCacheMaintenanceRepositoryImpl.lengthOf(child);
    }
    return total;
  }

  // ---- 章节正文（上游 BookHelp.cachedChapterContentFile 的那一段布局） -------------

  /**
   * 上游 BookHelp.getChapterContentFile：book_cache/<书>/<章节名主体>/<章节文件名>(.nb)
   * （新布局，见 BookHelp.kt:633-641）
   */
  private chapterContentFile(book: Book, chapter: BookChapter): string {
    const chapterDirName: string = BookCacheMaintenanceRepositoryImpl.substringBeforeLast(chapter.getFileName(), '.');
    return this.bookDir(book) + '/' + chapterDirName + '/' + chapter.getFileName();
  }

  /** 上游 BookHelp.legacyChapterContentFile：book_cache/<书>/<章节文件名>(.nb)（历史布局，原位保留） */
  private legacyChapterContentFile(book: Book, chapter: BookChapter): string {
    return this.bookDir(book) + '/' + chapter.getFileName();
  }

  /** 上游 private fun cachedChapterContentFile：新布局优先，历史缓存保留原位 */
  private cachedChapterContentFile(book: Book, chapter: BookChapter): string {
    const current: string = this.chapterContentFile(book, chapter);
    return BookCacheMaintenanceRepositoryImpl.isFile(current) ? current : this.legacyChapterContentFile(book, chapter);
  }

  /** 上游 BookHelp.hasContent(book, bookChapter)（BookHelp.kt:789）：本地 TXT 与卷标题恒有内容 */
  /** 波 3（issue #140）：由 private 改公开——CacheSavePort.hasChapterContent 的实现（上游 BookHelp.hasContent :789） */
  hasChapterContent(book: Book, chapter: BookChapter): boolean {
    if (isLocalTxt(book) || (chapter.isVolume && chapter.url.startsWith(chapter.title))) {
      return true;
    }
    return BookCacheMaintenanceRepositoryImpl.isFile(this.cachedChapterContentFile(book, chapter));
  }

  /**
   * 上游 BookHelp.getContent(book, bookChapter)（BookHelp.kt:904）。
   *
   * TODO(依赖缺口 BMC-GAP-3)：本地书分支要 LocalBook.getContent + BookHelp.saveText，两者都未转写。
   *   本仓库只在 scanRecountTargets / recountWordCounts 里调用它，那两处已用 isOnLineTxt 过滤，
   *   所以该分支在本类内不可达；仍然显式抛错，避免「本地书返回 null 被当成没有内容」。
   */
  private async getChapterContent(book: Book, chapter: BookChapter): Promise<string | null> {
    const file: string = this.cachedChapterContentFile(book, chapter);
    if (BookCacheMaintenanceRepositoryImpl.isFile(file)) {
      const text: string = BookCacheMaintenanceRepositoryImpl.readTextNoTrim(file);
      if (text.length > 0) {
        return text;
      }
      // 过期的空缓存不能被读成「加载失败」：删掉让它重下（本地书重解析成空白页）。
      FileUtils.delete(file, true);
    }
    if (isLocal(book)) {
      throw new NoStackTraceException(CacheMaintenanceGap.LOCAL_BOOK_CONTENT
        + '：BookHelp.getContent 的本地书分支需要 LocalBook.getContent / BookHelp.saveText，未转写');
    }
    return null;
  }

  // ---- 依赖缺口（显式抛错，不返回假值） -----------------------------------------

  /**
   * TODO(依赖缺口 BMC-GAP-1)：上游 utils/HtmlFormatter.kt:233 countReadableTextLength(content: String?): Int。
   * 产品 utils/HtmlFormatter.ets 只落了 EPUB 正文链路（文件头：简介/字数/信息卡等 jsoup 入口不在本批），
   * 该函数要先剔媒体标签/data URI/Markdown 图片，再交 Jsoup 解标签与实体后数非空白字符。
   * 属 utils/HtmlFormatter 的切片，不在本件内重写（避免与后续切片形成第二份实现）。
   */
  private static countReadableTextLength(_content: string | null): number {
    throw new NoStackTraceException(CacheMaintenanceGap.CONTENT_LENGTH
      + '：HtmlFormatter.countReadableTextLength 未转写（上游 utils/HtmlFormatter.kt:233，依赖 Jsoup 解标签/实体）');
  }

  /**
   * TODO(依赖缺口 BMC-GAP-2)：上游 BookChapterDao.upWordCount(bookUrl, chapterUrl, wordCount)。
   * 产品 data/dao/BookChapterDao.ets 只有 insert / getChapterList / getChapter / delByBook /
   * getChapterCacheInfoList，没有这条 UPDATE。
   */
  private async upChapterWordCount(_bookUrl: string, _chapterUrl: string, _wordCount: string): Promise<void> {
    throw new NoStackTraceException(CacheMaintenanceGap.CHAPTER_UP_WORD_COUNT
      + '：BookChapterDao.upWordCount(bookUrl, chapterUrl, wordCount) 未转写');
  }

  // ---- 缓存管理页的读取/删除面（上游 BookHelp 的同名成员） ---------------------

  /**
   * 上游 BookHelp.getChapterFiles(book)（BookHelp.kt:751-770）：书缓存目录下的文件名集合
   * —— 目录条目（新布局的章节子目录）展开成其中的文件名，文件条目直接取名字。
   *
   * 与上游的差异：上游开头会 FileUtils.createFolderIfNotExist 先把书目录建出来；
   * 本方法只读不建目录（缓存管理页扫一遍不该产生副作用）。
   */
  async getCachedFileNames(book: Book): Promise<string[]> {
    const names: string[] = [];
    if (isLocalTxt(book)) {
      return names;
    }
    const entries: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(this.bookDir(book));
    if (entries === null) {
      return names;
    }
    const seen: Set<string> = new Set<string>();
    for (const entry of entries) {
      if (entry.isDirectory) {
        const children: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(entry.path);
        if (children !== null) {
          for (const child of children) {
            if (!seen.has(child.name)) {
              seen.add(child.name);
              names.push(child.name);
            }
          }
        }
      } else if (!seen.has(entry.name)) {
        seen.add(entry.name);
        names.push(entry.name);
      }
    }
    return names;
  }

  /**
   * 波 3（issue #140）：上游 BookHelp.getChapterContentFile 的公开化（管理屏写面与扫描面共用
   * 同一份布局规则；chapterContentFile 原为 private，供 CacheBook 正文落盘端口复用）。
   */
  chapterContentFilePath(book: Book, chapter: BookChapter): string {
    return this.chapterContentFile(book, chapter);
  }

  /** 波 3：上游 BookHelp.hasContent 的公开入口（CacheSavePort 装配要求；转发私有判定） */
  hasChapterContentFile(book: Book, chapter: BookChapter): boolean {
    return this.hasChapterContent(book, chapter);
  }

  /**
   * 波 3：上游 BookHelp.saveText(book, chapter, content) 的正文面（BookHelp.kt:843）——
   * 建章节目录 → 写 .nb；空正文按上游语义视为删除（不写空文件）。图片面未转写（C 类，见 CacheBook）。
   */
  saveChapterText(book: Book, chapter: BookChapter, content: string): void {
    if (content.length === 0) {
      FileUtils.delete(this.chapterContentFile(book, chapter), true);
      return;
    }
    const file: string = this.chapterContentFile(book, chapter);
    FileUtils.createFolderIfNotExist(file.substring(0, file.lastIndexOf('/')));
    const file2 = fs.openSync(file, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file2.fd, content);
    } finally {
      fs.closeSync(file2);
    }
  }

  /** 上游 BookHelp.countCachedChapters(book)（BookHelp.kt:775-779）：卷标题恒算已缓存，其余看正文文件 */
  async countCachedChapters(book: Book): Promise<number> {
    const chapters: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
    let count: number = 0;
    for (const chapter of chapters) {
      if (chapter.isVolume || this.hasChapterContent(book, chapter)) {
        count++;
      }
    }
    return count;
  }

  /** 上游 BookHelp.hasContent(book, bookChapter)（BookHelp.kt:789-797）的公开入口：逐章判「已缓存」 */
  isChapterContentCached(book: Book, chapter: BookChapter): boolean {
    return this.hasChapterContent(book, chapter);
  }

  /**
   * 本端平台补充（无上游同名方法）：单章已缓存正文文件的字节数，供 cache.chapters 逐章大小投影。
   * 卷标题/未缓存/无文件 → 0；取正文文件（新布局优先、历史布局兜底，同 hasChapterContent 的 cachedChapterContentFile）。
   * 仅正文面：章节目录内图片缓存未移植，不计入。
   */
  chapterCacheBytes(book: Book, chapter: BookChapter): number {
    if (chapter.isVolume) {
      return 0;
    }
    const file: string = this.cachedChapterContentFile(book, chapter);
    const entry: CacheEntry | null = BookCacheMaintenanceRepositoryImpl.entryAt(file);
    return entry === null || entry.isDirectory ? 0 : entry.size;
  }

  /** 整本书缓存目录的字节数（上游 CacheMaintenance 的 File.length() 递归求同口径） */
  bookCacheBytes(book: Book): number {
    const entries: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(this.bookDir(book));
    if (entries === null) {
      return 0;
    }
    let total: number = 0;
    for (const entry of entries) {
      total += BookCacheMaintenanceRepositoryImpl.lengthOf(entry);
    }
    return total;
  }

  /**
   * 上游 BookHelp.delContent(book, bookChapter) 的正文面：
   * 删新布局文件 → 删历史布局文件 → 删空的章节目录（目录里还有图片时删不掉，不误删）。
   * 上游返回 Unit，本端返回「是否真的删到了东西」供页面提示，是签名差异不是语义放宽。
   * 未接线：上游末尾的 ContentProcessor.invalidateSemanticContent（产品
   * help/book/ContentProcessor.ets 没有该方法，语义缓存也未移植）。
   */
  deleteChapterContent(book: Book, chapter: BookChapter): boolean {
    const current: string = this.chapterContentFile(book, chapter);
    let deleted: boolean = BookCacheMaintenanceRepositoryImpl.removeFileIfExists(current);
    if (BookCacheMaintenanceRepositoryImpl.removeFileIfExists(this.legacyChapterContentFile(book, chapter))) {
      deleted = true;
    }
    const slash: number = current.lastIndexOf('/');
    if (slash > 0) {
      BookCacheMaintenanceRepositoryImpl.removeDirIfEmpty(current.substring(0, slash));
    }
    return deleted;
  }

  // ---- BookHelp 的两个缓存目录边界（上游 BookHelp.kt:123-157） -----------------

  /**
   * 上游 BookHelp.clearCache(book)（BookHelp.kt:123-126）+ deleteImageCacheDirectory(128-133)：
   * 删 <book_cache>/<书目录>，并按上游回调的判据校验「删完确实不存在」（!it.exists()）。
   *
   * 与上游的差异（C 类）：上游走 imageFiles.deleteIfIdle(...)，缓存正被读图/下载占用时排队
   * 延后删；本端没有 imageFiles 队列（图片缓存子系统未移植），这里立即删 —— 与
   * BookCacheMaintenanceRepository:99-106 记录的「产品当前没有任何并发写缓存目录的一方」
   * 同一前提。该前提失效（下载/读图开始写缓存）时必须补队列，否则可能删到正在写的目录。
   */
  clearBookCacheDir(book: Book): boolean {
    const dir: string = this.bookDir(book);
    FileUtils.delete(dir, true);
    return !BookCacheMaintenanceRepositoryImpl.exists(dir);
  }

  /**
   * 上游 BookHelp.updateCacheFolder(oldBook, newBook)（BookHelp.kt:135-157）。
   *
   *   目录名相同            → 直接返回（上游 :138 的 if (oldFolderName == newFolderName) return）
   *   旧目录不存在且无挂起   → 无事可做（上游 :151 的条件不成立）
   *   否则 FileUtils.move   → = File.renameTo（上游 :152，utils/FileUtils.kt rename = src.renameTo(tar)）
   *
   * **目标已存在怎么办**：上游不处理 —— renameTo 对非空目标目录直接失败，成功替换空目录；
   * 失败时上游把 (source→target) 塞进 pendingImageCacheMoves 等下次重试（:154-155），
   * 从不删除/覆盖已存在的目标。本端没有 pending 队列，故失败时保留旧目录并返回 false，
   * 绝不为了「迁移成功」而清掉目标目录。
   *
   * 返回 true = 已改名或本来就无需改名；false = 旧目录不在（无需迁移）或改名失败（旧目录保留）。
   */
  moveBookCacheDir(oldBook: Book, newBook: Book): boolean {
    const oldName: string = getBookFolderNameNoCache(oldBook);
    const newName: string = getBookFolderNameNoCache(newBook);
    if (oldName === newName) {
      return true;
    }
    const source: string = this.bookCacheRoot + '/' + oldName;
    if (!BookCacheMaintenanceRepositoryImpl.exists(source)) {
      return false;
    }
    return FileUtils.move(source, this.bookCacheRoot + '/' + newName);
  }

  // ---- 文件系统小工具（上游 java.io.File 的等价物） ----------------------------

  /** 上游 File.listFiles()：目录不存在/不可读返回 null（与空目录区分开） */
  private static listEntries(dir: string): CacheEntry[] | null {
    let names: string[];
    try {
      names = fs.listFileSync(dir);
    } catch (error) {
      return null;
    }
    const entries: CacheEntry[] = [];
    for (const name of names) {
      const entry: CacheEntry | null = BookCacheMaintenanceRepositoryImpl.entryAt(dir + '/' + name, name);
      if (entry !== null) {
        entries.push(entry);
      }
    }
    return entries;
  }

  /** 单个条目的属性；不存在或 stat 失败返回 null（上游 listFiles 不会列出这种条目） */
  private static entryAt(path: string, name?: string): CacheEntry | null {
    let entryName: string = name === undefined ? path : name;
    if (name === undefined) {
      const index: number = path.lastIndexOf('/');
      entryName = index >= 0 ? path.substring(index + 1) : path;
    }
    try {
      const stat = fs.statSync(path);
      const isDirectory: boolean = stat.isDirectory();
      const entry: CacheEntry = {
        name: entryName,
        path: path,
        isDirectory: isDirectory,
        size: isDirectory ? 0 : stat.size
      };
      return entry;
    } catch (error) {
      return null;
    }
  }

  private static exists(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (error) {
      return false;
    }
  }

  private static isFile(path: string): boolean {
    try {
      return fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  /** 上游 File.delete() for a file：只删文件，不碰目录 */
  private static removeFileIfExists(path: string): boolean {
    if (!BookCacheMaintenanceRepositoryImpl.isFile(path)) {
      return false;
    }
    try {
      fs.unlinkSync(path);
      return true;
    } catch (error) {
      return false;
    }
  }

  /** 上游 file.parentFile?.delete()：目录非空时不删（章节目录里还有图片就保留） */
  private static removeDirIfEmpty(dir: string): boolean {
    const entries: CacheEntry[] | null = BookCacheMaintenanceRepositoryImpl.listEntries(dir);
    if (entries === null || entries.length > 0) {
      return false;
    }
    try {
      fs.rmdirSync(dir);
      return true;
    } catch (error) {
      return false;
    }
  }

  /** 上游 File.readText()：原样读取，不做 trim（正文首尾空白参与字数统计） */
  private static readTextNoTrim(path: string): string {
    try {
      return fs.readTextSync(path, { encoding: 'utf-8' });
    } catch (error) {
      return '';
    }
  }

  /** 上游 String.isNullOrBlank()（Kotlin 空白含 Unicode 空白，trim 覆盖同类字符） */
  private static isNullOrBlank(value: string | null): boolean {
    if (value === null) {
      return true;
    }
    return value.trim().length === 0;
  }

  /** 上游 substringBeforeLast(delimiter)：找不到分隔符时返回原串 */
  private static substringBeforeLast(text: string, delimiter: string): string {
    const index: number = text.lastIndexOf(delimiter);
    if (index < 0) {
      return text;
    }
    return text.substring(0, index);
  }
}
