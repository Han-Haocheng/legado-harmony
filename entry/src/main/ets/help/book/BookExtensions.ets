// 上游 help/book/BookExtensions.kt 的最小集（逐函数对照，方法体逐行保留）。
// Kotlin 扩展属性 book.isEpub → TS 函数 isEpub(book)；调用点与顺序不变。

import { Book } from "../../data/entities/Book";
import { md5Encode16 } from "../../utils/MD5Utils";
import { FileDoc } from "../../service/localBook/import/Models";
import { BookType } from "../../constant/BookType";
import {
  distinctStrings,
  endsWithIgnoreCase,
  formatFileSize,
  isBlank,
  matchesRegex,
  splitNotBlank,
  trimJava,
} from "../../service/localBook/import/Utils";

/** 上游 AppPattern.fileNameRegex = Regex("[\\\\/:*?\"<>|.]")（含点号；见 getBookFolderNameNoCache 的 TODO） */
const FILE_NAME_REGEX: RegExp = /[\\\\/:*?"<>|.]/g;

/** 上游 companion 里的两条 kind 过滤正则（Java \\s / . 已展开） */
const FILE_SIZE_PATTERN: RegExp = /^[0-9][0-9,.]*[ \t\n\u000B\f\r]*(b|kb|M|G|T)$/i;
const WORD_COUNT_PATTERN: RegExp = /^[^\n\r\u0085\u2028\u2029]*?[0-9][^\n\r\u0085\u2028\u2029]*字$/;

export function isAudio(book: Book): boolean {
  return isType(book, BookType.audio);
}

export function isImage(book: Book): boolean {
  return isType(book, BookType.image);
}

export function isLocal(book: Book): boolean {
  if (book.type === 0) {
    return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag);
  }
  return isType(book, BookType.local);
}

export function isLocalTxt(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".txt");
}

export function isEpub(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".epub");
}

export function isUmd(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".umd");
}

export function isPdf(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".pdf");
}

export function isMobi(book: Book): boolean {
  return isLocal(book) && (endsWithIgnoreCase(book.originName, ".mobi") ||
    endsWithIgnoreCase(book.originName, ".azw3") ||
    endsWithIgnoreCase(book.originName, ".azw"));
}

export function isOnLineTxt(book: Book): boolean {
  return !isLocal(book) && isType(book, BookType.text);
}

/**
 * 上游 fun Book.getFolderNameNoCache(): String（help/book/BookExtensions.kt:609）
 * = name 去掉 AppPattern.fileNameRegex 后取前 9 位 + MD5Utils.md5Encode16(bookUrl)。
 *
 * 书缓存目录名（book_cache/<这个名字>/...）的唯一出处。上游 Book.getFolderName() 只是把它缓存进
 * Book.folderName 字段（Book.kt:376），值相同；产品 Book 实体没有该字段，直接调本函数。
 *
 * TODO(缺 constant/AppPattern.fileNameRegex)：产品 constant/AppPattern.ets 没有该正则，这里按上游同名值
 *   内联（字符集 [\\\\/:*?"<>|.]，含点号）；常量入库后改引用。
 * 注：data/repository/TranslationCacheRepositoryImpl.ets 内有一份同规则的 private 副本（早于本函数），
 *   收口时应改为调用本函数，避免两处规则漂移。
 */
export function getBookFolderNameNoCache(book: Book): string {
  const safeName: string = book.name.replace(FILE_NAME_REGEX, "");
  return safeName.substring(0, Math.min(9, safeName.length)) + md5Encode16(book.bookUrl);
}

export function isWebFile(book: Book): boolean {
  return isType(book, BookType.webFile);
}

export function isArchive(book: Book): boolean {
  return isType(book, BookType.archive);
}

export function getBookTypeName(book: Book): string {
  if (isLocalTxt(book)) return "TXT";
  if (isEpub(book)) return "EPUB";
  if (isUmd(book)) return "UMD";
  if (isPdf(book)) return "PDF";
  if (isMobi(book)) return "MOBI";
  if (isAudio(book)) return "有声书";
  if (isImage(book)) return "漫画";
  if (isOnLineTxt(book)) return "小说";
  if (isWebFile(book)) return "网页文件";
  return "未知类型";
}

/** 上游 fun Book.addType(types: Int)：只用到单值，vararg 收敛为单参数 */
export function addType(book: Book, types: number): void {
  book.type = book.type | types;
}

export function isType(book: Book, bookType: number): boolean {
  return (book.type & bookType) > 0;
}

export function upKind(book: Book): void {
  let kinds: string[] = [];
  const rawKind = book.kind;
  if (rawKind !== null) {
    const parts = splitNotBlank(rawKind, [",", "\n"]);
    for (let i = 0; i < parts.length; i++) {
      const item = parts[i];
      const trimmed = trimJava(item);
      if (!isBlank(item) &&
        !matchesRegex(FILE_SIZE_PATTERN, trimmed) &&
        !matchesRegex(WORD_COUNT_PATTERN, trimmed)) {
        kinds.push(item);
      }
    }
  }

  if (isLocal(book)) {
    // 添加格式
    const typeName = getBookTypeName(book);
    if (typeName !== "未知类型" && kinds.indexOf(typeName) < 0) {
      kinds.unshift(typeName);
    }
    // 添加大小
    try {
      const size = FileDoc.fromFile(book.bookUrl).size;
      if (size > 0) {
        kinds.push(formatFileSize(size));
      }
    } catch (error) {
      // ignore
    }
  }

  // 添加字数
  const wordCount = book.wordCount;
  if (wordCount !== null) {
    if (!isBlank(wordCount)) {
      kinds.push(wordCount);
    }
  }

  book.kind = distinctStrings(kinds).join(",");
}
