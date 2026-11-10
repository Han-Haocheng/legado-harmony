// 上游 model/localBook/LocalBookImportPlanner.kt（逐行对照）。

import { Book } from "../../service/localBook/import/Models";
import { BookType } from "../../constant/BookType";
import { isArchive, isLocal } from "../../help/book/BookExtensions";
import { isBlank } from "../../service/localBook/import/Utils";

/**
 * 导入本地文件时，判断能否复用书架里那条同名、但文件已经读不到的记录。
 *
 * @returns 可复用的旧记录；null 表示应当新建。
 */
export function planLocalBookImportReuse(
  existingBook: Book | null,
  existingFileReadable: boolean,
  importedFileName: string,
  importedBookUrl: string,
): Book | null {
  if (existingBook === null) return null;
  const book = existingBook;
  if (book.bookUrl === importedBookUrl) return null;
  if (existingFileReadable) return null;
  if (!matchesImportedFile(book, importedFileName)) return null;
  return book;
}

function matchesImportedFile(book: Book, importedFileName: string): boolean {
  return isLocal(book) &&
    !isArchive(book) &&
    book.origin === BookType.localTag &&
    !isBlank(book.originName) &&
    book.originName === importedFileName;
}
