// cases/help-h2-bigdata/src/scenarios.ts —— 重放（help 批 H2：RuleBigDataHelp / BookChapterExtensions）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import * as nodefs from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const BD = await import(join(ETS, 'help/RuleBigDataHelp.ts'));
const BCE = await import(join(ETS, 'help/book/BookChapterExtensions.ts'));
const BC = await import(join(ETS, 'data/entities/BookChapter.ts'));
const MD5 = await import(join(ETS, 'utils/MD5Utils.ts'));

const RuleBigDataHelp = BD.RuleBigDataHelp;
const md5 = MD5.md5Encode;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function show(value: any): string {
  return value === null || value === undefined ? 'null' : String(value);
}
function mkdirp(path: string): void { nodefs.mkdirSync(path, { recursive: true }); }
function writeText(path: string, text: string): void {
  mkdirp(dirname(path));
  nodefs.writeFileSync(path, text, 'utf8');
}
function readText(path: string): string { return nodefs.readFileSync(path, 'utf8'); }
function exists(path: string): boolean { return nodefs.existsSync(path); }
function childCount(path: string): number {
  return exists(path) ? nodefs.readdirSync(path).length : -1;
}

async function main(): Promise<void> {
  const root = nodefs.mkdtempSync(join(tmpdir(), 'help-h2-bd-'));
  mkdirp(root);
  RuleBigDataHelp.configure(root);
  let knownBooks = new Set<string>();
  let knownRss = new Set<string>();
  RuleBigDataHelp.configureDaoHooks(
    async (bookUrl: string): Promise<boolean> => knownBooks.has(bookUrl),
    async (origin: string): Promise<boolean> => knownRss.has(origin)
  );
  const bookData = join(root, 'ruleData', 'book');
  const rssData = join(root, 'ruleData', 'rss');
  const bookUrlFile = (bookUrl: string): string => join(bookData, md5(bookUrl), 'bookUrl.txt');

  // s1 书籍变量落盘/读取 + bookUrl.txt
  RuleBigDataHelp.putBookVariable('book://b1', 'k1', 'v1');
  rec('s1_book_roundtrip', 'get=' + show(RuleBigDataHelp.getBookVariable('book://b1', 'k1')));
  rec('s1_book_roundtrip', 'has=' + RuleBigDataHelp.hasBookVariable('book://b1', 'k1'));
  rec('s1_book_roundtrip', 'bookUrlTxt=' + readText(bookUrlFile('book://b1')));

  // s2 value=null 删值文件，bookUrl.txt 保留
  RuleBigDataHelp.putBookVariable('book://b1', 'k1', null);
  rec('s2_book_null_deletes', 'get=' + show(RuleBigDataHelp.getBookVariable('book://b1', 'k1')));
  rec('s2_book_null_deletes', 'has=' + RuleBigDataHelp.hasBookVariable('book://b1', 'k1'));
  rec('s2_book_null_deletes', 'bookUrlTxtExists=' + exists(bookUrlFile('book://b1')));

  // s3 可空 key
  RuleBigDataHelp.putBookVariable('book://b2', '', 'empty-key-value');
  rec('s3_null_key', 'getByNull=' + show(RuleBigDataHelp.getBookVariable('book://b2', null)));
  rec('s3_null_key', 'hasByEmpty=' + RuleBigDataHelp.hasBookVariable('book://b2', ''));

  // s4 has 前后
  rec('s4_has_flags', 'before=' + RuleBigDataHelp.hasBookVariable('book://b9', 'nope'));
  RuleBigDataHelp.putBookVariable('book://b9', 'yes', '1');
  rec('s4_has_flags', 'after=' + RuleBigDataHelp.hasBookVariable('book://b9', 'yes'));

  // s5 章节变量
  RuleBigDataHelp.putChapterVariable('book://b3', 'chapter://c1', 'k', 'v');
  rec('s5_chapter_roundtrip', 'get=' + show(RuleBigDataHelp.getChapterVariable('book://b3', 'chapter://c1', 'k')));
  rec('s5_chapter_roundtrip', 'missing=' + show(RuleBigDataHelp.getChapterVariable('book://b3', 'chapter://c1', 'nope')));
  rec('s5_chapter_roundtrip', 'bookUrlTxt=' + readText(bookUrlFile('book://b3')));

  // s6 章节变量 value=null
  RuleBigDataHelp.putChapterVariable('book://b3', 'chapter://c1', 'k', null);
  rec('s6_chapter_null_deletes', 'get=' + show(RuleBigDataHelp.getChapterVariable('book://b3', 'chapter://c1', 'k')));

  // s7 RSS 变量
  RuleBigDataHelp.putRssVariable('rss://o1', 'rss://l1', 'k', 'v');
  const rssOrigin = join(rssData, md5('rss://o1'), 'origin.txt');
  const rssLinkOrigin = join(rssData, md5('rss://o1'), md5('rss://l1'), 'origin.txt');
  rec('s7_rss_roundtrip', 'get=' + show(RuleBigDataHelp.getRssVariable('rss://o1', 'rss://l1', 'k')));
  rec('s7_rss_roundtrip', 'originTxt=' + readText(rssOrigin));
  rec('s7_rss_roundtrip', 'linkOriginTxt=' + readText(rssLinkOrigin));

  // s8 RSS value=null
  RuleBigDataHelp.putRssVariable('rss://o1', 'rss://l1', 'k', null);
  rec('s8_rss_null_deletes', 'get=' + show(RuleBigDataHelp.getRssVariable('rss://o1', 'rss://l1', 'k')));
  rec('s8_rss_null_deletes', 'originKept=' + exists(rssOrigin) + '|linkOriginKept=' + exists(rssLinkOrigin));

  // s9 三个 getter 的缺失分支
  rec('s9_missing', 'book=' + show(RuleBigDataHelp.getBookVariable('book://none', 'k')));
  rec('s9_missing', 'chapter=' + show(RuleBigDataHelp.getChapterVariable('book://none', 'c', 'k')));
  rec('s9_missing', 'rss=' + show(RuleBigDataHelp.getRssVariable('rss://none', 'rss://l', 'k')));

  // s10 clearInvalid(book)
  const keep = join(bookData, md5('book://keep'));
  mkdirp(keep);
  writeText(join(keep, 'bookUrl.txt'), 'book://keep');
  writeText(join(keep, 'value.txt'), 'v');
  const drop = join(bookData, md5('book://drop'));
  mkdirp(drop);
  writeText(join(drop, 'bookUrl.txt'), 'book://drop');
  writeText(join(drop, 'value.txt'), 'v');
  const noUrl = join(bookData, md5('book://nourl'));
  mkdirp(noUrl);
  writeText(join(noUrl, 'value.txt'), 'v');
  writeText(join(bookData, 'stray.txt'), 'x');
  knownBooks = new Set<string>(['book://keep']);
  await RuleBigDataHelp.clearInvalid();
  rec('s10_clear_invalid_book', 'keepValue=' + exists(join(keep, 'value.txt')) + '|keepUrl=' + exists(join(keep, 'bookUrl.txt')));
  rec('s10_clear_invalid_book', 'dropDir=' + exists(drop) + '|dropChildren=' + childCount(drop));
  rec('s10_clear_invalid_book', 'noUrlDir=' + exists(noUrl) + '|noUrlChildren=' + childCount(noUrl));
  rec('s10_clear_invalid_book', 'stray=' + exists(join(bookData, 'stray.txt')));

  // s11 clearInvalid(rss)
  const rKeep = join(rssData, md5('rss://keep'));
  mkdirp(rKeep);
  writeText(join(rKeep, 'origin.txt'), 'rss://keep');
  writeText(join(rKeep, 'value.txt'), 'v');
  const rDrop = join(rssData, md5('rss://drop'));
  mkdirp(rDrop);
  writeText(join(rDrop, 'origin.txt'), 'rss://drop');
  writeText(join(rDrop, 'value.txt'), 'v');
  const rNoUrl = join(rssData, md5('rss://nourl'));
  mkdirp(rNoUrl);
  writeText(join(rNoUrl, 'value.txt'), 'v');
  knownRss = new Set<string>(['rss://keep']);
  await RuleBigDataHelp.clearInvalid();
  rec('s11_clear_invalid_rss', 'keepValue=' + exists(join(rKeep, 'value.txt')) + '|keepOrigin=' + exists(join(rKeep, 'origin.txt')));
  rec('s11_clear_invalid_rss', 'dropDir=' + exists(rDrop) + '|dropChildren=' + childCount(rDrop));
  rec('s11_clear_invalid_rss', 'noUrlDir=' + exists(rNoUrl) + '|noUrlChildren=' + childCount(rNoUrl));

  // s12 空串值 ≠ null
  RuleBigDataHelp.putBookVariable('book://b4', 'k', '');
  rec('s12_empty_value', "get='" + show(RuleBigDataHelp.getBookVariable('book://b4', 'k')) + "'");
  rec('s12_empty_value', 'has=' + RuleBigDataHelp.hasBookVariable('book://b4', 'k'));

  // s13 danmaku：先读章节变量（空串也是命中），null 才回落
  const bc = new BC.BookChapter();
  bc.bookUrl = 'book://bc';
  bc.url = 'chapter://c1';
  rec('s13_danmaku_local', 'initial=' + show(BCE.getDanmaku(bc)));
  BCE.putDanmaku(bc, 'hello');
  rec('s13_danmaku_local', 'local=' + show(BCE.getDanmaku(bc)));
  BCE.putDanmaku(bc, null);
  rec('s13_danmaku_local', 'afterNull=' + show(BCE.getDanmaku(bc)));
  BCE.putDanmaku(bc, '');
  rec('s13_danmaku_local', 'empty=' + show(BCE.getDanmaku(bc)));

  // s14 danmaku：章节变量缺失时回落 RuleBigDataHelp 的章节大变量
  RuleBigDataHelp.putChapterVariable('book://bcf', 'chapter://cf', 'danmaku', 'fromFile');
  const bc2 = new BC.BookChapter();
  bc2.bookUrl = 'book://bcf';
  bc2.url = 'chapter://cf';
  rec('s14_danmaku_fallback', 'fromFile=' + show(BCE.getDanmaku(bc2)));
  BCE.putDanmaku(bc2, 'localWins');
  rec('s14_danmaku_fallback', 'localWins=' + show(BCE.getDanmaku(bc2)));

  const target = join(REPO, 'out', 'case', 'help-h2-bigdata', 'actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
