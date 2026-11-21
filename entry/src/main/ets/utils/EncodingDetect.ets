import { CharsetDetector } from '../lib/icu4j/CharsetDetector';
import { CharsetMatch } from '../lib/icu4j/CharsetMatch';

/**
 * 自动获取文件的编码（上游 EncodingDetect.getEncode(ByteArray) 的逐行等价物）。
 *
 * 边界（见 manual-extractions.json）：
 *   - getHtmlEncode(ByteArray)：依赖 Jsoup + android.text.TextUtils，未翻译；
 *   - getEncode(File)/getEncode(String)/getFileBytes：依赖 java.io.File，边界改成 byte[]；
 *   - CharsetMatch.getReader/getString：依赖平台字符集解码，未翻译。
 *
 * 上游失败回退：detect() == null 时返回 "UTF-8"。
 */
export class EncodingDetect {
  static getEncode(bytes: Uint8Array): string {
    const signed: number[] = EncodingDetect.toSignedBytes(bytes);
    const match: CharsetMatch | null = new CharsetDetector().setText(signed).detect();
    return match === null ? 'UTF-8' : match.getName();
  }

  /**
   * Java byte 是 8 位补码（-128..127），探测算法里的位运算/比较按这个语义写；
   * Uint8Array 的 0..255 必须映射过去，否则 0x80..0xFF 的分支会偏航。
   */
  static toSignedBytes(bytes: Uint8Array): number[] {
    const signed: number[] = new Array<number>(bytes.length);
    for (let i = 0; i < bytes.length; i++) {
      const b: number = bytes[i];
      signed[i] = b >= 128 ? b - 256 : b;
    }
    return signed;
  }
}
