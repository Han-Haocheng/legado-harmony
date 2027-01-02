// [case-glue] 边界替身：产品 help/book/BookExtensions 的四个判定（上游 BookExtensions.kt:66-91 同口径）。
import { Book } from '../../data/entities/Book';

export function isLocal(book: Book): boolean {
  if (book.type === 0) {
    return book.origin === 'loc_book' || book.origin.startsWith('webDav::');
  }
  return (book.type & 256) > 0;
}

export function isLocalTxt(book: Book): boolean {
  return isLocal(book) && book.originName.toLowerCase().endsWith('.txt');
}

export function isEpub(book: Book): boolean {
  return isLocal(book) && book.originName.toLowerCase().endsWith('.epub');
}

export function isOnLineTxt(book: Book): boolean {
  return !isLocal(book) && (book.type & 8) > 0;
}
