// cases/model-m3-localbook/src/scenarios.ts —— model 批 M-3（#664）产品真身重放。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 5 个 .ets 复制出的 .ts。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const STUB: any = await import(pathToFileURL(join(TREE, '__replay__/stubs.ts')).href);
const RS = STUB.RS;
const UMD: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/localBook/UmdFile.ts')).href);
const PDF: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/localBook/PdfFile.ts')).href);
const MOBI: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/localBook/MobiFile.ts')).href);
const IMG: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/ImageProvider.ts')).href);
const UmdFile = UMD.UmdFile;
const PdfFile = PDF.PdfFile;
const MobiFile = MOBI.MobiFile;
const ImageProvider = IMG.ImageProvider;
const Bitmap = IMG.Bitmap;
const Size = IMG.Size;

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];
function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) { box = { scenario: name, pages: [] }; scenarios.push(box); }
  box.pages.push({ text: text });
}
function esc(s: string | null | undefined): string {
  if (s === null || s === undefined) return 'null';
  let out = '';
  for (const ch of s) {
    if (ch === '"') out += '\\"';
    else if (ch === '\\') out += '\\\\';
    else if (ch === '\n') out += '\\n';
    else if (ch.charCodeAt(0) < 0x20) {
      let h = ch.charCodeAt(0).toString(16);
      while (h.length < 4) h = '0' + h;
      out += '\\u' + h;
    } else out += ch;
  }
  return out;
}
const tick = (): Promise<void> => new Promise<void>((r) => setTimeout(r, 0));
function mkBook(props: any): any { return Object.assign(new STUB.Book(), props); }
function mkChapter(props: any): any { return Object.assign(new STUB.BookChapter(), props); }
const enc = (s: string): Uint8Array => new TextEncoder().encode(s);

// ---------- s01 BaseLocalBookParse 接口形状（读产品源码） ----------
{
  const src = readFileSync(join(TREE, 'entry/src/main/ets/model/localBook/BaseLocalBookParse.ts'), 'utf8');
  const items: { name: string; text: string }[] = [];
  const re = /^\s+(\w+)\(([^)]*)\):\s*[^;]+;$/gm;
  let m: RegExpExecArray | null = null;
  while ((m = re.exec(src)) !== null) {
    const name: string = m[1];
    const params: number = m[2].trim().length === 0 ? 0 : m[2].split(',').length;
    const retRaw: string = m[0].substring(m[0].indexOf('):') + 2).replace(/;$/, '').trim();
    let ret: string = retRaw;
    if (retRaw === 'void') ret = 'void';
    else if (retRaw === 'BookChapter[]') ret = 'BookChapter[]';
    else if (retRaw === 'string | null') ret = 'String?';
    else if (retRaw === 'Promise<Uint8Array | null>') ret = 'InputStream?';
    items.push({ name: name, text: 'method=' + name + '|params=' + params + '|return=' + ret });
  }
  items.sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
  for (const it of items) rec('s01_base_interface', it.text);
}

