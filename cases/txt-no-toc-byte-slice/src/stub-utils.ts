// 边界替身：service/localBook/Utils.ets 的平台/日志无关面。
// wordCountFormat（上游 StringUtils.kt）与 md5Encode16 的实现口径见 Utils.ets 文件头 1-10 行注释。
import { CharsetCodec } from './stub-charsets.ts';
export class EmptyFileException extends Error { constructor(m) { super(m); this.name = 'EmptyFileException'; } }
export class KMatch { constructor(value, start, endInclusive) { this.value = value; this.start = start; this.endInclusive = endInclusive; } }
export class KRegex {
  constructor(pattern, flags = '') { this.pattern = pattern; this.flags = flags; this.re = new RegExp(pattern, flags); }
  findAll(input) {
    const global = new RegExp(this.pattern, this.flags + 'g');
    const out = [];
    let m = global.exec(input);
    while (m !== null) { out.push(new KMatch(m[0], m.index, m.index + m[0].length - 1)); m = global.exec(input); }
    return out;
  }
  containsMatchIn(input) { return this.re.test(input); }
}
export class InputStream {
  constructor(bytes) { this.bytes = bytes; this.pos = 0; }
  read(target, offset = 0, length = target.length - offset) {
    if (target.length === 0) return 0;
    const avail = Math.min(length, this.bytes.length - this.pos);
    if (avail <= 0) return -1;
    target.set(this.bytes.subarray(this.pos, this.pos + avail), offset);
    this.pos += avail;
    return avail;
  }
  skip(n) { this.pos = Math.min(this.bytes.length, this.pos + n); return n; }
  available() { return this.bytes.length - this.pos; }
  close() {}
}
export function hasBom(buffer) {
  return buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
}
export function isBlank(s) { return s.trim().length === 0; }
export function isNullOrBlank(s) { return s === null || s === undefined || isBlank(s); }
export function substringAfter(s, d) { const i = s.indexOf(d); return i < 0 ? s : s.substring(i + d.length); }
export function md5Encode16(s) { return s; }
export function wordCountFormat(words) {
  const f = Math.fround(words);
  const v = Math.round(f) / 10000;
  if (v >= 10000) return (v / 10000).toFixed(1) + '万字';
  return v.toFixed(1) + '字';
}
export { CharsetCodec };
