// [case-glue] 边界替身：LocalBook.getContent（本地书正文由场景夹具提供）。
export const __localBookState: {
  contentProvider: (book: any, chapter: any) => string | null;
  calls: string[];
} = {
  contentProvider: (): string | null => null,
  calls: [],
};

export class LocalBook {
  static getContent(book: any, chapter: any): string | null {
    __localBookState.calls.push(book.bookUrl + '#' + chapter.index);
    return __localBookState.contentProvider(book, chapter);
  }
}
