/**
 * QueryTTF —— 上游 model/analyzeRule/QueryTTF.java（1055 行）的 ArkTS 迁移。
 *
 * 平台映射：
 * - java.nio.ByteBuffer（大端）→ 本文件 BufferReader（Uint8Array + 手写大端整数读取，语义同 getShort/getInt/getLong）。
 * - HashMap / LinkedList → Map / 数组；java int 有符号位宽按 32 位位运算复刻（ReadUInt32 同 getInt 返回有符号 int）。
 * - getGlyfById 复合字形的 Float.toString → floatToString（整数值补 ".0"，其余同 JS 最短十进制）。
 * - @Keep 注解不搬（纯逻辑类）。
 * 字体表解析流程与上游逐行对应：文件头 → 表目录 → name → head → cmap → loca → maxp → glyf → 映射表。
 */

class Header {
  sfntVersion: number = 0;
  numTables: number = 0;
  searchRange: number = 0;
  entrySelector: number = 0;
  rangeShift: number = 0;
}

class Directory {
  tableTag: string = '';
  checkSum: number = 0;
  offset: number = 0;
  length: number = 0;
}

class NameRecord {
  platformID: number = 0;
  encodingID: number = 0;
  languageID: number = 0;
  nameID: number = 0;
  length: number = 0;
  offset: number = 0;
}

class NameLayout {
  format: number = 0;
  count: number = 0;
  stringOffset: number = 0;
  records: NameRecord[] = [];
}

class HeadLayout {
  majorVersion: number = 0;
  minorVersion: number = 0;
  fontRevision: number = 0;
  checkSumAdjustment: number = 0;
  magicNumber: number = 0;
  flags: number = 0;
  unitsPerEm: number = 0;
  created: number = 0;
  modified: number = 0;
  xMin: number = 0;
  yMin: number = 0;
  xMax: number = 0;
  yMax: number = 0;
  macStyle: number = 0;
  lowestRecPPEM: number = 0;
  fontDirectionHint: number = 0;
  indexToLocFormat: number = 0;
  glyphDataFormat: number = 0;
}

class MaxpLayout {
  version: number = 0;
  numGlyphs: number = 0;
  maxPoints: number = 0;
  maxContours: number = 0;
  maxCompositePoints: number = 0;
  maxCompositeContours: number = 0;
  maxZones: number = 0;
  maxTwilightPoints: number = 0;
  maxStorage: number = 0;
  maxFunctionDefs: number = 0;
  maxInstructionDefs: number = 0;
  maxStackElements: number = 0;
  maxSizeOfInstructions: number = 0;
  maxComponentElements: number = 0;
  maxComponentDepth: number = 0;
}

class CmapRecord {
  platformID: number = 0;
  encodingID: number = 0;
  offset: number = 0;
}

class CmapFormat {
  format: number = 0;
  length: number = 0;
  language: number = 0;
  subHeaderKeys: number[] = [];
  subHeaders: number[] = [];
  segCountX2: number = 0;
  searchRange: number = 0;
  entrySelector: number = 0;
  rangeShift: number = 0;
  endCode: number[] = [];
  reservedPad: number = 0;
  startCode: number[] = [];
  idDelta: number[] = [];
  idRangeOffsets: number[] = [];
  firstCode: number = 0;
  entryCount: number = 0;
  glyphIdArray: number[] = [];
}

class CmapLayout {
  version: number = 0;
  numTables: number = 0;
  records: CmapRecord[] = [];
  tables: Map<number, CmapFormat> = new Map<number, CmapFormat>();
}

class GlyphTableBySimple {
  endPtsOfContours: number[] = [];
  instructionLength: number = 0;
  instructions: number[] = [];
  flags: number[] = [];
  xCoordinates: number[] = [];
  yCoordinates: number[] = [];
}

class GlyphTableComponent {
  flags: number = 0;
  glyphIndex: number = 0;
  argument1: number = 0;
  argument2: number = 0;
  xScale: number = 0;
  scale01: number = 0;
  scale10: number = 0;
  yScale: number = 0;
}

