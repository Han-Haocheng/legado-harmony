// Kotlin 源: app/src/main/java/io/legado/app/data/dao/SearchContentHistoryDao.kt（同步最小集）
//
// Room 的 Flow 查询（getAll / getByBook）属 UI 观察链，未翻译（README §3）。
import { SearchContentHistory } from "../entities/SearchContentHistory";

export interface SearchContentHistoryDao {
  insert(history: SearchContentHistory): void;
  delete(id: number): void;
  deleteByBook(bookName: string | null, bookAuthor: string | null): void;
  deleteAll(): void;
  get(bookName: string | null, bookAuthor: string | null, query: string): SearchContentHistory | null;
}
