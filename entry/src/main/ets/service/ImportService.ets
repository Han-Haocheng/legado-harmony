import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { BookOrigin, Constants } from '../common/Constants';
import { Logger } from '../common/Logger';
import { BookRepository } from '../data/BookRepository';
import { ChapterRepository } from '../data/ChapterRepository';
import { BookParser } from './BookParser';
import { TxtBookParser } from './TxtBookParser';
import { EpubBookParser } from './EpubBookParser';

const FILE_PREFIX: string = 'file://';
const EXT_TXT: string = 'txt';
const EXT_EPUB: string = 'epub';
/** 落盘文件名最大长度 */
const NAME_MAX_LEN: number = 60;

/**
 * 本地导入：文件选择器 → 复制进沙箱 filesDir/books → 解析目录 → 入库。
 * bookUrl 固定为 file:// + 沙箱绝对路径，重复导入同一文件返回已有记录。
 */
export class ImportService {
  private bookRepo: BookRepository;
  private chapterRepo: ChapterRepository;
  private context: common.UIAbilityContext;
  private txtParser: TxtBookParser = new TxtBookParser();
  private epubParser: EpubBookParser = new EpubBookParser();

  constructor(bookRepo: BookRepository, chapterRepo: ChapterRepository, context: common.UIAbilityContext) {
    this.bookRepo = bookRepo;
    this.chapterRepo = chapterRepo;
    this.context = context;
    // EPUB 解析器无参构造（AppServices 约定），缓存目录在此注入
    EpubBookParser.setCacheRoot(context.cacheDir);
  }

  /** 用户取消返回 null；解析失败抛可读错误并回滚 */
  /** 批量导入：一次可选多本，单本失败不影响其他 */
  async importLocalBooks(): Promise<Book[]> {
    const uris: string[] = await this.pickFiles();
    const books: Book[] = [];
    for (const uri of uris) {
      try {
        books.push(await this.importOne(uri));
      } catch (err) {
        Logger.warn('导入失败 ' + uri + ': ' + (err as Error).message);
      }
    }
    return books;
  }

  private async pickFiles(): Promise<string[]> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      options.fileSuffixFilters = ['电子书 (.txt, .epub)|.txt,.epub'];
      return await new picker.DocumentViewPicker(this.context).select(options);
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('选择文件取消或失败: ' + error.code.toString() + ' ' + error.message);
      return [];
    }
  }

  private async importOne(uri: string): Promise<Book> {

    const fileName: string = ImportService.fileNameOf(uri);
    const dot: number = fileName.lastIndexOf('.');
    if (dot <= 0) {
      throw new Error('无法识别文件格式: ' + fileName);
    }
    const ext: string = fileName.substring(dot + 1).toLowerCase();
    if (ext !== EXT_TXT && ext !== EXT_EPUB) {
      throw new Error('暂不支持的文件格式: ' + ext);
    }
    const bookName: string = ImportService.sanitize(fileName.substring(0, dot));
    if (bookName.length === 0) {
      throw new Error('文件名非法，无法导入');
    }

    const booksDir: string = this.context.filesDir + '/' + Constants.BOOK_DIR;
    if (!fileIo.accessSync(booksDir)) {
      fileIo.mkdirSync(booksDir, true);
    }
    const destPath: string = booksDir + '/' + bookName + '.' + ext;
    const bookUrl: string = FILE_PREFIX + destPath;

    let existing: Book | null = null;
    try {
      existing = await this.bookRepo.queryByUrl(bookUrl);
    } catch (err) {
      existing = null;
    }
    if (existing !== null) {
      Logger.info('书籍已在书架，跳过导入: ' + bookName);
      return existing;
    }

    // 复制到沙箱
    const source = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      fileIo.copyFileSync(source.fd, destPath);
    } finally {
      fileIo.closeSync(source);
    }

    const book = new Book();
    book.name = bookName;
    book.author = '';
    book.bookUrl = bookUrl;
    book.originType = ext === EXT_EPUB ? BookOrigin.LOCAL_EPUB : BookOrigin.LOCAL_TXT;
    book.coverPath = '';
    book.durChapterIndex = 0;
    book.durChapterPos = 0;
    book.durChapterTime = 0;
    book.addTime = Date.now();
    book.groupId = 0;
    book.orderNum = 0;

    if (book.originType === BookOrigin.LOCAL_EPUB) {
      book.author = await this.epubParser.readAuthor(book);
      book.coverPath = await this.epubParser.readCover(book);
    }

    const parser: BookParser = book.originType === BookOrigin.LOCAL_EPUB ? this.epubParser : this.txtParser;
    try {
      const chapters: BookChapter[] = await parser.parseChapters(book);
      if (chapters.length === 0) {
        throw new Error('未解析到任何章节');
      }
      book.totalChapterNum = chapters.length;
      book.latestChapterTitle = chapters[chapters.length - 1].title;
      book.id = await this.bookRepo.insert(book);
      await this.chapterRepo.replaceAll(book.bookUrl, chapters);
    } catch (err) {
      await this.rollback(bookUrl, destPath);
      const error = err as Error;
      throw new Error('导入失败: ' + error.message);
    }

    Logger.info('导入成功: ' + book.name + '，共 ' + book.totalChapterNum.toString() + ' 章');
    return book;
  }

  /** 删除已插入的书、章节与沙箱文件 */
  private async rollback(bookUrl: string, destPath: string): Promise<void> {
    try {
      await this.chapterRepo.deleteByBook(bookUrl);
    } catch (err) {
      Logger.warn('回滚章节失败: ' + bookUrl);
    }
    try {
      await this.bookRepo.delete(bookUrl);
    } catch (err) {
      Logger.warn('回滚书籍失败: ' + bookUrl);
    }
    try {
      if (fileIo.accessSync(destPath)) {
        fileIo.unlinkSync(destPath);
      }
    } catch (err) {
      Logger.warn('回滚文件失败: ' + destPath);
    }
  }

  /** file://docs/storage/.../%E4%B9%A6.txt → 书.txt */
  private static fileNameOf(uri: string): string {
    let value: string = uri;
    const query: number = value.indexOf('?');
    if (query >= 0) {
      value = value.substring(0, query);
    }
    const slash: number = value.lastIndexOf('/');
    let name: string = slash >= 0 ? value.substring(slash + 1) : value;
    try {
      name = decodeURIComponent(name);
    } catch (err) {
      // 保留原名
    }
    return name;
  }

  /** 去掉文件系统非法字符并截断 */
  private static sanitize(name: string): string {
    const bad: string = '/\\:*?"<>|';
    let value: string = '';
    for (let i = 0; i < name.length; i++) {
      const ch: string = name.charAt(i);
      if (ch.charCodeAt(0) < 0x20 || bad.indexOf(ch) >= 0) {
        value += '_';
      } else {
        value += ch;
      }
    }
    value = value.trim();
    if (value.length === 0) {
      return '';
    }
    if (value.length > NAME_MAX_LEN) {
      value = value.substring(0, NAME_MAX_LEN);
    }
    return value.trim();
  }
}
