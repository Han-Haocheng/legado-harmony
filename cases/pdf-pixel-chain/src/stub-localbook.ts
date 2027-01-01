// 边界替身：model/localBook/LocalBook 的封面落点（PdfFile upBookCover 的依赖）。
// 本 case 不注入 cacheRoot：getCoverPath 返回空串 -> upBookCover 在写盘前早退；
// setCacheRoot 只为 import 可解析（本重放路径不调用）。
export class LocalBook {
  static cacheRoot: string = '';
  static setCacheRoot(dir: string): void { LocalBook.cacheRoot = dir; }
  static getCoverPath(_book: { bookUrl: string }): string {
    return LocalBook.cacheRoot.length === 0 ? '' : LocalBook.cacheRoot + '/covers/unknown.jpg';
  }
}
