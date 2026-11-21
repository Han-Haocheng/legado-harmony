import { Book } from '../../../data/entities/Book';
import { BookInfoParam, ReadBookParam } from '../MainNavKey';

/**
 * 路由参数构造。上游各 data class 由调用方在 MainNavGraph 的入口处拼装，
 * ArkTS 侧统一放在这里，避免每个调用点重复填字段。
 */
export class RouteParams {
  /** 上游 MainRouteBookInfo(name, author, bookUrl, origin, coverPath, ...) */
  static bookInfo(book: Book): BookInfoParam {
    const param: BookInfoParam = new BookInfoParam();
    param.name = book.name;
    param.author = book.author;
    param.bookUrl = book.bookUrl;
    param.origin = book.origin;
    param.coverPath = book.coverPath;
    return param;
  }

  /**
   * 上游 MainRouteReadBook(bookUrl, readAloud, inBookshelf, chapterChanged, sharedCoverKey)。
   *
   * chapterIndex 是鸿蒙侧补充：上游目录里点某一章是阅读页内部的事（阅读页自己持有目录与
   * 进度），本移植的 view/ReaderView.ets 没有「按章节打开」的入参，只能先写进 book 对象。
   */
  static readBook(bookUrl: string, chapterIndex: number): ReadBookParam {
    const param: ReadBookParam = new ReadBookParam();
    param.bookUrl = bookUrl;
    param.chapterIndex = chapterIndex;
    return param;
  }
}
