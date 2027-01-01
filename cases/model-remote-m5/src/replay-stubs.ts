// cases/model-remote-m5/src/replay-stubs.ts
// 重放侧边界替身（Node 跑产品 .ets 复制出的 .ts）：与 harness/Main.kt 的 Kotlin stub 同口径。
// 可证：产品 5 文件的算法面（远程书目/WebDav 编排/气泡解析/缓存执行器状态机）；
// 失效：Android/WebDav 网络/Base64/File 的真实平台行为，以及 ArkTS 运行时语义。

export class Book {
  bookUrl: string = '';
  name: string = '';
  originName: string = '';
  origin: string = '';
  author: string = '';
}

export class BookChapter {
  index: number = 0;
  title: string = '';
  isVolume: boolean = false;
  bookUrl: string = '';
  constructor(index: number = 0, title: string = '', isVolume: boolean = false, bookUrl: string = '') {
    this.index = index; this.title = title; this.isVolume = isVolume; this.bookUrl = bookUrl;
  }
}

export class BookSource {
  bookSourceUrl: string = '';
  constructor(bookSourceUrl: string = '') { this.bookSourceUrl = bookSourceUrl; }
}

export class Logger {
  static logs: string[] = [];
  static error(message: string): void { Logger.logs.push(message); }
  static info(message: string): void { Logger.logs.push(message); }
  static warn(message: string): void { Logger.logs.push(message); }
}

export class WebDavFile {
  displayName: string;
  path: string;
  size: number;
  lastModify: number;
  isDir: boolean;
  constructor(displayName: string, path: string, size: number, lastModify: number, isDir: boolean) {
    this.displayName = displayName; this.path = path; this.size = size;
    this.lastModify = lastModify; this.isDir = isDir;
  }
}

export class Authorization {
  username: string; password: string;
  constructor(username: string = '', password: string = '') { this.username = username; this.password = password; }
}

export const WebDavStubState: any = {
  makeAsDirCalls: [] as string[],
  listFilesByPath: new Map<string, WebDavFile[]>(),
  fileByPath: new Map<string, WebDavFile | null>(),
  downloadBytesByPath: new Map<string, Uint8Array>(),
  uploadContent: [] as string[],
  uploadFiles: [] as string[],
  deleteCalls: [] as string[],
  contentBytesByUri: new Map<string, Uint8Array>(),
  reset(): void {
    this.makeAsDirCalls.length = 0; this.listFilesByPath.clear(); this.fileByPath.clear();
    this.downloadBytesByPath.clear(); this.uploadContent.length = 0; this.uploadFiles.length = 0;
    this.deleteCalls.length = 0; this.contentBytesByUri.clear();
  },
};

const decoder = new TextDecoder('utf-8');

export class WebDav {
  readonly path: string;
  readonly authorization: Authorization;
  constructor(path: string, authorization: Authorization) { this.path = path; this.authorization = authorization; }
  async makeAsDir(): Promise<boolean> { WebDavStubState.makeAsDirCalls.push(this.path); return true; }
  async listFiles(): Promise<WebDavFile[]> { return WebDavStubState.listFilesByPath.get(this.path) ?? []; }
  async getWebDavFile(): Promise<WebDavFile | null> {
    return WebDavStubState.fileByPath.has(this.path) ? WebDavStubState.fileByPath.get(this.path) : null;
  }
  async download(): Promise<Uint8Array> {
    return WebDavStubState.downloadBytesByPath.get(this.path) ?? new Uint8Array(0);
  }
  async upload(bytes: Uint8Array): Promise<void> {
    WebDavStubState.uploadContent.push(this.path + '|' + decoder.decode(bytes));
  }
  async uploadFile(localPath: string): Promise<void> {
    WebDavStubState.uploadFiles.push(this.path + '|' + localPath);
  }
  async delete(): Promise<boolean> { WebDavStubState.deleteCalls.push(this.path); return true; }
}

export class BubbleSettings {
  private static forced: boolean = false;
  static get forceSoftwareParagraphBubble(): boolean { return BubbleSettings.forced; }
  static set forceSoftwareParagraphBubble(value: boolean) { BubbleSettings.forced = value; }
}

