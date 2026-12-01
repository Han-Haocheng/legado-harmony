import { BookMarking } from '../../data/entities/BookMarking';

/** 逐项取自上游 `domain/gateway/BookMarkingGateway.kt`（19 行）；Flow→Promise。 */
export interface BookMarkingGateway {
  /** 全部划线与笔记，供书签管理页按书聚合和跨书搜索。 */
  flowAll(): Promise<BookMarking[]>;

  /** 按「书名+作者」查，供保存去重/定位；chapterIndex 可空。 */
  getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): Promise<BookMarking[]>;

  /** 按「书名+作者」订阅全部章节，供目录 Sheet 笔记页跨源展示。 */
  flowByBook(bookName: string, bookAuthor: string): Promise<BookMarking[]>;

  getById(id: string): Promise<BookMarking | null>;

  upsert(bookMarking: BookMarking): Promise<void>;

  setEnabled(id: string, enabled: boolean): Promise<void>;

  delete(id: string): Promise<void>;
}
