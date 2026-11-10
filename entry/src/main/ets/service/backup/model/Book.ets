import { BookType } from '../../../constant/BookType';

/**
 * 上游 `data/entities/Book.kt`（515 行）的最小集：BookRestorePlanner 只读这 6 个字段。
 * Kotlin 的 data class copy(bookUrl = ...) → copy(patch) + XxxPatch（ArkTS 禁 Partial）。
 */
export interface BookPatch {
  bookUrl?: string;
  name?: string;
  author?: string;
  originName?: string;
  origin?: string;
  type?: number;
}

export class Book {
  bookUrl: string;
  name: string;
  author: string;
  originName: string;
  origin: string;
  type: number;

  constructor(
    bookUrl: string = '',
    name: string = '',
    author: string = '',
    originName: string = '',
    origin: string = '',
    type: number = 0,
  ) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.originName = originName;
    this.origin = origin;
    this.type = type;
  }

  copy(patch: BookPatch): Book {
    const book = new Book(
      patch.bookUrl === undefined ? this.bookUrl : patch.bookUrl,
      patch.name === undefined ? this.name : patch.name,
      patch.author === undefined ? this.author : patch.author,
      patch.originName === undefined ? this.originName : patch.originName,
      patch.origin === undefined ? this.origin : patch.origin,
      patch.type === undefined ? this.type : patch.type,
    );
    return book;
  }

  /** 上游 `help/book/BookExtensions.kt: val Book.isLocal` */
  isLocal(): boolean {
    if (this.type === 0) {
      return this.origin === BookType.localTag || this.origin.startsWith(BookType.webDavTag);
    }
    return this.isType(BookType.local);
  }

  /** 上游 `fun Book.isType(bookType: Int) = type and bookType > 0` */
  isType(bookType: number): boolean {
    return ((this.type & bookType) > 0);
  }

  /** 上游 data class 的顺序 (first, second) 比较用不到；这里只按 bookUrl 判等（上游 hashCode = url.hashCode） */
  equals(other: Book): boolean {
    return other.bookUrl === this.bookUrl;
  }
}
