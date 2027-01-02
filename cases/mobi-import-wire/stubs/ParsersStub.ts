// 解析器重放替身（mobi-import-wire，非产品树）。
// 可证范围：ImportService 构造期 setCacheRoot 可调 + parseChaptersFor 的分派目标（mobiParser vs txtParser）
// 与章节写库（insert/update）路径；失效范围：各解析器真实解析行为（MobiBookParser 真解析见本 case s04-s06）。
import { Book, BookChapter } from './EntitiesStub.ts';
export class BookParser {}
export const parserCalls = {
  mobi: [] as string[],
  txt: [] as string[],
  reset(): void { this.mobi.length = 0; this.txt.length = 0; },
};
export class TxtBookParser {
  async parseChapters(book: Book): Promise<BookChapter[]> {
    parserCalls.txt.push(book.originName);
    const chapter: BookChapter = new BookChapter();
    chapter.title = 'TXT';
    chapter.url = 'txt://1';
    return [chapter];
  }
  async loadChapterContent(_book: Book, _chapter: BookChapter): Promise<string> { return ''; }
}
export class MobiBookParser {
  static upBookInfo(_book: Book): void {}
  async parseChapters(book: Book): Promise<BookChapter[]> {
    parserCalls.mobi.push(book.originName);
    const chapter: BookChapter = new BookChapter();
    chapter.title = 'C1';
    chapter.url = 'mobi://1';
    return [chapter];
  }
  async loadChapterContent(_book: Book, _chapter: BookChapter): Promise<string> { return ''; }
}
export class EpubBookParser {
  static setCacheRoot(_cacheDir: string): void {}
}
export class UmdBookParser {
  static setCacheRoot(_cacheDir: string): void {}
}
export class PdfBookParser {}
