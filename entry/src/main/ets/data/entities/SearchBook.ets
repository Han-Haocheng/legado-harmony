/**
 * SearchBook — 上游 data/entities/SearchBook.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 searchBooks；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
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
}
