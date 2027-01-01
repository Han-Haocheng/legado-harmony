// 边界替身：utils/Utf8BomUtils.ets 的 hasBom（产品已收口到 canonical，#624）。
// 与产品真身同判据：bytes.length > 3 且前三字节 EF BB BF（照抄上游 Utf8BomUtils.kt:32-37）。
export class Utf8BomUtils {
  static hasBom(bytes: Uint8Array): boolean {
    return bytes.length > 3
      && bytes[0] === 0xef
      && bytes[1] === 0xbb
      && bytes[2] === 0xbf;
  }
}
