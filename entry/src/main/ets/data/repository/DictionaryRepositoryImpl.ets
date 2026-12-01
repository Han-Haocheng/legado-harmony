import { Book } from '../entities/Book';
import { DictPair } from '../../domain/model/TranslationModels';
import { TranslationDictionaryPolicy } from '../../domain/model/TranslationDictionaryPolicy';
import { getBookFolderNameNoCache } from '../../help/book/BookExtensions';
import { FileUtils } from '../../utils/FileUtils';

/**
 * DictionaryRepositoryImpl —— 上游 data/repository/DictionaryRepositoryImpl.kt（97 行，3 个 gateway 方法 +
 * 3 个私有助手 + companion）逐项复刻。
 *
 * 存储形态照上游：<书缓存根>/<书籍目录名>/translation_dictionary.json（整本一个 JSON 文件）。
 *
 * 缓存根目录（C 类偏差，必须登记）：上游 getDictFile 用 BookHelp.cachePath，
 * 而 BookHelp.kt:79/90 的 cachePath = FileUtils.getPath(appCtx.externalFiles, "book_cache")，即
 * **Android getExternalFilesDir(null)/book_cache**（持久化目录，不是 getCacheDir()）。
 * 鸿蒙端没有 externalFilesDir 对应物，取 app 沙箱的持久化目录：
 *   书缓存根 = context.filesDir + '/book_cache'
 * 与 data/repository/CoverAlbumRepository.ets:87-88 对 (getExternalFilesDir(null) ?: filesDir) 的映射同口径，
 * 也保证与 BookCacheMaintenanceRepository 扫的是同一批目录（两者必须注入同一个书缓存根）。
 * 替身可证范围：目录持久性、私有性、按书散列的子目录布局与上游一致，不随系统低存储清理。
 * 替身失效范围：上游 externalFilesDir 可在「应用卸载而外部存储保留」时残留，本端随应用数据一起清除。
 *
 * TODO(缺 domain/gateway/DictionaryGateway)：上游 domain/gateway/DictionaryGateway.kt 有 3 个方法
 *   （getBookDictionaries / mergeDiscoveredPairs / clearBookDictionary，全部同步返回 BookDictionary）。
 *   产品没有该文件，只有 domain/usecase/TranslateChapterUseCase.ets 里内联的一份**签名不同**的副本
 *   （DictionaryBundle + Promise + mergeDiscoveredPairs 返回 void，缺 clearBookDictionary），
 *   故本类不 implements（按上游语义写，等 Lead 统一收口 gateway 后再挂上）。
 *
 * 形态映射（平台差异，逐条）：
 *   1) 上游同步方法（synchronized + File/Gson）-> Promise。ArkTS 没有 JVM 对象监视器，用「按书键的 FIFO
 *      串行队列」替代 synchronized(getBookLock(book))：键仍是词典文件路径，同一本书的读-改-写不会交错。
 *   2) Gson -> JSON.stringify / JSON.parse 后逐字段装回 BookDictionary（字段名、顺序与 Gson 输出一致，
 *      null 值不落键，与 Gson 默认 serializeNulls=false 同义）。
 *   3) java.nio.file.Files.move(ATOMIC_MOVE) + AtomicMoveNotSupportedException 退回 REPLACE_EXISTING ->
 *      FileUtils.writeTextAtomic（同目录 .tmp + rename，rename 失败退回直写），语义相同。
 *      实现差异：上游临时文件名随机（File.createTempFile），本端固定 <目标>.tmp；书级锁保证没有并发写者。
 *   4) java.io.File -> 路径字符串 + @kit.CoreFileKit（本端既有写法见 TranslationCacheRepositoryImpl.ets）。
 */

/**
 * 上游 domain/model/TranslationModels.kt:19 的 data class BookDictionary(bookUrl, pairs, updatedAt)。
 *
 * TODO(缺 domain/model/BookDictionary)：上游该类与 DictPair / TextChunk 同在 TranslationModels.kt，
 *   产品 domain/model/TranslationModels.ets 只落了 TextChunk 与 DictPair，没有 BookDictionary；
 *   这里就地声明（字段名/顺序/默认值与上游一致），等模型补进 TranslationModels.ets 后改 import、
 *   删掉本声明（同 BookDomainRepositoryImpl 收口接口的做法）。
 */
export class BookDictionary {
  readonly bookUrl: string;
  /** 上游 List<DictPair> = emptyList()；Gson 反序列化可能为 null，mergeDiscoveredPairs 里用 ?: 兜底 */
  readonly pairs: DictPair[];
  readonly updatedAt: number;

