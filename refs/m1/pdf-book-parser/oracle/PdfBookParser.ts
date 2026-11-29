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
export function pathOf(uri: string): string { return uri; }
const PDF_BYTES: number[] = [37, 80, 68, 70, 45, 49, 46, 52, 10, 37, 0, 0, 0, 0, 0, 0];
export const fileIo = {
  OpenMode: { READ_ONLY: 0 },
  accessSync: (_p: string): boolean => true,
  statSync: (_p: string): Record<string, number> => ({ size: PDF_BYTES.length }),
  openSync: (_p: string, _m: number): Record<string, number> => ({ fd: 7 }),
  readSync: (_fd: number, buf: ArrayBuffer): number => {
    const view: Uint8Array = new Uint8Array(buf);
    for (let i = 0; i < PDF_BYTES.length && i < view.length; i++) view[i] = PDF_BYTES[i];
    return PDF_BYTES.length;
  },
  closeSync: (_f: Record<string, number>): void => { },
};
export class PdfPageCount {
  static pageCountFromBytes(_bytes: Uint8Array): number { return injectedPageCount; }
}
// entry/src/main/ets/service/PdfBookParser.ets
//
// 上游：app/src/main/java/io/legado/app/model/localBook/PdfFile.kt（229 行，sha256 93b71367…afccaf94）
//
// 分工（重要）：本文件只做「读文件 + 分章算式 + 导入错误路径」，页数解析拆在 PdfPageCount.ets。
//   parseChapters / upBookInfo = 上游 1:1 转写（getChapterList:174-191、upBookInfo:213-224）；
//   pageCount = **平台替身，不是转写**：上游用 PdfRenderer.pageCount（真渲染器），鸿蒙 SDK 无任何
//   PDF 渲染/解析 API，@ohos.zlib 的 inflate* 全返回 Promise 而 pdfUpBookInfo 必须同步，故只能纯静态
//   自数页数（PdfPageCount.pageCountFromBytes）。oracle cases/pdf-book-parser/pagecount-oracle.mjs
//   证明的是替身行为「给定字节 → 给定页数」，不等于与 PdfRenderer 等价，不计入转写覆盖率。
//
// 渲染面不转写：getPFile(:33-41) / openPdfPage(:121-134) / getContent(:136-153) / getImage(:156-172) /
// upBookCover(:193-211) 全依赖 PdfRenderer + Bitmap，属前端面（显示侧），见文件末尾。
//
// 等价性证据：cases/pdf-book-parser（12 场景 golden，verify-fidelity 100%）覆盖分章算式与 upBookInfo
// 的不可用/可用两条路径；pageCount 在 golden 里由不变量 oracle 注入，静态解析本身不在 golden 覆盖内。



/** 上游 PdfFile.PAGE_SIZE(:28-31)：一「章」= 10 页 */
const PAGE_SIZE: number = 10;
/** 静态扫描上限；超过按「不可得」处理（fail-closed，不假装算得出来） */
const MAX_SCAN_BYTES: number = 128 * 1024 * 1024;
/** PDF 文件头允许出现在前 1KB 内（部分生成器会在头部前塞字节） */
const HEADER_WINDOW: number = 1024;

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
   * 上游 getContent(:136-153) 产出 `<img src="page">` 序列，交给 PDF 渲染器逐页取图——
   * 那是前端面（显示侧）的渲染管线；数据面这里只保证目录与 intro 语义，不伪造正文。
   */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    return '';
  }

  /**
   * 上游 upBookInfo(:213-224)。鸿蒙侧 pdfRenderer == null 的等价物 = 静态 pageCount 不可得（-1）：
   * 0 章 + book.intro = '书籍导入异常' + 不调封面。可得则先补封面再回填书名——
   * 封面属前端面，本次只保留书名回填（name 为空才用 originName 去掉 ".pdf"）。
   */
  static upBookInfo(book: Book): void {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    if (pageCount < 0) {
      book.intro = '书籍导入异常';
      Logger.warn('PDF 解析器不可用（静态 pageCount 不可得）: ' + book.name);
      return;
    }
    // 前端面（未实现）：上游此处先调 upBookCover()（Bitmap 渲染首页写封面），本切片不实现。
    if (book.name.length === 0) {
      book.name = book.originName.replace('.pdf', '');
    }
  }

  /**
   * PdfRenderer.pageCount 的鸿蒙替身入口：只负责读文件与失败路径，页数推导在 PdfPageCount。
   * 返回 -1 = 不可得（含文件缺失、体积超限、无 PDF 头、解析抛错）；>=0 = 页数（0 页 PDF 合法）。
   */
  static pageCount(uri: string): number {
    if (uri.length === 0) {
      return -1;
    }
    const path: string = pathOf(uri);
    let file: Record<string, number> | null = null;
    try {
      if (!fileIo.accessSync(path)) {
        Logger.warn('PDF 文件不存在: ' + path);
        return -1;
      }
      const size: number = fileIo.statSync(path).size;
      if (size <= 0 || size > MAX_SCAN_BYTES) {
        Logger.warn('PDF 体积超出静态扫描范围: ' + path + ' size=' + size.toString());
        return -1;
      }
      file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fileIo.readSync(file.fd, buffer);
      if (readLen <= 0) {
        return -1;
      }
      const bytes: Uint8Array = new Uint8Array(buffer, 0, readLen);
      if (!PdfBookParser.hasPdfHeader(bytes)) {
        Logger.warn('PDF 文件头校验失败: ' + path);
        return -1;
      }
      return injectedPageCount;
    } catch (err) {
      Logger.warn('PDF 静态解析失败: ' + path + ' ' + (err as Error).message);
      return -1;
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (closeErr) {
          Logger.warn('PDF 文件句柄关闭失败: ' + path);
        }
      }
    }
  }

  private static hasPdfHeader(bytes: Uint8Array): boolean {
    const limit: number = Math.min(bytes.length - 5, HEADER_WINDOW);
    for (let i = 0; i < limit; i++) {
      if (PdfBookParser.matchAt(bytes, i, '%PDF-')) {
        return true;
      }
    }
    return false;
  }

  /** 逐字节比较 token（不建子串，避免大文件上的额外分配） */
  private static matchAt(bytes: Uint8Array, i: number, token: string): boolean {
    if (i < 0 || i + token.length > bytes.length) {
      return false;
    }
    for (let k = 0; k < token.length; k++) {
      if (bytes[i + k] !== token.charCodeAt(k)) {
        return false;
      }
    }
    return true;
  }
}

// ── 未转写（前端面 / 显示侧，见文件头） ─────────────────────────────────────────
// 1) 正文：上游 getContent 返回 `<img src="page">` 串，由阅读器按页渲染取图；鸿蒙侧要前端面自绘
//    图页（显示侧），不属数据面。
// 2) 封面：上游 upBookCover 用 PdfRenderer 渲染第 0 页 → JPEG 写 coverUrl，同为前端面。
// 数据面只保留「书名空才用 originName 去 .pdf」这一段。
// 3) 页数：PDF 1.5+ 对象流里的页树由 PdfPageCount 自行 inflate 后统计；加密 PDF（/Encrypt）、页树跨
//    多个对象流分片、线性化顺序假设三种情形未验证，见 cases/pdf-book-parser/README.md。
