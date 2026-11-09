/**
 * 书签。字段与上游 data/entities/Bookmark.kt 对齐：
 * 主键是 time（毫秒时间戳），按 bookUrl 关联本书（上游按书名+作者关联以支持换源，
 * 鸿蒙端 MVP 只支持本地书，直接用 bookUrl）。
 */
export class Bookmark {
  /** 主键：创建时间（毫秒） */
  time: number = 0;
  bookName: string = '';
  bookAuthor: string = '';
  bookUrl: string = '';
  chapterIndex: number = 0;
  chapterPos: number = 0;
  chapterName: string = '';
  /** 书内正文片段（预留） */
  bookText: string = '';
  /** 书签正文摘录 */
  content: string = '';

  static copyOf(other: Bookmark): Bookmark {
    const bm = new Bookmark();
    bm.time = other.time;
    bm.bookName = other.bookName;
    bm.bookAuthor = other.bookAuthor;
    bm.bookUrl = other.bookUrl;
    bm.chapterIndex = other.chapterIndex;
    bm.chapterPos = other.chapterPos;
    bm.chapterName = other.chapterName;
    bm.bookText = other.bookText;
    bm.content = other.content;
    return bm;
  }
}
