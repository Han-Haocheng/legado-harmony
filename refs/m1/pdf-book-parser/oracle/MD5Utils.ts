// Kotlin 源: app/src/main/java/io/legado/app/utils/MD5Utils.kt（本案例抽取版）
//
// 逐位等价转写：`md5Encode` = 小写 hex，`md5Encode16` = hex.substring(8, 24)。
// ArkTS 没有可用的 MD5 同步 API（@ohos.security.cryptoFramework 是异步 + 需要 string 参数），
// 而 BookChapter.getFileName() 是同步热路径，因此在这里实现标准 MD5（RFC 1321）。
// K 表按常量硬编码，不用 Math.sin 现算，避免不同引擎的三角函数尾数差异。

const K: number[] = [
  -680876936, -389564586, 606105819, -1044525330, -176418897, 1200080426, -1473231341, -45705983,
  1770035416, -1958414417, -42063, -1990404162, 1804603682, -40341101, -1502002290, 1236535329,
  -165796510, -1069501632, 643717713, -373897302, -701558691, 38016083, -660478335, -405537848,
  568446438, -1019803690, -187363961, 1163531501, -1444681467, -51403784, 1735328473, -1926607734,
  -378558, -2022574463, 1839030562, -35309556, -1530992060, 1272893353, -155497632, -1094730640,
  681279174, -358537222, -722521979, 76029189, -640364487, -421815835, 530742520, -995338651,
  -198630844, 1126891415, -1416354905, -57434055, 1700485571, -1894986606, -1051523, -2054922799,
  1873313359, -30611744, -1560198380, 1309151649, -145523070, -1120210379, 718787259, -343485551,
];

const S: number[] = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

const HEX: string[] = [
  "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
];

function rotl(value: number, bits: number): number {
  return ((value << bits) | (value >>> (32 - bits))) | 0;
}

/** JS 的 charCodeAt 是 UTF-16 单元；这里按码点编码成 UTF-8 字节（与 Kotlin `toByteArray(Charsets.UTF_8)` 一致）。 */
function utf8Bytes(text: string): number[] {
  const bytes: number[] = [];
  let i = 0;
  while (i < text.length) {
    const first: number = text.charCodeAt(i);
    let codePoint: number = first;
    let units: number = 1;
    if (first >= 0xd800 && first <= 0xdbff && i + 1 < text.length) {
      const second: number = text.charCodeAt(i + 1);
      if (second >= 0xdc00 && second <= 0xdfff) {
        codePoint = 0x10000 + ((first - 0xd800) << 10) + (second - 0xdc00);
        units = 2;
      }
    }
    if (codePoint <= 0x7f) {
      bytes.push(codePoint);
    } else if (codePoint <= 0x7ff) {
      bytes.push(0xc0 | (codePoint >> 6));
      bytes.push(0x80 | (codePoint & 0x3f));
    } else if (codePoint <= 0xffff) {
      bytes.push(0xe0 | (codePoint >> 12));
      bytes.push(0x80 | ((codePoint >> 6) & 0x3f));
      bytes.push(0x80 | (codePoint & 0x3f));
    } else {
      bytes.push(0xf0 | (codePoint >> 18));
      bytes.push(0x80 | ((codePoint >> 12) & 0x3f));
      bytes.push(0x80 | ((codePoint >> 6) & 0x3f));
      bytes.push(0x80 | (codePoint & 0x3f));
    }
    i += units;
  }
  return bytes;
}

function md5Bytes(message: number[]): number[] {
  const bitLengthLow: number = (message.length * 8) >>> 0;
  const bitLengthHigh: number = Math.floor(message.length / 0x20000000) >>> 0;
  const buffer: number[] = message.slice();
  buffer.push(0x80);
  while (buffer.length % 64 !== 56) {
    buffer.push(0);
  }
  buffer.push(bitLengthLow & 0xff);
  buffer.push((bitLengthLow >>> 8) & 0xff);
  buffer.push((bitLengthLow >>> 16) & 0xff);
  buffer.push((bitLengthLow >>> 24) & 0xff);
  buffer.push(bitLengthHigh & 0xff);
  buffer.push((bitLengthHigh >>> 8) & 0xff);
  buffer.push((bitLengthHigh >>> 16) & 0xff);
  buffer.push((bitLengthHigh >>> 24) & 0xff);

  let a0: number = 0x67452301;
  let b0: number = 0xefcdab89;
  let c0: number = 0x98badcfe;
  let d0: number = 0x10325476;

  for (let offset = 0; offset < buffer.length; offset += 64) {
    const block: number[] = [];
    for (let word = 0; word < 16; word++) {
      const at: number = offset + word * 4;
      block.push((buffer[at] | (buffer[at + 1] << 8) | (buffer[at + 2] << 16) | (buffer[at + 3] << 24)) | 0);
    }
    let a: number = a0;
    let b: number = b0;
    let c: number = c0;
    let d: number = d0;
    for (let i = 0; i < 64; i++) {
      let f: number = 0;
      let g: number = 0;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      const tmp: number = d;
      d = c;
      c = b;
      b = (b + rotl((a + f + K[i] + block[g]) | 0, S[i])) | 0;
      a = tmp;
    }
    a0 = (a0 + a) | 0;
    b0 = (b0 + b) | 0;
    c0 = (c0 + c) | 0;
    d0 = (d0 + d) | 0;
  }

  const words: number[] = [a0, b0, c0, d0];
  const out: number[] = [];
  for (const word of words) {
    out.push(word & 0xff);
    out.push((word >>> 8) & 0xff);
    out.push((word >>> 16) & 0xff);
    out.push((word >>> 24) & 0xff);
  }
  return out;
}

function bytesToHex(bytes: number[]): string {
  const parts: string[] = [];
  for (const byte of bytes) {
    parts.push(HEX[(byte >> 4) & 0x0f]);
    parts.push(HEX[byte & 0x0f]);
  }
  return parts.join("");
}

export function md5Encode(text: string): string {
  return bytesToHex(md5Bytes(utf8Bytes(text)));
}

/** MD5 原始摘要字节（16 字节）。供 nameUuidFromBytes 做 UUID 版本位/变体位运算，勿在别处当加密用。 */
export function md5DigestBytes(message: number[]): number[] {
  return md5Bytes(message);
}

export function md5Encode16(text: string): string {
  const hex: string = md5Encode(text);
  return hex.substring(8, 24);
}
