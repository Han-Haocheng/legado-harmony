// entry/src/main/ets/service/PdfPageCount.ets
//
// 【平台替身，不是上游转写】上游 PdfFile.kt 的页数来自 PdfRenderer.pageCount（真渲染器）；鸿蒙 SDK 无任何
// PDF 渲染/解析 API，@ohos.zlib 的 inflate* 全返回 Promise（无同步 inflate），而 pdfUpBookInfo 必须同步，
// 故此处是「纯静态自数页数」替身：给定 PDF 字节 → 页数或 -1。oracle（cases/pdf-book-parser/
// pagecount-oracle.mjs）只证明「给定字节 → 给定页数」，不等于与 PdfRenderer 等价，不计入转写覆盖率。
// 口径：pageCount 是替身；parseChapters / upBookInfo 是转写。
// 顺序（只读字节；不碰 fileIo、不引三方库、不建渲染器）：
//  1) 明文 /Type /Pages 后 1KB 内最大 /Count；无则数 /Type /Page 对象数（逐字节同旧实现）；
//  2) 明文无页树时找 /Type /ObjStm，按 /Length 取 stream，自研 inflate 解开后重跑 1)；
//  3) 仍推不出 → -1，等价上游 pdfRenderer == null 的错误路径。
// 不做（见 case README「未验证的风险」）：加密 PDF（/Encrypt → -1）、页树跨多个对象流分片、线性化顺序。
// 硬边界：解压前校验 zlib 头；单流输出 ≤ 8MB；块数 / 符号数 / 对象流个数均有显式上限；畸形输入抛错，
// 由 PdfBookParser 的 catch 折成 -1——本文件不吞错。
const MAX_INFLATE_BYTES: number = 8 * 1024 * 1024;
const MAX_BLOCKS: number = 4096;
const MAX_TOKENS: number = 1 << 24;
const MAX_OBJSTM: number = 16;
const DICT_WINDOW: number = 4096;
const TYPE_WINDOW: number = 1024;
const CH_SLASH: number = 0x2f;
const CH_S_LOWER: number = 0x73;
// RFC1951 长度/距离基表与码长表顺序
const LEN_BASE: number[] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51,
  59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const LEN_EXTRA: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4,
  4, 5, 5, 5, 5, 0];
const DIST_BASE: number[] = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385,
  513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
const DIST_EXTRA: number[] = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9,
  10, 10, 11, 11, 12, 12, 13, 13];
