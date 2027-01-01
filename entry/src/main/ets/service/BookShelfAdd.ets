/*
 * service/BookShelfAdd.ets —— 搜索命中「加入书架」的共享 canonical（issue #571 批 4b 抽取）。
 *
 * 唯一出口：BookShelfAdd.add(book, enabledSources?) = 查重（books.getBook）→ 整实体构造 → books.insert。
 * 调用方：ui/book/search/BookSearchModel.ets#addToShelf（搜索页）与 bridge/methods/SearchMethods.ets
 * 的 search.book.addShelf（Flutter 桥）。禁止再写第二份「查重 + insert」。
 *
 * 字段口径取自 BookSearchModel 原 addToShelf（与 1.0 时代 SourceSearchView.addToShelf 一致，已真机验证过）；
 * 抽取时逐字段搬移，未改任何字段语义。上游依据：ui/book/search/SearchViewModel.kt 的 onAddToShelf
 * （含共存/迁移的完整链路未移植；本端只做「查重 + 插入」，同原注释）。
 */
import { AppModule } from '../di/AppModule';
import { Book } from '../data/entities/Book';
import { BookSource } from '../data/entities/BookSource';
import { BookType } from '../constant/BookType';
import { SearchBook } from './source/schedule/SourceScheduler';
import { Logger } from '../utils/AppLog';

/** 未知书源显示文案（上游 R.string.unknown_source 同义；原 BookSearchModel 本地常量搬此单源） */
export const UNKNOWN_SOURCE_LABEL: string = '未知书源';

/** add() 的结果：status = added / exists / emptyUrl；book 为落库后的整实体（added/exists 时非空） */
export class BookShelfAddResult {
  status: string = 'added';
  book: Book | null = null;
  existingName: string = '';
  bookUrl: string = '';
}

export class BookShelfAdd {
  static readonly STATUS_ADDED: string = 'added';
  static readonly STATUS_EXISTS: string = 'exists';
  static readonly STATUS_EMPTY_URL: string = 'emptyUrl';

  /**
   * 启用书源清单（按 customOrder 升序）：与 BookSearchModel.reloadSources 原读取链逐行一致
   * （enabledSources 投影 → getBookSource 回取整源 → customOrder 排序），BookSearchModel 改为调用本方法。
   */
  static async enabledSources(): Promise<BookSource[]> {
    const parts = await AppModule.searchRepository.enabledSources();
    const enabled: BookSource[] = [];
    for (let i = 0; i < parts.length; i++) {
      const source: BookSource | null = await AppModule.searchRepository.getBookSource(parts[i].bookSourceUrl);
      if (source !== null) {
        enabled.push(source);
      }
    }
    enabled.sort((left: BookSource, right: BookSource) => left.customOrder - right.customOrder);
    return enabled;
  }

  /** 先查已启用清单，再回取仓储（同原 BookSearchModel.findSource 的两步查找） */
  static async findSource(origin: string, enabledSources: BookSource[]): Promise<BookSource | null> {
    for (let i = 0; i < enabledSources.length; i++) {
      if (enabledSources[i].bookSourceUrl === origin) {
        return enabledSources[i];
      }
    }
    try {
      return await AppModule.searchRepository.getBookSource(origin);
    } catch (err) {
      return null;
    }
  }

  static sourceLabel(source: BookSource): string {
    const name: string = source.bookSourceName.trim();
    if (name.length > 0) {
      return name;
    }
    const url: string = source.bookSourceUrl.trim();
    return url.length > 0 ? url : '未命名书源';
  }

  static sourceNameOf(origin: string, sources: BookSource[]): string {
    for (let i = 0; i < sources.length; i++) {
      const source: BookSource = sources[i];
      if (source.bookSourceUrl === origin) {
        return BookShelfAdd.sourceLabel(source);
      }
    }
    return origin.length > 0 ? origin : UNKNOWN_SOURCE_LABEL;
  }

  /** 上游 SourceBookType -> BookType 映射（与 1.0 时代 SourceSearchView.bookTypeOf 一致） */
  static bookTypeOf(sourceType: number): number {
    if (sourceType === 1) {
      return BookType.audio;
    }
    if (sourceType === 2) {
      return BookType.image;
    }
    if (sourceType === 3) {
      return BookType.text | BookType.webFile;
    }
    if (sourceType === 4) {
      return BookType.video;
    }
    return BookType.text;
  }

  static emptyToNull(text: string): string | null {
    const trimmed: string = text.trim();
    return trimmed.length > 0 ? trimmed : null;
  }

  /**
   * 加书架：查重 + 整实体构造 + insert（唯一实现）。
   * enabledSources 省略时按 enabledSources() 现取；BookSearchModel 传入其缓存 this.allEnabled，
   * 走同一份 findSource/sourceNameOf 语义（抽取前后逐字段一致）。
   */
  static async add(book: SearchBook, enabledSources?: BookSource[]): Promise<BookShelfAddResult> {
    const result = new BookShelfAddResult();
    const bookUrl: string = book.bookUrl.trim();
    result.bookUrl = bookUrl;
    if (bookUrl.length === 0) {
      result.status = BookShelfAdd.STATUS_EMPTY_URL;
      return result;
    }
    const existing: Book | null = await AppModule.books.getBook(bookUrl);
    if (existing !== null) {
      result.status = BookShelfAdd.STATUS_EXISTS;
      result.existingName = existing.name;
      result.book = existing;
      return result;
    }
    let sources: BookSource[];
    if (enabledSources === undefined) {
      sources = await BookShelfAdd.enabledSources();
    } else {
      sources = enabledSources;
    }
    const source: BookSource | null = await BookShelfAdd.findSource(book.origin, sources);
    const entity = new Book();
    entity.bookUrl = bookUrl;
    entity.tocUrl = bookUrl;
    entity.origin = book.origin;
    entity.originName = book.originName.length > 0
      ? book.originName : BookShelfAdd.sourceNameOf(book.origin, sources);
    entity.name = book.name.trim().length > 0 ? book.name.trim() : '未命名书籍';
    entity.author = book.author.trim();
    entity.kind = BookShelfAdd.emptyToNull(book.kind);
    entity.intro = BookShelfAdd.emptyToNull(book.intro);
    entity.listIntro = entity.intro;
    entity.coverUrl = BookShelfAdd.emptyToNull(book.coverUrl);
    entity.wordCount = BookShelfAdd.emptyToNull(book.wordCount);
    entity.latestChapterTitle = BookShelfAdd.emptyToNull(book.lastChapter);
    entity.originOrder = source === null ? 0 : source.customOrder;
    entity.type = BookShelfAdd.bookTypeOf(source === null ? 0 : source.bookSourceType);
    entity.canUpdate = true;
    entity.addTime = Date.now();
    entity.lastCheckTime = Date.now();
    entity.group = 0;
    await AppModule.books.insert(entity);
    Logger.info('add online book to shelf: ' + entity.bookUrl + ' <- ' + entity.origin);
    result.status = BookShelfAdd.STATUS_ADDED;
    result.book = entity;
    return result;
  }
}
