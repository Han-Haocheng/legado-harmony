// cases/mobi-b34/src/replay.ts —— 与 harness/Main.kt 的 13 个场景逐行对应；
// 被测物是 .tmp/tree 里由 prepare.mjs 从产品 .ets 转出的 .ts 真身（只改 import 后缀）。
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

function nv(v: number | null): string {
  return v === null ? '<null>' : String(v);
}

function sv(v: string | null | undefined): string {
  return v === null || v === undefined ? '<null>' : v;
}

function indxRow(o: Object): string {
  const h = o as IndxHeaderLike;
  return 'magic=' + esc(h.magic) + '|length=' + h.length + '|type=' + h.type + '|idxt=' + h.idxt +
    '|numRecords=' + h.numRecords + '|encoding=' + h.encoding + '|language=' + h.language +
    '|total=' + h.total + '|ordt=' + h.ordt + '|ligt=' + h.ligt + '|numLigt=' + h.numLigt +
    '|numCncx=' + h.numCncx;
}

function tagxHeaderRow(o: Object): string {
  const h = o as TagxHeaderLike;
  return 'magic=' + esc(h.magic) + '|length=' + h.length + '|numControlBytes=' + h.numControlBytes;
}

function tagxTagRow(o: Object): string {
  const t = o as TagxTagLike;
  return 'tag=' + t.tag + '|numValues=' + t.numValues + '|bitmask=' + t.bitmask + '|controlByte=' + t.controlByte;
}

function ptagxRow(o: Object): string {
  const w = o as PtagxLike;
  return 'tag=' + w.tag + '|tagValueCount=' + w.tagValueCount + '|valueCount=' + nv(w.valueCount) +
    '|valueBytes=' + nv(w.valueBytes);
}

function indexTagRow(o: Object): string {
  const t = o as IndexTagLike;
  return 'tagId=' + t.tagId + '|tagValues=' + t.tagValues.join(',');
}

function valuesOf(t: IndexTagLike | undefined): string {
  return t === undefined ? '<null>' : t.tagValues.join('/');
}

function skeletonRow(o: Object): string {
  const k = o as SkeletonLike;
  return 'index=' + k.index + '|name=' + esc(k.name) + '|numFrag=' + k.numFrag +
    '|offset=' + k.offset + '|length=' + k.length;
}

function fragmentRow(o: Object): string {
  const f = o as FragmentLike;
  return 'insertOffset=' + f.insertOffset + '|selector=' + esc(f.selector) + '|index=' + f.index +
    '|offset=' + f.offset + '|length=' + f.length;
}

function kf8PosRow(o: Object): string {
  const k = o as KF8PosLike;
  return 'fid=' + k.fid + '|offset=' + k.offset;
}

function kf8ResourceRow(o: Object): string {
  const r = o as KF8ResourceLike;
  return 'resourceType=' + esc(r.resourceType) + '|id=' + r.id + '|type=' + esc(r.type);
}

function ncxChildren(cs: NCXLike[] | null): string {
  if (cs === null) {
    return '<null>';
  }
  return '[' + cs.map((c: NCXLike): string => c.index + ':' + esc(c.label) + ':' + (c.children === null ? '<null>' : String(c.children.length))).join(';') + ']';
}

function ncxRow(o: Object): string {
  const n = o as NCXLike;
  return 'index=' + n.index + '|offset=' + nv(n.offset) + '|size=' + nv(n.size) + '|label=' + esc(n.label) +
    '|headingLevel=' + nv(n.headingLevel) + '|pos=' + (n.pos === null ? '<null>' : n.pos.join('/')) +
    '|parent=' + nv(n.parent) + '|firstChild=' + nv(n.firstChild) + '|lastChild=' + nv(n.lastChild) +
    '|children=' + ncxChildren(n.children);
}

function tocRow(o: Object): string {
  const t = o as TOCLike;
  let subitems: string = '<null>';
  if (t.subitems !== null) {
    subitems = '[' + t.subitems.map((s: TOCLike): string => tocRow(s)).join(';') + ']';
  }
  return 'label=' + esc(t.label) + '|href=' + esc(t.href) + '|subitems=' + subitems;
}

