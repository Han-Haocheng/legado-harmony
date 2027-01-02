import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookExportSettings } from '../../help/config/settings/BookExportSettings';
import { BookParser } from '../BookParser';
import { BookChapterDao } from '../../data/dao/BookChapterDao';
import { createContentProcessor } from '../BookContentAdapter';
import { BookContent, ContentProcessor } from '../../help/book/ContentProcessor';
import { format as formatIntroHtml } from '../../utils/HtmlFormatter';
import { getAbsoluteURL } from '../../utils/NetworkUtils';
import { md5Encode16 } from '../../utils/MD5Utils';
import { cnCompare, normalizeFileName } from '../../utils/StringExtensions';
import { FileUtils } from '../../utils/FileUtils';
import { Logger } from '../../utils/AppLog';
import {
  ContentSource,
  ExportBookContentPort,
  ExportBookCoverPort,
  ExportBookDataPort,
  ExportBookFilePort,
  ExportBookNotificationBuilder,
  ExportBookNotificationSpec,
  ExportBookPendingIntent,
  ExportBookPorts,
  ExportBookService,
  ExportBookServiceHost,
  ExportBookSettingsPort,
  ExportContentProcessorPort,
  ExportEpubBook,
  ExportEpubMetadata,
  ExportEpubPort,
  ExportEpubResource,
  ExportEpubSection,
  ExportFileDoc,
  ExportImageFileRef,
  ExportOutputStream,
  ExportTextWriter,
  ExportTranslationCachePort,
  ExportWebDavPort,
  getExportFileName,
} from '../ExportBookService';

/**
 * 旧导出服务薄适配（issue #155 公开 API 保留，内部委托 canonical service/ExportBookService.ets）。
 * 迁移债：外部端口实现（内存文件树、epub 写出器、内容/处理适配）暂留本文件，待接线卡改引正式端口
 * 后删除本文件；登记见 docs/facts/no-dup-migration.md 与 docs/known-deviations.md。
 */
export class BookExportPlan {
  format: string = 'txt';
  fileName: string = '';
  suffix: string = '.txt';
}

class AdapterMemoryRoot {
  readonly nodes: Map<string, Uint8Array> = new Map<string, Uint8Array>();
}

class AdapterTextWriter implements ExportTextWriter {
  private readonly root: AdapterMemoryRoot;
  private readonly path: string;

  constructor(root: AdapterMemoryRoot, path: string) {
    this.root = root;
    this.path = path;
  }

  write(text: string): void {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const chunk: Uint8Array = encoder.encodeInto(text);
    this.append(chunk);
  }

  close(): void {
  }

  private append(chunk: Uint8Array): void {
    const old: Uint8Array = this.root.nodes.get(this.path) ?? new Uint8Array(0);
    const next: Uint8Array = new Uint8Array(old.length + chunk.length);
    next.set(old, 0);
    next.set(chunk, old.length);
    this.root.nodes.set(this.path, next);
  }
}

class AdapterMemoryStream implements ExportOutputStream {
  private readonly root: AdapterMemoryRoot;
  private readonly path: string;

  constructor(root: AdapterMemoryRoot, path: string) {
    this.root = root;
    this.path = path;
  }

  bufferedWriter(charset: string): ExportTextWriter {
    return new AdapterTextWriter(this.root, this.path);
  }

  writeBytes(bytes: Uint8Array): void {
    this.root.nodes.set(this.path, bytes);
  }

  close(): void {
  }
}

class AdapterMemoryDoc implements ExportFileDoc {
  readonly name: string;
  readonly isDir: boolean;
  readonly uri: string;
  private readonly root: AdapterMemoryRoot;
  private readonly path: string;

  constructor(root: AdapterMemoryRoot, path: string) {
    this.root = root;
    this.path = path;
    this.name = path.substring(path.lastIndexOf('/') + 1);
    this.isDir = false;
    this.uri = path;
  }

