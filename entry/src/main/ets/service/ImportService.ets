import { common } from '@kit.AbilityKit';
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
import { importSuffixFilters, isMobiFileName } from '../help/book/BookExtensions';
import { FileDoc } from './localBook/import/Models';
import { NoStackTraceException } from '../exception/NoStackTraceException';

/**
 * #345：上游 `lib/mobi/**`（34 文件 / 1650 行：MobiBook / KF8Book / MobiReader…）整层未移植
 * （docs/facts/gap-logic-layer.md §2.1 #2），本端**没有** MOBI/AZW3 正文解析。识别面照旧不动
 * （`help/book/BookExtensions.ets#isMobi`、详情页格式标签、选择器后缀过滤都保留），
 * 闸口在本文件显式拒绝：选中 `.mobi/.azw3/.azw` 就报这条并拒绝入库，绝不回落 TxtBookParser
 * 把二进制当文本切章（与旧 PDF 缺陷同型，见 docs/facts/ui-import-real-books.md §5 #1）。
 * 真解析（对齐上游 MobiFile.kt）另开卡，不在本文件范围内。
 */
const UNSUPPORTED_MOBI_MESSAGE: string = '暂不支持 MOBI/AZW3';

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
 * 对外契约：pages/Index.ets 仍调用 ImportService(构造参数) 与 importLocalBooks()（内部转 importGivenFiles）；
 * 本地导入新屏（ui/book/import）直接调 importGivenFiles(uris)，两条路径共用同一套导入 + 后处理。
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


  /** 用户取消返回空数组；全部失败抛错（部分失败只记日志，返回成功部分） */
  async importLocalBooks(): Promise<Book[]> {
    const uris: string[] = await this.pickFiles();
    return await this.importGivenFiles(uris);
  }

  /**
   * 按给定 uri 列表导入（不自带 picker）。选文件入口 importLocalBooks 与「本地导入」新屏
   * 共用这一份流程：解压准备 → importFilesBatch → 回读 → EPUB 元信息 → 后台补目录。
   * 传空列表返回空数组（等同用户取消）；部分文件失败时返回已落库的成功部分。
   */
  async importGivenFiles(uris: string[]): Promise<Book[]> {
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
      // #345 导入闸口（入库前）：识别面保留 mobi/azw3，但本端解析不了 → 整批拒绝。
      // 不静默丢掉单个文件：选中的不支持文件在这里一并报出，且一行 books 也不落。
      const rejected: string[] = this.collectUnsupportedMobiNames(uris);
      if (rejected.length > 0) {
        throw new NoStackTraceException(UNSUPPORTED_MOBI_MESSAGE + '：' + rejected.join('、'));
      }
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

  /**
   * #345：挑出选中项里 `.mobi/.azw3/.azw` 的显示名，判据复用 BookExtensions.isMobiFileName。
   * 单个 uri 探测失败不在这里抛——那是原有 per-file 容错路径的事（ImportService 只吞不报），
   * 这里只回答「这次选择里有没有本端解析不了的文件」。
   */
  private collectUnsupportedMobiNames(uris: string[]): string[] {
    const names: string[] = [];
    for (let i = 0; i < uris.length; i++) {
      try {
        const name: string = FileDoc.fromUri(uris[i], false).name;
        if (isMobiFileName(name)) {
          names.push(name);
        }
      } catch (err) {
        continue;
      }
    }
    return names;
  }

  private async pickFiles(): Promise<string[]> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      // 后缀表唯一真源：help/book/BookExtensions.ets#importSuffixFilters
      // （书籍 + 压缩包 + 本端新增的视频/音频，见 docs/known-deviations.md）
      options.fileSuffixFilters = importSuffixFilters();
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
      // #345：上游 LocalBook.getBook 还有 isMobi → MobiFile 一支，本端 lib/mobi 整层未移植。
      // 导入闸口已拒绝新选中的 mobi/azw3，这里再兜一层：旧版本已落库的脏行、压缩包内嵌条目
      // 走到这里也不许回落 TxtBookParser（否则又是「二进制按行切章」）。
      if (Book.isMobi(book)) {
        Logger.error('补解析目录拒绝: ' + UNSUPPORTED_MOBI_MESSAGE + ' ' + book.name + ' ' + book.originName);
        return;
      }
      // #340 本端新增：本地视频/音频书没有可解析的正文——播放链直接吃章节 url（文件 uri，
      // 落库时已写 1 条单章目录），这里绝不许回落 TxtBookParser 把 mp4/mp3 容器字节按行切章
      // （与 #345 mobi 闸同型，见 docs/facts/ui-import-real-books.md §5 #1）。
      if (Book.isVideo(book) || Book.isAudio(book)) {
        Logger.info('补解析目录跳过媒体书: ' + book.name + ' ' + book.originName);
        return;
      }
      // 上游 LocalBook.getBook 按 BookType 选 PdfFile/EpubFile/…：漏掉 isPdf 分支 PDF 会掉进 TXT 行切分
      // （设备上 PDF 显示 1334 章就是这么来的），所以 isPdf 必须最优先
      const parser: BookParser = Book.isPdf(book) ? this.pdfParser
        : (Book.isEpub(book) ? this.epubParser
          : (Book.isUmd(book) ? this.umdParser : this.txtParser));
      const chapters: BookChapter[] = await parser.parseChapters(book);
      if (chapters.length === 0) {
        // 对齐上游：0 章只落日志 + 把 EpubBookParser 已设的 intro 写回库，界面上不做提示。
        // 上游 EpubFile.kt:269 失败分支只设 book.intro = '书籍导入异常'（不带原因、不 toast），
        // '书籍导入异常' 这一串必须逐字一致；原因只进日志。
        Logger.error('补解析目录失败(0 章): ' + book.name + ' ' + book.originName
          + ' 原因: ' + (book.intro === null ? '' : book.intro));
        // 之前的缺陷：EpubBookParser 设了 intro，但这里提前 return，字段永远不落库。
        // 上游失败分支设的值会随书一起保存，故此处补写库；其余情况不覆盖真实简介。
        const currentIntro: string = book.intro === null ? '' : book.intro;
        if (currentIntro.length === 0) {
          book.intro = '书籍导入异常';
        }
        if (currentIntro.indexOf('书籍导入异常') === 0 || currentIntro.length === 0) {
          try {
            await this.bookRepo.update(book);
          } catch (err) {
            Logger.error('写入书籍导入异常失败: ' + book.bookUrl + ' ' + (err as Error).message);
          }
        }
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
      }
      Logger.info('已补解析目录: ' + book.name + ' ' + chapters.length.toString() + ' 章');
    } catch (err) {
      Logger.warn('补解析目录失败: ' + bookUrl + ' ' + (err as Error).message);
    }
  }
}