// ---------- UmdFile ----------
function umdData(title: string, author: string, kind: string, coverHex: string, chapters: [string, string][]): string {
  let s = 'UMD1\n';
  s += 'TITLE|' + title + '\n';
  s += 'AUTHOR|' + author + '\n';
  s += 'KIND|' + kind + '\n';
  s += 'COVER|' + coverHex + '\n';
  for (const [t, c] of chapters) s += 'CH|' + t + '|' + c + '\n';
  return s;
}
{
  const u1 = 'file:///books/u1.umd';
  RS.streams.set(u1, umdData('UMD书名', 'UMD作者', 'UMD类型', '434f56',
    [['一章', '正文一'], ['二章', '正文二'], ['三章', '正文三']]));
  const bU1 = mkBook({ bookUrl: u1, name: '', originName: 'u1.umd' });
  UmdFile.upBookInfo(bU1);
  rec('s02_umd_info', 'name=' + bU1.name);
  rec('s02_umd_info', 'author=' + bU1.author);
  rec('s02_umd_info', 'kind=' + bU1.kind);
  rec('s02_umd_info', 'intro=' + esc(bU1.intro));
  const cover: string | null = bU1.coverUrl;
  rec('s02_umd_info', 'coverBase=' + (cover === null ? 'null' : cover.split('/').pop()));
  rec('s02_umd_info', 'coverBytes=' + (cover === null ? 'null' : STUB.hexOf(RS.writtenFiles.get(cover))));

  const list = UmdFile.getChapterList(bU1);
  rec('s03_umd_chapters', 'size=' + list.length);
  for (let i = 0; i < list.length; i++) {
    const ch = list[i];
    rec('s03_umd_chapters', 'ch' + i + '=' + ch.title + '|' + ch.url + '|' + ch.index + '|' + ch.bookUrl);
  }
  rec('s04_umd_content', 'c0=' + esc(UmdFile.getContent(bU1, mkChapter({ index: 0 }))));
  rec('s04_umd_content', 'c1=' + esc(UmdFile.getContent(bU1, mkChapter({ index: 1 }))));
  rec('s04_umd_content', 'c2=' + esc(UmdFile.getContent(bU1, mkChapter({ index: 2 }))));
  const imgNull = await UmdFile.getImage(bU1, 'h');
  rec('s05_umd_image', 'image=' + esc(STUB.textOfBytes(imgNull)));
}
{
  const u3 = 'file:///books/u3.umd';
  RS.streams.set(u3, umdData('U3', 'A3', 'K3', '434f5633', [['C', 'D']]));
  const bU3 = mkBook({ bookUrl: u3, originName: 'u3.umd' });
  const coverPath = STUB.LocalBook.getCoverPath(bU3);
  RS.existingFiles.add(coverPath);
  UmdFile.getChapterList(bU3);
  rec('s06_umd_fastcheck', 'coverUnchanged=' + !RS.writtenFiles.has(coverPath));
}
{
  const ubad = 'file:///books/bad.umd';
  RS.streams.set(ubad, 'BAD|data');
  const bBad = mkBook({ bookUrl: ubad, name: '原名', originName: 'bad.umd' });
  UmdFile.upBookInfo(bBad);
  rec('s07_umd_bad', 'intro=' + esc(bBad.intro));
  rec('s07_umd_bad', 'name=' + bBad.name);
  rec('s07_umd_bad', 'chapters=' + UmdFile.getChapterList(bBad).length);
  rec('s07_umd_bad', 'content=' + esc(UmdFile.getContent(bBad, mkChapter({ index: 0 }))));
}

// ---------- PdfFile ----------
for (const pc of [0, 1, 9, 10, 11, 20, 1334]) {
  const path = '/books/p' + pc + '.pdf';
  RS.pdfPageCounts.set(path, pc);
  const b = mkBook({ bookUrl: 'file://' + path, name: 'x', originName: 'p' + pc + '.pdf' });
  const list = PdfFile.getChapterList(b);
  rec('s08_pdf_chapters', 'pc' + pc + '_chapters=' + list.length);
  if (list.length > 0) {
    const first = list[0];
    const last = list[list.length - 1];
    rec('s08_pdf_chapters', 'pc' + pc + '_first=' + first.title + '|' + first.url + '|' + first.index + '|' + first.bookUrl);
    rec('s08_pdf_chapters', 'pc' + pc + '_last=' + last.title + '|' + last.url + '|' + last.index);
    rec('s08_pdf_chapters', 'pc' + pc + '_ctx0=' + esc(PdfFile.getContent(b, first)));
    rec('s08_pdf_chapters', 'pc' + pc + '_ctxLast=' + esc(PdfFile.getContent(b, last)));
  } else {
    rec('s08_pdf_chapters', 'pc' + pc + '_ctx0=' + esc(PdfFile.getContent(b, mkChapter({ index: 0 }))));
  }
}
{
  const infoPath = '/books/info.pdf';
  RS.pdfPageCounts.set(infoPath, 3);
  RS.pdfPageBytes.set(infoPath, 'PAGE|300x600|-1');
  const bInfo = mkBook({ bookUrl: 'file://' + infoPath, name: '', originName: '三体.pdf' });
  PdfFile.upBookInfo(bInfo);
  await tick();
  rec('s09_pdf_info', 'name=' + bInfo.name);
  rec('s09_pdf_info', 'intro=' + esc(bInfo.intro));
  const cover: string | null = bInfo.coverUrl;
  rec('s09_pdf_info', 'coverBase=' + (cover === null ? 'null' : cover.split('/').pop()));
  const bytes = cover === null ? undefined : RS.writtenFiles.get(cover);
  rec('s09_pdf_info', 'coverExists=' + (bytes !== undefined && bytes.length > 0));
}
{
  const imgPath = '/books/img.pdf';
  RS.pdfPageCounts.set(imgPath, 5);
  RS.pdfPageBytes.set(imgPath, 'PAGE|300x600|-1');
  const bImg = mkBook({ bookUrl: 'file://' + imgPath, name: 'img', originName: 'img.pdf' });
  rec('s11_pdf_image', 'page2=' + esc(STUB.textOfBytes(await PdfFile.getImage(bImg, '2'))));
  rec('s11_pdf_image', 'pageX=' + esc(STUB.textOfBytes(await PdfFile.getImage(bImg, 'x'))));
  rec('s11_pdf_image', 'page9=' + esc(STUB.textOfBytes(await PdfFile.getImage(bImg, '9'))));
  rec('s11_pdf_image', 'pageNeg=' + esc(STUB.textOfBytes(await PdfFile.getImage(bImg, '-1'))));
}
{
  const cPath = '/books/c.pdf';
  RS.pdfPageCounts.set(cPath, 11);
  const bC = mkBook({ bookUrl: 'file://' + cPath, name: 'c', originName: 'c.pdf' });
  const cList = PdfFile.getChapterList(bC);
  rec('s12_pdf_content', 'chapters=' + cList.length);
  rec('s12_pdf_content', 'ch0=' + esc(PdfFile.getContent(bC, cList[0])));
  rec('s12_pdf_content', 'ch1=' + esc(PdfFile.getContent(bC, cList[1])));
  rec('s12_pdf_content', 'ch2=' + esc(PdfFile.getContent(bC, mkChapter({ index: 2 }))));
}
{
  const csPath = '/books/cs.pdf';
  RS.pdfPageCounts.set(csPath, 3);
  RS.pdfPageCounts.set('content://books/cs.pdf', 3);
  const bCs = mkBook({ bookUrl: 'content://books/cs.pdf', name: 'cs', originName: 'cs.pdf' });
  const csList = PdfFile.getChapterList(bCs);
  rec('s13_pdf_content_scheme', 'chapters=' + csList.length);
  rec('s13_pdf_content_scheme', 'title0=' + (csList.length === 0 ? 'none' : csList[0].title));
}

