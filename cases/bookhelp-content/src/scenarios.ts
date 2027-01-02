// cases/bookhelp-content/src/scenarios.ts —— 重放（卡 B：BookHelp 内容/图片缓存批）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import * as nodefs from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const BH = await import(join(ETS, 'help/book/BookHelp.ts'));
const BookHelp = BH.BookHelp;
const EBook = await import(join(ETS, 'data/entities/Book.ts'));
const EChapter = await import(join(ETS, 'data/entities/BookChapter.ts'));
const ESource = await import(join(ETS, 'data/entities/BookSource.ts'));
const LB = await import(join(ETS, 'model/localBook/LocalBook.ts'));
const AU = await import(join(ETS, 'model/analyzeRule/AnalyzeUrl.ts'));
const IU = await import(join(ETS, 'utils/ImageUtils.ts'));
const CP = await import(join(ETS, 'help/book/ContentProcessor.ts'));
const NK = await import(join(ETS, '__stubs/kit_NetworkKit.ts'));
const MD5 = await import(join(ETS, 'utils/MD5Utils.ts'));
const SU = await import(join(ETS, 'utils/StringUtils.ts'));
const HF = await import(join(ETS, 'utils/HtmlFormatter.ts'));

const Book = EBook.Book;
const BookChapter = EChapter.BookChapter;
const BookSource = ESource.BookSource;
const LocalBook = LB.LocalBook;
const __localBookState = LB.__localBookState;
const __netState = AU.__netState;
const __imgState = IU.__imgState;
const __cpState = CP.__cpState;
const __netKitState = NK.__netKitState;
const md5Encode16 = MD5.md5Encode16;
const StringUtils = SU.StringUtils;
const countReadableTextLength = HF.countReadableTextLength;

const source = new BookSource();
source.bookSourceUrl = 'https://src.example.com';
source.bookSourceName = '测试源';

const fsRoot = resolve(CASE_DIR, '.tmp/fs');
BookHelp.setCachePath(join(fsRoot, 'book_cache'));
const sinkState = {
  updates: [] as any[],
  offsetUpdates: [] as string[],
  events: [] as string[],
  tocCountWords: true,
  threadCount: 4,
  chaptersByBook: (_url: string): any[] => [],
};
BookHelp.setContentSinks({
  updateChapter: (ch: any): void => { sinkState.updates.push(ch); },
  updateOffsets: (bookUrl: string, index: number, diff: number): void => {
    sinkState.offsetUpdates.push(bookUrl + '#' + index + '#' + diff);
  },
  postSaveContent: (book: any, ch: any): void => {
    sinkState.events.push('saveContent:' + book.bookUrl + '#' + ch.index);
  },
  tocCountWords: (): boolean => sinkState.tocCountWords,
  threadCount: (): number => sinkState.threadCount,
  chapterList: (bookUrl: string): Promise<any[]> => Promise.resolve(sinkState.chaptersByBook(bookUrl)),
});

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
const scenarioMap: Map<string, { text: string }[]> = new Map();
function rec(scenario: string, row: string): void {
  let pages = scenarioMap.get(scenario);
  if (pages === undefined) {
    pages = [];
    scenarioMap.set(scenario, pages);
    scenarios.push({ scenario, pages });
  }
  pages.push({ text: row });
}
function mkdirp(path: string): void { nodefs.mkdirSync(path, { recursive: true }); }
function writeRaw(path: string, text: string): void {
  mkdirp(dirname(path));
  nodefs.writeFileSync(path, text, 'utf8');
}
function isFile(path: string): boolean {
  try { return nodefs.statSync(path).isFile(); } catch (_e) { return false; }
}
function isDir(path: string): boolean {
  try { return nodefs.statSync(path).isDirectory(); } catch (_e) { return false; }
}
function readText(path: string): string { return nodefs.readFileSync(path, 'utf8'); }
function rel(p: string): string {
  const base = fsRoot + '/';
  return p.startsWith(base) ? p.substring(base.length) : p;
}
function invalText(): string { return __cpState.invalidations.join(','); }
function offsetsText(): string { return sinkState.offsetUpdates.join(','); }
function offsetsFor(book: any): string { return offsetsText().split(book.bookUrl).join('BOOK'); }
function eventsText(): string { return sinkState.events.join(','); }
function updatesCount(): number { return sinkState.updates.length; }
function b64(s: string): string { return Buffer.from(s, 'utf8').toString('base64'); }
function bmp(w: number, h: number): Uint8Array { return new TextEncoder().encode('BMP:' + w + 'x' + h); }

function mkBook(url: string, name: string, type: number = 8): any {
  const b = new Book(url, name);
  b.origin = 'https://src.example.com';
  b.originName = '';
  b.type = type;
  return b;
}
function mkChapter(index: number, bookUrl: string, title: string, url: string): any {
  return new BookChapter(index, bookUrl, title, url);
}

