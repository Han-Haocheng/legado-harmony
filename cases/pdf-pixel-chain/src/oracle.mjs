// cases/pdf-pixel-chain/src/oracle.mjs
// 独立 oracle（不复用产品实现）：按上游 PdfFile.kt 语义手写分章算式 + 正文页块 + 页图地址归一。
//
// 上游出处（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
//   PdfFile.kt:28-31    PAGE_SIZE = 10
//   PdfFile.kt:174-191  getChapterList：pageCount > 0 才产章；chapterCount = ceil(pageCount/PAGE_SIZE)；
//                       title \"分段_${i}\"、url \"pdf_${i}\"、index=i、bookUrl=book.bookUrl
//   PdfFile.kt:136-153  getContent：start=index*PAGE_SIZE，end=min((index+1)*PAGE_SIZE, pageCount)，
//                       逐页 \"<img src=\"N\" >\\n\"（\">\" 前有一个空格，逐字节照抄）；renderer 不可用 -> null
//
// 本端平台接缝（产品代码自有、上游没有的两项，按产品口径固定）：
//   PdfBookParser.ets:88-93   resolveImagePath：纯数字 src -> pdf-page://<encodeURIComponent(pathOf(bookUrl)>/<页号>；否则空串
//   PdfBookParser.ets:135-157 readImageBytes guard + 交给 PdfPageCount.pageBytesFromPath（平台面 4 字节，见 README）

const PAGE_SIZE = 10;
function chapters(pc, bookUrl) {
  const list = [];
  if (pc > 0) {
    const n = Math.ceil(pc / PAGE_SIZE);
    for (let i = 0; i < n; i++) list.push({ index: i, title: '分段_' + i, url: 'pdf_' + i, bookUrl });
  }
  return list;
}
function content(pc, chapterIndex) {
  if (pc <= 0) return '';
  const start = chapterIndex * PAGE_SIZE;
  const end = Math.min((chapterIndex + 1) * PAGE_SIZE, pc);
  let out = '';
  for (let page = start; page < end; page++) out += '<img src="' + page + '" >\n';
  return out;
}
function pathOf(uri) {
  if (uri.startsWith('file://')) { const rest = uri.substring('file://'.length); return rest; }
  return uri;
}
function resolveImagePath(bookUrl, src) {
  if (!/^[0-9]+$/.test(src)) return '';
  return 'pdf-page://' + encodeURIComponent(pathOf(bookUrl)) + '/' + src;
}
function readImageBytesResult(imagePath) {
  if (imagePath.indexOf('pdf-page://') !== 0) return 'null';
  const rest = imagePath.substring('pdf-page://'.length);
  const sep = rest.indexOf('/');
  if (sep <= 0) return 'null';
  const pageToken = rest.substring(sep + 1);
  if (!/^[0-9]+$/.test(pageToken)) return 'null';
  return '4b';
}
function esc(v) { return JSON.stringify(v === undefined ? null : v); }
const scenarios = [];
function result(name, kase, value) {
  let s = scenarios.find((x) => x.scenario === name);
  if (s === undefined) { s = { scenario: name, results: [] }; scenarios.push(s); }
  s.results.push({ case: kase, value: String(value) });
}
const BOOK_URL = 'file:///books/x.pdf';
const PATH_PROBES = ['0', '7', '12', '', 'x', '1a', 'pdf-page://x/1', '-1'];
const BYTE_PROBES = ['pdf-page://file%3A%2F%2F%2Fbooks%2Fx.pdf/3', 'pdf-page://x', 'pdf-page://x/-1', 'pdf-page://x/1a', 'plain', '', 'pdf-page:///1'];
function run(name, pc, chapterIndexes, pathProbes, byteProbes) {
  const list = chapters(pc, BOOK_URL);
  result(name, 'n', list.length);
  result(name, 'titles', list.map((c) => esc(c.title)).join('|'));
  result(name, 'urls', list.map((c) => esc(c.url)).join('|'));
  result(name, 'indexes', list.map((c) => String(c.index)).join('|'));
  for (const i of chapterIndexes) result(name, 'ctx' + i, esc(content(pc, i)));
  for (const probe of pathProbes) result(name, 'path(' + probe + ')', esc(resolveImagePath(BOOK_URL, probe)));
  for (const probe of byteProbes) result(name, 'bytes(' + probe + ')', readImageBytesResult(probe));
}
run('s01_p0', 0, [0], PATH_PROBES, BYTE_PROBES);
run('s02_p1', 1, [0], PATH_PROBES, ['pdf-page://x/0']);
run('s03_p9', 9, [0], [], ['pdf-page://x/9']);
run('s04_p10', 10, [0], [], ['pdf-page://x/9']);
run('s05_p11', 11, [0, 1], [], ['pdf-page://x/11']);
run('s06_p20', 20, [0, 1], ['20'], []);
run('s07_p1334', 1334, [0, 1, 132, 133], ['1333'], []);
run('s08_pminus1', -1, [0], [], []);
run('s09_pminus10', -10, [5], [], []);
run('s10_boundary_9_10_11', 11, [0, 1, 2], ['10', '11', '9'], []);
process.stdout.write(JSON.stringify(scenarios));
