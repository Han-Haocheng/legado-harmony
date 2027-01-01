/**
 * 上游 utils/UuidExtensions.kt（11 行）1:1 落地：
 *
 *   fun nameUuidFromBytes(bytes: ByteArray): Uuid {
 *       val md5 = MessageDigest.getInstance("MD5").digest(bytes)
 *       md5[6] = (md5[6].toInt() and 0x0F or 0x30).toByte()
 *       md5[8] = (md5[8].toInt() and 0x3F or 0x80).toByte()
 *       return Uuid.fromByteArray(md5)
 *   }
 *
 * MD5 + 版本位 0x3 + 变体位 0x8（RFC 4122 v3；不是 v5），输出 8-4-4-4-12 小写带连字符。
 * 本文件是 nameUuid 族的唯一 canonical 出口：旧 utils/Crypto.ets 里的副本已删，
 * Crypto 只保留 SHA-256；utf8Encode 复用 utils/Charsets.ets 的 canonical。
 */
import { md5DigestBytes } from './MD5Utils';
import { utf8Encode } from './Charsets';

export function nameUuidFromBytes(bytes: Uint8Array): string {
  const input: number[] = [];
  for (let i: number = 0; i < bytes.length; i++) {
    input.push(bytes[i] & 0xff);
  }
  const digest: number[] = md5DigestBytes(input);
  digest[6] = (digest[6] & 0x0f) | 0x30;
  digest[8] = (digest[8] & 0x3f) | 0x80;
  let hex: string = '';
  for (let i: number = 0; i < digest.length; i++) {
    const h: string = (digest[i] & 0xff).toString(16);
    hex += h.length === 1 ? '0' + h : h;
  }
  return hex.substring(0, 8) + '-' + hex.substring(8, 12) + '-' + hex.substring(12, 16)
    + '-' + hex.substring(16, 20) + '-' + hex.substring(20);
}

/** 本地辅助（非上游函数）：上游 "$a:$b".toByteArray() 的等价写法，按 UTF-8 取字节后调用 nameUuidFromBytes。 */
export function nameUuidFromString(text: string): string {
  return nameUuidFromBytes(utf8Encode(text));
}
