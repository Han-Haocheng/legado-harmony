// 上游 app/src/main/java/io/legado/app/lib/mobi/MobiBook.kt（446 行）逐条转写。
//
// 平台/语言库替身（B 档，登记见 cases/mobi-b5/README.md 与 docs/known-deviations.md）：
//   1. android.util.SparseArray<IndexTag>/SparseArray<String> -> Map<number, IndexTag>/Map<number, string>。
//      可证：数字 key 的 get/set 与缺失键；失效：SparseArray 内部数组布局/GC 行为。
//   2. finalize()（JVM GC 隐式调 close()）-> 删除该钩子，保留显式 close()；失效：GC 触发的隐式关闭时序。
//   3. java.io.InputStream / ByteArrayInputStream -> 本文件导出的 MobiInputStream 接口与 ByteArrayInputStream 类
//      （方法：read()/readBytes(dst)/skip(n)/available()，语义按 Java InputStream/ByteArrayInputStream；失效：mark/reset 等未实现）。
//   4. java.nio.charset.Charset -> 既有产品真源 utils/Charsets.ets 的 CharsetCodec（forName）。
//   5. Kotlin 局部函数 getChildren / 匿名 object InputStream -> 同文件私有方法/类（行为逐字对应）。
//   6. Kotlin String 判空/coercion 无差异；`Map.get` 缺失返回 undefined（Kotlin SparseArray.get 返回 null）。
//   7. 上游 bug 照抄：getTextRecord 的越界条件 `index < 0 && index >= numTextRecords` 恒 false；
//      unknown compression 的文案插值的是 charset 而非 compression。

import { PDBFile, IndexOutOfBoundsException } from './PDBFile';
import type { Decompressor } from './decompress/Decompressor';
import { HuffcdicDecompressor } from './decompress/HuffcdicDecompressor';
import { Lz77Decompressor } from './decompress/Lz77Decompressor';
import { PlainDecompressor } from './decompress/PlainDecompressor';
import { IndexData } from './entities/IndexData';
import { IndexEntry } from './entities/IndexEntry';
import { IndexTag } from './entities/IndexTag';
import { IndxHeader } from './entities/IndxHeader';
import { MobiEntryHeaders } from './entities/MobiEntryHeaders';
import { MobiHeader } from './entities/MobiHeader';
import { MobiMetadata } from './entities/MobiMetadata';
import { NCX } from './entities/NCX';
import { PalmDocHeader } from './entities/PalmDocHeader';
import { Ptagx } from './entities/Ptagx';
import { TOC } from './entities/TOC';
import { TagxHeader } from './entities/TagxHeader';
import { TagxTag } from './entities/TagxTag';
import { byteAnd } from './utils/BitwiseExtensions';
import type { ByteBuffer } from './utils/ByteBuffer';
import { readString, readUInt16Array, readUInt32, readUInt8 } from './utils/ByteBufferExtensions';
import { CharsetCodec, forName } from '../../utils/Charsets';

/** java.io.InputStream 的替身（本域消费面：read()/readBytes/skip/available）。 */
export interface MobiInputStream {
  read(): number;
  readBytes(dst: Uint8Array): number;
  skip(n: number): number;
  available(): number;
}

/** java.io.ByteArrayInputStream 的最小替身（空流占位与文本记录流内部用）。 */
export class ByteArrayInputStream implements MobiInputStream {
  private readonly data: Uint8Array;
  private pos: number = 0;

  constructor(data: Uint8Array) {
    this.data = data;
  }

  read(): number {
    if (this.pos >= this.data.length) {
      return -1;
    }
    const b: number = this.data[this.pos];
    this.pos++;
    return b;
  }

  readBytes(dst: Uint8Array): number {
    if (dst.length === 0) {
      return 0;
    }
    if (this.pos >= this.data.length) {
      return -1;
    }
    const k: number = Math.min(dst.length, this.data.length - this.pos);
    for (let i = 0; i < k; i++) {
      dst[i] = this.data[this.pos + i];
    }
    this.pos += k;
    return k;
  }

