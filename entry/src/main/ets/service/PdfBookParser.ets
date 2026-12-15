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
//   Bitmap）未转写；upBookCover(:193-211)（首页封面）在 upBookCover 里转写为异步落盘，形态差异见文件末尾。
//
// 等价性证据：cases/pdf-book-parser（12 场景 golden，verify-fidelity 100%）覆盖分章算式与 upBookInfo
// 的不可用/可用两条路径；pageCount 在 golden 里由不变量 oracle 注入。

import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookParser } from './BookParser';
import { PdfPageCount } from './PdfPageCount';
import { pathOf } from './localBook/import/ImportFiles';
import { Logger } from '../utils/AppLog';
import { FileUtils } from '../utils/FileUtils';
import { md5Encode16 } from '../utils/MD5Utils';

/** 上游 PdfFile.PAGE_SIZE(:28-31)：一「章」= 10 页 */
const PAGE_SIZE: number = 10;
/** 页图 src 的 scheme（issue #270）：readImageBytes 唯一判定点，形如 `pdf-page://<encodeURIComponent(path)>/<页号>` */
const PAGE_SCHEME: string = 'pdf-page://';
/**
 * 封面落盘目录名（issue #388）：复用 EPUB 解析器的既有本地书封面落点 `<cacheRoot>/covers`，
 * 不新造第二处封面目录（登记见 docs/known-deviations.md「PDF 封面回填」节）。
 */
const COVER_DIR_NAME: string = 'covers';

/**
 * 本地 PDF 解析器：目录 + 导入错误路径语义 + 封面回填（issue #388，见 upBookCover）；正文页图由
 * readImageBytes 交给渲染侧。
 * 与 TxtBookParser / EpubBookParser / UmdBookParser 同走 BookParser 契约。
 */
export class PdfBookParser implements BookParser {
  /** 封面落点根目录（context.cacheDir），由平台装配注入；与 EpubBookParser/UmdBookParser 同一注入约定 */
  private static cacheRoot: string = '';

