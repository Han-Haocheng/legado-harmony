// 上游 Kotlin 数据模型的最小等价物（逐字段对应 src/ 下的 .kt）。
//
// 语义对齐：
//   1. Book 用 class + 显式构造函数（ArkTS 不做结构化对象字面量推断）。
//   2. Book.copy(...) 对应 Kotlin data class 的 copy：只覆盖传入的字段。
//   3. FileDoc.fromUri / fromFile 在 Kotlin 侧是 companion 探测，这里改为模块级注入
//      （setFromUriProbe / setFromFileProbe），与 src/io/legado/app/utils/FileDoc.kt 一一对应。

export class BookType {
  /** 4 视频 */
  static readonly video: number = 0b100;
  /** 8 文本 */
  static readonly text: number = 0b1000;
  /** 32 音频 */
  static readonly audio: number = 0b100000;
  /** 64 图片 */
  static readonly image: number = 0b1000000;
  /** 128 只提供下载服务的网站 */
  static readonly webFile: number = 0b10000000;
  /** 256 本地 */
  static readonly local: number = 0b100000000;
  /** 512 压缩包 */
  static readonly archive: number = 0b1000000000;
  /** 本地书籍书源标志 */
  static readonly localTag: string = "loc_book";
  /** 书源已 webDav:: 开头的书籍 */
  static readonly webDavTag: string = "webDav::";

  private constructor() {}
}

/**
 * 上游 constant/AppPattern.kt 的最小集。
 * 正则方言：Java `\\s` = [ \t\n\x0B\f\r]，`.` 不匹配 \n \r \u0085 \u2028 \u2029；
 * JS 的 \s/. 口径不同，这里逐字符类展开，并显式补 ^$ 锚点等价 Kotlin Regex.matches。
 */
const JAVA_SPACE: string = "[ \\t\\n\\u000B\\f\\r]";
const JAVA_DOT: string = "[^\\n\\r\\u0085\\u2028\\u2029]";

export class AppPattern {
  static readonly nameRegex: RegExp = new RegExp(
    JAVA_SPACE + "+作" + JAVA_SPACE + "*者" + JAVA_DOT + "*|" +
    JAVA_SPACE + "+[^ \\t\\n\\u000B\\f\\r]+" + JAVA_SPACE + "+著",
  );
  static readonly authorRegex: RegExp = new RegExp(
    "^" + JAVA_SPACE + "*作" + JAVA_SPACE + "*者[:：" + " \\t\\n\\u000B\\f\\r]+|" +
    JAVA_SPACE + "+著",
  );
  static readonly bookFileRegex: RegExp = new RegExp(
    "^" + JAVA_DOT + "*\\.(txt|epub|umd|pdf|mobi|azw3|azw)$", "i",
  );
  static readonly archiveFileRegex: RegExp = new RegExp(
    "^" + JAVA_DOT + "*\\.(zip|cbz|rar|7z)$", "i",
  );

  private constructor() {}
}

/** 上游 exception/NoStackTraceException.kt */
export class NoStackTraceException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "NoStackTraceException";
  }
}

/** 上游 exception/EmptyFileException.kt */
export class EmptyFileException extends NoStackTraceException {
  constructor(msg: string) {
    super(msg);
    this.name = "EmptyFileException";
  }
}

/** java.io.FileNotFoundException（FileDoc.fromUri/fromFile 探测失败） */
export class FileNotFoundException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "FileNotFoundException";
  }
}

/** java.lang.IllegalArgumentException（对应 Kotlin require/requireNotNull） */
export class IllegalArgumentException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "IllegalArgumentException";
  }
}

/** Kotlin Pair<A, B>（只用到 first/second） */
export class Pair<A, B> {
  first: A;
  second: B;

  constructor(first: A, second: B) {
    this.first = first;
    this.second = second;
  }
}

/** Book.copy 的补丁参数：只覆盖传入的字段 */
export interface BookPatch {
  bookUrl?: string;
  origin?: string;
  originName?: string;
  name?: string;
  author?: string;
  kind?: string | null;
  coverUrl?: string | null;
  intro?: string | null;
  type?: number;
  latestChapterTime?: number;
  order?: number;
  wordCount?: string | null;
}

