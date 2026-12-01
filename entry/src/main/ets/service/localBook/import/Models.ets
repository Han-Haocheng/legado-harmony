// 上游 Kotlin 数据模型的最小等价物（逐字段对应 src/ 下的 .kt）。
//
// 语义对齐：
//   1. FileDoc.fromUri / fromFile 在 Kotlin 侧是 companion 探测，这里改为模块级注入
//      （setFromUriProbe / setFromFileProbe），与 src/io/legado/app/utils/FileDoc.kt 一一对应。
//
// 批 4：Book 已并回 data/entities/Book.ets，本文件不再声明实体。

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
  /** 上游 AppPattern.useHtmlRegex = Regex("<usehtml>.*?</usehtml>", DOT_MATCHES_ALL) */
  static readonly useHtmlRegex: RegExp = new RegExp("<usehtml>[\\s\\S]*?</usehtml>");
  /** 上游 AppPattern.imgRegex = Regex("(.*)((?:data|https?):[\\s\\S]+)$")：从正文标题拆出段评图 */
  static readonly imgRegex: RegExp = new RegExp("(.*)((?:data|https?):[\\s\\S]+)$");
  /** 上游 AppPattern.LFRegex = "\\n".toRegex()（正文按换行切段时用） */
  static readonly LFRegex: RegExp = new RegExp("\\n", "g");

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

// Book / BookPatch 曾经在这里复制了一份上游 data/entities/Book.kt 的最小集；
// 批 4 已把所有切片并回 data/entities/Book.ets（唯一声明），Book.copy(patch) 也搬了过去。
// 本文件只保留「上游没有对应的独立实体文件」的边界类型：AppPattern、异常、Pair、FileDoc、ImportBook。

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
