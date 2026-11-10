import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { BookMatchKey } from '../../domain/model/BookMatchKey';

/**
 * 逐行转写上游 `help/storage/BookRestorePlanner.kt`（228 行）。
 *
 * 平台边界（与 Kotlin 抽取版一致）：`java.io.File` / `java.net.URI` 换成 [LocalPathAdapter]；
 * `associateBy` → Map、`linkedMapOf` → Map（JS Map 保持插入顺序）、`partition` → 两次过滤。
 */
export class BookRestorePlan {
  readonly booksToUpdate: Book[];
  readonly booksToInsert: Book[];
  readonly booksToDelete: Book[];

  constructor(booksToUpdate: Book[], booksToInsert: Book[], booksToDelete: Book[]) {
    this.booksToUpdate = booksToUpdate;
    this.booksToInsert = booksToInsert;
    this.booksToDelete = booksToDelete;
  }

  /** 上游 `get() = booksToUpdate + booksToInsert` */
  booksToUpsert(): Book[] {
    const out: Book[] = [];
    for (const book of this.booksToUpdate) {
      out.push(book);
    }
    for (const book of this.booksToInsert) {
      out.push(book);
    }
    return out;
  }
}

export class LocalBookLocationStatus {
  static readonly Available: string = 'Available';
  static readonly Missing: string = 'Missing';
  /** 存储离线、权限失效等原因导致无法确认，不能据此删除书籍。 */
  static readonly Unknown: string = 'Unknown';
}

/**
 * 平台边界：上游直接用 java.io.File / java.net.URI 做路径规整。
 * 每个方法返回 null 表示「上游 runCatching 失败」的那一支。
 */
export interface LocalPathAdapter {
  /** File(URI(value)).path；不是合法 file URI 或无法解析时返回 null */
  pathOf(fileUri: string): string | null;
  /** File(path).canonicalPath */
  canonicalPath(path: string): string | null;
  /** File(path).absolutePath */
  absolutePath(path: string): string;
}

class OnlineWorkKey {
  readonly nameKey: string;
  readonly authorKey: string;
  readonly categoryBits: number;

  constructor(nameKey: string, authorKey: string, categoryBits: number) {
    this.nameKey = nameKey;
    this.authorKey = authorKey;
    this.categoryBits = categoryBits;
  }

  /** 上游 data class 的 equals/hashCode：用不可打印分隔符拼成 Map 键 */
  render(): string {
    return this.nameKey + '\u0000' + this.authorKey + '\u0000' + this.categoryBits.toString();
  }
}

class LocalBookResolution {
  readonly targetBookUrl: string;
  readonly duplicateBookUrls: string[];

  constructor(targetBookUrl: string, duplicateBookUrls: string[]) {
    this.targetBookUrl = targetBookUrl;
    this.duplicateBookUrls = duplicateBookUrls;
  }
}

/**
 * 规划书架恢复操作，避免旧备份中的本地文件旧路径生成重复书籍。
 */
export function planBookRestore(
  restoredBooks: Book[],
  existingBooks: Book[],
  ignoreLocalBook: boolean,
  locationStatus: (bookUrl: string) => LocalBookLocationStatus,
  normalizeLocation: (bookUrl: string) => string,
): BookRestorePlan {
  const existingBookUrls = new Set<string>();
  for (const book of existingBooks) {
    existingBookUrls.add(book.bookUrl);
  }
  const activeBooks = new Map<string, Book>();
  for (const book of existingBooks) {
    activeBooks.set(book.bookUrl, book);
  }
  const booksToUpsert = new Map<string, Book>();
  const booksToDelete = new Map<string, Book>();
  const locationStatusCache = new Map<string, LocalBookLocationStatus>();

  const cachedLocationStatus = (bookUrl: string): LocalBookLocationStatus => {
    const cached = locationStatusCache.get(bookUrl);
    if (cached !== undefined) {
      return cached;
    }
    const status = locationStatus(bookUrl);
    locationStatusCache.set(bookUrl, status);
    return status;
  };

  const filtered = filterConflictingOnlineBooks(restoredBooks, existingBooks);
  for (const restoredBook of filtered) {
    if (ignoreLocalBook && Book.isLocal(restoredBook)) {
      continue;
    }

    const resolution = Book.isLocal(restoredBook)
      ? resolveLocalBookTarget(
        restoredBook,
        Array.from(activeBooks.values()),
        cachedLocationStatus,
        normalizeLocation,
      )
      : new LocalBookResolution(restoredBook.bookUrl, []);

    for (const duplicateBookUrl of resolution.duplicateBookUrls) {
      const duplicateBook = activeBooks.get(duplicateBookUrl);
      if (duplicateBook === undefined) {
        continue;
      }
      activeBooks.delete(duplicateBookUrl);
      booksToUpsert.delete(duplicateBookUrl);
      if (existingBookUrls.has(duplicateBookUrl)) {
        booksToDelete.set(duplicateBookUrl, duplicateBook);
      }
    }

    const restoredForSave = restoredBook.copy({ bookUrl: resolution.targetBookUrl });
    booksToDelete.delete(restoredForSave.bookUrl);
    booksToUpsert.set(restoredForSave.bookUrl, restoredForSave);
    activeBooks.set(restoredForSave.bookUrl, restoredForSave);
  }

  const booksToUpdate: Book[] = [];
  const booksToInsert: Book[] = [];
  for (const book of booksToUpsert.values()) {
    if (existingBookUrls.has(book.bookUrl)) {
      booksToUpdate.push(book);
    } else {
      booksToInsert.push(book);
    }
  }
  return new BookRestorePlan(booksToUpdate, booksToInsert, Array.from(booksToDelete.values()));
}

