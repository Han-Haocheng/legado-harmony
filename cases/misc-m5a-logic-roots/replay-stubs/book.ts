// 边界替身：data/entities/Book（胶囊适配器用到的字段面：bookUrl/name/author/origin/getDisplayCover）。
export class Book {
  bookUrl: string;
  name: string;
  author: string;
  origin: string;
  coverUrl: string | null;
  customCoverUrl: string | null;

  constructor(bookUrl: string = '', name: string = '', author: string = '', origin: string = '',
    coverUrl: string | null = null, customCoverUrl: string | null = null) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.origin = origin;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
  }

  getDisplayCover(): string | null {
    return this.customCoverUrl === null || this.customCoverUrl === '' ? this.coverUrl : this.customCoverUrl;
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
