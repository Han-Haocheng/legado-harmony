// cases/model-m3-localbook/src/replay-stubs.ts
// 重放侧边界替身（Node 跑产品 .ets 复制出的 .ts）：与 harness/Main.kt 的 Kotlin stub 同口径。
// 可证：产品 5 文件的算法面（分章/正文/缓存/封面/LRU）；失效：平台 API（Android/PDFKit/ImageKit/Koin）真实行为。
import { createHash } from 'node:crypto';

const enc = (s: string): Uint8Array => new TextEncoder().encode(s);
const dec = (b: Uint8Array): string => new TextDecoder().decode(b);

export function md5Hex16(text: string): string {
  return createHash('md5').update(text, 'utf8').digest('hex').substring(8, 24);
}

export const RS: any = {
  coverDir: '/tmp/m3-localbook/covers',
  streams: new Map<string, string>(),
  readErrors: new Set<string>(),
  pfdByBookUrl: new Map<string, string | null>(),
  writtenFiles: new Map<string, Uint8Array>(),
  existingFiles: new Set<string>(),
  failWrites: new Set<string>(),
  logs: [] as string[],
  pdfPageCounts: new Map<string, number>(),
  pdfPageBytes: new Map<string, string>(),
  pdfPageCalls: [] as string[],
  mobiBooks: new Map<string, any>(),
  mobiDecoder: null as any,
  pdfGetImage: new Map<string, Uint8Array | null>(),
  mobiGetImage: new Map<string, Uint8Array | null>(),
  epubImages: new Map<string, Uint8Array | null>(),
  decodeByteArrayResult: null as any,
  pdfResourceBitmaps: new Map<number, any>(),
  errorBitmapFactory: null as any,
  appLogs: [] as string[],
  toasts: [] as number[],
};

export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  kind: string | null = null;
  originName: string = '';
  coverUrl: string | null = null;
  intro: string | null = null;
  type: number = 0;
  origin: string = '';
  useReplaceRule: boolean | null = null;
  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    return this.useReplaceRule === null ? defaultReplaceEnabled : this.useReplaceRule;
  }
  setUseReplaceRule(v: boolean): void { this.useReplaceRule = v; }
  static isEpub(book: Book): boolean { return book.originName.toLowerCase().endsWith('.epub'); }
  static isPdf(book: Book): boolean { return book.originName.toLowerCase().endsWith('.pdf'); }
  static isMobi(book: Book): boolean {
    const n = book.originName.toLowerCase();
    return n.endsWith('.mobi') || n.endsWith('.azw3') || n.endsWith('.azw');
  }
}

export class BookChapter {
  index: number = 0;
  bookUrl: string = '';
  title: string = '';
  url: string = '';
  isVolume: boolean = false;
  private variableMap: Map<string, string> = new Map<string, string>();
  variable: string | null = null;
  putVariable(key: string, value: string | null): boolean {
    const existed = this.variableMap.has(key);
    if (value === null) this.variableMap.delete(key); else this.variableMap.set(key, value);
    const parts: string[] = [];
    for (const [k, v] of this.variableMap) parts.push(k + '=' + v);
    this.variable = parts.join(',');
    return existed;
  }
  getVariable(key: string): string { return this.variableMap.get(key) ?? ''; }
}

export class BookSource {
  bookUrl: string = '';
  constructor(bookUrl: string = '') { this.bookUrl = bookUrl; }
}

export class LocalBook {
  static cacheRoot: string = '';
  static setCacheRoot(dir: string): void { LocalBook.cacheRoot = dir; }
  static getBookInputStream(book: Book): number[] {
    if (RS.readErrors.has(book.bookUrl)) throw new Error(book.bookUrl + ' 文件不存在');
    const text: string = RS.streams.get(book.bookUrl) ?? '';
    const bytes = enc(text);
    const out: number[] = [];
    for (let i = 0; i < bytes.length; i++) out.push(bytes[i]);
    return out;
  }
  static getBookPFD(book: Book): string | null {
    if (RS.pfdByBookUrl.has(book.bookUrl)) return RS.pfdByBookUrl.get(book.bookUrl) ?? null;
    return null;
  }
  static getCoverPath(book: Book): string {
    if (LocalBook.cacheRoot.length > 0) return LocalBook.cacheRoot + '/covers/' + md5Hex16(book.bookUrl) + '.jpg';
    return RS.coverDir + '/' + md5Hex16(book.bookUrl) + '.jpg';
  }
}

