/**
 * 上游 help/crypto/CryptoUtils.kt（55 行）1:1 落地：hex / Base64 / digest / hmac 工具。
 *
 * 逐函数对应（ArkTS 无扩展函数与 InputStream，形态差异见下）：
 *   ByteArray.toHexString()            → toHexString(bytes)
 *   String.hexToByteArray()            → hexToByteArray(hex)（奇数长度抛与上游同文；非法十六进制字符抛错）
 *   ByteArray.toBase64()               → toBase64(bytes)
 *   String.base64ToByteArray()         → base64ToByteArray(data)（Hutool 宽容解码）
 *   digest(algorithm, ByteArray)       → digest(algorithm, data)
 *   digest(algorithm, InputStream)     → 并入 digest(algorithm, data)（输入统一先读成 Uint8Array）
 *   hmac(algorithm, key, data)         → hmac(algorithm, key, data)
 *
 * 平台替身（B 档，四档登记见 docs/known-deviations.md「help 批 H4 四档登记」）：
 *   - java.security.MessageDigest / javax.crypto.Mac → @kit.CryptoArchitectureKit 的 createMd / createMac
 *     同步接口（updateSync / digestSync / initSync / updateSync / doFinalSync）。
 *   - kotlin.io.encoding.Base64.Default（标准带 '=' 填充、不换行）→ 复用 utils/EncoderUtils.ets#base64Encode
 *     的 BASE64_NO_WRAP 路径（canonical Base64 编码，不另写第二份）。
 *   - cn.hutool.core.codec.Base64.decode（宽容解码：忽略非 base64 字符、缺 '=' 补齐、接受 '-'/'_'）
 *     → base64ToByteArray 先按 Hutool 5.8.22 Base64Decoder 语义清洗（忽略非字母表字符、'=' 忽略、
 *       '-'→'+'、'_'→'/'、余 1 字符丢弃、末尾补 '=' 到 4 的倍数）再交 EncoderUtils 解码。
 * 复用：utf8/字符集在其他文件走 utils/Charsets.ets；MD5 等算法名经 cryptoFramework 统一分发。
 *
 * 可证范围：hex/base64 全矩阵与 digest/hmac 的公开算法名（MD5 / SHA-1 / SHA-224 / SHA-256 / SHA-384 /
 * SHA-512 及 Hmac* 对应项），见 cases/help-h4-crypto 场景 cryptoUtils。
 * 失效范围：非标准算法名与未被 cryptoFramework 支持的 JCA 算法（如 SHA-512/256）抛错；
 * 流式分块摘要（InputStream 逐块 update）退化为整段一次性摘要（输入本来就是 Uint8Array）。
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { EncoderUtils, BASE64_NO_WRAP, BASE64_DEFAULT } from '../../utils/EncoderUtils';

const HEX_DIGITS: string = '0123456789abcdef';

/** 上游 ByteArray.toHexString()：小写十六进制、无分隔。 */
export function toHexString(bytes: Uint8Array): string {
  let out: string = '';
  for (let i: number = 0; i < bytes.length; i++) {
    const value: number = bytes[i] & 0xff;
    out += HEX_DIGITS.charAt((value >>> 4) & 0x0f) + HEX_DIGITS.charAt(value & 0x0f);
  }
  return out;
}

function hexDigitAt(ch: string): number {
  const code: number = ch.charCodeAt(0);
  if (code >= 48 && code <= 57) {
    return code - 48;
  }
  if (code >= 65 && code <= 70) {
    return code - 55;
  }
  if (code >= 97 && code <= 102) {
    return code - 87;
  }
  return -1;
}

/** 上游 String.hexToByteArray()：require 偶数长度；按字节对解析（大小写均可）。 */
export function hexToByteArray(hex: string): Uint8Array {
  if (hex.length % 2 !== 0) {
    throw new Error('Hex input must contain an even number of characters');
  }
  const out: Uint8Array = new Uint8Array(hex.length / 2);
  for (let i: number = 0; i < out.length; i++) {
    const high: number = hexDigitAt(hex.charAt(i * 2));
    const low: number = hexDigitAt(hex.charAt(i * 2 + 1));
    if (high < 0 || low < 0) {
      throw new Error('Invalid hex input: ' + hex.substring(i * 2, i * 2 + 2));
    }
    out[i] = (high << 4) | low;
  }
  return out;
}

/** 上游 ByteArray.toBase64()：Kotlin Base64.Default（标准字母表、带 '=' 填充、不换行）。 */
export function toBase64(bytes: Uint8Array): string {
  return EncoderUtils.base64Encode(bytes, BASE64_NO_WRAP);
}

