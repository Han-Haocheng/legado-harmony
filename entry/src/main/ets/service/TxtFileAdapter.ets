import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Book } from '../data/entities/Book';
import { TxtTocRule } from '../data/entities/TxtTocRule';
import { Logger } from '../utils/AppLog';
import { AppModule } from '../di/AppModule';
import { compileRuleRegex } from '../utils/JavaRegexCompat';
import { DefaultData } from '../help/DefaultData';
import { InputStream } from './localBook/Utils';
import { TextFile } from '../model/localBook/TextFile';

/** bookUrl 的 file:// 前缀 */
const FILE_PREFIX: string = 'file://';
/** 探测编码时读取的字节数：够分辨 UTF-8 / GBK，又不至于把大文件读两遍 */
const DETECT_SAMPLE_BYTES: number = 64 * 1024;
/** 每次 fileIo.readSync 的临时缓冲，避免为 8MB 的 txtBuffer 再分配一块同样大的 ArrayBuffer */
const READ_CHUNK_BYTES: number = 256 * 1024;
/**
 * 无目录分章时每节的最大字数（上游 ReadSettings.maxLengthWithNoToc 的默认值）。
 * 鸿蒙端 model/ReadBookConfig 还没有对应字段，等设置接进来后改这里即可。
 */
const DEFAULT_MAX_LENGTH_WITH_NO_TOC: number = 3000;
const BOM_UTF8_0: number = 0xef;
const BOM_UTF8_1: number = 0xbb;
const BOM_UTF8_2: number = 0xbf;
const BOM_UTF16LE_0: number = 0xff;
const BOM_UTF16LE_1: number = 0xfe;
const BOM_UTF16BE_0: number = 0xfe;
const BOM_UTF16BE_1: number = 0xff;
const REPLACEMENT: string = '\uFFFD';

/**
 * 文件字节流：java.io.FileInputStream 用到的 read / skip / available / close 的最小等价物。
 *
 * 继承翻译产物 `localBook/Utils.ets` 的 InputStream 只为满足 TextFile 构造参数的类型：
 * 那个实现把整本书放在一个 Uint8Array 里，而 TextFile 每次 openStream 都要按需取片段
 * （正文一次最多 8MB 窗口），真把文件整个读进内存既慢又费内存。
 * 基类的 data 留着空数组不再使用，四个方法全部按 fileIo 重写。
 */
class FileInputStream extends InputStream {
  private fd: number;
  private size: number;
  private cursor: number = 0;

  constructor(path: string) {
    super(new Uint8Array(0));
    const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    this.fd = file.fd;
    this.size = fileIo.statSync(path).size;
  }

  /** 与 Java 同口径：len == 0 返回 0；已到 EOF 返回 -1；否则尽量读满 len */
  read(buf: Uint8Array, off: number = 0, len: number = buf.length - off): number {
    if (len === 0) {
      return 0;
    }
    let total: number = 0;
    while (total < len) {
      const remain: number = this.size - this.cursor;
      if (remain <= 0) {
        break;
      }
      const want: number = Math.min(Math.min(len - total, remain), READ_CHUNK_BYTES);
      const chunk: ArrayBuffer = new ArrayBuffer(want);
      const readLen: number = fileIo.readSync(this.fd, chunk, { offset: this.cursor, length: want });
      if (readLen <= 0) {
        break;
      }
      buf.set(new Uint8Array(chunk, 0, readLen), off + total);
      this.cursor += readLen;
      total += readLen;
      if (readLen < want) {
        break;
      }
    }
    return total > 0 ? total : -1;
  }

  skip(n: number): number {
    const step: number = Math.min(n, this.size - this.cursor);
    if (step <= 0) {
      return 0;
    }
    this.cursor += step;
    return step;
  }

  /** TextFile 用剩余字节数算正文缓冲大小，必须是「剩余」而不是文件总大小 */
  available(): number {
    return this.size - this.cursor;
  }