export const fileIo = {
  OpenMode: { READ_ONLY: 0 },
  accessSync(p: string): boolean { return RS.writtenFiles.has(p) || RS.existingFiles.has(p); },
};

export class FileUtils {
  static writeBytes(filepath: string, data: Uint8Array): boolean {
    if (RS.failWrites.has(filepath)) return false;
    RS.writtenFiles.set(filepath, new Uint8Array(data));
    return true;
  }
  static exist(p: string): boolean { return RS.writtenFiles.has(p) || RS.existingFiles.has(p); }
}

export class Logger {
  static info(m: string): void { RS.logs.push('I|' + m); }
  static warn(m: string): void { RS.logs.push('W|' + m); }
  static error(m: string): void { RS.logs.push('E|' + m); }
}

export function pathOf(uri: string): string {
  return uri.indexOf('file://') === 0 ? uri.substring(7) : uri;
}

// ---- me.ag2s.umdlib 替身（夹具文本格式与 harness 的 UmdReader 桩同口径）----
export class UmdError extends Error {
  javaName: string;
  constructor(javaName: string, message: string) { super(message); this.javaName = javaName; }
}
export class UmdHeader {
  title: string | null = null; author: string | null = null; bookType: string | null = null;
  getTitle(): string | null { return this.title; }
  getAuthor(): string | null { return this.author; }
  getBookType(): string | null { return this.bookType; }
}
export class UmdChapters {
  titles: string[] = [];
  contents: string[] = [];
  getTitles(): number[][] { return this.titles.map((): number[] => []); }
  getTitle(index: number): string { return this.titles[index]; }
  getContentString(index: number): string { return this.contents[index]; }
}
export class UmdCover {
  private data: number[] | null = null;
  constructor(data: number[] | null = null) { this.data = data; }
  getCoverData(): number[] | null { return this.data; }
}
export class UmdBook {
  header: UmdHeader = new UmdHeader();
  chapters: UmdChapters = new UmdChapters();
  cover: UmdCover = new UmdCover();
  getHeader(): UmdHeader { return this.header; }
  getChapters(): UmdChapters { return this.chapters; }
  getCover(): UmdCover { return this.cover; }
}
export class UmdZlibInflater {
  inflate(c: number[]): number[] { return c; }
}
export class UmdReader {
  constructor(_inflater: any) {}
  read(input: number[]): UmdBook {
    const bytes = new Uint8Array(input.length);
    for (let i = 0; i < input.length; i++) bytes[i] = input[i] & 0xff;
    const text = dec(bytes);
    const lines = text.split('\n');
    if (lines.length === 0 || lines[0] !== 'UMD1') throw new UmdError('IOException', 'Wrong header');
    const book = new UmdBook();
    for (let i = 1; i < lines.length; i++) {
      const line = lines[i];
      if (line.length === 0) continue;
      const parts = line.split('|');
      if (parts[0] === 'TITLE') book.header.title = parts[1] ?? '';
      else if (parts[0] === 'AUTHOR') book.header.author = parts[1] ?? '';
      else if (parts[0] === 'KIND') book.header.bookType = parts[1] ?? '';
      else if (parts[0] === 'COVER') {
        const hex = parts[1] ?? '-';
        if (hex !== '-' && hex !== 'absent') {
          const data: number[] = [];
          for (let j = 0; j + 1 < hex.length; j += 2) data.push(parseInt(hex.substring(j, j + 2), 16));
          book.cover = new UmdCover(data);
        }
      } else if (parts[0] === 'CH') {
        book.chapters.titles.push(parts[1] ?? '');
        book.chapters.contents.push(parts[2] ?? '');
      }
    }
    return book;
  }
}

// ---- PdfPageCount 替身（pageCount 注册表 + 页字节注册表）----
export class PdfPageCount {
  static pageCountFromPath(path: string): number {
    return RS.pdfPageCounts.has(path) ? (RS.pdfPageCounts.get(path) as number) : -1;
  }
  static async pageBytesFromPath(path: string, index: number): Promise<ArrayBuffer | null> {
    RS.pdfPageCalls.push(path + '#' + index);
    let text: string | undefined = RS.pdfPageBytes.get(path + '#' + index);
    if (text === undefined) text = RS.pdfPageBytes.get(path);
    if (text === undefined) return null;
    const b = enc(text);
    return b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength);
  }
}