export const util: any = {
  Base64Helper: class {
    decodeSync(text: string): Uint8Array {
      const buf = Buffer.from(text, 'base64');
      return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
    }
  },
  TextDecoder: class {
    private dec: any;
    constructor(name: string = 'utf-8', options: any = undefined) {
      this.dec = new (globalThis as any).TextDecoder(name, options);
    }
    decodeToString(bytes: Uint8Array): string { return this.dec.decode(bytes); }
    static create(name: string = 'utf-8', options: any = undefined): any {
      return new util.TextDecoder(name, options);
    }
  },
};

/** 上游 model/cache/CacheDownloadRepository.ets 的替身（只读计划，不触网/不落盘） */
export class CacheTask<T> {
  private readonly block: () => Promise<T>;
  private started: Promise<T> | null = null;
  constructor(block: () => Promise<T>) { this.block = block; }
  startNow(): Promise<T> { if (this.started === null) this.started = this.block(); return this.started; }
  await(): Promise<T> { return this.startNow(); }
}

export class CoroutineStart {
  static readonly DEFAULT: string = 'DEFAULT';
  static readonly LAZY: string = 'LAZY';
}

export interface CoroutineScopeLike { readonly name: string; }
export interface CoroutineContextLike { readonly name: string; }
export interface SemaphoreLike { readonly permits: number; }
export type ProgressCallback = (completed: number, total: number) => Promise<void>;

class PendingHandle<T> {
  readonly task: CacheTask<T>;
  private resolveFn: (value: T) => void = () => {};
  private rejectFn: (error: Error) => void = () => {};
  constructor() {
    const pending: Promise<T> = new Promise<T>((resolve: (value: T) => void, reject: (error: Error) => void) => {
      this.resolveFn = resolve;
      this.rejectFn = reject;
    });
    this.task = new CacheTask<T>(() => pending);
  }
  complete(value: T): void { this.resolveFn(value); }
  fail(error: Error): void { this.rejectFn(error); }
}

export function planSuccess<T>(value: T): any { return { kind: 'success', value: value }; }
export function planFailure(error: Error): any { return { kind: 'error', error: error }; }
export function planPending(): any { return { kind: 'pending' }; }

export const FakeRepoState: any = {
  chapters: new Map<string, BookChapter>(),
  hasImage: new Set<string>(),
  hasContent: new Set<string>(),
  calls: [] as string[],
  cacheContentPlans: new Map<number, any[]>(),
  imageTaskPlans: new Map<number, any[]>(),
  imageAwaitPlans: new Map<number, any[]>(),
  downloadTaskPlans: new Map<number, any[]>(),
  downloadAwaitPlans: new Map<number, any[]>(),
  pendingImageTasks: new Map<number, PendingHandle<void>>(),
  pendingContentTasks: new Map<number, PendingHandle<string>>(),
  pendingDownloadTasks: new Map<number, PendingHandle<string>>(),
  reset(): void {
    this.chapters.clear(); this.hasImage.clear(); this.hasContent.clear(); this.calls.length = 0;
    this.cacheContentPlans.clear(); this.imageTaskPlans.clear(); this.imageAwaitPlans.clear();
    this.downloadTaskPlans.clear(); this.downloadAwaitPlans.clear();
    this.pendingImageTasks.clear(); this.pendingContentTasks.clear(); this.pendingDownloadTasks.clear();
  },
  key(bookUrl: string, index: number): string { return bookUrl + '#' + index; },
  enqueue(map: Map<number, any[]>, index: number, plan: any): void {
    const queue: any[] = map.get(index) ?? [];
    queue.push(plan);
    map.set(index, queue);
  },
  pop(map: Map<number, any[]>, index: number, fallback: any): any {
    const queue: any[] = map.get(index) ?? [];
    if (queue.length === 0) return fallback;
    return queue.shift();
  },
};

