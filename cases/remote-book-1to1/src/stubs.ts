// cases/remote-book-1to1/src/stubs.ts —— Node 重放边界替身（仅在 .tmp/tree/__replay__ 里被 import）。
// 可证范围 / 失效范围见 README「平台替身登记」：只覆盖本 case 断言路径，不伪造网络/落库。

export const WebDavStubState = {
  calls: [] as string[],
  checkResult: true,
  failMakeAsDirOn: null as string | null,
  failCheck: false,
  listFilesResult: [] as unknown[],
  webDavFile: null as unknown,
  downloadResult: new Uint8Array(0),
  uploaded: [] as string[],
  deleted: [] as string[],
  reset(): void {
    WebDavStubState.calls = [];
    WebDavStubState.checkResult = true;
    WebDavStubState.failMakeAsDirOn = null;
    WebDavStubState.failCheck = false;
    WebDavStubState.listFilesResult = [];
    WebDavStubState.webDavFile = null;
    WebDavStubState.downloadResult = new Uint8Array(0);
    WebDavStubState.uploaded = [];
    WebDavStubState.deleted = [];
  },
};

export class WebDav {
  path: string;
  authorization: unknown;
  constructor(path: string, authorization: unknown) {
    this.path = path;
    this.authorization = authorization;
  }
  async check(): Promise<boolean> {
    WebDavStubState.calls.push('check:' + this.path);
    if (WebDavStubState.failCheck) throw new Error('check failed: ' + this.path);
    return WebDavStubState.checkResult;
  }
  async makeAsDir(): Promise<boolean> {
    WebDavStubState.calls.push('makeAsDir:' + this.path);
    if (WebDavStubState.failMakeAsDirOn !== null && this.path.indexOf(WebDavStubState.failMakeAsDirOn) >= 0) {
      throw new Error('MKCOL failed: ' + this.path);
    }
    return true;
  }
  async listFiles(): Promise<unknown[]> {
    WebDavStubState.calls.push('listFiles:' + this.path);
    return WebDavStubState.listFilesResult;
  }
  async getWebDavFile(): Promise<unknown> {
    WebDavStubState.calls.push('getWebDavFile:' + this.path);
    return WebDavStubState.webDavFile;
  }
  async exists(): Promise<boolean> { return true; }
  async download(): Promise<Uint8Array> {
    WebDavStubState.calls.push('download:' + this.path);
    return WebDavStubState.downloadResult;
  }
  async upload(_bytes: Uint8Array, _contentType?: string): Promise<void> {
    WebDavStubState.calls.push('upload:' + this.path);
    WebDavStubState.uploaded.push(this.path);
  }
  async uploadFile(localPath: string): Promise<void> {
    WebDavStubState.calls.push('uploadFile:' + this.path + '|' + localPath);
    WebDavStubState.uploaded.push(this.path);
  }
  async delete(): Promise<void> {
    WebDavStubState.calls.push('delete:' + this.path);
    WebDavStubState.deleted.push(this.path);
  }
  async downloadTo(_savedPath: string, _replaceExisting: boolean): Promise<void> {
    WebDavStubState.calls.push('downloadTo:' + this.path);
  }
}

export class WebDavFile {
  displayName: string;
  path: string;
  size: number;
  lastModify: number;
  contentType: string;
  constructor(displayName: string, path: string, size: number, lastModify: number, contentType = 'folder') {
    this.displayName = displayName;
    this.path = path;
    this.size = size;
    this.lastModify = lastModify;
    this.contentType = contentType;
  }
  get isDir(): boolean { return this.contentType === 'folder'; }
}

export class WebDavException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'WebDavException';
  }
}

export class ObjectNotFoundException extends Error {}

export class Book {
  bookUrl: string = '';
  origin: string = '';
  originName: string = '';
  name: string = '';
  author: string = '';
  type: number = 0;
  lastCheckTime: number = 0;
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  order: number = 0;
  group: number = 0;
  constructor(bookUrl = '', origin = '') {
    this.bookUrl = bookUrl;
    this.origin = origin;
  }
}

export class BookSource {
  header: string | null = null;
  bookSourceUrl: string = '';
  bookSourceName: string = '';
  enabledCookieJar: boolean = false;
  jsLib: string | null = null;
  getVariable(): string { return ''; }
}

export class BookChapter {
  index: number = 0;
  title: string = '';
  url: string = '';
}

export class RuleData {
  variableMap: Map<string, string> = new Map<string, string>();
}

export class UnsupportedRuleModeException extends Error {
  constructor(mode: string, detail: string) {
    super(mode + ' ' + detail);
    this.name = 'UnsupportedRuleModeException';
  }
}

export class BookProgress {
  name: string = '';
  author: string = '';
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durChapterTime: number = 0;
  durChapterTitle: string | null = null;
}

export class BackupSettings {
  webDavUrl: string = '';
  webDavAccount: string = '';
  webDavPassword: string = '';
  webDavDir: string = '';
  syncBookProgress: boolean = false;
}