// ---- HtmlFormatter / LocalBookSemanticHtml 替身 ----
export function format(html: string | null): string { return html ?? ''; }
export function kotlinIsBlank(s: string): boolean { return s.trim().length === 0; }
export function plainText(html: string, decodeEntities: boolean = true): string {
  let text = html.replace(/<[^>]+>/g, '');
  text = text.replace(/\s+/g, ' ').trim();
  if (decodeEntities) {
    text = text.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&')
      .replace(/&quot;/g, '"').replace(/&#39;/g, "'");
  }
  return text;
}
const ALLOWED_IMG: string[] = ['src', 'alt', 'width', 'height', 'class', 'style'];
export function sanitizeImage(img: AnyNode, preserveAppearance: boolean = true): void {
  if (!preserveAppearance) {
    if (Object.keys(img.attribs).length > 1) {
      const src = attrOf(img, 'src');
      const cleared: Record<string, string> = {};
      cleared['src'] = src;
      img.attribs = cleared;
    }
    return;
  }
  const kept: string[][] = [];
  for (let i = 0; i < ALLOWED_IMG.length; i++) {
    const key = ALLOWED_IMG[i];
    const value = attrOf(img, key);
    if (value.length > 0) kept.push([key, value]);
  }
  const src = attrOf(img, 'src');
  const cleaned: Record<string, string> = {};
  if (src.length > 0) cleaned['src'] = src;
  for (const pair of kept) if (pair[0] !== 'src') cleaned[pair[0]] = pair[1];
  img.attribs = cleaned;
}

// ---- 极简 DOM（与 Kotlin 桩语义一致）----
export class AnyNode {
  type: string = 'tag';
  tag: string = '';
  attribs: Record<string, string> = {};
  children: any[] = [];
  parent: AnyNode | null = null;
  text: string = '';
}
export class DocumentNode extends AnyNode {}

function makeNode(tag: string): AnyNode {
  const n = new AnyNode();
  n.type = 'tag';
  n.tag = tag;
  return n;
}
function escapeText(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}
function escapeAttr(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}
const VOID_TAGS = new Set<string>(['img', 'br', 'hr', 'meta', 'link', 'input']);

export function attrOf(node: AnyNode, key: string): string {
  const v = node.attribs[key];
  return v === undefined ? '' : v;
}

function outerHtmlNode(node: AnyNode): string {
  let inner = '';
  for (const child of node.children) {
    if (typeof child === 'string') inner += escapeText(child);
    else inner += outerHtmlNode(child);
  }
  if (node.type === 'document') return inner;
  let sb = '<' + node.tag;
  for (const k of Object.keys(node.attribs)) sb += ' ' + k + '="' + escapeAttr(node.attribs[k]) + '"';
  if (VOID_TAGS.has(node.tag)) return sb + '>';
  return sb + '>' + inner + '</' + node.tag + '>';
}

export function outerHtmlOf(node: AnyNode | null, _override: any = null): string {
  if (node === null) return '';
  return outerHtmlNode(node);
}

function collectText(el: AnyNode, out: string[]): void {
  for (const child of el.children) {
    if (typeof child === 'string') out.push(child);
    else { collectText(child, out); out.push(' '); }
  }
}
export function textOf(root: AnyNode | null): string {
  if (root === null) return '';
  const out: string[] = [];
  collectText(root, out);
  return out.join('').replace(/\s+/g, ' ').trim();
}

export function parseHtml(html: string): DocumentNode {
  const doc = new DocumentNode();
  doc.type = 'document';
  const stack: AnyNode[] = [doc];
  const appendText = (el: AnyNode, text: string): void => {
    if (text.length === 0) return;
    const last = el.children.length > 0 ? el.children[el.children.length - 1] : undefined;
    if (typeof last === 'string') el.children[el.children.length - 1] = last + text;
    else el.children.push(text);
  };
  let i = 0;
  while (i < html.length) {
    const lt = html.indexOf('<', i);
    if (lt < 0) { appendText(stack[stack.length - 1], html.substring(i)); break; }
    if (lt > i) appendText(stack[stack.length - 1], html.substring(i, lt));
    if (html.startsWith('<!--', lt)) {
      const end = html.indexOf('-->', lt + 4);
      i = end < 0 ? html.length : end + 3;
      continue;
    }
    const gt = html.indexOf('>', lt);
    if (gt < 0) { appendText(stack[stack.length - 1], html.substring(lt)); break; }
    const raw = html.substring(lt + 1, gt).trim();
    i = gt + 1;
    if (raw.startsWith('/')) {
      const name = raw.substring(1).trim().toLowerCase();
      let hit = -1;
      for (let idx = stack.length - 1; idx >= 0; idx--) {
        if (idx > 0 && stack[idx].tag === name) { hit = idx; break; }
      }
      if (hit > 0) { while (stack.length > hit) stack.pop(); }
      continue;
    }
    const selfClose = raw.endsWith('/');
    const body = selfClose ? raw.substring(0, raw.length - 1).trim() : raw;
    let ne = 0;
    while (ne < body.length && !/\s/.test(body.charAt(ne))) ne++;
    const name = body.substring(0, ne).toLowerCase();
    if (name.length === 0) continue;
    const el = makeNode(name);
    let j = ne;
    while (j < body.length) {
      while (j < body.length && /\s/.test(body.charAt(j))) j++;
      if (j >= body.length) break;
      const start = j;
      while (j < body.length && !/\s/.test(body.charAt(j)) && body.charAt(j) !== '=') j++;
      const attrName = body.substring(start, j).toLowerCase();
      let value = '';
      while (j < body.length && /\s/.test(body.charAt(j))) j++;
      if (j < body.length && body.charAt(j) === '=') {
        j++;
        while (j < body.length && /\s/.test(body.charAt(j))) j++;
        if (j < body.length && (body.charAt(j) === '"' || body.charAt(j) === "'")) {
          const q = body.charAt(j); j++;
          const vs = j;
          while (j < body.length && body.charAt(j) !== q) j++;
          value = body.substring(vs, j);
          if (j < body.length) j++;
        } else {
          const vs = j;
          while (j < body.length && !/\s/.test(body.charAt(j))) j++;
          value = body.substring(vs, j);
        }
      }
      if (attrName.length > 0) el.attribs[attrName] = value;
    }
    const parent = stack[stack.length - 1];
    el.parent = parent;
    parent.children.push(el);
    if (!selfClose && !VOID_TAGS.has(name)) stack.push(el);
  }
  return doc;
}

function matchAttr(el: AnyNode, expr: string): boolean {
  const star = expr.indexOf('*=');
  if (star >= 0) {
    const name = expr.substring(0, star).toLowerCase();
    const value = expr.substring(star + 2).toLowerCase();
    const actual = el.attribs[name];
    if (actual === undefined) return false;
    return actual.toLowerCase().indexOf(value) >= 0;
  }
  return Object.prototype.hasOwnProperty.call(el.attribs, expr.toLowerCase());
}
function matchesSelector(el: AnyNode, selector: string): boolean {
  if (el.type === 'document') return false;
  if (selector.startsWith('[')) {
    if (!selector.endsWith(']')) return false;
    return matchAttr(el, selector.substring(1, selector.length - 1));
  }
  const lb = selector.indexOf('[');
  const tag = lb < 0 ? selector.toLowerCase() : selector.substring(0, lb).toLowerCase();
  if (el.tag !== tag) return false;
  if (lb < 0) return true;
  return matchAttr(el, selector.substring(lb + 1, selector.length - 1));
}
function selectInto(root: AnyNode, selector: string, out: AnyNode[]): void {
  if (matchesSelector(root, selector)) out.push(root);
  for (const child of root.children) if (typeof child !== 'string') selectInto(child, selector, out);
}
export function selectInDocument(doc: DocumentNode, selector: string): AnyNode[] {
  const out: AnyNode[] = [];
  selectInto(doc, selector, out);
  return out;
}

// ---- lib/mobi 替身（与 harness 的 Kotlin stub 同口径）----
export class TOC {
  label: string; href: string; subitems: TOC[] | null;
  constructor(label: string, href: string, subitems: TOC[] | null = null) {
    this.label = label; this.href = href; this.subitems = subitems;
  }
}
export class MobiMetadata {
  title: string; author: string[]; description: string;
  constructor(title: string = '', author: string[] = [], description: string = '') {
    this.title = title; this.author = author; this.description = description;
  }
}
export class MobiBook {
  toc: TOC[] | null = null;
  cover: Uint8Array | null = null;
  metadata: MobiMetadata = new MobiMetadata();
  getCover(): Uint8Array | null { return this.cover; }
}
export class KF6Section {
  index: number; href: string; next: KF6Section | null; end: number;
  constructor(index: number, href: string, next: KF6Section | null = null, end: number = 0) {
    this.index = index; this.href = href; this.next = next; this.end = end;
  }
}
export class KF6Book extends MobiBook {
  sections: KF6Section[] = [];
  sectionIdMap: Map<number, TOC[]> = new Map<number, TOC[]>();
  sectionTexts: Map<string, string> = new Map<string, string>();
  resources: Map<string, Uint8Array> = new Map<string, Uint8Array>();
  getSectionText(section: KF6Section): string { return this.sectionTexts.get(section.href) ?? ''; }
  getSectionByHref(href: string): KF6Section | null {
    const idx = href.indexOf('filepos:');
    if (idx < 0) return null;
    const raw = href.substring(idx + 8);
    if (!/^[+-]?\d+$/.test(raw)) return null;
    const pos = Number(raw);
    for (let i = 0; i < this.sections.length; i++) if (this.sections[i].end > pos) return this.sections[i];
    return null;
  }
  getResourceByHref(href: string): Uint8Array | null { return this.resources.get(href) ?? null; }
}
export class Fragment {
  index: number;
  constructor(index: number) { this.index = index; }
}
export class KF8Pos {
  fid: number; offset: number;
  constructor(fid: number, offset: number) { this.fid = fid; this.offset = offset; }
}
export class KF8Section {
  index: number; href: string; next: KF8Section | null; frags: Fragment[]; linear: boolean;
  constructor(index: number, href: string, next: KF8Section | null = null, frags: Fragment[] = [], linear: boolean = true) {
    this.index = index; this.href = href; this.next = next; this.frags = frags; this.linear = linear;
  }
}
export class KF8Book extends MobiBook {
  sections: KF8Section[] = [];
  sectionIdMap: Map<number, TOC[]> = new Map<number, TOC[]>();
  sectionTexts: Map<string, string> = new Map<string, string>();
  textsByHref: Map<string, string> = new Map<string, string>();
  flowTexts: Map<string, string> = new Map<string, string>();
  resources: Map<string, Uint8Array> = new Map<string, Uint8Array>();
  getSectionText(section: KF8Section): string { return this.sectionTexts.get(section.href) ?? ''; }
  parsePosURI(href: string): KF8Pos | null {
    const m = /kindle:pos:fid:(\w+):off:(\w+)/.exec(href);
    if (m === null) return null;
    return new KF8Pos(parseInt(m[1], 32), parseInt(m[2], 32));
  }
  getIndexByHref(href: string): number {
    const pos = this.parsePosURI(href);
    if (pos === null) return -1;
    for (let i = 0; i < this.sections.length; i++) {
      for (const frag of this.sections[i].frags) if (frag.index === pos.fid) return i;
    }
    return -1;
  }
  getSectionByHref(href: string): KF8Section | null {
    const index = this.getIndexByHref(href);
    if (index < 0 || index >= this.sections.length) return null;
    return this.sections[index];
  }
  getTextByHref(href: string, nextHref: string): string {
    return this.textsByHref.get(href + '|' + nextHref) ?? '';
  }
  getResourceByHref(href: string): Uint8Array | null { return this.resources.get(href) ?? null; }
}
export class MobiReader {
  readMobi(pfd: string): MobiBook | null { return RS.mobiBooks.get(pfd) ?? null; }
}

// ---- ImageProvider 的局部依赖替身 ----
export class PdfFile {
  static async getImage(book: Book, src: string): Promise<Uint8Array | null> {
    return RS.pdfGetImage.get(book.bookUrl + '|' + src) ?? null;
  }
}
export class MobiFile {
  static async getImage(book: Book, src: string): Promise<Uint8Array | null> {
    return RS.mobiGetImage.get(book.bookUrl + '|' + src) ?? null;
  }
}

// ---- ImageKit / CoreFileKit @kit 替身 ----
export const image = {
  createImageSource(_buffer: ArrayBuffer): any {
    return { async createPixelMap(): Promise<any> { return {}; } };
  },
  createImagePacker(): any {
    return {
      async packToData(_pm: any, opt: any): Promise<ArrayBuffer> {
        const fmt = opt.format === 'image/jpeg' ? 'JPEG' : String(opt.format);
        const b = enc('IMG|8x8|' + fmt + '|' + opt.quality);
        return b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength);
      },
    };
  },
};

export function hexOf(bytes: Uint8Array | null | undefined): string {
  if (bytes === null || bytes === undefined) return 'null';
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    const h = bytes[i].toString(16);
    out += h.length < 2 ? '0' + h : h;
  }
  return out;
}
export function textOfBytes(bytes: Uint8Array | null | undefined): string {
  if (bytes === null || bytes === undefined) return 'null';
  return dec(bytes);
}
