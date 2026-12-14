// [oracle-prelude] 边界替身（与 D1 case 的转写面划分一致），不入转写面。
export let injectedPageCount: number = -1;
export function setInjectedPageCount(n: number): void { injectedPageCount = n; }
export const logs: string[] = [];
export class Book {
  bookUrl: string = '';
  name: string = '';
  originName: string = '';
  intro: string = '';
}
export class BookChapter {
  index: number = 0;
  bookUrl: string = '';
  title: string = '';
  url: string = '';
}
export interface BookParser {
}
export const Logger = { warn: (m: string): void => { logs.push(m); } };
export const FILE_PREFIX: string = 'file://';
export function pathOf(uri: string): string { return uri.indexOf(FILE_PREFIX) === 0 ? uri.substring(FILE_PREFIX.length) : uri; }
export class PdfPageCount {
  static pageCountFromPath(_path: string): number { return injectedPageCount; }
}
// entry/src/main/ets/service/PdfBookParser.ets
//
// 上游：app/src/main/java/io/legado/app/model/localBook/PdfFile.kt（229 行，sha256 93b71367…afccaf94）
//
// 分工（重要）：本文件做「读文件 + 分章算式 + 导入错误路径 + 章节页序清单」，页数解析拆在 PdfPageCount.ets。
//   parseChapters / upBookInfo = 上游 1:1 转写（getChapterList:174-191、upBookInfo:213-224）；
//   pageCount = **pdfService 真页数（2026-12-14 issue #270）**：@kit.PDFKit 的 PdfDocument.loadDocument
//   → ParseResult.PARSE_SUCCESS → getPageCount()，替代 2026-11-29 的「纯静态自数页数」字节扫描替身
//   （旧实现已按 §5.1 替换即删除）。loadDocument 不支持重复调用（SDK d.ts:657-678 明文约束），
//   二次加载前必须 releaseDocument——PdfPageCount 按「装载 → 取页数 → releaseDocument」单轮收敛，
//   同一实例不存在第二次 loadDocument。真页数不在 golden 覆盖内（平台 API 面）：golden 的 pageCount
//   由不变量 oracle 注入，设备侧证据 = ADJTEST 样本导入（章节数 = ceil(真页数/10)）+ 阅读器首页非空白。
//
// 渲染面（issue #270 最小渲染）：loadChapterContent 按上游 getContent(:136-153) 1:1 产出页号标签
//   `<img src="N" >`（"> " 前带空格、逐页换行）；resolveImagePath 把页号归一成
//   `pdf-page://<encodeURIComponent(path)>/<页号>`，readImageBytes 按该地址取 getPage(index)
//   .getPagePixelMap() → ImagePacker packToData(image/jpeg) 字节，走 ReaderView 既有图片通道
//   （ReaderImageTags.parse → prepareChapterImages）。上游 getImage(:156-172)（PdfRenderer +
//   Bitmap）与 upBookCover(:193-211)（首页封面）未转写，见文件末尾。
//
// 等价性证据：cases/pdf-book-parser（12 场景 golden，verify-fidelity 100%）覆盖分章算式与 upBookInfo
// 的不可用/可用两条路径；pageCount 在 golden 里由不变量 oracle 注入。



/** 上游 PdfFile.PAGE_SIZE(:28-31)：一「章」= 10 页 */
const PAGE_SIZE: number = 10;
/** 页图 src 的 scheme（issue #270）：readImageBytes 唯一判定点，形如 `pdf-page://<encodeURIComponent(path)>/<页号>` */
const PAGE_SCHEME: string = 'pdf-page://';

/**
 * 本地 PDF 解析器：只做数据面（目录 + 导入错误路径语义），正文/封面留给前端面。
 * 与 TxtBookParser / EpubBookParser / UmdBookParser 同走 BookParser 契约。
 */
