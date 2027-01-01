/**
 * 上游 api/ReaderProvider.kt（165 行）C 档转写：#679 D1（卡 #682）。
 *
 * Android ContentProvider 在本端无同名平台能力：这里保留上游 17 个 RequestCode 枚举（含顺序、
 * 16 条 URI 路由表与 SaveBookProgress 无 URI 的上游原状）、insert/delete/query/getType/update 分发，
 * 以及 SimpleCursor 的 JSON 载荷；平台侧 URI 解析与 ContentValues 以最小接口承接。
 * **C 档未验证**：无 golden、未在设备/模拟器跑过（登记见 docs/known-deviations.md）。
 */
import { ReturnData } from './ReturnData';
import { BookController } from './controller/BookController';
import { BookSourceController } from './controller/BookSourceController';
import { RssSourceController } from './controller/RssSourceController';
import { ShortCuts } from './ShortCuts';
import { Logger } from '../utils/AppLog';

export enum ReaderRequestCode {
  SaveBookSource = 0,
  SaveBookSources = 1,
  DeleteBookSources = 2,
  GetBookSource = 3,
  GetBookSources = 4,
  SaveRssSource = 5,
  SaveRssSources = 6,
  DeleteRssSources = 7,
  GetRssSource = 8,
  GetRssSources = 9,
  SaveBook = 10,
  GetBookshelf = 11,
  RefreshToc = 12,
  GetChapterList = 13,
  GetBookContent = 14,
  GetBookCover = 15,
  SaveBookProgress = 16,
}

/** Android Context 的最小承载（上游用到 applicationInfo.packageName） */
export interface ReaderProviderContext {
  packageName: string;
}

/** Android ContentValues 的最小承载（上游只取 getAsString("json")） */
export interface ReaderContentValues {
  getAsString(key: string): string | null;
}

/** Android MatrixCursor(projection, 1) 的最小承载：上游 SimpleCursor 只有 getString() 有意义 */
export class ReaderSimpleCursor {
  readonly columns: string[];
  readonly rows: string[][];

  constructor(columns: string[], initialCapacity: number) {
    this.columns = columns;
    this.rows = [];
  }

  addRow(values: string[]): void {
    this.rows.push(values);
  }

  getString(column: number): string {
    if (this.rows.length === 0 || column < 0 || column >= this.columns.length) return '';
    return this.rows[0][column];
  }
}

/** 上游 ReaderProvider.SimpleCursor：Gson().toJson(data) 落到单列 result */
export class ReaderResultCursor extends ReaderSimpleCursor {
  constructor(data: ReturnData | null) {
    super(['result'], 1);
    const payload: string = JSON.stringify(data);
    this.addRow([payload]);
  }
}

function parseUriPath(uri: string): string {
  let rest: string = uri;
  const scheme: number = rest.indexOf('://');
  if (scheme >= 0) rest = rest.substring(scheme + 3);
  const hash: number = rest.indexOf('#');
  if (hash >= 0) rest = rest.substring(0, hash);
  const q: number = rest.indexOf('?');
  if (q >= 0) rest = rest.substring(0, q);
  const slash: number = rest.indexOf('/');
  return slash >= 0 ? rest.substring(slash + 1) : '';
}

function uriGetQueryParameter(uri: string, name: string): string | null {
  const q: number = uri.indexOf('?');
  if (q < 0) return null;
  let query: string = uri.substring(q + 1);
  const hash: number = query.indexOf('#');
  if (hash >= 0) query = query.substring(0, hash);
  const parts: string[] = query.split('&');
  for (let i: number = 0; i < parts.length; i++) {
    const eq: number = parts[i].indexOf('=');
    const key: string = eq >= 0 ? parts[i].substring(0, eq) : parts[i];
    if (key === name) {
      const value: string = eq >= 0 ? parts[i].substring(eq + 1) : '';
      try {
        return decodeURIComponent(value);
      } catch (err) {
        return value;
      }
    }
  }
  return null;
}

export class ReaderProvider {
  private readonly postBodyKey: string = 'json';
  private readonly authority: string;
  private readonly routes: Map<string, ReaderRequestCode> = new Map<string, ReaderRequestCode>();

  constructor(context: ReaderProviderContext) {
    this.authority = context.packageName + '.readerProvider';
    this.routes.set(this.authority + '/bookSource/insert', ReaderRequestCode.SaveBookSource);
    this.routes.set(this.authority + '/bookSources/insert', ReaderRequestCode.SaveBookSources);
    this.routes.set(this.authority + '/bookSources/delete', ReaderRequestCode.DeleteBookSources);
    this.routes.set(this.authority + '/bookSource/query', ReaderRequestCode.GetBookSource);
    this.routes.set(this.authority + '/bookSources/query', ReaderRequestCode.GetBookSources);
    this.routes.set(this.authority + '/rssSource/insert', ReaderRequestCode.SaveRssSource);
    this.routes.set(this.authority + '/rssSources/insert', ReaderRequestCode.SaveRssSources);
    this.routes.set(this.authority + '/rssSources/delete', ReaderRequestCode.DeleteRssSources);
    this.routes.set(this.authority + '/rssSource/query', ReaderRequestCode.GetRssSource);
    this.routes.set(this.authority + '/rssSources/query', ReaderRequestCode.GetRssSources);
    this.routes.set(this.authority + '/book/insert', ReaderRequestCode.SaveBook);
    this.routes.set(this.authority + '/books/query', ReaderRequestCode.GetBookshelf);
    this.routes.set(this.authority + '/book/refreshToc/query', ReaderRequestCode.RefreshToc);
    this.routes.set(this.authority + '/book/chapter/query', ReaderRequestCode.GetChapterList);
    this.routes.set(this.authority + '/book/content/query', ReaderRequestCode.GetBookContent);
    this.routes.set(this.authority + '/book/cover/query', ReaderRequestCode.GetBookCover);
  }