  skip(n: number): number {
    const k: number = Math.min(n, this.data.length - this.pos);
    if (k <= 0) {
      return 0;
    }
    this.pos += k;
    return k;
  }

  available(): number {
    return this.data.length - this.pos;
  }
}

function countOneBits(value: number): number {
  let v: number = value;
  let count: number = 0;
  while (v !== 0) {
    v = v & (v - 1);
    count++;
  }
  return count;
}

/** java.util.Collections.binarySearch(List<Int>, Int) 的等价物（未命中返回 -(insertionPoint + 1)）。 */
function binarySearch(list: Array<number>, key: number): number {
  let low: number = 0;
  let high: number = list.length - 1;
  while (low <= high) {
    const mid: number = (low + high) >> 1;
    const midVal: number = list[mid];
    if (midVal < key) {
      low = mid + 1;
    } else if (midVal > key) {
      high = mid - 1;
    } else {
      return mid;
    }
  }
  return -(low + 1);
}

/** Kotlin List.getOrNull(index)。 */
function getOrNull(values: Array<number> | null | undefined, index: number): number | null {
  if (values === null || values === undefined || index < 0 || index >= values.length) {
    return null;
  }
  return values[index];
}

export abstract class MobiBook {
  private readonly pdbFile: PDBFile;
  readonly headers: MobiEntryHeaders;
  private readonly kf8BoundaryOffset: number;
  private readonly resourceStart: number;
  readonly mobi: MobiHeader;
  readonly palmdoc: PalmDocHeader;
  private readonly exth: Map<string, Object>;
  private readonly trailingFlags: number;
  readonly charset: CharsetCodec;
  private readonly decompressor: Decompressor;
  private metadataCache: MobiMetadata | null = null;
  toc: Array<TOC> | null;
  private readonly textRecordOffsets: Array<number>;

  constructor(pdbFile: PDBFile, headers: MobiEntryHeaders, kf8BoundaryOffset: number, resourceStart: number) {
    this.pdbFile = pdbFile;
    this.headers = headers;
    this.kf8BoundaryOffset = kf8BoundaryOffset;
    this.resourceStart = resourceStart;
    this.mobi = headers.mobi;
    this.palmdoc = headers.palmdoc;
    this.exth = headers.exth;
    this.trailingFlags = this.mobi.trailingFlags;
    this.toc = null;
    this.textRecordOffsets = [];

    const encoding: number = this.mobi.encoding;
    if (encoding === 65001) {
      this.charset = forName('UTF-8');
    } else if (encoding === 1252) {
      this.charset = forName('windows-1252');
    } else {
      throw new Error('unknown charset ' + encoding);
    }

    const compression: number = this.palmdoc.compression;
    if (compression === 1) {
      this.decompressor = new PlainDecompressor();
    } else if (compression === 2) {
      this.decompressor = new Lz77Decompressor(Math.max(4096, this.palmdoc.recordSize));
    } else if (compression === 17480) {
      this.decompressor = new HuffcdicDecompressor(this, this.mobi);
    } else {
      // 上游 bug 照抄：文案插值 charset（JVM Charset.toString：UTF-8 / windows-1252）而非 compression。
      const charsetText: string = encoding === 65001 ? 'UTF-8' : 'windows-1252';
      throw new Error('unknown compression ' + charsetText);
    }

    this.buildTextRecordOffsets();
  }

  private exthString(key: string): string | null {
    const value: Object | undefined = this.exth.get(key);
    return typeof value === 'string' ? value as string : null;
  }

  private exthNumber(key: string): number | null {
    const value: Object | undefined = this.exth.get(key);
    return typeof value === 'number' ? value as number : null;
  }

  private exthStringList(key: string): Array<string> | null {
    const value: Object | undefined = this.exth.get(key);
    return Array.isArray(value) ? value as Array<string> : null;
  }

