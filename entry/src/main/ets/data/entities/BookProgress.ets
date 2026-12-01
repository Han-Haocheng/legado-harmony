import { Book } from './Book';

/**
 * BookProgress — 上游 data/entities/BookProgress.kt 逐项复刻（6 个字段 + 1 个次构造）。
 * 纯内存视图对象，无 Room 表、无 DAO。
 *
 * 差异（平台边界）：
 *  - 上游次构造 constructor(book: Book) 在本端表达为静态工厂 fromBook(book)：ArkTS 类不支持多构造签名。
 *  - 上游主构造无默认值；本端按产品侧既有写法给字段默认值（0 / '' / null），供 JSON 还原路径使用。
 */
export class BookProgress {
  name: string = '';
  author: string = '';
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durChapterTime: number = 0;
  durChapterTitle: string | null = null;

  /** 上游次构造 constructor(book: Book)：逐字段同名取值。 */
  static fromBook(book: Book): BookProgress {
    const progress = new BookProgress();
    progress.name = book.name;
    progress.author = book.author;
    progress.durChapterIndex = book.durChapterIndex;
    progress.durChapterPos = book.durChapterPos;
    progress.durChapterTime = book.durChapterTime;
    progress.durChapterTitle = book.durChapterTitle;
    return progress;
  }
}
