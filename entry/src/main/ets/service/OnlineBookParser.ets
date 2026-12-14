import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';
import { BookParser } from './BookParser';
import { Logger } from '../utils/AppLog';
import { BookRepository } from '../data/repository/BookRepository';
import { BookChapterDao } from '../data/dao/BookChapterDao';
import { AppDatabase } from '../data/AppDatabase';
import { BookSourceRepository } from '../data/repository/BookSourceRepository';
import {
  BookInfo,
  SourceConfigException,
  SourceContentEmptyException,
  SourceHttpException,
  SourceScheduler,
  SourceTocEmptyException
} from './source/schedule/SourceScheduler';
import { UnsupportedRuleModeException } from '../model/analyzeRule/AnalyzeRule';
import { HttpError } from '../help/http/HttpFetcher';

/** 在线书链路上「用户能看懂」的失败；message 可直出 toast */
export class OnlineBookException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'OnlineBookException';
  }
}

/**
 * 在线书解析：把书源四阶段调度（service/source/schedule/SourceScheduler）接到阅读器契约上。
 *
 * 与本地解析器（TxtBookParser / EpubBookParser）是同一个 BookParser 接口，差别只在数据来源：
 *   - parseChapters：ruleToc 拉目录，**并把章节写进 chapters 表**。阅读页（ReaderView.initReader）
 *     只查 chapters 表、没有「打开时按需解析」的入口，所以目录必须在这一步落地，否则读完这本书
 *     再打开又得重拉一遍。顺手回写 books 的 totalChapterNum / latestChapterTitle。
 *   - loadChapterContent：ruleContent 取正文，返回**规则原值**，不过 ContentProcessor。
 *     正文管线（缩进 / 去重标题 / 段落重排 / 简繁 / 替换净化 / 切段）由阅读页统一跑一次
 *     （view/ReaderView.ets:601-616 的 createContentProcessor(...).getContent(raw, false)），
 *     与本地书完全同一条路径。解析器这里再过一遍会造成二次缩进 + 替换规则跑两遍
 *     ——上游也是这个分工：BookHelp.getContent 只取原始正文，ContentProcessor 在 ReadBook 里跑。
 *
 * 正文不做缓存（每次请求），L1a 先跑通读链路。
 *
 * 错误：一律抛出，不返回空数组 / 空串。「找不到书源」「JS 规则不支持」「网络失败」这些原因由
 * describe() 统一翻成用户能看懂的一句话，调用方拿去 toast（README 的验收点：不要静默空）。
 */
export class OnlineBookParser implements BookParser {
  /** toast 里最多显示这么多字：书源规则原文、HTTP 报文都可能很长 */
  private static readonly MAX_ERROR_TEXT: number = 80;

  private readonly sources: BookSourceRepository;
  private readonly chapterRepo: BookChapterDao;
  private readonly bookRepo: BookRepository;
  private readonly scheduler: SourceScheduler;

  /**
   * scheduler 只在离线验证（.refs/source-scheduler/）时替换成读本地 HTML 的实现；
   * 真机走默认的 HttpFetcher。
   */
  constructor(sources: BookSourceRepository, chapterRepo: BookChapterDao, bookRepo: BookRepository,
    scheduler: SourceScheduler = new SourceScheduler()) {
    this.sources = sources;
    this.chapterRepo = chapterRepo;
    this.bookRepo = bookRepo;
    this.scheduler = scheduler;
  }

