// case 替身：FileUtils 的最小面（node:fs 垫片）
import * as nodefs from 'node:fs';

export class FileUtils {
  static getPath(rootPath: string, subDirFiles: string[]): string {
    let path: string = rootPath;
    for (let i: number = 0; i < subDirFiles.length; i++) {
      path = path.endsWith('/') ? path + subDirFiles[i] : path + '/' + subDirFiles[i];
    }
    return path;
  }
  static exist(path: string): boolean {
    try { nodefs.accessSync(path); return true; } catch (err) { return false; }
  }
  static readText(path: string): string { return nodefs.readFileSync(path, 'utf8'); }
  static writeTextAtomic(path: string, text: string): void { nodefs.writeFileSync(path, text, 'utf8'); }
}