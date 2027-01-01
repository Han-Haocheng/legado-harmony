// 上游 app/src/main/java/io/legado/app/lib/mobi/KF8Book.kt（289 行）逐条转写。
//
// 语言库/平台替身（登记见 cases/mobi-b6/README.md 与 docs/known-deviations.md）：
//   1. java.nio.ByteBuffer -> 既有产品真源 utils/ByteBuffer.ets（B1/B5 替身；本文件只用 position/readString/readUInt32）。
//   2. java.util.Locale.ROOT + Int.toString(radix) + padStart -> toString(32).toUpperCase().padStart（ASCII 数字/字母，与 JVM 同值）。
//   3. Kotlin String.substringAfter/toIntOrNull/toInt(radix)/ByteArray.copyInto -> 本文件底部同语义 helper。
//   4. Kotlin List.filter/slice/sumOf/withIndex/fold/map -> 同文件循环展开（顺序与 Kotlin 标准库一致）。
//   5. Kotlin String(bytes, charset) -> CharsetCodec.decode(bytes)（既有产品真源）。
//   6. 上游 readFdstTable 的 catch 里 e.printStackTrace() -> 本端静默（仅 stderr 日志差异，不改字段状态）。
//   7. 上游 `headers.kf8!!` 的 NPE -> 本端 throw new Error('null')（异常类型名差异）。

import { MobiBook } from './MobiBook';
import { PDBFile } from './PDBFile';
import type { ByteBuffer } from './utils/ByteBuffer';
import { readString, readUInt32 } from './utils/ByteBufferExtensions';
import { FdstHeader } from './entities/FdstHeader';
import { Fragment } from './entities/Fragment';
import { IndexData } from './entities/IndexData';
import { IndexEntry } from './entities/IndexEntry';
import { IndexTag } from './entities/IndexTag';
import { KF8Header } from './entities/KF8Header';
import { KF8Pos } from './entities/KF8Pos';
import { KF8Resource } from './entities/KF8Resource';
import { KF8Section } from './entities/KF8Section';
import { MobiEntryHeaders } from './entities/MobiEntryHeaders';
import { NCX } from './entities/NCX';
import { Skeleton } from './entities/Skeleton';
import { TOC } from './entities/TOC';

/** Kotlin String.substringAfter(delimiter)（缺失分隔符返回原串）。 */
function substringAfter(value: string, delimiter: string): string {
  const index: number = value.indexOf(delimiter);
  if (index === -1) {
    return value;
  }
  return value.substring(index + delimiter.length);
}

/** Kotlin String.toIntOrNull()：可选正负号 + 十进制数字，Int 范围之外返回 null。 */
function toIntOrNull(value: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(value)) {
    return null;
  }
  const parsed: number = Number(value);
  if (!Number.isInteger(parsed) || parsed < -2147483648 || parsed > 2147483647) {
    return null;
  }
  return parsed === 0 ? 0 : parsed;
}

/** Kotlin String.toInt()（十进制；失败抛错）。 */
function toIntStrict(value: string): number {
  const parsed: number | null = toIntOrNull(value);
  if (parsed === null) {
    throw new Error('For input string: "' + value + '"');
  }
  return parsed;
}

/** Kotlin String.toInt(32)：ASCII 数字/大小写字母按 32 进制解析，可选符号；非法/溢出抛错。 */
function parseIntRadix32(value: string): number {
  if (value.length === 0) {
    throw new Error('For input string: "' + value + '"');
  }
  let index: number = 0;
  let negative: boolean = false;
  const first: string = value.charAt(0);
  if (first === '-') {
    negative = true;
    index = 1;
  } else if (first === '+') {
    index = 1;
  }
  if (index >= value.length) {
    throw new Error('For input string: "' + value + '"');
  }
  let result: number = 0;
  for (; index < value.length; index++) {
    const code: number = value.charCodeAt(index);
    let digit: number = -1;
    if (code >= 48 && code <= 57) {
      digit = code - 48;
    } else if (code >= 65 && code <= 86) {
      digit = code - 65 + 10;
    } else if (code >= 97 && code <= 118) {
      digit = code - 97 + 10;
    }
    if (digit === -1) {
      throw new Error('For input string: "' + value + '"');
    }
    result = result * 32 + digit;
    if (result > 2147483648) {
      throw new Error('For input string: "' + value + '"');
    }
  }
  const signed: number = negative ? -result : result;
  if (signed < -2147483648 || signed > 2147483647) {
    throw new Error('For input string: "' + value + '"');
  }
  return signed === 0 ? 0 : signed;
}