  constructor(bookUrl: string, pairs: DictPair[] = [], updatedAt: number = Date.now()) {
    this.bookUrl = bookUrl;
    this.pairs = pairs;
    this.updatedAt = updatedAt;
  }

  /** 上游 data class copy(pairs = ..., updatedAt = ...)：bookUrl 不变 */
  copy(pairs: DictPair[], updatedAt: number): BookDictionary {
    return new BookDictionary(this.bookUrl, pairs, updatedAt);
  }
}

/**
 * 上游 private companion object 里的 ConcurrentHashMap<String, Any> + synchronized(lock) 的等价物。
 * 一条按书键（词典文件绝对路径）的 FIFO 串行队列：同一本书的操作排队执行，不同书互不阻塞。
 */
class BookDictionaryLock {
  /** 上一个持有者结束后才放行下一个（Promise 链即等待队列） */
  private tail: Promise<void> = Promise.resolve();

  async run<T>(block: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = this.tail;
    let release: () => void = (): void => {};
    this.tail = new Promise<void>((resolve: () => void): void => {
      release = resolve;
    });
    await previous;
    try {
      return await block();
    } finally {
      release();
    }
  }
}

export class DictionaryRepositoryImpl {
  private static readonly DICT_FILE_NAME: string = 'translation_dictionary.json';
  /** 上游 bookLocks = ConcurrentHashMap<String, Any>()，键是 getDictFile(book).absolutePath */
  private static readonly bookLocks: Map<string, BookDictionaryLock> = new Map<string, BookDictionaryLock>();

  /** 上游 BookHelp.cachePath（= <externalFiles>/book_cache，见类注释「缓存根目录」） */
  private readonly bookCacheRoot: string;

  constructor(bookCacheRoot: string) {
    this.bookCacheRoot = bookCacheRoot;
  }

  /** 上游 private fun getDictFile(book): File = File(File(BookHelp.cachePath, book.getFolderName()), DICT_FILE_NAME) */
  private getDictFile(book: Book): string {
    return DictionaryRepositoryImpl.bookDir(this.bookCacheRoot, book) + '/' + DictionaryRepositoryImpl.DICT_FILE_NAME;
  }

  /** 上游 private fun getBookLock(book): Any = bookLocks.computeIfAbsent(getDictFile(book).absolutePath) { Any() } */
  private getBookLock(book: Book): BookDictionaryLock {
    const key: string = this.getDictFile(book);
    const existing: BookDictionaryLock | undefined = DictionaryRepositoryImpl.bookLocks.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const created: BookDictionaryLock = new BookDictionaryLock();
    DictionaryRepositoryImpl.bookLocks.set(key, created);
    return created;
  }

  /** 上游 override fun getBookDictionaries(book): BookDictionary（synchronized 内 readDictionary） */
  async getBookDictionaries(book: Book): Promise<BookDictionary> {
    return await this.getBookLock(book).run<BookDictionary>(async (): Promise<BookDictionary> => {
      return this.readDictionary(book);
    });
  }

  /** 上游 private fun readDictionary(book): BookDictionary（文件不存在/解析失败都回落到空词典，不抛错） */
  private readDictionary(book: Book): BookDictionary {
    const dictFile: string = this.getDictFile(book);
    if (!FileUtils.exist(dictFile)) {
      return new BookDictionary(book.bookUrl);
    }
    try {
      return DictionaryRepositoryImpl.parseDictionary(FileUtils.readText(dictFile), book);
    } catch (error) {
      // 上游 catch(e: Exception) { BookDictionary(book.bookUrl) }：坏文件按空词典处理，不炸调用方
      return new BookDictionary(book.bookUrl);
    }
  }

  /** 上游 override fun mergeDiscoveredPairs(book, newPairs): BookDictionary（合并后无变化就不写盘、不刷新 updatedAt） */
  async mergeDiscoveredPairs(book: Book, newPairs: DictPair[]): Promise<BookDictionary> {
    return await this.getBookLock(book).run<BookDictionary>(async (): Promise<BookDictionary> => {
      const existing: BookDictionary = this.readDictionary(book);
      // 上游 existing.pairs ?: emptyList()（Gson 可能把缺失的 pairs 置 null）
      const existingPairs: DictPair[] = existing.pairs;
      const mergedPairs: DictPair[] =
        TranslationDictionaryPolicy.mergeDiscoveredPairs(existingPairs, newPairs);
      // 上游 mergedPairs == existingPairs：Kotlin List 逐元素 equals（DictPair 是 data class）→ 本端逐字段比较
      if (DictionaryRepositoryImpl.dictPairsEqual(mergedPairs, existingPairs)) {
        return existing;
      }
      const updated: BookDictionary = existing.copy(mergedPairs, Date.now());
      this.saveDictionary(book, updated);
      return updated;
    });
  }