async function main(): Promise<void> {
  const IH = await import('file://' + TREE + '/lib/mobi/entities/IndxHeader.ts');
  const TH = await import('file://' + TREE + '/lib/mobi/entities/TagxHeader.ts');
  const TT = await import('file://' + TREE + '/lib/mobi/entities/TagxTag.ts');
  const PT = await import('file://' + TREE + '/lib/mobi/entities/Ptagx.ts');
  const IT = await import('file://' + TREE + '/lib/mobi/entities/IndexTag.ts');
  const IE = await import('file://' + TREE + '/lib/mobi/entities/IndexEntry.ts');
  const ID = await import('file://' + TREE + '/lib/mobi/entities/IndexData.ts');
  const SK = await import('file://' + TREE + '/lib/mobi/entities/Skeleton.ts');
  const FR = await import('file://' + TREE + '/lib/mobi/entities/Fragment.ts');
  const KP = await import('file://' + TREE + '/lib/mobi/entities/KF8Pos.ts');
  const KR = await import('file://' + TREE + '/lib/mobi/entities/KF8Resource.ts');
  const NCXD = await import('file://' + TREE + '/lib/mobi/entities/NCX.ts');
  const TOCD = await import('file://' + TREE + '/lib/mobi/entities/TOC.ts');

  // s01 IndxHeader
  scenario('s01_indx_header');
  rec('a=' + indxRow(new IH.IndxHeader('INDX', 192, 0, 20, 4, 65001, 9, 13, 0, 16, 2, 1)));
  rec('b=' + indxRow(new IH.IndxHeader('TAGX', -1, 2147483647, 0, -2147483648, 0, -1, 0, -1, 0, -1, 0)));
  rec('c=' + indxRow(new IH.IndxHeader('', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)));

  // s02 TagxHeader
  scenario('s02_tagx_header');
  rec('a=' + tagxHeaderRow(new TH.TagxHeader('TAGX', 36, 4)));
  rec('b=' + tagxHeaderRow(new TH.TagxHeader('', -1, 65535)));

  // s03 TagxTag
  scenario('s03_tagx_tag');
  rec('a=' + tagxTagRow(new TT.TagxTag(1, 1, 0, 0)));
  rec('b=' + tagxTagRow(new TT.TagxTag(255, -1, 65535, 4)));
  rec('c=' + tagxTagRow(new TT.TagxTag(0, 2147483647, -2147483648, 255)));

  // s04 Ptagx
  scenario('s04_ptagx');
  rec('a=' + ptagxRow(new PT.Ptagx(1, 2, 3, 4)));
  rec('b=' + ptagxRow(new PT.Ptagx(3, 1, null, 7)));
  rec('c=' + ptagxRow(new PT.Ptagx(4, 5, 2, null)));
  rec('d=' + ptagxRow(new PT.Ptagx(0, 0, null, null)));
  rec('e=' + ptagxRow(new PT.Ptagx(-1, 2147483647, -5, null)));

  // s05 IndexTag
  scenario('s05_index_tag');
  rec('a=' + indexTagRow(new IT.IndexTag(1, [10, 20, 30])));
  rec('b=' + indexTagRow(new IT.IndexTag(6, new Array<number>())));
  rec('c=' + indexTagRow(new IT.IndexTag(-1, [0, -1, 2147483647, -2147483648])));
  rec('d=' + indexTagRow(new IT.IndexTag(23, [7])));

  // s06 IndexEntry + tagMap (SparseArray->Map substitute contract)
  scenario('s06_index_entry_sparse_contract');
  {
    const tagMap: Map<number, IndexTagLike> = new Map<number, IndexTagLike>();
    tagMap.set(1, new IT.IndexTag(1, [10]));
    tagMap.set(21, new IT.IndexTag(21, [1, 2]));
    tagMap.set(3, new IT.IndexTag(3, [7]));
    tagMap.set(-1, new IT.IndexTag(-1, [9]));
    tagMap.set(65536, new IT.IndexTag(65536, [4]));
    const tags: IndexTagLike[] = [
      new IT.IndexTag(1, [10]),
      new IT.IndexTag(21, [1, 2]),
      new IT.IndexTag(3, [7]),
      new IT.IndexTag(-1, [9]),
      new IT.IndexTag(65536, [4]),
    ];
    const entry: IndexEntryLike = new IE.IndexEntry('entryA', tags, tagMap);
    rec('label=' + entry.label);
    rec('tags=' + entry.tags.map((t: IndexTagLike): string => t.tagId + ':' + t.tagValues.join('/')).join(';'));
    rec('size=' + entry.tagMap.size);
    rec('get1=' + valuesOf(entry.tagMap.get(1)));
    rec('get3=' + valuesOf(entry.tagMap.get(3)));
    rec('get21=' + valuesOf(entry.tagMap.get(21)));
    rec('get-1=' + valuesOf(entry.tagMap.get(-1)));
    rec('get65536=' + valuesOf(entry.tagMap.get(65536)));
    rec('missing=' + valuesOf(entry.tagMap.get(2)));
    entry.tagMap.set(3, new IT.IndexTag(3, [99]));
    rec('overwrite3=' + valuesOf(entry.tagMap.get(3)) + ' size=' + entry.tagMap.size);
    const keys: number[] = Array.from(entry.tagMap.keys()).sort((a: number, b: number): number => a - b);
    rec('asc=' + keys.map((k: number): string => k + ':' + valuesOf(entry.tagMap.get(k))).join(','));
    const empty: IndexEntryLike = new IE.IndexEntry('empty', new Array<IndexTagLike>(), new Map<number, IndexTagLike>());
    rec('empty size=' + empty.tagMap.size + ' get1=' + valuesOf(empty.tagMap.get(1)));
  }

  // s07 IndexData + cncx (SparseArray->Map substitute contract)
  scenario('s07_index_data_sparse_contract');
  {
    const e1: IndexEntryLike = new IE.IndexEntry('c1', [new IT.IndexTag(3, [0])], new Map<number, IndexTagLike>());
    const e2: IndexEntryLike = new IE.IndexEntry('c2', [new IT.IndexTag(3, [1])], new Map<number, IndexTagLike>());
    const cncx: Map<number, string> = new Map<number, string>();
    cncx.set(0, 'alpha');
    cncx.set(1, '中文');
    cncx.set(65535, 'max16');
    cncx.set(65536, 'over16');
    cncx.set(131077, 'offset5');
    cncx.set(-1, 'neg');
    const data: IndexDataLike = new ID.IndexData([e1, e2], cncx);
    rec('table=' + data.table.map((e: IndexEntryLike): string => e.label + ':' + e.tagMap.size + ':' + e.tags[0].tagValues.join('/')).join(';'));
    rec('size=' + data.cncx.size);
    rec('get0=' + sv(data.cncx.get(0)));
    rec('get1=' + sv(data.cncx.get(1)));
    rec('get65535=' + sv(data.cncx.get(65535)));
    rec('get65536=' + sv(data.cncx.get(65536)));
    rec('get131077=' + sv(data.cncx.get(131077)));
    rec('get-1=' + sv(data.cncx.get(-1)));
    rec('missing=' + sv(data.cncx.get(2)));
    data.cncx.set(0, 'alpha2');
    rec('overwrite0=' + sv(data.cncx.get(0)) + ' size=' + data.cncx.size);
    const keys: number[] = Array.from(data.cncx.keys()).sort((a: number, b: number): number => a - b);
    rec('asc=' + keys.map((k: number): string => k + ':' + sv(data.cncx.get(k))).join(','));
    const empty: IndexDataLike = new ID.IndexData(new Array<IndexEntryLike>(), new Map<number, string>());
    rec('empty table=' + empty.table.length + ' cncx=' + empty.cncx.size + ' get0=' + sv(empty.cncx.get(0)));
  }

  // s08 Skeleton
  scenario('s08_skeleton');
  rec('a=' + skeletonRow(new SK.Skeleton(0, 'skel0', 2, 100, 50)));
  rec('b=' + skeletonRow(new SK.Skeleton(-1, '', -2, 2147483647, -2147483648)));
  rec('c=' + skeletonRow(new SK.Skeleton(1, '带 空格"引号', 0, 0, 0)));

  // s09 Fragment
  scenario('s09_fragment');
  rec('a=' + fragmentRow(new FR.Fragment(10, '#frag1', 0, 20, 5)));
  rec('b=' + fragmentRow(new FR.Fragment(-1, '', -2, 65535, 0)));

  // s10 KF8Pos
  scenario('s10_kf8_pos');
  rec('a=' + kf8PosRow(new KP.KF8Pos(1, 0)));
  rec('b=' + kf8PosRow(new KP.KF8Pos(-1, 2147483647)));

  // s11 KF8Resource
  scenario('s11_kf8_resource');
  rec('a=' + kf8ResourceRow(new KR.KF8Resource('image', 1, 'image/jpeg')));
  rec('b=' + kf8ResourceRow(new KR.KF8Resource('', -1, '')));
  rec('c=' + kf8ResourceRow(new KR.KF8Resource('text', 2147483647, 'application/xhtml+xml')));

  // s12 NCX
  scenario('s12_ncx');
  {
    const defaultNcx: NCXLike = new NCXD.NCX(0, 0, 0, 'Chapter 1', 1, [0], null, null, null);
    rec('default=' + ncxRow(defaultNcx));
    const grand: NCXLike = new NCXD.NCX(3, 5, 6, '子2.1', 3, [9], 2, null, null, new Array<NCXLike>());
    const child1: NCXLike = new NCXD.NCX(2, null, null, '子1', null, null, 1, null, null);
    const child2: NCXLike = new NCXD.NCX(2, 100, 50, '子2', 2, [1, 2], 1, 3, 3, [grand]);
    const full: NCXLike = new NCXD.NCX(1, 100, 50, '书名"一"', 2, [1, 2, 3], 0, 2, 3, [child1, child2]);
    rec('full=' + ncxRow(full));
    const nulls: NCXLike = new NCXD.NCX(-1, null, null, '', null, null, null, null, null);
    rec('nulls=' + ncxRow(nulls));
    const boundaries: NCXLike = new NCXD.NCX(2147483647, -1, 65535, 'x', 0, new Array<number>(), -1, 65535, 0);
    rec('boundaries=' + ncxRow(boundaries));
    const mutable: NCXLike = new NCXD.NCX(4, 1, 2, 'm', 1, null, null, null, null);
    rec('mutate-before=' + ncxChildren(mutable.children));
    mutable.children = [child1, child2];
    rec('mutate-after=' + ncxChildren(mutable.children));
    mutable.children = null;
    rec('mutate-null=' + ncxChildren(mutable.children));
  }

  // s13 TOC
  scenario('s13_toc');
  rec('a=' + tocRow(new TOCD.TOC('Ch1', 'ch1.xhtml')));
  rec('b=' + tocRow(new TOCD.TOC('Ch2', 'ch2.xhtml', [
    new TOCD.TOC('2.1', 'ch2.xhtml#s1'),
    new TOCD.TOC('2.1.1', 'ch2.xhtml#s1', new Array<TOCLike>()),
  ])));
  rec('c=' + tocRow(new TOCD.TOC('', '')));
  rec('d=' + tocRow(new TOCD.TOC('Ch3', 'ch3.xhtml', null)));
  rec('e=' + tocRow(new TOCD.TOC('书名"一"', 'ch1.xhtml#a&b')));

  flush();
  process.stdout.write(JSON.stringify(scenarios) + '\n');
}