export class CacheDownloadRepository {
  async getChapter(bookUrl: string, index: number): Promise<BookChapter | null> {
    FakeRepoState.calls.push('getChapter:' + index);
    return FakeRepoState.chapters.get(FakeRepoState.key(bookUrl, index)) ?? null;
  }
  hasImageContent(book: Book, chapter: BookChapter, explicitDownload: boolean = false): boolean {
    FakeRepoState.calls.push('hasImageContent:' + chapter.index + ':' + explicitDownload);
    return FakeRepoState.hasImage.has(FakeRepoState.key(book.bookUrl, chapter.index));
  }
  hasContent(book: Book, chapter: BookChapter): boolean {
    FakeRepoState.calls.push('hasContent:' + chapter.index);
    return FakeRepoState.hasContent.has(FakeRepoState.key(book.bookUrl, chapter.index));
  }
  saveCachedImagesTask(_scope: any, _context: any, _bookSource: any, _book: any, chapter: BookChapter,
    _start: any = CoroutineStart.LAZY, _onProgress: any = null, explicitDownload: boolean = false): CacheTask<void> {
    FakeRepoState.calls.push('saveCachedImagesTask:' + chapter.index + ':' + explicitDownload);
    const plan = FakeRepoState.pop(FakeRepoState.imageTaskPlans, chapter.index, planSuccess(undefined));
    if (plan.kind === 'success') return new CacheTask<void>(async () => {});
    if (plan.kind === 'error') return new CacheTask<void>(async () => { throw plan.error; });
    const handle = new PendingHandle<void>();
    FakeRepoState.pendingImageTasks.set(chapter.index, handle);
    return handle.task;
  }
  async saveCachedImagesAwait(_bookSource: any, _book: any, chapter: BookChapter,
    _onProgress: any = null, explicitDownload: boolean = false): Promise<void> {
    FakeRepoState.calls.push('saveCachedImagesAwait:' + chapter.index + ':' + explicitDownload);
    const plan = FakeRepoState.pop(FakeRepoState.imageAwaitPlans, chapter.index, planSuccess(undefined));
    if (plan.kind === 'error') throw plan.error;
  }
  downloadContentTask(_scope: any, _bookSource: any, _book: any, chapter: BookChapter,
    _context: any, _start: any = CoroutineStart.LAZY, _executeContext: any = null, semaphore: any = null): CacheTask<string> {
    FakeRepoState.calls.push('downloadContentTask:' + chapter.index + ':' + (semaphore !== null && semaphore !== undefined));
    const plan = FakeRepoState.pop(FakeRepoState.downloadTaskPlans, chapter.index, planSuccess(''));
    if (plan.kind === 'success') return new CacheTask<string>(async () => plan.value as string);
    if (plan.kind === 'error') return new CacheTask<string>(async () => { throw plan.error; });
    const handle = new PendingHandle<string>();
    FakeRepoState.pendingDownloadTasks.set(chapter.index, handle);
    return handle.task;
  }
  cacheContentTask(_scope: any, _bookSource: any, _book: any, chapter: BookChapter,
    _context: any, _start: any = CoroutineStart.LAZY, _executeContext: any = null): CacheTask<string> {
    FakeRepoState.calls.push('cacheContentTask:' + chapter.index);
    const plan = FakeRepoState.pop(FakeRepoState.cacheContentPlans, chapter.index, planSuccess(''));
    if (plan.kind === 'success') return new CacheTask<string>(async () => plan.value as string);
    if (plan.kind === 'error') return new CacheTask<string>(async () => { throw plan.error; });
    const handle = new PendingHandle<string>();
    FakeRepoState.pendingContentTasks.set(chapter.index, handle);
    return handle.task;
  }
  async downloadContentAwait(_bookSource: any, _book: any, chapter: BookChapter): Promise<string> {
    FakeRepoState.calls.push('downloadContentAwait:' + chapter.index);
    const plan = FakeRepoState.pop(FakeRepoState.downloadAwaitPlans, chapter.index, planSuccess(''));
    if (plan.kind === 'error') throw plan.error;
    return (plan.value as string) ?? '';
  }
}
