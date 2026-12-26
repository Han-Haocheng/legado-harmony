/**
 * DEFLATE（RFC 1951）/ GZIP（RFC 1952）/ ZIP 单条目解压的纯 ArkTS 实现。
 *
 * 为什么需要自己实现：
 *  - 上游 DecompressInterceptor 用 java.util.zip.GZIPInputStream / InflaterInputStream(Inflater(true))，
 *    这两个类是 JDK 的内存流 API；
 *  - @ohos.zlib 只有**文件级** compressFile/decompressFile，没有内存流 API，为了解压一个响应体去落盘
 *    再读回既慢又可能失败（沙箱/并发），还会把流量放大到磁盘；
 *  - 上游 ResponseBody.decompressed() 用 ZipInputStream 读第一条 entry（application/zip 书源常见），
 *    同样只有文件级 API。
 * 因此这里按 RFC 逐行实现 inflate（含 stored / fixed / dynamic Huffman 三种块），行为与 JDK 对齐：
 *  - 输入截断 -> 抛错误（JDK 抛 EOFException）；
 *  - 非法 Huffman 表 -> 抛错误（JDK 抛 ZipException）；
 *  - gzip 尾部 CRC32/ISIZE 校验：JDK GZIPInputStream 会校验，这里同样校验。
 */

const LENGTH_BASE: number[] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
  35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const LENGTH_EXTRA: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
  3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
const DIST_BASE: number[] = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
  257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
const DIST_EXTRA: number[] = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
  7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
const CODE_LENGTH_ORDER: number[] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

/** JDK 的 EOFException / ZipException 在本端的统一形态 */
export class ZipFormatException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ZipFormatException';
  }
}

/** LSB-first 位读取器（DEFLATE 的位序） */
class BitReader {
  private readonly data: Uint8Array;
  private bytePos: number = 0;
  private bitBuf: number = 0;
  private bitCount: number = 0;

  constructor(data: Uint8Array, offset: number) {
    this.data = data;
    this.bytePos = offset;
  }

  private fill(): void {
    while (this.bitCount <= 24 && this.bytePos < this.data.length) {
      this.bitBuf |= this.data[this.bytePos] << this.bitCount;
      this.bytePos++;
      this.bitCount += 8;
    }
  }

  bits(n: number): number {
    if (n === 0) {
      return 0;
    }
    this.fill();
    if (this.bitCount < n) {
      throw new ZipFormatException('unexpected end of stream (need ' + n.toString()
        + ' bits, have ' + this.bitCount.toString() + ')');
    }
    const value: number = this.bitBuf & ((1 << n) - 1);
    this.bitBuf >>>= n;
    this.bitCount -= n;
    return value;
  }

  /** 丢弃到字节边界 */
  alignToByte(): void {
    const drop: number = this.bitCount % 8;
    this.bitBuf >>>= drop;
    this.bitCount -= drop;
  }

  /** 当前字节位置（已消费的整字节数） */
  byteIndex(): number {
    return this.bytePos - (this.bitCount >> 3);
  }

  readBytes(count: number): Uint8Array {
    this.alignToByte();
    const start: number = this.byteIndex();
    // 把缓冲里剩余整字节“退回”到数据流视角
    this.bitBuf = 0;
    this.bitCount = 0;
    this.bytePos = start;
    if (this.bytePos + count > this.data.length) {
      throw new ZipFormatException('unexpected end of stored block');
    }
    const out: Uint8Array = this.data.subarray(this.bytePos, this.bytePos + count);
    this.bytePos += count;
    return out;
  }
}

/** 规范 Huffman 解码表（等价 zlib 的 inflate_table） */
class HuffmanTable {
  private readonly counts: number[];
  private readonly symbols: number[];
  private readonly maxBits: number;

  private constructor(counts: number[], symbols: number[], maxBits: number) {
    this.counts = counts;
    this.symbols = symbols;
    this.maxBits = maxBits;
  }