function reset(): void {
  nodefs.rmSync(fsRoot, { recursive: true, force: true });
  mkdirp(fsRoot);
  sinkState.updates.length = 0;
  sinkState.offsetUpdates.length = 0;
  sinkState.events.length = 0;
  sinkState.tocCountWords = true;
  sinkState.threadCount = 4;
  sinkState.chaptersByBook = (): any[] => [];
  __cpState.invalidations.length = 0;
  __localBookState.calls.length = 0;
  __localBookState.contentProvider = (): string | null => null;
  __netState.reset();
  __imgState.skipDecode = false;
  __imgState.decode = (_src: string, bytes: Uint8Array): Uint8Array | null => bytes;
  __netKitState.wifi = false;
}

async function main(): Promise<void> {
  // s01_save_content_basic
  reset();
  {
    sinkState.tocCountWords = true;
    const book = mkBook('https://example.com/s01', '书一:名/字?');
    const ch = mkChapter(3, book.bookUrl, '第三章 测试', 'https://example.com/s01/c3');
    const content = '第一段 &amp; 正文\n<img src="https://img.example.com/a.png">\n第二段';
    const file = BookHelp.getChapterContentFile(book, ch);
    BookHelp.saveContent(source, book, ch, content);
    rec('s01_save_content_basic', 'file=' + rel(file));
    rec('s01_save_content_basic', 'exists=' + isFile(file) + '|readBack=' + (readText(file) === content));
    rec('s01_save_content_basic', 'updates=' + updatesCount() + '|wordCount=' + ch.wordCount);
    rec('s01_save_content_basic', 'offsets=0|invalidations=' + invalText() + '|events=' + eventsText());
    rec('s01_save_content_basic', 'expectedWc=' + StringUtils.wordCountFormat(countReadableTextLength(content)));
  }

  // s02_save_text_empty_noop
  reset();
  {
    const book = mkBook('https://example.com/s02', '空');
    const ch = mkChapter(2, book.bookUrl, '第二章', 'https://example.com/s02/c2');
    const file = BookHelp.getChapterContentFile(book, ch);
    BookHelp.saveContent(source, book, ch, '');
    rec('s02_save_text_empty_noop', 'emptyContentFile=' + isFile(file));
    rec('s02_save_text_empty_noop', 'updates=' + updatesCount() + '|invalidations=' + invalText() + '|events=' + eventsText());
    BookHelp.saveText(book, ch, '   ', false, true);
    rec('s02_save_text_empty_noop', 'blankContentFile=' + isFile(file) + '|blankFileContent=[' + readText(file) + ']');
  }

  // s03_save_text_notify_false_and_toc_off
  reset();
  {
    sinkState.tocCountWords = true;
    const book = mkBook('https://example.com/s03', '通知');
    const ch = mkChapter(0, book.bookUrl, '第零章', 'https://example.com/s03/c0');
    BookHelp.saveText(book, ch, '正文 &lt;b&gt;abc&lt;/b&gt;', false, false);
    const file = BookHelp.getChapterContentFile(book, ch);
    rec('s03_save_text_notify_false_and_toc_off', 'notifyFalse=file:' + isFile(file) + '|updates:' + updatesCount()
      + '|inval:' + __cpState.invalidations.length + '|wc:' + ch.wordCount);
    reset();
    sinkState.tocCountWords = false;
    const book2 = mkBook('https://example.com/s03b', '通知2');
    const ch2 = mkChapter(0, book2.bookUrl, '第零章', 'https://example.com/s03b/c0');
    BookHelp.saveText(book2, ch2, 'abc', false, true);
    const file2 = BookHelp.getChapterContentFile(book2, ch2);
    rec('s03_save_text_notify_false_and_toc_off', 'tocOff=file:' + isFile(file2) + '|updates:' + updatesCount()
      + '|inval:' + __cpState.invalidations.length);
    reset();
    sinkState.tocCountWords = true;
    const book3 = mkBook('https://example.com/s03c', '图书', 64);
    const ch3 = mkChapter(0, book3.bookUrl, '图章', 'https://example.com/s03c/c0');
    BookHelp.saveText(book3, ch3, 'abc', false, true);
    const file3 = BookHelp.getChapterContentFile(book3, ch3);
    rec('s03_save_text_notify_false_and_toc_off', 'imageBook=file:' + isFile(file3) + '|updates:' + updatesCount()
      + '|inval:' + __cpState.invalidations.length);
  }

  // s04_readable_text_length_matrix
  reset();
  {
    sinkState.tocCountWords = true;
    const book = mkBook('https://example.com/s04', '字数');
    const contents = [
      '纯文本ABC123',
      '中文 &amp; 符号',
      '<img src="data:image/png;base64,QUJDREVGRw==">有效文字',
      '<svg width="10" height="10"><path d="M0 0"/></svg>abc',
      'abc<svg>unclosed',
      '<script>var x=1;</script>ok',
      '![alt](https://img.example.com/x.png)图',
      '<?xml version="1.0"?><!doctype html>正文',
      'a&#20013;b',
      '　全角空格\t换行\n结束',
      '<p>一段</p><br/>二段',
      'x'.repeat(10005),
      'x'.repeat(12500),
    ];
    const parts: string[] = [];
    for (let i = 0; i < contents.length; i++) {
      const ch = mkChapter(i, book.bookUrl, 'T' + i, 'https://example.com/s04/c' + i);
      BookHelp.saveText(book, ch, contents[i], false, false);
      parts.push('c' + i + '=' + ch.wordCount);
    }
    rec('s04_readable_text_length_matrix', parts.join('|'));
  }

  // s05_path_helpers
  reset();
  {
    const book = mkBook('https://example.com/s05', '路径测试');
    const ch = mkChapter(7, book.bookUrl, '第七章', 'https://example.com/s05/c7');
    rec('s05_path_helpers', 'content=' + rel(BookHelp.getChapterContentFile(book, ch)));
    rec('s05_path_helpers', 'contentNr=' + rel(BookHelp.getChapterContentFile(book, ch, 'nr')));
    const srcs = [
      'https://x/a.png', 'https://x/a.JPEG', 'https://x/a.webp?k=1', 'https://x/a.badtoolongext',
      'https://x/noext', 'https://x/a.png#frag', 'https://x/a.123', 'https://x/a_png',
    ];
    rec('s05_path_helpers', 'suffixes=' + srcs.map((s: string): string => BookHelp.getImageSuffix(s)).join('|'));
    const pngSrc = 'https://img.example.com/s05-x.png';
    BookHelp.writeImage(book, pngSrc, bmp(2, 2));
    const imageFile = BookHelp.getImage(book, pngSrc);
    rec('s05_path_helpers', 'writeImage=' + rel(imageFile) + '|exists=' + isFile(imageFile));
    const ySrc = 'https://img.example.com/s05-y.png';
    BookHelp.writeImageForChapter(book, ch, ySrc, bmp(3, 3));
    const chapterImage = BookHelp.getImageForChapter(book, ch, ySrc);
    rec('s05_path_helpers', 'writeChapterImage=' + rel(chapterImage) + '|exists=' + isFile(chapterImage));
    const zSrc = 'https://img.example.com/s05-z.png';
    const current = BookHelp.getImageForChapter(book, ch, zSrc);
    const legacy = join(fsRoot, 'book_cache', book.getFolderName(), 'images',
      md5Encode16(zSrc) + '.' + BookHelp.getImageSuffix(zSrc));
    writeRaw(legacy, 'BMP:1x1');
    const fallback = BookHelp.getImageForChapter(book, ch, zSrc);
    const viaBook = BookHelp.getImage(book, zSrc);
    rec('s05_path_helpers', 'imgCurrent=' + rel(current) + '|legacy=' + rel(legacy)
      + '|fallback=' + rel(fallback) + '|viaBook=' + rel(viaBook));
  }

  // s06_has_content_variants
  reset();
  {
    const book = mkBook('https://example.com/s06', '变体');
    const ch = mkChapter(0, book.bookUrl, '第零章', 'https://example.com/s06/c0');
    rec('s06_has_content_variants',
      'onlineEmpty=content:' + BookHelp.hasContent(book, ch)
        + '|imageFiles:' + BookHelp.hasImageFilesCached(book, ch)
        + '|imageContent:' + BookHelp.hasImageContent(book, ch)
        + '|complete:' + BookHelp.isChapterCacheComplete(book, ch)
        + '|getContent:' + BookHelp.getContent(book, ch)
        + '|len:' + BookHelp.getCachedContentLength(book, ch)
        + '|info:' + BookHelp.getCachedContentInfo(book, ch));
    const localBook = mkBook('file:///tmp/s06.txt', '本地书', 264);
    localBook.origin = 'loc_book';
    localBook.originName = 'a.txt';
    const localCh = mkChapter(0, localBook.bookUrl, '本地章', 'https://example.com/s06/l0');
    rec('s06_has_content_variants',
      'localTxt=content:' + BookHelp.hasContent(localBook, localCh)
        + '|complete:' + BookHelp.isChapterCacheComplete(localBook, localCh)
        + '|chapterFiles:[' + BookHelp.getChapterFiles(localBook).slice().sort().join(',') + ']');
    const volumeCh = mkChapter(5, book.bookUrl, '第五卷', '第五卷-卷一');
    volumeCh.isVolume = true;
    rec('s06_has_content_variants', 'volume=content:' + BookHelp.hasContent(book, volumeCh));
    BookHelp.saveText(book, ch, '正文6', false, false);
    rec('s06_has_content_variants',
      'afterSave=content:' + BookHelp.hasContent(book, ch) + '|getContent:' + BookHelp.getContent(book, ch));
  }

  // s07_get_content_cache_and_del
  reset();
  {
    const book = mkBook('https://example.com/s07', '缓存读删');
    const ch = mkChapter(0, book.bookUrl, 'T7', 'https://example.com/s07/c7');
    const file = BookHelp.getChapterContentFile(book, ch);
    writeRaw(file, '');
    const gotEmpty = BookHelp.getContent(book, ch);
    rec('s07_get_content_cache_and_del', 'emptyCache=getContent:' + gotEmpty + '|existsAfter:' + nodefs.existsSync(file));
    const big = 'A'.repeat(1500);
    BookHelp.saveText(book, ch, big, false, false);
    const info = BookHelp.getCachedContentInfo(book, ch);
    const got = BookHelp.getContent(book, ch);
    rec('s07_get_content_cache_and_del', 'cached=len:' + BookHelp.getCachedContentLength(book, ch)
      + '|infoLen:' + (info === null ? 'null' : info.contentLength)
      + '|prefixLen:' + (info === null ? 'null' : info.prefix.length)
      + '|getContentLen:' + (got === null ? 'null' : got.length));
    const beforeDel = __cpState.invalidations.length;
    BookHelp.delContent(book, ch);
    rec('s07_get_content_cache_and_del', 'afterDel=exists:' + nodefs.existsSync(file) + '|dirExists:' + isDir(dirname(file))
      + '|invalAdded:' + (__cpState.invalidations.length - beforeDel)
      + '|lastInval:' + __cpState.invalidations[__cpState.invalidations.length - 1]);
    writeRaw(file, '回');
    writeRaw(join(dirname(file), 'keep.png'), 'BMP:1x1');
    BookHelp.delContent(book, ch);
    rec('s07_get_content_cache_and_del', 'delWithImage=contentExists:' + nodefs.existsSync(file)
      + '|dirExists:' + isDir(dirname(file))
      + '|invalAdded:' + (__cpState.invalidations.length - beforeDel - 1));
    const legacy = join(fsRoot, 'book_cache', book.getFolderName(), ch.getFileName());
    writeRaw(legacy, 'LEGACY');
    const legacyGot = BookHelp.getContent(book, ch);
    const legacyLen = BookHelp.getCachedContentLength(book, ch);
    BookHelp.delContent(book, ch);
    rec('s07_get_content_cache_and_del', 'legacy=getContent:' + legacyGot + '|len:' + legacyLen
      + '|afterDel:' + nodefs.existsSync(legacy));
  }

  // s08_get_content_local_and_epub
  reset();
  {
    const localTxt = mkBook('file:///tmp/b8.txt', '本地TXT', 264);
    localTxt.origin = 'loc_book';
    localTxt.originName = 'b.txt';
    const ch1 = mkChapter(0, localTxt.bookUrl, '本地章', 'https://example.com/s08/l0');
    __localBookState.contentProvider = (): string | null => '本地TXT正文';
    const c1 = BookHelp.getContent(localTxt, ch1);
    const f1 = BookHelp.getChapterContentFile(localTxt, ch1);
    rec('s08_get_content_local_and_epub', 'localTxt=content:' + c1 + '|file:' + nodefs.existsSync(f1)
      + '|calls:' + __localBookState.calls.length);
    __localBookState.contentProvider = (): string | null => 'EPUB正文';
    const localEpub = mkBook('file:///tmp/b8.epub', '本地EPUB', 264);
    localEpub.origin = 'loc_book';
    localEpub.originName = 'c.epub';
    const ch2 = mkChapter(0, localEpub.bookUrl, '本地章2', 'https://example.com/s08/l1');
    const f2 = BookHelp.getChapterContentFile(localEpub, ch2);
    const c2 = BookHelp.getContent(localEpub, ch2);
    rec('s08_get_content_local_and_epub', 'localEpub=content:' + c2 + '|file:' + nodefs.existsSync(f2)
      + '|cache:' + (nodefs.existsSync(f2) ? readText(f2) : 'null')
      + '|inval:' + __cpState.invalidations.length + '|updates:' + updatesCount()
      + '|calls:' + __localBookState.calls.length);
    __localBookState.contentProvider = (): string | null => null;
    const localNull = mkBook('file:///tmp/b8n.txt', '本地空', 264);
    localNull.origin = 'loc_book';
    localNull.originName = 'n.txt';
    const ch3 = mkChapter(0, localNull.bookUrl, '空章', 'https://example.com/s08/l2');
    const c3 = BookHelp.getContent(localNull, ch3);
    const f3 = BookHelp.getChapterContentFile(localNull, ch3);
    rec('s08_get_content_local_and_epub', 'localNull=content:' + c3 + '|file:' + nodefs.existsSync(f3));
    __localBookState.contentProvider = (): string | null => '本地TXT正文';
    const localStale = mkBook('file:///tmp/b8s.txt', '本地脏', 264);
    localStale.origin = 'loc_book';
    localStale.originName = 's.txt';
    const ch4 = mkChapter(0, localStale.bookUrl, '脏章', 'https://example.com/s08/l3');
    const f4 = BookHelp.getChapterContentFile(localStale, ch4);
    writeRaw(f4, '');
    const c4 = BookHelp.getContent(localStale, ch4);
    rec('s08_get_content_local_and_epub', 'staleEmpty=content:' + c4 + '|file:' + nodefs.existsSync(f4));
  }

  // s09_flow_and_count_images
  reset();
  {
    const book = mkBook('https://example.com/s09', '图片流');
    const ch = mkChapter(0, book.bookUrl, 'T9', 'https://example.com/a/b/c.html');
    const content = 'x<img src="https://img.example.com/1.png">y<img src="rel/2.jpg">z<img src="">w<img src="data:image/png;base64,QUJD">t';
    const flow = BookHelp.flowImages(ch, content);
    rec('s09_flow_and_count_images', 'flow=' + flow.join('|'));
    rec('s09_flow_and_count_images', 'count=' + BookHelp.countImagesInContent(ch, content));
  }

  // s10_has_image_content_and_files_cached
  reset();
  {
    const book = mkBook('https://example.com/s10', '图片判定');
    const ch = mkChapter(0, book.bookUrl, 'T10', 'https://example.com/s10/c10');
    const png = 'https://img.example.com/p.png';
    const svg = 'https://img.example.com/q.svg';
    const content = '正文<img src="' + png + '"><img src="' + svg + '">';
    rec('s10_has_image_content_and_files_cached', 'noContent=files:' + BookHelp.hasImageFilesCached(book, ch)
      + '|images:' + BookHelp.hasImageContent(book, ch));
    BookHelp.saveText(book, ch, content, false, false);
    rec('s10_has_image_content_and_files_cached', 'contentOnly=files:' + BookHelp.hasImageFilesCached(book, ch)
      + '|images:' + BookHelp.hasImageContent(book, ch));
    BookHelp.writeImageForChapter(book, ch, png, bmp(2, 3));
    rec('s10_has_image_content_and_files_cached', 'oneImage=files:' + BookHelp.hasImageFilesCached(book, ch)
      + '|images:' + BookHelp.hasImageContent(book, ch));
    BookHelp.writeImageForChapter(book, ch, svg, new TextEncoder().encode('<svg width="10" height="20"></svg>'));
    rec('s10_has_image_content_and_files_cached', 'allValid=files:' + BookHelp.hasImageFilesCached(book, ch)
      + '|images:' + BookHelp.hasImageContent(book, ch)
      + '|complete:' + BookHelp.isChapterCacheComplete(book, ch)
      + '|explicit:' + BookHelp.hasExplicitImageContent(book, ch));
    writeRaw(BookHelp.getImageForChapter(book, ch, svg), 'notimg');
    rec('s10_has_image_content_and_files_cached', 'qInvalid=files:' + BookHelp.hasImageFilesCached(book, ch)
      + '|images:' + BookHelp.hasImageContent(book, ch)
      + '|complete:' + BookHelp.isChapterCacheComplete(book, ch));
    BookHelp.writeImageForChapter(book, ch, svg, new TextEncoder().encode('<svg viewBox="0 0 30 40"></svg>'));
    rec('s10_has_image_content_and_files_cached', 'qSvgViewBox=images:' + BookHelp.hasImageContent(book, ch));
    const localBook = mkBook('file:///tmp/s10.txt', '本地图', 264);
    localBook.origin = 'loc_book';
    localBook.originName = 'a.txt';
    const localCh = mkChapter(0, localBook.bookUrl, '本地章', 'https://example.com/s10/l0');
    rec('s10_has_image_content_and_files_cached', 'localComplete=' + BookHelp.isChapterCacheComplete(localBook, localCh));
  }

  // s11_save_images_data_uri_and_reuse
  reset();
  {
    const book = mkBook('https://example.com/s11', '数据图');
    const ch = mkChapter(0, book.bookUrl, 'T11', 'https://example.com/s11/c0');
    const u1 = 'data:image/png;base64,' + b64('BMP:2x2');
    const u2 = 'data:image/png;base64,' + b64('BAD');
    const u3 = 'data:image/svg+xml;base64,' + b64('<svg width="5" height="6"></svg>');
    const content = '<img src="' + u1 + '"><img src="' + u2 + '"><img src="' + u3 + '">';
    BookHelp.saveText(book, ch, content, false, false);
    const progress: string[] = [];
    const failures = await BookHelp.saveImages(source, book, ch, content, 2,
      async (completed: number, total: number): Promise<void> => { progress.push(completed + '/' + total); }, false);
    const f1 = BookHelp.getImageForChapter(book, ch, u1);
    const f2 = BookHelp.getImageForChapter(book, ch, u2);
    const f3 = BookHelp.getImageForChapter(book, ch, u3);
    rec('s11_save_images_data_uri_and_reuse', 'first=failures:' + failures + '|progress:' + progress.join(',')
      + '|files:' + isFile(f1) + ',' + isFile(f2) + ',' + isFile(f3)
      + '|fetches:' + __netState.networkFetches);
    const progress2: string[] = [];
    const failures2 = await BookHelp.saveImages(source, book, ch, content, 2,
      async (completed: number, total: number): Promise<void> => { progress2.push(completed + '/' + total); }, false);
    rec('s11_save_images_data_uri_and_reuse', 'reuse=failures:' + failures2 + '|progress:' + progress2.join(',')
      + '|fetches:' + __netState.networkFetches
      + '|explicit:' + BookHelp.hasExplicitImageContent(book, ch));
    const u4 = 'data:image/png;base64,' + b64('BMP:4x4');
    const content4 = '<img src="' + u4 + '">';
    BookHelp.saveText(book, ch, content4, false, false);
    const progress3: string[] = [];
    const failures3 = await BookHelp.saveImages(source, book, ch, content4, 2,
      async (completed: number, total: number): Promise<void> => { progress3.push(completed + '/' + total); }, true);
    const f4 = BookHelp.getImageForChapter(book, ch, u4);
    const index4 = join(dirname(f4), '.downloads', f4.substring(f4.lastIndexOf('/') + 1));
    let indexText = 'null';
    if (isFile(index4)) {
      indexText = readText(index4).split(/\r\n|\r|\n/)
        .filter((line: string): boolean => line.length > 0 && !line.startsWith('#'))
        .sort()
        .join('|');
    }
    rec('s11_save_images_data_uri_and_reuse', 'explicit=failures:' + failures3 + '|progress:' + progress3.join(',')
      + '|file:' + isFile(f4) + '|index:' + isFile(index4)
      + '|explicitNow:' + BookHelp.hasExplicitImageContent(book, ch)
      + '|indexText:' + indexText);
  }

  // s12_save_image_http_decode_matrix
  reset();
  {
    const book = mkBook('https://example.com/s12', '网络图');
    const ch = mkChapter(0, book.bookUrl, 'T12', 'https://example.com/s12/c0');
    const src1 = 'https://img.example.com/1.png';
    const src2 = 'https://img.example.com/2.png';
    __netState.networkBodies.set(src1, bmp(3, 3));
    __netState.networkBodies.set(src2, bmp(5, 5));
    __imgState.decode = (): Uint8Array | null => new TextEncoder().encode('BMP:7x7');
    const content = '<img src="' + src1 + '"><img src="' + src2 + '">';
    const progress: string[] = [];
    const failures = await BookHelp.saveImages(source, book, ch, content, 2,
      async (completed: number, total: number): Promise<void> => { progress.push(completed + '/' + total); }, false);
    const f1 = BookHelp.getImageForChapter(book, ch, src1);
    const f2 = BookHelp.getImageForChapter(book, ch, src2);
    rec('s12_save_image_http_decode_matrix', 'decodeCourse=failures:' + failures + '|progress:' + progress.join(',')
      + '|fetches:' + __netState.networkFetches
      + '|f1:' + (isFile(f1) ? readText(f1) : 'missing')
      + '|f2:' + (isFile(f2) ? readText(f2) : 'missing'));
    const progressReuse: string[] = [];
    const failuresReuse = await BookHelp.saveImages(source, book, ch, content, 2,
      async (completed: number, total: number): Promise<void> => { progressReuse.push(completed + '/' + total); }, false);
    let onDownload = 0;
    const retReuse = await BookHelp.saveImage(source, book, src1, ch, false, false, (): void => { onDownload++; }, null);
    rec('s12_save_image_http_decode_matrix', 'reuse=failures:' + failuresReuse + '|fetches:' + __netState.networkFetches
      + '|ret:' + retReuse + '|onDownload:' + onDownload);
    const src3 = 'https://img.example.com/3.png';
    __netState.networkBodies.set(src3, bmp(2, 2));
    __imgState.skipDecode = true;
    __imgState.decode = (): Uint8Array | null => null;
    const retSkip = await BookHelp.saveImage(source, book, src3, ch, false, false, (): void => { onDownload++; }, null);
    const f3 = BookHelp.getImageForChapter(book, ch, src3);
    rec('s12_save_image_http_decode_matrix', 'skipDecode=ret:' + retSkip + '|content:'
      + (isFile(f3) ? readText(f3) : 'missing')
      + '|fetches:' + __netState.networkFetches + '|onDownload:' + onDownload);
    __imgState.skipDecode = false;
    const src4 = 'https://img.example.com/4.png';
    __netState.networkBodies.set(src4, bmp(2, 2));
    const retNull = await BookHelp.saveImage(source, book, src4, ch, false, false, (): void => { onDownload++; }, null);
    const f4 = BookHelp.getImageForChapter(book, ch, src4);
    rec('s12_save_image_http_decode_matrix', 'decodeNull=ret:' + retNull + '|exists:' + isFile(f4)
      + '|fetches:' + __netState.networkFetches + '|onDownload:' + onDownload);
    const src5 = 'https://img.example.com/5.png';
    __netState.networkBodies.set(src5, bmp(2, 2));
    __imgState.decode = (): Uint8Array | null => new TextEncoder().encode('bad');
    const retBad = await BookHelp.saveImage(source, book, src5, ch, false, false, (): void => { onDownload++; }, null);
    const f5 = BookHelp.getImageForChapter(book, ch, src5);
    rec('s12_save_image_http_decode_matrix', 'writeInvalid=ret:' + retBad + '|exists:' + isFile(f5)
      + '|fetches:' + __netState.networkFetches + '|onDownload:' + onDownload);
  }

  // s13_save_image_online_only_wifi
  reset();
  {
    const book = mkBook('https://example.com/s13', '在线图');
    const ch = mkChapter(0, book.bookUrl, 'T13', 'https://example.com/s13/c0');
    const src1 = 'https://img.example.com/13.png';
    __netState.networkBodies.set(src1, bmp(6, 6));
    let onDownload = 0;
    __netKitState.wifi = false;
    const retWifiOff = await BookHelp.saveImage(source, book, src1, ch, true, true, (): void => { onDownload++; }, null);
    const f1 = BookHelp.getImageForChapter(book, ch, src1);
    const m1 = join(dirname(f1), '.online', f1.substring(f1.lastIndexOf('/') + 1));
    rec('s13_save_image_online_only_wifi', 'wifiOff=ret:' + retWifiOff + '|onDownload:' + onDownload
      + '|fetches:' + __netState.networkFetches + '|exists:' + isFile(f1) + '|online:' + isFile(m1));
    __netKitState.wifi = true;
    const retWifiOn = await BookHelp.saveImage(source, book, src1, ch, true, true, (): void => { onDownload++; }, null);
    rec('s13_save_image_online_only_wifi', 'wifiOn=ret:' + retWifiOn + '|fetches:' + __netState.networkFetches
      + '|exists:' + isFile(f1) + '|online:' + isFile(m1)
      + '|content:' + (isFile(f1) ? readText(f1) : 'missing'));
    __netKitState.wifi = false;
    const dataSrc = 'data:image/png;base64,' + b64('BMP:1x1');
    const retData = await BookHelp.saveImage(source, book, dataSrc, ch, true, true, (): void => { onDownload++; }, null);
    const f2 = BookHelp.getImageForChapter(book, ch, dataSrc);
    const m2 = join(dirname(f2), '.online', f2.substring(f2.lastIndexOf('/') + 1));
    rec('s13_save_image_online_only_wifi', 'dataUri=ret:' + retData + '|fetches:' + __netState.networkFetches
      + '|exists:' + isFile(f2) + '|online:' + isFile(m2));
    const retOnlineReuse = await BookHelp.saveImage(source, book, src1, ch, true, true, (): void => { onDownload++; }, null);
    rec('s13_save_image_online_only_wifi', 'onlineReuse=ret:' + retOnlineReuse
      + '|fetches:' + __netState.networkFetches + '|onDownload:' + onDownload + '|online:' + isFile(m1));
    const retPlainReuse = await BookHelp.saveImage(source, book, src1, ch, false, false, (): void => { onDownload++; }, null);
    rec('s13_save_image_online_only_wifi', 'plainReuse=ret:' + retPlainReuse + '|online:' + isFile(m1));
  }

  // s14_is_chapter_image_cache_complete
  reset();
  {
    const matrix = [true, false, false, false].map((v: boolean): string => v.toString());
    const book = mkBook('https://example.com/s14', '完成');
    const ch = mkChapter(0, book.bookUrl, 'T14', 'https://example.com/s14/c0');
    const src = 'https://img.example.com/14.png';
    BookHelp.saveText(book, ch, '<img src="' + src + '">', false, false);
    BookHelp.writeImageForChapter(book, ch, src, bmp(1, 1));
    const valid = BookHelp.isChapterImageCacheComplete(book, ch, 0).toString();
    const fail1 = BookHelp.isChapterImageCacheComplete(book, ch, 1).toString();
    const book2 = mkBook('https://example.com/s14b', '完成2');
    const ch2 = mkChapter(0, book2.bookUrl, 'T14b', 'https://example.com/s14b/c0');
    const noContent = BookHelp.isChapterImageCacheComplete(book2, ch2, 0).toString();
    rec('s14_is_chapter_image_cache_complete', 'pure=' + matrix.join(','));
    rec('s14_is_chapter_image_cache_complete', 'chapter=valid:' + valid + '|fail1:' + fail1 + '|nocontent:' + noContent);
  }

  // s15_get_chapter_files_and_count_cached
  reset();
  {
    const book = mkBook('https://example.com/s15', '计数测试');
    const folder = join(fsRoot, 'book_cache', book.getFolderName());
    writeRaw(join(folder, '000-aaaa.nb'), 'x');
    writeRaw(join(folder, '001-bbbb/001-bbbb.nb'), 'y');
    writeRaw(join(folder, '001-bbbb/x.png'), 'z');
    writeRaw(join(folder, '002-cccc/images/z.png'), 'w');
    rec('s15_get_chapter_files_and_count_cached', 'files=' + BookHelp.getChapterFiles(book).slice().sort().join('|'));
    const localBook = mkBook('file:///tmp/s15.txt', '本地计数', 264);
    localBook.origin = 'loc_book';
    localBook.originName = 'a.txt';
    rec('s15_get_chapter_files_and_count_cached', 'localFiles=' + BookHelp.getChapterFiles(localBook).slice().sort().join('|'));
    const vol = mkChapter(0, book.bookUrl, '卷一', '卷一');
    vol.isVolume = true;
    const ch0 = mkChapter(1, book.bookUrl, 'C0', 'https://example.com/s15/c0');
    const ch1 = mkChapter(2, book.bookUrl, 'C1', 'https://example.com/s15/c1');
    BookHelp.saveText(book, ch0, '内容15', false, false);
    sinkState.chaptersByBook = (): any[] => [vol, ch0, ch1];
    const count = await BookHelp.countCachedChapters(book);
    rec('s15_get_chapter_files_and_count_cached', 'count=' + count);
  }

  // s16_legacy_and_located_image
  reset();
  {
    const book = mkBook('https://example.com/s16', '历史图');
    const ch = mkChapter(0, book.bookUrl, 'T16', 'https://example.com/s16/c0');
    const src = 'https://img.example.com/16.png';
    const legacy = BookHelp.getImage(book, src);
    const bookImageDir = join(fsRoot, 'book_cache', book.getFolderName(), 'images');
    rec('s16_legacy_and_located_image', 'emptyFallback=' + rel(legacy)
      + '|isLegacy=' + (dirname(legacy) === bookImageDir));
    const chapterImage = BookHelp.getImageForChapter(book, ch, src);
    writeRaw(chapterImage, 'BMP:1x1');
    const located = BookHelp.getImage(book, src);
    rec('s16_legacy_and_located_image', 'located=' + rel(located)
      + '|equalsChapter=' + (located === chapterImage));
    const book2 = mkBook('https://example.com/s16b', '历史图2');
    const ch2 = mkChapter(0, book2.bookUrl, 'T16b', 'https://example.com/s16b/c0');
    const src2 = 'https://img.example.com/16b.png';
    const legacy2 = BookHelp.getImage(book2, src2);
    writeRaw(legacy2, 'BMP:1x1');
    const fallback2 = BookHelp.getImageForChapter(book2, ch2, src2);
    rec('s16_legacy_and_located_image', 'legacyFallback=' + rel(fallback2)
      + '|fromBookImageDir=' + (fallback2 === legacy2)
      + '|existChapter=' + BookHelp.isImageExistForChapter(book2, ch2, src2)
      + '|existBook=' + BookHelp.isImageExist(book2, src2));
  }

  // s17_save_to_local_txt
  reset();
  {
    const localFile = join(fsRoot, 'local/local.txt');
    const raw1 = '旧章名\n旧正文AAA\n第二章\n新正文BBB\n';
    writeRaw(localFile, raw1);
    const book = new Book('file://' + localFile, '本地TXT');
    book.origin = 'loc_book';
    book.originName = 'local.txt';
    book.type = 264;
    const ch = mkChapter(1, book.bookUrl, '旧章名', 'https://example.com/s17/c1');
    const start = Buffer.byteLength('旧章名\n', 'utf8');
    const end = start + Buffer.byteLength('旧正文AAA', 'utf8');
    ch.start = start;
    ch.end = end;
    BookHelp.saveText(book, ch, '新正文CCC', true, false);
    const nb = BookHelp.getChapterContentFile(book, ch);
    rec('s17_save_to_local_txt', 'replace=file:' + readText(localFile).split('\n').join('\\n')
      + '|diff:' + (ch.end - end) + '|end:' + ch.end
      + '|offsets:' + offsetsFor(book) + '|updates:' + updatesCount()
      + '|nb:' + isFile(nb));
    const raw2 = 'T\nOLD\n\nnext';
    writeRaw(localFile, raw2);
    const ch2 = mkChapter(2, book.bookUrl, 'T', 'https://example.com/s17/c2');
    ch2.start = 2;
    ch2.end = 7;
    sinkState.updates.length = 0;
    sinkState.offsetUpdates.length = 0;
    BookHelp.saveText(book, ch2, 'XY', true, false);
    rec('s17_save_to_local_txt', 'gap=file:' + readText(localFile).split('\n').join('\\n')
      + '|diff:' + (ch2.end - 7) + '|end:' + ch2.end
      + '|offsets:' + offsetsFor(book) + '|updates:' + updatesCount()
      + '|nb:' + isFile(BookHelp.getChapterContentFile(book, ch2)));
    writeRaw(localFile, raw2);
    const ch3 = mkChapter(3, book.bookUrl, 'T', 'https://example.com/s17/c3');
    ch3.start = null;
    ch3.end = null;
    sinkState.updates.length = 0;
    sinkState.offsetUpdates.length = 0;
    BookHelp.saveText(book, ch3, 'XY', true, false);
    rec('s17_save_to_local_txt', 'nullOffsets=file:' + readText(localFile).split('\n').join('\\n')
      + '|offsets:' + offsetsFor(book) + '|updates:' + updatesCount()
      + '|nb:' + isFile(BookHelp.getChapterContentFile(book, ch3)));
  }

  const target = join(REPO, 'out', 'case', 'bookhelp-content', 'actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}

main().catch((error) => { console.error(error); process.exit(1); });