const CODE_LEN_ORDER: number[] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
// 规范霍夫曼表：counts[len] = 该码长码字数，symbols 依 (len, symbol) 排序
class HuffTable {
  counts: number[] = [];
  symbols: number[] = [];
}
// LSB-first 位流 + 输出缓冲；位流越界 / 输出超限一律抛错，没有「读到 0 继续」的宽松路径
class Inflate {
  private data: Uint8Array;
  private pos: number;
  private end: number;
  private buf: number = 0;
  private cnt: number = 0;
  out: Uint8Array = new Uint8Array(4096);
  len: number = 0;
  constructor(data: Uint8Array, start: number, end: number) {
    this.data = data;
    this.pos = start;
    this.end = end;
  }
  bits(n: number): number {
    if (n === 0) return 0;
    while (this.cnt < n) {
      if (this.pos >= this.end) throw new Error('inflate: 位流提前耗尽');
      this.buf |= this.data[this.pos] << this.cnt;
      this.pos++;
      this.cnt += 8;
    }
    const v: number = this.buf & ((1 << n) - 1);
    this.buf >>>= n;
    this.cnt -= n;
    return v;
  }
  // stored 块要求字节对齐：丢掉当前字节剩余位
  align(): void {
    const drop: number = this.cnt % 8;
    this.buf >>>= drop;
    this.cnt -= drop;
  }
  push(b: number): void {
    if (this.len >= this.out.length) this.grow();
    this.out[this.len] = b;
    this.len++;
  }
  private grow(): void {
    if (this.out.length >= MAX_INFLATE_BYTES) throw new Error('inflate: 输出超过 8MB 上限');
    let cap: number = this.out.length * 2;
    if (cap > MAX_INFLATE_BYTES) cap = MAX_INFLATE_BYTES;
    const next: Uint8Array = new Uint8Array(cap);
    next.set(this.out);
    this.out = next;
  }
}
function zerosOf(n: number): number[] {
  const a: number[] = [];
  for (let i = 0; i < n; i++) a.push(0);
  return a;
}
// 规范霍夫曼建表：过订阅抛错；缺码（left > 0）留给解码阶段自然失败
function buildHuff(lengths: number[], start: number, n: number): HuffTable {
  const counts: number[] = zerosOf(16);
  for (let i = 0; i < n; i++) {
    const len: number = lengths[start + i];
    if (len < 0 || len > 15) throw new Error('inflate: 码长越界');
    counts[len]++;
  }
  let left: number = 1;
  for (let len = 1; len <= 15; len++) {
    left <<= 1;
    left -= counts[len];
    if (left < 0) throw new Error('inflate: 霍夫曼表过订阅');
  }
  const offs: number[] = zerosOf(16);
  let sum: number = 0;
  for (let len = 1; len <= 15; len++) {
    offs[len] = sum;
    sum += counts[len];
  }
  const symbols: number[] = zerosOf(n);
  for (let i = 0; i < n; i++) {
    const len: number = lengths[start + i];
    if (len !== 0) {
      symbols[offs[len]] = i;
      offs[len] = offs[len] + 1;
    }
  }
  const table: HuffTable = new HuffTable();
  table.counts = counts;
  table.symbols = symbols;
  return table;
}
// 逐位解码一个符号；15 层即上界，不会无限循环
function decodeSym(st: Inflate, t: HuffTable): number {
  let code: number = 0;
  let first: number = 0;
  let index: number = 0;
  for (let len = 1; len <= 15; len++) {
    code |= st.bits(1);
    if (code < first) throw new Error('inflate: 非法霍夫曼编码');
    const count: number = t.counts[len];
    if (code - first < count) return t.symbols[index + code - first];
    index += count;
    first = (first + count) << 1;
    code <<= 1;
  }
  throw new Error('inflate: 霍夫曼码超过 15 位');
}
// 固定 Huffman（块类型 01），见 RFC1951 §3.2.6
function fixedLitTable(): HuffTable {
  const lengths: number[] = zerosOf(288);
  for (let i = 0; i < 288; i++) lengths[i] = i < 144 ? 8 : (i < 256 ? 9 : (i < 280 ? 7 : 8));
  return buildHuff(lengths, 0, 288);
}
function fixedDistTable(): HuffTable {
  const lengths: number[] = zerosOf(32);
  for (let i = 0; i < 32; i++) lengths[i] = 5;
  return buildHuff(lengths, 0, 32);
}
// 动态 Huffman（块类型 10）：先码长码表，再码长序列（16/17/18 为重复码）
function readDynamicTables(st: Inflate): HuffTable[] {
  const hlit: number = st.bits(5) + 257;
  const hdist: number = st.bits(5) + 1;
  const hclen: number = st.bits(4) + 4;
  const clLens: number[] = zerosOf(19);
  for (let i = 0; i < hclen; i++) clLens[CODE_LEN_ORDER[i]] = st.bits(3);
  const clTable: HuffTable = buildHuff(clLens, 0, 19);
  const total: number = hlit + hdist;
  const lens: number[] = zerosOf(total);
  let idx: number = 0;
  let guard: number = 0;
  while (idx < total) {
    if (guard > total + 8) throw new Error('inflate: 码长表不收敛');
    guard++;
    const sym: number = decodeSym(st, clTable);
    if (sym < 16) {
      lens[idx] = sym;
      idx++;
      continue;
    }
    let rep: number = 0;
    let val: number = 0;
    if (sym === 16) {
      if (idx === 0) throw new Error('inflate: 重复码无前值');
      val = lens[idx - 1];
      rep = 3 + st.bits(2);
    } else if (sym === 17) {
      rep = 3 + st.bits(3);
    } else {
      rep = 11 + st.bits(7);
    }
    if (idx + rep > total) throw new Error('inflate: 码长重复越界');
    for (let k = 0; k < rep; k++) {
      lens[idx] = val;
      idx++;
    }
  }
  const pair: HuffTable[] = [];
  pair.push(buildHuff(lens, 0, hlit));
  pair.push(buildHuff(lens, hlit, hdist));
  return pair;
}
// 码流块（literal / 长度+距离）；符号数与输出量双重上限
function inflateCodes(st: Inflate, lit: HuffTable, dist: HuffTable): void {
  let guard: number = 0;
  let sym: number = decodeSym(st, lit);
  while (sym !== 256) {
    guard++;
    if (guard > MAX_TOKENS) throw new Error('inflate: 符号数超过上限');
    if (sym < 256) {
      st.push(sym);
    } else if (sym <= 285) {
      const li: number = sym - 257;
      const len: number = LEN_BASE[li] + st.bits(LEN_EXTRA[li]);
      const ds: number = decodeSym(st, dist);
      if (ds > 29) throw new Error('inflate: 距离码非法');
      const dlen: number = DIST_BASE[ds] + st.bits(DIST_EXTRA[ds]);
      if (dlen > st.len) throw new Error('inflate: 回溯距离越界');
      const from: number = st.len - dlen;
      for (let k = 0; k < len; k++) st.push(st.out[from + k]);
    } else {
      throw new Error('inflate: 长度码非法');
    }
    sym = decodeSym(st, lit);
  }
}
// raw deflate（无 zlib 包裹）；块数有显式上限
function inflateRaw(data: Uint8Array, start: number, end: number): Uint8Array {
  const st: Inflate = new Inflate(data, start, end);
  let final: number = 0;
  let blocks: number = 0;
  while (final === 0) {
    blocks++;
    if (blocks > MAX_BLOCKS) throw new Error('inflate: 块数超过上限');
    final = st.bits(1);
    const type: number = st.bits(2);
    if (type === 0) {
      st.align();
      const len: number = st.bits(8) | (st.bits(8) << 8);
      const nlen: number = st.bits(8) | (st.bits(8) << 8);
      if ((len ^ 0xFFFF) !== nlen) throw new Error('inflate: stored 块长度校验失败');
      for (let k = 0; k < len; k++) st.push(st.bits(8));
    } else if (type === 1) {
      inflateCodes(st, fixedLitTable(), fixedDistTable());
    } else if (type === 2) {
      const tables: HuffTable[] = readDynamicTables(st);
      inflateCodes(st, tables[0], tables[1]);
    } else {
      throw new Error('inflate: 非法块类型');
    }
  }
  return st.out.slice(0, st.len);
}
// zlib 包裹（RFC1950）：校验头再解 deflate；不校验尾部 adler32（页数不受影响）
function inflateZlibOrig(data: Uint8Array, start: number, end: number): Uint8Array {
  if (start + 2 > end) throw new Error('zlib: 头不足 2 字节');
  const cmf: number = data[start];
  const flg: number = data[start + 1];
  if ((cmf & 0x0f) !== 8) throw new Error('zlib: 压缩方法不是 deflate');
  if ((cmf >> 4) > 7) throw new Error('zlib: 窗口尺寸非法');
  if (((cmf << 8) + flg) % 31 !== 0) throw new Error('zlib: 头校验失败');
  if ((flg & 0x20) !== 0) throw new Error('zlib: 不支持预置字典');
  return inflateRaw(data, start + 2, end);
}
function matchAt(bytes: Uint8Array, i: number, token: string): boolean {
  if (i < 0 || i + token.length > bytes.length) return false;
  for (let k = 0; k < token.length; k++) {
    if (bytes[i + k] !== token.charCodeAt(k)) return false;
  }
  return true;
}
function hasToken(bytes: Uint8Array, token: string): boolean {
  for (let i = 0; i + token.length <= bytes.length; i++) {
    if (matchAt(bytes, i, token)) return true;
  }
  return false;
}
function skipWhitespace(bytes: Uint8Array, i: number): number {
  let j: number = i;
  while (j < bytes.length) {
    const b: number = bytes[j];
    const isWs: boolean = b === 0x20 || b === 0x0a || b === 0x0d || b === 0x09 || b === 0x00 || b === 0x0c;
    if (!isWs) break;
    j++;
  }
  return j;
}
// i 起跳过空白后读十进制整数；无数字返回 -1（超过 1e8 视作噪声，同旧实现）
function readInt(bytes: Uint8Array, i: number): number {
  const start: number = skipWhitespace(bytes, i);
  let value: number = -1;
  let j: number = start;
  while (j < bytes.length) {
    const b: number = bytes[j];
    if (b < 0x30 || b > 0x39) break;
    value = value < 0 ? b - 0x30 : value * 10 + (b - 0x30);
    if (value > 100000000) return -1;
    j++;
  }
  return value;
}
// from 起 window 字节内找首个为正的 /Count N；找不到返回 0
function findCount(bytes: Uint8Array, from: number, window: number): number {
  const end: number = Math.min(bytes.length - 7, from + window);
  for (let i = from; i < end; i++) {
    if (bytes[i] !== CH_SLASH || !matchAt(bytes, i, '/Count')) continue;
    const value: number = readInt(bytes, i + 6);
    if (value > 0) return value;
  }
  return 0;
}
// 明文页数：/Type /Pages 附近的 /Count 优先，其次数 /Type /Page 对象数；都没有返回 -1
function countPages(bytes: Uint8Array): number {
  let pagesNodeCount: number = 0;
  let pageObjectCount: number = 0;
  let i: number = 0;
  while (i + 5 <= bytes.length) {
    if (bytes[i] !== CH_SLASH || !matchAt(bytes, i, '/Type')) {
      i++;
      continue;
    }
    const typeStart: number = skipWhitespace(bytes, i + 5);
    if (!matchAt(bytes, typeStart, '/Page')) {
      i++;
      continue;
    }
    const after: number = typeStart + 5;
    if (after < bytes.length && bytes[after] === CH_S_LOWER) {
      const count: number = findCount(bytes, after, TYPE_WINDOW);
      if (count > pagesNodeCount) pagesNodeCount = count;
    } else {
      pageObjectCount++;
    }
    i = after;
  }
  if (pagesNodeCount > 0) return pagesNodeCount;
  return pageObjectCount > 0 ? pageObjectCount : -1;
}
// 解一个 /Type /ObjStm 并数其中的页；仅认 FlateDecode。只按 /Length 定位片段：页数只需解出来的字典，
// 不需要 /N /First 的对象索引
function inflateObjectStream(bytes: Uint8Array, from: number): number {
  const win: number = Math.min(from + DICT_WINDOW, bytes.length);
  let streamAt: number = -1;
  let flate: boolean = false;
  let length: number = -1;
  for (let i = from; i + 6 <= win; i++) {
    if (matchAt(bytes, i, 'stream') && (i < 3 || !matchAt(bytes, i - 3, 'end'))) {
      streamAt = i;
      break;
    }
    if (matchAt(bytes, i, '/FlateDecode')) {
      flate = true;
      continue;
    }
    if (matchAt(bytes, i, '/Length')) {
      const v: number = readInt(bytes, i + 7);
      if (v > 0) length = v;
    }
  }
  if (streamAt < 0) throw new Error('objstm: 缺少 stream 关键字');
  if (!flate) return -1;
  let dataStart: number = streamAt + 6;
  if (dataStart < bytes.length && bytes[dataStart] === 0x0d) dataStart++;
  if (dataStart < bytes.length && bytes[dataStart] === 0x0a) dataStart++;
  let end: number = -1;
  if (length > 0) {
    end = Math.min(dataStart + length, bytes.length);
  } else {
    for (let i = dataStart; i + 9 <= bytes.length; i++) {
      if (matchAt(bytes, i, 'endstream')) {
        end = i;
        break;
      }
    }
    if (end < 0) end = bytes.length;
  }
  return countPages(inflateZlib(bytes, dataStart, end));
}
// 明文无页树时逐个对象流试解；命中首个有页数的即返回。越界/畸形抛错由上层折成 -1
function scanObjectStreams(bytes: Uint8Array): number {
  let tried: number = 0;
  let i: number = 0;
  while (i + 5 <= bytes.length) {
    if (bytes[i] !== CH_SLASH || !matchAt(bytes, i, '/Type')) {
      i++;
      continue;
    }
    const typeStart: number = skipWhitespace(bytes, i + 5);
    if (!matchAt(bytes, typeStart, '/ObjStm')) {
      i++;
      continue;
    }
    if (tried >= MAX_OBJSTM) return -1;
    tried++;
    const count: number = inflateObjectStream(bytes, typeStart + 7);
    if (count > 0) return count;
    i = typeStart + 7;
  }
  return -1;
}
// 静态页数替身入口：PDF 字节 → 页数，推不出 -1；畸形输入抛错（调用方负责折成 -1）
export class PdfPageCount {
  static pageCountFromBytes(bytes: Uint8Array): number {
    if (bytes.length === 0) return -1;
    if (hasToken(bytes, '/Encrypt')) return -1;
    const plain: number = countPages(bytes);
    if (plain > 0) return plain;
    const streamed: number = scanObjectStreams(bytes);
    return streamed > 0 ? streamed : -1;
  }
}

export let inflateCalls: number = 0;
export function resetInflateCalls(): void { inflateCalls = 0; }
function inflateZlib(data: Uint8Array, start: number, end: number): Uint8Array {
  inflateCalls++;
  return inflateZlibOrig(data, start, end);
}
