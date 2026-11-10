// Kotlin 源: app/src/main/java/io/legado/app/data/entities/SearchContentHistory.kt（去 Room 注解）
export class SearchContentHistory {
  id: number;
  bookName: string | null;
  bookAuthor: string | null;
  query: string;
  time: number;

  constructor(
    id: number = 0,
    bookName: string | null = null,
    bookAuthor: string | null = null,
    query: string = "",
    time: number = Date.now(),
  ) {
    this.id = id;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.query = query;
    this.time = time;
  }
}