  /**
   * 上游 getChapterList(:174-191)，逐语句对应：
   * pageCount > 0 才产章；chapterCount = ceil(pageCount / PAGE_SIZE)；index 0 起，
   * title "分段_${i}"，url "pdf_${i}"，bookUrl 取 book.bookUrl。
   */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    // 封面回填（issue #388）：上游在 upBookInfo(:213-224) 里同步调 upBookCover(:193-211) 渲染首页；
    // 本端首页字节来自异步 pdfService（PdfPageCount.pageBytesFromPath 是 Promise），只能在 await 点落盘，
    // 因此挂在本端导入链唯一被 await 的解析入口上——ImportService.parseChaptersFor 拿到本书后会
    // bookRepo.update(book)，coverUrl 随这条既有写库落地（形态差异见 docs/known-deviations.md）。
    if (pageCount > 0) {
      await PdfBookParser.upBookCover(book, true);
    }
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
   * 0 章 + book.intro = '书籍导入异常' + 不调封面。页数可得时上游先调 upBookCover() 再回填书名——
   * 本端封面（issue #388）挂在 parseChapters 的 await 点，不在本同步方法里（原因见 parseChapters 注释）；
   * 本方法保留书名回填（name 为空才用 originName 去掉 ".pdf"）。
   */
  static upBookInfo(book: Book): void {
    const pageCount: number = PdfBookParser.pageCount(book.bookUrl);
    if (pageCount < 0) {
      book.intro = '书籍导入异常';
      Logger.warn('PDF 解析器不可用（pdfService 真页数不可得）: ' + book.name);
      return;
    }
    // 上游此处先调 upBookCover()（渲染首页写封面）：本端首页字节是异步的，改挂 parseChapters（issue #388）。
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
      return PdfPageCount.pageCountFromPath(pathOf(uri));
    } catch (err) {
      Logger.warn('PDF 页数解析失败: ' + uri + ' ' + (err as Error).message);
      return -1;
    }
  }

  /** 封面目录注入点，与 EpubBookParser.setCacheRoot / UmdBookParser.setCacheRoot 同一约定 */
  static setCacheRoot(dir: string): void {
    PdfBookParser.cacheRoot = dir;
  }

  /**
   * 封面落点：上游 LocalBook.getCoverPath(LocalBook.kt:233-243)
   * = `externalFiles/covers/<md5Encode16(bookUrl)>.jpg`。
   * 本端没有 externalFiles，按「不新造第二处封面目录」复用既有本地书封面落点
   * （EpubBookParser.setCacheRoot(cacheDir) + `cacheDir/covers`）；文件名保持上游 md5-16 口径，
   * 复用本仓 canonical 工具 utils/MD5Utils#md5Encode16（不另写第三份哈希）。
   * cacheRoot 未注入返回空串——调用方显式告警，不静默拼非法路径。
   */
  static coverPathOf(book: Book): string {
    if (PdfBookParser.cacheRoot.length === 0) {
      return '';
    }
    return PdfBookParser.cacheRoot + '/' + COVER_DIR_NAME + '/' + md5Encode16(book.bookUrl) + '.jpg';
  }

  /**
   * 上游 upBookCover(fastCheck)(:193-211)：首页渲染成 JPEG(质量 90) 写进 book.coverUrl，失败只记日志。
   * 逐句对应，唯一平台替身是「取字节」一跳（PdfPageCount.pageBytesFromPath → pdfService
   * getPagePixelMap + ImagePacker image/jpeg 90）。
   * 返回 true = 封面已就位（本次写入，或 fastCheck 命中既有文件）。
   * 平台分支（上游 compress 写不出字节时留的是空文件，没有这条失败）：取不到字节 / 落点不可用 /
   * 写盘失败时 coverUrl 回退到调用前的值并记 warn，**不留悬空路径**（失败显式，不静默）。
   */
  static async upBookCover(book: Book, fastCheck: boolean = false): Promise<boolean> {
    const previous: string | null = book.coverUrl;
    try {
      if (book.coverUrl === null || book.coverUrl.length === 0) {
        book.coverUrl = PdfBookParser.coverPathOf(book);
      }
      const target: string = book.coverUrl === null ? '' : book.coverUrl;
      if (target.length === 0) {
        book.coverUrl = previous;
        Logger.warn('加载书籍封面失败\n封面落点不可用（cacheRoot 未注入）: ' + book.name);
        return false;
      }
      if (fastCheck && fileIo.accessSync(target)) {
        return true;
      }
      const bytes: ArrayBuffer | null = await PdfPageCount.pageBytesFromPath(pathOf(book.bookUrl), 0);
      if (bytes === null) {
        book.coverUrl = previous;
        Logger.warn('加载书籍封面失败\n首页无字节: ' + pathOf(book.bookUrl));
        return false;
      }
      // 写盘复用 canonical FileUtils.writeBytes（= 上游 FileUtils.createFileIfNotExist + FileOutputStream 的等价物，
      // 含父目录创建；失败返回 false 不抛，见 utils/FileUtils.ets#writeBytes）
      if (!FileUtils.writeBytes(target, new Uint8Array(bytes))) {
        book.coverUrl = previous;
        Logger.warn('加载书籍封面失败\n写盘失败: ' + target);
        return false;
      }
      return true;
    } catch (err) {
      book.coverUrl = previous;
      Logger.warn('加载书籍封面失败\n' + (err as Error).message);
      return false;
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

// ── 未转写 / 形态差异（见文件头） ─────────────────────────────────────────────
// 1) 封面：上游 upBookCover(:193-211) 在 upBookInfo 里同步渲染第 0 页写 coverUrl；本端已转写
//    （issue #388），但首页字节来自异步 pdfService，落盘挂在 parseChapters 的 await 点，落点复用
//    既有本地书封面目录 cacheDir/covers/<md5Encode16(bookUrl)>.jpg。形态差异与失效范围登记在
//    docs/known-deviations.md「PDF 封面回填」节。
// 2) 页数与页渲染：2026-12-14（issue #270）起由 pdfService 真页数承载（PdfPageCount.pageCountFromPath）
//    与 getPagePixelMap → JPEG 页图字节承载（PdfPageCount.pageBytesFromPath）；旧静态字节扫描替身
//    （自研 inflate 数页树）随替换删除，oracle A 组撤销，设备侧证据见 PR 正文 VM 断言。