  find(name: string): ExportFileDoc | null {
    const target: string = this.path + '/' + name;
    return this.root.nodes.has(target) ? new AdapterMemoryDoc(this.root, target) : null;
  }

  delete(): void {
    this.root.nodes.delete(this.path);
  }

  createFileIfNotExist(name: string, subDirs: string[] | null): ExportFileDoc {
    let target: string = this.path;
    if (subDirs !== null) {
      for (const sub of subDirs) {
        target = target + '/' + sub;
      }
    }
    target = target + '/' + name;
    if (!this.root.nodes.has(target)) {
      this.root.nodes.set(target, new Uint8Array(0));
    }
    return new AdapterMemoryDoc(this.root, target);
  }

  openOutputStream(): ExportOutputStream {
    return new AdapterMemoryStream(this.root, this.path);
  }

  writeFile(source: ExportImageFileRef): void {
    this.root.nodes.set(this.path, source.bytes());
  }

  readText(): string {
    return '';
  }

  readBytes(): Uint8Array {
    return new Uint8Array(0);
  }

  list(): ExportFileDoc[] | null {
    return null;
  }
}

class AdapterFilePort implements ExportBookFilePort {
  readonly root: AdapterMemoryRoot = new AdapterMemoryRoot();

  fromDir(path: string): ExportFileDoc {
    return new AdapterMemoryDoc(this.root, path);
  }

  firstFileBytes(): Uint8Array {
    let found: Uint8Array | null = null;
    this.root.nodes.forEach((value: Uint8Array, key: string): void => {
      if (found === null) {
        found = value;
      }
    });
    return found ?? new Uint8Array(0);
  }
}

class AdapterImageRef implements ExportImageFileRef {
  readonly path: string = '';
  readonly parentDir: string = '';

  exists(): boolean {
    return false;
  }

  bytes(): Uint8Array {
    return new Uint8Array(0);
  }
}

class AdapterProcessorPort implements ExportContentProcessorPort {
  private readonly rules: ReplaceRule[];
  private readonly settings: BookExportSettings;

  constructor(rules: ReplaceRule[], settings: BookExportSettings) {
    this.rules = rules;
    this.settings = settings;
  }

  getContent(book: Book, chapter: BookChapter, content: string, includeTitle: boolean,
    useReplace: boolean, chineseConvert: boolean, reSegment: boolean): string {
    const processor: ContentProcessor = createContentProcessor(book, chapter, this.rules);
    const result: BookContent = processor.getContent(content, includeTitle, this.settings.exportUseReplace, false, false);
    return result.contents.join('\n');
  }

  getTitleReplaceRules(): ReplaceRule[] {
    return [];
  }
}

class AdapterContentPort implements ExportBookContentPort {
  private readonly parserOf: (book: Book) => BookParser;
  private readonly rules: ReplaceRule[];
  private readonly settings: BookExportSettings;

  constructor(parserOf: (book: Book) => BookParser, rules: ReplaceRule[], settings: BookExportSettings) {
    this.parserOf = parserOf;
    this.rules = rules;
    this.settings = settings;
  }

  async bookGetContent(book: Book, chapter: BookChapter): Promise<string | null> {
    if (chapter.isVolume) {
      return '';
    }
    return await this.parserOf(book).loadChapterContent(book, chapter);
  }

  createContentProcessor(bookName: string, bookOrigin: string): ExportContentProcessorPort {
    return new AdapterProcessorPort(this.rules, this.settings);
  }

  toPlainText(content: string): string {
    return content;
  }

  htmlFormat(html: string | null): string {
    return formatIntroHtml(html);
  }

  getAbsoluteUrl(baseUrl: string | null, relativePath: string): string {
    return getAbsoluteURL(baseUrl, relativePath);
  }

  getImage(book: Book, chapter: BookChapter, src: string): ExportImageFileRef {
    return new AdapterImageRef();
  }