// ---------- MobiFile ----------
{
  const m1 = 'file:///books/m1.mobi';
  const s0 = new STUB.KF6Section(0, '0', null, 1000);
  const s1 = new STUB.KF6Section(1, '2:filepos:0000001005', null, 2000);
  const s2 = new STUB.KF6Section(2, '2', null, 3000);
  s0.next = s1; s1.next = s2;
  const kf6 = new STUB.KF6Book();
  kf6.sections = [s0, s1, s2];
  kf6.sectionIdMap = new Map();
  kf6.sectionTexts = new Map([
    ['0', '<title>T0</title><p style="display:none">hide</p><p>Hello</p>'],
    ['2:filepos:0000001005', '<p>Memo</p>'],
    ['2', '<img recindex="00001" alt="pic" onclick="x" src="old"><a filepos="123">go</a><p>End</p>'],
  ]);
  kf6.resources = new Map([['recindex:00001', enc('IMG-A')]]);
  kf6.toc = [
    new STUB.TOC('第一章', 'filepos:0000000005'),
    new STUB.TOC('卷一', 'filepos:0000001005', [new STUB.TOC('第二章', 'filepos:0000001005')]),
    new STUB.TOC('第三章', 'filepos:0000002005'),
  ];
  kf6.metadata = new STUB.MobiMetadata();
  RS.pfdByBookUrl.set(m1, m1);
  RS.mobiBooks.set(m1, kf6);
  const bM1 = mkBook({ bookUrl: m1, name: '', originName: 'm1.mobi' });
  const kf6List = MobiFile.getChapterList(bM1);
  rec('s14_mobi_kf6_chapters', 'size=' + kf6List.length);
  for (let i = 0; i < kf6List.length; i++) {
    const ch = kf6List[i];
    rec('s14_mobi_kf6_chapters', 'ch' + i + '=' + ch.title + '|' + ch.url + '|vol=' + ch.isVolume + '|next=' + ch.getVariable('nextUrl'));
  }
  rec('s15_mobi_kf6_content', 'c0=' + esc(MobiFile.getContent(bM1, kf6List[0])));
  rec('s15_mobi_kf6_content', 'c1=' + esc(MobiFile.getContent(bM1, kf6List[1])));
  rec('s15_mobi_kf6_content', 'c2=' + esc(MobiFile.getContent(bM1, kf6List[2])));
  rec('s15_mobi_kf6_content', 'c3=' + esc(MobiFile.getContent(bM1, kf6List[3])));
  rec('s15_mobi_kf6_content', 'c4=' + esc(MobiFile.getContent(bM1, kf6List[4])));
  rec('s18_mobi_image', 'img=' + esc(STUB.textOfBytes(await MobiFile.getImage(bM1, 'recindex:00001'))));
  rec('s18_mobi_image', 'missing=' + esc(STUB.textOfBytes(await MobiFile.getImage(bM1, 'recindex:9'))));
}
{
  const m2 = 'file:///books/m2.azw3';
  const k0 = new STUB.KF8Section(0, 'a', null, [new STUB.Fragment(1)], true);
  const k1 = new STUB.KF8Section(1, 'b', null, [new STUB.Fragment(2)], true);
  const k2 = new STUB.KF8Section(2, 'c', null, [], false);
  const k3 = new STUB.KF8Section(3, 'd', null, [new STUB.Fragment(3)], true);
  k0.next = k1; k1.next = k2; k2.next = k3;
  const kf8 = new STUB.KF8Book();
  kf8.sections = [k0, k1, k2, k3];
  kf8.sectionIdMap = new Map();
  kf8.sectionTexts = new Map([
    ['a', '<title>K8T</title><p>Alpha</p>'],
    ['b', '<p>Mid</p>'],
    ['d', '<p>End</p>'],
  ]);
  kf8.textsByHref = new Map([['kindle:pos:fid:1:off:0|2:kindle:pos:fid:3:off:0', '<p>Head</p>']]);
  kf8.resources = new Map([['recindex:00001', enc('IMG-K8')]]);
  kf8.toc = [
    new STUB.TOC('第一章', 'kindle:pos:fid:1:off:0'),
    new STUB.TOC('卷二', 'kindle:pos:fid:3:off:0', [new STUB.TOC('第二章', 'kindle:pos:fid:3:off:0')]),
  ];
  kf8.metadata = new STUB.MobiMetadata();
  RS.pfdByBookUrl.set(m2, m2);
  RS.mobiBooks.set(m2, kf8);
  const bM2 = mkBook({ bookUrl: m2, name: '', originName: 'm2.azw3' });
  const kf8List = MobiFile.getChapterList(bM2);
  rec('s16_mobi_kf8_chapters', 'size=' + kf8List.length);
  for (let i = 0; i < kf8List.length; i++) {
    const ch = kf8List[i];
    rec('s16_mobi_kf8_chapters', 'ch' + i + '=' + ch.title + '|' + ch.url + '|vol=' + ch.isVolume + '|next=' + ch.getVariable('nextUrl'));
  }
  rec('s17_mobi_kf8_content', 'c0=' + esc(MobiFile.getContent(bM2, kf8List[0])));
  rec('s17_mobi_kf8_content', 'c1=' + esc(MobiFile.getContent(bM2, kf8List[1])));
  rec('s17_mobi_kf8_content', 'c2=' + esc(MobiFile.getContent(bM2, kf8List[2])));
  rec('s17_mobi_kf8_content', 'c3=' + esc(MobiFile.getContent(bM2, kf8List[3])));
}
{
  const m3 = 'file:///books/m3.mobi';
  const f3 = new STUB.KF6Book();
  f3.sections = [new STUB.KF6Section(0, '0', null, 1000)];
  f3.sectionTexts = new Map([['0', '<p>x</p>']]);
  f3.sectionIdMap = new Map();
  f3.metadata = new STUB.MobiMetadata('元数据书名', ['作者甲', '作者乙'], '简介文本');
  f3.cover = enc('WxH');
  RS.pfdByBookUrl.set(m3, m3);
  RS.mobiBooks.set(m3, f3);
  const bM3 = mkBook({ bookUrl: m3, name: '', originName: 'm3.mobi' });
  MobiFile.upBookInfo(bM3);
  await tick();
  rec('s19_mobi_book_info', 'name=' + bM3.name);
  rec('s19_mobi_book_info', 'author=' + bM3.author);
  rec('s19_mobi_book_info', 'intro=' + esc(bM3.intro));
  const cover: string | null = bM3.coverUrl;
  rec('s19_mobi_book_info', 'coverBase=' + (cover === null ? 'null' : cover.split('/').pop()));
  rec('s19_mobi_book_info', 'coverBytes=' + (cover === null ? 'null' : STUB.hexOf(RS.writtenFiles.get(cover))));

  const m4 = 'file:///books/m4.azw3';
  const f4 = new STUB.KF6Book();
  f4.sections = [new STUB.KF6Section(0, '0', null, 100)];
  f4.sectionTexts = new Map([['0', '<p>y</p>']]);
  f4.sectionIdMap = new Map();
  f4.metadata = new STUB.MobiMetadata('', [], '');
  RS.pfdByBookUrl.set(m4, m4);
  RS.mobiBooks.set(m4, f4);
  const bM4 = mkBook({ bookUrl: m4, name: '', originName: '我的书.azw3' });
  MobiFile.upBookInfo(bM4);
  await tick();
  rec('s19_mobi_book_info', 'fallbackName=' + bM4.name);
  rec('s19_mobi_book_info', 'fallbackIntro=' + esc(bM4.intro));

  const m5 = 'file:///books/m5.mobi';
  RS.pfdByBookUrl.set(m5, null);
  const bM5 = mkBook({ bookUrl: m5, name: '原名M5', originName: 'm5.mobi' });
  MobiFile.upBookInfo(bM5);
  rec('s20_mobi_unavailable', 'intro=' + esc(bM5.intro));
  rec('s20_mobi_unavailable', 'name=' + bM5.name);
}