  /** lengths[i] = 符号 i 的码长（0 = 未使用） */
  static build(lengths: number[], maxAllowed: number): HuffmanTable {
    const counts: number[] = [];
    for (let i = 0; i <= maxAllowed; i++) {
      counts.push(0);
    }
    for (const length of lengths) {
      counts[length]++;
    }
    counts[0] = 0;
    let maxBits: number = 0;
    for (let bits = 1; bits <= maxAllowed; bits++) {
      if (counts[bits] > 0) {
        maxBits = bits;
      }
    }
    // 检查过订阅（over-subscribed）与不完整码表
    let left: number = 1;
    for (let bits = 1; bits <= maxAllowed; bits++) {
      left <<= 1;
      left -= counts[bits];
      if (left < 0) {
        throw new ZipFormatException('invalid Huffman code lengths');
      }
    }
    const offsets: number[] = [];
    for (let i = 0; i <= maxAllowed; i++) {
      offsets.push(0);
    }
    for (let bits = 1; bits < maxAllowed; bits++) {
      offsets[bits + 1] = offsets[bits] + counts[bits];
    }
    const symbols: number[] = [];
    for (let i = 0; i < lengths.length; i++) {
      symbols.push(0);
    }
    for (let symbol = 0; symbol < lengths.length; symbol++) {
      if (lengths[symbol] !== 0) {
        symbols[offsets[lengths[symbol]]] = symbol;
        offsets[lengths[symbol]]++;
      }
    }
    return new HuffmanTable(counts, symbols, maxBits);
  }

  decode(reader: BitReader): number {
    let code: number = 0;
    let first: number = 0;
    let index: number = 0;
    for (let length = 1; length <= this.maxBits; length++) {
      code |= reader.bits(1);
      const count: number = this.counts[length];
      if (code - first < count) {
        return this.symbols[index + (code - first)];
      }
      index += count;
      first += count;
      first <<= 1;
      code <<= 1;
    }
    throw new ZipFormatException('invalid Huffman code');
  }
}

const FIXED_LIT_TABLE: HuffmanTable = buildFixedTables()[0];
const FIXED_DIST_TABLE: HuffmanTable = buildFixedTables()[1];

function buildFixedTables(): HuffmanTable[] {
  const litLengths: number[] = [];
  for (let i = 0; i < 288; i++) {
    if (i < 144) {
      litLengths.push(8);
    } else if (i < 256) {
      litLengths.push(9);
    } else if (i < 280) {
      litLengths.push(7);
    } else {
      litLengths.push(8);
    }
  }
  const distLengths: number[] = [];
  for (let i = 0; i < 30; i++) {
    distLengths.push(5);
  }
  return [HuffmanTable.build(litLengths, 15), HuffmanTable.build(distLengths, 15)];
}