  get metadata(): MobiMetadata {
    if (this.metadataCache === null) {
      const title: string | null = this.exthString('title');
      const creator: Array<string> | null = this.exthStringList('creator');
      const publisher: string | null = this.exthString('publisher');
      const language: string | null = this.exthString('language');
      const date: string | null = this.exthString('date');
      const description: string | null = this.exthString('description');
      const subject: Array<string> | null = this.exthStringList('subject');
      const rights: string | null = this.exthString('rights');
      this.metadataCache = new MobiMetadata(
        String(this.mobi.uid),
        title !== null ? title : this.mobi.title,
        creator !== null ? creator : [],
        publisher !== null ? publisher : '',
        language !== null ? language : this.mobi.languege,
        date !== null ? date : '',
        description !== null ? description : '',
        subject !== null ? subject : [],
        rights !== null ? rights : ''
      );
    }
    return this.metadataCache;
  }

  private buildTextRecordOffsets(): void {
    let offset: number = 0;
    for (let i = 0; i < this.palmdoc.numTextRecords; i++) {
      offset += this.getTextRecord(i).length;
      this.textRecordOffsets.push(offset);
    }
  }

  getRecord(index: number): ByteBuffer {
    return this.pdbFile.getRecordData(this.kf8BoundaryOffset + index);
  }

  getTextRecord(index: number): Uint8Array {
    if (index < 0 && index >= this.palmdoc.numTextRecords) {
      throw new IndexOutOfBoundsException('Text record index out of bounds');
    }
    let content: Uint8Array = this.getRecord(index + 1).array();
    content = this.removeTrailingEntries(content);
    return this.decompressor.decompress(content);
  }

  getTextRecordInputStream(): MobiInputStream {
    return new TextRecordInputStream(this.palmdoc.numTextRecords, this.textRecordOffsets,
      (index: number): Uint8Array => this.getTextRecord(index));
  }

  private removeTrailingEntries(byteArray: Uint8Array): Uint8Array {
    if (this.trailingFlags === 0) {
      return byteArray;
    }
    const multibyte: boolean = (this.trailingFlags & 1) !== 0;
    const numTrailingEntries: number = countOneBits(this.trailingFlags >> 1);
    const lastIndex: number = byteArray.length - 1;
    let extraSize: number = 0;
    for (let i = 0; i < numTrailingEntries; i++) {
      let value: number = 0;
      const from: number = Math.max(0, lastIndex - 4 - extraSize);
      const to: number = Math.max(0, lastIndex - extraSize);
      for (let j = from; j <= to; j++) {
        const byte: number = byteArray[j];
        if ((byte & 0x80) !== 0) {
          value = 0;
        }
        value = ((value << 7) | (byte & 0x7f));
      }
      extraSize += value;
    }
    if (multibyte) {
      const byte: number = byteArray[byteArray.length - 1 - extraSize];
      extraSize += (byte & 3) + 1;
    }
    const end: number = byteArray.length - extraSize;
    const out: Uint8Array = new Uint8Array(end);
    const copy: number = Math.min(end, byteArray.length);
    for (let i = 0; i < copy; i++) {
      out[i] = byteArray[i];
    }
    return out;
  }

  getResource(index: number): ByteBuffer {
    return this.pdbFile.getRecordData(this.resourceStart + index);
  }

  getNCX(): Array<NCX> | null {
    const indxIndex: number = this.mobi.indx;
    if (indxIndex === -1) {
      return null;
    }
    const indexData: IndexData = this.getIndexData(indxIndex);
    const items: Array<NCX> = [];
    for (let index = 0; index < indexData.table.length; index++) {
      const tagMap: Map<number, IndexTag> = indexData.table[index].tagMap;
      const labelTag: IndexTag = tagMap.get(3) as IndexTag;
      const labelKey: number = labelTag.tagValues[0];
      const label: string = indexData.cncx.get(labelKey) as string;
      const posTag: IndexTag | undefined = tagMap.get(6);
      items.push(new NCX(
        index,
        tagValueAt(tagMap, 1),
        tagValueAt(tagMap, 2),
        label,
        tagValueAt(tagMap, 4),
        posTag !== undefined ? posTag.tagValues : null,
        tagValueAt(tagMap, 21),
        tagValueAt(tagMap, 22),
        tagValueAt(tagMap, 23)
      ));
    }

    const parentItemMap: Map<number, Array<NCX>> = new Map<number, Array<NCX>>();
    for (const item of items) {
      const parent: number | null = item.parent;
      if (parent === null) {
        continue;
      }
      let array: Array<NCX> | undefined = parentItemMap.get(parent);
      if (array === undefined) {
        array = [];
        parentItemMap.set(parent, array);
      }
      array.push(item);
    }

    const roots: Array<NCX> = [];
    for (const item of items) {
      if (item.headingLevel === 0) {
        roots.push(this.collectChildren(item, parentItemMap));
      }
    }
    return roots;
  }