/** Kotlin ByteArray.copyInto(destination, destinationOffset, startIndex, endIndex)（System.arraycopy/memmove 语义）。 */
function copyBytes(src: Uint8Array, dest: Uint8Array, destinationOffset: number, startIndex: number,
  endIndex: number): void {
  const length: number = endIndex - startIndex;
  if (length <= 0) {
    return;
  }
  if (src === dest && destinationOffset > startIndex) {
    for (let i = length - 1; i >= 0; i--) {
      dest[destinationOffset + i] = src[startIndex + i];
    }
  } else {
    for (let i = 0; i < length; i++) {
      dest[destinationOffset + i] = src[startIndex + i];
    }
  }
}

/**
 * Kindle Format 8 Book
 */
export class KF8Book extends MobiBook {
  private fdstTableStarts: Array<number> | null = null;
  private fdstTableEnds: Array<number> | null = null;
  private skelTable: Array<Skeleton> = [];
  private fragTable: Array<Fragment> = [];
  private readonly kf8: KF8Header;
  sections: Array<KF8Section> = [];
  sectionIdMap: Map<number, Array<TOC>> = new Map<number, Array<TOC>>();

  constructor(pdbFile: PDBFile, headers: MobiEntryHeaders, kf8BoundaryOffset: number, resourceStart: number) {
    super(pdbFile, headers, kf8BoundaryOffset, resourceStart);
    const kf8Header: KF8Header | null = headers.kf8;
    if (kf8Header === null) {
      throw new Error('null');
    }
    this.kf8 = kf8Header;
    this.readFdstTable();
    this.readSkelTable();
    this.readFragTable();
    this.processSections();
    this.processNCX();
    this.processSectionsMap();
  }

  /** 建立 section id -> toc 的 map */
  private processSectionsMap(): void {
    this.sectionIdMap = new Map<number, Array<TOC>>();
    if (this.toc === null) {
      return;
    }
    for (const item of this.toc) {
      this.addSectionTocMap(item);
    }
  }

  private addSectionTocMap(item: TOC): void {
    const index: number = this.getIndexByHref(item.href);
    if (index === -1) {
      return;
    }
    let array: Array<TOC> | undefined = this.sectionIdMap.get(index);
    if (array === undefined) {
      array = [];
      this.sectionIdMap.set(index, array);
    }
    array.push(item);
    if (item.subitems !== null) {
      for (const sub of item.subitems) {
        this.addSectionTocMap(sub);
      }
    }
  }

  parsePosURI(href: string): KF8Pos | null {
    const match: RegExpExecArray | null = KF8Book.kindlePosRegex.exec(href);
    if (match === null) {
      return null;
    }
    const fid: number = parseIntRadix32(match[1]);
    const off: number = parseIntRadix32(match[2]);
    return new KF8Pos(fid, off);
  }

  private parseResourceURI(href: string): KF8Resource | null {
    const match: RegExpExecArray | null = KF8Book.kindleResourceRegex.exec(href);
    if (match === null) {
      return null;
    }
    const resourceType: string = match[1];
    const id: number = parseIntRadix32(match[2]);
    const type: string = match[3] !== undefined ? match[3] : '';
    return new KF8Resource(resourceType, id, type);
  }

  getResourceByHref(href: string): Uint8Array | null {
    if (href.startsWith('recindex:')) {
      const recindex: number | null = toIntOrNull(substringAfter(href, 'recindex:'));
      if (recindex === null) {
        return null;
      }
      return this.getResource(recindex - 1).array();
    }
    const resource: KF8Resource | null = this.parseResourceURI(href);
    if (resource === null) {
      return null;
    }
    if (resource.resourceType === 'flow') {
      return null;
    }
    return this.getResource(resource.id - 1).array();
  }

  getFlowText(href: string): string | null {
    const resource: KF8Resource | null = this.parseResourceURI(href);
    if (resource === null) {
      return null;
    }
    if (resource.resourceType !== 'flow') {
      return null;
    }
    const starts: Array<number> | null = this.fdstTableStarts;
    if (starts === null) {
      return null;
    }
    const ends: Array<number> | null = this.fdstTableEnds;
    if (ends === null) {
      return null;
    }
    const index: number = resource.id;
    if (index < 0 || index >= starts.length || index >= ends.length) {
      return null;
    }
    const start: number = starts[index];
    const len: number = ends[index] - start;
    if (start < 0 || len <= 0) {
      return null;
    }
    try {
      return this.charset.decode(this.getRaw(start, len));
    } catch (e) {
      return null;
    }
  }

  getSectionByHref(href: string): KF8Section | null {
    const index: number = this.getIndexByHref(href);
    if (index < 0 || index >= this.sections.length) {
      return null;
    }
    return this.sections[index];
  }