  close(): void {
    fileIo.closeSync(this.fd);
  }
}

/** TextFile 实例 + 它持有的翻译产物 Book（调用方要拿 ref 回写鸿蒙 Book） */
export class TxtFileHandle {
  readonly file: TextFile;
  readonly ref: Book;

  constructor(file: TextFile, ref: Book) {
    this.file = file;
    this.ref = ref;
  }
}

/**
 * TextFile 翻译产物的平台适配层。
 *
 * 上游 TextFile.kt 依赖四个平台边界（见 .refs/textfile-case/README.md §5），这里逐个换成鸿蒙实现：
 *   openStream(book)      → @kit.CoreFileKit 的 fileIo（对齐 LocalBook.getBookInputStream）
 *   detectCharset(bytes)  → util.TextDecoder 启发式（对齐 EncodingDetect.getEncode）
 *   tocRules()            → AppModule.txtTocRules.flowAll()（对齐 txtTocRuleDao.all / observeAll）
 *   maxLengthWithNoToc()  → 阅读设置（对齐 readSettingsGateway.currentSettings.maxLengthWithNoToc）
 *
 * 规则正则仍走 utils/JavaRegexCompat.ets 的 compileRuleRegex：TextFile 内部用 JS 原生 RegExp，
 * 用户规则里的 Java 方言（内联 (?i)、\p{IsHan}、占有量词）直接丢进去会抛错或静默失效。
 */
export class TxtFileAdapter {
  /** TextFile 内部缓存 8MB 正文窗口，全应用共用最近一本，避免按书无限增长 */
  private static cachedFile: TextFile | null = null;
  private static cachedBookUrl: string = '';
  private static cachedRef: Book | null = null;

  /** file:// 沙箱绝对路径 → 绝对路径 */
  static pathOf(bookUrl: string): string {
    if (bookUrl.indexOf(FILE_PREFIX) === 0) {
      return bookUrl.substring(FILE_PREFIX.length);
    }
    return bookUrl;
  }

  /** 对应 LocalBook.getBookInputStream(book) */
  static openStream(book: Book): InputStream {
    return new FileInputStream(TxtFileAdapter.pathOf(book.bookUrl));
  }

  /** 文件字节长度，等价于 java.io.File.length()；读不到返回 -1 */
  static fileSize(book: Book): number {
    try {
      return fileIo.statSync(TxtFileAdapter.pathOf(book.bookUrl)).size;
    } catch (err) {
      Logger.error('TXT 文件不可用: ' + book.bookUrl);
      return -1;
    }
  }

  /**
   * 猜测文件编码，对应上游 EncodingDetect.getEncode（ICU4J 统计检测）。
   *
   * 这里用 BOM + 解码试错：
   *   1. BOM 优先（UTF-8 / UTF-16LE / UTF-16BE）；
   *   2. 能按 UTF-8 解码且没有替换符 → UTF-8（绝大多数中文 TXT）；
   *   3. 能按 GBK 解码 → GBK，再退 GB18030（GBK 的超集，多字节序列更宽松）；
   *   4. 都不行仍按 UTF-8，由 TextDecoder 的替换符兜底。
   *
   * 解码时开 stream 选项：样本尾部被截断的半个字符会留在解码器内部，不会误判成非法序列。
   */
  static detectCharset(bytes: Uint8Array): string {
    const n: number = bytes.length;
    if (n === 0) {
      return 'UTF-8';
    }
    if (n >= 3 && bytes[0] === BOM_UTF8_0 && bytes[1] === BOM_UTF8_1 && bytes[2] === BOM_UTF8_2) {
      return 'UTF-8';
    }
    if (n >= 2 && bytes[0] === BOM_UTF16LE_0 && bytes[1] === BOM_UTF16LE_1) {
      return 'UTF-16LE';
    }
    if (n >= 2 && bytes[0] === BOM_UTF16BE_0 && bytes[1] === BOM_UTF16BE_1) {
      return 'UTF-16BE';
    }
    if (TxtFileAdapter.decodable(bytes, 'utf-8')) {
      return 'UTF-8';
    }
    if (TxtFileAdapter.decodable(bytes, 'gbk')) {
      return 'GBK';
    }
    if (TxtFileAdapter.decodable(bytes, 'gb18030')) {
      return 'GB18030';
    }
    return 'UTF-8';
  }

