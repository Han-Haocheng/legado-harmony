/**
 * 上游 web/utils/AssetsWeb.kt（44 行）1:1 转写（B 档，平台替身：AssetManager → 注入的 rawfile 读取器）。
 *
 * 逐项对应：
 *  - rootPath 默认 "web"；构造参数非空时覆盖（空串保持 "web"）。
 *  - getInputStream(path)：rootPath + "/" + path → 连续 "/" 折叠为单个 "/" → 去掉前导 "/" → 读取资源；
 *    任何异常（上游 catch Exception）返回 null。
 *  - getMimeType(path)：取最后一个 "." 起的后缀（忽略大小写）映射 7 个分支，无 "." 或未命中一律 "text/html"。
 *
 * 平台边界（四档登记，docs/known-deviations.md「其余逻辑根批 M-4」）：
 *  - android.content.res.AssetManager.open(path) → AssetsWeb 静态注入的 AssetOpener（默认未注入返回 null）；
 *    产品接入：KtorServer 构造时注入 context.resourceManager.getRawFileContentSync 适配器。
 *  - 返回值 InputStream? → Uint8Array | null（ArkTS 无 java.io.InputStream；内容按字节返回）。
 *  - 可证范围：路径规整、MIME 表全分支、异常→null（case s01）；
 *    失效范围：真实 APK assets 与鸿蒙 rawfile 的路径/编码差异、rawfile 解压行为。
 */
export type AssetOpener = (path: string) => Uint8Array | null;

export class AssetsWeb {
  private static opener: AssetOpener | null = null;
  private readonly assetManager: AssetOpener;
  private rootPath: string = 'web';

  constructor(rootPath: string) {
    if (rootPath !== '') {
      this.rootPath = rootPath;
    }
    this.assetManager = (path: string): Uint8Array | null => {
      const current: AssetOpener | null = AssetsWeb.opener;
      if (current === null) {
        return null;
      }
      return current(path);
    };
  }

  /** 注入 rawfile 读取器（产品侧为 context.resourceManager.getRawFileContentSync 适配器） */
  static setAssetOpener(opener: AssetOpener | null): void {
    AssetsWeb.opener = opener;
  }

  getInputStream(path: string): Uint8Array | null {
    const joined: string = this.rootPath + '/' + path;
    const collapsed: string = joined.replace(new RegExp('/+', 'g'), '/');
    const path1: string = collapsed.replace(new RegExp('^/+'), '');
    try {
      return this.assetManager(path1);
    } catch (err) {
      return null;
    }
  }

  getMimeType(path: string): string {
    const lastDot: number = path.lastIndexOf('.');
    if (lastDot === -1) {
      return 'text/html';
    }
    const suffix: string = path.substring(lastDot).toLowerCase();
    if (suffix === '.html' || suffix === '.htm') {
      return 'text/html';
    }
    if (suffix === '.js') {
      return 'text/javascript';
    }
    if (suffix === '.css') {
      return 'text/css';
    }
    if (suffix === '.ico') {
      return 'image/x-icon';
    }
    if (suffix === '.jpg') {
      return 'image/jpg';
    }
    if (suffix === '.png') {
      return 'image/png';
    }
    if (suffix === '.svg') {
      return 'image/svg+xml';
    }
    return 'text/html';
  }
}
