// cases/pdf-pixel-chain/src/replay.mjs
// 由 cases/_shared/runner.mjs 把岗位产品 PdfBookParser.ets 复制成 .ts 后执行的本 case 入口。
// 只驱动离线可判的纯函数面：loadChapterContent（页块与字节形态）、resolveImagePath（页号归一）、
// readImageBytes 的 guard 分支；pageCount 走注入旋钮（平台 pdfService 面不覆盖）。

import { PdfBookParser } from './PdfBookParser.ts';
import { PdfPageCount } from './stub-pdfpagecount.ts';
import { Book, BookChapter } from './stub-entities.ts';

function esc(v) { return JSON.stringify(v === undefined ? null : v); }
const scenarios = [];
function result(name, kase, value) {
  let s = scenarios.find((x) => x.scenario === name);
  if (s === undefined) { s = { scenario: name, results: [] }; scenarios.push(s); }
  s.results.push({ case: kase, value: String(value) });
}

function book(url) { const b = new Book(); b.bookUrl = url; return b; }
function chapter(i) { const c = new BookChapter(); c.index = i; c.url = 'pdf_' + i; return c; }

async function run(name, pageCount, chapterIndexes, pathProbes, byteProbes) {
  const b = book('file:///books/' + name + '.pdf');
  const probeBook = book('file:///books/x.pdf');
  const p = new PdfBookParser();
  PdfPageCount.injected = pageCount;
  const chapters = await p.parseChapters(b);
  result(name, 'n', chapters.length);
  result(name, 'titles', chapters.map((c) => esc(c.title)).join('|'));
  result(name, 'urls', chapters.map((c) => esc(c.url)).join('|'));
  result(name, 'indexes', chapters.map((c) => String(c.index)).join('|'));
  for (const i of chapterIndexes) {
    const c = i < chapters.length ? chapters[i] : chapter(i);
    result(name, 'ctx' + i, esc(await p.loadChapterContent(b, c)));
  }
  for (const probe of pathProbes) {
    result(name, 'path(' + probe + ')', esc(p.resolveImagePath(probeBook, chapter(0), probe)));
  }
  for (const probe of byteProbes) {
    const got = await p.readImageBytes(b, probe);
    result(name, 'bytes(' + probe + ')', got === null ? 'null' : (got.byteLength !== undefined ? String(got.byteLength) : String(got.length)) + 'b');
  }
}

const PATH_PROBES = ['0', '7', '12', '' , 'x', '1a', 'pdf-page://x/1', '-1'];
const BYTE_PROBES = ['pdf-page://file%3A%2F%2F%2Fbooks%2Fx.pdf/3', 'pdf-page://x', 'pdf-page://x/-1', 'pdf-page://x/1a', 'plain', '', 'pdf-page:///1'];

await run('s01_p0', 0, [0], PATH_PROBES, BYTE_PROBES);
await run('s02_p1', 1, [0], PATH_PROBES, ['pdf-page://x/0']);
await run('s03_p9', 9, [0], [], ['pdf-page://x/9']);
await run('s04_p10', 10, [0], [], ['pdf-page://x/9']);
await run('s05_p11', 11, [0, 1], [], ['pdf-page://x/11']);
await run('s06_p20', 20, [0, 1], ['20'], []);
await run('s07_p1334', 1334, [0, 1, 132, 133], ['1333'], []);
await run('s08_pminus1', -1, [0], [], []);
await run('s09_pminus10', -10, [5], [], []);
await run('s10_boundary_9_10_11', 11, [0, 1, 2], ['10', '11', '9'], []);

for (const s of scenarios) {
  for (const r of s.results) {
    const idx = r.value.indexOf('undefined');
    if (idx >= 0) throw new Error(s.scenario + ' ' + r.case + ' 出现 undefined');
  }
}

process.stdout.write(JSON.stringify(scenarios));