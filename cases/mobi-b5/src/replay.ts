// cases/mobi-b5/src/replay.ts —— 与 harness/Main.kt 的 12 个场景逐行对应；
// 被测物是 .tmp/tree 里由 prepare.mjs 从产品 .ets 转出的 .ts 真身（只改 import 后缀与 @kit 替身）。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const CASE = join(HERE, '..');
const TREE = join(CASE, '.tmp', 'tree', 'entry', 'src', 'main', 'ets');
const FIXTURES = JSON.parse(readFileSync(join(CASE, 'fixtures.json'), 'utf8')) as Record<string, string>;
const FIX_DIR = join(CASE, '.tmp', 'fixtures');
mkdirSync(FIX_DIR, { recursive: true });
for (const k of Object.keys(FIXTURES)) {
  writeFileSync(join(FIX_DIR, k + '.pdb'), Buffer.from(FIXTURES[k], 'hex'));
}

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = '';

function flush(): void {
  if (current === '') return;
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}
function scenario(name: string): void { flush(); current = name; }
function rec(text: string): void { rows.push(text); }

function esc(s: string): string {
  let b: string = '';
  for (let i = 0; i < s.length; i++) {
    const c: number = s.charCodeAt(i);
    if (c === 0x22) b += '\\"';
    else if (c === 0x5C) b += '\\\\';
    else if (c === 0x0A) b += '\\n';
    else if (c === 0x0D) b += '\\r';
    else if (c === 0x09) b += '\\t';
    else if (c < 0x20 || c === 0x7F) b += '\\u' + c.toString(16).padStart(4, '0');
    else b += String.fromCharCode(c);
  }
  return b;
}

function bytes(hexText: string): Uint8Array {
  const clean: string = hexText.replace(/ /g, '');
  const out: Uint8Array = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(clean.substring(i * 2, i * 2 + 2), 16);
  return out;
}

function hex(data: Uint8Array): string {
  let s: string = '';
  for (let i = 0; i < data.length; i++) s += data[i].toString(16).padStart(2, '0');
  return s;
}

function latin(data: Uint8Array): string {
  let s: string = '';
  for (let i = 0; i < data.length; i++) s += String.fromCharCode(data[i]);
  return esc(s);
}

function fixture(name: string): string {
  return join(FIX_DIR, name + '.pdb');
}

function metaRow(m: any): string {
  return 'identifier=' + esc(m.identifier) + '|title=' + esc(m.title) +
    '|author=' + (m.author as string[]).map((x: string): string => esc(x)).join(',') +
    '|publisher=' + esc(m.publisher) + '|language=' + esc(m.language) +
    '|published=' + esc(m.published) + '|description=' + esc(m.description) +
    '|subject=' + (m.subject as string[]).map((x: string): string => esc(x)).join(',') + '|rights=' + esc(m.rights);
}

function exthRow(book: any): string {
  const exth: Map<string, Object> = book.headers.exth;
  const keys: string[] = Array.from(exth.keys()).sort();
  const parts: string[] = [];
  for (const k of keys) {
    const v: Object | undefined = exth.get(k);
    let text: string;
    if (Array.isArray(v)) text = (v as Object[]).map((x: Object): string => String(x)).join(',');
    else text = String(v);
    parts.push('exth[' + k + ']=' + esc(text));
  }
  return parts.join(';');
}

function walkNcx(prefix: string, item: any): void {
  const pos: string = item.pos === null ? 'null' : (item.pos as number[]).join(',');
  const children: string = item.children === null ? 'null' : String((item.children as Object[]).length);
  rec(prefix + '|index=' + item.index + '|offset=' + String(item.offset) + '|size=' + String(item.size) +
    '|label=' + esc(item.label) + '|heading=' + String(item.headingLevel) + '|pos=' + pos +
    '|parent=' + String(item.parent) + '|first=' + String(item.firstChild) + '|last=' + String(item.lastChild) +
    '|children=' + children);
  if (item.children !== null) {
    const kids: any[] = item.children;
    for (let i = 0; i < kids.length; i++) walkNcx(prefix + '.' + i, kids[i]);
  }
}