/** 上游 data/entities/Book.kt 的最小集（见 src/io/legado/app/data/entities/Book.kt） */
export class Book {
  bookUrl: string;
  origin: string;
  originName: string;
  name: string;
  author: string;
  kind: string | null;
  coverUrl: string | null;
  intro: string | null;
  type: number;
  latestChapterTime: number;
  order: number;
  wordCount: string | null;

  constructor(
    bookUrl: string = "",
    origin: string = BookType.localTag,
    originName: string = "",
    name: string = "",
    author: string = "",
    kind: string | null = null,
    coverUrl: string | null = null,
    intro: string | null = null,
    type: number = BookType.text,
    latestChapterTime: number = 0,
    order: number = 0,
    wordCount: string | null = null,
  ) {
    this.bookUrl = bookUrl;
    this.origin = origin;
    this.originName = originName;
    this.name = name;
    this.author = author;
    this.kind = kind;
    this.coverUrl = coverUrl;
    this.intro = intro;
    this.type = type;
    this.latestChapterTime = latestChapterTime;
    this.order = order;
    this.wordCount = wordCount;
  }

  /** Kotlin data class copy(...)：未出现的字段沿用 this 的值 */
  copy(patch: BookPatch | null = null): Book {
    const p: BookPatch = patch === null ? {} : patch;
    return new Book(
      p.bookUrl !== undefined ? p.bookUrl : this.bookUrl,
      p.origin !== undefined ? p.origin : this.origin,
      p.originName !== undefined ? p.originName : this.originName,
      p.name !== undefined ? p.name : this.name,
      p.author !== undefined ? p.author : this.author,
      p.kind !== undefined ? p.kind : this.kind,
      p.coverUrl !== undefined ? p.coverUrl : this.coverUrl,
      p.intro !== undefined ? p.intro : this.intro,
      p.type !== undefined ? p.type : this.type,
      p.latestChapterTime !== undefined ? p.latestChapterTime : this.latestChapterTime,
      p.order !== undefined ? p.order : this.order,
      p.wordCount !== undefined ? p.wordCount : this.wordCount,
    );
  }
}

let fromUriProbe: (uri: string, isDir: boolean) => FileDoc = (uri: string, _isDir: boolean): FileDoc => {
  throw new FileNotFoundException(uri);
};
let fromFileProbe: (path: string) => FileDoc = (path: string): FileDoc => {
  throw new FileNotFoundException(path);
};

/** 上游 utils/FileDocExtensions.kt 中 FileDoc 数据类的最小集 */
export class FileDoc {
  readonly name: string;
  readonly isDir: boolean;
  readonly size: number;
  readonly lastModified: number;
  readonly uri: string;

  constructor(name: string, isDir: boolean, size: number, lastModified: number, uri: string) {
    this.name = name;
    this.isDir = isDir;
    this.size = size;
    this.lastModified = lastModified;
    this.uri = uri;
  }

  /** 上游 toString()：content-scheme 取 uri，否则取 uri.path；抽取后统一为 uri 文本 */
  toString(): string {
    return this.uri;
  }

  static setProbes(
    uriProbe: (uri: string, isDir: boolean) => FileDoc,
    fileProbe: (path: string) => FileDoc,
  ): void {
    fromUriProbe = uriProbe;
    fromFileProbe = fileProbe;
  }

  static fromUri(uri: string, isDir: boolean): FileDoc {
    return fromUriProbe(uri, isDir);
  }

  static fromFile(path: string): FileDoc {
    return fromFileProbe(path);
  }
}

/** 上游 ui/book/import/local/ImportBook.kt */
export class ImportBook {
  readonly file: FileDoc;
  readonly isOnBookShelf: boolean;

  constructor(file: FileDoc, isOnBookShelf: boolean = false) {
    this.file = file;
    this.isOnBookShelf = isOnBookShelf;
  }

  get name(): string {
    return this.file.name;
  }

  get isDir(): boolean {
    return this.file.isDir;
  }

  get size(): number {
    return this.file.size;
  }

  get lastModified(): number {
    return this.file.lastModified;
  }

  get selectionId(): string {
    return this.file.toString();
  }
}

/** 边界：压缩包解压出来的单个条目（见 src/io/legado/app/model/localBook/LocalBook.kt） */
export interface ExtractedFile {
  name: string;
}
