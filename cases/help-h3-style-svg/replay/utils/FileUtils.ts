// case 替身：FileUtils 的最小面（node:fs 垫片）；resolveAssetFile 按产品真身显式抛错（Android assets 无对应物）
export class FileUtils {
  static getPath(rootPath: string, subDirFiles: string[]): string {
    let path: string = rootPath;
    for (let i: number = 0; i < subDirFiles.length; i++) {
      const part: string = subDirFiles[i];
      if (part.length === 0) { continue; }
      if (!path.endsWith('/')) { path += '/'; }
      path += part;
    }
    return path;
  }
  static resolveAssetFile(path: string): string | null {
    throw new Error('FileUtils.resolveAssetFile: 鸿蒙侧资源走 rawfile，Android assets 无对应物');
  }
}