/**
 * 快照无法区分换源和另一设备独立入架。同作品已有在架副本时，只恢复已在架的 URL。
 * 本机只有临时副本时，可以恢复备份里唯一的在架副本，并保留其他 URL 的临时进度。
 */
function filterConflictingOnlineBooks(restoredBooks: Book[], existingBooks: Book[]): Book[] {
  const existingOnlineByUrl = new Map<string, Book>();
  for (const book of existingBooks) {
    if (!Book.isLocal(book)) {
      existingOnlineByUrl.set(book.bookUrl, book);
    }
  }
  const existingGroups = new Map<string, Book[]>();
  for (const book of Array.from(existingOnlineByUrl.values())) {
    const key = onlineWorkKeyOf(book);
    if (key === null) {
      continue;
    }
    const bucket = existingGroups.get(key.render());
    if (bucket === undefined) {
      existingGroups.set(key.render(), [book]);
    } else {
      bucket.push(book);
    }
  }
  const shelvedBackupUrls = new Map<string, string[]>();
  for (const book of restoredBooks) {
    if (Book.isType(book, BookType.notShelf)) {
      continue;
    }
    const key = onlineWorkKeyOf(book);
    if (key === null) {
      continue;
    }
    const bucket = shelvedBackupUrls.get(key.render());
    if (bucket === undefined) {
      shelvedBackupUrls.set(key.render(), [book.bookUrl]);
    } else {
      bucket.push(book.bookUrl);
    }
  }

  const result: Book[] = [];
  for (const restoredBook of restoredBooks) {
    if (Book.isLocal(restoredBook)) {
      result.push(restoredBook);
      continue;
    }
    const isTemporary = Book.isType(restoredBook, BookType.notShelf);
    const existing = existingOnlineByUrl.get(restoredBook.bookUrl);
    const existingIsTemporary = existing === undefined ? null : Book.isType(existing, BookType.notShelf);
    // URL 一致时沿用恢复，备份临时行不把本机在架书移出书架。
    if (existingIsTemporary === false) {
      if (!isTemporary) {
        result.push(restoredBook);
      }
      continue;
    }

    const key = onlineWorkKeyOf(restoredBook);
    if (key === null) {
      result.push(restoredBook);
      continue;
    }
    const existingGroup = existingGroups.get(key.render());
    if (existingGroup === undefined) {
      result.push(restoredBook);
      continue;
    }
    const backupUrls = shelvedBackupUrls.get(key.render());
    const urls: string[] = backupUrls === undefined ? [] : dedupe(backupUrls);
    if (isTemporary) {
      if (existingIsTemporary === true && urls.length === 0) {
        result.push(restoredBook);
      }
    } else if (urls.length === 1 && urls[0] === restoredBook.bookUrl
      && allTemporary(existingGroup)) {
      result.push(restoredBook);
    }
  }
  return result;
}

function onlineWorkKeyOf(book: Book): OnlineWorkKey | null {
  if (Book.isLocal(book)) {
    return null;
  }
  const nameKey = BookMatchKey.of(book.name);
  const authorKey = BookMatchKey.of(book.author);
  if (isBlank(nameKey) || isBlank(authorKey)) {
    return null;
  }
  return new OnlineWorkKey(
    nameKey,
    authorKey,
    book.type & (BookType.allBookType | BookType.video),
  );
}

