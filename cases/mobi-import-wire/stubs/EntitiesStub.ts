// 实体 / DAO 重放替身（mobi-import-wire，非产品树）。
// 可证范围：ImportService 的 Book.isMobi/isPdf/isEpub/isUmd/isVideo/isAudio 判定面与 BookChapter 字段面；
// 失效范围：实体序列化、RDB / DAO 语义（repoimpl 域 case 覆盖）。
export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  originName: string = '';
  origin: string = 'local';
  type: number = 0;
  intro: string | null = null;
  totalChapterNum: number = 0;
  latestChapterTitle: string = '';
  coverUrl: string | null = null;
  static isLocal(book: Book): boolean { return book.origin === 'local'; }
  static endsWithIgnoreCase(text: string, suffix: string): boolean {
    return text.toLowerCase().endsWith(suffix.toLowerCase());
  }
  static isPdf(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.pdf');
  }
  static isEpub(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.epub');
  }
  static isUmd(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.umd');
  }
  static isMobi(book: Book): boolean {
    return Book.isLocal(book) && (Book.endsWithIgnoreCase(book.originName, '.mobi') ||
      Book.endsWithIgnoreCase(book.originName, '.azw3') ||
      Book.endsWithIgnoreCase(book.originName, '.azw'));
  }
  static isVideo(_book: Book): boolean { return false; }
  static isAudio(_book: Book): boolean { return false; }
}
export class BookChapter {
  index: number = 0;
  bookUrl: string = '';
  title: string = '';
  url: string = '';
  isVolume: boolean = false;
  variable: string | null = null;
  private variableMap: Map<string, string> = new Map<string, string>();
  putVariable(key: string, value: string | null): boolean {
    const existed: boolean = this.variableMap.has(key);
    if (value === null) this.variableMap.delete(key); else this.variableMap.set(key, value);
    return existed;
  }
  getVariable(key: string): string { return this.variableMap.get(key) ?? ''; }
}
export class BookGroup {}
export class TagGroupRule {}
export class BookRepository {}
export class BookChapterDao {}
export class BookDao {}
export class BookGroupDao {}