  getImageSuffix(src: string): string {
    const clean: string = src.split('?')[0];
    const slash: number = clean.lastIndexOf('/');
    const name: string = slash >= 0 ? clean.substring(slash + 1) : clean;
    const dot: number = name.lastIndexOf('.');
    const suffix: string = dot >= 0 && dot < name.length - 1 ? name.substring(dot + 1) : '';
    return suffix.length === 0 ? 'jpg' : suffix;
  }

  md5Encode16(text: string): string {
    return md5Encode16(text);
  }

  evalEpisodeExportFileName(book: Book, epubIndex: number, jsStr: string): string {
    throw new Error('集号文件名 JS 规则未接入：' + jsStr);
  }

  normalizeFileName(name: string): string {
    return normalizeFileName(name);
  }

  cnCompare(a: string, b: string): number {
    return cnCompare(a, b);
  }

  nameExcludeExtension(path: string): string {
    return FileUtils.getNameExcludeExtension(path);
  }
}

class AdapterDataPort implements ExportBookDataPort {
  private readonly chapters: BookChapterDao;

  constructor(chapters: BookChapterDao) {
    this.chapters = chapters;
  }

  async getBook(bookUrl: string): Promise<Book | null> {
    return null;
  }

  async getChapterList(bookUrl: string): Promise<BookChapter[]> {
    return await this.chapters.getChapterList(bookUrl);
  }

  async getChapterCount(bookUrl: string): Promise<number> {
    return 0;
  }

  async delByBook(bookUrl: string): Promise<void> {
  }

  async insertChapters(chapters: BookChapter[]): Promise<void> {
  }

  async updateBook(book: Book): Promise<void> {
  }

  async localBookGetChapterList(book: Book): Promise<BookChapter[]> {
    return [];
  }

  onChapterListUpdated(book: Book): void {
  }
}

class AdapterSettingsPort implements ExportBookSettingsPort {
  private readonly settings: BookExportSettings;

  constructor(settings: BookExportSettings) {
    this.settings = settings;
  }

  bookExportSettings(): BookExportSettings {
    return this.settings;
  }

  targetLanguage(): string {
    return 'zh';
  }

  replaceEnableDefault(): boolean {
    return true;
  }

  chineseConverterType(): number {
    return 0;
  }
}

class AdapterTranslationCachePort implements ExportTranslationCachePort {
  getCacheFileExists(book: Book, chapter: BookChapter, targetLanguage: string): boolean {
    return false;
  }

  async readTranslation(book: Book, chapter: BookChapter, targetLanguage: string): Promise<string | null> {
    return null;
  }
}

class AdapterCoverPort implements ExportBookCoverPort {
  getCoverFile(book: Book): string {
    return '';
  }
}

class AdapterWebDavPort implements ExportWebDavPort {
  async exportWebDav(uri: string, fileName: string): Promise<void> {
  }
}

class AdapterNotificationBuilder implements ExportBookNotificationBuilder {
  setSmallIcon(icon: string): ExportBookNotificationBuilder {
    return this;
  }

  setSubText(text: string): ExportBookNotificationBuilder {
    return this;
  }

  setVisibility(visibility: number): ExportBookNotificationBuilder {
    return this;
  }

  setGroup(group: string): ExportBookNotificationBuilder {
    return this;
  }

  setGroupSummary(summary: boolean): ExportBookNotificationBuilder {
    return this;
  }

  setContentIntent(intent: ExportBookPendingIntent): ExportBookNotificationBuilder {
    return this;
  }

  setContentText(text: string): ExportBookNotificationBuilder {
    return this;
  }

  setDeleteIntent(intent: ExportBookPendingIntent): ExportBookNotificationBuilder {
    return this;
  }

  setOnlyAlertOnce(onlyAlertOnce: boolean): ExportBookNotificationBuilder {
    return this;
  }

  setOngoing(ongoing: boolean): ExportBookNotificationBuilder {
    return this;
  }

