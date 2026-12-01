import { fileIo as fs } from '@kit.CoreFileKit';
import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { TranslationCache } from '../entities/TranslationCache';
import { md5Encode, md5Encode16 } from '../../utils/MD5Utils';
import { util } from '@kit.ArkTS';

/**
 * 上游 data/repository/TranslationCacheRepositoryImpl.kt（193 行）—— 翻译缓存（正文整章 + 分块 JSONL）。
 *
 * 文件形态照上游：<缓存根>/<书籍目录>/<章文件名>.<语言>.nb 与 <章文件名>.<语言>.chunks.jsonl。
 *
 * 形状映射（平台差异，逐条）：
 *   1) File → 路径字符串 + @kit.CoreFileKit 的 fileIo（本端既有写法见 help/storage/Backup.ets）。
 *   2) Gson 行级序列化 → JSON.stringify / JSON.parse 后逐字段装回 TranslationCache（字段名与 Gson 输出一致）。
 *   3) 构造参数：上游 cacheDir = File(BookHelp.cachePath)。本端 help/book/BookHelp.ets 没有 cachePath，
 *      改为由装配方注入缓存根目录（语义相同：调用方传下载目录下的缓存文件夹）。
 *   4) 同步文件 API：上游在 withContext(IO) 里做同步 IO；本端 fileIo 的 xxxSync 直接同步调用，
 *      由调用方保证不在 UI 线程做大批量读写（与上游协程切的语义一致）。
 *
 * TODO(缺 Book.getFolderName / Book.getFolderNameNoCache)：上游书籍目录名 = name 去掉 AppPattern.fileNameRegex
 *   后取前 9 个字符 + md5Encode16(bookUrl)。本端 Book 实体没有这两个方法（help/book/BookExtensions.ets 也没有），
 *   这里按同一规则内联实现 bookFolderName()，等实体方法落地后改回调用实体（否则两处规则会漂移）。
 * TODO(缺 constant/AppPattern.fileNameRegex)：本端 AppPattern.ets 没有该正则，这里按上游同名值内联
 *   （字符集 [\\/:*?"<>|.]，含点号），常量入库后改引用。
 * TODO(缺 domain/gateway/TranslationCacheGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 * TODO(缺 File.delete() 的等价语义)：本端统一用 fileIo.unlinkSync + 存在性判断，删除不存在的文件按上游语义视为成功。
 */
export class TranslationCacheRepositoryImpl {
  /** 缓存根目录（上游 BookHelp.cachePath） */
  private readonly cacheDirPath: string;

  constructor(cacheDirPath: string) {
    this.cacheDirPath = cacheDirPath;
  }