  private getIndexByHref(href: string): number {
    const pos: KF8Pos | null = this.parsePosURI(href);
    if (pos === null) {
      return -1;
    }
    return this.getIndexByFID(pos.fid);
  }

  private getIndexByFID(fid: number): number {
    for (let i = 0; i < this.sections.length; i++) {
      const frags: Array<Fragment> = this.sections[i].frags;
      for (const frag of frags) {
        if (frag.index === fid) {
          return i;
        }
      }
    }
    return -1;
  }

  getTextByHref(href: string, nextHref: string): string {
    const pos: KF8Pos | null = this.parsePosURI(href);
    if (pos === null) {
      return '';
    }
    const nextPos: KF8Pos | null = this.parsePosURI(nextHref);
    if (nextPos === null) {
      return '';
    }
    const index: number = this.getIndexByFID(pos.fid);
    const nextIndex: number = this.getIndexByFID(nextPos.fid);
    const startFid: number = pos.fid;
    const endFid: number = index === nextIndex ? nextPos.fid : 2147483647;
    const section: KF8Section = this.sections[index];
    const skel: Skeleton = section.skeleton;
    let droppedFragsLength: number = 0;
    for (const frag of section.frags) {
      if (frag.index < startFid) {
        droppedFragsLength += frag.length;
      }
    }
    const frags: Array<Fragment> = [];
    let fragsTotalLength: number = 0;
    for (const frag of section.frags) {
      if (frag.index >= startFid && frag.index <= endFid) {
        frags.push(frag);
        fragsTotalLength += frag.length;
      }
    }
    const length: number = skel.length + fragsTotalLength;
    const raw: Uint8Array = this.getRaw(skel.offset, section.length);
    let lastFragDroppedLength: number = 0;
    if (index === nextIndex) {
      if (frags.length === 0) {
        throw new Error('List is empty.');
      }
      lastFragDroppedLength = frags[frags.length - 1].length - nextPos.offset;
    }
    const skeleton: Uint8Array = new Uint8Array(length - pos.offset - lastFragDroppedLength);
    let leftBytes: number = skeleton.length;
    copyBytes(raw, skeleton, 0, 0, skel.length);
    leftBytes -= skel.length;
    for (let i = 0; i < frags.length; i++) {
      const frag: Fragment = frags[i];
      const isFirstFrag: boolean = i === 0;
      const isLastFrag: boolean = i === frags.length - 1;
      const insertOffset: number = frag.insertOffset - skel.offset - droppedFragsLength;
      const offset: number = skel.length + frag.offset;
      copyBytes(skeleton, skeleton,
        insertOffset + frag.length - (isFirstFrag ? pos.offset : 0) - (isLastFrag ? lastFragDroppedLength : 0),
        insertOffset, skeleton.length - leftBytes);
      copyBytes(raw, skeleton, insertOffset,
        offset + (isFirstFrag ? pos.offset : 0),
        offset + frag.length - (isLastFrag ? lastFragDroppedLength : 0));
      leftBytes -= frag.length - (isFirstFrag ? pos.offset : 0) -
        (isLastFrag && index === nextIndex ? nextPos.offset : 0);
      if (isFirstFrag) {
        droppedFragsLength += pos.offset;
      }
    }
    return this.charset.decode(skeleton);
  }

  getSectionText(section: KF8Section): string {
    const skel: Skeleton = section.skeleton;
    const frags: Array<Fragment> = section.frags;
    const length: number = section.length;
    const raw: Uint8Array = this.getRaw(skel.offset, length);
    const skeleton: Uint8Array = new Uint8Array(raw.length);
    let leftBytes: number = raw.length;
    copyBytes(raw, skeleton, 0, 0, skel.length);
    leftBytes -= skel.length;
    for (const frag of frags) {
      const insertOffset: number = frag.insertOffset - skel.offset;
      const offset: number = skel.length + frag.offset;
      copyBytes(skeleton, skeleton, insertOffset + frag.length, insertOffset, skeleton.length - leftBytes);
      copyBytes(raw, skeleton, insertOffset, offset, offset + frag.length);
      leftBytes -= frag.length;
    }
    return this.charset.decode(skeleton);
  }

  private getRaw(offset: number, len: number): Uint8Array {
    const inputStream = this.getTextRecordInputStream();
    const byteArray: Uint8Array = new Uint8Array(len);
    inputStream.skip(offset);
    inputStream.readBytes(byteArray);
    return byteArray;
  }

  private processNCX(): void {
    const ncx: Array<NCX> | null = this.getNCX();
    if (ncx === null) {
      return;
    }
    const toc: Array<TOC> = [];
    for (const item of ncx) {
      toc.push(this.ncxToToc(item));
    }
    this.toc = toc;
  }

