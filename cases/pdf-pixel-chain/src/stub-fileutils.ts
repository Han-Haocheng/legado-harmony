// 边界替身：utils/FileUtils 的写盘面，只为 import 可解析而存在。
// 同 stub-fileio.ts：重放路径上 cacheRoot 未注入，upBookCover 早退，本替身不被调用。
// 真实写盘语义（含父目录创建）不在本 case 判据内。
export class FileUtils {
  static writeBytes(_path: string, _bytes: Uint8Array): boolean { return false; }
}