class GlyfLayout {
  numberOfContours: number = 0;
  xMin: number = 0;
  yMin: number = 0;
  xMax: number = 0;
  yMax: number = 0;
  glyphSimple: GlyphTableBySimple | null = null;
  glyphComponent: GlyphTableComponent[] | null = null;
}

/** 上游 BufferReader：大端读取 ByteBuffer 的等价实现。 */
class BufferReader {
  private readonly buffer: Uint8Array;
  private index: number;

  constructor(buffer: Uint8Array, index: number) {
    this.buffer = buffer;
    this.index = index;
  }

  position(index: number): void {
    this.index = index;
  }

  readUInt64(): number {
    // Java getLong：仅 head.created/modified 使用，本类不参与任何输出。
    const high: number = this.readInt32();
    const low: number = this.readUInt32();
    return high * 4294967296 + (low >>> 0);
  }

  readUInt32(): number {
    // 上游 ReadUInt32 直接返回 ByteBuffer.getInt()（有符号 int）
    return this.readInt32();
  }

  readInt32(): number {
    const b: Uint8Array = this.buffer;
    const p: number = this.index;
    this.index += 4;
    return (b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3];
  }

  readUInt16(): number {
    const b: Uint8Array = this.buffer;
    const p: number = this.index;
    this.index += 2;
    return (b[p] << 8) | b[p + 1];
  }

  readInt16(): number {
    const b: Uint8Array = this.buffer;
    const p: number = this.index;
    this.index += 2;
    let v: number = (b[p] << 8) | b[p + 1];
    if ((v & 0x8000) !== 0) {
      v -= 0x10000;
    }
    return v;
  }

  readUInt8(): number {
    const v: number = this.buffer[this.index];
    this.index += 1;
    return v & 0xFF;
  }

  readInt8(): number {
    const v: number = this.buffer[this.index];
    this.index += 1;
    return v > 127 ? v - 256 : v;
  }

  readByteArray(len: number): number[] {
    const result: number[] = [];
    for (let i = 0; i < len; ++i) {
      result.push(this.buffer[this.index]);
      this.index += 1;
    }
    return result;
  }

  readUInt8Array(len: number): number[] {
    const result: number[] = [];
    for (let i = 0; i < len; ++i) {
      result.push(this.buffer[this.index] & 0xFF);
      this.index += 1;
    }
    return result;
  }

  readInt16Array(len: number): number[] {
    const result: number[] = [];
    for (let i = 0; i < len; ++i) {
      result.push(this.readInt16());
    }
    return result;
  }

  readUInt16Array(len: number): number[] {
    const result: number[] = [];
    for (let i = 0; i < len; ++i) {
      result.push(this.readUInt16());
    }
    return result;
  }

  readInt32Array(len: number): number[] {
    const result: number[] = [];
    for (let i = 0; i < len; ++i) {
      result.push(this.readInt32());
    }
    return result;
  }
}

/** Kotlin/Java Float.toString：整数值补 ".0"（本类比例为 k/16384 的二进制精确值，不含长小数指数面）。 */
function floatToString(value: number): string {
  return value % 1 === 0 ? value.toFixed(1) : String(value);
}

export class QueryTTF {
  private fileHeader: Header = new Header();
  private directorys: Map<string, Directory> = new Map<string, Directory>();
  private name: NameLayout = new NameLayout();
  private head: HeadLayout = new HeadLayout();
  private maxp: MaxpLayout = new MaxpLayout();
  private cmap: CmapLayout = new CmapLayout();
  private pps: number[][] = [[3, 10], [0, 4], [3, 1], [1, 0], [0, 3], [0, 1]];

  private loca: number[] = [];
  private glyfArray: Array<GlyfLayout | null> = [];

  readonly unicodeToGlyph: Map<number, string | null> = new Map<number, string | null>();
  readonly glyphToUnicode: Map<string, number> = new Map<string, number>();
  readonly unicodeToGlyphId: Map<number, number> = new Map<number, number>();

