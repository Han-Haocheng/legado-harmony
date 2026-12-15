// 边界替身：@kit.PDFKit 平台 API 的注入面。
// 本 case 不装载真实 PDF 文件，用两个可复现旋钮承载平台面：
//   pageCountFromPath(path) -> PdfPageCount.injected（真页数）
//   pageBytesFromPath(path, page) -> 固定 4 字节（真页位图字节）
// 平台能力本身（loadDocument / getPagePixelMap / ImagePacker）仍是设备定论，见 README「转写面」。
export class PdfPageCount {
  static injected = -1;
  static lastArgs = null;
  static pageCountFromPath(uri) { return PdfPageCount.injected; }
  static pageBytesFromPath(uri, page) {
    PdfPageCount.lastArgs = [uri, page];
    return new Uint8Array([1, 2, 3, 4]);
  }
}
