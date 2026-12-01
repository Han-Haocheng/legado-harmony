/**
 * SHA-256（小写 hex），对齐上游 io.legado.app.domain.model.readaloud.SpeechIdentity 里的私有工具：
 *
 *   private fun sha256(value: String): String = MessageDigest.getInstance("SHA-256")
 *       .digest(value.toByteArray(StandardCharsets.UTF_8))
 *       .joinToString("") { byte -> "%02x".format(byte) }
 *
 * 即：UTF-8 编码 → SHA-256 → 每字节两位小写十六进制、顺序拼接（64 字符，无空格无分隔符）。
 *
 * 为什么纯实现而不走 @ohos.security.cryptoFramework：上游用法全是同步取值
 * （SpeechIdentity.voiceId / characterRevision / analysisId / segmentId 都在字符串拼接里直接调用），
 * 而 cryptoFramework 的 Md 只有 Promise / 回调两种形态，改成 async 会把这几个 id 生成函数
 * 沿着调用链一路异步化（进而改动它们的调用方）。这里用同步纯实现，保持与上游同形状。
 *
 * 用法约束（与上游一致）：输入按 UTF-8 编码，不做任何规范化；
 * 需要截断（上游多处 .take(32)）时由调用方对返回的 hex 字符串截取，不要在这里加参数。
 */

/** 上游 SpeechIdentity.sha256(value)：UTF-8 → SHA-256 → 64 位小写 hex */
import { md5DigestBytes } from './MD5Utils';

export function sha256(value: string): string {
  const digest: number[] = sha256Words(utf8Bytes(value));
  let out: string = '';
  for (let i: number = 0; i < digest.length; i++) {
    const word: number = digest[i];
    out += byteToHex((word >>> 24) & 0xff);
    out += byteToHex((word >>> 16) & 0xff);
    out += byteToHex((word >>> 8) & 0xff);
    out += byteToHex(word & 0xff);
  }
  return out;
}

/** SHA-256 原始摘要字节（32 字节）。目前只有字符串 hex 需求，留着供二进制比对用。 */
export function sha256Bytes(value: string): Uint8Array {
  const digest: number[] = sha256Words(utf8Bytes(value));
  const bytes: Uint8Array = new Uint8Array(32);
  for (let i: number = 0; i < 8; i++) {
    const word: number = digest[i];
    bytes[i * 4] = (word >>> 24) & 0xff;
    bytes[i * 4 + 1] = (word >>> 16) & 0xff;
    bytes[i * 4 + 2] = (word >>> 8) & 0xff;
    bytes[i * 4 + 3] = word & 0xff;
  }
  return bytes;
}

function byteToHex(byte: number): string {
  const hex: string = byte.toString(16);
  return hex.length === 1 ? '0' + hex : hex;
}

/** 字符串 → UTF-8 字节（手写，避免依赖 util.TextEncoder 的平台差异与 BOM 行为） */
function utf8Bytes(text: string): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < text.length; i++) {
    let code: number = text.charCodeAt(i);
    // 代理对：高位 D800-DBFF 与随后的低位 DC00-DFFF 合成一个码点
    if (code >= 0xD800 && code <= 0xDBFF && i + 1 < text.length) {
      const low: number = text.charCodeAt(i + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
        i++;
      }
    }
    if (code < 0x80) {
      out.push(code);
    } else if (code < 0x800) {
      out.push(0xC0 | (code >> 6));
      out.push(0x80 | (code & 0x3F));
    } else if (code < 0x10000) {
      out.push(0xE0 | (code >> 12));
      out.push(0x80 | ((code >> 6) & 0x3F));
      out.push(0x80 | (code & 0x3F));
    } else {
      out.push(0xF0 | (code >> 18));
      out.push(0x80 | ((code >> 12) & 0x3F));
      out.push(0x80 | ((code >> 6) & 0x3F));
      out.push(0x80 | (code & 0x3F));
    }
  }
  return out;
}