  private ncxToToc(item: NCX): TOC {
    if (item.pos === null) {
      throw new Error('null');
    }
    const fid: number = item.pos[0];
    const off: number = item.pos[1];
    const href: string = this.makePosURI(fid, off);
    let subitems: Array<TOC> | null = null;
    if (item.children !== null) {
      subitems = [];
      for (const child of item.children) {
        subitems.push(this.ncxToToc(child));
      }
    }
    return new TOC(item.label, href, subitems);
  }

  private makePosURI(fid: number, off: number): string {
    const encodedFid: string = fid.toString(32).toUpperCase().padStart(4, '0');
    const encodedOff: string = off.toString(32).toUpperCase().padStart(10, '0');
    return 'kindle:pos:fid:' + encodedFid + ':off:' + encodedOff;
  }

  private processSections(): void {
    const sections: Array<KF8Section> = [];
    for (const skel of this.skelTable) {
      const last: KF8Section | null = sections.length > 0 ? sections[sections.length - 1] : null;
      const index: number = sections.length;
      const fragStart: number = last !== null ? last.fragEnd : 0;
      const fragEnd: number = fragStart + skel.numFrag;
      const frags: Array<Fragment> = this.fragTable.slice(fragStart, fragEnd);
      let fragsLength: number = 0;
      for (const frag of frags) {
        fragsLength += frag.length;
      }
      const length: number = skel.length + fragsLength;
      const totalLength: number = (last !== null ? last.totalLength : 0) + length;
      const href: string = frags.length > 0 ? this.makePosURI(frags[0].index, 0) : '';
      const section: KF8Section = new KF8Section(index, skel, frags, fragEnd, length, totalLength, href);
      if (last !== null) {
        last.next = section;
      }
      sections.push(section);
    }
    this.sections = sections;
  }

  private readFragTable(): void {
    const fragData: IndexData = this.getIndexData(this.kf8.frag);
    const table: Array<Fragment> = [];
    for (const indexEntry of fragData.table) {
      const tagMap: Map<number, IndexTag> = indexEntry.tagMap;
      const tag2: IndexTag = tagMap.get(2) as IndexTag;
      const selector: string = fragData.cncx.get(tag2.tagValues[0]) as string;
      const tag4: IndexTag = tagMap.get(4) as IndexTag;
      const tag6: IndexTag = tagMap.get(6) as IndexTag;
      table.push(new Fragment(
        toIntStrict(indexEntry.label),
        selector,
        tag4.tagValues[0],
        tag6.tagValues[0],
        tag6.tagValues[1]
      ));
    }
    this.fragTable = table;
  }

  private readSkelTable(): void {
    const data: IndexData = this.getIndexData(this.kf8.skel);
    const table: Array<Skeleton> = [];
    for (let index = 0; index < data.table.length; index++) {
      const indexEntry: IndexEntry = data.table[index];
      const tagMap: Map<number, IndexTag> = indexEntry.tagMap;
      const tag1: IndexTag = tagMap.get(1) as IndexTag;
      const tag6: IndexTag = tagMap.get(6) as IndexTag;
      table.push(new Skeleton(
        index,
        indexEntry.label,
        tag1.tagValues[0],
        tag6.tagValues[0],
        tag6.tagValues[1]
      ));
    }
    this.skelTable = table;
  }

  private readFdstTable(): void {
    try {
      const fdstBuffer: ByteBuffer = this.getRecord(this.kf8.fdst);
      const fdstHeader: FdstHeader = this.readFdstHeader(fdstBuffer);
      this.fdstTableStarts = new Array<number>(fdstHeader.numEntries).fill(0);
      this.fdstTableEnds = new Array<number>(fdstHeader.numEntries).fill(0);
      fdstBuffer.position(12);
      const starts: Array<number> = this.fdstTableStarts;
      const ends: Array<number> = this.fdstTableEnds;
      for (let i = 0; i < fdstHeader.numEntries; i++) {
        starts[i] = readUInt32(fdstBuffer);
        ends[i] = readUInt32(fdstBuffer);
      }
    } catch (e) {
      // 上游 e.printStackTrace()；本端静默（日志细节差异，字段状态与上游一致）。
    }
  }

  private readFdstHeader(buffer: ByteBuffer): FdstHeader {
    const magic: string = readString(buffer, 0, 4);
    if (magic !== 'FDST') {
      throw new Error('Missing FDST record');
    }
    const numEntries: number = readUInt32(buffer, 8);
    return new FdstHeader(magic, numEntries);
  }

  static readonly kindlePosRegex: RegExp = /kindle:pos:fid:(\w+):off:(\w+)/;
  static readonly kindleResourceRegex: RegExp =
    /kindle:(flow|embed):(\w+)(?:\?mime=(\w+\/[-+.\w]+))?/;
}
