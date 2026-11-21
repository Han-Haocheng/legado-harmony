import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { BookType } from '../../../constant/BookType';
import { BookHelp } from '../../../help/book/BookHelp';
import { BookInfo, SearchBook, SourceScheduler } from '../../../service/source/schedule/SourceScheduler';
import { Logger } from '../../../utils/AppLog';
import { ChangeSourceMigrationOptions } from './BookInfoContract';

/**
 * 换源用例。上游：domain/usecase/ChangeBookSourceUseCase.kt（249 行）+ BookMigration.kt（117 行）
 *
 * 为什么放在 ui/book/info/：上游这两份都在 domain 包（用例层），鸿蒙侧 domain/ 目前只有
 * model，没有 usecase 目录；本波次先把「详情页换源」这条链闭合在页面域里，
 * 等 domain 用例层落地后整体搬过去（文件头保留上游路径，便于搬家时对照）。
 *
 * 与上游的差异，逐条写清楚：
 *   1. 上游 changeTo 在 Room 事务里做「删旧书/插新书/换目录/改挂阅读会话」；鸿蒙 RDB 没有
 *      跨表事务封装，这里按同一顺序逐条执行，失败即中断并把异常抛给调用方，由页面提示。
 *      中途失败会留下「旧书已删、新书未入库」的中间态 —— 上游事务能回滚，这里不能。
 *   2. 上游 readRecordRepository.reassignBookReadSessions；鸿蒙侧没有阅读记录仓库，跳过。
 *   3. 上游 migrateInto 里 durChapterTitle 走 ContentProcessor 的标题净化 + 简繁转换；
 *      鸿蒙侧正文管线接口不同，这里直接取章节标题（净化在阅读页内容管线里做）。
 *   4. 上游 target.config.fixedType 时用旧书 type；鸿蒙侧 Book 没有 config 字段，跳过该分支。
 *   5. 上游 BookHelp.clearCache / updateCacheFolder 走已注册的 sink，鸿蒙侧若没注册就是空实现，
 *      这里照常调用（与上游调用点一致）。
 */
export class ChangeSourceUseCase {
  /**
   * 上游 Book.migrateInto：把 this（旧书）的数据搬到 target（新源解析出的书）。
   * 只搬 options 里勾选的部分。
   */
  static applyMigration(
    oldBook: Book,
    target: Book,
    chapters: BookChapter[],
    options: ChangeSourceMigrationOptions,
  ): void {
    target.totalChapterNum = chapters.length;
    if (options.migrateReadingProgress && chapters.length > 0) {
      // 上游 BookHelp.getDurChapter：先按「第 N 章」序号兜底，再按标题相似度重定位
      const titles: string[] = [];
      for (const chapter of chapters) {
        titles.push(chapter.title);
      }
      let relocated: number = BookHelp.getDurChapter(
        oldBook.durChapterIndex,
        oldBook.durChapterTitle,
        titles,
        oldBook.totalChapterNum);
      if (relocated < 0) {
        relocated = 0;
      }
      if (relocated > chapters.length - 1) {
        relocated = chapters.length - 1;
      }
      target.durChapterIndex = relocated;
      target.durChapterTitle = chapters[relocated].title;
      target.durChapterPos = oldBook.durChapterPos;
      target.durChapterTime = oldBook.durChapterTime;
    } else {
      target.durChapterIndex = 0;
      target.durChapterTitle = chapters.length > 0 ? chapters[0].title : null;
      target.durChapterPos = 0;
      target.durChapterTime = Date.now();
    }
    if (options.migrateGroup) {
      target.group = oldBook.group;
      target.order = oldBook.order;
    }
    if (options.migrateCover) {
      target.customCoverUrl = oldBook.customCoverUrl;
    }
    if (options.migrateCategory) {
      target.customTag = oldBook.customTag;
    }
    if (options.migrateRemark) {
      target.customIntro = oldBook.customIntro;
      target.remark = oldBook.remark;
    }
    if (options.migrateAuthor) {
      target.author = oldBook.author;
    }
    target.canUpdate = oldBook.canUpdate;
    target.disableReadRecord = oldBook.disableReadRecord;
    if (options.migrateReadConfig) {
      target.readConfig = oldBook.readConfig;
    }
    if (target.wordCount === null || target.wordCount.length === 0) {
      target.wordCount = oldBook.wordCount;
    }
    // 上游 target.removeType(BookType.updateError)：换源后清掉「更新失败」标记
    if ((target.type & BookType.updateError) !== 0) {
      target.type = target.type & ~BookType.updateError;
    }
  }

