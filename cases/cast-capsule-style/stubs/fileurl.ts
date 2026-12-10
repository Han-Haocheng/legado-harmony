// 平台替身：FileUtils.fileUrl 最小面（canonical 在 entry/src/main/ets/utils/FileUtils.ets:386，这里只复刻「file:// 前缀拼接」行为）。
// 可证范围：fileUrl(path) === 'file://' + path，场景 s1_saveImage 的 uriMatchesPath 断言依赖此形。
// 失效范围：FileUtils 其余方法（writeTextAtomic/copyFileAtomic/getMimeType/resolveAssetFile 等）不在本 case 断言面内，未替身，调用即抛错而非假绿。
export class FileUtils {
  static fileUrl(path: string): string {
    return 'file://' + path;
  }
}