  addAction(icon: string, title: string, intent: ExportBookPendingIntent): ExportBookNotificationBuilder {
    return this;
  }

  build(): ExportBookNotificationSpec {
    return new ExportBookNotificationSpec();
  }
}

class AdapterHost implements ExportBookServiceHost {
  getString(resName: string, args: Array<string | number> | null): string {
    const first: string = args !== null && args.length > 0 ? String(args[0]) : '';
    if (resName === 'author_show') {
      return '作者：' + first;
    }
    if (resName === 'intro_show') {
      return '简介：' + first;
    }
    return '';
  }

  toastOnUi(message: string | null): void {
    Logger.warn('BookExportService.toast: ' + (message ?? ''));
  }

  newNotificationBuilder(channelId: string): ExportBookNotificationBuilder {
    return new AdapterNotificationBuilder();
  }

  notify(id: number, notification: ExportBookNotificationSpec): void {
  }

  cancel(id: number): void {
  }

  startForeground(id: number, notification: ExportBookNotificationSpec): void {
  }

  stopSelf(): void {
  }

  activityPendingIntent(code: string): ExportBookPendingIntent {
    return new ExportBookPendingIntent('activity', code);
  }

  servicePendingIntent(action: string): ExportBookPendingIntent {
    return new ExportBookPendingIntent('service', action);
  }

  postEvent(event: string, value: string): void {
  }

  appLog(message: string, error: Object | null): void {
    Logger.warn(message);
  }

  readAsset(path: string): Uint8Array {
    return new Uint8Array(0);
  }

  readAssetText(path: string): string {
    return '';
  }

  currentTimeMillis(): number {
    return Date.now();
  }

  packageName(): string {
    return 'io.legado.app';
  }
}

class AdapterEpubResourceHandle implements ExportEpubResource {
  readonly href: string;
  readonly content: string;

  constructor(href: string, content: string) {
    this.href = href;
    this.content = content;
  }
}

class AdapterEpubSectionHandle implements ExportEpubSection {
  readonly href: string;

  constructor(href: string) {
    this.href = href;
  }
}

class AdapterEpubChapter {
  readonly title: string;
  readonly content: string;

  constructor(title: string, content: string) {
    this.title = title;
    this.content = content;
  }
}

class AdapterEpubBookHandle implements ExportEpubBook {
  readonly bookId: string;
  title: string = '';
  author: string = '';
  readonly chapters: AdapterEpubChapter[] = [];

  constructor(bookId: string) {
    this.bookId = bookId;
  }
}

class AdapterEpubPort implements ExportEpubPort {
  private counter: number = 0;
  private readonly tempRoot: () => string;

  constructor(tempRoot: () => string) {
    this.tempRoot = tempRoot;
  }

  createBook(): ExportEpubBook {
    this.counter = this.counter + 1;
    return new AdapterEpubBookHandle('epub-' + this.counter);
  }

  setVersion(book: ExportEpubBook, version: string): void {
  }

  newDate(): string {
    return 'EPUB_DATE';
  }

  setMetadata(book: ExportEpubBook, metadata: ExportEpubMetadata): void {
    const handle: AdapterEpubBookHandle = book as AdapterEpubBookHandle;
    handle.title = metadata.titles.length > 0 ? metadata.titles[0] : '';
    handle.author = metadata.authors.length > 0 ? metadata.authors[0] : '';
  }

  setCoverImage(book: ExportEpubBook, sourcePath: string, href: string): void {
  }

  addResourceBytes(book: ExportEpubBook, bytes: Uint8Array, href: string): void {
  }

  createPublicResource(name: string, author: string, intro: string | null, kind: string | null,
    wordCount: string | null, text: string, href: string): ExportEpubResource {
    return new AdapterEpubResourceHandle(href, text);
  }

  createChapterResource(title: string, content: string, contentModel: string, href: string): ExportEpubResource {
    return new AdapterEpubResourceHandle(href, content);
  }

