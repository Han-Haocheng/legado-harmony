// cases/pdf-book-parser/src/pdfFile.ts
//
// 上游：app/src/main/java/io/legado/app/model/localBook/PdfFile.kt
// 逐语句对应 closure-min 里的 Kotlin 子集（4 个行区间）：
//   :26            private var pFile
//   :28-31         PAGE_SIZE = 10
//   :136-153       getContent
//   :174-191       getChapterList
//   :213-224       upBookInfo
// 渲染侧（:33-41 getPFile / :121-134 openPdfPage / :156-172 getImage / :193-211 upBookCover）
// 不在转写面内，见 case README「转写面（重要）」。

export const PAGE_SIZE: number = 10;

/** [case-glue] 边界替身：替代 android.graphics.pdf.PdfRenderer，只暴露 pageCount。 */
export class PageSource {
  pageCount: number;

  constructor(pageCount: number) {
    this.pageCount = pageCount;
  }
}

/** [case-glue] 边界替身：上游 Book 是 Room 实体，本切片只用这 4 个字段。 */
export class Book {
  bookUrl: string = "";
  name: string = "";
  originName: string = "";
  intro: string | null = null;
}

/** [case-glue] 边界替身：上游 BookChapter 是 Room 实体，getChapterList 只写这 4 个字段。 */
export class BookChapter {
  index: number = 0;
  bookUrl: string = "";
  title: string = "";
  url: string = "";
}

export class PdfFile {
  book: Book;
  private pdfRenderer: PageSource | null;
  /** [case-glue] 边界探针：upBookCover() 被调用次数。 */
  coverCalls: number = 0;

  constructor(book: Book, pdfRenderer: PageSource | null) {
    this.book = book;
    this.pdfRenderer = pdfRenderer;
  }

  getContent(chapter: BookChapter): string | null {
    if (this.pdfRenderer === null) {
      return null;
    }
    const renderer = this.pdfRenderer;
    const start = chapter.index * PAGE_SIZE;
    const end = Math.min((chapter.index + 1) * PAGE_SIZE, renderer.pageCount);
    let sb = "";
    for (let page = start; page < end; page++) {
      sb += "<img src=" + "\"" + page + "\"" + " >" + "\n";
    }
    return sb;
  }

  getChapterList(): BookChapter[] {
    const chapterList: BookChapter[] = [];
    if (this.pdfRenderer !== null) {
      const renderer = this.pdfRenderer;
      if (renderer.pageCount > 0) {
        const chapterCount = Math.ceil(renderer.pageCount / PAGE_SIZE);
        for (let i = 0; i < chapterCount; i++) {
          const chapter = new BookChapter();
          chapter.index = i;
          chapter.bookUrl = this.book.bookUrl;
          chapter.title = "分段_" + i;
          chapter.url = "pdf_" + i;
          chapterList.push(chapter);
        }
      }
    }
    return chapterList;
  }

  /** [case-glue] 边界替身：上游 upBookCover() 走 Bitmap 渲染，这里只计数。 */
  private upBookCover(fastCheck: boolean = false): void {
    this.coverCalls += 1;
  }

  upBookInfo(): void {
    if (this.pdfRenderer === null) {
      this.book.intro = "书籍导入异常";
    } else {
      this.upBookCover();
      if (this.book.name.length === 0) {
        this.book.name = this.book.originName.replace(".pdf", "");
      }
    }
  }
}
