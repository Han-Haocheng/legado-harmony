import { BookContentProcess } from '../../data/entities/BookContentProcess';

/**
 * 逐项取自上游 `domain/gateway/BookContentProcessGateway.kt`（11 行）。
 * 差异：上游 `Flow<List<BookContentProcess>>` → 本端 `Promise<BookContentProcess[]>`（无 Flow 通道）。
 */
export interface BookContentProcessGateway {
  getForChapter(bookUrl: string, chapterIndex: number | null): Promise<BookContentProcess[]>;

  flowForChapter(bookUrl: string, chapterIndex: number | null): Promise<BookContentProcess[]>;

  nextOrder(bookUrl: string): Promise<number>;

  upsert(process: BookContentProcess): Promise<void>;

  setEnabled(id: string, enabled: boolean): Promise<void>;

  delete(id: string): Promise<void>;
}
