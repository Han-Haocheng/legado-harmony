// 边界替身：help/book/BookExtensions 的 isLocal（与 Kotlin 桩同判定：Book.isLocal）。
export function isLocal(book: any): boolean {
  if (book.type === 0) {
    return book.origin === 'loc_book' || book.origin.startsWith('webDav::');
  }
  return (book.type & 0b100000000) !== 0;
}