interface IndxHeaderLike {
  magic: string;
  length: number;
  type: number;
  idxt: number;
  numRecords: number;
  encoding: number;
  language: number;
  total: number;
  ordt: number;
  ligt: number;
  numLigt: number;
  numCncx: number;
}

interface TagxHeaderLike {
  magic: string;
  length: number;
  numControlBytes: number;
}

interface TagxTagLike {
  tag: number;
  numValues: number;
  bitmask: number;
  controlByte: number;
}

interface PtagxLike {
  tag: number;
  tagValueCount: number;
  valueCount: number | null;
  valueBytes: number | null;
}

interface IndexTagLike {
  tagId: number;
  tagValues: number[];
}

interface IndexEntryLike {
  label: string;
  tags: IndexTagLike[];
  tagMap: Map<number, IndexTagLike>;
}

interface IndexDataLike {
  table: IndexEntryLike[];
  cncx: Map<number, string>;
}

interface SkeletonLike {
  index: number;
  name: string;
  numFrag: number;
  offset: number;
  length: number;
}

interface FragmentLike {
  insertOffset: number;
  selector: string;
  index: number;
  offset: number;
  length: number;
}

interface KF8PosLike {
  fid: number;
  offset: number;
}

interface KF8ResourceLike {
  resourceType: string;
  id: number;
  type: string;
}

interface NCXLike {
  index: number;
  offset: number | null;
  size: number | null;
  label: string;
  headingLevel: number | null;
  pos: number[] | null;
  parent: number | null;
  firstChild: number | null;
  lastChild: number | null;
  children: NCXLike[] | null;
}

interface TOCLike {
  label: string;
  href: string;
  subitems: TOCLike[] | null;
}

main().catch((err: Error): void => {
  process.stderr.write('replay failed: ' + String(err) + '\n');
  process.exit(1);
});