async function main(): Promise<void> {
  const { PDBFile } = await import('file://' + TREE + '/lib/mobi/PDBFile.ts');
  const { MobiReader } = await import('file://' + TREE + '/lib/mobi/MobiReader.ts');
  const { HuffcdicDecompressor } = await import('file://' + TREE + '/lib/mobi/decompress/HuffcdicDecompressor.ts');
  const { CDICEntry } = await import('file://' + TREE + '/lib/mobi/decompress/CDICData.ts');
  const { MobiMetadata } = await import('file://' + TREE + '/lib/mobi/entities/MobiMetadata.ts');

  // s01 PDBFile
  scenario('s01_pdb_file');
  {
    const pdb = new PDBFile(fixture('basic'));
    rec('name=' + esc(pdb.name));
    rec('type=' + esc(pdb.type));
    rec('creator=' + esc(pdb.creator));
    rec('recordCount=' + pdb.recordCount);
    for (let i = 0; i < pdb.recordCount; i++) rec('rec' + i + '=' + hex(pdb.getRecordData(i).array()));
    rec('pos0=' + pdb.getRecordData(0).position());
    rec('pos4=' + pdb.getRecordData(4).position());
    try { pdb.getRecordData(-1); rec('neg=none'); } catch (e) { rec('neg=' + (e as Error).message); }
    try { pdb.getRecordData(5); rec('over=none'); } catch (e) { rec('over=' + (e as Error).message); }
    pdb.close();
    rec('closed');
  }

  // s02 MobiReader KF6 basic
  scenario('s02_mobi_reader_kf6_basic');
  {
    const book: any = new MobiReader().readMobi(fixture('basic'));
    rec('class=' + book.constructor.name);
    const p: any = book.headers.palmdoc;
    rec('palmdoc=compression:' + p.compression + ',numTextRecords:' + p.numTextRecords +
      ',recordSize:' + p.recordSize + ',encryption:' + p.encryption);
    const m: any = book.mobi;
    rec('mobi=identifier:' + esc(m.identifier) + ',length:' + m.length + ',type:' + m.type +
      ',encoding:' + m.encoding + ',uid:' + m.uid + ',version:' + m.version +
      ',titleOffset:' + m.titleOffset + ',titleLength:' + m.titleLength +
      ',localeRegion:' + m.localeRegion + ',localeLanguage:' + m.localeLanguage +
      ',resourceStart:' + m.resourceStart + ',huffcdic:' + m.huffcdic +
      ',numHuffcdic:' + m.numHuffcdic + ',exthFlag:' + m.exthFlag +
      ',trailingFlags:' + m.trailingFlags + ',indx:' + m.indx +
      ',title:' + esc(m.title) + ',languege:' + esc(m.languege));
    const k: any = book.headers.kf8;
    rec('kf8=' + (k === null ? 'null' : 'fdst:' + k.fdst + ',numFdst:' + k.numFdst + ',frag:' + k.frag + ',skel:' + k.skel + ',guide:' + k.guide));
    rec('exthSize=' + book.headers.exth.size);
    rec('metadata=' + metaRow(book.metadata));
    rec('mobiIdentity=' + (book.mobi === book.headers.mobi));
    book.close();
  }

  // s03 EXTH + encoding
  scenario('s03_mobi_reader_exth_encoding');
  {
    const book: any = new MobiReader().readMobi(fixture('exth'));
    rec('title=' + esc(book.mobi.title));
    rec('encoding=' + book.mobi.encoding);
    rec('language=' + esc(book.mobi.languege));
    rec('uid=' + book.mobi.uid);
    rec('charset=' + book.charset.name.toLowerCase());
    rec('exthSize=' + book.headers.exth.size);
    const { MobiReader: MR } = await import('file://' + TREE + '/lib/mobi/MobiReader.ts');
    rec('exthTypeCount=' + MR.exthRecordTypeMap.size);
    rec(exthRow(book));
    rec('metadata=' + metaRow(book.metadata));
    const cover: Uint8Array | null = book.getCover();
    rec('cover=' + (cover === null ? 'null' : hex(cover)));
    rec('res0=' + hex(book.getResource(0).array()));
    rec('res1=' + hex(book.getResource(1).array()));
    rec('maxRes=' + book.getResource(1).array().length);
    book.close();
  }

  // s04 language
  scenario('s04_mobi_reader_language');
  {
    for (const name of ['lang_zh', 'lang_en_null', 'lang_zh_oor', 'lang_unknown']) {
      const book: any = new MobiReader().readMobi(fixture(name));
      rec(name + '=' + esc(book.mobi.languege));
      book.close();
    }
  }

  // s05 errors
  scenario('s05_mobi_reader_errors');
  {
    for (const name of ['err_missing_mobi', 'err_bad_exth', 'err_charset', 'err_comp', 'err_bad_huff', 'err_bad_cdic']) {
      try {
        const book: any = new MobiReader().readMobi(fixture(name));
        const cls: string = book.constructor.name;
        book.close();
        rec(name + '=ok:' + cls);
      } catch (e) {
        rec(name + '=err:' + esc((e as Error).message));
      }
    }
  }

  // s06 KF8 direct
  scenario('s06_mobi_reader_kf8_direct');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_direct'));
    rec('class=' + book.constructor.name);
    rec('version=' + book.mobi.version);
    rec('title=' + esc(book.mobi.title));
    rec('lang=' + esc(book.mobi.languege));
    rec('charset=' + book.charset.name);
    const k: any = book.headers.kf8;
    rec('kf8=fdst:' + k.fdst + ',numFdst:' + k.numFdst + ',frag:' + k.frag + ',skel:' + k.skel + ',guide:' + k.guide);
    rec('text0=' + latin(book.getTextRecord(0)));
    const data3: any = book.getIndexData(3);
    rec('idx3=size:' + data3.table.length + ',cncx:' + data3.cncx.size);
    rec('metadata=' + metaRow(book.metadata));
    book.close();
  }

  // s07 boundary
  scenario('s07_mobi_reader_boundary');
  {
    const book: any = new MobiReader().readMobi(fixture('boundary_main'));
    rec('class=' + book.constructor.name);
    rec('version=' + book.mobi.version);
    rec('title=' + esc(book.mobi.title));
    rec('uid=' + book.mobi.uid);
    rec('text0=' + latin(book.getTextRecord(0)));
    rec('record0Head=' + hex(book.getRecord(0).array().slice(0, 16)));
    rec('record0Len=' + book.getRecord(0).array().length);
    rec('resource0=' + latin(book.getResource(0).array()));
    rec('metadata=' + metaRow(book.metadata));
    const bad: any = new MobiReader().readMobi(fixture('bad_boundary'));
    rec('badClass=' + bad.constructor.name);
    rec('badVersion=' + bad.mobi.version);
    rec('badTitle=' + esc(bad.mobi.title));
    rec('badText0=' + latin(bad.getTextRecord(0)));
    rec('badRecord0Len=' + bad.getRecord(0).array().length);
    book.close();
    bad.close();
  }

  // s08 text + stream
  scenario('s08_mobibook_text_stream');
  {
    const book: any = new MobiReader().readMobi(fixture('basic'));
    rec('t0=' + latin(book.getTextRecord(0)));
    rec('t1=' + latin(book.getTextRecord(1)));
    rec('t2Bug=' + hex(book.getTextRecord(2)));
    const neg: Uint8Array = book.getTextRecord(-1);
    rec('negLen=' + neg.length + '|head=' + hex(neg.subarray(0, 8)));
    try { book.getTextRecord(99); rec('oob=none'); } catch (e) { rec('oob=' + (e as Error).message); }
    const ncx: any = book.getNCX();
    rec('basicNcx=' + (ncx === null ? 'null' : String(ncx.length)));
    rec('record1=' + hex(book.getRecord(1).array()));
    rec('resource0=' + hex(book.getResource(0).array()));
    rec('resource1=' + hex(book.getResource(1).array()));
    const st: any = book.getTextRecordInputStream();
    const b3: Uint8Array = new Uint8Array(3);
    const n3: number = st.readBytes(b3);
    rec('s1.read3=' + latin(b3.subarray(0, n3)) + '|n=' + n3 + '|avail=' + st.available());
    rec('s1.skip2=' + st.skip(2) + '|avail=' + st.available());
    rec('s1.read1=' + st.read() + '|avail=' + st.available());
    rec('s1.skip0=' + st.skip(0) + '|avail=' + st.available());
    rec('s1.skip1=' + st.skip(1) + '|avail=' + st.available());
    rec('s1.read1b=' + st.read() + '|avail=' + st.available());
    const b3b: Uint8Array = new Uint8Array(3);
    const n3b: number = st.readBytes(b3b);
    rec('s1.read3b=' + latin(b3b.subarray(0, n3b)) + '|n=' + n3b + '|avail=' + st.available());
    const b5: Uint8Array = new Uint8Array(5);
    const n5: number = st.readBytes(b5);
    rec('s1.read5=' + latin(b5.subarray(0, n5)) + '|n=' + n5 + '|avail=' + st.available());
    rec('s1.eofRead=' + st.readBytes(new Uint8Array(2)) + '|avail=' + st.available());
    rec('s1.eofRead1=' + st.read() + '|avail=' + st.available());
    const st2: any = book.getTextRecordInputStream();
    rec('s2.skip8=' + st2.skip(8) + '|avail=' + st2.available());
    rec('s2.read=' + st2.read() + '|avail=' + st2.available());
    const st3: any = book.getTextRecordInputStream();
    rec('s3.skip12=' + st3.skip(12) + '|avail=' + st3.available());
    rec('s3.read=' + st3.read() + '|avail=' + st3.available());
    book.close();
  }

  // s09 trailing + lz
  scenario('s09_mobibook_trailing_lz');
  {
    for (const name of ['trailing1', 'trailing3', 'lz']) {
      const book: any = new MobiReader().readMobi(fixture(name));
      rec(name + '=' + latin(book.getTextRecord(0)));
      rec(name + '.textFlags=' + book.mobi.trailingFlags);
      book.close();
    }
  }

  // s10 huffcdic
  scenario('s10_huffcdic');
  {
    const hb: any = new MobiReader().readMobi(fixture('huff'));
    rec('huff.text0=' + hb.getTextRecord(0).length + ':' + latin(hb.getTextRecord(0)));
    const hd: any = new HuffcdicDecompressor(hb, hb.mobi);
    for (const h of ['80', '7F', '00', 'AA', 'AA55', '0000', 'FF']) {
      const out: Uint8Array = hd.decompress(bytes(h));
      rec('h' + h + '=' + out.length + ':' + latin(out));
    }
    const zeroAgain: Uint8Array = hd.decompress(bytes('00'));
    rec('h00again=' + zeroAgain.length + ':' + latin(zeroAgain));
    rec('resource0=' + latin(hb.getResource(0).array()));
    hb.close();
  }

  // s11 index + ncx
  scenario('s11_index_ncx');
  {
    const book: any = new MobiReader().readMobi(fixture('indx'));
    const data: any = book.getIndexData(2);
    rec('tableSize=' + data.table.length);
    for (let i = 0; i < data.table.length; i++) {
      const e: any = data.table[i];
      const tags: string = (e.tags as any[]).map((t: any): string => t.tagId + ':' + (t.tagValues as number[]).join('/')).join(',');
      const keys: string = Array.from((e.tagMap as Map<number, any>).keys()).sort((a: number, b: number): number => a - b).join(',');
      rec('entry' + i + '|label=' + esc(e.label) + '|tags=' + tags + '|keys=' + keys);
    }
    const cncxKeys: number[] = Array.from((data.cncx as Map<number, string>).keys()).sort((a: number, b: number): number => a - b);
    for (const k of cncxKeys) rec('cncx[' + k + ']=' + esc((data.cncx as Map<number, string>).get(k) as string));
    const ncx: any = book.getNCX();
    if (ncx === null) rec('ncx=null');
    else {
      rec('ncxRoots=' + ncx.length);
      for (let i = 0; i < ncx.length; i++) walkNcx('n' + i, ncx[i]);
    }
    book.close();
  }

  // s12 entities direct
  scenario('s12_entities_direct');
  {
    const md: any = new MobiMetadata('id1', 'Title', ['A', 'B'], 'Pub', 'en', '2020', 'Desc', ['S1'], 'Rights');
    rec('md=' + metaRow(md));
    const e: any = new CDICEntry(new Uint8Array([1, 2, 3]), false);
    rec('cdicBefore=' + hex(e.data) + ',' + e.decompressed);
    e.data = new Uint8Array([9]);
    e.decompressed = true;
    rec('cdicAfter=' + hex(e.data) + ',' + e.decompressed);
  }

  flush();
  process.stdout.write(JSON.stringify(scenarios) + '\n');
}

main().catch((err: Error): void => {
  process.stderr.write('replay failed: ' + String(err) + '\n');
  process.exit(1);
});