  /** 上游 override fun getCacheFile(book, bookChapter, targetLanguage): File */
  getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: string): string {
    const bookFolder: string = this.bookFolderPath(book);
    // 上游 getFileName() 返回 "{index}-{titleMD5}.nb"，去掉 .nb 避免双后缀
    const chapterFileName: string = TranslationCacheRepositoryImpl.stripNbSuffix(bookChapter.getFileName());
    return bookFolder + '/' + chapterFileName + '.' + targetLanguage + '.nb';
  }

  /** 上游 private fun getChunkFile(book, bookChapter, targetLanguage): File */
  private getChunkFile(book: Book, bookChapter: BookChapter, targetLanguage: string): string {
    const bookFolder: string = this.bookFolderPath(book);
    const chapterFileName: string = TranslationCacheRepositoryImpl.stripNbSuffix(bookChapter.getFileName());
    return bookFolder + '/' + chapterFileName + '.' + targetLanguage + '.chunks.jsonl';
  }

  /** 上游 override suspend fun readTranslation(book, chapter, lang): String?（文件不存在或空内容 → null） */
  async readTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<string | null> {
    const cacheFile: string = this.getCacheFile(book, bookChapter, targetLanguage);
    if (!TranslationCacheRepositoryImpl.exists(cacheFile)) {
      return null;
    }
    const content: string = TranslationCacheRepositoryImpl.readText(cacheFile);
    return content.length === 0 ? null : content;
  }

  /** 上游 override suspend fun writeTranslation(book, chapter, lang, content)（父目录先 mkdirs） */
  async writeTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string, content: string): Promise<void> {
    const cacheFile: string = this.getCacheFile(book, bookChapter, targetLanguage);
    TranslationCacheRepositoryImpl.ensureParentDir(cacheFile);
    TranslationCacheRepositoryImpl.writeText(cacheFile, content);
  }

  /** 上游 override suspend fun deleteTranslation(book, chapter, lang)：删缓存文件 + 该章分块缓存 */
  async deleteTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<void> {
    TranslationCacheRepositoryImpl.deleteIfExists(this.getCacheFile(book, bookChapter, targetLanguage));
    await this.clearChunkCacheForChapter(book, bookChapter, targetLanguage);
  }

  /** 上游 override suspend fun deleteTranslationForBook(book, lang)：删该书目录下所有 .<lang>.nb + 该书分块缓存 */
  async deleteTranslationForBook(book: Book, targetLanguage: string): Promise<void> {
    const bookFolder: string = this.bookFolderPath(book);
    if (TranslationCacheRepositoryImpl.exists(bookFolder)) {
      const names: string[] = TranslationCacheRepositoryImpl.listFiles(bookFolder);
      const suffix: string = '.' + targetLanguage + '.nb';
      for (let i: number = 0; i < names.length; i++) {
        if (names[i].endsWith(suffix)) {
          TranslationCacheRepositoryImpl.deleteIfExists(bookFolder + '/' + names[i]);
        }
      }
    }
    await this.clearChunkCacheForBook(book, targetLanguage);
  }

  /** 上游 override suspend fun deleteAllTranslation()：只清全部分块缓存（整章 .nb 不在此处删） */
  async deleteAllTranslation(): Promise<void> {
    await this.clearAllChunkCache();
  }

  /** 上游 override fun getTranslationCacheSize(): Long：遍历书籍目录下 .nb（名字里含 "."）累加字节 */
  getTranslationCacheSize(): number {
    let totalSize: number = 0;
    if (!TranslationCacheRepositoryImpl.exists(this.cacheDirPath)) {
      return 0;
    }
    const bookFolders: string[] = TranslationCacheRepositoryImpl.listFiles(this.cacheDirPath);
    for (let i: number = 0; i < bookFolders.length; i++) {
      const folder: string = this.cacheDirPath + '/' + bookFolders[i];
      if (!TranslationCacheRepositoryImpl.isDirectory(folder)) {
        continue;
      }
      const names: string[] = TranslationCacheRepositoryImpl.listFiles(folder);
      for (let j: number = 0; j < names.length; j++) {
        const name: string = names[j];
        if (name.endsWith('.nb') && name.indexOf('.') >= 0) {
          totalSize += TranslationCacheRepositoryImpl.fileSize(folder + '/' + name);
        }
      }
    }
    return totalSize;
  }

  /** 上游 override fun computeContentHash(content): String = MD5Utils.md5Encode(content) */
  computeContentHash(content: string): string {
    return md5Encode(content);
  }

  /** 上游 override fun computeCacheKey(bookUrl, chapterIndex, chunkIndex, targetLanguage)：四段下划线拼接 */
  computeCacheKey(bookUrl: string, chapterIndex: number, chunkIndex: number, targetLanguage: string): string {
    return bookUrl + '_' + chapterIndex + '_' + chunkIndex + '_' + targetLanguage;
  }

  /** 上游 private suspend fun readAllChunks(...): Map<Int, TranslationCache>（JSONL 逐行解析，坏行跳过） */
  private async readAllChunks(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<Map<number, TranslationCache>> {
    const result: Map<number, TranslationCache> = new Map<number, TranslationCache>();
    const chunkFile: string = this.getChunkFile(book, bookChapter, targetLanguage);
    if (!TranslationCacheRepositoryImpl.exists(chunkFile)) {
      return result;
    }
    const text: string = TranslationCacheRepositoryImpl.readText(chunkFile);
    const lines: string[] = text.split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const chunk: TranslationCache | null = TranslationCacheRepositoryImpl.parseChunk(line);
      if (chunk !== null) {
        result.set(chunk.chunkIndex, chunk);
      }
    }
    return result;
  }

  /** 上游 override suspend fun getCachedChunks(book, chapter, lang, contentHash)：hash 相同且成功，按 chunkIndex 升序 */
  async getCachedChunks(book: Book, bookChapter: BookChapter, targetLanguage: string, contentHash: string): Promise<TranslationCache[]> {
    const all: Map<number, TranslationCache> = await this.readAllChunks(book, bookChapter, targetLanguage);
    const matched: TranslationCache[] = [];
    all.forEach((chunk: TranslationCache) => {
      if (chunk.originalContentHash === contentHash && chunk.isSuccess) {
        matched.push(chunk);
      }
    });
    matched.sort((a: TranslationCache, b: TranslationCache): number => a.chunkIndex - b.chunkIndex);
    return matched;
  }

  /** 上游 override suspend fun getCachedChunk(book, chapter, lang, chunkIndex): TranslationCache? */
  async getCachedChunk(book: Book, bookChapter: BookChapter, targetLanguage: string, chunkIndex: number): Promise<TranslationCache | null> {
    const all: Map<number, TranslationCache> = await this.readAllChunks(book, bookChapter, targetLanguage);
    const chunk: TranslationCache | undefined = all.get(chunkIndex);
    return chunk === undefined ? null : chunk;
  }

  /** 上游 override suspend fun saveChunk(...)：构造 TranslationCache 后以一行 JSON 追加进 JSONL */
  async saveChunk(book: Book, bookChapter: BookChapter, targetLanguage: string, chunkIndex: number,
    originalChunkContent: string, originalContentHash: string, provider: string, status: number,
    translatedContent: string | null, errorMessage: string | null): Promise<void> {
    const chunk: TranslationCache = new TranslationCache();
    chunk.chunkIndex = chunkIndex;
    chunk.originalChunkContent = originalChunkContent;
    chunk.translatedChunkContent = translatedContent;
    chunk.status = status;
    chunk.errorMessage = errorMessage;
    chunk.originalContentHash = originalContentHash;
    chunk.provider = provider;
    const chunkFile: string = this.getChunkFile(book, bookChapter, targetLanguage);
    TranslationCacheRepositoryImpl.ensureParentDir(chunkFile);
    TranslationCacheRepositoryImpl.appendText(chunkFile, TranslationCacheRepositoryImpl.chunkToJson(chunk) + '\n');
  }

  /** 上游 override suspend fun clearChunkCacheForChapter(book, chapter, lang) */
  async clearChunkCacheForChapter(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<void> {
    TranslationCacheRepositoryImpl.deleteIfExists(this.getChunkFile(book, bookChapter, targetLanguage));
  }

  /** 上游 override suspend fun clearChunkCacheForBook(book, lang)：删该书目录下所有 .<lang>.chunks.jsonl */
  async clearChunkCacheForBook(book: Book, targetLanguage: string): Promise<void> {
    const bookFolder: string = this.bookFolderPath(book);
    if (!TranslationCacheRepositoryImpl.exists(bookFolder)) {
      return;
    }
    const names: string[] = TranslationCacheRepositoryImpl.listFiles(bookFolder);
    const suffix: string = '.' + targetLanguage + '.chunks.jsonl';
    for (let i: number = 0; i < names.length; i++) {
      if (names[i].endsWith(suffix)) {
        TranslationCacheRepositoryImpl.deleteIfExists(bookFolder + '/' + names[i]);
      }
    }
  }

  /** 上游 override suspend fun clearAllChunkCache()：缓存根下所有书籍目录里的 *.chunks.jsonl */
  async clearAllChunkCache(): Promise<void> {
    if (!TranslationCacheRepositoryImpl.exists(this.cacheDirPath)) {
      return;
    }
    const bookFolders: string[] = TranslationCacheRepositoryImpl.listFiles(this.cacheDirPath);
    for (let i: number = 0; i < bookFolders.length; i++) {
      const folder: string = this.cacheDirPath + '/' + bookFolders[i];
      if (!TranslationCacheRepositoryImpl.isDirectory(folder)) {
        continue;
      }
      const names: string[] = TranslationCacheRepositoryImpl.listFiles(folder);
      for (let j: number = 0; j < names.length; j++) {
        if (names[j].endsWith('.chunks.jsonl')) {
          TranslationCacheRepositoryImpl.deleteIfExists(folder + '/' + names[j]);
        }
      }
    }
  }

  // ---- 内部：目录名与文件 IO -------------------------------------------------

  /** 上游 Book.getFolderName()：name 去非法字符取前 9 位 + md5Encode16(bookUrl)（见类注释 TODO） */
  private bookFolderPath(book: Book): string {
    const safeName: string = book.name.replace(TranslationCacheRepositoryImpl.FILE_NAME_REGEX, '');
    const prefix: string = safeName.substring(0, Math.min(9, safeName.length));
    return this.cacheDirPath + '/' + prefix + md5Encode16(book.bookUrl);
  }

  /** 上游 AppPattern.fileNameRegex = Regex("[\\\\/:*?\"<>|.]")（含点号；见类注释 TODO） */
  private static readonly FILE_NAME_REGEX: RegExp = /[\\/:*?"<>|.]/g;

  /** 上游 getFileName() 带 ".nb" 后缀，这里去掉（避免 .nb.nb） */
  private static stripNbSuffix(fileName: string): string {
    return fileName.endsWith('.nb') ? fileName.substring(0, fileName.length - 3) : fileName;
  }

  private static exists(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 文件字节数（fileIo.statSync().size） */
  private static fileSize(path: string): number {
    return fs.statSync(path).size;
  }

  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (err) {
      return false;
    }
  }

  private static listFiles(dir: string): string[] {
    try {
      return fs.listFileSync(dir);
    } catch (err) {
      return [];
    }
  }

  private static readText(path: string): string {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const size: number = fs.statSync(path).size;
      if (size <= 0) {
        return '';
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fs.readSync(file.fd, buffer);
      return bufferToString(buffer, readLen);
    } finally {
      fs.closeSync(file);
    }
  }

  private static writeText(path: string, content: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, content);
    } finally {
      fs.closeSync(file);
    }
  }

  private static appendText(path: string, content: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.APPEND);
    try {
      fs.writeSync(file.fd, content);
    } finally {
      fs.closeSync(file);
    }
  }

  private static deleteIfExists(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (err) {
      // 上游 File.delete() 对不存在的文件也返回 false 而不抛错，这里同样吞掉
    }
  }

  private static ensureParentDir(filePath: string): void {
    const index: number = filePath.lastIndexOf('/');
    if (index <= 0) {
      return;
    }
    const dir: string = filePath.substring(0, index);
    try {
      fs.mkdirSync(dir, true);
    } catch (err) {
      // 已存在即忽略
    }
  }

  /**
   * 上游 Gson().toJson(TranslationCache)：字段顺序与实体声明一致，字段名即 Gson 默认名。
   * Gson 默认不 serializeNulls ⇒ 可空字段为 null 时该键缺失（不是 "key":null，也不是空串）；
   * parseChunk 侧对 null / undefined 双判，所以键缺失与旧写法在解析上等价，但字节形态回到上游行为。
   */
  private static chunkToJson(chunk: TranslationCache): string {
    const raw: Record<string, Object> = {};
    raw['chunkIndex'] = chunk.chunkIndex;
    raw['originalChunkContent'] = chunk.originalChunkContent;
    // ArkTS 不窄化属性访问：先落局部变量再判空，避免三元仍被推断成 string | null
    const translated: string | null = chunk.translatedChunkContent;
    if (translated !== null) {
      raw['translatedChunkContent'] = translated;
    }
    raw['status'] = chunk.status;
    const errorMessage: string | null = chunk.errorMessage;
    if (errorMessage !== null) {
      raw['errorMessage'] = errorMessage;
    }
    raw['originalContentHash'] = chunk.originalContentHash;
    raw['provider'] = chunk.provider;
    return JSON.stringify(raw);
  }

  /** 上游 Gson().fromJson(line, TranslationCache::class.java)；坏行返回 null（调用方跳过） */
  private static parseChunk(line: string): TranslationCache | null {
    try {
      const raw: Record<string, Object> = JSON.parse(line) as Record<string, Object>;
      const chunk: TranslationCache = new TranslationCache();
      chunk.chunkIndex = Number(raw.chunkIndex);
      chunk.originalChunkContent = String(raw.originalChunkContent);
      chunk.translatedChunkContent = raw.translatedChunkContent === null || raw.translatedChunkContent === undefined
        ? null : String(raw.translatedChunkContent);
      chunk.status = Number(raw.status);
      chunk.errorMessage = raw.errorMessage === null || raw.errorMessage === undefined ? null : String(raw.errorMessage);
      chunk.originalContentHash = String(raw.originalContentHash);
      chunk.provider = String(raw.provider);
      return chunk;
    } catch (err) {
      return null;
    }
  }
}

/** ArrayBuffer 按 UTF-8 解码（fileIo.readSync 读出来的字节） */
function bufferToString(buffer: ArrayBuffer, byteLength: number): string {
  const bytes: Uint8Array = new Uint8Array(buffer, 0, byteLength);
  let text: string = '';
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}
