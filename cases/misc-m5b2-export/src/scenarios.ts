// cases/misc-m5b2-export/src/scenarios.ts —— 其余逻辑根批 M-5b-2（#768）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 .ets 转 .ts（service/ExportBookService.ets）。
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const ETS = resolve(CASE_DIR, '.tmp/tree/entry/src/main/ets');

const encoder: TextEncoder = new TextEncoder();
const decoder: TextDecoder = new TextDecoder();

function enc(text: string): Uint8Array {
  return encoder.encode(text);
}

function dec(bytes: Uint8Array): string {
  return decoder.decode(bytes);
}

function escText(text: string): string {
  return text.split('\n').join('\\n');
}

function md5hex(text: string): string {
  return createHash('md5').update(text, 'utf8').digest('hex');
}

function md5_16(text: string): string {
  return md5hex(text).substring(8, 24);
}

async function load(rel: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, rel + '.ts')).href);
}

function getAbsoluteURL(baseURL: string | null, relativePath: string): string {
  if (relativePath.startsWith('http://') || relativePath.startsWith('https://')) {
    return relativePath;
  }
  if (baseURL === null || baseURL.length === 0) {
    return relativePath;
  }
  if (relativePath.startsWith('/')) {
    const schemeEnd: number = baseURL.indexOf('://');
    if (schemeEnd < 0) {
      return relativePath;
    }
    const hostEnd: number = baseURL.indexOf('/', schemeEnd + 3);
    const origin: string = hostEnd < 0 ? baseURL : baseURL.substring(0, hostEnd);
    return origin + relativePath;
  }
  const slash: number = baseURL.lastIndexOf('/');
  const base: string = slash >= 0 ? baseURL.substring(0, slash + 1) : '';
  return base + relativePath;
}

class MemNode {
  readonly path: string;
  readonly isDir: boolean;
  bytes: Uint8Array = new Uint8Array(0);

  constructor(path: string, isDir: boolean) {
    this.path = path;
    this.isDir = isDir;
  }
}

class MemDoc {
  private readonly fs: MemoryFs;
  private readonly path: string;
  readonly name: string;
  readonly uri: string;

  constructor(fs: MemoryFs, path: string) {
    this.fs = fs;
    this.path = path;
    this.name = path.substring(path.lastIndexOf('/') + 1);
    this.uri = path;
  }

  get isDir(): boolean {
    const node: MemNode | undefined = this.fs.nodes.get(this.path);
    return node !== undefined ? node.isDir : false;
  }

  find(name: string): MemDoc | null {
    const target: string = this.path + '/' + name;
    return this.fs.nodes.has(target) ? new MemDoc(this.fs, target) : null;
  }

  delete(): void {
    this.fs.removeRecursive(this.path);
  }

  createFileIfNotExist(name: string, subDirs: string[] | null): MemDoc {
    let dir: string = this.path;
    if (subDirs !== null) {
      for (const sub of subDirs) {
        dir = dir + '/' + sub;
      }
    }
    this.fs.ensureDir(dir);
    const target: string = dir + '/' + name;
    this.fs.ensureFile(target);
    return new MemDoc(this.fs, target);
  }

  openOutputStream(): MemStream {
    if (this.fs.failOpen.has(this.path)) {
      throw new Error('open fail');
    }
    this.fs.ensureFile(this.path);
    return new MemStream(this.fs, this.path);
  }

  writeFile(source: { bytes(): Uint8Array }): void {
    const node: MemNode = this.fs.ensureFile(this.path);
    node.bytes = source.bytes();
  }

  readText(): string {
    const node: MemNode | undefined = this.fs.nodes.get(this.path);
    return node !== undefined ? dec(node.bytes) : '';
  }

  readBytes(): Uint8Array {
    const node: MemNode | undefined = this.fs.nodes.get(this.path);
    return node !== undefined ? new Uint8Array(node.bytes) : new Uint8Array(0);
  }

  list(): MemDoc[] | null {
    if (!this.isDir) {
      return null;
    }
    const prefix: string = this.path.replace(/\/+$/, '') + '/';
    const out: MemDoc[] = [];
    for (const node of this.fs.nodes.values()) {
      if (!node.path.startsWith(prefix)) {
        continue;
      }
      const rest: string = node.path.substring(prefix.length);
      if (rest.length > 0 && !rest.includes('/')) {
        out.push(new MemDoc(this.fs, node.path));
      }
    }
    return out;
  }
}

class MemTextWriter {
  private readonly fs: MemoryFs;
  private readonly path: string;

  constructor(fs: MemoryFs, path: string) {
    this.fs = fs;
    this.path = path;
  }

  write(text: string): void {
    const node: MemNode = this.fs.ensureFile(this.path);
    const chunk: Uint8Array = enc(text);
    const next: Uint8Array = new Uint8Array(node.bytes.length + chunk.length);
    next.set(node.bytes, 0);
    next.set(chunk, node.bytes.length);
    node.bytes = next;
  }

  close(): void {
  }
}

class MemStream {
  private readonly fs: MemoryFs;
  private readonly path: string;

  constructor(fs: MemoryFs, path: string) {
    this.fs = fs;
    this.path = path;
  }

  bufferedWriter(charset: string): MemTextWriter {
    return new MemTextWriter(this.fs, this.path);
  }

  writeBytes(bytes: Uint8Array): void {
    const node: MemNode = this.fs.ensureFile(this.path);
    node.bytes = bytes;
  }

  close(): void {
  }
}

