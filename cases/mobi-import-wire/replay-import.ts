// cases/mobi-import-wire/replay-import.ts —— stages[1]（Node replay，runner 装配）实际读数。
// 输出 out/case/mobi-import-wire/actual.json（[{scenario, pages:[{text}]}]），判据对拍在 golden.json + fidelity stage。
// 三块：A) ImportService.importGivenFiles 放行 + 写链 spy；B) parseChaptersFor 分派（mobiParser vs txtParser，含篡改阳性对照）；
//       C) 合成 PDB 真解析 smoke（MobiBookParser→MobiFile→lib/mobi，复用 mobi-b6 kf6_basic / mobi-b5 exth fixture）。
// 产品真身 + 替身边界见 prepare.mjs / stubs/ 与 README「证据边界」。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { ImportService } from './ImportService.ts';
import { ImportService as TamperedImportService } from './ImportServiceTampered.ts';
import { Book, BookChapter } from './EntitiesStub.ts';
import { parserCalls } from './ParsersStub.ts';
import { drainReplayLogs } from './SupportStub.ts';
import { importSpy } from './ImportPlatformSpy.ts';

const REPO: string = process.cwd();
const OUT: string = join(REPO, 'out', 'case', 'mobi-import-wire');
const FIXDIR: string = join(OUT, 'fixtures');
const TREE: string = join(REPO, 'cases', 'mobi-import-wire', '.tmp', 'tree');
const CACHE: string = join(OUT, 'cache');