  /**
   * 上游 ChangeBookSourceUseCase.changeTo：迁移 + 落库（旧书删、新书插、目录替换）。
   * 返回旧书 url，供调用方核对「换的是哪一本」。
   */
  static async changeTo(
    oldBook: Book,
    newBook: Book,
    chapters: BookChapter[],
    options: ChangeSourceMigrationOptions,
  ): Promise<string> {
    const oldBookUrl: string = oldBook.bookUrl;
    ChangeSourceUseCase.applyMigration(oldBook, newBook, chapters, options);
    if (options.deleteDownloadedChapters) {
      BookHelp.clearCache(oldBook);
    } else if (oldBook.bookUrl !== newBook.bookUrl) {
      BookHelp.updateCacheFolder(oldBook, newBook);
    }
    await AppModule.chapters.delByBook(oldBook.bookUrl);
    await AppModule.books.delete(oldBook.bookUrl);
    await AppModule.books.insert(newBook);
    if (options.migrateChapters) {
      await AppModule.chapters.insert(newBook.bookUrl, chapters);
    }
    return oldBookUrl;
  }

  /**
   * 在指定书源里按「书名 + 作者」精确找书，再拉详情与目录。
   * 上游对应 WebBook.preciseSearchAwait + getBookInfoAwait + getChapterListAwait 的组合。
   * 找不到 / 拉不到目录都返回 null，错误只记日志（由页面提示失败原因）。
   */
  static async findCandidate(
    source: BookSource,
    name: string,
    author: string,
  ): Promise<ChangeSourceCandidate | null> {
    const scheduler: SourceScheduler = new SourceScheduler();
    const keyword: string = author.length > 0 ? name + ' ' + author : name;
    let hits: SearchBook[] = [];
    try {
      hits = await scheduler.search(source, keyword, 1);
    } catch (err) {
      Logger.warn('changeSource search failed [' + source.bookSourceName + ']: ' + (err as Error).message);
      return null;
    }
    if (hits.length === 0 && author.length > 0) {
      // 上游 preciseSearch 先「书名 作者」，没命中再退回书名
      try {
        hits = await scheduler.search(source, name, 1);
      } catch (err) {
        Logger.warn('changeSource search(2) failed [' + source.bookSourceName + ']: ' + (err as Error).message);
        return null;
      }
    }
    if (hits.length === 0) {
      return null;
    }
    const hit: SearchBook = ChangeSourceUseCase.pickBest(hits, name, author);
    let info: BookInfo;
    try {
      info = await scheduler.bookInfo(source, hit);
    } catch (err) {
      Logger.warn('changeSource bookInfo failed [' + source.bookSourceName + ']: ' + (err as Error).message);
      return null;
    }
    const chapters: BookChapter[] | null = await ChangeSourceUseCase.loadChapters(source, info);
    if (chapters === null) {
      return null;
    }
    const book: Book = ChangeSourceUseCase.buildBook(source, hit, info);
    const candidate: ChangeSourceCandidate = new ChangeSourceCandidate();
    candidate.source = source;
    candidate.book = book;
    candidate.chapters = chapters;
    return candidate;
  }