  createLazyImageResource(parentDir: string, href: string, originalHref: string): ExportEpubResource {
    return new AdapterEpubResourceHandle(href, '');
  }

  addSection(book: ExportEpubBook, title: string, resource: ExportEpubResource): ExportEpubSection {
    this.appendChapter(book, title, resource);
    return new AdapterEpubSectionHandle(resource.href);
  }

  addSectionUnder(book: ExportEpubBook, parent: ExportEpubSection, title: string,
    resource: ExportEpubResource): ExportEpubSection {
    this.appendChapter(book, title, resource);
    return new AdapterEpubSectionHandle(resource.href);
  }

  addAllResources(book: ExportEpubBook, resources: ExportEpubResource[]): void {
  }

  async write(book: ExportEpubBook, out: ExportOutputStream,
    progress: ((total: number, progress: number) => void) | null): Promise<void> {
    const handle: AdapterEpubBookHandle = book as AdapterEpubBookHandle;
    const bytes: Uint8Array = await buildEpubZip(this.tempRoot(), handle.title, handle.author, handle.chapters);
    out.writeBytes(bytes);
    if (progress !== null) {
      progress(2, 1);
      progress(2, 2);
    }
  }

  private appendChapter(book: ExportEpubBook, title: string, resource: ExportEpubResource): void {
    const handle: AdapterEpubBookHandle = book as AdapterEpubBookHandle;
    const href: string = resource.href;
    if (!href.startsWith('Text/chapter_')) {
      return;
    }
    const resourceHandle: AdapterEpubResourceHandle = resource as AdapterEpubResourceHandle;
    handle.chapters.push(new AdapterEpubChapter(title, resourceHandle.content));
  }
}

class EpubZipFileEntry {
  readonly path: string;
  readonly text: string;

  constructor(path: string, text: string) {
    this.path = path;
    this.text = text;
  }
}

function escapeXml(text: string): string {
  return text
    .split('&').join('&amp;')
    .split('<').join('&lt;')
    .split('>').join('&gt;')
    .split('"').join('&quot;')
    .split('\'').join('&apos;');
}

function pad5(value: number): string {
  let text: string = value.toString();
  while (text.length < 5) {
    text = '0' + text;
  }
  return text;
}

function randomUuid(): string {
  let out: string = '';
  for (let i: number = 0; i < 32; i++) {
    out += Math.floor(Math.random() * 16).toString(16);
  }
  return out;
}

function containerXml(): string {
  return '<?xml version="1.0" encoding="utf-8"?>\n'
    + '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
    + '  <rootfiles>\n'
    + '    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>\n'
    + '  </rootfiles>\n'
    + '</container>\n';
}

function contentOpf(title: string, author: string, uuid: string, manifestItems: string[],
  spineRefs: string[]): string {
  return '<?xml version="1.0" encoding="utf-8"?>\n'
    + '<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="bookid" version="2.0">\n'
    + '  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">\n'
    + '    <dc:title>' + escapeXml(title) + '</dc:title>\n'
    + '    <dc:creator opf:role="aut">' + escapeXml(author) + '</dc:creator>\n'
    + '    <dc:identifier id="bookid">urn:uuid:' + uuid + '</dc:identifier>\n'
    + '    <dc:language>zh</dc:language>\n'
    + '  </metadata>\n'
    + '  <manifest>\n'
    + '    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>\n'
    + manifestItems.map((line: string): string => '    ' + line).join('\n') + '\n'
    + '  </manifest>\n'
    + '  <spine toc="ncx">\n'
    + spineRefs.map((line: string): string => '    ' + line).join('\n') + '\n'
    + '  </spine>\n'
    + '</package>\n';
}

function navPoint(order: number, title: string, href: string): string {
  return '<navPoint id="np' + order + '" playOrder="' + order + '">'
    + '<navLabel><text>' + escapeXml(title) + '</text></navLabel>'
    + '<content src="' + href + '"/>'
    + '</navPoint>';
}