export class BackupSettingsGateway {
  currentSettings: BackupSettings = new BackupSettings();
}

export class ServerDao {}

export class AppConst {
  static readonly DEFAULT_WEBDAV_ID: number = -1;
}

export function pathOf(uri: string): string {
  if (uri.indexOf('file://') === 0) return uri.substring('file://'.length);
  return uri;
}

export function getAbsoluteURL(baseURL: string | null, relativePath: string): string {
  if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(relativePath)) return relativePath;
  if (baseURL === null || baseURL === '' || relativePath === '') return relativePath;
  try {
    const base = baseURL.endsWith('/') ? baseURL : baseURL + '/';
    return new URL(relativePath, base).toString();
  } catch (e) {
    return relativePath;
  }
}

export class CookieManager {
  static readonly cookieJarHeader: string = 'CookieJar';
  static loadRequest(..._args: unknown[]): void {}
}

export class HttpHelper {
  static okHttpClient(): unknown { return {}; }
}

export class OkHttpClient {
  async newCall(): Promise<unknown> { return {}; }
}

export class RequestBuilder {
  url(_u: string): RequestBuilder { return this; }
  post(_b: unknown): RequestBuilder { return this; }
  get(): RequestBuilder { return this; }
  head(): RequestBuilder { return this; }
  header(_k: string, _v: string): RequestBuilder { return this; }
  build(): unknown { return {}; }
}

export class RequestBody {
  static create(_ct: string, _body: string): RequestBody { return new RequestBody(); }
  static createForm(_ct: string, _body: string): RequestBody { return new RequestBody(); }
}

export class MediaType {
  static parse(_s: string): MediaType { return new MediaType(); }
}

export class RequestMethod {
  static readonly GET: string = 'GET';
  static readonly POST: string = 'POST';
  static readonly HEAD: string = 'HEAD';
}

export class StrResponse {
  body: string = '';
  statusCode: number = 200;
  static fromUrl(_url: string, _detail: string): StrResponse { return new StrResponse(); }
}

export function addHeaders(_builder: unknown, _headers: Record<string, string>): void {}
export async function newCallStrResponse(_client: unknown, _retry: number, _builder: unknown): Promise<StrResponse> {
  return new StrResponse();
}
export async function postForm(_client: unknown, _url: string, _fields: string, _charset: string): Promise<StrResponse> {
  return new StrResponse();
}
export async function postJson(_client: unknown, _url: string, _json: string): Promise<StrResponse> {
  return new StrResponse();
}

export class SourceScopeEvaluator {
  static evalSourceJs(..._args: unknown[]): unknown { return null; }
}

export function evalBindingsJson(..._args: unknown[]): string { return '{}'; }

export class Logger {
  static info(_m: string): void {}
  static warn(_m: string): void {}
  static error(_m: string): void {}
}

export class UrlUtil {
  static replaceReservedChar(value: string): string { return value; }
}

export class AlphanumComparator {
  static compare(a: string, b: string): number { return a < b ? -1 : a > b ? 1 : 0; }
}

export const common = {};

export class FileUtils {
  static delete(_path: string): void {}
  static writeBytes(_path: string, _bytes: Uint8Array): void {}
}

export class ZipUtils {
  static async unZipToPath(_zip: string, _dest: string): Promise<void> {}
}

export class Backup {
  static zipFilePath(_context: unknown): string { return '/tmp/tmp_backup.zip'; }
  static backupPath(_context: unknown): string { return '/tmp/backup'; }
  static async writeLastBackup(_time: number): Promise<void> {}
}

export class BackupRestoreLock {
  static async withLock<T>(action: () => Promise<T>): Promise<T> { return await action(); }
}

export class Restore {
  static async restoreUnzipped(_path: string): Promise<void> {}
}

export class BookGroup {
  groupId: number = 0;
  groupName: string = '';
}

export class TagGroupRule {
  id: number = 0;
  name: string = '';
}

export class BookDao {}
export class BookGroupDao {}
export class ConvertUtils {}
export class FileDoc {}

export const AppPattern = {
  bookFileRegex: /\.[a-zA-Z0-9]+$/,
  archiveFileRegex: /\.(zip|rar|7z)$/i,
};

export function md5Encode16(_s: string): string { return ''; }
export function compileRuleRegex(_s: string): RegExp { return /x/; }
export function hasMatch(_re: RegExp, _s: string): boolean { return false; }
export function distinctStrings(values: string[]): string[] { return Array.from(new Set(values)); }
export function endsWithIgnoreCase(value: string, suffix: string): boolean {
  return value.toLowerCase().endsWith(suffix.toLowerCase());
}
export function isBlank(value: string): boolean { return value.trim().length === 0; }
export function matchesRegex(pattern: RegExp, value: string): boolean { return pattern.test(value); }
export function splitNotBlank(value: string, _sep?: string): string[] {
  return value.split(',').map((s) => s.trim()).filter((s) => s.length > 0);
}
export function trimJava(value: string): string { return value.trim(); }