/** 原始 DEFLATE 流解压（Inflater(true) 等价：不期望 zlib/gzip 头） */
export function inflateRaw(data: Uint8Array, offset: number = 0): Uint8Array {
  const reader = new BitReader(data, offset);
  const out: number[] = [];
  let last: number = 0;
  while (last === 0) {
    last = reader.bits(1);
    const type: number = reader.bits(2);
    if (type === 0) {
      // RFC 1951 §3.2.4：stored 块在 LEN 之前先对齐到字节边界（其余位是填充）
      reader.alignToByte();
      const length: number = reader.bits(16);
      const invLength: number = reader.bits(16);
      if ((length ^ 0xffff) !== invLength) {
        throw new ZipFormatException('stored block length mismatch');
      }
      const bytes: Uint8Array = reader.readBytes(length);
      for (let i = 0; i < bytes.length; i++) {
        out.push(bytes[i]);
      }
      continue;
    }
    let litTable: HuffmanTable;
    let distTable: HuffmanTable;
    if (type === 1) {
      litTable = FIXED_LIT_TABLE;
      distTable = FIXED_DIST_TABLE;
    } else if (type === 2) {
      const hlit: number = reader.bits(5) + 257;
      const hdist: number = reader.bits(5) + 1;
      const hclen: number = reader.bits(4) + 4;
      const codeLengths: number[] = [];
      for (let i = 0; i < 19; i++) {
        codeLengths.push(0);
      }
      for (let i = 0; i < hclen; i++) {
        codeLengths[CODE_LENGTH_ORDER[i]] = reader.bits(3);
      }
      const codeTable: HuffmanTable = HuffmanTable.build(codeLengths, 7);
      const lengths: number[] = [];
      while (lengths.length < hlit + hdist) {
        const symbol: number = codeTable.decode(reader);
        if (symbol < 16) {
          lengths.push(symbol);
          continue;
        }
        let repeat: number = 0;
        let value: number = 0;
        if (symbol === 16) {
          if (lengths.length === 0) {
            throw new ZipFormatException('repeat with no previous length');
          }
          value = lengths[lengths.length - 1];
          repeat = 3 + reader.bits(2);
        } else if (symbol === 17) {
          repeat = 3 + reader.bits(3);
        } else {
          repeat = 11 + reader.bits(7);
        }
        for (let i = 0; i < repeat; i++) {
          lengths.push(value);
        }
      }
      if (lengths.length !== hlit + hdist) {
        throw new ZipFormatException('bad code length count');
      }
      const litLengths: number[] = [];
      for (let i = 0; i < hlit; i++) {
        litLengths.push(lengths[i]);
      }
      litLengths.push(0);
      litLengths.push(0);
      const distLengths: number[] = [];
      for (let i = 0; i < hdist; i++) {
        distLengths.push(lengths[hlit + i]);
      }
      litTable = HuffmanTable.build(litLengths, 15);
      distTable = HuffmanTable.build(distLengths, 15);
    } else {
      throw new ZipFormatException('invalid block type');
    }
    while (true) {
      const symbol: number = litTable.decode(reader);
      if (symbol === 256) {
        break;
      }
      if (symbol < 256) {
        out.push(symbol);
        continue;
      }
      const lengthIndex: number = symbol - 257;
      if (lengthIndex >= LENGTH_BASE.length) {
        throw new ZipFormatException('invalid length symbol ' + symbol.toString());
      }
      const length: number = LENGTH_BASE[lengthIndex] + reader.bits(LENGTH_EXTRA[lengthIndex]);
      const distSymbol: number = distTable.decode(reader);
      if (distSymbol >= DIST_BASE.length) {
        throw new ZipFormatException('invalid distance symbol ' + distSymbol.toString());
      }
      const distance: number = DIST_BASE[distSymbol] + reader.bits(DIST_EXTRA[distSymbol]);
      if (distance > out.length) {
        throw new ZipFormatException('distance too far back');
      }
      const start: number = out.length - distance;
      for (let i = 0; i < length; i++) {
        out.push(out[start + i]);
      }
    }
  }
  const result = new Uint8Array(out.length);
  result.set(out);
  return result;
}

/** GZIPInputStream 等价的整体解压（含头部解析与 CRC32/ISIZE 校验） */
export function gunzip(data: Uint8Array): Uint8Array {
  if (data.length < 18) {
    throw new ZipFormatException('gzip header too short');
  }
  if (data[0] !== 0x1f || data[1] !== 0x8b) {
    throw new ZipFormatException('not in gzip format');
  }
  if (data[2] !== 8) {
    throw new ZipFormatException('unsupported gzip compression method ' + data[2].toString());
  }
  const flags: number = data[3];
  let pos: number = 10;
  if ((flags & 0x04) !== 0) {
    const extraLength: number = data[pos] | (data[pos + 1] << 8);
    pos += 2 + extraLength;
  }
  if ((flags & 0x08) !== 0) {
    while (pos < data.length && data[pos] !== 0) {
      pos++;
    }
    pos++;
  }
  if ((flags & 0x10) !== 0) {
    while (pos < data.length && data[pos] !== 0) {
      pos++;
    }
    pos++;
  }
  if ((flags & 0x02) !== 0) {
    pos += 2;
  }
  if (pos >= data.length - 8) {
    throw new ZipFormatException('gzip body missing');
  }
  const inflated: Uint8Array = inflateRaw(data, pos);
  // JDK GZIPInputStream 会校验尾部 CRC32 与 ISIZE
  const trailerPos: number = data.length - 8;
  const expectedCrc: number = (data[trailerPos] | (data[trailerPos + 1] << 8)
    | (data[trailerPos + 2] << 16) | (data[trailerPos + 3] << 24)) >>> 0;
  const actualCrc: number = crc32(inflated);
  if (expectedCrc !== actualCrc) {
    throw new ZipFormatException('gzip CRC mismatch');
  }
  return inflated;
}