function resolveLocalBookTarget(
  restoredBook: Book,
  activeBooks: Book[],
  locationStatus: (bookUrl: string) => LocalBookLocationStatus,
  normalizeLocation: (bookUrl: string) => string,
): LocalBookResolution {
  let exactBook: Book | null = null;
  for (const book of activeBooks) {
    if (book.bookUrl === restoredBook.bookUrl) {
      exactBook = book;
      break;
    }
  }
  const restoredLocation = normalizeLocation(restoredBook.bookUrl);
  const sameLocationBooks: Book[] = [];
  for (const book of activeBooks) {
    if (Book.isLocal(book) && normalizeLocation(book.bookUrl) === restoredLocation) {
      sameLocationBooks.push(book);
    }
  }
  let hasSameLocationAlias = false;
  for (const book of sameLocationBooks) {
    if (book.bookUrl !== restoredBook.bookUrl) {
      hasSameLocationAlias = true;
      break;
    }
  }
  if (sameLocationBooks.length > 0
    && (locationStatus(restoredBook.bookUrl) === LocalBookLocationStatus.Available
      || hasSameLocationAlias)) {
    let targetBook: Book;
    if (exactBook !== null) {
      targetBook = exactBook;
    } else {
      let availableBook: Book | null = null;
      for (const book of sameLocationBooks) {
        if (locationStatus(book.bookUrl) === LocalBookLocationStatus.Available) {
          availableBook = book;
          break;
        }
      }
      targetBook = availableBook !== null ? availableBook : sameLocationBooks[0];
    }
    const duplicates: string[] = [];
    for (const book of sameLocationBooks) {
      if (book.bookUrl !== targetBook.bookUrl) {
        duplicates.push(book.bookUrl);
      }
    }
    return new LocalBookResolution(targetBook.bookUrl, dedupe(duplicates));
  }

  const compatibleBooks: Book[] = [];
  for (const book of activeBooks) {
    if (isRelocatedCopyOf(book, restoredBook)) {
      compatibleBooks.push(book);
    }
  }
  const candidateBookUrls: string[] = [restoredBook.bookUrl];
  for (const book of compatibleBooks) {
    if (candidateBookUrls.indexOf(book.bookUrl) < 0) {
      candidateBookUrls.push(book.bookUrl);
    }
  }
  const candidateStatuses = new Map<string, LocalBookLocationStatus>();
  for (const url of candidateBookUrls) {
    candidateStatuses.set(url, locationStatus(url));
  }
  const availableLocations: string[] = [];
  let hasUnknownLocation = false;
  for (const url of candidateBookUrls) {
    const status = candidateStatuses.get(url);
    if (status === LocalBookLocationStatus.Available) {
      availableLocations.push(url);
    }
    if (status === LocalBookLocationStatus.Unknown) {
      hasUnknownLocation = true;
    }
  }
  if (!hasUnknownLocation && availableLocations.length === 1) {
    const targetBookUrl = availableLocations[0];
    const duplicates: string[] = [];
    for (const book of compatibleBooks) {
      if (book.bookUrl !== targetBookUrl
        && candidateStatuses.get(book.bookUrl) === LocalBookLocationStatus.Missing) {
        duplicates.push(book.bookUrl);
      }
    }
    return new LocalBookResolution(targetBookUrl, dedupe(duplicates));
  }

  return new LocalBookResolution(
    exactBook !== null ? exactBook.bookUrl : restoredBook.bookUrl,
    [],
  );
}

function isRelocatedCopyOf(candidate: Book, other: Book): boolean {
  return Book.isLocal(candidate)
    && !isBlank(candidate.originName)
    && candidate.originName === other.originName
    && !isBlank(candidate.name)
    && candidate.name === other.name
    && candidate.author === other.author;
}

export function normalizeLocalBookLocation(bookUrl: string, paths: LocalPathAdapter): string {
  const value = trim(bookUrl);
  if (value.length === 0) {
    return value;
  }
  if (startsWithIgnoreCase(value, 'content://')) {
    return value;
  }
  let path: string;
  if (startsWithIgnoreCase(value, 'file://')) {
    const parsed = paths.pathOf(value);
    path = parsed === null ? substringAfter(value, 'file://') : parsed;
  } else {
    path = value;
  }
  const canonical = paths.canonicalPath(path);
  return canonical === null ? paths.absolutePath(path) : canonical;
}

// ---------- ArkTS 没有的 Kotlin/JS 内建函数（实现逐行对齐 Java/Kotlin 语义） ----------

function isBlank(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    if (!isWhitespace(value.charAt(i))) {
      return false;
    }
  }
  return true;
}

function isWhitespace(ch: string): boolean {
  const code = ch.charCodeAt(0);
  return code === 0x20 || code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d
    || code === 0x00a0 || code === 0x1680 || code === 0x2028 || code === 0x2029 || code === 0x202f
    || code === 0x205f || code === 0x3000 || (code >= 0x2000 && code <= 0x200a);
}

/** Kotlin `String.trim()` 去掉首尾 `<= ' '` 的字符（与 `\s` 不同，按 Kotlin 实现） */
function trim(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && value.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && value.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return value.substring(start, end);
}

function startsWithIgnoreCase(value: string, prefix: string): boolean {
  return value.substring(0, prefix.length).toLowerCase() === prefix.toLowerCase();
}

/** Kotlin `String.substringAfter(delimiter)`：不存在时返回原串 */
function substringAfter(value: string, delimiter: string): string {
  const index = value.indexOf(delimiter);
  return index < 0 ? value : value.substring(index + delimiter.length);
}

function dedupe(values: string[]): string[] {
  const out: string[] = [];
  for (const value of values) {
    if (out.indexOf(value) < 0) {
      out.push(value);
    }
  }
  return out;
}

function allTemporary(books: Book[]): boolean {
  for (const book of books) {
    if (!Book.isType(book, BookType.notShelf)) {
      return false;
    }
  }
  return true;
}