  /**
   * 上游 private fun saveDictionary(book, dictionary)：
   * parentFile?.mkdirs() → createTempFile → writeText → ATOMIC_MOVE（不支持则 REPLACE_EXISTING）→ finally 删临时文件。
   * 本端等价物是 FileUtils.writeTextAtomic（见类注释第 3 条）。
   */
  private saveDictionary(book: Book, dictionary: BookDictionary): void {
    const dictFile: string = this.getDictFile(book);
    FileUtils.writeTextAtomic(dictFile, DictionaryRepositoryImpl.dictionaryToJson(dictionary));
  }

  /** 上游 override fun clearBookDictionary(book)：存在才删（File.delete 对不存在的文件返回 false） */
  async clearBookDictionary(book: Book): Promise<void> {
    await this.getBookLock(book).run<void>(async (): Promise<void> => {
      const dictFile: string = this.getDictFile(book);
      if (FileUtils.exist(dictFile)) {
        FileUtils.delete(dictFile, true);
      }
    });
  }

  // ---- 序列化与目录名 -----------------------------------------------------------

  /** 上游 Book(bookFolderName)：BookHelp.cachePath/<book.getFolderName()>（目录名规则见 getBookFolderNameNoCache） */
  private static bookDir(bookCacheRoot: string, book: Book): string {
    return bookCacheRoot + '/' + getBookFolderNameNoCache(book);
  }

  /**
   * 上游 Gson().toJson(dictionary)：字段顺序与实体声明一致（bookUrl / pairs / updatedAt），
   * 单个词条的字段同样是 original / translation。Gson 默认不 serializeNulls，这里也不落 null 键。
   */
  private static dictionaryToJson(dictionary: BookDictionary): string {
    const pairs: Object[] = [];
    for (const pair of dictionary.pairs) {
      const rawPair: Record<string, Object> = {};
      rawPair['original'] = pair.original;
      rawPair['translation'] = pair.translation;
      pairs.push(rawPair);
    }
    const raw: Record<string, Object> = {};
    raw['bookUrl'] = dictionary.bookUrl;
    raw['pairs'] = pairs;
    raw['updatedAt'] = dictionary.updatedAt;
    return JSON.stringify(raw);
  }

  /**
   * 上游 GSON.fromJson(text, BookDictionary::class.java)。
   * 解析不出（"null" / 坏 JSON）时抛错，由 readDictionary 的 catch 回落成空词典（与上游 NPE 被同一 catch 吃掉等价）。
   *
   * 实现差异：缺 bookUrl 键时取调用方的 book.bookUrl（上游会得到 null；写回时 Gson 省略 null 键，
   * 正常流程两者恒等，故不影响行为）。
   */
  private static parseDictionary(text: string, book: Book): BookDictionary {
    const raw: Record<string, Object> | null = JSON.parse(text) as Record<string, Object> | null;
    if (raw === null) {
      throw new Error('BookDictionary JSON 为 null');
    }
    const bookUrl: string = raw.bookUrl === null || raw.bookUrl === undefined
      ? book.bookUrl : String(raw.bookUrl);
    const pairs: DictPair[] = [];
    const rawPairs: Object | undefined = raw.pairs;
    if (rawPairs !== null && rawPairs !== undefined && Array.isArray(rawPairs)) {
      const items: Object[] = rawPairs as Object[];
      for (const item of items) {
        const rawPair: Record<string, Object> = item as Record<string, Object>;
        pairs.push(new DictPair(String(rawPair.original), String(rawPair.translation)));
      }
    }
    const updatedAt: number = raw.updatedAt === null || raw.updatedAt === undefined
      ? Date.now() : Number(raw.updatedAt);
    return new BookDictionary(bookUrl, pairs, updatedAt);
  }

  /** 上游 mergedPairs == existingPairs（List<DictPair> 的逐元素 equals，DictPair 是 data class） */
  private static dictPairsEqual(left: DictPair[], right: DictPair[]): boolean {
    if (left.length !== right.length) {
      return false;
    }
    for (let index: number = 0; index < left.length; index++) {
      if (left[index].original !== right[index].original
        || left[index].translation !== right[index].translation) {
        return false;
      }
    }
    return true;
  }
}