/** FIPS 180-4 SHA-256 压缩：返回 8 个 32 位字（大端拼接即摘要） */
function sha256Words(bytes: number[]): number[] {
  const h: number[] = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  ];
  // 填充：0x80 + 若干 0，使长度 ≡ 56 (mod 64)，末尾 8 字节为比特长度（大端 64 位）
  const bitLenHigh: number = Math.floor((bytes.length * 8) / 0x100000000);
  const bitLenLow: number = (bytes.length * 8) >>> 0;
  const padded: number[] = bytes.slice();
  padded.push(0x80);
  while (padded.length % 64 !== 56) {
    padded.push(0);
  }
  padded.push((bitLenHigh >>> 24) & 0xff, (bitLenHigh >>> 16) & 0xff, (bitLenHigh >>> 8) & 0xff, bitLenHigh & 0xff);
  padded.push((bitLenLow >>> 24) & 0xff, (bitLenLow >>> 16) & 0xff, (bitLenLow >>> 8) & 0xff, bitLenLow & 0xff);

  const w: number[] = new Array<number>(64);
  for (let offset: number = 0; offset < padded.length; offset += 64) {
    for (let i: number = 0; i < 16; i++) {
      const base: number = offset + i * 4;
      w[i] = ((padded[base] << 24) | (padded[base + 1] << 16) | (padded[base + 2] << 8) | padded[base + 3]) >>> 0;
    }
    for (let i: number = 16; i < 64; i++) {
      const s0: number = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      const s1: number = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }
    let a: number = h[0];
    let b: number = h[1];
    let c: number = h[2];
    let d: number = h[3];
    let e: number = h[4];
    let f: number = h[5];
    let g: number = h[6];
    let hh: number = h[7];
    for (let i: number = 0; i < 64; i++) {
      const s1: number = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch: number = (e & f) ^ ((~e & 0xffffffff) & g);
      const temp1: number = (hh + s1 + ch + SHA256_K[i] + w[i]) >>> 0;
      const s0: number = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj: number = (a & b) ^ (a & c) ^ (b & c);
      const temp2: number = (s0 + maj) >>> 0;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }
    h[0] = (h[0] + a) >>> 0;
    h[1] = (h[1] + b) >>> 0;
    h[2] = (h[2] + c) >>> 0;
    h[3] = (h[3] + d) >>> 0;
    h[4] = (h[4] + e) >>> 0;
    h[5] = (h[5] + f) >>> 0;
    h[6] = (h[6] + g) >>> 0;
    h[7] = (h[7] + hh) >>> 0;
  }
  return h;
}

function rotr(value: number, bits: number): number {
  return ((value >>> bits) | (value << (32 - bits))) >>> 0;
}

/** FIPS 180-4 轮常量 */
const SHA256_K: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];
/**
 * 上游 utils/UuidExtensions.kt（11 行）—— 逐行 1:1：
 *
 *   fun nameUuidFromBytes(bytes: ByteArray): Uuid {
 *       val md5 = MessageDigest.getInstance("MD5").digest(bytes)
 *       md5[6] = (md5[6].toInt() and 0x0F or 0x30).toByte()
 *       md5[8] = (md5[8].toInt() and 0x3F or 0x80).toByte()
 *       return Uuid.fromByteArray(md5)
 *   }
 *
 * 即 **MD5 + 版本位 0x3 + 变体位 0x8**（RFC 4122 v3 语义，与 Java 的 UUID.nameUUIDFromBytes 同义），
 * 输出 8-4-4-4-12 小写带连字符。注意：这不是 v5（v5 用 SHA-1、版本位 0x5）——按上游实现取 MD5。
 * 调用点：data/repository/AiProfileRepository.kt:480 nameUuidFromBytes("$providerId:$modelId".toByteArray())。
 */
export function nameUuidFromBytes(bytes: Uint8Array): string {
  const digest: number[] = md5DigestBytes(nameUuidBytesToNumbers(bytes));
  // 版本位：高 4 位固定 0011（v3）
  digest[6] = (digest[6] & 0x0f) | 0x30;
  // 变体位：高 2 位固定 10（RFC 4122）
  digest[8] = (digest[8] & 0x3f) | 0x80;
  let hex: string = '';
  for (let i: number = 0; i < digest.length; i++) {
    hex += byteToHex(digest[i] & 0xff);
  }
  return hex.substring(0, 8) + '-' + hex.substring(8, 12) + '-' + hex.substring(12, 16)
    + '-' + hex.substring(16, 20) + '-' + hex.substring(20);
}

/** 上游 "$a:$b".toByteArray() 的等价写法：按 UTF-8 取字节后调用 nameUuidFromBytes */
export function nameUuidFromString(text: string): string {
  return nameUuidFromBytes(utf8Encode(text));
}

/** 字符串 → UTF-8 字节数组（对外暴露，供 nameUuidFromBytes 之类的字节接口使用） */
export function utf8Encode(text: string): Uint8Array {
  const bytes: number[] = utf8Bytes(text);
  const out: Uint8Array = new Uint8Array(bytes.length);
  for (let i: number = 0; i < bytes.length; i++) {
    out[i] = bytes[i];
  }
  return out;
}

function nameUuidBytesToNumbers(bytes: Uint8Array): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < bytes.length; i++) {
    out.push(bytes[i] & 0xff);
  }
  return out;
}
