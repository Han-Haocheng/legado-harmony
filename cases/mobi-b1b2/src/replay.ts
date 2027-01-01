// cases/mobi-b1b2/src/replay.ts —— 与 harness/Main.kt 的 13 个场景逐行对应；
// 被测物是 .tmp/tree 里由 prepare.mjs 从产品 .ets 转出的 .ts 真身（只改 import 后缀与 @kit 替身）。
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const TREE = join(HERE, '..', '.tmp', 'tree', 'entry', 'src', 'main', 'ets');

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = '';

function flush(): void {
  if (current === '') {
    return;
  }
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}

function scenario(name: string): void {
  flush();
  current = name;
}

function rec(text: string): void {
  rows.push(text);
}

function esc(s: string): string {
  let b: string = '';
  for (let i = 0; i < s.length; i++) {
    const c: number = s.charCodeAt(i);
    if (c === 0x22) {
      b += '\\"';
    } else if (c === 0x5C) {
      b += '\\\\';
    } else if (c === 0x0A) {
      b += '\\n';
    } else if (c === 0x0D) {
      b += '\\r';
    } else if (c === 0x09) {
      b += '\\t';
    } else if (c < 0x20 || c === 0x7F) {
      b += '\\u' + c.toString(16).padStart(4, '0');
    } else {
      b += String.fromCharCode(c);
    }
  }
  return b;
}