class MemoryFs {
  readonly nodes: Map<string, MemNode> = new Map<string, MemNode>();
  readonly failOpen: Set<string> = new Set<string>();

  reset(): void {
    this.nodes.clear();
    this.failOpen.clear();
  }

  ensureDir(path: string): void {
    let cur: string = '';
    for (const part of path.split('/')) {
      if (part.length === 0) {
        continue;
      }
      cur = cur + '/' + part;
      if (!this.nodes.has(cur)) {
        this.nodes.set(cur, new MemNode(cur, true));
      }
    }
  }

  ensureFile(path: string): MemNode {
    const slash: number = path.lastIndexOf('/');
    const parent: string = slash > 0 ? path.substring(0, slash) : '';
    if (parent.length > 0) {
      this.ensureDir(parent);
    }
    const existing: MemNode | undefined = this.nodes.get(path);
    if (existing !== undefined) {
      return existing;
    }
    const node: MemNode = new MemNode(path, false);
    this.nodes.set(path, node);
    return node;
  }

  addFile(path: string, text: string): void {
    const node: MemNode = this.ensureFile(path);
    node.bytes = enc(text);
  }

  removeRecursive(path: string): void {
    const prefix: string = path.replace(/\/+$/, '') + '/';
    const keys: string[] = Array.from(this.nodes.keys());
    for (const key of keys) {
      if (key === path || key.startsWith(prefix)) {
        this.nodes.delete(key);
      }
    }
  }

  fromDir(path: string): MemDoc {
    this.ensureDir(path);
    return new MemDoc(this, path);
  }

  dump(root: string): string[] {
    const prefix: string = root === '/' ? '/' : root.replace(/\/+$/, '') + '/';
    const lines: string[] = [];
    for (const node of this.nodes.values()) {
      if (node.path === root) {
        continue;
      }
      if (!node.path.startsWith(prefix)) {
        continue;
      }
      if (node.isDir) {
        lines.push('dir:' + node.path);
      } else {
        lines.push('file:' + node.path + '|bytes=' + node.bytes.length + '|text=' + escText(dec(node.bytes)));
      }
    }
    lines.sort();
    return lines;
  }
}

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

