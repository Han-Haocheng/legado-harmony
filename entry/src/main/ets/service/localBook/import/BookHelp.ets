// 上游 help/book/BookHelp.kt 的最小集：两个纯格式化函数 + 两个缓存目录边界（逐行对照）。

import { AppPattern, Book } from "./Models";
import { replaceAllRegex, trimControl } from "./Utils";

let clearCacheSink: (book: Book) => void = (_book: Book): void => {};
let updateCacheFolderSink: (oldBook: Book, newBook: Book) => void =
  (_oldBook: Book, _newBook: Book): void => {};

export class BookHelp {
  /** 边界：替代 BookHelp.clearCache（平台缓存目录清理） */
  static setSinks(
    clearCache: (book: Book) => void,
    updateCacheFolder: (oldBook: Book, newBook: Book) => void,
  ): void {
    clearCacheSink = clearCache;
    updateCacheFolderSink = updateCacheFolder;
  }

  static clearCache(book: Book): void {
    clearCacheSink(book);
  }

  static updateCacheFolder(oldBook: Book, newBook: Book): void {
    updateCacheFolderSink(oldBook, newBook);
  }

  /** 格式化书名 */
  static formatBookName(name: string): string {
    return trimControl(replaceAllRegex(name, AppPattern.nameRegex, ""));
  }

  /** 格式化作者 */
  static formatBookAuthor(author: string): string {
    return trimControl(replaceAllRegex(author, AppPattern.authorRegex, ""));
  }

  private constructor() {}
}
