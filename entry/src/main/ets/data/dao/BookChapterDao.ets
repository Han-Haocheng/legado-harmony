import { BookChapter } from '../entities/BookChapter';

/**
 * 章节存储契约。实现见 data/ChapterRepositoryImpl.ets。
 */
export interface ChapterRepository {
  /** 覆盖式写入整本书的章节目录 */
  replaceAll(bookUrl: string, chapters: BookChapter[]): Promise<void>;

  queryAll(bookUrl: string): Promise<BookChapter[]>;

  queryByIndex(bookUrl: string, index: number): Promise<BookChapter | null>;

  deleteByBook(bookUrl: string): Promise<void>;

  /**
   * 卷标记投影：bookUrl → 按 chapter_index 升序的目录骨架，只填 index 与 isVolume。
   * 书架、书架搜索、Web 书架只拿到书籍行，靠「目录里哪些行是卷」才能把真实下标换算成
   * 可读序号（见 service/ChapterOrder.ets）；整本目录的标题等展示列不需要。
   * 没解析过目录的书不会出现在返回的 Map 里。
   */
  queryVolumeMarks(bookUrls: string[]): Promise<Map<string, BookChapter[]>>;
}
