// 上游 app/src/main/java/io/legado/app/model/localBook/BaseLocalBookParse.kt（21 行）1:1 转写。
//
// 平台替身（B 档，登记见 cases/model-m3-localbook/README.md 与 PR 正文）：
//   java.io.InputStream -> Uint8Array（本端没有流类型；调用方一次性拿字节）。
//   getImage 返回 Promise<Uint8Array | null>：鸿蒙侧取图（@kit.PDFKit 页图 / lib/mobi 资源）
//   有异步面，统一成 Promise；其余三个方法保持上游同步签名。
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';

/**
 * companion object interface
 * see EpubFile.ets
 */
export interface BaseLocalBookParse {

  upBookInfo(book: Book): void;

  getChapterList(book: Book): BookChapter[];

  getContent(book: Book, chapter: BookChapter): string | null;

  getImage(book: Book, href: string): Promise<Uint8Array | null>;

}
