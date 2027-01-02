// 边界替身：data/entities/Book / BookChapter / BookSource（CacheBook 与 CacheBookService 用到的字段面）。
export class Book {
  bookUrl: string;
  name: string;
  origin: string;
  tocUrl: string;
  totalChapterNum: number;
  durChapterIndex: number;
  type: number;
  originName: string;

  constructor(bookUrl: string = '', name: string = '', origin: string = '', tocUrl: string = '',
    totalChapterNum: number = 0, durChapterIndex: number = 0, type: number = 0,
    originName: string = '') {
    this.bookUrl = bookUrl;
    this.name = name;
    this.origin = origin;
    this.tocUrl = tocUrl;
    this.totalChapterNum = totalChapterNum;
    this.durChapterIndex = durChapterIndex;
    this.type = type;
    this.originName = originName;
  }
}

export class BookChapter {
  bookUrl: string;
  index: number;
  title: string;

  constructor(bookUrl: string = '', index: number = 0, title: string = '') {
    this.bookUrl = bookUrl;
    this.index = index;
    this.title = title;
  }
}

export class BookSource {
  bookSourceUrl: string;
  bookSourceName: string;

  constructor(bookSourceUrl: string = '', bookSourceName: string = '') {
    this.bookSourceUrl = bookSourceUrl;
    this.bookSourceName = bookSourceName;
  }
}
