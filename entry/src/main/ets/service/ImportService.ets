import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { picker } from '@kit.CoreFileKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { Logger } from '../utils/AppLog';
import { BookRepository } from '../data/repository/BookRepository';
import { BookChapterDao } from '../data/dao/BookChapterDao';
import { AppDatabase } from '../data/AppDatabase';
import { BookParser } from './BookParser';
import { TxtBookParser } from './TxtBookParser';
import { EpubBookParser } from './EpubBookParser';
import { UmdBookParser } from '../lib/umd/UmdBookParser';
import { PdfBookParser } from './PdfBookParser';
import { LocalBook } from '../model/localBook/LocalBook';
import { ImportPlatform } from './localBook/import/ImportPlatform';

/**
 * 本地导入：文件选择器 → 落盘 → 导入规划（翻译版 LocalBook）→ 书籍记录。
 *
 * 导入规划整体来自上游 LocalBook.kt 的逐行翻译（service/localBook/import/，24 场景 / 157 页保真）：
 *   - 字段推导：type / origin / originName（原文件名，不 sanitize）/ order / kind / latestChapterTime；
 *   - 同名失效记录接回（按 originName 找旧记录 rebind，保留分组/进度/order）；
 *   - 200 本一块提交，块内失败整块回滚后逐本重放；
 *   - 漫画目录、zip/cbz 压缩包（整包成书或按书过滤条目解压）导入。
 *
 * 与旧手写版的差别（都是有意的行为变更，见 .refs/import-case/README.md §8）：
 *   - 导入只写书籍记录，**不同步解析章节**（旧版解析失败会回滚整本）；
 *   - 重复导入同一文件走「更新」路径（清缓存、删旧目录、latestChapterTime=0 触发重探），不再直接返回旧记录；
 *   - 书名/作者按 nameAuthorPatterns 推导，不再 sanitize 书名、author 不再固定为空；
 *   - 落库写 kind（"TXT,1.21 kb,1208字"），书架角标/筛选用。
 *
 * 对外契约不变：pages/Index.ets 仍只调用 ImportService(构造参数) 与 importLocalBooks()。
 */
export class ImportService {
  private bookRepo: BookRepository;
  private chapterRepo: BookChapterDao;
  private context: common.UIAbilityContext;
  private txtParser: TxtBookParser = new TxtBookParser();
  private epubParser: EpubBookParser = new EpubBookParser();
  private umdParser: UmdBookParser = new UmdBookParser();
  private pdfParser: PdfBookParser = new PdfBookParser();
  /** 后台补目录队列：导入只写记录，目录在导入事务之外补（见 scheduleChapterParse） */
  private pendingParse: string[] = [];
  private parsing: boolean = false;
  /** 同步的导入规划正在跑，后台任务让路（避免与块事务抢同一个 RdbStore 事务） */
  private importing: boolean = false;
  /** 正在跑的那一本补目录任务；导入开始前等它落地，避免两个事务叠在同一个 RdbStore 上 */
  private currentParse: Promise<void> | null = null;

  constructor(bookRepo: BookRepository, chapterRepo: BookChapterDao, context: common.UIAbilityContext) {
    this.bookRepo = bookRepo;
    this.chapterRepo = chapterRepo;
    this.context = context;
    // EPUB 解析器无参构造（AppModule 约定），缓存目录在此注入
    EpubBookParser.setCacheRoot(context.cacheDir);
    UmdBookParser.setCacheRoot(context.cacheDir);
  }

  /**
   * 导入/补目录过程中的用户可见提示：hilog 留痕 + toast 弹窗。
   * 之前 0 章只打一行 INFO，用户与库都看不到（issue：三条静默路径）。
   */
  private notifyUser(message: string): void {
    Logger.info('导入提示: ' + message);
    try {
      promptAction.showToast({ message: message, duration: 4000 });
    } catch (err) {
      Logger.warn('导入提示弹出失败: ' + (err as Error).message);
    }
  }

