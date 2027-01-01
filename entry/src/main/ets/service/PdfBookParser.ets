// 产品 BookParser 契约薄适配器（M-3 / #664 归位后）。
// 上游 PdfFile.kt 的 1:1 模型已落 model/localBook/PdfFile.ets；本文件只保留 AppModule/ImportService/
// ImportPlatform/ReaderView 的装配口与公开静态面，逻辑全部委托 PdfFile，不再另存一份实现。
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookParser } from './BookParser';
import { PdfFile } from '../model/localBook/PdfFile';

export class PdfBookParser implements BookParser {
  /** 上游 getChapterList(book) */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    return PdfFile.parseChapters(book);
  }

  /** 上游 getContent(book, chapter) */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    return PdfFile.loadChapterContent(book, chapter);
  }

  /** 上游 src（纯页号）→ 渲染侧页图地址 */
  resolveImagePath(book: Book, _chapter: BookChapter, src: string): string {
    return PdfFile.resolveImagePath(book, src);
  }

  /** 页图地址 → 该页 JPEG 字节（ReaderView 图片通道） */
  async readImageBytes(book: Book, imagePath: string): Promise<ArrayBuffer | null> {
    return PdfFile.readImageBytes(book, imagePath);
  }

  /** 上游 upBookInfo(book) */
  static upBookInfo(book: Book): void {
    PdfFile.upBookInfo(book);
  }

  /** PdfRenderer.pageCount 的鸿蒙实现入口 */
  static pageCount(uri: string): number {
    return PdfFile.pageCount(uri);
  }

  /** 封面目录注入点（既有调用面） */
  static setCacheRoot(dir: string): void {
    PdfFile.setCacheRoot(dir);
  }

  /** 封面落点（上游 LocalBook.getCoverPath） */
  static coverPathOf(book: Book): string {
    return PdfFile.coverPathOf(book);
  }

  /** 首页封面回填（既有调用面） */
  static upBookCover(book: Book, fastCheck: boolean = false): Promise<boolean> {
    return PdfFile.upBookCover(book, fastCheck);
  }
}
