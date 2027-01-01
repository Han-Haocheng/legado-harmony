// cases/mobi-b6/src/replay.ts —— 与 harness/Main.kt 的 12 个场景逐行对应；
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

function hex(data: Uint8Array): string {
  let s: string = '';
  for (let i = 0; i < data.length; i++) s += data[i].toString(16).padStart(2, '0');
  return s;
}

function fixture(name: string): string {
  return join(FIX_DIR, name + '.pdb');
}

function tocWalk(s: string, prefix: string, item: any): void {
  const subs: string = item.subitems === null ? 'null' : String((item.subitems as any[]).length);
  rec(prefix + '|label=' + esc(item.label) + '|href=' + esc(item.href) + '|subs=' + subs);
  if (item.subitems !== null) {
    const kids: any[] = item.subitems;
    for (let i = 0; i < kids.length; i++) tocWalk(s, prefix + '.' + i, kids[i]);
  }
}

function kf6Meta(s: string, book: any): void {
  rec('sections=' + book.sections.length);
  for (let i = 0; i < book.sections.length; i++) {
    const sec: any = book.sections[i];
    rec('sec' + i + '|index=' + sec.index + '|start=' + sec.start + '|end=' + sec.end +
      '|length=' + sec.length + '|href=' + esc(sec.href) + '|next=' + (sec.next === null ? 'null' : String(sec.next.index)));
  }
}

function kf8Meta(s: string, book: any): void {
  rec('sections=' + book.sections.length);
  for (let i = 0; i < book.sections.length; i++) {
    const sec: any = book.sections[i];
    const sk: any = sec.skeleton;
    const frags: string = (sec.frags as any[]).map((f: any): string =>
      'ins:' + f.insertOffset + ',sel:' + esc(f.selector) + ',idx:' + f.index + ',off:' + f.offset + ',len:' + f.length).join(';');
    rec('sec' + i + '|index=' + sec.index + '|skel=idx:' + sk.index + ',name:' + esc(sk.name) +
      ',numFrag:' + sk.numFrag + ',off:' + sk.offset + ',len:' + sk.length +
      '|frags=' + frags + '|fragEnd=' + sec.fragEnd + '|length=' + sec.length +
      '|totalLength=' + sec.totalLength + '|href=' + esc(sec.href) + '|linear=' + sec.linear +
      '|next=' + (sec.next === null ? 'null' : String(sec.next.index)));
  }
}

function mapRows(s: string, book: any): void {
  const prefix: Map<number, any[]> = book.sectionIdMap;
  rec('mapKeys=' + Array.from(prefix.keys()).join(','));
  for (const [k, list] of prefix) {
    rec('map[' + k + ']=' + list.map((it: any): string => esc(it.label) + '@' + esc(it.href)).join(';'));
  }
}

function secIndex(book: any, href: string): string {
  const sec: any = book.getSectionByHref(href);
  return sec === null ? 'null' : String(sec.index);
}