async function main(): Promise<void> {
  const runtime: any = await load('__stubs/runtime');
  const constants: any = await load('__stubs/constants');
  const entities: any = await load('__stubs/entities');
  const canon: any = await load('service/ExportBookService');

  const record: (text: string) => void = runtime.record;
  const flushEvents: () => string[] = runtime.flushEvents;
  const esc: (text: string) => string = runtime.esc;
  const Book: any = entities.Book;
  const BookChapter: any = entities.BookChapter;
  const BookExportSettings: any = entities.BookExportSettings;
  const ReplaceRule: any = entities.ReplaceRule;
  const setLastModified: (bookUrl: string, value: number) => void = entities.setLastModified;
  const resetLastModified: () => void = entities.resetLastModified;
  const ExportBookService: any = canon.ExportBookService;
  const ExportBookServiceIntent: any = canon.ExportBookServiceIntent;
  const ExportBookPendingIntent: any = canon.ExportBookPendingIntent;
  const ExportBookNotificationSpec: any = canon.ExportBookNotificationSpec;
  const getExportFileName: (book: any, suffix: string, template: string | null) => string =
    canon.getExportFileName;
  const IntentAction: any = constants.IntentAction;
  const NotificationId: any = constants.NotificationId;

  ExportBookService.exportBookUpdateFlow.subscribe((bookUrl: string): void => {
    record('flow:' + bookUrl);
  });

  const scenarios: Scenario[] = [];

  function rec(name: string, text: string): void {
    let box: Scenario | undefined = undefined;
    for (const item of scenarios) {
      if (item.scenario === name) {
        box = item;
      }
    }
    if (box === undefined) {
      box = { scenario: name, pages: [] };
      scenarios.push(box);
    }
    box.pages.push({ text: text });
  }

  function flush(s: string): void {
    for (const e of flushEvents()) {
      rec(s, e);
    }
  }

  function mapStr(m: Map<string, any>): string {
    const parts: string[] = [];
    m.forEach((value: any, key: string): void => {
      parts.push(key + '=' + String(value));
    });
    return '[' + parts.join(',') + ']';
  }

  function dumpState(s: string): void {
    rec(s, 'state.progress=' + mapStr(ExportBookService.exportProgress));
    rec(s, 'state.msg=' + mapStr(ExportBookService.exportMsg));
  }

  function dumpFs(s: string, root: string): void {
    for (const line of fs.dump(root)) {
      rec(s, 'fs:' + line);
    }
  }

  const fs: MemoryFs = new MemoryFs();
  const appBooks: Map<string, any> = new Map<string, any>();
  const appChapters: Map<string, any[]> = new Map<string, any[]>();
  const appChapterCounts: Map<string, number> = new Map<string, number>();
  const bookHelpContents: Map<string, string | null> = new Map<string, string | null>();
  const imageExists: Set<string> = new Set<string>();
  const imageBytes: Map<string, string> = new Map<string, string>();
  const localChapters: Map<string, any[]> = new Map<string, any[]>();
  const localFail: Set<string> = new Set<string>();
  let coverFail: boolean = false;
  let epubProgressBookUrl: string = '';

  const STRINGS: Record<string, string> = {
    service_starting: 'Starting service',
    export_wait: 'Waiting for export',
    export_book: 'Export Book',
    export_book_notification_content: 'Exporting (%s), with %d to be exported.',
    export_success: 'export success',
    feature_manga_export_checking: 'Checking cached comic pages\u2026',
    feature_manga_export_progress: 'Exporting comic pages: %d/%d',
    author_show: '%s',
    intro_show: 'Description:%s',
    img_cover: 'Cover',
    book_intro: 'Book description',
    cancel: 'Cancel',
  };

  const ASSETS: Record<string, string> = {
    'epub/fonts.css': '/*fonts*/',
    'epub/main.css': '/*main*/',
    'epub/logo.png': 'PNG',
    'epub/cover.html': '<cover>',
    'epub/intro.html': '<intro>',
    'epub/chapter.html': '<chapter>',
  };

  function getString(resName: string, args: Array<string | number> | null): string {
    const raw: string = STRINGS[resName] ?? ('#' + resName);
    if (args === null || args.length === 0) {
      return raw;
    }
    let index: number = 0;
    return raw.replace(/%[sd]/g, (match: string): string => {
      const value: any = args[index];
      index++;
      return value === undefined ? '' : String(value);
    });
  }

  class MemNotificationBuilder {
    private readonly spec: any;

    constructor(channelId: string) {
      this.spec = new ExportBookNotificationSpec();
      this.spec.channelId = channelId;
    }

    setSmallIcon(icon: string): MemNotificationBuilder {
      this.spec.smallIcon = icon;
      return this;
    }

    setSubText(text: string): MemNotificationBuilder {
      this.spec.subText = text;
      return this;
    }

    setVisibility(visibility: number): MemNotificationBuilder {
      this.spec.visibility = visibility;
      return this;
    }

    setGroup(group: string): MemNotificationBuilder {
      this.spec.group = group;
      return this;
    }

    setGroupSummary(summary: boolean): MemNotificationBuilder {
      this.spec.groupSummary = summary;
      return this;
    }

    setContentIntent(intent: any): MemNotificationBuilder {
      this.spec.contentIntent = intent.toString();
      return this;
    }

    setContentText(text: string): MemNotificationBuilder {
      this.spec.contentText = text;
      return this;
    }

    setDeleteIntent(intent: any): MemNotificationBuilder {
      this.spec.deleteIntent = intent.toString();
      return this;
    }

    setOnlyAlertOnce(onlyAlertOnce: boolean): MemNotificationBuilder {
      this.spec.onlyAlertOnce = onlyAlertOnce;
      return this;
    }

    setOngoing(ongoing: boolean): MemNotificationBuilder {
      this.spec.ongoing = ongoing;
      return this;
    }

    addAction(icon: string, title: string, intent: any): MemNotificationBuilder {
      this.spec.actions.push(icon + ':' + title + ':' + intent.toString());
      return this;
    }

    build(): any {
      return this.spec;
    }
  }

  interface EnvHolder {
    settings: any;
    targetLanguage: string;
    replaceEnableDefault: boolean;
    chineseConverterType: number;
    translationExists: Map<string, boolean>;
    translationContent: Map<string, string | null>;
  }

  function defaultSettings(): any {
    const s = new BookExportSettings();
    s.bookExportFileName = null;
    s.episodeExportFileName = '';
    s.exportCharset = 'UTF-8';
    s.exportUseReplace = true;
    s.exportToWebDav = false;
    s.exportNoChapterName = false;
    s.enableCustomExport = false;
    s.exportType = 0;
    s.exportPictureFile = false;
    s.parallelExportBook = false;
    s.mangaExportFormat = 'cbz';
    return s;
  }

  function makeEnv(): EnvHolder {
    return {
      settings: defaultSettings(),
      targetLanguage: 'zh',
      replaceEnableDefault: true,
      chineseConverterType: 0,
      translationExists: new Map<string, boolean>(),
      translationContent: new Map<string, string | null>(),
    };
  }

  function makeContentPort(): any {
    return {
      async bookGetContent(book: any, chapter: any): Promise<string | null> {
        const key: string = book.bookUrl + '#' + chapter.index;
        record('bookHelp.getContent:' + key);
        if (!bookHelpContents.has(key)) {
          return null;
        }
        const value: string | null | undefined = bookHelpContents.get(key);
        return value === undefined ? null : value;
      },
      createContentProcessor(bookName: string, bookOrigin: string): any {
        record('contentProcessor.get:' + bookName + '|' + bookOrigin);
        return {
          getContent(book: any, chapter: any, content: string, includeTitle: boolean,
            useReplace: boolean, chineseConvert: boolean, reSegment: boolean): string {
            record('contentProcessor.getContent:' + book.bookUrl + '#' + chapter.index +
              '|includeTitle=' + includeTitle + ',useReplace=' + useReplace +
              ',chineseConvert=' + chineseConvert + ',reSegment=' + reSegment +
              ',isVip=' + chapter.isVip + '|content=' + esc(content));
            let out: string = content;
            if (includeTitle) {
              out = 'T[' + chapter.title + ']' + out;
            }
            if (useReplace) {
              out = 'R(' + out + ')';
            }
            if (chineseConvert) {
              out = 'C(' + out + ')';
            }
            if (reSegment) {
              out = 'S(' + out + ')';
            }
            return out;
          },
          getTitleReplaceRules(): any[] {
            return [new ReplaceRule()];
          },
        };
      },
      toPlainText(content: string): string {
        return content;
      },
      htmlFormat(html: string | null): string {
        if (html === null || html === undefined) {
          return '';
        }
        return html.split('<br>').join('\n');
      },
      getAbsoluteUrl(baseUrl: string | null, relativePath: string): string {
        return getAbsoluteURL(baseUrl, relativePath);
      },
      getImage(book: any, chapter: any, src: string): any {
        record('bookHelp.getImage:' + book.bookUrl + '#' + chapter.index + '|' + src);
        const key: string = book.bookUrl + '|' + src;
        const exists: boolean = imageExists.has(key);
        const text: string = imageBytes.has(key) ? (imageBytes.get(key) as string) : ('IMG:' + src);
        return {
          path: '/img/' + src,
          parentDir: '/img',
          exists(): boolean {
            return exists;
          },
          bytes(): Uint8Array {
            return enc(text);
          },
        };
      },
      getImageSuffix(src: string): string {
        const clean: string = src.split('?')[0];
        const slash: number = clean.lastIndexOf('/');
        const name: string = slash >= 0 ? clean.substring(slash + 1) : clean;
        const dot: number = name.lastIndexOf('.');
        const suffix: string = dot >= 0 && dot < name.length - 1 ? name.substring(dot + 1) : '';
        return suffix.length === 0 ? 'jpg' : suffix;
      },
      md5Encode16(text: string): string {
        return md5_16(text);
      },
      evalEpisodeExportFileName(book: any, epubIndex: number, jsStr: string): string {
        if (jsStr === 'throw') {
          throw new Error('eval fail');
        }
        if (jsStr === 'name') {
          return book.name;
        }
        if (jsStr === 'author') {
          return book.getRealAuthor();
        }
        if (jsStr === 'epubIndex') {
          return String(epubIndex);
        }
        if (jsStr === 'name+author') {
          return book.name + book.getRealAuthor();
        }
        return 'JS(' + jsStr + ')';
      },
      normalizeFileName(name: string): string {
        return name.replace(/[\\/:*?"<>|]/g, '_');
      },
      cnCompare(a: string, b: string): number {
        if (a < b) {
          return -1;
        }
        if (a > b) {
          return 1;
        }
        return 0;
      },
      nameExcludeExtension(path: string): string {
        const slash: number = path.lastIndexOf('/');
        const name: string = slash >= 0 ? path.substring(slash + 1) : path;
        const dot: number = name.lastIndexOf('.');
        return dot > 0 ? name.substring(0, dot) : name;
      },
    };
  }

  function makeEpubPort(): any {
    let counter: number = 0;
    return {
      createBook(): any {
        counter = counter + 1;
        record('epub.new');
        return { bookId: 'epub-' + counter };
      },
      setVersion(book: any, version: string): void {
        record('epub.version=' + version);
      },
      newDate(): string {
        return 'E_DATE';
      },
      setMetadata(book: any, metadata: any): void {
        const join = (arr: string[]): string => '[' + arr.join(',') + ']';
        record('epub.metadata|titles=' + join(metadata.titles) +
          '|authors=' + join(metadata.authors) +
          '|language=' + metadata.language +
          '|dates=' + join(metadata.dates) +
          '|publishers=' + join(metadata.publishers) +
          '|descriptions=' + join(metadata.descriptions));
      },
      setCoverImage(book: any, sourcePath: string, href: string): void {
        record('epub.cover:' + href);
      },
      addResourceBytes(book: any, bytes: Uint8Array, href: string): void {
        record('epub.resource:' + href);
      },
      createPublicResource(name: string, author: string, intro: string | null, kind: string | null,
        wordCount: string | null, text: string, href: string): any {
        record('epub.publicResource:' + href + '|name=' + name + '|author=' + author +
          '|intro=' + (intro === null ? 'null' : intro) +
          '|kind=' + (kind === null ? 'null' : kind) +
          '|wordCount=' + (wordCount === null ? 'null' : wordCount) +
          '|text=' + esc(text));
        return { href: href };
      },
      createChapterResource(title: string, content: string, contentModel: string, href: string): any {
        record('epub.chapterResource:' + href + '|title=' + title +
          '|content=' + esc(content) + '|contentModel=' + esc(contentModel));
        return { href: href };
      },
      createLazyImageResource(parentDir: string, href: string, originalHref: string): any {
        record('epub.image:parent=' + parentDir + '|href=' + href + '|original=' + originalHref);
        return { href: href };
      },
      addSection(book: any, title: string, resource: any): any {
        record('epub.section:' + title + '|' + resource.href);
        return { href: resource.href };
      },
      addSectionUnder(book: any, parent: any, title: string, resource: any): any {
        record('epub.sectionUnder:' + parent.href + ':' + title + '|' + resource.href);
        return { href: resource.href };
      },
      addAllResources(book: any, resources: any[]): void {
        for (const resource of resources) {
          record('epub.resource:' + resource.href);
        }
      },
      async write(book: any, out: any, progress: ((total: number, progress: number) => void) | null): Promise<void> {
        record('epub.write:start');
        if (progress !== null) {
          progress(2, 1);
          record('epub.progress:' + (ExportBookService.exportProgress.get(epubProgressBookUrl) ?? -1));
          progress(2, 2);
          record('epub.progress:' + (ExportBookService.exportProgress.get(epubProgressBookUrl) ?? -1));
        }
        record('epub.write:end');
      },
    };
  }

  function makePorts(env: EnvHolder): any {
    return {
      host: {
        getString(resName: string, args: Array<string | number> | null): string {
          return getString(resName, args);
        },
        toastOnUi(message: string | null): void {
          record('toast:' + (message === null ? 'null' : message));
        },
        newNotificationBuilder(channelId: string): any {
          return new MemNotificationBuilder(channelId);
        },
        notify(id: number, notification: any): void {
          record('notify:' + id + '|' + notification.snapshot());
        },
        cancel(id: number): void {
          record('cancel:' + id);
        },
        startForeground(id: number, notification: any): void {
          record('service.startForeground:' + id + '|' + notification.snapshot());
        },
        stopSelf(): void {
          record('service.stopSelf');
        },
        activityPendingIntent(code: string): any {
          return new ExportBookPendingIntent('activity', code);
        },
        servicePendingIntent(action: string): any {
          return new ExportBookPendingIntent('service', action);
        },
        postEvent(event: string, value: string): void {
          record('postEvent:' + event + ':' + value);
        },
        appLog(message: string, error: any): void {
          record('appLog:' + esc(message));
        },
        readAsset(path: string): Uint8Array {
          return enc(ASSETS[path] ?? '');
        },
        readAssetText(path: string): string {
          return ASSETS[path] ?? '';
        },
        currentTimeMillis(): number {
          return 1767225600000;
        },
        packageName(): string {
          return 'io.legado.app';
        },
      },
      data: {
        async getBook(bookUrl: string): Promise<any> {
          return appBooks.has(bookUrl) ? appBooks.get(bookUrl) : null;
        },
        async getChapterList(bookUrl: string): Promise<any[]> {
          const list: any[] | undefined = appChapters.get(bookUrl);
          return list !== undefined ? list.slice() : [];
        },
        async getChapterCount(bookUrl: string): Promise<number> {
          return appChapterCounts.has(bookUrl) ? (appChapterCounts.get(bookUrl) as number) : 0;
        },
        async delByBook(bookUrl: string): Promise<void> {
          record('db.chapter.del:' + bookUrl);
          appChapters.delete(bookUrl);
        },
        async insertChapters(chapters: any[]): Promise<void> {
          const parts: string[] = [];
          for (const c of chapters) {
            parts.push(c.bookUrl + '#' + c.index);
          }
          record('db.chapter.insert:' + parts.join(';'));
          for (const c of chapters) {
            const list: any[] = appChapters.get(c.bookUrl) ?? [];
            list.push(c);
            appChapters.set(c.bookUrl, list);
          }
        },
        async updateBook(book: any): Promise<void> {
          record('db.book.update:' + book.bookUrl);
        },
        async localBookGetChapterList(book: any): Promise<any[]> {
          record('localBook.getChapterList:' + book.bookUrl);
          if (localFail.has(book.bookUrl)) {
            throw new Error('localBook fail');
          }
          const list: any[] | undefined = localChapters.get(book.bookUrl);
          return list !== undefined ? list.slice() : [];
        },
        onChapterListUpdated(book: any): void {
          record('readBook.onChapterListUpdated:' + book.bookUrl);
        },
      },
      settings: {
        bookExportSettings(): any {
          return env.settings;
        },
        targetLanguage(): string {
          return env.targetLanguage;
        },
        replaceEnableDefault(): boolean {
          return env.replaceEnableDefault;
        },
        chineseConverterType(): number {
          return env.chineseConverterType;
        },
      },
      translation: {
        getCacheFileExists(book: any, chapter: any, targetLanguage: string): boolean {
          const key: string = book.bookUrl + '#' + chapter.index + '@' + targetLanguage;
          const exists: boolean = env.translationExists.get(key) ?? false;
          record('translation.exists:' + key + ':' + exists);
          return exists;
        },
        async readTranslation(book: any, chapter: any, targetLanguage: string): Promise<string | null> {
          const key: string = book.bookUrl + '#' + chapter.index + '@' + targetLanguage;
          record('translation.read:' + key);
          if (!env.translationContent.has(key)) {
            return null;
          }
          const value: string | null | undefined = env.translationContent.get(key);
          return value === undefined ? null : value;
        },
      },
      content: makeContentPort(),
      files: {
        fromDir(path: string): any {
          return fs.fromDir(path);
        },
      },
      epub: makeEpubPort(),
      cover: {
        getCoverFile(book: any): string {
          const model: string | null = book.getDisplayCover();
          record('glide.load:' + (model === null ? 'null' : model));
          if (coverFail) {
            throw new Error('cover fail');
          }
          return '/cover.jpg';
        },
      },
      webdav: {
        async exportWebDav(uri: string, fileName: string): Promise<void> {
          record('webdav.export:' + uri + '|' + fileName);
        },
      },
      manga: {
        async export(bookUrl: string, destination: string, format: string, fileNameTemplate: string | null,
          onProgress: (completed: number, total: number) => void): Promise<string> {
          record('manga.export:' + bookUrl + '|' + destination + '|' + format + '|' +
            (fileNameTemplate === null ? 'null' : fileNameTemplate));
          onProgress(1, 3);
          record('manga.cb:progress=' + (ExportBookService.exportProgress.get(bookUrl) ?? -1) +
            ',msg=' + esc(ExportBookService.exportMsg.get(bookUrl) ?? 'null'));
          onProgress(3, 3);
          record('manga.cb:progress=' + (ExportBookService.exportProgress.get(bookUrl) ?? -1) +
            ',msg=' + esc(ExportBookService.exportMsg.get(bookUrl) ?? 'null'));
          return 'manga-ok';
        },
      },
    };
  }

  function resetAll(): void {
    runtime.flushEvents();
    appBooks.clear();
    appChapters.clear();
    appChapterCounts.clear();
    bookHelpContents.clear();
    imageExists.clear();
    imageBytes.clear();
    localChapters.clear();
    localFail.clear();
    resetLastModified();
    fs.reset();
    ExportBookService.exportProgress.clear();
    ExportBookService.exportMsg.clear();
    coverFail = false;
    epubProgressBookUrl = '';
  }

  function register(env: EnvHolder): any {
    const service: any = new ExportBookService(makePorts(env));
    service.baseOnCreate();
    return service;
  }

  function mkBook(url: string, name: string, author: string, opts?: any): any {
    const o: any = opts ?? {};
    const b: any = new Book();
    b.bookUrl = url;
    b.name = name;
    b.author = author;
    b.origin = o.origin ?? 'src';
    b.originName = o.originName ?? '源';
    b.type = o.type ?? 8;
    b.intro = o.intro ?? null;
    b.kind = o.kind ?? null;
    b.wordCount = o.wordCount ?? null;
    b.remark = o.remark ?? null;
    b.group = o.group ?? 0;
    b.coverUrl = o.coverUrl ?? null;
    b.totalChapterNum = o.totalChapterNum ?? 0;
    b.latestChapterTime = o.latestChapterTime ?? 0;
    appBooks.set(url, b);
    return b;
  }

  function defChapter(bookUrl: string, index: number, title: string, opts?: any): any {
    const o: any = opts ?? {};
    const c: any = new BookChapter();
    c.bookUrl = bookUrl;
    c.index = index;
    c.title = title;
    c.url = o.url ?? '';
    c.isVolume = o.isVolume ?? false;
    c.isVip = o.isVip ?? false;
    bookHelpContents.set(bookUrl + '#' + index, o.content === undefined ? null : o.content);
    return c;
  }

  function addChapters(bookUrl: string, chapters: any[]): void {
    appChapters.set(bookUrl, chapters.slice());
    appChapterCounts.set(bookUrl, chapters.length);
  }

  function startIntent(bookUrl: string | null, path: string | null = '/export',
    type: string | null = 'txt', epubSize: number = 1, epubScope: string | null = null): any {
    const intent: any = new ExportBookServiceIntent('start');
    if (bookUrl !== null) {
      intent.putStringExtra('bookUrl', bookUrl);
    }
    if (path !== null) {
      intent.putStringExtra('exportPath', path);
    }
    if (type !== null) {
      intent.putStringExtra('exportType', type);
    }
    intent.putIntExtra('epubSize', epubSize);
    if (epubScope !== null) {
      intent.putStringExtra('epubScope', epubScope);
    }
    return intent;
  }

  // ---------------- s01 ----------------
  async function s01(): Promise<void> {
    const s: string = 's01_queue_txt_basic';
    resetAll();
    const env: EnvHolder = makeEnv();
    const service: any = register(env);
    flush(s);
    mkBook('b1', '书一', '作者：张三', { origin: 'srcA', originName: '源A', kind: '玄幻',
      intro: '<b>简介</b>', remark: '备注A', group: 3, totalChapterNum: 2 });
    const c0: any = defChapter('b1', 0, '第一章 <b>标题</b>', { url: 'http://x/1', isVip: true, content: '正文<b>一</b>' });
    const c1: any = defChapter('b1', 1, '第二章', { url: 'http://x/2', isVolume: true, content: null });
    addChapters('b1', [c0, c1]);
    fs.addFile('/export/书一 作者：张三.txt', 'OLD');
    const rc: number = await service.onStartCommand(startIntent('b1'), 0, 1);
    rec(s, 'onStartCommand=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s02 ----------------
  async function s02(): Promise<void> {
    const s: string = 's02_multi_book_fifo_and_finish';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.settings = defaultSettings();
    env.settings.exportNoChapterName = true;
    env.settings.bookExportFileName = '{name}|{author}|{source}|{remark}|{group}|{unknown}|tail';
    const service: any = register(env);
    flush(s);
    mkBook('b21', '书二', '作者：李四', { origin: 'srcB', originName: '源B', remark: '提示B', group: 7, totalChapterNum: 1 });
    const a0: any = defChapter('b21', 0, '第二章 标题', { content: '甲乙', isVip: true });
    addChapters('b21', [a0]);
    mkBook('b22', '书三', '作者：李四', { origin: 'srcC', originName: '源C', remark: null, group: 0, totalChapterNum: 2 });
    const b0: any = defChapter('b22', 0, '空章', { content: null });
    const b1: any = defChapter('b22', 1, '终章', { content: '尾' });
    addChapters('b22', [b0, b1]);
    const rc1: number = await service.onStartCommand(startIntent('b21'), 0, 1);
    rec(s, 'rc1=' + rc1);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
    const rc2: number = await service.onStartCommand(startIntent('b22'), 0, 1);
    rec(s, 'rc2=' + rc2);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s03 ----------------
  async function s03(): Promise<void> {
    const s: string = 's03_translation_txt';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.targetLanguage = 'zh';
    env.translationExists.set('b3#0@zh', false);
    env.translationExists.set('b3#1@zh', true);
    env.translationExists.set('b3#2@zh', false);
    env.translationContent.set('b3#0@zh', '译文零');
    env.translationContent.set('b3#1@zh', '译文一');
    env.translationContent.set('b3#2@zh', null);
    const service: any = register(env);
    flush(s);
    mkBook('b3', '译书', '作者：王五', { origin: 'srcC', originName: '源D', totalChapterNum: 3 });
    const c0: any = defChapter('b3', 0, '甲', { content: '原文0' });
    const c1: any = defChapter('b3', 1, '乙', { content: '原文1' });
    const c2: any = defChapter('b3', 2, '丙', { content: '原文2' });
    addChapters('b3', [c0, c1, c2]);
    const rc: number = await service.onStartCommand(startIntent('b3'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s04 ----------------
  async function s04(): Promise<void> {
    const s: string = 's04_epub_basic';
    resetAll();
    const env: EnvHolder = makeEnv();
    const service: any = register(env);
    flush(s);
    mkBook('b4', '电子书', '作者：赵六', { origin: 'srcD', originName: '源E', kind: '武侠',
      intro: '简介D', wordCount: '12', coverUrl: 'http://cover/x.jpg', totalChapterNum: 2 });
    const c0: any = defChapter('b4', 0, '卷一\uD83D\uDD12', { isVolume: true, content: null });
    const c1: any = defChapter('b4', 1, '第一回', { url: 'http://site/book/ch1', isVip: true,
      content: '有图<img src="img/a.png">和<img src="img/a.png">' });
    addChapters('b4', [c0, c1]);
    imageExists.add('b4|http://site/book/img/a.png');
    imageBytes.set('b4|http://site/book/img/a.png', 'IMGP');
    const rc: number = await service.onStartCommand(startIntent('b4', '/export', 'epub'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s05 ----------------
  async function s05(): Promise<void> {
    const s: string = 's05_epub_assets_external_and_cover_fail';
    resetAll();
    const env: EnvHolder = makeEnv();
    const service: any = register(env);
    flush(s);
    coverFail = true;
    mkBook('b5', '外部', '作者：甲', { origin: 'srcF', originName: '源F', kind: '科幻',
      intro: '简介E', wordCount: '9', remark: '备注E', group: 2, totalChapterNum: 1 });
    const c0: any = defChapter('b5', 0, '唯一章', { content: '正文五' });
    addChapters('b5', [c0]);
    fs.addFile('/export/Asset/Text/chapter.html', 'TPL {{body}}');
    fs.addFile('/export/Asset/Text/zzz.html', '<zzz>');
    fs.addFile('/export/Asset/Text/aaa.xhtml', '<aaa>');
    fs.addFile('/export/Asset/Text/note.txt', 'note');
    fs.addFile('/export/Asset/Text/sub/skip.html', 'SKIP');
    fs.addFile('/export/Asset/Covers/c.jpg', 'JPG');
    fs.addFile('/export/Asset/root.bin', 'ROOT');
    const rc: number = await service.onStartCommand(startIntent('b5', '/export', 'epub'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s06 ----------------
  async function s06(): Promise<void> {
    const s: string = 's06_custom_exporter_scope_split';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.settings = defaultSettings();
    env.settings.episodeExportFileName = 'epubIndex';
    env.settings.exportToWebDav = true;
    env.settings.bookExportFileName = null;
    const service: any = register(env);
    flush(s);
    epubProgressBookUrl = 'b6';
    mkBook('b6', '分割', '作者：乙', { origin: 'srcG', originName: '源G', totalChapterNum: 6 });
    const cs: any[] = [];
    for (let i: number = 0; i < 6; i++) {
      cs.push(defChapter('b6', i, '第' + i + '章', { content: 'C' + i }));
    }
    addChapters('b6', cs);
    const rc: number = await service.onStartCommand(
      startIntent('b6', '/export', 'epub', 2, '2-4,6,7,9-7,1'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s07 ----------------
  async function s07(): Promise<void> {
    const s: string = 's07_failure_and_rollback';
    resetAll();
    const env: EnvHolder = makeEnv();
    const service: any = register(env);
    flush(s);
    mkBook('b7', '坏书', '作者：丙', { origin: 'srcH', originName: '源H', totalChapterNum: 1 });
    addChapters('b7', [defChapter('b7', 0, '章七', { content: '七' })]);
    fs.failOpen.add('/export/坏书 作者：丙.txt');
    mkBook('b8', '本地书', '作者：丁', { origin: 'loc_book', originName: '本地.txt',
      type: 256, totalChapterNum: 1, latestChapterTime: 10 });
    addChapters('b8', [defChapter('b8', 0, '旧章', { content: '旧正文' })]);
    setLastModified('b8', 20);
    const refreshed: any[] = [];
    const c8: any = new BookChapter();
    c8.bookUrl = 'b8';
    c8.index = 0;
    c8.title = '新章';
    refreshed.push(c8);
    localChapters.set('b8', refreshed);
    bookHelpContents.set('b8#0', '新章正文');
    mkBook('b9', '本地二', '作者：丁', { origin: 'loc_book', originName: '本地2.txt',
      type: 256, totalChapterNum: 1, latestChapterTime: 10 });
    addChapters('b9', [defChapter('b9', 0, '原章', { content: '原正文' })]);
    setLastModified('b9', 20);
    localFail.add('b9');

    const rc1: number = await service.onStartCommand(startIntent('missing'), 0, 1);
    rec(s, 'rc1=' + rc1);
    flush(s);
    dumpState(s);
    const rc2: number = await service.onStartCommand(startIntent('b7'), 0, 1);
    rec(s, 'rc2=' + rc2);
    flush(s);
    dumpState(s);
    const rc3: number = await service.onStartCommand(startIntent('b8'), 0, 1);
    rec(s, 'rc3=' + rc3);
    flush(s);
    dumpState(s);
    const rc4: number = await service.onStartCommand(startIntent('b9'), 0, 1);
    rec(s, 'rc4=' + rc4);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s08 ----------------
  async function s08(): Promise<void> {
    const s: string = 's08_filename_matrix';
    resetAll();
    const env: EnvHolder = makeEnv();
    register(env);
    const b: any = mkBook('bf', '书名', '作者：作者名', { origin: 'o', originName: '源名', remark: '备注名', group: 5 });
    const bNull: any = mkBook('bn', '空备注', '作者：某', { origin: 'o2', originName: '源二', remark: null, group: 0 });
    const cases: [string, string | null][] = [
      ['默认(null)', null],
      ['默认(空)', ''],
      ['默认(空白)', '   '],
      ['{name}', '{name}'],
      ['{NAME}{Author}', '{NAME}{Author}'],
      ['{author}', '{author}'],
      ['{group}', '{group}'],
      ['{source}', '{source}'],
      ['{remark}', '{remark}'],
      ['{unknown}', '{unknown}'],
      ['{name}-{author}', '{name}-{author}'],
      ['固定', '固定'],
      ['{name}{name}', '{name}{name}'],
      ['{name}{}x', '{name}{}x'],
      ['未闭合', '{name'],
      ['尾括号', 'name}'],
      ['混合', 'a{name}b{source}c'],
    ];
    for (const item of cases) {
      rec(s, item[0] + '=' + getExportFileName(b, 'txt', item[1]));
    }
    rec(s, 'epub后缀=' + getExportFileName(b, 'epub', '{name}'));
    rec(s, '空备注=' + getExportFileName(bNull, 'txt', '{remark}|{source}'));
    const epCases: [string, string | null][] = [
      ['blank', ''],
      ['null', null],
      ['name', 'name'],
      ['author', 'author'],
      ['name+author', 'name+author'],
      ['idx', 'epubIndex'],
      ['throw', 'throw'],
      ['other', 'a/b:c'],
    ];
    const svc: any = new ExportBookService(makePorts(env));
    for (const item of epCases) {
      rec(s, 'ep:' + item[0] + '=' + svc.getEpisodeExportFileName(b, 'epub', 2, item[1]));
    }
    flush(s);
    dumpState(s);
  }

  // ---------------- s09 ----------------
  async function s09(): Promise<void> {
    const s: string = 's09_manga_export';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.settings = defaultSettings();
    env.settings.mangaExportFormat = 'cbz';
    env.settings.bookExportFileName = '{name}-{author}';
    const service: any = register(env);
    flush(s);
    mkBook('b10', '漫画', '作者：丁', { origin: 'srcM', originName: '源M',
      type: 64 | 256, totalChapterNum: 4, latestChapterTime: 10 });
    setLastModified('b10', 20);
    const rc: number = await service.onStartCommand(startIntent('b10', '/export', 'txt'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s10 ----------------
  async function s10(): Promise<void> {
    const s: string = 's10_txt_picture_and_webdav';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.settings = defaultSettings();
    env.settings.exportPictureFile = true;
    env.settings.exportToWebDav = true;
    env.settings.bookExportFileName = null;
    const service: any = register(env);
    flush(s);
    mkBook('b11', '图文书', '作者：戊', { origin: 'srcP', originName: '源P', totalChapterNum: 1 });
    const content: string = '行1<img src="p1.jpg"><img src="p1.jpg">行2\n无图<img src="p2.png">';
    const c0: any = defChapter('b11', 0, '图章', { url: 'http://img.site/a/b/ch0', content: content });
    addChapters('b11', [c0]);
    imageExists.add('b11|http://img.site/a/b/p1.jpg');
    imageBytes.set('b11|http://img.site/a/b/p1.jpg', 'P1DATA');
    const rc: number = await service.onStartCommand(startIntent('b11'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  // ---------------- s11 ----------------
  async function s11(): Promise<void> {
    const s: string = 's11_epub_translated';
    resetAll();
    const env: EnvHolder = makeEnv();
    env.targetLanguage = 'zh';
    env.translationExists.set('b12#0@zh', true);
    env.translationExists.set('b12#1@zh', false);
    env.translationContent.set('b12#0@zh', '译文甲');
    env.translationContent.set('b12#1@zh', null);
    const service: any = register(env);
    flush(s);
    mkBook('b12', '译电子', '作者：己', { origin: 'srcT', originName: '源T', intro: '简介T',
      coverUrl: 'http://cover/y.jpg', totalChapterNum: 2 });
    const c0: any = defChapter('b12', 0, '甲章', { content: '原文甲' });
    const c1: any = defChapter('b12', 1, '乙章', { content: null });
    addChapters('b12', [c0, c1]);
    const rc: number = await service.onStartCommand(startIntent('b12', '/export', 'epub'), 0, 1);
    rec(s, 'rc=' + rc);
    flush(s);
    dumpState(s);
    dumpFs(s, '/export');
  }

  await s01();
  await s02();
  await s03();
  await s04();
  await s05();
  await s06();
  await s07();
  await s08();
  await s09();
  await s10();
  await s11();

  const outPath: string = resolve(REPO, 'out/case/misc-m5b2-export/actual.json');
  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, JSON.stringify(scenarios), 'utf8');
  process.stdout.write('ok scenarios=' + scenarios.length + ' items=' +
    scenarios.reduce((a: number, s: Scenario): number => a + s.pages.length, 0) + '\n');
}

main().catch((error: any): void => {
  process.stderr.write('scenarios(misc-m5b2-export) failed: ' + (error && error.stack ? error.stack : String(error)) + '\n');
  process.exit(1);
});
