// 上游 app/src/main/java/io/legado/app/lib/mobi/decompress/HuffcdicDecompressor.kt（133 行）逐条转写。
//
// 差异（逐条）：
//   1. java.io.ByteArrayOutputStream -> 本文件内 chunks 数组拼接（输出字节一致）。
//   2. Kotlin Long -> bigint（位宽/算术右移语义一致；仅本文件内部的 HUFF 位流与码表比较使用）。
//   3. Magic 错时上游 error(...) 抛 IllegalStateException，本端 throw new Error(同文案)。
//   4. `dictionary` 为 CDICEntry 列表，CDICEntry 的可变字段 data/decompressed 逐字对应。

import type { MobiBook } from '../MobiBook';
import type { MobiHeader } from '../entities/MobiHeader';
import { CDICEntry } from './CDICData';
import type { Decompressor } from './Decompressor';
import { ByteBuffer } from '../utils/ByteBuffer';
import { readIntArray, readString, readUInt16, readUInt32 } from '../utils/ByteBufferExtensions';
import { byteAnd } from '../utils/BitwiseExtensions';

export class HuffcdicDecompressor implements Decompressor {
  private readonly magic: string;
  private readonly offset1: number;
  private readonly offset2: number;
  private readonly table1: Array<number>;
  private readonly mincodeTable: Array<bigint>;
  private readonly maxcodeTable: Array<bigint>;
  private readonly dictionary: Array<CDICEntry> = [];

  constructor(mobiBook: MobiBook, mobiHeader: MobiHeader) {
    const huff: ByteBuffer = mobiBook.getRecord(mobiHeader.huffcdic);
    this.magic = readString(huff, 0, 4);
    if (this.magic !== 'HUFF') {
      throw new Error('Invalid HUFF record');
    }
    this.offset1 = readUInt32(huff, 8);
    this.offset2 = readUInt32(huff, 12);
    this.table1 = readIntArray(huff, this.offset1, 256);

    const mincodeTable: Array<bigint> = new Array<bigint>(33).fill(BigInt(0));
    const maxcodeTable: Array<bigint> = new Array<bigint>(33).fill(BigInt(0));

    huff.position(this.offset2);

    for (let i = 1; i <= 32; i++) {
      const mincode: bigint = BigInt(readUInt32(huff));
      const maxcode: bigint = BigInt(readUInt32(huff));
      mincodeTable[i] = mincode << BigInt(32 - i);
      maxcodeTable[i] = ((maxcode + BigInt(1)) << BigInt(32 - i)) - BigInt(1);
    }
    this.mincodeTable = mincodeTable;
    this.maxcodeTable = maxcodeTable;

    for (let i = 1; i < mobiHeader.numHuffcdic; i++) {
      const record: ByteBuffer = mobiBook.getRecord(mobiHeader.huffcdic + i);
      const magic: string = readString(record, 0, 4);
      if (magic !== 'CDIC') {
        throw new Error('Invalid CDIC record');
      }
      const length: number = readUInt32(record, 4);
      const numEntries: number = readUInt32(record, 8);
      const codeLength: number = readUInt32(record, 12);

      const n: number = Math.min(1 << codeLength, numEntries - this.dictionary.length);

      record.position(length);
      const buffer: ByteBuffer = record.slice();
      for (let j = 0; j < n; j++) {
        const offset: number = readUInt16(buffer, j * 2);
        const x: number = readUInt16(buffer, offset);
        const len: number = x & 0x7fff;
        const decompressed: boolean = (x & 0x8000) !== 0;
        const data: Uint8Array = new Uint8Array(len);
        buffer.position(offset + 2);
        buffer.getBytes(data);
        this.dictionary.push(new CDICEntry(data, decompressed));
      }
    }
  }

  decompress(data: Uint8Array): Uint8Array {
    const chunks: Array<Uint8Array> = [];
    let total: number = 0;
    const buffer: ByteBuffer = ByteBuffer.wrap(data);

    let bitsleft: number = data.length * 8;
    let pos: number = 0;
    let x: bigint = this.readUIntX(buffer, pos, 8);
    let bitcount: number = 32;

    while (true) {
      if (bitcount <= 0) {
        pos += 4;
        x = this.readUIntX(buffer, pos, 8);
        bitcount += 32;
      }

      const code: bigint = (x >> BigInt(bitcount)) & BigInt(0xFFFFFFFF);
      const top: number = Number(code >> BigInt(24));
      const t1: number = this.table1[top];
      let codelen: number = t1 & 0x1f;
      let maxcode: bigint = ((BigInt(t1) >> BigInt(8)) + BigInt(1)) << BigInt(32 - codelen);
      maxcode = maxcode - BigInt(1);

      if ((t1 & 0x80) === 0) {
        while (code < this.mincodeTable[codelen]) {
          codelen++;
        }
        maxcode = this.maxcodeTable[codelen];
      }

      bitcount -= codelen;
      bitsleft -= codelen;

      if (bitsleft < 0) {
        break;
      }

      const index: bigint = (maxcode - code) >> BigInt(32 - codelen);
      const entry: CDICEntry = this.dictionary[Number(index)];
      if (!entry.decompressed) {
        entry.data = this.decompress(entry.data);
        entry.decompressed = true;
      }

      chunks.push(entry.data);
      total += entry.data.length;
    }

    const out: Uint8Array = new Uint8Array(total);
    let at: number = 0;
    for (const chunk of chunks) {
      out.set(chunk, at);
      at += chunk.length;
    }
    return out;
  }

  private readUIntX(buffer: ByteBuffer, offset: number, maxlen: number): bigint {
    buffer.position(offset);
    let value: bigint = BigInt(0);
    let i: number = maxlen;
    let bytesLeft: number = buffer.limit() - buffer.position();
    while (i-- > 0 && bytesLeft-- > 0) {
      value = value | (BigInt(byteAnd(buffer.get(), 0xFF)) << BigInt(i * 8));
    }
    return value;
  }
}