function bytes(hexText: string): Uint8Array {
  const clean: string = hexText.replace(/ /g, '');
  const out: Uint8Array = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(clean.substring(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function hex(data: Uint8Array): string {
  let s: string = '';
  for (let i = 0; i < data.length; i++) {
    s += data[i].toString(16).padStart(2, '0');
  }
  return s;
}

function digest(data: Uint8Array): string {
  if (data.length <= 48) {
    return 'len=' + data.length + ' hex=' + hex(data);
  }
  let sum: number = 0;
  for (let i = 0; i < data.length; i++) {
    sum += data[i] & 0xFF;
  }
  return 'len=' + data.length + ' head=' + hex(data.subarray(0, 16)) +
    ' tail=' + hex(data.subarray(data.length - 16, data.length)) + ' sum=' + sum;
}

function ints(values: number[]): string {
  return values.join(',');
}

function latin(data: Uint8Array): string {
  let s: string = '';
  for (let i = 0; i < data.length; i++) {
    s += String.fromCharCode(data[i]);
  }
  return esc(s);
}

function errorName(e: Object): string {
  return (e as Error).name;
}

async function main(): Promise<void> {
  const BIT = await import('file://' + TREE + '/lib/mobi/utils/BitwiseExtensions.ts');
  const BB = await import('file://' + TREE + '/lib/mobi/utils/ByteBuffer.ts');
  const EXT = await import('file://' + TREE + '/lib/mobi/utils/ByteBufferExtensions.ts');
  const PLAIN = await import('file://' + TREE + '/lib/mobi/decompress/PlainDecompressor.ts');
  const LZ = await import('file://' + TREE + '/lib/mobi/decompress/Lz77Decompressor.ts');
  const PDEF = await import('file://' + TREE + '/lib/mobi/entities/PalmDocHeader.ts');
  const MH = await import('file://' + TREE + '/lib/mobi/entities/MobiHeader.ts');
  const KF = await import('file://' + TREE + '/lib/mobi/entities/KF8Header.ts');
  const MEH = await import('file://' + TREE + '/lib/mobi/entities/MobiEntryHeaders.ts');
  const EX = await import('file://' + TREE + '/lib/mobi/entities/ExthRecordType.ts');
  const CS = await import('file://' + TREE + '/utils/Charsets.ts');

  // s01 bitwise
  scenario('s01_bitwise_and');
  rec('byte -1 & 0xFF=' + BIT.byteAnd(-1, 0xFF));
  rec('byte -128 & 0x7F=' + BIT.byteAnd(-128, 0x7F));
  rec('byte 90 & 0x0F=' + BIT.byteAnd(90, 0x0F));
  rec('byte -1 & 0x1FF=' + BIT.byteAnd(-1, 0x1FF));
  rec('byte 127 & 0x80=' + BIT.byteAnd(127, 0x80));
  rec('short -1 & 0xFFFF=' + BIT.shortAnd(-1, 0xFFFF));
  rec('short -32768 & 0x7FFF=' + BIT.shortAnd(-32768, 0x7FFF));
  rec('short 4660 & 0x00FF=' + BIT.shortAnd(4660, 0x00FF));
  rec('short -1 & 0x1FFFF=' + BIT.shortAnd(-1, 0x1FFFF));
  rec('int 2147483647 & 0xFFFFFFFFL=' + BIT.intAnd(2147483647, BigInt(0xFFFFFFFF)).toString());
  rec('int -1 & 0xFFFFFFFFL=' + BIT.intAnd(-1, BigInt(0xFFFFFFFF)).toString());
  rec('int -1 & 0x1FFFFFFFFL=' + BIT.intAnd(-1, BigInt(0x1FFFFFFFF)).toString());

  // s02 ByteBuffer scalars
  scenario('s02_bytebuffer_scalars');
  {
    const data: Uint8Array = bytes('017F80FF123456789ABCDEF080000001FFFFFFFFFFFFFFFF');
    const buffer = BB.ByteBuffer.wrap(data);
    rec('u8@0=' + EXT.readUInt8(buffer, 0));
    rec('u8@2=' + EXT.readUInt8(buffer, 2));
    rec('u8@3=' + EXT.readUInt8(buffer, 3));
    buffer.position(0);
    const seq0: number = EXT.readUInt8(buffer);
    const seq1: number = EXT.readUInt8(buffer);
    rec('u8seq=' + seq0 + ',' + seq1 + ' pos=' + buffer.position());
    rec('u16@4=' + EXT.readUInt16(buffer, 4));
    rec('u16@2=' + EXT.readUInt16(buffer, 2));
    rec('u32@4=' + EXT.readUInt32(buffer, 4));
    rec('u32@8=' + EXT.readUInt32(buffer, 8));
    buffer.position(4);
    const seq32: number = EXT.readUInt32(buffer);
    rec('u32seq=' + seq32 + ' pos=' + buffer.position());
    rec('u64@12=' + EXT.readUInt64(buffer, 12).toString());
    rec('u64@4=' + EXT.readUInt64(buffer, 4).toString());
    rec('u64@16=' + EXT.readUInt64(buffer, 16).toString());
    rec('u64pos=' + buffer.position());
    const errs: string[] = [];
    try {
      buffer.position(data.length + 1);
      errs.push('pos+1=none');
    } catch (e) {
      errs.push('pos+1=' + errorName(e as Object));
    }
    try {
      buffer.position(-1);
      errs.push('pos-1=none');
    } catch (e) {
      errs.push('pos-1=' + errorName(e as Object));
    }
    try {
      EXT.readUInt32(buffer, 21);
      errs.push('underflow=none');
    } catch (e) {
      errs.push('underflow=' + errorName(e as Object));
    }
    rec('errors=' + errs.join(';'));
  }

  // s03 ByteBuffer arrays
  scenario('s03_bytebuffer_arrays');
  {
    const data: Uint8Array = bytes('00010203FFFE0102F0F1F2F38000000111223344');
    const buffer = BB.ByteBuffer.wrap(data);
    rec('ba@2,4=' + hex(EXT.readByteArray(buffer, 2, 4)) + ' pos=' + buffer.position());
    rec('ba4=' + hex(EXT.readByteArray(buffer, 4)) + ' pos=' + buffer.position());
    rec('ia@0,2=' + ints(EXT.readIntArray(buffer, 0, 2)) + ' pos=' + buffer.position());
    rec('u16a@4,3=' + ints(EXT.readUInt16Array(buffer, 4, 3)) + ' pos=' + buffer.position());
    rec('ia@8,1=' + ints(EXT.readIntArray(buffer, 8, 1)));
    rec('u16a@0,2=' + ints(EXT.readUInt16Array(buffer, 0, 2)));
    rec('ba0@0,0=' + hex(EXT.readByteArray(buffer, 0, 0)) + ' pos=' + buffer.position());
    rec('ba1=' + hex(EXT.readByteArray(buffer, 1)) + ' pos=' + buffer.position());
  }

  // s04 ByteBuffer strings
  scenario('s04_bytebuffer_strings');
  {
    const utf8 = CS.forName('UTF-8');
    const cp1252 = CS.forName('windows-1252');
    const data: Uint8Array = bytes('4D4F424945585448E4B9A6E5908D809394E99285C3A9E9E8');
    const buffer = BB.ByteBuffer.wrap(data);
    rec('s@0,4=' + esc(EXT.readString(buffer, 0, 4)));
    rec('s@8,6=' + esc(EXT.readString(buffer, 8, 6)));
    rec('s@8,6,u8=' + esc(EXT.readString(buffer, 8, 6, utf8)));
    rec('s@14,6,cp=' + esc(EXT.readString(buffer, 14, 6, cp1252)));
    rec('s@20,2,u8=' + esc(EXT.readString(buffer, 20, 2, utf8)));
    rec('s@22,2,cp=' + esc(EXT.readString(buffer, 22, 2, cp1252)));
    buffer.position(4);
    rec('sSeq=' + esc(EXT.readString(buffer, 2)) + ' pos=' + buffer.position());
    rec('s@0,4,u8=' + esc(EXT.readString(buffer, 0, 4, utf8)) + ' pos=' + buffer.position());
  }

  // s05 PlainDecompressor
  scenario('s05_plain_decompressor');
  {
    const dec = new PLAIN.PlainDecompressor();
    const data: Uint8Array = bytes('00017F80FF');
    const empty: Uint8Array = new Uint8Array(0);
    const outEmpty: Uint8Array = dec.decompress(empty);
    rec('empty len=' + outEmpty.length + ' sameRef=' + (outEmpty === empty));
    const out: Uint8Array = dec.decompress(data);
    rec('bytes=' + hex(out) + ' sameRef=' + (out === data));
    const text: Uint8Array = CS.utf8Encode('legado-中文');
    rec('text=' + esc(CS.forName('UTF-8').decode(dec.decompress(text))) + ' sameRef=' + (dec.decompress(text) === text));
    const dec2 = new PLAIN.PlainDecompressor();
    const again: Uint8Array = dec2.decompress(data);
    rec('cross=' + hex(again) + ' sameRef=' + (again === data));
  }

  // s06 LZ77 literals and spaces
  scenario('s06_lz77_literals_and_spaces');
  {
    const dec = new LZ.Lz77Decompressor(64);
    const inputs: string[] = [
      '41 42 7F 00 09',
      '01 5A',
      '03 61 62 63',
      '08 41 42 43 44 45 46 47 48',
      '05 41 42',
      'C0 FF E1 80 81 BF',
    ];
    for (let i = 0; i < inputs.length; i++) {
      const out: Uint8Array = dec.decompress(bytes(inputs[i]));
      rec('in' + i + ' len=' + out.length + ' hex=' + hex(out) + ' latin1=' + latin(out));
    }
    const dec2 = new LZ.Lz77Decompressor(4096);
    const byteAll: Uint8Array = new Uint8Array(256);
    for (let i = 0; i < 256; i++) {
      byteAll[i] = i;
    }
    rec('struct-fill=' + digest(dec2.decompress(byteAll)));
  }

  // s07 LZ77 backrefs
  scenario('s07_lz77_backrefs');
  {
    const dec = new LZ.Lz77Decompressor(64);
    const inputs: string[] = [
      '41 42 43 80 18',
      '41 42 80 0D',
      '41 42 43 44 80 27',
      '41 80 10',
      '41 42 80 00',
      '41 80',
    ];
    for (let i = 0; i < inputs.length; i++) {
      const out: Uint8Array = dec.decompress(bytes(inputs[i]));
      rec('in' + i + ' len=' + out.length + ' hex=' + hex(out) + ' latin1=' + latin(out));
    }
  }

  // s08 LZ77 pool reuse and bounds
  scenario('s08_lz77_pool_reuse_and_bounds');
  {
    const dec = new LZ.Lz77Decompressor(4096);
    const first: Uint8Array = dec.decompress(bytes('41 42 43 80 18'));
    const second: Uint8Array = dec.decompress(bytes('44 45 46 47 80 27'));
    const fresh: Uint8Array = new LZ.Lz77Decompressor(4096).decompress(bytes('44 45 46 47 80 27'));
    rec('first=' + hex(first));
    let equal: boolean = second.length === fresh.length;
    if (equal) {
      for (let i = 0; i < second.length; i++) {
        if (second[i] !== fresh[i]) {
          equal = false;
          break;
        }
      }
    }
    rec('second=' + hex(second) + ' fresh=' + hex(fresh) + ' equal=' + equal);
    const inBuf: Uint8Array = new Uint8Array(256 * 9 + 2);
    let p: number = 0;
    for (let i = 0; i < 256; i++) {
      inBuf[p] = 0x08;
      p++;
      for (let j = 0; j < 8; j++) {
        inBuf[p] = j;
        p++;
      }
    }
    inBuf[p] = 0xBF; p++;
    inBuf[p] = 0xF8; p++;
    const big: Uint8Array = dec.decompress(inBuf);
    rec('large=' + digest(big));
    try {
      new LZ.Lz77Decompressor(4).decompress(bytes('41 42 43 44 45'));
      rec('overflow=none');
    } catch (e) {
      rec('overflow=' + errorName(e as Object));
    }
  }

  // s09 PalmDocHeader
  scenario('s09_palmdoc_header');
  {
    const palmRow = (h: Object): string => {
      const x = h as PalmDocHeaderLike;
      return 'compression=' + x.compression + '|numTextRecords=' + x.numTextRecords +
        '|recordSize=' + x.recordSize + '|encryption=' + x.encryption;
    };
    rec('a=' + palmRow(new PDEF.PalmDocHeader(2, 1234, 4096, 0)));
    rec('b=' + palmRow(new PDEF.PalmDocHeader(17480, 65535, 0, 1)));
    rec('c=' + palmRow(new PDEF.PalmDocHeader(-1, -2, 3, 4)));
  }

  // s10 MobiHeader
  scenario('s10_mobi_header');
  {
    const mobiRow = (h: Object): string => {
      const x = h as MobiHeaderLike;
      return 'identifier=' + x.identifier + '|length=' + x.length + '|type=' + x.type +
        '|encoding=' + x.encoding + '|uid=' + x.uid + '|version=' + x.version +
        '|titleOffset=' + x.titleOffset + '|titleLength=' + x.titleLength +
        '|localeRegion=' + x.localeRegion + '|localeLanguage=' + x.localeLanguage +
        '|resourceStart=' + x.resourceStart + '|huffcdic=' + x.huffcdic +
        '|numHuffcdic=' + x.numHuffcdic + '|exthFlag=' + x.exthFlag +
        '|trailingFlags=' + x.trailingFlags + '|indx=' + x.indx +
        '|title=' + esc(x.title) + '|languege=' + x.languege;
    };
    rec('a=' + mobiRow(new MH.MobiHeader('MOBI', 232, 2, 65001, 42, 8, 416, 12, 0, 9, 123, 7, 3, 64, 1, 5, '书名', 'en')));
    rec('b=' + mobiRow(new MH.MobiHeader('X', -1, 0, 1252, -7, 6, 0, 0, 1, 4, -1, 0, 0, 0, 0, 0, '', '')));
  }

  // s11 KF8Header
  scenario('s11_kf8_header');
  {
    const kf8Row = (h: Object): string => {
      const x = h as KF8HeaderLike;
      return 'fdst=' + x.fdst + '|numFdst=' + x.numFdst + '|frag=' + x.frag +
        '|skel=' + x.skel + '|guide=' + x.guide;
    };
    rec('a=' + kf8Row(new KF.KF8Header(220, 2, 1, 2, 3)));
    rec('b=' + kf8Row(new KF.KF8Header(0, -1, 0, -2, 0)));
  }

  // s12 MobiEntryHeaders
  scenario('s12_mobi_entry_headers');
  {
    const anyText = (v: Object): string => {
      if (typeof v === 'string') {
        return 's:' + v;
      }
      if (typeof v === 'number') {
        return 'i:' + v;
      }
      if (Array.isArray(v)) {
        const arr: Object[] = v as Object[];
        return 'l:' + arr.join(',');
      }
      return '?' + String(v);
    };
    const entryRow = (h: Object): string => {
      const x = h as MobiEntryHeadersLike;
      const keys: string[] = Array.from(x.exth.keys()).sort();
      const parts: string[] = [];
      for (let i = 0; i < keys.length; i++) {
        parts.push(keys[i] + '=' + anyText(x.exth.get(keys[i]) as Object));
      }
      const exth: string = parts.join(';');
      let kf8: string = '<null>';
      if (x.kf8 !== null) {
        kf8 = x.kf8.fdst + ',' + x.kf8.numFdst + ',' + x.kf8.frag + ',' + x.kf8.skel + ',' + x.kf8.guide;
      }
      return 'palmdoc=' + x.palmdoc.compression + ',' + x.palmdoc.numTextRecords + ',' +
        x.palmdoc.recordSize + ',' + x.palmdoc.encryption +
        ' mobi=' + x.mobi.identifier + '/' + x.mobi.title + '/' + x.mobi.languege + '/' + x.mobi.uid +
        ' exth=[' + exth + '] kf8=' + kf8;
    };
    const pd = new PDEF.PalmDocHeader(2, 1234, 4096, 0);
    const mh = new MH.MobiHeader('MOBI', 232, 2, 65001, 42, 8, 416, 12, 0, 9, 123, 7, 3, 64, 1, 5, '书名', 'en');
    const exth: Map<string, Object> = new Map<string, Object>();
    exth.set('title', '书名');
    exth.set('creator', ['甲', '乙']);
    exth.set('numResources', 3);
    exth.set('publisher', 'pub');
    exth.set('emptyList', new Array<string>());
    rec('nullkf8=' + entryRow(new MEH.MobiEntryHeaders(pd, mh, exth, null)));
    const kf = new KF.KF8Header(220, 2, 1, 2, 3);
    rec('kf8=' + entryRow(new MEH.MobiEntryHeaders(pd, mh, new Map<string, Object>(), kf)));
  }

  // s13 ExthRecordType
  scenario('s13_exth_record_type');
  {
    const exthRow = (e: Object): string => {
      const x = e as ExthRecordTypeLike;
      return x.name + '|' + x.type + '|' + x.many;
    };
    rec('default=' + exthRow(new EX.ExthRecordType('publisher')));
    rec('creator=' + exthRow(new EX.ExthRecordType('creator', 'string', true)));
    rec('boundary=' + exthRow(new EX.ExthRecordType('boundary', 'uint')));
    rec('named=' + exthRow(new EX.ExthRecordType('x', undefined, true)));
    rec('all=' + exthRow(new EX.ExthRecordType('whole', 'uint', true)));
    rec('empty=' + exthRow(new EX.ExthRecordType('', '', false)));
  }

  flush();
  process.stdout.write(JSON.stringify(scenarios) + '\n');
}

interface PalmDocHeaderLike {
  compression: number;
  numTextRecords: number;
  recordSize: number;
  encryption: number;
}

interface MobiHeaderLike {
  identifier: string;
  length: number;
  type: number;
  encoding: number;
  uid: number;
  version: number;
  titleOffset: number;
  titleLength: number;
  localeRegion: number;
  localeLanguage: number;
  resourceStart: number;
  huffcdic: number;
  numHuffcdic: number;
  exthFlag: number;
  trailingFlags: number;
  indx: number;
  title: string;
  languege: string;
}

interface KF8HeaderLike {
  fdst: number;
  numFdst: number;
  frag: number;
  skel: number;
  guide: number;
}

interface MobiEntryHeadersLike {
  palmdoc: PalmDocHeaderLike;
  mobi: MobiHeaderLike;
  exth: Map<string, Object>;
  kf8: KF8HeaderLike | null;
}

interface ExthRecordTypeLike {
  name: string;
  type: string;
  many: boolean;
}

main().catch((err: Error): void => {
  process.stderr.write('replay failed: ' + String(err) + '\n');
  process.exit(1);
});
