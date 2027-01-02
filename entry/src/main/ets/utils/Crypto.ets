/**
 * SHA-256（小写 hex），对齐上游 io.legado.app.domain.model.readaloud.SpeechIdentity 里的私有工具：
 *
 *   private fun sha256(value: String): String = MessageDigest.getInstance("SHA-256")
 *       .digest(value.toByteArray(StandardCharsets.UTF_8))
 *       .joinToString("") { byte -> "%02x".format(byte) }
 *
 * 即：UTF-8 编码 → SHA-256 → 每字节两位小写十六进制、顺序拼接（64 字符，无空格无分隔符）。
 *
 * 2027-01-02 issue #736 help 批 H4 收口：原内联纯 SHA-256 实现（sha256Words/rotr/SHA256_K/utf8Bytes）已删除，
 * 改委托 help/crypto/CryptoUtils.ets#digest（上游 help/crypto/CryptoUtils.kt，通用摘要唯一出口）与
 * utils/Charsets.ets#utf8Encode（UTF-8 canonical）。签名与契约不变：同步、输入不做规范化、
 * 返回 64 位小写 hex（sha256Bytes 返回 32 字节摘要）；需要截断时由调用方对 hex 串截取。
 */
import { digest, toHexString } from '../help/crypto/CryptoUtils';
import { utf8Encode } from './Charsets';

/** 上游 SpeechIdentity.sha256(value)：UTF-8 → SHA-256 → 64 位小写 hex */
export function sha256(value: string): string {
  return toHexString(digest('SHA-256', utf8Encode(value)));
}

/** SHA-256 原始摘要字节（32 字节）。 */
export function sha256Bytes(value: string): Uint8Array {
  return digest('SHA-256', utf8Encode(value));
}