interface Scenario { scenario: string; pages: { text: string }[]; }
const actual: Scenario[] = [];
function scenario(name: string, pages: string[]): void {
  const body: { text: string }[] = [];
  for (const p of pages) body.push({ text: p });
  actual.push({ scenario: name, pages: body });
}
function errText(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

type ServiceCtor = new (bookRepo: unknown, chapterRepo: unknown, context: unknown) => {
  importGivenFiles(uris: string[]): Promise<unknown[]>;
};
type ParseCtor = new (bookRepo: unknown, chapterRepo: unknown, context: unknown) => {
  parseChaptersFor(bookUrl: string): Promise<void>;
};
function fakeContext(): { cacheDir: string } {
  mkdirSync(CACHE, { recursive: true });
  return { cacheDir: CACHE };
}

async function runImport(Ctor: ServiceCtor, uris: string[]): Promise<{ threw: string; writeChain: string; returned: string }> {
  importSpy.reset();
  drainReplayLogs();
  let threw = 'false';
  let returned = '0';
  try {
    const books: unknown[] = await new Ctor({}, {}, fakeContext()).importGivenFiles(uris);
    returned = String(books.length);
  } catch (e) {
    threw = 'true';
  }
  return { threw: threw, writeChain: importSpy.state().calls.join('|'), returned: returned };
}

async function runParse(Ctor: ParseCtor, bookUrl: string, originName: string): Promise<Record<string, string>> {
  parserCalls.reset();
  drainReplayLogs();
  const book: Book = new Book();
  book.bookUrl = bookUrl;
  book.name = originName.replace(/\.[^.]+$/, '');
  book.originName = originName;
  book.origin = 'local';
  let inserted = '0';
  let updates = '0';
  const bookRepo = {
    async getBook(_url: string): Promise<Book> { return book; },
    async update(_b: Book): Promise<void> { updates = String(Number(updates) + 1); },
  };
  const chapterRepo = {
    async getChapterList(_url: string): Promise<BookChapter[]> { return []; },
    async insert(_url: string, chapters: BookChapter[]): Promise<void> { inserted = String(chapters.length); },
  };
  let parseError = '<none>';
  try {
    const svc = new Ctor(bookRepo, chapterRepo, fakeContext());
    await svc.parseChaptersFor(bookUrl);
  } catch (e) {
    parseError = errText(e);
  }
  return {
    mobiCalls: parserCalls.mobi.length > 0 ? parserCalls.mobi.join(',') : '<none>',
    txtCalls: parserCalls.txt.length > 0 ? parserCalls.txt.join(',') : '<none>',
    inserted: inserted,
    totalChapterNum: String(book.totalChapterNum),
    latestChapterTitle: book.latestChapterTitle,
    updates: updates,
    parseError: parseError,
  };
}

async function main(): Promise<void> {
  mkdirSync(FIXDIR, { recursive: true });
  mkdirSync(CACHE, { recursive: true });
  const b6: Record<string, string> = JSON.parse(readFileSync(join(REPO, 'cases/mobi-b6/fixtures.json'), 'utf8'));
  const b5: Record<string, string> = JSON.parse(readFileSync(join(REPO, 'cases/mobi-b5/fixtures.json'), 'utf8'));
  const kf6Path: string = join(FIXDIR, 'kf6_basic.mobi');
  writeFileSync(kf6Path, Buffer.from(b6.kf6_basic, 'hex'));
  const exthPath: string = join(FIXDIR, 'exth.mobi');
  writeFileSync(exthPath, Buffer.from(b5.exth, 'hex'));
  const mobiPath: string = join(FIXDIR, 'sample.mobi');
  writeFileSync(mobiPath, Buffer.from(b6.kf6_basic, 'hex'));
  const upperPath: string = join(FIXDIR, 'SAMPLE.MOBI');
  writeFileSync(upperPath, Buffer.from(b6.kf6_basic, 'hex'));
  const azw3Path: string = join(FIXDIR, 'sample.azw3');
  writeFileSync(azw3Path, 'placeholder-azw3');
  const azwPath: string = join(FIXDIR, 'sample.azw');
  writeFileSync(azwPath, 'placeholder-azw');
  const txtPath: string = join(FIXDIR, 'sample.txt');
  writeFileSync(txtPath, '第一章 试\n正文行\n');

  // ---- s01：导入放行 + 写链被调（.mobi/.azw3/.azw/.MOBI + mixed + txt 对照） ----
  const groups: Array<[string, string[]]> = [
    ['mobi', [mobiPath]],
    ['azw3', [azw3Path]],
    ['azw', [azwPath]],
    ['upper', [upperPath]],
    ['mixed', [txtPath, mobiPath]],
    ['txtControl', [txtPath]],
  ];
  const pages1: string[] = [];
  for (const group of groups) {
    const r = await runImport(ImportService, group[1]);
    pages1.push(group[0] + '.threw=' + r.threw);
    pages1.push(group[0] + '.writeChain=' + r.writeChain);
  }
  scenario('s01 import-given-files 放行并进入写链', pages1);

  // ---- s02：parseChaptersFor 分派 mobiParser，不回落 txtParser；txt 对照走 txtParser ----
  const wire = await runParse(ImportService, 'file:///replay/sample.mobi', 'sample.mobi');
  const txtCtl = await runParse(ImportService, 'file:///replay/sample.txt', 'sample.txt');
  scenario('s02 parseChaptersFor 分派到 mobiParser（txt 对照不误入）', [
    'mobiDispatch.mobiCalls=' + wire.mobiCalls,
    'mobiDispatch.txtCalls=' + wire.txtCalls,
    'mobiDispatch.inserted=' + wire.inserted,
    'mobiDispatch.totalChapterNum=' + wire.totalChapterNum,
    'mobiDispatch.latestChapterTitle=' + wire.latestChapterTitle,
    'txtDispatch.mobiCalls=' + txtCtl.mobiCalls,
    'txtDispatch.txtCalls=' + txtCtl.txtCalls,
    'txtDispatch.inserted=' + txtCtl.inserted,
  ]);

  // ---- s03：阳性对照——禁用 MOBI 分支的篡改副本必须回落 TXT（golden 期望 txt；若未回落即对拍失败） ----
  const tampered = await runParse(TamperedImportService, 'file:///replay/sample.mobi', 'sample.mobi');
  scenario('s03 阳性对照：禁用 MOBI 分支的篡改副本回落 TXT', [
    'tampered.mobiCalls=' + tampered.mobiCalls,
    'tampered.txtCalls=' + tampered.txtCalls,
    'tampered.inserted=' + tampered.inserted,
    'tampered.totalChapterNum=' + tampered.totalChapterNum,
  ]);

  // ---- 合成 PDB 真解析 smoke：产品 MobiBookParser → MobiFile → lib/mobi ----
  const smokeStubs: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/stubs/SmokeStubs.ts')).href);
  smokeStubs.LocalBook.setCacheRoot(CACHE);
  const smokeMod: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/service/MobiBookParser.ts')).href);
  const MobiBookParser: any = smokeMod.MobiBookParser;
  const parser = new MobiBookParser();

  // ---- s04：kf6_basic → chapters/卷首/正文拼接（AAA+BBB+CCC+ZZ） ----
  const bookK: any = new smokeStubs.Book();
  bookK.bookUrl = 'file://' + kf6Path;
  bookK.originName = 'kf6_basic.mobi';
  bookK.name = 'kf6_basic';
  let chaptersCount = '0';
  let title0 = '<none>';
  let url0 = '<none>';
  let contentOut = '<none>';
  try {
    const list: any[] = await parser.parseChapters(bookK);
    chaptersCount = String(list.length);
    if (list.length > 0) {
      title0 = String(list[0].title);
      url0 = String(list[0].url);
      contentOut = await parser.loadChapterContent(bookK, list[0]);
    }
  } catch (e) {
    chaptersCount = 'threw:' + errText(e);
  }
  scenario('s04 合成 PDB kf6_basic 真解析 smoke（MobiBookParser→MobiFile→lib/mobi）', [
    'chapters=' + chaptersCount,
    'title0=' + title0,
    'url0=' + url0,
    'content=' + contentOut,
    'contentHasRawImg=' + String(contentOut.indexOf('<img') >= 0 || contentOut.indexOf('recindex:') >= 0),
  ]);

  // ---- s05：exth → upBookInfo metadata（title/author/description + 封面落点） ----
  const bookE: any = new smokeStubs.Book();
  bookE.bookUrl = 'file://' + exthPath;
  bookE.originName = 'exth.mobi';
  bookE.name = '';
  bookE.author = '';
  bookE.intro = null;
  bookE.coverUrl = null;
  try {
    MobiBookParser.upBookInfo(bookE);
  } catch (e) {
    bookE.name = '<threw:' + errText(e) + '>';
  }
  const coverUrl: string = bookE.coverUrl === null ? '' : bookE.coverUrl;
  scenario('s05 合成 PDB exth upBookInfo smoke', [
    'name=' + bookE.name,
    'author=' + bookE.author,
    'intro=' + (bookE.intro === null ? '<null>' : bookE.intro),
    'coverUrlEndsJpg=' + String(coverUrl.endsWith('.jpg')),
    'coverUrlInCoversDir=' + String(coverUrl.indexOf('/covers/') >= 0),
    'coverUrlStartsCacheDir=' + String(coverUrl.startsWith(CACHE + '/')),
  ]);

  // ---- s06：坏样本（文件缺失）归一：parseChapters→[]、loadChapterContent→''、upBookInfo→书籍导入异常 ----
  const bookB: any = new smokeStubs.Book();
  bookB.bookUrl = 'file://' + join(FIXDIR, 'missing.mobi');
  bookB.originName = 'missing.mobi';
  bookB.name = 'missing.mobi';
  let badThrew = 'false';
  let badCount = '0';
  let badContent = '<none>';
  try {
    const badList: any[] = await parser.parseChapters(bookB);
    badCount = String(badList.length);
    badContent = await parser.loadChapterContent(bookB, new smokeStubs.BookChapter());
  } catch (e) {
    badThrew = 'true';
  }
  let badIntro = '<none>';
  try {
    MobiBookParser.upBookInfo(bookB);
    badIntro = bookB.intro === null ? '<null>' : String(bookB.intro);
  } catch (e) {
    badIntro = 'threw:' + errText(e);
  }
  scenario('s06 坏样本归一：parseChapters→[]、loadChapterContent→空串、upBookInfo→书籍导入异常', [
    'parseThrew=' + badThrew,
    'chapters=' + badCount,
    'content=' + (badContent.length === 0 ? '<empty>' : badContent),
    'intro=' + badIntro,
  ]);

  // ---- s07：源级接线静态读数（产品源码直读，不执行 .ets） ----
  const svcSrc: string = readFileSync(join(REPO, 'entry/src/main/ets/service/ImportService.ets'), 'utf8');
  const appSrc: string = readFileSync(join(REPO, 'entry/src/main/ets/di/AppModule.ets'), 'utf8');
  const platSrc: string = readFileSync(join(REPO, 'entry/src/main/ets/service/localBook/import/ImportPlatform.ets'), 'utf8');
  const extSrc: string = readFileSync(join(REPO, 'entry/src/main/ets/help/book/BookExtensions.ets'), 'utf8');
  const parserSrc: string = readFileSync(join(REPO, 'entry/src/main/ets/service/MobiBookParser.ets'), 'utf8');
  const dm: RegExpMatchArray | null = svcSrc.match(/const parser: BookParser = Book\.isPdf\(book\)[\s\S]*?this\.txtParser\)\)\);/);
  const dispatch: string = dm === null ? '' : String(dm[0]);
  const pos = (text: string, sub: string): number => text.indexOf(sub);
  const dispatchOrder: boolean = dispatch.length > 0 &&
    pos(dispatch, 'Book.isPdf(book)') >= 0 &&
    pos(dispatch, 'Book.isPdf(book)') < pos(dispatch, 'Book.isEpub(book)') &&
    pos(dispatch, 'Book.isEpub(book)') < pos(dispatch, 'Book.isUmd(book)') &&
    pos(dispatch, 'Book.isUmd(book)') < pos(dispatch, 'Book.isMobi(book)') &&
    pos(dispatch, 'Book.isMobi(book)') < pos(dispatch, 'this.txtParser') &&
    dispatch.indexOf('Book.isMobi(book) ? this.mobiParser : this.txtParser') >= 0;
  const poStart: number = appSrc.indexOf('static parserOf(book: Book): BookParser {');
  const poEnd: number = appSrc.indexOf('private static isLocalEpub(book: Book): boolean');
  const parserOf: string = poStart >= 0 && poEnd > poStart ? appSrc.slice(poStart, poEnd) : '';
  const appBranch: boolean = parserOf.includes('if (Book.isMobi(book))') &&
    parserOf.includes('if (AppModule.mobiParser === null)') &&
    parserOf.includes('return AppModule.mobiParser;');
  const appOrder: boolean = parserOf.length > 0 &&
    parserOf.indexOf('if (Book.isMobi(book))') >= 0 &&
    parserOf.indexOf('if (Book.isMobi(book))') < parserOf.indexOf('if (AppModule.txtParser === null)');
  const suffixLine: string = extSrc.split('\n').find((l: string) => l.indexOf('BOOK_IMPORT_SUFFIXES') >= 0) ?? '';
  scenario('s07 源级接线静态读数（ImportService/AppModule/ImportPlatform/MobiBookParser/BookExtensions）', [
    'svc.importMobi=' + String(svcSrc.includes("import { MobiBookParser } from './MobiBookParser';")),
    'svc.mobiParserField=' + String(svcSrc.includes('private mobiParser: MobiBookParser = new MobiBookParser();')),
    'svc.noGateSymbols=' + String(!svcSrc.includes('collectUnsupportedMobiNames') && !svcSrc.includes('UNSUPPORTED_MOBI_MESSAGE') && !svcSrc.includes('NoStackTraceException')),
    'svc.noFileDocOrIsMobiFileName=' + String(!svcSrc.includes('FileDoc') && !svcSrc.includes('isMobiFileName')),
    'svc.dispatchOrder=' + String(dispatchOrder),
    'svc.suffixFilterKept=' + String(svcSrc.includes('options.fileSuffixFilters = importSuffixFilters()') && /import \{ importSuffixFilters \} from '\.\.\/help\/book\/BookExtensions';/.test(svcSrc)),
    'app.importMobi=' + String(appSrc.includes("import { MobiBookParser } from '../service/MobiBookParser';")),
    'app.mobiParserField=' + String(appSrc.includes('private static mobiParser: BookParser | null = null;')),
    'app.initMobi=' + String(appSrc.includes('AppModule.mobiParser = new MobiBookParser();')),
    'app.parserOfMobiBranch=' + String(appBranch),
    'app.parserOfOrder=' + String(appOrder),
    'plat.importMobi=' + String(platSrc.includes("import { MobiBookParser } from '../../MobiBookParser';")),
    'plat.mobiUpBookInfoDelegates=' + String(platSrc.includes('mobiUpBookInfo: (book: Book): void => MobiBookParser.upBookInfo(book),')),
    'plat.noEmptyMobiLambda=' + String(!platSrc.includes('mobiUpBookInfo: (_book: Book): void => {')),
    'parser.implementsBookParser=' + String(parserSrc.includes('export class MobiBookParser implements BookParser')),
    'parser.delegatesAll=' + String(parserSrc.includes('MobiFile.upBookInfo(book)') && parserSrc.includes('MobiFile.getChapterList(book)') && parserSrc.includes('MobiFile.getContent(book, chapter)')),
    'parser.normalizes=' + String(parserSrc.includes('return [];') && parserSrc.includes("return content === null ? '' : content;") && parserSrc.includes("return '';")),
    'ext.mobiSuffix=' + String(suffixLine.includes("'.mobi'")),
    'ext.azw3Suffix=' + String(suffixLine.includes("'.azw3'")),
    'ext.azwSuffix=' + String(suffixLine.includes("'.azw'")),
    'ext.isMobiFileNameKept=' + String(extSrc.includes('export function isMobiFileName(fileName: string): boolean')),
  ]);

  const target: string = join(OUT, 'actual.json');
  writeFileSync(target, JSON.stringify(actual, null, 2) + '\n');
  const items: number = actual.reduce((n: number, s: Scenario) => n + s.pages.length, 0);
  process.stdout.write(JSON.stringify({ ok: true, scenarios: actual.length, items: items, target: target }) + '\n');
}

await main();