  /**
   * 按 serialNumber 升序取全部规则（含已禁用），正则已归一化成 JS 可编译的写法。
   *
   * 规则表为空时先落内置规则再返回 —— 对齐上游 TextFile.getTocRules()：
   *   var rules = appDb.txtTocRuleDao.enabled
   *   if (appDb.txtTocRuleDao.count == 0) rules = DefaultData.txtTocRules.apply { insert(...) }.filter { it.enable }
   * 上游把这段写在 TextFile 里（那里能直接拿 appDb）；本端 TextFile 不碰数据库，该分支落在
   * 「tocRules 边界」这一层。缺了它 selectTxtTocRule 拿到空表会返回 null，tocUrl 留空，
   * 整本书退回无规则分章（每 3000 字一段，标题是「第N章(M)」）。
   */
  static async tocRules(): Promise<TxtTocRule[]> {
    let rows: TxtTocRule[] = [];
    try {
      rows = await TxtFileAdapter.ensureDefaultTocRules();
    } catch (err) {
      Logger.error('读取 TXT 分章规则失败: ' + (err as Error).message);
      return [];
    }
    const rules: TxtTocRule[] = [];
    for (let i = 0; i < rows.length; i++) {
      const row: TxtTocRule = rows[i];
      const chapterRule: string | null = TxtFileAdapter.normalizeRule(row.chapterRule);
      if (chapterRule === null) {
        // 对应上游 onInvalidPattern：AppLog.put("TXT目录规则正则语法错误:...")
        Logger.warn('TXT 目录规则正则语法错误，已跳过: ' + row.name);
        continue;
      }
      const volumeRule: string | null = TxtFileAdapter.normalizeRule(row.volumeRule);
      rules.push(new TxtTocRule(
        row.id,
        row.name,
        chapterRule,
        volumeRule === null ? '' : volumeRule,
        row.example,
        row.serialNumber,
        row.enable
      ));
    }
    return rules;
  }

  /**
   * 取全部规则；规则表为空时先把 DefaultData.txtTocRules 落库再返回（幂等）。
   * 对应上游 DefaultData.txtTocRules.apply { appDb.txtTocRuleDao.insert(*this.toTypedArray()) }；
   * 单条写失败只记日志，不影响返回（上游 runCatching 语义）。
   */
  static async ensureDefaultTocRules(): Promise<TxtTocRule[]> {
    const rows: TxtTocRule[] = await AppModule.txtTocRules.flowAll();
    if (rows.length > 0) {
      return rows;
    }
    const defaults: TxtTocRule[] = DefaultData.txtTocRules();
    for (let i = 0; i < defaults.length; i++) {
      try {
        await AppModule.txtTocRules.insert(defaults[i]);
      } catch (err) {
        Logger.error('写入内置 TXT 分章规则失败: ' + defaults[i].name + ' / ' + (err as Error).message);
      }
    }
    Logger.info('TXT 分章规则表为空，已写入 ' + defaults.length + ' 条内置规则');
    return defaults;
  }

  /**
   * 无目录分章时每节的最大字数。
   *
   * 上游读 readSettingsGateway.currentSettings.maxLengthWithNoToc（ReadSettings 默认 3000）；
   * 鸿蒙端 model/ReadBookConfig 暂无该字段（改 model/ 不在本次集成范围内），先沿用上游默认值。
   * 接入设置后：await AppModule.settings.loadReadConfig() 取出字段替换这里。
   */
  static maxLengthWithNoToc(): number {
    return DEFAULT_MAX_LENGTH_WITH_NO_TOC;
  }

