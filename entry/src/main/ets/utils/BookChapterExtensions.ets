/**
 * 上游 utils/BookChapterExtensions.kt（8 行）1:1 落地。
 *
 *   fun BookChapter.internString() {
 *       title = title.intern()
 *       bookUrl = bookUrl.intern()
 *   }
 *
 * 唯一语义是「把 title / bookUrl 归一到驻留字符串并写回字段」。ArkTS 的 string 是原始值，
 * 不存在独立对象身份，也没有 String.intern()；字段写回后的值与上游逐字相同，
 * 故这里保留字段写回（同值赋回），不引入平台替身。
 */
import type { BookChapter } from "../data/entities/BookChapter";

export function internString(bookChapter: BookChapter): void {
  const title: string = bookChapter.title;
  const bookUrl: string = bookChapter.bookUrl;
  bookChapter.title = title;
  bookChapter.bookUrl = bookUrl;
}