// ---------- ImageProvider（端口注入，状态与 harness 的 stub 注册表同口径） ----------
const BASE = '/tmp/m3-localbook-case';
const IMAGE_BY_BOOK_SRC: Map<string, string> = new Map<string, string>();
const SAVE_CALLS: string[] = [];
const REFRESH_CALLS: string[] = [];
const REFRESH_RESULT: string[] = [];
const DECODE_RESULTS: Map<string, any> = new Map<string, any>();
const DECODE_CALLS: string[] = [];
const DECODED_DIM: Map<string, number[]> = new Map<string, number[]>();
const SVG_SIZES: Map<string, any> = new Map<string, any>();
const SVG_BITMAPS: Map<string, any> = new Map<string, any>();
const SVG_CREATE_CALLS: string[] = [];
const BUBBLE_SRCS: Set<string> = new Set<string>();
const BUBBLE_SIZES: Map<string, any> = new Map<string, any>();
const BUBBLE_RENDERED: string[] = [];
const BUBBLE_FAIL: { value: boolean } = { value: false };
const EPUB_IMAGES: Map<string, Uint8Array | null> = new Map<string, Uint8Array | null>();
const SETTINGS: { cacheSize: number; replaceDefault: boolean } = { cacheSize: 50, replaceDefault: false };
let errorBitmapInstance: any = null;