  /**
   * 取（或新建）这本书对应的 TextFile。
   * rules 为 null 表示只读正文，不参与分章，可以直接复用上一次的实例（连带 8MB 正文窗口）。
   */
  static textFileFor(book: Book, rules: TxtTocRule[] | null): TxtFileHandle {
    const cached: TextFile | null = TxtFileAdapter.cachedFile;
    if (rules === null && cached !== null && TxtFileAdapter.cachedBookUrl === book.bookUrl &&
      TxtFileAdapter.cachedRef !== null) {
      TxtFileAdapter.syncRef(TxtFileAdapter.cachedRef, book);
      return new TxtFileHandle(cached, TxtFileAdapter.cachedRef);
    }
    const ref: Book = TxtFileAdapter.refBook(book);
    if (rules === null && ref.charset === null) {
      // 只读正文的路径不会像 getChapterList 那样探测编码，老书（charset 为空）会按 UTF-8 解出乱码。
      // 这里补一次采样探测，结果先只写到内存里的 book，等下次解析目录/更新书籍时随整行落库。
      const name: string = TxtFileAdapter.detectCharset(TxtFileAdapter.readHead(book, DETECT_SAMPLE_BYTES));
      ref.charset = name;
      book.charset = name;
    }
    const bookUrl: string = book.bookUrl;
    const file: TextFile = new TextFile(
      ref,
      (): InputStream => new FileInputStream(TxtFileAdapter.pathOf(bookUrl)),
      rules === null ? [] : rules,
      TxtFileAdapter.maxLengthWithNoToc(),
      (bytes: Uint8Array): string => TxtFileAdapter.detectCharset(bytes)
    );
    TxtFileAdapter.cachedFile = file;
    TxtFileAdapter.cachedBookUrl = bookUrl;
    TxtFileAdapter.cachedRef = ref;
    return new TxtFileHandle(file, ref);
  }

  /** 把已经存进 book 的规则字符串归一化成 TextFile 能编译的写法；不可用时清空以触发重新探测 */
  static sanitizeTocUrl(book: Book): void {
    const normalized: string | null = TxtFileAdapter.normalizeRule(book.tocUrl);
    if (normalized === null) {
      Logger.warn('已有 TXT 目录规则无法编译，改为重新探测: ' + book.tocUrl);
      book.tocUrl = '';
      return;
    }
    book.tocUrl = normalized;
  }

  /** 把解析/探测结果写回鸿蒙 Book（对齐上游 getChapterList 回写 charset/tocUrl/wordCount/intro） */
  static writeBack(book: Book, ref: Book): void {
    if (ref.charset !== null && ref.charset !== book.charset) {
      book.charset = ref.charset;
    }
    if (ref.tocUrl !== book.tocUrl) {
      book.tocUrl = ref.tocUrl;
    }
    if (ref.wordCount !== null && ref.wordCount.length > 0 && ref.wordCount !== book.wordCount) {
      book.wordCount = ref.wordCount;
    }
    if (ref.intro !== null) {
      book.intro = ref.intro;
    }
  }

  /**
   * Java 方言规则 → TextFile 能直接 new RegExp(pattern, 'm') 的写法。
   * 返回 null 表示这条规则不可用（调用方跳过，语义同上游 onInvalidPattern）。
   */
  static normalizeRule(raw: string): string | null {
    if (raw.length === 0) {
      return '';
    }
    if (TxtFileAdapter.compiles(raw)) {
      // 绝大多数内置规则（包括 (?<=...) 后顾）Java 与 JS 都接受，原样保留
      return raw;
    }
    const re: RegExp | null = compileRuleRegex(raw);
    if (re === null) {
      return null;
    }
    // 内联标志已被 compileRuleRegex 提升成 RegExp 标志位，这里尽量把 i / s 带回：
    // ES2025 的修饰符组 (?i:...) 不是所有引擎都支持，先探测再决定。
    let flags: string = '';
    if (re.flags.indexOf('i') >= 0) {
      flags += 'i';
    }
    if (re.flags.indexOf('s') >= 0) {
      flags += 's';
    }
    if (flags.length > 0) {
      const wrapped: string = '(?' + flags + ':' + re.source + ')';
      if (TxtFileAdapter.compiles(wrapped)) {
        return wrapped;
      }
    }
    return re.source;
  }