  /**
   * 拉目录并落库。返回的章节与写进 chapters 表的是同一批对象（index 已由 SourceScheduler 赋值）。
   *
   * 落库放在解析器里而不是调用方：详情页打开书籍、阅读页续读都只读 chapters 表，
   * 没有第二个能拿到目录的入口（见文件头注释）。
   */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    const source: BookSource = await this.requireSource(book, '目录');
    let chapters: BookChapter[] = [];
    try {
      chapters = await this.scheduler.toc(source, OnlineBookParser.tocBookOf(book));
    } catch (err) {
      // 规则类型 / 网络 / 规则缺失原样上抛：调用方用 describe() 转成可读文案
      Logger.warn('在线目录解析失败: ' + source.bookSourceName + ' ' + (err as Error).message);
      throw err instanceof Error ? err as Error : new Error(String(err));
    }
    if (chapters.length === 0) {
      // SourceScheduler.toc 自己对空目录会抛 SourceTocEmptyException，这里是兜底：
      // 任何情况下都不能把「0 章」当成同步成功，否则详情页又回到「目录 0 章」。
      throw new OnlineBookException('书源没有解析出章节，规则可能已失效');
    }
    // 与本地导入同一口径：目录覆盖写 + 书统计列更新包成按书一个事务。
    // 改前两次独立写，insert 成功、writeBackStats 失败会留下「目录有了、书还写着 0 章」。
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.chapterRepo.insert(book.bookUrl, chapters);
      await this.writeBackStats(book, chapters);
    });
    Logger.info('在线目录已落库: ' + book.name + ' ' + chapters.length.toString() + ' 章 <- '
      + source.bookSourceName);
    return chapters;
  }

  /**
   * 取单章正文（书源规则原值，见文件头：正文管线由阅读页统一跑）。
   * 卷没有正文（上游 BookChapter.isVolume 语义），直接返回空串，不发请求。
   */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    if (chapter.isVolume) {
      return '';
    }
    if (chapter.url.trim().length === 0) {
      throw new OnlineBookException('该章没有记录地址，无法获取正文');
    }
    const source: BookSource = await this.requireSource(book, '正文');
    try {
      return await this.scheduler.content(source, chapter);
    } catch (err) {
      Logger.warn('在线正文获取失败: ' + source.bookSourceName + ' ' + chapter.title + ' '
        + (err as Error).message);
      throw err instanceof Error ? err as Error : new Error(String(err));
    }
  }

  // ---------------------------------------------------------------- 书源

  /**
   * 按 origin 查书源。在线书的 origin 就是书源主键 bookSourceUrl（本地书是 loc_book），
   * 由 SourceSearchView.addToShelf 写入；从 Android 备份导入的在线书同样是源地址。
   */
  private async requireSource(book: Book, action: string): Promise<BookSource> {
    const origin: string = book.origin.trim();
    if (origin.length === 0) {
      throw new OnlineBookException('这本书没有记录书源，无法获取' + action);
    }
    const source: BookSource | null = await this.sources.getBookSource(origin);
    if (source === null) {
      throw new OnlineBookException('找不到该书源，可能已删除');
    }
    return source;
  }

  /**
   * 只把 toc() 用得到的两个地址喂过去：SourceScheduler.toc 读 book.tocUrl / book.bookUrl，
   * 其余字段是详情页阶段（bookInfo）的产物，目录阶段不参与取值。
   */
  private static tocBookOf(book: Book): BookInfo {
    const info = new BookInfo();
    info.bookUrl = book.bookUrl;
    info.tocUrl = book.tocUrl.trim();
    info.name = book.name;
    info.author = book.author;
    return info;
  }

  /**
   * 回写书籍统计：totalChapterNum / latestChapterTitle（上游 UpCate 的同一职责）。
   *
   * 写库前重新查一次整行，不用入参 book：入参可能是 @Prop 深拷贝（BookInfoView / ReaderView
   * 传进来的就是），拿它整行覆盖会把拷贝没带全的列清掉。入参对象本身也同步改，
   * 调用方（Index.reparseChapters）随后 Book.copyOf 才不会把旧章数写回去。
   */
  private async writeBackStats(book: Book, chapters: BookChapter[]): Promise<void> {
    const latest: BookChapter = chapters[chapters.length - 1];
    const now: number = Date.now();
    book.totalChapterNum = chapters.length;
    book.latestChapterTitle = latest.title;
    book.latestChapterTime = now;
    try {
      const stored: Book | null = await this.bookRepo.getBook(book.bookUrl);
      if (stored === null) {
        return;
      }
      stored.totalChapterNum = chapters.length;
      stored.latestChapterTitle = latest.title;
      stored.latestChapterTime = now;
      await this.bookRepo.update(stored);
    } catch (err) {
      // 章节已经落库，统计写失败只影响书架展示，不让整次解析失败
      Logger.warn('在线书统计回写失败: ' + book.bookUrl + ' ' + (err as Error).message);
    }
  }

  // ---------------------------------------------------------------- 错误文案

  /**
   * 失败原因 → 用户能看懂的一句话。所有调用点（详情页补目录 / 重新解析）统一走这里，
   * 避免把规则原文或 HTTP 报文直接糊到 toast 上。
   */
  static describe(error: Error): string {
    if (error instanceof OnlineBookException) {
      return OnlineBookParser.limitText(error.message);
    }
    if (error instanceof UnsupportedRuleModeException || error.name === 'UnsupportedRuleModeException') {
      const mode: string = (error as UnsupportedRuleModeException).mode;
      // #276 后 Mode.Js 已真实求值；走到这里的是 WebView 面（WebJs）与 XPath（'/' 前缀）。
      return mode === 'XPath' ? '该书源使用 XPath 规则，当前版本不支持'
        : '该书源使用 WebView 规则（@webjs:/webJs），当前版本不支持';
    }
    if (error instanceof SourceHttpException || error.name === 'SourceHttpException') {
      return '网络请求失败（HTTP ' + (error as SourceHttpException).code.toString() + '），该源可能已无法访问';
    }
    if (error instanceof SourceConfigException || error.name === 'SourceConfigException') {
      return '书源规则不完整：' + OnlineBookParser.limitText(error.message);
    }
    if (error instanceof SourceTocEmptyException || error.name === 'SourceTocEmptyException') {
      return '没有解析到章节，书源规则可能已失效';
    }
    if (error instanceof SourceContentEmptyException || error.name === 'SourceContentEmptyException') {
      return '正文为空，该章可能需要登录或已下架';
    }
    if (error instanceof HttpError || error.name === 'HttpError') {
      return '网络请求失败：' + OnlineBookParser.limitText(error.message);
    }
    return OnlineBookParser.limitText(error.message.length > 0 ? error.message : error.name);
  }

  private static limitText(text: string): string {
    return text.length > OnlineBookParser.MAX_ERROR_TEXT
      ? text.substring(0, OnlineBookParser.MAX_ERROR_TEXT) + '…'
      : text;
  }
}

