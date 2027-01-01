// 边界替身：Book / BookChapter 只保留被 PdfBookParser 调用链读到的字段。
export class Book {
  bookUrl = '';
  name = '';
  originName = '';
  intro = '';
  coverUrl: string | null = null;
}
export class BookChapter {
  index = 0;
  title = '';
  url = '';
  bookUrl = '';
}