function imagePathOf(book: any, src: string): string {
  const key = book.bookUrl + '|' + src;
  if (IMAGE_BY_BOOK_SRC.has(key)) return IMAGE_BY_BOOK_SRC.get(key) as string;
  const base = book.bookUrl.substring(book.bookUrl.lastIndexOf('/') + 1);
  const path = '/books/' + base + '/' + src;
  IMAGE_BY_BOOK_SRC.set(key, path);
  return path;
}
function pathExists(p: string): boolean { return RS.writtenFiles.has(p) || RS.existingFiles.has(p); }
const bitmapPort = {
  decodeResourceErrorBitmap(): any { if (errorBitmapInstance === null) errorBitmapInstance = new Bitmap(16, 16); return errorBitmapInstance; },
  decodeFileBounds(path: string): any {
    const dims = DECODED_DIM.get(path);
    if (dims === undefined) return null;
    return new Size(dims[0], dims[1]);
  },
  decodeBitmap(path: string, width: number, height: number | null): any {
    DECODE_CALLS.push(path + '|' + width + '|' + (height === null ? -1 : height));
    const b = DECODE_RESULTS.get(path);
    return b === undefined ? null : b;
  },
  svgGetSize(path: string): any { return SVG_SIZES.get(path) ?? null; },
  svgCreateBitmap(path: string, width: number, height: number): any {
    SVG_CREATE_CALLS.push(path + '|' + width + '|' + height);
    return SVG_BITMAPS.get(path) ?? null;
  },
};
const bubblePort = {
  isBubbleSrc(src: string): boolean { return BUBBLE_SRCS.has(src); },
  getSize(src: string): any { return BUBBLE_SIZES.get(src) ?? new Size(0, 0); },
  cacheKey(src: string, width: number, height: number | null): string { return src + '#' + width + 'x' + (height === null ? 0 : height); },
  render(src: string, width: number, height: number | null): any {
    BUBBLE_RENDERED.push(src + '|' + width + '|' + (height === null ? -1 : height));
    if (BUBBLE_FAIL.value) throw new Error('bubble render failed');
    return new Bitmap(7, 9);
  },
};
const filePort = {
  getImagePath(book: any, src: string): string { return imagePathOf(book, src); },
  isImageExist(book: any, src: string): boolean { return pathExists(imagePathOf(book, src)); },
  async saveImage(_bookSource: any, book: any, src: string): Promise<void> { SAVE_CALLS.push(book.bookUrl + '|' + src); },
  async refreshImageCopies(_bookSource: any, book: any, src: string): Promise<string[]> {
    REFRESH_CALLS.push(book.bookUrl + '|' + src);
    return REFRESH_RESULT.slice();
  },
  async epubGetImage(book: any, src: string): Promise<Uint8Array | null> {
    return EPUB_IMAGES.has(book.bookUrl + '|' + src) ? (EPUB_IMAGES.get(book.bookUrl + '|' + src) as Uint8Array | null) : null;
  },
  exists(path: string): boolean { return pathExists(path); },
  isFile(path: string): boolean { return pathExists(path); },
  delete(path: string): void { RS.writtenFiles.delete(path); RS.existingFiles.delete(path); },
  writeBytes(path: string, bytes: Uint8Array): boolean { return STUB.FileUtils.writeBytes(path, bytes); },
  toastEmptyImageUrl(): void { RS.toasts.push(2001); },
  putDebug(message: string): void { RS.appLogs.push('debug:' + message); },
};
const settingsPort = {
  bitmapCacheSize(): number { return SETTINGS.cacheSize; },
  replaceEnableDefault(): boolean { return SETTINGS.replaceDefault; },
};
ImageProvider.install(bitmapPort, bubblePort, filePort, settingsPort);