async function main(): Promise<void> {
  const { MobiReader } = await import('file://' + TREE + '/lib/mobi/MobiReader.ts');
  const { FdstHeader } = await import('file://' + TREE + '/lib/mobi/entities/FdstHeader.ts');
  const { KF6Section } = await import('file://' + TREE + '/lib/mobi/entities/KF6Section.ts');
  const { KF8Section } = await import('file://' + TREE + '/lib/mobi/entities/KF8Section.ts');
  const { Fragment } = await import('file://' + TREE + '/lib/mobi/entities/Fragment.ts');
  const { Skeleton } = await import('file://' + TREE + '/lib/mobi/entities/Skeleton.ts');

  // s01
  scenario('s01_kf6_sections_text');
  {
    const book: any = new MobiReader().readMobi(fixture('kf6_basic'));
    rec('class=' + book.constructor.name);
    kf6Meta('s01_kf6_sections_text', book);
    for (let i = 0; i < book.sections.length; i++) rec('text' + i + '=' + esc(book.getSectionText(book.sections[i])));
    const hrefs: string[] = ['filepos:0000000000', 'filepos:0000000001', 'filepos:0000000002',
      'filepos:0000000003', 'filepos:0000000064', 'filepos:abc', 'noPrefix', 'xfilepos:0000000001'];
    for (const h of hrefs) rec('byHref[' + h + ']=' + secIndex(book, h));
    rec('toc=' + (book.toc === null ? 'null' : String(book.toc.length)));
    rec('mapSize=' + book.sectionIdMap.size);
    const resHrefs: string[] = ['recindex:1', 'recindex:2', 'recindex:0', 'recindex:-1', 'recindex:3',
      'recindex:x', 'recindex:recindex:2', 'recindex', 'xrecindex:2'];
    for (const h of resHrefs) {
      try {
        const data: Uint8Array | null = book.getResourceByHref(h);
        rec('res[' + h + ']=' + (data === null ? 'null' : hex(data)));
      } catch (e) {
        rec('res[' + h + ']=err:' + esc((e as Error).message));
      }
    }
    book.close();
  }

  // s02
  scenario('s02_kf6_sections_grow');
  {
    const book: any = new MobiReader().readMobi(fixture('kf6_long_grow'));
    rec('class=' + book.constructor.name);
    kf6Meta('s02_kf6_sections_grow', book);
    for (let i = 0; i < book.sections.length; i++) {
      const t: string = book.getSectionText(book.sections[i]);
      rec('txt' + i + '=len:' + t.length + ',head:' + esc(t.slice(0, 5)) + ',tail:' + esc(t.slice(Math.max(0, t.length - 5))));
    }
    book.close();
  }

  // s03
  scenario('s03_kf6_sections_compact');
  {
    const book: any = new MobiReader().readMobi(fixture('kf6_long_compact'));
    rec('class=' + book.constructor.name);
    kf6Meta('s03_kf6_sections_compact', book);
    for (let i = 0; i < book.sections.length; i++) {
      const t: string = book.getSectionText(book.sections[i]);
      rec('txt' + i + '=len:' + t.length + ',head:' + esc(t.slice(0, 5)) + ',tail:' + esc(t.slice(Math.max(0, t.length - 5))));
    }
    book.close();
  }

  // s04
  scenario('s04_kf6_ncx_toc_map');
  {
    const book: any = new MobiReader().readMobi(fixture('kf6_indx'));
    rec('class=' + book.constructor.name);
    kf6Meta('s04_kf6_ncx_toc_map', book);
    if (book.toc === null) rec('toc=null');
    else {
      rec('tocRoots=' + book.toc.length);
      for (let i = 0; i < book.toc.length; i++) tocWalk('s04_kf6_ncx_toc_map', 't' + i, book.toc[i]);
    }
    mapRows('s04_kf6_ncx_toc_map', book);
    for (let i = 0; i < book.sections.length; i++) rec('text' + i + '=' + esc(book.getSectionText(book.sections[i])));
    book.close();
  }

  // s05
  scenario('s05_kf6_edge_shapes');
  {
    const none: any = new MobiReader().readMobi(fixture('kf6_none'));
    rec('none.class=' + none.constructor.name);
    kf6Meta('s05_kf6_edge_shapes', none);
    rec('none.toc=' + (none.toc === null ? 'null' : String(none.toc.length)));
    rec('none.mapSize=' + none.sectionIdMap.size);
    rec('none.byHref=' + secIndex(none, 'filepos:0000000000'));
    none.close();
    const edges: any = new MobiReader().readMobi(fixture('kf6_edges'));
    rec('edges.class=' + edges.constructor.name);
    kf6Meta('s05_kf6_edge_shapes', edges);
    for (let i = 0; i < edges.sections.length; i++) rec('edges.text' + i + '=' + esc(edges.getSectionText(edges.sections[i])));
    edges.close();
  }

  // s06
  scenario('s06_kf8_sections_text');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_basic'));
    rec('class=' + book.constructor.name);
    kf8Meta('s06_kf8_sections_text', book);
    for (let i = 0; i < book.sections.length; i++) rec('text' + i + '=' + esc(book.getSectionText(book.sections[i])));
    const hrefs: string[] = ['kindle:pos:fid:000A:off:0000000000', 'kindle:pos:fid:000K:off:0000000000',
      'kindle:pos:fid:000U:off:0000000000', 'kindle:pos:fid:0018:off:0000000000',
      'kindle:pos:fid:000a:off:0', 'kindle:pos:fid:00FF:off:0000000000', 'not-a-pos-uri'];
    for (const h of hrefs) rec('byHref[' + h + ']=' + secIndex(book, h));
    book.close();
  }

  // s07
  scenario('s07_kf8_text_by_href');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_basic'));
    const pairs: string[][] = [
      ['kindle:pos:fid:000A:off:0000000000', 'kindle:pos:fid:000A:off:0000000002'],
      ['kindle:pos:fid:000A:off:0000000000', 'kindle:pos:fid:000U:off:0000000000'],
      ['kindle:pos:fid:000K:off:0000000001', 'kindle:pos:fid:000U:off:0000000000'],
      ['kindle:pos:fid:000A:off:0000000000', 'kindle:pos:fid:000K:off:0000000001'],
      ['kindle:pos:fid:000K:off:0000000001', 'kindle:pos:fid:000K:off:0000000002'],
      ['bad', 'kindle:pos:fid:000U:off:0000000000'],
      ['kindle:pos:fid:000A:off:0000000000', 'bad'],
      ['kindle:pos:fid:000w:off:0', 'kindle:pos:fid:000U:off:0000000000']
    ];
    for (let i = 0; i < pairs.length; i++) {
      try {
        rec('p' + i + '=' + esc(book.getTextByHref(pairs[i][0], pairs[i][1])));
      } catch (e) {
        rec('p' + i + '=err');
      }
    }
    book.close();
  }

  // s08
  scenario('s08_kf8_fdst_flow');
  {
    const base: any = new MobiReader().readMobi(fixture('kf8_basic'));
    rec('basic.class=' + base.constructor.name);
    const flows: string[] = ['kindle:flow:0', 'kindle:flow:1', 'kindle:flow:1?mime=text/html',
      'kindle:flow:1?mime=bad', 'prefix kindle:flow:0 suffix', 'kindle:flow:10', 'kindle:flow:2',
      'kindle:flow:3', 'kindle:flow:4', 'kindle:embed:1', 'not-a-flow-uri'];
    for (const h of flows) {
      const v: string | null = base.getFlowText(h);
      rec('flow[' + h + ']=' + (v === null ? 'null' : esc(v)));
    }
    try { base.getFlowText('kindle:flow:w'); rec('flow[w]=ok'); } catch (e) { rec('flow[w]=err'); }
    base.close();
    for (const name of ['kf8_bad_fdst_magic', 'kf8_bad_fdst_oob', 'kf8_partial_fdst']) {
      const b: any = new MobiReader().readMobi(fixture(name));
      rec(name + '.class=' + b.constructor.name);
      for (const h of ['kindle:flow:0', 'kindle:flow:1', 'kindle:flow:2']) {
        const v: string | null = b.getFlowText(h);
        rec(name + '[' + h + ']=' + (v === null ? 'null' : esc(v)));
      }
      b.close();
    }
  }

  // s09
  scenario('s09_kf8_ncx_uri');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_basic'));
    if (book.toc === null) rec('toc=null');
    else {
      rec('tocRoots=' + book.toc.length);
      for (let i = 0; i < book.toc.length; i++) tocWalk('s09_kf8_ncx_uri', 't' + i, book.toc[i]);
    }
    mapRows('s09_kf8_ncx_uri', book);
    const hrefs: string[] = ['kindle:pos:fid:000A:off:0000000000', 'kindle:pos:fid:000a:off:000000000b',
      'xx kindle:pos:fid:1:off:2 yy', 'kindle:pos:fid:000A:off:', 'not a pos',
      'kindle:pos:fid:_:off:0', 'kindle:pos:fid:000W:off:0',
      'kindle:pos:fid:00000000000000000000000000:off:0', 'kindle:pos:fid:+1:off:0'];
    for (const h of hrefs) {
      try {
        const p: any = book.parsePosURI(h);
        rec('pos[' + h + ']=' + (p === null ? 'null' : 'fid=' + p.fid + ',off=' + p.offset));
      } catch (e) {
        rec('pos[' + h + ']=err');
      }
    }
    book.close();
  }

  // s10
  scenario('s10_kf8_resource_url');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_basic'));
    const hrefs: string[] = ['recindex:1', 'recindex:2', 'recindex:3', 'recindex:0', 'recindex:x',
      'recindex:recindex:1', 'recindex', 'xrecindex:2', 'kindle:embed:1',
      'kindle:embed:2?mime=image/jpeg', 'kindle:embed:3', 'kindle:embed:1?mime=x',
      'kindle:flow:1', 'not-uri', 'kindle:embed:w'];
    for (const h of hrefs) {
      try {
        const data: Uint8Array | null = book.getResourceByHref(h);
        rec('res[' + h + ']=' + (data === null ? 'null' : hex(data)));
      } catch (e) {
        rec('res[' + h + ']=err');
      }
    }
    book.close();
  }

  // s11
  scenario('s11_kf8_nofrags');
  {
    const book: any = new MobiReader().readMobi(fixture('kf8_nofrags'));
    rec('class=' + book.constructor.name);
    kf8Meta('s11_kf8_nofrags', book);
    for (let i = 0; i < book.sections.length; i++) rec('text' + i + '=' + esc(book.getSectionText(book.sections[i])));
    rec('byHref=' + secIndex(book, 'kindle:pos:fid:0:off:0'));
    rec('toc=' + (book.toc === null ? 'null' : String(book.toc.length)));
    rec('mapSize=' + book.sectionIdMap.size);
    const fv: string | null = book.getFlowText('kindle:flow:0');
    rec('flow0=' + (fv === null ? 'null' : esc(fv)));
    book.close();
  }

  // s12
  scenario('s12_entities_direct');
  {
    const fh: any = new FdstHeader('FDST', 3);
    rec('fdst=' + esc(fh.magic) + ',' + fh.numEntries);
    const s0: any = new KF6Section(1, 2, 5, 3, 'h');
    rec('k6a=' + s0.index + ',' + s0.start + ',' + s0.end + ',' + s0.length + ',' + esc(s0.href) + ',' + (s0.next === null ? 'null' : String(s0.next.index)));
    const s1: any = new KF6Section(2, 5, 9, 4, 'h2');
    s0.next = s1;
    rec('k6b=' + (s0.next === null ? 'null' : String(s0.next.index)) + ',' + (s1.next === null ? 'null' : String(s1.next.index)));
    const sk: any = new Skeleton(0, 'sk0', 0, 0, 10);
    const f1: any = new Fragment(5, 'sel', 10, 0, 4);
    const secEmpty: any = new KF8Section(0, sk, [], 0, 10, 10, '');
    rec('k8empty=linear:' + secEmpty.linear + ',next:' + (secEmpty.next === null ? 'null' : String(secEmpty.next.index)) + ',href:' + esc(secEmpty.href));
    const secFull: any = new KF8Section(1, sk, [f1], 1, 14, 24, 'kindle:pos:fid:000A:off:0000000000');
    const secFull2: any = new KF8Section(2, sk, [f1], 2, 14, 38, 'x');
    secFull.next = secFull2;
    rec('k8full=linear:' + secFull.linear + ',frags:' + secFull.frags.length + ',fragEnd:' + secFull.fragEnd +
      ',len:' + secFull.length + ',total:' + secFull.totalLength + ',next:' + (secFull.next === null ? 'null' : String(secFull.next.index)) +
      ',f0:' + f1.insertOffset + ',' + esc(f1.selector) + ',' + f1.index + ',' + f1.offset + ',' + f1.length);
  }

  flush();
  process.stdout.write(JSON.stringify(scenarios) + '\n');
}

main().catch((err: Error): void => {
  process.stderr.write('replay failed: ' + String(err) + '\n');
  process.exit(1);
});