  private collectChildren(item: NCX, parentItemMap: Map<number, Array<NCX>>): NCX {
    if (item.firstChild === null) {
      return item;
    }
    const children: Array<NCX> | undefined = parentItemMap.get(item.index);
    if (children === undefined) {
      item.children = null;
      return item;
    }
    const mapped: Array<NCX> = [];
    for (const child of children) {
      mapped.push(this.collectChildren(child, parentItemMap));
    }
    item.children = mapped;
    return item;
  }

  getCover(): Uint8Array | null {
    const coverOffset: number | null = this.exthNumber('coverOffset');
    const thumbnailOffset: number | null = this.exthNumber('thumbnailOffset');

    if (coverOffset !== null && coverOffset !== -1) {
      return this.getResource(coverOffset).array();
    }

    if (thumbnailOffset !== null && thumbnailOffset !== -1) {
      return this.getResource(thumbnailOffset).array();
    }

    return null;
  }

  getIndexData(indxIndex: number): IndexData {
    const indxRecord: ByteBuffer = this.getRecord(indxIndex);
    const indx: IndxHeader = this.readIndxHeader(indxRecord);
    indxRecord.position(indx.length);
    const tagxBuffer: ByteBuffer = indxRecord.slice();
    const tagx: TagxHeader = this.readTagxHeader(tagxBuffer);
    const tagTable: Array<TagxTag> = this.readTagxTags(tagx, tagxBuffer);
    const cncx: Map<number, string> = this.readCncx(indxIndex, indx);

    const table: Array<IndexEntry> = [];

    for (let i = 0; i < indx.numRecords; i++) {
      const indxBuffer: ByteBuffer = this.getRecord(indxIndex + 1 + i);
      const indxHeader: IndxHeader = this.readIndxHeader(indxBuffer);
      const idxt: Array<number> = this.readIdxt(indxBuffer, indxHeader);
      for (let j = 0; j < indxHeader.numRecords; j++) {
        const idxtOffset: number = idxt[j];
        const entry: IndexEntry = this.readIndexEntry(indxBuffer, tagx, tagTable, idxtOffset);
        table.push(entry);
      }
    }

    return new IndexData(table, cncx);
  }