  /** 上游 loadCandidateChapters：详情 + 目录，章数写回 book.totalChapterNum */
  static async loadChapters(source: BookSource, info: BookInfo): Promise<BookChapter[] | null> {
    const scheduler: SourceScheduler = new SourceScheduler();
    try {
      const chapters: BookChapter[] = await scheduler.toc(source, info);
      if (chapters.length === 0) {
        return null;
      }
      return chapters;
    } catch (err) {
      Logger.warn('changeSource toc failed [' + source.bookSourceName + ']: ' + (err as Error).message);
      return null;
    }
  }

  /** 上游 preciseSearchAwait 的选优：书名完全相同优先，其次作者相同，否则取第一条 */
  static pickBest(hits: SearchBook[], name: string, author: string): SearchBook {
    const targetName: string = BookHelp.formatBookName(name);
    const targetAuthor: string = BookHelp.formatBookAuthor(author);
    for (const hit of hits) {
      if (BookHelp.formatBookName(hit.name) === targetName
        && BookHelp.formatBookAuthor(hit.author) === targetAuthor) {
        return hit;
      }
    }
    for (const hit of hits) {
      if (BookHelp.formatBookName(hit.name) === targetName) {
        return hit;
      }
    }
    return hits[0];
  }

  /**
   * 把搜索命中 + 详情拼成一本在线书。字段映射照抄 view/SourceSearchView.ets 的 addToShelf
   * （那处已与上游 SearchBook.toBook 对齐过），少的是 addTime/group 这类书架字段。
   */
  static buildBook(source: BookSource, hit: SearchBook, info: BookInfo): Book {
    const bookUrl: string = info.bookUrl.length > 0 ? info.bookUrl : hit.bookUrl;
    const tocUrl: string = info.tocUrl.length > 0 ? info.tocUrl : bookUrl;
    const book: Book = new Book();
    book.bookUrl = bookUrl;
    book.tocUrl = tocUrl;
    book.origin = source.bookSourceUrl;
    book.originName = source.bookSourceName;
    book.name = info.name.length > 0 ? info.name : hit.name;
    book.author = info.author.length > 0 ? info.author : hit.author;
    book.kind = ChangeSourceUseCase.emptyToNull(info.kind.length > 0 ? info.kind : hit.kind);
    const intro: string = info.intro.length > 0 ? info.intro : hit.intro;
    book.intro = ChangeSourceUseCase.emptyToNull(intro);
    book.listIntro = book.intro;
    book.coverUrl = ChangeSourceUseCase.emptyToNull(info.coverUrl.length > 0 ? info.coverUrl : hit.coverUrl);
    book.wordCount = ChangeSourceUseCase.emptyToNull(info.wordCount.length > 0 ? info.wordCount : hit.wordCount);
    book.latestChapterTitle = ChangeSourceUseCase.emptyToNull(
      info.lastChapter.length > 0 ? info.lastChapter : hit.lastChapter);
    book.originOrder = source.customOrder;
    book.type = ChangeSourceUseCase.bookTypeOf(source.bookSourceType);
    book.canUpdate = true;
    book.addTime = Date.now();
    book.lastCheckTime = Date.now();
    book.group = 0;
    book.totalChapterNum = 0;
    return book;
  }

  private static emptyToNull(value: string): string | null {
    return value.trim().length === 0 ? null : value;
  }

  /** 书源类型 → 书籍 type 位标记（与 SourceSearchView.bookTypeOf 同口径） */
  private static bookTypeOf(sourceType: number): number {
    if (sourceType === 1) {
      return BookType.audio;
    }
    if (sourceType === 2) {
      return BookType.image;
    }
    if (sourceType === 3) {
      return BookType.video;
    }
    if (sourceType === 4) {
      return BookType.webFile;
    }
    return BookType.text;
  }
}

/** 换源候选：源 + 目标书 + 该源解析出的目录 */
export class ChangeSourceCandidate {
  source: BookSource = new BookSource();
  book: Book = new Book();
  chapters: BookChapter[] = [];
}
