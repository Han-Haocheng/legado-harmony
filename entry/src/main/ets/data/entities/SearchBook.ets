/**
 * SearchBook — 上游 data/entities/SearchBook.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 searchBooks；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { Book } from './Book';

export class SearchBook {
  bookUrl: string = '';
  origin: string = '';
  originName: string = '';
  /** 上游 BookType.text */
  /** 上游 BookType.text（位标志 = 8）；本端 1.0 曾误写成字符串 'text' */
  type: number = 8;
  name: string = '';
  author: string = '';
  kind: string | null = null;
  coverUrl: string | null = null;
  intro: string | null = null;
  wordCount: string | null = null;
  latestChapterTitle: string | null = null;
  tocUrl: string = '';
  time: number = Date.now();
  variable: string | null = null;
  originOrder: number = 0;
  chapterWordCountText: string | null = null;
  chapterWordCount: number = -1;
  respondTime: number = -1;

  /**
   * 上游 data/entities/SearchBook.kt 的 toBook()：搜索命中 → 书架 Book（主键 bookUrl，其余字段直接映射）。
   * 差异：上游还复制 infoHtml / tocHtml，本端 SearchBook 与 Book 两个实体都还没有这两个字段
   * （上游这两个字段是「详情页 HTML 缓存」用途，本端详情页走即时抓取），待补字段时在这里补两行。
   */
  toBook(): Book {
    const book: Book = new Book();
    book.bookUrl = this.bookUrl;
    book.origin = this.origin;
    book.originName = this.originName;
    book.name = this.name;
    book.author = this.author;
    book.tocUrl = this.tocUrl;
    return book;
  }
}