export class PdfBookParser implements BookParser {
  /**
   * 上游 getChapterList(:174-191)，逐语句对应：
   * pageCount > 0 才产章；chapterCount = ceil(pageCount / PAGE_SIZE)；index 0 起，
   * title "分段_${i}"，url "pdf_${i}"，bookUrl 取 book.bookUrl。
   */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    const chapterList: BookChapter[] = [];
    if (pageCount > 0) {
      const chapterCount: number = Math.ceil(pageCount / PAGE_SIZE);
      for (let i = 0; i < chapterCount; i++) {
        const chapter: BookChapter = new BookChapter();
        chapter.index = i;
        chapter.bookUrl = book.bookUrl;
        chapter.title = '分段_' + i.toString();
        chapter.url = 'pdf_' + i.toString();
        chapterList.push(chapter);
      }
    }
    return chapterList;
  }

  /**
   * 上游 getContent(:136-153) 1:1 转写：本章 = [index*PAGE_SIZE, min((index+1)*PAGE_SIZE, pageCount))
   * 逐页 `<img src="N" >\n`（" >" 前带空格，逐字节照抄）。src 是纯页号（与上游一致）；
   * 页号 → 本端文件路径的归一在 resolveImagePath（平台接缝，同 EPUB 的包内路径归一口径），
   * 渲染侧 readImageBytes 按 pdf-page:// src 取本页 JPEG 字节（issue #270 最小渲染）。
   * 真页数不可得（-1）→ 返回空串，等价上游 pdfRenderer == null 的 null。
   */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    if (pageCount <= 0) {
      return '';
    }
    const start: number = chapter.index * PAGE_SIZE;
    const end: number = Math.min((chapter.index + 1) * PAGE_SIZE, pageCount);
    let content: string = '';
    for (let page = start; page < end; page++) {
      content += '<img src="' + page.toString() + '" >\n';
    }
    return content;
  }

  /**
   * 上游 src（纯页号）→ 渲染侧页图地址：`pdf-page://<encodeURIComponent(path)>/<页号>`。
   * 非纯数字 src（不是本端 PDF 页号）返回空串，标签按原样保留（ReaderImageTags 口径）。
   */
  resolveImagePath(book: Book, chapter: BookChapter, src: string): string {
    if (!/^[0-9]+$/.test(src)) {
      return '';
    }
    return PAGE_SCHEME + encodeURIComponent(pathOf(book.bookUrl)) + '/' + src;
  }

  /**
   * 上游 upBookInfo(:213-224)。鸿蒙侧 pdfRenderer == null 的等价物 = pdfService 真页数不可得（-1）：
   * 0 章 + book.intro = '书籍导入异常' + 不调封面。可得则先补封面再回填书名——
   * 封面属前端面，本次只保留书名回填（name 为空才用 originName 去掉 ".pdf"）。
   */
  static upBookInfo(book: Book): void {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    if (pageCount < 0) {
      book.intro = '书籍导入异常';
      Logger.warn('PDF 解析器不可用（pdfService 真页数不可得）: ' + book.name);
      return;
    }
    // 前端面（未实现）：上游此处先调 upBookCover()（Bitmap 渲染首页写封面），本切片不实现。
    if (book.name.length === 0) {
      book.name = book.originName.replace('.pdf', '');
    }
  }

  /**
   * PdfRenderer.pageCount 的鸿蒙实现入口：pdfService（@kit.PDFKit）真页数。
   * 返回 -1 = 不可得（文件缺失 / loadDocument 非 PARSE_SUCCESS / 解析抛错）；>=0 = 真页数。
   * pagecount-oracle.mjs 的注入点：把下面 PdfPageCount.pageCountFromPath 一跳替换成注入值。
   */
  static pageCount(uri: string): number {
    if (uri.length === 0) {
      return -1;
    }
    try {
      return injectedPageCount;
    } catch (err) {
      Logger.warn('PDF 页数解析失败: ' + uri + ' ' + (err as Error).message);
      return -1;
    }
  }

  /**
   * 页号 src → 该页 JPEG 字节（issue #270 最小渲染）：PdfPageCount.pageBytesFromPath
   * （pdfService 装载 → getPage(index).getPagePixelMap() → ImagePacker packToData image/jpeg）。
   * src 非 pdf-page://、页号非法 / 页越界 / 渲染失败返回 null，ReaderView 降级成「[图片]」占位。
   */
  async readImageBytes(book: Book, imagePath: string): Promise<ArrayBuffer | null> {
    if (imagePath.indexOf(PAGE_SCHEME) !== 0) {
      return null;
    }
    const rest: string = imagePath.substring(PAGE_SCHEME.length);
    const sep: number = rest.indexOf('/');
    if (sep <= 0) {
      Logger.warn('PDF 页图 src 非法: ' + imagePath);
      return null;
    }
    const pageToken: string = rest.substring(sep + 1);
    if (!/^[0-9]+$/.test(pageToken)) {
      Logger.warn('PDF 页号非法: ' + imagePath);
      return null;
    }
    try {
      return await PdfPageCount.pageBytesFromPath(decodeURIComponent(rest.substring(0, sep)),
        Number(pageToken));
    } catch (err) {
      Logger.warn('PDF 页渲染失败: ' + imagePath + ' ' + (err as Error).message);
      return null;
    }
  }
}

// ── 未转写（前端面 / 显示侧，见文件头） ─────────────────────────────────────────
// 1) 封面：上游 upBookCover 用 PdfRenderer 渲染第 0 页 → JPEG 写 coverUrl，未转写（前端面）。
// 数据面只保留「书名空才用 originName 去 .pdf」这一段。
// 2) 页数与页渲染：2026-12-14（issue #270）起由 pdfService 真页数承载（PdfPageCount.pageCountFromPath）
//    与 getPagePixelMap → JPEG 页图字节承载（PdfPageCount.pageBytesFromPath）；旧静态字节扫描替身
//    （自研 inflate 数页树）随替换删除，oracle A 组撤销，设备侧证据见 PR 正文 VM 断言。
