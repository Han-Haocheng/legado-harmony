import { BookChapter } from '../entities/BookChapter';

/**
 * 章节存储契约（上游 data/dao/BookChapterDao.kt）。实现见 data/BookChapterDaoImpl.ets。
 *
 * 方法名对齐上游：getChapterList / getChapter / insert / delByBook / getChapterCacheInfoList。
 * 与上游的签名差异（属批 4）：上游是 Room 同步 / Flow 形态，本端统一 Promise；
 * getChapterCacheInfoList 上游返回 List<BookChapterCacheInfo>，本端返回按 bookUrl 分组的目录骨架。
 */
export interface BookChapterDao {
  /** 覆盖式写入整本书的章节目录 */
  insert(bookUrl: string, chapters: BookChapter[]): Promise<void>;

  getChapterList(bookUrl: string): Promise<BookChapter[]>;

  getChapter(bookUrl: string, index: number): Promise<BookChapter | null>;

  delByBook(bookUrl: string): Promise<void>;

  /**
   * 卷标记投影：bookUrl → 按 chapter_index 升序的目录骨架，只填 index 与 isVolume。
   * 书架、书架搜索、Web 书架只拿到书籍行，靠「目录里哪些行是卷」才能把真实下标换算成
   * 可读序号（见 service/ChapterOrder.ets）；整本目录的标题等展示列不需要。
   * 没解析过目录的书不会出现在返回的 Map 里。
   */
  getChapterCacheInfoList(bookUrls: string[]): Promise<Map<string, BookChapter[]>>;
}