  private readIndexEntry(indxBuffer: ByteBuffer, tagx: TagxHeader, tagTable: Array<TagxTag>,
    idxtOffset: number): IndexEntry {
    const array: Uint8Array = indxBuffer.array();

    const len: number = readUInt8(indxBuffer, idxtOffset);
    const label: string = readString(indxBuffer, idxtOffset + 1, len);

    const ptagxs: Array<Ptagx> = [];
    const startPos: number = idxtOffset + 1 + len;
    let controlByteIndex: number = 0;
    let pos: number = startPos + tagx.numControlBytes;

    for (const tag of tagTable) {
      if (tag.controlByte === 1) {
        controlByteIndex++;
        continue;
      }
      const offset: number = startPos + controlByteIndex;
      let value: number = byteAnd(readUInt8(indxBuffer, offset), tag.bitmask);
      if (value === tag.bitmask) {
        if (countOneBits(tag.bitmask) > 1) {
          let v: number = 0;
          const end: number = Math.min(pos + 4, array.length);
          for (let a = pos; a < end; a++) {
            const byte: number = array[a];
            v = ((v << 7) | (byte & 0x7f));
            pos++;
            if ((byte & 0x80) !== 0) {
              break;
            }
          }
          ptagxs.push(new Ptagx(tag.tag, tag.numValues, null, v));
        } else {
          ptagxs.push(new Ptagx(tag.tag, tag.numValues, 1, null));
        }
      } else {
        let mask: number = tag.bitmask;
        while ((mask & 1) === 0) {
          mask = mask >> 1;
          value = value >> 1;
        }
        ptagxs.push(new Ptagx(tag.tag, tag.numValues, value, null));
      }
    }

    const tags: Array<IndexTag> = [];
    const tagMap: Map<number, IndexTag> = new Map<number, IndexTag>();

    for (const ptagx of ptagxs) {
      const values: Array<number> = [];
      if (ptagx.valueCount !== null) {
        const times: number = ptagx.valueCount * ptagx.tagValueCount;
        for (let r = 0; r < times; r++) {
          let v: number = 0;
          const end: number = Math.min(pos + 4, array.length);
          for (let a = pos; a < end; a++) {
            const byte: number = array[a];
            v = ((v << 7) | (byte & 0x7f));
            pos++;
            if ((byte & 0x80) !== 0) {
              break;
            }
          }
          values.push(v);
        }
      } else {
        const valueBytes: number = ptagx.valueBytes as number;
        let count: number = 0;
        while (count < valueBytes) {
          let v: number = 0;
          const end: number = Math.min(pos + 4, array.length);
          for (let a = pos; a < end; a++) {
            const byte: number = array[a];
            v = ((v << 7) | (byte & 0x7f));
            pos++;
            count++;
            if ((byte & 0x80) !== 0) {
              break;
            }
          }
          values.push(v);
        }
      }
      const tag: IndexTag = new IndexTag(ptagx.tag, values);
      tags.push(tag);
      tagMap.set(tag.tagId, tag);
    }

    return new IndexEntry(label, tags, tagMap);
  }

  private readIdxt(buffer: ByteBuffer, indxHeader: IndxHeader): Array<number> {
    return readUInt16Array(buffer, indxHeader.idxt + 4, indxHeader.numRecords);
  }

  private readTagxTags(tagx: TagxHeader, tagxBuffer: ByteBuffer): Array<TagxTag> {
    const numTags: number = Math.trunc((tagx.length - 12) / 4);
    const tags: Array<TagxTag> = [];
    tagxBuffer.position(12);
    for (let i = 0; i < numTags; i++) {
      const tag: number = readUInt8(tagxBuffer);
      const numValues: number = readUInt8(tagxBuffer);
      const bitmask: number = readUInt8(tagxBuffer);
      const controlByte: number = readUInt8(tagxBuffer);
      tags.push(new TagxTag(tag, numValues, bitmask, controlByte));
    }
    return tags;
  }

  private readCncx(indxIndex: number, indx: IndxHeader): Map<number, string> {
    const cncx: Map<number, string> = new Map<number, string>();
    let cncxRecordOffset: number = 0;
    for (let i = 0; i < indx.numCncx; i++) {
      const record: ByteBuffer = this.getRecord(indxIndex + indx.numRecords + i + 1);
      const array: Uint8Array = record.array();
      let pos: number = 0;
      while (pos < array.length) {
        const index: number = pos;
        let value: number = 0;
        let length: number = 0;
        const end: number = Math.min(pos + 4, array.length);
        for (let a = pos; a < end; a++) {
          const byte: number = array[a];
          value = ((value << 7) | (byte & 0x7f));
          length++;
          if ((byte & 0x80) !== 0) {
            break;
          }
        }
        pos += length;
        const result: string = readString(record, pos, value, this.charset);
        pos += value;
        cncx.set(cncxRecordOffset + index, result);
      }
      cncxRecordOffset += 0x10000;
    }

    return cncx;
  }