  constructor(buffer: Uint8Array) {
    const fontReader: BufferReader = new BufferReader(buffer, 0);
    this.fileHeader.sfntVersion = fontReader.readUInt32();
    this.fileHeader.numTables = fontReader.readUInt16();
    this.fileHeader.searchRange = fontReader.readUInt16();
    this.fileHeader.entrySelector = fontReader.readUInt16();
    this.fileHeader.rangeShift = fontReader.readUInt16();
    for (let i = 0; i < this.fileHeader.numTables; ++i) {
      const d: Directory = new Directory();
      const tagBytes: number[] = fontReader.readByteArray(4);
      let tag: string = '';
      for (let j = 0; j < tagBytes.length; j++) {
        tag += String.fromCharCode(tagBytes[j]);
      }
      d.tableTag = tag;
      d.checkSum = fontReader.readUInt32();
      d.offset = fontReader.readUInt32();
      d.length = fontReader.readUInt32();
      this.directorys.set(d.tableTag, d);
    }
    this.readNameTable(buffer);
    this.readHeadTable(buffer);
    this.readCmapTable(buffer);
    this.readLocaTable(buffer);
    this.readMaxpTable(buffer);
    this.readGlyfTable(buffer);
    const glyfArrayLength: number = this.glyfArray.length;
    this.unicodeToGlyphId.forEach((val: number, key: number) => {
      if (val >= glyfArrayLength) {
        return;
      }
      const glyfString: string | null = this.getGlyfById(val);
      this.unicodeToGlyph.set(key, glyfString);
      if (glyfString === null) {
        return;
      }
      this.glyphToUnicode.set(glyfString, key);
    });
  }

  private requireDirectory(tag: string): Directory {
    const dataTable: Directory | undefined = this.directorys.get(tag);
    if (dataTable === undefined) {
      throw new Error('QueryTTF: missing table ' + tag);
    }
    return dataTable;
  }