  /** 上游 UriMatcher.match：先剥 scheme/query，再按 authority + path 查表（无匹配 = -1） */
  private match(uri: string): number {
    let rest: string = uri;
    const scheme: number = rest.indexOf('://');
    if (scheme >= 0) rest = rest.substring(scheme + 3);
    const hash: number = rest.indexOf('#');
    if (hash >= 0) rest = rest.substring(0, hash);
    const q: number = rest.indexOf('?');
    if (q >= 0) rest = rest.substring(0, q);
    const code: ReaderRequestCode | undefined = this.routes.get(rest);
    return code === undefined ? -1 : code;
  }

  private codeName(code: ReaderRequestCode): string {
    return ReaderRequestCode[code];
  }

  /** 上游 onCreate：context?.let { ShortCuts.buildShortCuts(context) }；返回 false */
  onCreate(shortCutContext: Object): boolean {
    ShortCuts.buildShortCuts(shortCutContext);
    return false;
  }

  /** 上游 delete：返回 0（已处理）或 -1（URI 未匹配） */
  async delete(uri: string, selection: string | null, _selectionArgs: string[] | null): Promise<number> {
    const code: number = this.match(uri);
    if (code < 0) return -1;
    const requestCode: ReaderRequestCode = code as ReaderRequestCode;
    if (requestCode === ReaderRequestCode.DeleteBookSources) {
      await BookSourceController.deleteSources(selection);
    } else if (requestCode === ReaderRequestCode.DeleteRssSources) {
      await RssSourceController.deleteSources(selection);
    } else {
      throw new Error('Unexpected value: ' + this.codeName(requestCode));
    }
    return 0;
  }

  getType(_uri: string): string {
    throw new Error('Not yet implemented');
  }

  /** 上游 insert：未匹配返回 null；匹配后按 RequestCode 调控制器，最终返回 null */
  async insert(uri: string, values: ReaderContentValues | null): Promise<string | null> {
    const code: number = this.match(uri);
    if (code < 0) return null;
    const requestCode: ReaderRequestCode = code as ReaderRequestCode;
    if (requestCode === ReaderRequestCode.SaveBookSource) {
      if (values !== null) await BookSourceController.saveSource(values.getAsString(this.postBodyKey));
    } else if (requestCode === ReaderRequestCode.SaveBookSources) {
      if (values !== null) await BookSourceController.saveSources(values.getAsString(this.postBodyKey));
    } else if (requestCode === ReaderRequestCode.SaveRssSource) {
      if (values !== null) await RssSourceController.saveSource(values.getAsString(this.postBodyKey));
    } else if (requestCode === ReaderRequestCode.SaveRssSources) {
      if (values !== null) await RssSourceController.saveSources(values.getAsString(this.postBodyKey));
    } else if (requestCode === ReaderRequestCode.SaveBook) {
      if (values !== null) await BookController.saveBook(values.getAsString(this.postBodyKey));
    } else if (requestCode === ReaderRequestCode.SaveBookProgress) {
      if (values !== null) await BookController.saveBookProgress(values.getAsString(this.postBodyKey));
    } else {
      throw new Error('Unexpected value: ' + this.codeName(requestCode));
    }
    return null;
  }

  /** 上游 query：从 uri 取 url/index/path 三参装入 Map<url>, 未匹配返回 null */
  async query(uri: string, _projection: string[] | null, _selection: string | null,
    _selectionArgs: string[] | null, _sortOrder: string | null): Promise<ReaderSimpleCursor | null> {
    const map: Map<string, string[]> = new Map<string, string[]>();
    const url: string | null = uriGetQueryParameter(uri, 'url');
    if (url !== null) map.set('url', [url]);
    const index: string | null = uriGetQueryParameter(uri, 'index');
    if (index !== null) map.set('index', [index]);
    const path: string | null = uriGetQueryParameter(uri, 'path');
    if (path !== null) map.set('path', [path]);
    const code: number = this.match(uri);
    if (code < 0) return null;
    const requestCode: ReaderRequestCode = code as ReaderRequestCode;
    if (requestCode === ReaderRequestCode.GetBookSource) {
      return new ReaderResultCursor(await BookSourceController.getSource(map));
    }
    if (requestCode === ReaderRequestCode.GetBookSources) {
      return new ReaderResultCursor(await BookSourceController.sources());
    }
    if (requestCode === ReaderRequestCode.GetRssSource) {
      return new ReaderResultCursor(await RssSourceController.getSource(map));
    }
    if (requestCode === ReaderRequestCode.GetRssSources) {
      return new ReaderResultCursor(await RssSourceController.sources());
    }
    if (requestCode === ReaderRequestCode.GetBookshelf) {
      return new ReaderResultCursor(await BookController.getBookshelf(map));
    }
    if (requestCode === ReaderRequestCode.GetBookContent) {
      return new ReaderResultCursor(await BookController.getBookContent(map));
    }
    if (requestCode === ReaderRequestCode.RefreshToc) {
      return new ReaderResultCursor(await BookController.refreshToc(map));
    }
    if (requestCode === ReaderRequestCode.GetChapterList) {
      return new ReaderResultCursor(await BookController.getChapterList(map));
    }
    if (requestCode === ReaderRequestCode.GetBookCover) {
      return new ReaderResultCursor(await BookController.getCover(map));
    }
    throw new Error('Unexpected value: ' + this.codeName(requestCode));
  }

  async update(_uri: string, _values: ReaderContentValues | null, _selection: string | null,
    _selectionArgs: string[] | null): Promise<ReaderSimpleCursor | null> {
    throw new Error('Not yet implemented');
  }
}
