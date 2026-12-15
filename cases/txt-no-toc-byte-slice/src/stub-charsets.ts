// 边界替身：CharsetCodec 的边界面（平台 util.TextDecoder → Node TextDecoder）。
// 语义对齐要点：decode 用 ignoreBOM=true（保留 U+FEFF，与 JVM String(bytes, charset) 一致）；
// byteLength 的 GB* 反推表按 UTF-8 逐字节推进（见 src/oracle.mjs 的 charsetByteLength）。
const decoders = new Map();
function decoderFor(name) {
  let d = decoders.get(name);
  if (d === undefined) {
    d = new TextDecoder(name, { ignoreBOM: true });
    decoders.set(name, d);
  }
  return d;
}
export class CharsetCodec {
  constructor(name) { this.name = name; }
  decode(bytes, offset = 0, length = bytes.length - offset) {
    return decoderFor(this.name).decode(bytes.subarray(offset, offset + length));
  }
  byteLength(s) {
    const upper = this.name.toUpperCase();
    if (upper.indexOf('UTF-8') >= 0) return utf8ByteLength(s);
    if (upper.startsWith('GB')) return gbkByteLength(s);
    if (upper.indexOf('UTF-16') >= 0) return s.length * 2;
    return s.length;
  }
}
function isLead(cp) {
  return (cp >= 0x81 && cp <= 0xfe) && (cp <= 0xa0 || cp >= 0xc1 || cp >= 0x81);
}
function isTrail(cp) { return cp >= 0x40 && cp <= 0xfe && cp !== 0x7f; }
export function utf8ByteLength(s) { return utf8Encode(s).length; }
const TABLE = [0x00,0x80,0xC0,0xE0,0xF0,0xF8,0xFC];
export function utf8Encode(s) {
  const out = [];
  for (let i = 0; i < s.length; i++) {
    let cp = s.codePointAt(i);
    if (cp > 0xffff) i++;
    const n = cp < 0x80 ? 1 : cp < 0x800 ? 2 : cp < 0x10000 ? 3 : 4;
    if (n === 1) { out.push(cp); continue; }
    const bytes = [];
    for (let k = n - 1; k > 0; k--) bytes.push(0x80 | ((cp >> (6 * k)) & 0x3f));
    bytes.push(TABLE[n] | (cp >> (6 * n)));
    out.push(...bytes);
  }
  return new Uint8Array(out);
}
/** 上游 Charsets.ets#gbkByteLength 的等价：按 UTF-8 字节推进，双字节前导计 2、其余计 1。 */
export function gbkByteLength(s) {
  const bytes = utf8Encode(s);
  let n = 0;
  let i = 0;
  while (i < bytes.length) {
    const b = bytes[i];
    if (b < 0x80) { n += 1; i += 1; continue; }
    const c = b < 0xc2 ? 1 : b < 0xe0 ? 2 : b < 0xf0 ? 3 : 4;
    n += 2;
    i += c;
  }
  return n;
}