  private readNameTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('name');
    const reader: BufferReader = new BufferReader(buffer, dataTable.offset);
    this.name.format = reader.readUInt16();
    this.name.count = reader.readUInt16();
    this.name.stringOffset = reader.readUInt16();
    for (let i = 0; i < this.name.count; ++i) {
      const record: NameRecord = new NameRecord();
      record.platformID = reader.readUInt16();
      record.encodingID = reader.readUInt16();
      record.languageID = reader.readUInt16();
      record.nameID = reader.readUInt16();
      record.length = reader.readUInt16();
      record.offset = reader.readUInt16();
      this.name.records.push(record);
    }
  }

  private readHeadTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('head');
    const reader: BufferReader = new BufferReader(buffer, dataTable.offset);
    this.head.majorVersion = reader.readUInt16();
    this.head.minorVersion = reader.readUInt16();
    this.head.fontRevision = reader.readUInt32();
    this.head.checkSumAdjustment = reader.readUInt32();
    this.head.magicNumber = reader.readUInt32();
    this.head.flags = reader.readUInt16();
    this.head.unitsPerEm = reader.readUInt16();
    this.head.created = reader.readUInt64();
    this.head.modified = reader.readUInt64();
    this.head.xMin = reader.readInt16();
    this.head.yMin = reader.readInt16();
    this.head.xMax = reader.readInt16();
    this.head.yMax = reader.readInt16();
    this.head.macStyle = reader.readUInt16();
    this.head.lowestRecPPEM = reader.readUInt16();
    this.head.fontDirectionHint = reader.readInt16();
    this.head.indexToLocFormat = reader.readInt16();
    this.head.glyphDataFormat = reader.readInt16();
  }

  private readLocaTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('loca');
    const reader: BufferReader = new BufferReader(buffer, dataTable.offset);
    if (this.head.indexToLocFormat === 0) {
      this.loca = reader.readUInt16Array(Math.trunc(dataTable.length / 2));
      for (let i = 0; i < this.loca.length; i++) {
        this.loca[i] *= 2;
      }
    } else {
      this.loca = reader.readInt32Array(Math.trunc(dataTable.length / 4));
    }
  }

  private readCmapTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('cmap');
    const reader: BufferReader = new BufferReader(buffer, dataTable.offset);
    this.cmap.version = reader.readUInt16();
    this.cmap.numTables = reader.readUInt16();
    for (let i = 0; i < this.cmap.numTables; ++i) {
      const record: CmapRecord = new CmapRecord();
      record.platformID = reader.readUInt16();
      record.encodingID = reader.readUInt16();
      record.offset = reader.readUInt32();
      this.cmap.records.push(record);
    }
    for (let r = 0; r < this.cmap.records.length; r++) {
      const formatTable: CmapRecord = this.cmap.records[r];
      const fmtOffset: number = formatTable.offset;
      if (this.cmap.tables.has(fmtOffset)) {
        continue;
      }
      reader.position(dataTable.offset + fmtOffset);
      const f: CmapFormat = new CmapFormat();
      f.format = reader.readUInt16();
      f.length = reader.readUInt16();
      f.language = reader.readUInt16();
      if (f.format === 0) {
        f.glyphIdArray = reader.readUInt8Array(f.length - 6);
        const unicodeExclusive: number = f.glyphIdArray.length;
        for (let unicodeInclusive = 0; unicodeInclusive < unicodeExclusive; unicodeInclusive++) {
          if (f.glyphIdArray[unicodeInclusive] === 0) {
            continue;
          }
          this.unicodeToGlyphId.set(unicodeInclusive, f.glyphIdArray[unicodeInclusive]);
        }
      } else if (f.format === 4) {
        f.segCountX2 = reader.readUInt16();
        const segCount: number = Math.trunc(f.segCountX2 / 2);
        f.searchRange = reader.readUInt16();
        f.entrySelector = reader.readUInt16();
        f.rangeShift = reader.readUInt16();
        f.endCode = reader.readUInt16Array(segCount);
        f.reservedPad = reader.readUInt16();
        f.startCode = reader.readUInt16Array(segCount);
        f.idDelta = reader.readInt16Array(segCount);
        f.idRangeOffsets = reader.readUInt16Array(segCount);
        const glyphIdArrayLength: number = Math.trunc((f.length - 16 - (segCount * 8)) / 2);
        f.glyphIdArray = reader.readUInt16Array(glyphIdArrayLength);
        for (let segmentIndex = 0; segmentIndex < segCount; segmentIndex++) {
          const unicodeInclusive: number = f.startCode[segmentIndex];
          const unicodeExclusive: number = f.endCode[segmentIndex];
          const idDelta: number = f.idDelta[segmentIndex];
          const idRangeOffset: number = f.idRangeOffsets[segmentIndex];
          for (let unicode = unicodeInclusive; unicode <= unicodeExclusive; unicode++) {
            let glyphId: number = 0;
            if (idRangeOffset === 0) {
              glyphId = (unicode + idDelta) & 0xFFFF;
            } else {
              const gIndex: number = Math.trunc(idRangeOffset / 2) + unicode - unicodeInclusive +
                segmentIndex - segCount;
              if (gIndex < glyphIdArrayLength) {
                glyphId = f.glyphIdArray[gIndex] + idDelta;
              }
            }
            if (glyphId === 0) {
              continue;
            }
            this.unicodeToGlyphId.set(unicode, glyphId);
          }
        }
      } else if (f.format === 6) {
        f.firstCode = reader.readUInt16();
        f.entryCount = reader.readUInt16();
        f.glyphIdArray = reader.readUInt16Array(f.entryCount);
        let unicodeIndex: number = f.firstCode;
        const unicodeCount: number = f.entryCount;
        for (let gIndex = 0; gIndex < unicodeCount; gIndex++) {
          this.unicodeToGlyphId.set(unicodeIndex, f.glyphIdArray[gIndex]);
          unicodeIndex++;
        }
      }
      this.cmap.tables.set(fmtOffset, f);
    }
  }

  private readMaxpTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('maxp');
    const reader: BufferReader = new BufferReader(buffer, dataTable.offset);
    this.maxp.version = reader.readUInt32();
    this.maxp.numGlyphs = reader.readUInt16();
    this.maxp.maxPoints = reader.readUInt16();
    this.maxp.maxContours = reader.readUInt16();
    this.maxp.maxCompositePoints = reader.readUInt16();
    this.maxp.maxCompositeContours = reader.readUInt16();
    this.maxp.maxZones = reader.readUInt16();
    this.maxp.maxTwilightPoints = reader.readUInt16();
    this.maxp.maxStorage = reader.readUInt16();
    this.maxp.maxFunctionDefs = reader.readUInt16();
    this.maxp.maxInstructionDefs = reader.readUInt16();
    this.maxp.maxStackElements = reader.readUInt16();
    this.maxp.maxSizeOfInstructions = reader.readUInt16();
    this.maxp.maxComponentElements = reader.readUInt16();
    this.maxp.maxComponentDepth = reader.readUInt16();
  }

  private readGlyfTable(buffer: Uint8Array): void {
    const dataTable: Directory = this.requireDirectory('glyf');
    const glyfCount: number = this.maxp.numGlyphs;
    this.glyfArray = [];
    for (let i = 0; i < glyfCount; i++) {
      this.glyfArray.push(null);
    }
    const reader: BufferReader = new BufferReader(buffer, 0);
    for (let index = 0; index < glyfCount; index++) {
      if (this.loca[index] === this.loca[index + 1]) {
        continue;
      }
      const offset: number = dataTable.offset + this.loca[index];
      const glyph: GlyfLayout = new GlyfLayout();
      reader.position(offset);
      glyph.numberOfContours = reader.readInt16();
      if (glyph.numberOfContours > this.maxp.maxContours) {
        continue;
      }
      glyph.xMin = reader.readInt16();
      glyph.yMin = reader.readInt16();
      glyph.xMax = reader.readInt16();
      glyph.yMax = reader.readInt16();
      if (glyph.numberOfContours === 0) {
        continue;
      }
      if (glyph.numberOfContours > 0) {
        const simple: GlyphTableBySimple = new GlyphTableBySimple();
        glyph.glyphSimple = simple;
        simple.endPtsOfContours = reader.readUInt16Array(glyph.numberOfContours);
        simple.instructionLength = reader.readUInt16();
        simple.instructions = reader.readUInt8Array(simple.instructionLength);
        const flagLength: number = simple.endPtsOfContours[simple.endPtsOfContours.length - 1] + 1;
        simple.flags = [];
        for (let f = 0; f < flagLength; f++) {
          simple.flags.push(0);
        }
        for (let n = 0; n < flagLength; ++n) {
          const glyphSimpleFlag: number = reader.readUInt8();
          simple.flags[n] = glyphSimpleFlag;
          if ((glyphSimpleFlag & 0x08) === 0x08) {
            let m: number = reader.readUInt8();
            while (m > 0) {
              simple.flags[++n] = glyphSimpleFlag;
              --m;
            }
          }
        }
        simple.xCoordinates = [];
        for (let x = 0; x < flagLength; x++) {
          simple.xCoordinates.push(0);
        }
        for (let n = 0; n < flagLength; ++n) {
          const kind: number = simple.flags[n] & 0x12;
          if (kind === 0x02) {
            simple.xCoordinates[n] = -1 * reader.readUInt8();
          } else if (kind === 0x12) {
            simple.xCoordinates[n] = reader.readUInt8();
          } else if (kind === 0x10) {
            simple.xCoordinates[n] = 0;
          } else {
            simple.xCoordinates[n] = reader.readInt16();
          }
        }
        simple.yCoordinates = [];
        for (let y = 0; y < flagLength; y++) {
          simple.yCoordinates.push(0);
        }
        for (let n = 0; n < flagLength; ++n) {
          const kind: number = simple.flags[n] & 0x24;
          if (kind === 0x04) {
            simple.yCoordinates[n] = -1 * reader.readUInt8();
          } else if (kind === 0x24) {
            simple.yCoordinates[n] = reader.readUInt8();
          } else if (kind === 0x20) {
            simple.yCoordinates[n] = 0;
          } else {
            simple.yCoordinates[n] = reader.readInt16();
          }
        }
      } else {
        const components: GlyphTableComponent[] = [];
        glyph.glyphComponent = components;
        while (true) {
          const component: GlyphTableComponent = new GlyphTableComponent();
          component.flags = reader.readUInt16();
          component.glyphIndex = reader.readUInt16();
          const argKind: number = component.flags & 0b11;
          if (argKind === 0b00) {
            component.argument1 = reader.readUInt8();
            component.argument2 = reader.readUInt8();
          } else if (argKind === 0b10) {
            component.argument1 = reader.readInt8();
            component.argument2 = reader.readInt8();
          } else if (argKind === 0b01) {
            component.argument1 = reader.readUInt16();
            component.argument2 = reader.readUInt16();
          } else {
            component.argument1 = reader.readInt16();
            component.argument2 = reader.readInt16();
          }
          const scaleKind: number = component.flags & 0b11001000;
          if (scaleKind === 0b00001000) {
            const scale: number = reader.readUInt16() / 16384.0;
            component.yScale = scale;
            component.xScale = scale;
          } else if (scaleKind === 0b01000000) {
            component.xScale = reader.readUInt16() / 16384.0;
            component.yScale = reader.readUInt16() / 16384.0;
          } else if (scaleKind === 0b10000000) {
            component.xScale = reader.readUInt16() / 16384.0;
            component.scale01 = reader.readUInt16() / 16384.0;
            component.scale10 = reader.readUInt16() / 16384.0;
            component.yScale = reader.readUInt16() / 16384.0;
          }
          components.push(component);
          if ((component.flags & 0x20) === 0) {
            break;
          }
        }
      }
      this.glyfArray[index] = glyph;
    }
  }

  getGlyfById(glyfId: number): string | null {
    const glyph: GlyfLayout | null | undefined = this.glyfArray[glyfId];
    if (glyph === null || glyph === undefined) {
      return null;
    }
    let glyphString: string = '';
    if (glyph.numberOfContours >= 0) {
      const simple: GlyphTableBySimple | null = glyph.glyphSimple;
      if (simple === null) {
        return null;
      }
      const dataCount: number = simple.flags.length;
      const coordinateArray: string[] = [];
      for (let i = 0; i < dataCount; i++) {
        coordinateArray.push(simple.xCoordinates[i] + ',' + simple.yCoordinates[i]);
      }
      glyphString = coordinateArray.join('|');
    } else {
      const glyphIdList: string[] = [];
      const components: GlyphTableComponent[] = glyph.glyphComponent === null ? [] : glyph.glyphComponent;
      for (let i = 0; i < components.length; i++) {
        const g: GlyphTableComponent = components[i];
        glyphIdList.push('{' +
          'flags:' + g.flags + ',' +
          'glyphIndex:' + g.glyphIndex + ',' +
          'arg1:' + g.argument1 + ',' +
          'arg2:' + g.argument2 + ',' +
          'xScale:' + floatToString(g.xScale) + ',' +
          'scale01:' + floatToString(g.scale01) + ',' +
          'scale10:' + floatToString(g.scale10) + ',' +
          'yScale:' + floatToString(g.yScale) + '}');
      }
      glyphString = '[' + glyphIdList.join(',') + ']';
    }
    return glyphString;
  }

  getGlyfIdByUnicode(unicode: number): number {
    const result: number | undefined = this.unicodeToGlyphId.get(unicode);
    if (result === undefined) {
      return 0;
    }
    return result;
  }

  getGlyfByUnicode(unicode: number): string | null {
    const result: string | null | undefined = this.unicodeToGlyph.get(unicode);
    return result === undefined ? null : result;
  }

  getUnicodeByGlyf(glyph: string): number {
    const result: number | undefined = this.glyphToUnicode.get(glyph);
    if (result === undefined) {
      return 0;
    }
    return result;
  }

  isBlankUnicode(unicode: number): boolean {
    return unicode === 0x0009 || unicode === 0x0020 || unicode === 0x00A0 ||
      unicode === 0x2002 || unicode === 0x2003 || unicode === 0x2007 ||
      unicode === 0x200A || unicode === 0x200B || unicode === 0x200C ||
      unicode === 0x200D || unicode === 0x202F || unicode === 0x205F;
  }
}
