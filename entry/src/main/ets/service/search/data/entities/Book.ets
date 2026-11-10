// Kotlin 源: app/src/main/java/io/legado/app/data/entities/Book.kt（抽取版）+ constant/BookType.kt
//
// 逐行对齐上游：isLocal / isEpub / isImage / getUseReplaceRule / getReSegment。
// Kotlin 的 `val isLocal` 是扩展属性，这里改成方法 isLocal()（TS/ArkTS 没有扩展属性）。

export class BookType {
  static readonly text: number = 8;
  static readonly image: number = 64;
  static readonly local: number = 256;
  static readonly localTag: string = "loc_book";
  static readonly webDavTag: string = "webDav::";
}

export class Book {
  bookUrl: string;
  name: string;
  author: string;
  originName: string;
  origin: string;
  type: number;
  /** 上游 BookConfig.useReplaceRule；null = 跟随全局 replaceEnableDefault */
  useReplaceRule: boolean | null;
  /** 上游 BookConfig.reSegment（默认 false）；用私有字段 + getter 保留 Kotlin 的 getReSegment() 形状 */
  private reSegmentValue: boolean;

  constructor(
    bookUrl: string = "",
    name: string = "",
    author: string = "",
    originName: string = "",
    origin: string = BookType.localTag,
    type: number = BookType.text,
  ) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.originName = originName;
    this.origin = origin;
    this.type = type;
    this.useReplaceRule = null;
    this.reSegmentValue = false;
  }

  isLocal(): boolean {
    if (this.type === 0) {
      return this.origin === BookType.localTag || this.origin.startsWith(BookType.webDavTag);
    }
    return (this.type & BookType.local) !== 0;
  }

  isEpub(): boolean {
    return this.isLocal() && this.originName.toLowerCase().endsWith(".epub");
  }

  isImage(): boolean {
    return (this.type & BookType.image) !== 0;
  }

  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    if (this.useReplaceRule !== null) {
      return this.useReplaceRule;
    }
    //图片类书源 epub本地 默认关闭净化
    if (this.isImage() || this.isEpub()) {
      return false;
    }
    return defaultReplaceEnabled;
  }

  setReSegment(value: boolean): void {
    this.reSegmentValue = value;
  }

  getReSegment(): boolean {
    return this.reSegmentValue;
  }
}