function tocNcx(title: string, uuid: string, navPoints: string[]): string {
  return '<?xml version="1.0" encoding="utf-8"?>\n'
    + '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">\n'
    + '  <head>\n'
    + '    <meta name="dtb:uid" content="urn:uuid:' + uuid + '"/>\n'
    + '    <meta name="dtb:depth" content="1"/>\n'
    + '    <meta name="dtb:totalPageCount" content="0"/>\n'
    + '    <meta name="dtb:maxPageNumber" content="0"/>\n'
    + '  </head>\n'
    + '  <docTitle><text>' + escapeXml(title) + '</text></docTitle>\n'
    + '  <navMap>\n'
    + navPoints.map((line: string): string => '    ' + line).join('\n') + '\n'
    + '  </navMap>\n'
    + '</ncx>\n';
}

function chapterXhtml(title: string, paragraphs: string[]): string {
  const body: string[] = [];
  for (const paragraph of paragraphs) {
    if (paragraph.trim().length === 0) {
      continue;
    }
    body.push('    <p>' + escapeXml(paragraph) + '</p>');
  }
  return '<?xml version="1.0" encoding="utf-8"?>\n'
    + '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">\n'
    + '<html xmlns="http://www.w3.org/1999/xhtml">\n'
    + '  <head><title>' + escapeXml(title) + '</title></head>\n'
    + '  <body>\n'
    + body.join('\n') + '\n'
    + '  </body>\n'
    + '</html>\n';
}

function readAllBytes(path: string): Uint8Array {
  const stat: fileIo.Stat = fileIo.statSync(path);
  const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
  try {
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    const read: number = fileIo.readSync(file.fd, buffer);
    return new Uint8Array(buffer.slice(0, read));
  } finally {
    fileIo.closeSync(file);
  }
}

async function buildEpubZip(tempRoot: string, title: string, author: string,
  chapters: AdapterEpubChapter[]): Promise<Uint8Array> {
  if (tempRoot.length === 0) {
    throw new Error('BookExportService.tempRoot 未注入（AppModule.init）');
  }
  const uuid: string = randomUuid();
  const files: EpubZipFileEntry[] = [];
  const manifestItems: string[] = [];
  const spineRefs: string[] = [];
  const navPoints: string[] = [];
  for (let i: number = 0; i < chapters.length; i++) {
    const chapter: AdapterEpubChapter = chapters[i];
    const id: string = pad5(i + 1);
    const href: string = 'ch' + id + '.xhtml';
    files.push(new EpubZipFileEntry('OEBPS/' + href,
      chapterXhtml(chapter.title, chapter.content.split('\n'))));
    manifestItems.push('<item id="ch' + id + '" href="' + href + '" media-type="application/xhtml+xml"/>');
    spineRefs.push('<itemref idref="ch' + id + '"/>');
    navPoints.push(navPoint(i + 1, chapter.title, href));
  }
  files.push(new EpubZipFileEntry('mimetype', 'application/epub+zip'));
  files.push(new EpubZipFileEntry('META-INF/container.xml', containerXml()));
  files.push(new EpubZipFileEntry('OEBPS/content.opf',
    contentOpf(title, author, uuid, manifestItems, spineRefs)));
  files.push(new EpubZipFileEntry('OEBPS/toc.ncx', tocNcx(title, uuid, navPoints)));
  const workDir: string = tempRoot + '/book_export_' + randomUuid();
  const zipPath: string = workDir + '.zip';
  try {
    fileIo.mkdirSync(workDir, true);
    const encoder: util.TextEncoder = new util.TextEncoder();
    for (const file of files) {
      const target: string = workDir + '/' + file.path;
      const slash: number = target.lastIndexOf('/');
      if (slash > 0) {
        fileIo.mkdirSync(target.substring(0, slash), true);
      }
      const out: fileIo.File = fileIo.openSync(target,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(out.fd, encoder.encodeInto(file.text));
      } finally {
        fileIo.closeSync(out);
      }
    }
    const options: zlib.Options = {
      level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
    };
    await zlib.compressFile(workDir, zipPath, options);
    return readAllBytes(zipPath);
  } finally {
    FileUtils.delete(workDir, true);
    FileUtils.delete(zipPath, false);
  }
}