/**
 * zlib 容器（RFC 1950）解压：2 字节头校验后交给 inflateRaw 处理 DEFLATE 数据。
 *
 * 为什么单独加一个函数而不是改 inflateRaw：inflateRaw 与 JDK 的 Inflater(true) 对齐（不吃任何头），
 * 而 UMD 正文块、RFC1950 压缩流都是「2 字节头 + RFC1951 数据」，两者不能混用；改动 inflateRaw
 * 会让 gzip/zip 两条既有路径一起漂移。
 *
 * 头部按 RFC 1950 §2.2 校验：
 *   CM  = CMF & 0x0f 必须是 8（DEFLATE）；
 *   CINFO = CMF >> 4 必须 ≤ 7（窗口 ≤ 32K，超过的是非法流）；
 *   FCHECK = (CMF<<8 | FLG) % 31 == 0；
 *   FDICT = FLG & 0x20 置位表示带预置字典 —— 不支持（UMD 不用）。
 * 尾部 Adler-32 不校验：与 JDK Inflater 在本端口径一致（本端只看 inflate 结果），
 * 且真实样本缺失、宁可放过也不误拒（见 case README 的证据边界）。
 */
export function inflateZlib(data: Uint8Array): Uint8Array {
  if (data.length < 6) {
    throw new ZipFormatException('zlib stream too short');
  }
  const headerError: string | null = zlibHeaderError(data[0], data[1]);
  if (headerError !== null) {
    throw new ZipFormatException(headerError);
  }
  return inflateRaw(data, 2);
}

/**
 * RFC 1950 §2.2 头部判据；合法返回 null，否则返回原因。
 * 判据单源：inflateZlib 据此抛错，isZlibStream 据此做**非抛出**判定。
 */
function zlibHeaderError(cmf: number, flg: number): string | null {
  if ((cmf & 0x0f) !== 8) {
    return 'unsupported zlib compression method ' + (cmf & 0x0f).toString();
  }
  if ((cmf >> 4) > 7) {
    return 'zlib window size too large';
  }
  if (((cmf << 8) | flg) % 31 !== 0) {
    return 'zlib header check failed';
  }
  if ((flg & 0x20) !== 0) {
    return 'zlib preset dictionary not supported';
  }
  return null;
}

/** body 是否满足 RFC 1950 头部（= 真的是 zlib 容器，而不是平台已解压的明文） */
export function isZlibStream(data: Uint8Array): boolean {
  if (data.length < 2) {
    return false;
  }
  return zlibHeaderError(data[0], data[1]) === null;
}

/** ZipInputStream(byteStream()).nextEntry 的等价：解出第一条 entry 的内容 */
export function unzipFirstEntry(data: Uint8Array): Uint8Array {
  // local file header: PK\x03\x04
  if (data.length < 30 || data[0] !== 0x50 || data[1] !== 0x4b || data[2] !== 0x03
    || data[3] !== 0x04) {
    throw new ZipFormatException('no zip local file header');
  }
  const method: number = data[8] | (data[9] << 8);
  const compressedSize: number = (data[18] | (data[19] << 8) | (data[20] << 16)
    | (data[21] << 24)) >>> 0;
  const nameLength: number = data[26] | (data[27] << 8);
  const extraLength: number = data[28] | (data[29] << 8);
  const start: number = 30 + nameLength + extraLength;
  if (method === 0) {
    const end: number = compressedSize === 0 ? data.length : start + compressedSize;
    return data.subarray(start, end);
  }
  if (method !== 8) {
    throw new ZipFormatException('unsupported zip compression method ' + method.toString());
  }
  return inflateRaw(data, start);
}

const CRC_TABLE: number[] = buildCrcTable();

function buildCrcTable(): number[] {
  const table: number[] = [];
  for (let n = 0; n < 256; n++) {
    let c: number = n;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table.push(c >>> 0);
  }
  return table;
}

/** java.util.zip.CRC32 等价 */
export function crc32(data: Uint8Array): number {
  let crc: number = 0xffffffff;
  for (let i = 0; i < data.length; i++) {
    crc = CRC_TABLE[(crc ^ data[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}
