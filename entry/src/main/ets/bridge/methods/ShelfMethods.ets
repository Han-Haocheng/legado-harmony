/*
 * methods/ShelfMethods.ets —— 书架 8 点（shelf.listBooks…shelf.groups.assign）。
 *
 * 薄适配：只做「参数 -> repository 调用 -> 信封投影」；业务逻辑在 data/ 与 domain/ 里，不在本文件。
 *
 * 例外一处（issue #511 事件链收口）：`shelf.upReadProgress` 落库成功后再投一次既有的主界面通知通道
 * （上游 EventBus.NOTIFY_MAIN，见该函数内注释）——书架数据已变，Flutter 书架页要靠它重拉。
 *
 * 行投影（#785-b / issue #789 投影扩展；`shelf.listBooks` / `shelf.getBook` / `shelf.updateBook` 共用 `bookRow`，12 字段）：
 *   bookUrl/name/author/coverUrl/latestChapterTitle/durChapterIndex/durChapterPos/group/type/
 *   customCoverUrl/totalChapterNum/lastCheckCount（后三字段直取 Book 实体同名字段；totalChapterNum/lastCheckCount 供书架角标，unblocks #377）。
 * `applyBookPatch` 补 `customCoverUrl` 写路径（语义同 customTag/customIntro：paramString 缺失/null 落 null）。
 * 上游依据：`data/entities/Book.kt:68`（customCoverUrl）/`:100`（lastCheckCount）/`:103`（totalChapterNum）；Flutter 消费点
 * `flutter_module/lib/pages/book_info_edit_page.dart:5-7,32-48`、`book_manage_page.dart:61,101`。
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookGroup } from '../../data/entities/BookGroup';
import { SearchBook } from '../../data/entities/SearchBook';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { writeReadProgress } from '../ProgressWrite';
import { asBusMap, arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramInt, paramString, paramStringArray } from '../BusSpec';

function bookRow(book: Book): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', book.bookUrl);
  row.set('name', book.name);
  row.set('author', book.author);
  row.set('coverUrl', book.coverUrl);
  row.set('latestChapterTitle', book.latestChapterTitle);
  row.set('durChapterIndex', book.durChapterIndex);
  row.set('durChapterPos', book.durChapterPos);
  row.set('group', book.group);
  row.set('type', book.type);
  row.set('customCoverUrl', book.customCoverUrl);
  row.set('totalChapterNum', book.totalChapterNum);
  row.set('lastCheckCount', book.lastCheckCount);
  return row;
}

function groupRow(group: BookGroup): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('groupId', group.groupId);
  row.set('groupName', group.groupName);
  row.set('order', group.order);
  row.set('show', group.show);
  row.set('isPrivate', group.isPrivate);
  return row;
}

function matches(book: Book, filter: BusMap): boolean {
  const group: number | null = paramInt(filter, 'group');
  if (group !== null && book.group !== group) {
    return false;
  }
  const type: number | null = paramInt(filter, 'type');
  if (type !== null && book.type !== type) {
    return false;
  }
  const nameLike: string | null = paramString(filter, 'nameLike');
  if (nameLike !== null && book.name.indexOf(nameLike) < 0) {
    return false;
  }
  const authorLike: string | null = paramString(filter, 'authorLike');
  if (authorLike !== null && book.author.indexOf(authorLike) < 0) {
    return false;
  }
  return true;
}

function sortBooks(books: Book[], sort: BusMap): Book[] {
  const key: string = paramString(sort, 'key') ?? 'order';
  const desc: boolean = (paramString(sort, 'order') ?? 'asc') === 'desc';
  const copy: Book[] = books.slice();
  copy.sort((a: Book, b: Book): number => {
    let cmp: number = 0;
    if (key === 'name') {
      cmp = a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
    } else if (key === 'durChapterTime') {
      cmp = a.durChapterTime - b.durChapterTime;
    } else {
      cmp = a.order - b.order;
    }
    return desc ? -cmp : cmp;
  });
  return copy;
}

async function listBooks(params: BusMap): Promise<Object> {
  const books: Book[] = await AppModule.books.getAll();
  const filter: BusMap | null = asBusMap(params.get('filter'));
  const sort: BusMap | null = asBusMap(params.get('sort'));
  const kept: Book[] = [];
  for (let i = 0; i < books.length; i++) {
    const book: Book = books[i];
    if (filter === null || matches(book, filter)) {
      kept.push(book);
    }
  }
  const ordered: Book[] = sort === null ? kept : sortBooks(kept, sort);
  const rows: Array<BusMap> = [];
  for (let i = 0; i < ordered.length; i++) {
    rows.push(bookRow(ordered[i]));
  }
  return rows as Object;
}

async function getBook(bookUrl: string): Promise<BusMap | null> {
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  return book === null ? null : bookRow(book);
}

function applyBookPatch(book: Book, patch: BusMap): void {
  if (patch.has('name')) {
    book.name = paramString(patch, 'name') ?? book.name;
  }
  if (patch.has('author')) {
    book.author = paramString(patch, 'author') ?? book.author;
  }
  if (patch.has('coverUrl')) {
    book.coverUrl = paramString(patch, 'coverUrl');
  }
  if (patch.has('latestChapterTitle')) {
    book.latestChapterTitle = paramString(patch, 'latestChapterTitle');
  }
  if (patch.has('durChapterIndex')) {
    book.durChapterIndex = paramInt(patch, 'durChapterIndex') ?? book.durChapterIndex;
  }
  if (patch.has('durChapterPos')) {
    book.durChapterPos = paramInt(patch, 'durChapterPos') ?? book.durChapterPos;
  }
  if (patch.has('durChapterTitle')) {
    book.durChapterTitle = paramString(patch, 'durChapterTitle');
  }
  if (patch.has('group')) {
    book.group = paramInt(patch, 'group') ?? book.group;
  }
  if (patch.has('type')) {
    book.type = paramInt(patch, 'type') ?? book.type;
  }
  if (patch.has('order')) {
    book.order = paramInt(patch, 'order') ?? book.order;
  }
  if (patch.has('origin')) {
    book.origin = paramString(patch, 'origin') ?? book.origin;
  }
  if (patch.has('originName')) {
    book.originName = paramString(patch, 'originName') ?? book.originName;
  }
  if (patch.has('tocUrl')) {
    book.tocUrl = paramString(patch, 'tocUrl') ?? book.tocUrl;
  }
  if (patch.has('customTag')) {
    book.customTag = paramString(patch, 'customTag');
  }
  if (patch.has('kind')) {
    book.kind = paramString(patch, 'kind');
  }
  if (patch.has('customIntro')) {
    book.customIntro = paramString(patch, 'customIntro');
  }
  if (patch.has('customCoverUrl')) {
    book.customCoverUrl = paramString(patch, 'customCoverUrl');
  }
  if (patch.has('remark')) {
    book.remark = paramString(patch, 'remark');
  }
  if (patch.has('charset')) {
    book.charset = paramString(patch, 'charset');
  }
  if (patch.has('isPrivate')) {
    const isPrivate: string | null = paramString(patch, 'isPrivate');
    if (isPrivate === 'true' || isPrivate === 'false') {
      book.isPrivate = isPrivate === 'true';
    }
  }
}

async function removeBooks(bookUrls: string[]): Promise<Object> {
  const removed: string[] = [];
  for (let i = 0; i < bookUrls.length; i++) {
    const bookUrl: string = bookUrls[i];
    await AppModule.books.delete(bookUrl);
    removed.push(bookUrl);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('removed', removed);
  return payload;
}

async function addBook(params: BusMap): Promise<Object> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const name: string = paramString(params, 'name') ?? '';
  const author: string = paramString(params, 'author') ?? '';
  const existing: Book | null = await AppModule.books.getBook(bookUrl);
  if (existing !== null) {
    const payload: BusMap = new Map<string, Object | null>();
    payload.set('bookUrl', bookUrl);
    payload.set('inserted', false);
    payload.set('reason', 'alreadyOnShelf');
    return payload;
  }
  const search: SearchBook = new SearchBook();
  search.bookUrl = bookUrl;
  search.name = name;
  search.author = author;
  if (bookUrl.indexOf('/') >= 0 && bookUrl.indexOf('://') < 0) {
    search.origin = 'local';
    search.originName = name;
  }
  const book: Book = search.toBook();
  book.order = await AppModule.books.getMinOrder() - 1;
  await AppModule.books.insert(book);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', book.bookUrl);
  payload.set('inserted', true);
  payload.set('order', book.order);
  return payload;
}

async function upReadProgress(params: BusMap): Promise<Object> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const index: number = paramInt(params, 'index') ?? 0;
  const pos: number = paramInt(params, 'pos') ?? 0;
  const title: string | null = paramString(params, 'title');
  // 落库 + 主界面通知走**同一实现**（ProgressWrite.writeReadProgress，issue #537 起单一落库点）：
  // 上游 EventBus.kt:19 NOTIFY_MAIN 的「数据已变 -> 通知主界面」语义，见 bridge/ProgressWrite.ets 头注释。
  await writeReadProgress(bookUrl, index, pos, title);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('index', index);
  payload.set('pos', pos);
  return payload;
}

async function listGroups(): Promise<Object> {
  const groups: BookGroup[] = await AppModule.bookGroupRepository.flowAll();
  const rows: Array<BusMap> = [];
  for (let i = 0; i < groups.length; i++) {
    rows.push(groupRow(groups[i]));
  }
  return rows as Object;
}

async function assignGroup(params: BusMap): Promise<Object> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const groupId: number = paramInt(params, 'groupId') ?? 0;
  await AppModule.bookGroups.moveBook(bookUrl, groupId);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('groupId', groupId);
  return payload;
}

class ShelfListBooksHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    listBooks(params).then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfGetBookHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    getBook(paramString(params, 'bookUrl') ?? '').then((row: BusMap | null): void => {
      if (row === null) {
        err('BUS_BOOK_NOT_FOUND', '书籍不存在', null);
        return;
      }
      ok(row);
    }).catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

async function updateBook(patch: BusMap): Promise<BusMap | null> {
  const bookUrl: string = paramString(patch, 'bookUrl') ?? '';
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    return null;
  }
  applyBookPatch(book, patch);
  await AppModule.books.update(book);
  return bookRow(book);
}

class ShelfUpdateBookHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const patch: BusMap | null = asBusMap(params.get('patch'));
    if (patch === null) {
      err('BUS_BAD_REQUEST', 'shelf.updateBook 需要 patch 为 Map', null);
      return;
    }
    updateBook(patch).then((row: BusMap | null): void => {
      if (row === null) {
        err('BUS_BOOK_NOT_FOUND', '书籍不存在：' + (paramString(patch, 'bookUrl') ?? ''), null);
        return;
      }
      ok(row);
    }).catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfRemoveBooksHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const bookUrls: string[] = paramStringArray(params, 'bookUrls');
    removeBooks(bookUrls).then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfAddBookHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    addBook(params).then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfUpReadProgressHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    upReadProgress(params).then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfGroupsListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    listGroups().then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ShelfGroupsAssignHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    assignGroup(params).then((payload: Object): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

export function shelfMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'shelf.listBooks', params: 'filter:object?, sort:object?', returns: 'Book[]', handler: new ShelfListBooksHandler() },
    { name: 'shelf.getBook', params: 'bookUrl:string', returns: 'Book', handler: new ShelfGetBookHandler() },
    { name: 'shelf.updateBook', params: 'patch:object(含 bookUrl)', returns: 'Book', handler: new ShelfUpdateBookHandler() },
    { name: 'shelf.removeBooks', params: 'bookUrls:string[]', returns: 'object(removed)', handler: new ShelfRemoveBooksHandler() },
    { name: 'shelf.addBook', params: 'name:string, author:string, bookUrl:string', returns: 'object(bookUrl,inserted,order)', handler: new ShelfAddBookHandler() },
    { name: 'shelf.upReadProgress', params: 'bookUrl:string, index:int, pos:int, title?:string', returns: 'object(bookUrl,index,pos)', handler: new ShelfUpReadProgressHandler() },
    { name: 'shelf.groups.list', params: '', returns: 'BookGroup[]', handler: new ShelfGroupsListHandler() },
    { name: 'shelf.groups.assign', params: 'bookUrl:string, groupId:int', returns: 'object(bookUrl,groupId)', handler: new ShelfGroupsAssignHandler() },
  ];
}