export class BookExportService {
  private readonly chapters: BookChapterDao;
  private readonly parserOf: (book: Book) => BookParser;
  private readonly isLocalBook: (book: Book) => boolean;
  private tempRoot: string = '';

  constructor(chapters: BookChapterDao, parserOf: (book: Book) => BookParser,
    isLocalBook: (book: Book) => boolean) {
    this.chapters = chapters;
    this.parserOf = parserOf;
    this.isLocalBook = isLocalBook;
  }

  setTempRoot(dir: string): void {
    this.tempRoot = dir;
  }

  /** 导出计划（旧 API）：在线/图片书 fail-closed；文件名委托 canonical getExportFileName。 */
  planExport(book: Book, settings: BookExportSettings): BookExportPlan {
    if (!this.isLocalBook(book)) {
      throw new Error('在线书导出依赖缓存正文读取（上游 BookHelp.getContent），本端未移植');
    }
    if (Book.isImage(book)) {
      throw new Error('图片书导出（mangaExportFormat）未接入');
    }
    const format: string = settings.exportType === 1 ? 'epub' : 'txt';
    const plan: BookExportPlan = new BookExportPlan();
    plan.format = format;
    plan.suffix = '.' + format;
    plan.fileName = getExportFileName(book, format, settings.bookExportFileName);
    return plan;
  }

  private buildPorts(settings: BookExportSettings, rules: ReplaceRule[],
    files: AdapterFilePort, epub: AdapterEpubPort): ExportBookPorts {
    const ports: ExportBookPorts = {
      host: new AdapterHost(),
      data: new AdapterDataPort(this.chapters),
      settings: new AdapterSettingsPort(settings),
      translation: new AdapterTranslationCachePort(),
      content: new AdapterContentPort(this.parserOf, rules, settings),
      files: files,
      epub: epub,
      cover: new AdapterCoverPort(),
      webdav: new AdapterWebDavPort(),
      manga: null,
    };
    return ports;
  }

  /** txt 组装（旧 API）：委托 canonical ExportBookService.exportTxtDoc。 */
  async assembleTxt(book: Book, settings: BookExportSettings, rules: ReplaceRule[]): Promise<Uint8Array> {
    if (settings.exportCharset !== 'UTF-8') {
      Logger.warn('BookExportService.encodeText 编码 ' + settings.exportCharset +
        ' 不受支持（util.TextEncoder 仅 UTF-8），按 UTF-8 写出');
    }
    const files: AdapterFilePort = new AdapterFilePort();
    const epub: AdapterEpubPort = new AdapterEpubPort((): string => this.tempRoot);
    const service: ExportBookService = new ExportBookService(
      this.buildPorts(settings, rules, files, epub));
    service.configureCurrent(settings, 'zh', true, 0);
    await service.exportTxtDoc(files.fromDir('/export'), book, ContentSource.Original);
    return files.firstFileBytes();
  }

  /** epub 组装（旧 API）：委托 canonical ExportBookService.exportEpubFileDoc。 */
  async assembleEpub(book: Book, settings: BookExportSettings, rules: ReplaceRule[]): Promise<Uint8Array> {
    const files: AdapterFilePort = new AdapterFilePort();
    const epub: AdapterEpubPort = new AdapterEpubPort((): string => this.tempRoot);
    const service: ExportBookService = new ExportBookService(
      this.buildPorts(settings, rules, files, epub));
    service.configureCurrent(settings, 'zh', true, 0);
    await service.exportEpubFileDoc(files.fromDir('/export'), book, ContentSource.Original);
    return files.firstFileBytes();
  }
}