/** 按 Hutool 5.8.22 Base64Decoder 语义清洗：非 base64 字符与 '=' 一律忽略，'-'/'_' 映射为 '+'/'/'。 */
function cleanHutoolBase64(data: string): string {
  let valid: string = '';
  for (let i: number = 0; i < data.length; i++) {
    const ch: string = data.charAt(i);
    const code: number = ch.charCodeAt(0);
    if ((code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122)) {
      valid += ch;
    } else if (ch === '+' || ch === '/') {
      valid += ch;
    } else if (ch === '-') {
      valid += '+';
    } else if (ch === '_') {
      valid += '/';
    }
  }
  // Hutool 对余 1 个有效字符的分组不产出字节（sestet1 为 PADDING），等价于丢弃该字符。
  if (valid.length % 4 === 1) {
    valid = valid.substring(0, valid.length - 1);
  }
  const padCount: number = (4 - (valid.length % 4)) % 4;
  for (let i: number = 0; i < padCount; i++) {
    valid += '=';
  }
  return valid;
}

/** 上游 String.base64ToByteArray()：先去掉 Java \s 空白，再走 Hutool Base64.decode 的宽容解码。 */
export function base64ToByteArray(data: string): Uint8Array {
  const cleaned: string = cleanHutoolBase64(data);
  return EncoderUtils.base64DecodeToByteArray(cleaned, BASE64_DEFAULT);
}

/** JCA MessageDigest 算法名 → cryptoFramework Md 规格名。 */
function normalizeDigestName(algorithm: string): string {
  const upper: string = algorithm.toUpperCase();
  if (upper === 'SHA' || upper === 'SHA-1' || upper === 'SHA1') {
    return 'SHA1';
  }
  if (upper === 'SHA-224' || upper === 'SHA224') {
    return 'SHA224';
  }
  if (upper === 'SHA-256' || upper === 'SHA256') {
    return 'SHA256';
  }
  if (upper === 'SHA-384' || upper === 'SHA384') {
    return 'SHA384';
  }
  if (upper === 'SHA-512' || upper === 'SHA512') {
    return 'SHA512';
  }
  if (upper === 'MD5') {
    return 'MD5';
  }
  if (upper === 'MD2') {
    return 'MD2';
  }
  if (upper === 'MD4') {
    return 'MD4';
  }
  if (upper === 'SHA3-256' || upper === 'SHA3256') {
    return 'SHA3-256';
  }
  if (upper === 'SHA3-384' || upper === 'SHA3384') {
    return 'SHA3-384';
  }
  if (upper === 'SHA3-512' || upper === 'SHA3512') {
    return 'SHA3-512';
  }
  if (upper === 'SM3') {
    return 'SM3';
  }
  if (upper === 'RIPEMD160') {
    return 'RIPEMD160';
  }
  throw new Error('Unsupported digest algorithm: ' + algorithm);
}

/** 上游 digest(algorithm, data)：MessageDigest.getInstance(algorithm).digest(data)。 */
export function digest(algorithm: string, data: Uint8Array): Uint8Array {
  const md = cryptoFramework.createMd(normalizeDigestName(algorithm));
  if (data.length > 0) {
    const input: cryptoFramework.DataBlob = { data: data };
    md.updateSync(input);
  }
  const result: cryptoFramework.DataBlob = md.digestSync();
  return result.data;
}

/** JCA Mac 算法名（HmacSHA256 等）→ cryptoFramework createMac 的摘要名。 */
function normalizeHmacName(algorithm: string): string {
  const upper: string = algorithm.toUpperCase();
  if (upper.indexOf('HMAC') !== 0) {
    throw new Error('Unsupported mac algorithm: ' + algorithm);
  }
  const rest: string = upper.substring(4);
  if (rest === 'MD5') {
    return 'MD5';
  }
  if (rest === 'SHA' || rest === 'SHA1' || rest === 'SHA-1') {
    return 'SHA1';
  }
  if (rest === 'SHA224' || rest === 'SHA-224') {
    return 'SHA224';
  }
  if (rest === 'SHA256' || rest === 'SHA-256') {
    return 'SHA256';
  }
  if (rest === 'SHA384' || rest === 'SHA-384') {
    return 'SHA384';
  }
  if (rest === 'SHA512' || rest === 'SHA-512') {
    return 'SHA512';
  }
  if (rest === 'SHA3-256') {
    return 'SHA3-256';
  }
  if (rest === 'SHA3-384') {
    return 'SHA3-384';
  }
  if (rest === 'SHA3-512') {
    return 'SHA3-512';
  }
  if (rest === 'SM3') {
    return 'SM3';
  }
  throw new Error('Unsupported mac algorithm: ' + algorithm);
}

/** 上游 hmac(algorithm, key, data)：Mac.getInstance(algorithm) + SecretKeySpec(key, algorithm)。 */
export function hmac(algorithm: string, key: Uint8Array, data: Uint8Array): Uint8Array {
  if (key.length === 0) {
    throw new Error('Empty key');
  }
  const digestName: string = normalizeHmacName(algorithm);
  const keyGenerator = cryptoFramework.createSymKeyGenerator('HMAC');
  const keyBlob: cryptoFramework.DataBlob = { data: key };
  const symKey: cryptoFramework.SymKey = keyGenerator.convertKeySync(keyBlob);
  const mac = cryptoFramework.createMac(digestName);
  mac.initSync(symKey);
  if (data.length > 0) {
    const input: cryptoFramework.DataBlob = { data: data };
    mac.updateSync(input);
  }
  const result: cryptoFramework.DataBlob = mac.doFinalSync();
  return result.data;
}