  private static compiles(pattern: string): boolean {
    try {
      new RegExp(pattern, 'm');
      return true;
    } catch (err) {
      return false;
    }
  }

  /**
   * 鸿蒙 Book → TextFile 用的解析视图（字段一一对应）。
   * 批 4 后两侧是同一个 data/entities/Book，仍要**复制一份**：TextFile 会就地回写
   * charset / tocUrl / wordCount / intro，缓存是按 bookUrl 复用的，直接改库实体对象会绕过
   * writeBack 的回写时机。
   */
  private static refBook(book: Book): Book {
    const ref: Book = new Book();
    ref.bookUrl = book.bookUrl;
    ref.originName = book.originName;
    ref.name = book.name;
    ref.charset = TxtFileAdapter.charsetOf(book);
    ref.tocUrl = book.tocUrl;
    ref.intro = book.intro;
    ref.wordCount = book.wordCount;
    ref.latestChapterTime = book.latestChapterTime;
    ref.origin = book.origin;
    ref.type = book.type;
    ref.kind = book.kind;
    ref.setSplitLongChapter(TxtFileAdapter.splitLongChapter(book));
    // 上游 isLocalModified() 靠「文件 mtime > latestChapterTime」触发重探编码与目录规则；
    // 鸿蒙端还没有维护这个时间戳，先固定 false（= 不重探），否则每次解析都会覆盖用户选的编码。
    ref.localModified = false;
    return ref;
  }

  private static charsetOf(book: Book): string | null {
    const charset: string | null = book.charset;
    if (charset === null || charset.length === 0) {
      return null;
    }
    return charset;
  }

  /** Book.getSplitLongChapter()：没读过书籍配置时上游默认 true */
  private static splitLongChapter(book: Book): boolean {
    if (book.readConfig === null) {
      return true;
    }
    return book.readConfig.splitLongChapter;
  }

  /** 复用缓存实例时把会变化的字段同步进去（缓存里的 Book 是上次的旧对象） */
  private static syncRef(target: Book, book: Book): void {
    const charset: string | null = TxtFileAdapter.charsetOf(book);
    if (charset !== null) {
      target.charset = charset;
    }
    target.tocUrl = book.tocUrl;
    target.originName = book.originName;
    target.name = book.name;
    target.latestChapterTime = book.latestChapterTime;
    target.setSplitLongChapter(TxtFileAdapter.splitLongChapter(book));
  }

  private static readHead(book: Book, maxBytes: number): Uint8Array {
    const stream: InputStream = TxtFileAdapter.openStream(book);
    try {
      const want: number = Math.min(maxBytes, stream.available());
      if (want <= 0) {
        return new Uint8Array(0);
      }
      const bytes: Uint8Array = new Uint8Array(want);
      const readLen: number = stream.read(bytes);
      if (readLen <= 0) {
        return new Uint8Array(0);
      }
      return bytes.subarray(0, readLen);
    } finally {
      stream.close();
    }
  }

  private static decodable(bytes: Uint8Array, encoding: string): boolean {
    try {
      const options: util.TextDecoderOptions = { ignoreBOM: true };
      const decoder: util.TextDecoder = util.TextDecoder.create(encoding, options);
      const streamOptions: util.DecodeToStringOptions = { stream: true };
      const text: string = decoder.decodeToString(bytes, streamOptions);
      return text.indexOf(REPLACEMENT) < 0;
    } catch (err) {
      // 编码不被支持（或 fatal 模式下遇到非法序列）
      return false;
    }
  }
}
