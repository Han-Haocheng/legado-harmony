// cases/manga-page-source-extract/src/stub-entities.ts
// 边界替身（不入转写面）：Book / BookChapter 只保留被本 case 调用链读到的字段。
// 上游实体见 data/entities/Book.kt / BookChapter.kt；本 case 的转写面是
// data/repository/manga/MangaChapterPageLoader.ets#extractImageUrls 与 service/source/engine/Utils.ets#getAbsoluteURL。
export class Book {
  bookUrl: string;
  constructor(bookUrl) { this.bookUrl = bookUrl; }
}
export class BookChapter {
  index = 0;
  title = '';
  url = '';
  baseUrl = '';
  isVolume = false;
  getFileName(suffix = 'nb') { return '00000-x.' + suffix; }
}
