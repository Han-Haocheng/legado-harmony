/**
 * 可缓存书籍的轻量投影（上游 domain/model/CacheableBook.kt）。
 * 
 * CacheService 只关心「这书要不要缓存、从第几章开始」：六个字段全由 BookDao.getCacheableBooks
 * 一条 SQL 算出（isLocal / isAudio / isVideo 是 type 位掩码的表达式，lastChapterIndex 是
 * totalChapterNum - 1），不是 books 表的列，所以没有对应的自定义列名。
 * 
 * 字段名与 SQL 里的别名逐项对应；读结果集时按「本端列名 → 字段名」两段找列，见
 * data/BookDaoImpl.ets 的 idxAny。
 */
export class CacheableBook {
  bookUrl: string = '';
  isLocal: boolean = false;
  isAudio: boolean = false;
  isVideo: boolean = false;
  durChapterIndex: number = 0;
  /** 上游 totalChapterNum - 1：最后一章的下标（总章数为 0 时为 -1） */
  lastChapterIndex: number = 0;
}