const M = 1024 * 1024;
for (const v of [50, 1, 2047, 0, 2048, -1, 100]) {
  SETTINGS.cacheSize = v;
  rec('s21_cache_size', 'size(' + v + ')=' + ImageProvider.cacheSize);
}
SETTINGS.cacheSize = 50;

{
  const cache = ImageProvider.bitmapLruCache;
  rec('s22_lru', 'maxStart=' + cache.maxSize());
  ImageProvider.put('k40', new Bitmap(1, 1, 40 * M));
  rec('s22_lru', 'sizeAfter40=' + cache.size());
  rec('s22_lru', 'countAfter40=' + cache.count);
  ImageProvider.put('k20', new Bitmap(1, 1, 20 * M));
  rec('s22_lru', 'maxAfterGrow=' + cache.maxSize());
  rec('s22_lru', 'sizeAfter60=' + cache.size());
  rec('s22_lru', 'countAfter60=' + cache.count);
  rec('s22_lru', 'hitK40=' + (ImageProvider.get('k40') !== null));
  rec('s22_lru', 'removeK20=' + (ImageProvider.remove('k20') !== null));
  rec('s22_lru', 'sizeAfterRemove=' + cache.size());
  rec('s22_lru', 'countAfterRemove=' + cache.count);
  rec('s22_lru', 'missing=' + (ImageProvider.get('nope') === null));
  cache.evictAll();
  rec('s22_lru', 'sizeAfterEvictAll=' + cache.size());
}
{
  ImageProvider.put('k1', new Bitmap(1, 1, 1000));
  rec('s23_recycled', 'size1=' + ImageProvider.bitmapLruCache.size());
  ImageProvider.put('k2', new Bitmap(1, 1, 2000));
  rec('s23_recycled', 'size2=' + ImageProvider.bitmapLruCache.size());
  rec('s23_recycled', 'hitK1=' + (ImageProvider.get('k1') !== null));
  ImageProvider.put('k1', new Bitmap(1, 1, 500));
  rec('s23_recycled', 'sizeAfterReplace=' + ImageProvider.bitmapLruCache.size());
  rec('s23_recycled', 'removeK2=' + (ImageProvider.remove('k2') !== null));
  rec('s23_recycled', 'sizeAfterRemove=' + ImageProvider.bitmapLruCache.size());
  ImageProvider.put('kr', new Bitmap(1, 1, 4, true));
  rec('s23_recycled', 'recycledGet=' + (ImageProvider.get('kr') === null ? 'null' : 'hit'));
  rec('s23_recycled', 'recycledAfter=' + (ImageProvider.get('kr') === null ? 'null' : 'hit'));
}
{
  const bEpub = mkBook({ bookUrl: 'file:///books/b1.epub', name: 'b1', originName: 'b1.epub' });
  const p1Path = BASE + '/images/b1-p1.png';
  IMAGE_BY_BOOK_SRC.set(bEpub.bookUrl + '|p1', p1Path);
  EPUB_IMAGES.set(bEpub.bookUrl + '|p1', enc('EPUB-IMG'));
  const v1 = await ImageProvider.cacheImage(bEpub, 'p1', null);
  rec('s24_cache_image', 'epubPath=' + v1.split('/').pop());
  const w1 = RS.writtenFiles.get(v1);
  rec('s24_cache_image', 'epubWritten=' + STUB.textOfBytes(w1));
  const v2 = await ImageProvider.cacheImage(bEpub, 'p1', null);
  rec('s24_cache_image', 'epubSecondExists=' + (v2 === v1 && pathExists(v2)));
  rec('s24_cache_image', 'epubImageExist=' + filePort.isImageExist(bEpub, 'p1'));

  const bTxt = mkBook({ bookUrl: 'file:///books/t1.txt', name: 't1', originName: 't1.txt' });
  const p2Path = BASE + '/images/t1-p2.png';
  IMAGE_BY_BOOK_SRC.set(bTxt.bookUrl + '|p2', p2Path);
  const v = await ImageProvider.cacheImage(bTxt, 'p2', new STUB.BookSource('src1'));
  rec('s24_cache_image', 'textWritten=' + pathExists(v));
  rec('s24_cache_image', 'saveCalls=' + SAVE_CALLS.join(','));
}
{
  const bEpub = mkBook({ bookUrl: 'file:///books/b1.epub', name: 'b1', originName: 'b1.epub' });
  const p1Path = BASE + '/images/b1-p1.png';
  BUBBLE_SRCS.add('bub');
  ImageProvider.put('bub#1', new Bitmap(1, 1, 10));
  ImageProvider.put('bub#2', new Bitmap(1, 1, 10));
  ImageProvider.put('other', new Bitmap(1, 1, 10));
  const ok = await ImageProvider.refreshImage(bEpub, 'bub', null);
  rec('s25_refresh_image', 'bubbleRefresh=' + ok);
  const keys = ImageProvider.bitmapLruCache.snapshotKeys();
  rec('s25_refresh_image', 'bubbleKeysAfter=' + keys.filter((k: string) => k.startsWith('bub#')).length);
  rec('s25_refresh_image', 'otherKept=' + (keys.indexOf('other') >= 0));
}
{
  const bEpub = mkBook({ bookUrl: 'file:///books/b1.epub', name: 'b1', originName: 'b1.epub' });
  const p1Path = BASE + '/images/b1-p1.png';
  ImageProvider.put(p1Path, new Bitmap(1, 1, 10));
  const ok = await ImageProvider.refreshImage(bEpub, 'p1', null);
  rec('s25_refresh_image', 'epubRefresh=' + ok);
  rec('s25_refresh_image', 'epubAfterContent=' + STUB.textOfBytes(RS.writtenFiles.get(p1Path)));
}
{
  const bTxt = mkBook({ bookUrl: 'file:///books/t1.txt', name: 't1', originName: 't1.txt' });
  const r1 = BASE + '/images/r1.png';
  const r2 = BASE + '/images/r2.png';
  REFRESH_RESULT.push(r1, r2);
  ImageProvider.put(r1, new Bitmap(1, 1, 10));
  ImageProvider.put(r2, new Bitmap(1, 1, 10));
  const ok = await ImageProvider.refreshImage(bTxt, 'r', null);
  rec('s25_refresh_image', 'copiesRefresh=' + ok);
  rec('s25_refresh_image', 'copiesCalls=' + REFRESH_CALLS.join(','));
  const keys = ImageProvider.bitmapLruCache.snapshotKeys();
  rec('s25_refresh_image', 'copyKeysAfter=' + keys.filter((k: string) => k === r1 || k === r2).length);
  REFRESH_RESULT.length = 0;
}
{
  const bEpub = mkBook({ bookUrl: 'file:///books/b1.epub', name: 'b1', originName: 'b1.epub' });
  const s1Path = BASE + '/images/b1-size1.png';
  IMAGE_BY_BOOK_SRC.set(bEpub.bookUrl + '|size1', s1Path);
  DECODED_DIM.set(s1Path, [120, 80]);
  const size = await ImageProvider.getImageSize(bEpub, 'size1', null);
  rec('s26_get_image_size', 'bounds=' + size.width + 'x' + size.height);
  const s2Path = BASE + '/images/b1-size2.png';
  IMAGE_BY_BOOK_SRC.set(bEpub.bookUrl + '|size2', s2Path);
  SVG_SIZES.set(s2Path, new Size(64, 32));
  const svg = await ImageProvider.getImageSize(bEpub, 'size2', null);
  rec('s26_get_image_size', 'svg=' + svg.width + 'x' + svg.height);
  const s3Path = BASE + '/images/b1-size3.png';
  IMAGE_BY_BOOK_SRC.set(bEpub.bookUrl + '|size3', s3Path);
  RS.appLogs.length = 0;
  const bad = await ImageProvider.getImageSize(bEpub, 'size3', null);
  rec('s26_get_image_size', 'unsupported=' + bad.width + 'x' + bad.height);
  rec('s26_get_image_size', 'putDebug=' + (RS.appLogs.indexOf('debug:ImageProvider: size3 Unsupported image type') >= 0));
  BUBBLE_SRCS.add('bubs');
  BUBBLE_SIZES.set('bubs', new Size(5, 6));
  const bub = await ImageProvider.getImageSize(bEpub, 'bubs', null);
  rec('s26_get_image_size', 'bubble=' + bub.width + 'x' + bub.height);
}
const bEpub27 = mkBook({ bookUrl: 'file:///books/b1.epub', name: 'b1', originName: 'b1.epub' });
const bTxt27 = mkBook({ bookUrl: 'file:///books/t1.txt', name: 't1', originName: 't1.txt' });
{
  SETTINGS.replaceDefault = false;
  const bReplace = mkBook({ bookUrl: 'file:///books/rep.txt', originName: 'rep.txt', useReplaceRule: true });
  RS.toasts.length = 0;
  const img = ImageProvider.getImage(bReplace, '  ', 10, null);
  rec('s27_get_image', 'toastCount=' + RS.toasts.length);
  rec('s27_get_image', 'toastId=' + (RS.toasts.length > 0 ? RS.toasts[0] : -1));
  rec('s27_get_image', 'useReplaceAfter=' + bReplace.getUseReplaceRule(false));
  rec('s27_get_image', 'blankErrorSize=' + img.width + 'x' + img.height);
  rec('s27_get_image', 'blankSameAsError=' + ImageProvider.isErrorBitmap(img));
}
{
  BUBBLE_SRCS.add('bub1');
  BUBBLE_RENDERED.length = 0;
  const a = ImageProvider.getImage(bTxt27, 'bub1', 100, 50);
  const b = ImageProvider.getImage(bTxt27, 'bub1', 100, 50);
  rec('s27_get_image', 'bubble=' + a.width + 'x' + a.height + '/' + b.width + 'x' + b.height);
  rec('s27_get_image', 'bubbleRenderCalls=' + BUBBLE_RENDERED.length);
}
{
  const i1Path = BASE + '/images/b1-img1.png';
  IMAGE_BY_BOOK_SRC.set(bEpub27.bookUrl + '|img1', i1Path);
  RS.existingFiles.add(i1Path);
  DECODE_CALLS.length = 0;
  DECODE_RESULTS.set(i1Path, new Bitmap(120, 80));
  const a = ImageProvider.getImage(bEpub27, 'img1', 60, null);
  const b = ImageProvider.getImage(bEpub27, 'img1', 60, null);
  rec('s27_get_image', 'decoded=' + a.width + 'x' + a.height + '/' + b.width + 'x' + b.height);
  rec('s27_get_image', 'decodedCalls=' + DECODE_CALLS.length);
}
{
  const i2Path = BASE + '/images/b1-img2.png';
  IMAGE_BY_BOOK_SRC.set(bEpub27.bookUrl + '|img2', i2Path);
  RS.existingFiles.add(i2Path);
  DECODE_CALLS.length = 0;
  DECODE_RESULTS.set(i2Path, null);
  SVG_BITMAPS.set(i2Path, null);
  const a = ImageProvider.getImage(bEpub27, 'img2', 60, null);
  const b = ImageProvider.getImage(bEpub27, 'img2', 60, null);
  rec('s27_get_image', 'failSame=' + (ImageProvider.isErrorBitmap(a) && ImageProvider.isErrorBitmap(b)));
  rec('s27_get_image', 'failDecodeCalls=' + DECODE_CALLS.length);
  const cached = ImageProvider.bitmapLruCache.get(i2Path);
  rec('s27_get_image', 'cachedError=' + (cached !== null && ImageProvider.isErrorBitmap(cached)));
}
{
  const i3Path = BASE + '/images/b1-img3.png';
  IMAGE_BY_BOOK_SRC.set(bEpub27.bookUrl + '|img3', i3Path);
  RS.existingFiles.add(i3Path);
  DECODE_RESULTS.set(i3Path, null);
  SVG_BITMAPS.set(i3Path, new Bitmap(30, 40));
  const a = ImageProvider.getImage(bEpub27, 'img3', 60, null);
  rec('s27_get_image', 'svgFallback=' + a.width + 'x' + a.height);
}
{
  BUBBLE_SRCS.add('bubf');
  BUBBLE_FAIL.value = true;
  const a = ImageProvider.getImage(bTxt27, 'bubf', 10, null);
  BUBBLE_FAIL.value = false;
  rec('s27_get_image', 'bubbleFailSame=' + ImageProvider.isErrorBitmap(a));
  const eb = ImageProvider.getImage(bTxt27, 'no-such-src', 1, null);
  rec('s27_get_image', 'isError=' + ImageProvider.isErrorBitmap(eb) + '/' + ImageProvider.isErrorBitmap(new Bitmap(1, 1)));
}
{
  await ImageProvider.clear();
  rec('s28_clear', 'sizeAfterClear=' + ImageProvider.bitmapLruCache.size());
}

const target = join(CASE_DIR, '../../out/case/model-m3-localbook/actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios) + '\n');
process.stdout.write(JSON.stringify(scenarios) + '\n');
