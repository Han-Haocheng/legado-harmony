// entry/src/main/ets/service/PdfPageCount.ets
//
// 【平台 API 面，2026-12-14 issue #270 重写】上游：PdfFile.kt 的 PdfRenderer.pageCount（真渲染器页数）
// 与 openPage().render()（真渲染页位图）。鸿蒙对应面：@kit.PDFKit 的 pdfService.PdfDocument——
//   pageCountFromPath = loadDocument → ParseResult.PARSE_SUCCESS → getPageCount()（真页数）；
//   pageBytesFromPath = loadDocument → getPage(index).getPagePixelMap() → ImagePacker
//   packToData(image/jpeg)（真页位图字节）。
// 2026-11-29 的「纯静态自数页数」替身（明文 /Type /Pages /Count → /Type /Page 计数 → /Type /ObjStm
// 自研 inflate，401 行）已按 §5.1 替换即删除；本文件不再做任何字节级扫描。
//
// loadDocument 契约（SDK @hms.officeservice.pdfservice.d.ts:657-678）：「Repeated loadDocument calls
// are not supported. Before any subsequent call, you must use releaseDocument to release the loaded
// document.」本类每次「装载 → 用 → releaseDocument」单轮收敛：同一实例不存在第二次 loadDocument，
// 约束从结构上满足；异常路径在 finally 兜底释放，不留半开文档。
//
// 证据边界：真页数/页位图没有 golden（平台 API 面，两侧都无 oracle 可对拍——上游侧也是 Android
// 平台 API）；golden 的 pageCount 由不变量 oracle 注入（cases/pdf-book-parser/pagecount-oracle.mjs），
// 设备侧证据 = ADJTEST 样本导入（章节数 = ceil(真页数/10)）+ 阅读器首页非空白；**该读数至今未录**
//（#270 PR 正文的「VM 断言读数」段自述补录未落、仓内无样本）；静态链与设备侧状态见 docs/facts/pdf-pipeline.md。
// 权威出处：viking://resources/huawei/references/pdf-arkts-pdfservice.md/PdfDocument（loadDocument/
// getPageCount/getPage/getPagePixelMap），phone 5.0.0(12)+，Stage model only，
// SystemCapability.OfficeService.PDFService.Core。
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { Logger } from '../utils/AppLog';

/** 页图 JPEG 质量（对齐上游 upBookCover 的 JPEG 90 压缩口径） */
const JPEG_QUALITY: number = 90;

export class PdfPageCount {
  /**
   * pdfService 真页数：不可得（文件缺失 / loadDocument 非 PARSE_SUCCESS / 抛错）返回 -1，
   * 与上游 pdfRenderer == null 的错误路径等价（0 章 + intro「书籍导入异常」）；>=0 = 真页数（0 页合法）。
   */
  static pageCountFromPath(path: string): number {
    if (path.length === 0) {
      return -1;
    }
    let document: pdfService.PdfDocument | null = null;
    try {
      if (!fileIo.accessSync(path)) {
        Logger.warn('PDF 文件不存在: ' + path);
        return -1;
      }
      document = new pdfService.PdfDocument();
      const parsed: pdfService.ParseResult = document.loadDocument(path);
      if (parsed !== pdfService.ParseResult.PARSE_SUCCESS) {
        Logger.warn('PDF loadDocument 失败: ' + path + ' ParseResult=' + parsed.toString());
        return -1;
      }
      const pageCount: number = document.getPageCount();
      Logger.info('PDF pdfService 真页数: ' + path + ' pages=' + pageCount.toString());
      return pageCount;
    } catch (err) {
      Logger.warn('pdfService 页数异常: ' + path + ' ' + (err as Error).message);
      return -1;
    } finally {
      if (document !== null) {
        try {
          document.releaseDocument();
        } catch (releaseErr) {
          Logger.warn('PDF releaseDocument 失败: ' + path + ' ' + (releaseErr as Error).message);
        }
      }
    }
  }

  /**
   * 页号 → 该页 JPEG 字节（issue #270 最小渲染）：getPage(index).getPagePixelMap() →
   * ImagePacker packToData(image/jpeg, quality 90)。
   * 页号越界 / 装载失败 / 编码失败返回 null，调用方（PdfBookParser.readImageBytes → ReaderView）降级占位。
   */
  static async pageBytesFromPath(path: string, index: number): Promise<ArrayBuffer | null> {
    if (path.length === 0 || index < 0) {
      return null;
    }
    let document: pdfService.PdfDocument | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      if (!fileIo.accessSync(path)) {
        Logger.warn('PDF 文件不存在: ' + path);
        return null;
      }
      document = new pdfService.PdfDocument();
      const parsed: pdfService.ParseResult = document.loadDocument(path);
      if (parsed !== pdfService.ParseResult.PARSE_SUCCESS) {
        Logger.warn('PDF loadDocument 失败（页渲染）: ' + path + ' ParseResult=' + parsed.toString());
        return null;
      }
      if (index >= document.getPageCount()) {
        Logger.warn('PDF 页号越界: ' + path + ' index=' + index.toString());
        return null;
      }
      const pixelMap: image.PixelMap = document.getPage(index).getPagePixelMap();
      packer = image.createImagePacker();
      const options: image.PackingOption = { format: 'image/jpeg', quality: JPEG_QUALITY };
      return await packer.packToData(pixelMap, options);
    } catch (err) {
      Logger.warn('PDF 页渲染失败: ' + path + ' index=' + index.toString() + ' ' + (err as Error).message);
      return null;
    } finally {
      if (packer !== null) {
        try {
          await packer.release();
        } catch (releaseErr) {
          Logger.warn('ImagePacker 释放失败: ' + (releaseErr as Error).message);
        }
      }
      if (document !== null) {
        try {
          document.releaseDocument();
        } catch (releaseErr) {
          Logger.warn('PDF releaseDocument 失败: ' + path + ' ' + (releaseErr as Error).message);
        }
      }
    }
  }
}
