/**
 * 上游 utils/Utf8BomUtils.kt（37 行）1:1 落地：
 *
 *   object Utf8BomUtils {
 *       private val UTF8_BOM_BYTES = byteArrayOf(0xEF, 0xBB, 0xBF)
 *       fun removeUTF8BOM(xmlText: String): String   // String(bytes,3,size-3)
 *       fun removeUTF8BOM(bytes: ByteArray): ByteArray
 *       fun hasBom(bytes: ByteArray): Boolean        // bytes.size > 3 且前三字节为 BOM
 *   }
 *
 * ArkTS 不支持同名重载（仓内约定：重载拆名、参数与语义逐项保留）：
 *  - 上游 removeUTF8BOM(xmlText: String)  → removeUTF8BOM(xmlText: string): string
 *  - 上游 removeUTF8BOM(bytes: ByteArray) → removeUTF8BOMBytes(bytes: Uint8Array): Uint8Array
 * 上游判断是 bytes.size > 3（正好 3 字节的纯 BOM 不会被剥），照抄不修正。
 * 字符串版经 utils/Charsets.ets 的 JVM 等价 UTF-8 编解码（孤立代理项写 '?'、ignoreBOM 保留 U+FEFF）。
 */
import { forName, utf8Encode } from './Charsets';

const UTF8_BOM_0: number = 0xef;
const UTF8_BOM_1: number = 0xbb;
const UTF8_BOM_2: number = 0xbf;

export class Utf8BomUtils {
  /** 上游 removeUTF8BOM(xmlText: String) */
  static removeUTF8BOM(xmlText: string): string {
    const bytes: Uint8Array = utf8Encode(xmlText);
    if (Utf8BomUtils.hasBom(bytes)) {
      return forName('UTF-8').decode(bytes, 3, bytes.length - 3);
    }
    return xmlText;
  }

  /** 上游 removeUTF8BOM(bytes: ByteArray)（重载拆名，见文件头） */
  static removeUTF8BOMBytes(bytes: Uint8Array): Uint8Array {
    if (Utf8BomUtils.hasBom(bytes)) {
      const copy: Uint8Array = new Uint8Array(bytes.length - 3);
      copy.set(bytes.subarray(3));
      return copy;
    }
    return bytes;
  }

  /** 上游 hasBom(bytes: ByteArray) */
  static hasBom(bytes: Uint8Array): boolean {
    return bytes.length > 3
      && bytes[0] === UTF8_BOM_0
      && bytes[1] === UTF8_BOM_1
      && bytes[2] === UTF8_BOM_2;
  }
}