  /** 用户取消返回空数组；全部失败抛错（部分失败只记日志，返回成功部分） */
  async importLocalBooks(): Promise<Book[]> {
    const uris: string[] = await this.pickFiles();
    if (uris.length === 0) {
      return [];
    }
    let platform: ImportPlatform | null = null;
    let failure: Error | null = null;
    this.importing = true;
    // 后台补目录可能正在写章节（有自己的事务）：等这一本写完再开导入事务
    await this.waitCurrentParse();
    try {
      platform = new ImportPlatform(this.context, AppDatabase.getStore());
      // 压缩包先解压到缓存：zlib 只能读沙箱路径，且规划阶段是同步流程
      await platform.prepare(uris);
      const localBook: LocalBook = platform.createLocalBook();
      try {
        // 分块事务（200/块，块内失败整块回滚后逐本重放）在这里面
        localBook.importFilesBatch(uris);
      } catch (err) {
        failure = err as Error;
      }
    } catch (err) {
      failure = err as Error;
    } finally {
      this.importing = false;
    }
    const written: string[] = platform === null ? [] : platform.bookStore.writtenUrls();
    const books: Book[] = await this.loadBooks(written);
    if (failure !== null && books.length === 0) {
      Logger.error('本地导入失败: ' + failure.message);
      throw failure;
    }
    if (failure !== null) {
      Logger.warn('部分文件导入失败: ' + failure.message);
    }
    await this.enrichEpubInfo(books);
    this.scheduleChapterParse(books);
    Logger.info('本地导入完成: 选中 ' + uris.length.toString() + ' 项，落库 ' + books.length.toString() + ' 本');
    return books;
  }