  private readIndxHeader(indx: ByteBuffer): IndxHeader {
    const magic: string = readString(indx, 0, 4);
    if (magic !== 'INDX') {
      throw new Error('Invalid INDX record');
    }
    const length: number = readUInt32(indx, 4);
    const type: number = readUInt32(indx, 8);
    const idxt: number = readUInt32(indx, 20);
    const numRecords: number = readUInt32(indx, 24);
    const encoding: number = readUInt32(indx, 28);
    const language: number = readUInt32(indx, 32);
    const total: number = readUInt32(indx, 36);
    const ordt: number = readUInt32(indx, 40);
    const ligt: number = readUInt32(indx, 44);
    const numLigt: number = readUInt32(indx, 48);
    const numCncx: number = readUInt32(indx, 52);

    return new IndxHeader(
      magic, length, type, idxt, numRecords, encoding, language, total, ordt,
      ligt, numLigt, numCncx
    );
  }

  private readTagxHeader(buffer: ByteBuffer): TagxHeader {
    const magic: string = readString(buffer, 0, 4);
    if (magic !== 'TAGX') {
      throw new Error('Invalid INDX record');
    }
    const length: number = readUInt32(buffer, 4);
    const numControlBytes: number = readUInt32(buffer, 8);

    return new TagxHeader(magic, length, numControlBytes);
  }

  close(): void {
    this.pdbFile.close();
  }
}

/** tagMap[tagId]?.tagValues?.getOrNull(index)。 */
function tagValueAt(tagMap: Map<number, IndexTag>, tagId: number): number | null {
  const tag: IndexTag | undefined = tagMap.get(tagId);
  if (tag === undefined) {
    return null;
  }
  return getOrNull(tag.tagValues, 0);
}

/** 上游 getTextRecordInputStream() 的匿名 InputStream 子类。 */
class TextRecordInputStream implements MobiInputStream {
  private readonly numTextRecords: number;
  private readonly textRecordOffsets: Array<number>;
  private readonly loadRecord: (index: number) => Uint8Array;
  private index: number = -1;
  private bis: ByteArrayInputStream = new ByteArrayInputStream(new Uint8Array(0));
  private availableBytes: number;
  private pos: number = 0;

  constructor(numTextRecords: number, textRecordOffsets: Array<number>,
    loadRecord: (index: number) => Uint8Array) {
    this.numTextRecords = numTextRecords;
    this.textRecordOffsets = textRecordOffsets;
    this.loadRecord = loadRecord;
    if (textRecordOffsets.length === 0) {
      throw new Error('List is empty.');
    }
    this.availableBytes = textRecordOffsets[textRecordOffsets.length - 1];
  }

  read(): number {
    if (this.index >= this.numTextRecords) {
      return -1;
    }

    if (this.bis.available() === 0) {
      this.index++;
      if (this.index >= this.numTextRecords) {
        return -1;
      }
      this.bis = new ByteArrayInputStream(this.loadRecord(this.index));
    }

    const b: number = this.bis.read();

    this.availableBytes--;
    this.pos++;

    return b;
  }

  readBytes(dst: Uint8Array): number {
    if (dst.length === 0) {
      return 0;
    }
    let count: number = 0;
    while (count < dst.length) {
      const b: number = this.read();
      if (b === -1) {
        break;
      }
      dst[count] = b;
      count++;
    }
    return count === 0 ? -1 : count;
  }

  skip(n: number): number {
    if (n === 0) {
      return 0;
    }

    const n1: number = Math.min(this.availableBytes, Math.trunc(n));

    if (n1 < this.bis.available()) {
      this.bis.skip(n1);

      this.availableBytes -= n1;
      this.pos += n1;

      return n1;
    }

    const bIndex: number = binarySearch(this.textRecordOffsets, this.pos + n1);
    this.index = Math.abs(bIndex + 1);

    this.bis = new ByteArrayInputStream(this.loadRecord(this.index));

    const offset: number = this.index - 1 >= 0 && this.index - 1 < this.textRecordOffsets.length
      ? this.textRecordOffsets[this.index - 1] : 0;
    this.bis.skip(this.pos + n1 - offset);

    this.availableBytes -= n1;
    this.pos += n1;

    return n1;
  }

  available(): number {
    return this.availableBytes;
  }
}