  private async pickFiles(): Promise<string[]> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      options.fileSuffixFilters = ['本地书籍 (.txt, .epub, .umd, .pdf, .mobi, .azw3, .azw, .zip, .cbz)|' +
        '.txt,.epub,.umd,.pdf,.mobi,.azw3,.azw,.zip,.cbz'];
      return await new picker.DocumentViewPicker(this.context).select(options);
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('选择文件取消或失败: ' + error.code.toString() + ' ' + error.message);
      return [];
    }
  }

  /** 导入规划写过的 bookUrl 回读成鸿蒙 Book（含其它页面维护的字段） */
  private async loadBooks(bookUrls: string[]): Promise<Book[]> {
    const books: Book[] = [];
    for (let i = 0; i < bookUrls.length; i++) {
      const bookUrl: string = bookUrls[i];
      try {
        const book: Book | null = await this.bookRepo.getBook(bookUrl);
        if (book !== null) {
          books.push(book);
        }
      } catch (err) {
        Logger.warn('回读导入结果失败: ' + bookUrl + ' ' + (err as Error).message);
      }
    }
    return books;
  }

  /**
   * 上游 upBookInfo 分发到 EpubFile.upBookInfo 的那部分（作者/封面）。
   * 翻译版边界里 epubUpBookInfo 是平台钩子，而 EpubBookParser 的读取是 Promise，
   * 放进同步规划会破坏事务边界，所以挪到导入事务之后单独做，失败只记日志。
   */
  private async enrichEpubInfo(books: Book[]): Promise<void> {
    for (let i = 0; i < books.length; i++) {
      const book: Book = books[i];
      if (!Book.isEpub(book)) {
        continue;
      }
      try {
        let changed: boolean = false;
        if (book.author.length === 0) {
          const author: string = await this.epubParser.readAuthor(book);
          if (author.length > 0) {
            book.author = author;
            changed = true;
          }
        }
        const cover: string = await this.epubParser.readCover(book);
        if (cover.length > 0) {
          book.coverPath = cover;
          book.coverUrl = cover;
          changed = true;
        }
        if (changed) {
          await this.bookRepo.update(book);
        }
      } catch (err) {
        Logger.warn('读取 EPUB 书籍信息失败: ' + book.name + ' ' + (err as Error).message);
      }
    }
  }

  /**
   * 导入后的补目录：**不在导入事务内**，失败不回滚，只是把刚导入（还没有目录）的书
   * 交给现有解析器补一次，避免打开书籍时看到「未解析到章节」。
   *
   * 为什么放在这里：鸿蒙阅读链路（ReaderView.initReader）只查 chapters 表，没有「打开时按需解析」
   * 的入口；上游是 TextFile.getChapterList 懒解析。等阅读侧接上按需解析后，删掉本调用即可，
   * 导入路径本身仍然只写书籍记录（见 .refs/import-case/README.md §9）。
   */
  private scheduleChapterParse(books: Book[]): void {
    for (let i = 0; i < books.length; i++) {
      const book: Book = books[i];
      if (!Book.isLocal(book)) {
        continue;
      }
      // totalChapterNum 不可靠：更新/接回路径会先删掉旧章节、把 latestChapterTime 置 0 触发重探，
      // 但行上的 totalChapterNum 还是旧值，真正的判据是「章节表里还有没有行」（见 parseChaptersFor）
      this.pendingParse.push(book.bookUrl);
    }
    if (this.pendingParse.length === 0 || this.parsing) {
      return;
    }
    this.runChapterParseQueue().catch((err: Error): void => {
      Logger.warn('补解析目录任务异常: ' + err.message);
    });
  }

  private async runChapterParseQueue(): Promise<void> {
    this.parsing = true;
    try {
      // 下一次导入开始时让路：剩下的留在队列里，等下次导入收尾时继续
      while (this.pendingParse.length > 0 && !this.importing) {
        const bookUrl: string | undefined = this.pendingParse.shift();
        if (bookUrl === undefined) {
          break;
        }
        const task: Promise<void> = this.parseChaptersFor(bookUrl);
        this.currentParse = task;
        await task;
        this.currentParse = null;
      }
    } finally {
      this.currentParse = null;
      this.parsing = false;
    }
  }

  private async waitCurrentParse(): Promise<void> {
    const current: Promise<void> | null = this.currentParse;
    if (current === null) {
      return;
    }
    try {
      await current;
    } catch (err) {
      // parseChaptersFor 内部已吞异常，这里只是兜底
    }
  }

  private async parseChaptersFor(bookUrl: string): Promise<void> {
    try {
      const book: Book | null = await this.bookRepo.getBook(bookUrl);
      if (book === null) {
        return;
      }
      const existing: BookChapter[] = await this.chapterRepo.getChapterList(bookUrl);
      if (existing.length > 0) {
        return;
      }
      // 上游 LocalBook.getBook 按 BookType 选 PdfFile/EpubFile/…：漏掉 isPdf 分支 PDF 会掉进 TXT 行切分
      // （设备上 PDF 显示 1334 章就是这么来的），所以 isPdf 必须最优先
      const parser: BookParser = Book.isPdf(book) ? this.pdfParser
        : (Book.isEpub(book) ? this.epubParser
          : (Book.isUmd(book) ? this.umdParser : this.txtParser));
      const chapters: BookChapter[] = await parser.parseChapters(book);
      if (chapters.length === 0) {
        // 路径 3：0 章不能只打 INFO 就走。三处判据缺一不算修好：
        //   ① hilog ERROR（带原因）② 原因落到 book.intro ③ 用户可见 toast
        const reason: string = book.intro !== null && book.intro.length > 0
          ? book.intro
          : '解析器未产出章节（0 章）';
        Logger.error('补解析目录失败(0 章): ' + book.name + ' ' + book.originName + ' 原因: ' + reason);
        // 只在 intro 为空或已经是导入异常时覆盖，避免把真实简介冲掉
        const currentIntro: string = book.intro === null ? '' : book.intro;
        if (currentIntro.length === 0 || currentIntro.indexOf('书籍导入异常') === 0) {
          book.intro = reason.indexOf('书籍导入异常') === 0 ? reason : '书籍导入异常：' + reason;
          try {
            await this.bookRepo.update(book);
          } catch (err) {
            Logger.error('写入导入异常原因失败: ' + book.bookUrl + ' ' + (err as Error).message);
          }
        }
        this.notifyUser('《' + book.name + '》导入异常：未能解析章节。' + reason);
        return;
      }
      // 按「一本书」一个事务：目录覆盖写 + 书的统计列更新同时生效。
      // 改前是两次独立写：insert 成功、update 失败 → 书行还写着旧章数（或 0），
      // 目录页显示「未解析」但章节表已有行，next 导入走 update 分支不再补，永久错位。
      await AppDatabase.withTransaction(async (): Promise<void> => {
        await this.chapterRepo.insert(book.bookUrl, chapters);
        book.totalChapterNum = chapters.length;
        book.latestChapterTitle = chapters[chapters.length - 1].title;
        // parseChapters 会把 charset / tocUrl / wordCount / intro 写回 book，随整行落库
        await this.bookRepo.update(book);
      });
      // 3c 类：目录项存在但没有对应正文（url 是 epub-toc:// 占位），点开是空页，必须提示
      let placeholders: number = 0;
      for (let i: number = 0; i < chapters.length; i++) {
        if (chapters[i].url.indexOf('epub-toc://') === 0) {
          placeholders += 1;
        }
      }
      if (placeholders > 0) {
        Logger.warn('补解析目录有占位卷: ' + book.name + ' ' + placeholders + '/'
          + chapters.length + ' 个目录项没有对应正文');
        this.notifyUser('《' + book.name + '》有 ' + placeholders + ' 个目录项没有正文，可能无法阅读');
      }
      Logger.info('已补解析目录: ' + book.name + ' ' + chapters.length.toString() + ' 章');
    } catch (err) {
      Logger.warn('补解析目录失败: ' + bookUrl + ' ' + (err as Error).message);
    }
  }
}
