/*
 * methods/RecordMethods.ets —— 阅读记录 3 点（issue #571 批 2，b 类组合/计算）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §阅读记录）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `record.overview` | `range?:object, limit?,cursor?` | `{items:[{bookUrl,name,totalMs,lastRead}],total,nextCursor}` | 无 range：`AppModule.readRecordRepository.getLatestReadRecords('')`；有 range：`getAllRecordDetails('')` 按 `date` 过滤后按 (bookName,bookAuthor) 聚合；两路都经 `AppModule.books.getAll()` 按 (name,author) 补 `bookUrl`（无匹配给空串） | `data/repository/ReadRecordRepository.kt:103-121`（getLatestReadRecords：跨设备同名同作者 readTime 求和、lastRead 取最大、按 lastRead 降序）+ `:127-149`（getAllRecordDetails：同名同作者同日聚合、date 降序/lastReadTime 降序）+ `data/dao/ReadRecordDao.kt:157-158`（ORDER BY lastRead DESC）+ `data/dao/ReadRecordDao.kt:254-255`（ORDER BY date DESC, lastReadTime DESC）+ `data/dao/BookDao.kt:136`（flowAll） |
 * | `record.detail` | `date:string, limit?,cursor?` | `{items:[ReadRecordDetail],total,nextCursor}` | `AppModule.readRecordRepository.getAllRecordDetails('')` 后按 `date` 精确过滤（集合已是跨设备聚合结果） | `data/repository/ReadRecordRepository.kt:127-149` + `data/dao/ReadRecordDao.kt:254-255` + `data/entities/readRecord/ReadRecordDetail.kt:10-30`（8 字段） |
 * | `record.sessions` | `date:string, limit?,cursor?` | `{items:[ReadRecordSession],total,nextCursor}` | `AppModule.readRecordRepository.getAllSessions()` 后按 `ReadRecordDate.format(startTime) === date` 过滤（同 `ui/book/readRecord/ReadRecordViewModel.ets:286` 的按起始日分组口径） | `data/repository/ReadRecordRepository.kt:151-159`（getAllSessions 跨设备去重）+ `data/dao/ReadRecordDao.kt:264-265`（ORDER BY startTime ASC）+ `data/entities/readRecord/ReadRecordSession.kt:10-38`（8 字段） |
 *
 * 口径（防第二套语义）：
 *   - 列表类统一分页信封 `{items,total,nextCursor}`（`bridge/BusPage.ets`）：limit 默认 50/上限 200，cursor 为
 *     不透明 `offset:<n>`；坏 cursor fail-closed 抛错。相对 doc 的裸数组为统一扩展。
 *   - `record.overview` 的 `range` 为 `{start?:string, end?:string}`，date 均为本地日 `yyyy-MM-dd`（闭区间，
 *     `ReadRecordDate.isValid` 校验；缺省一侧不限，两侧都缺省视作无 range）。有 range 时 `totalMs` = 区间内
 *     日明细 `readTime` 之和、`lastRead` = 区间内明细 `lastReadTime` 最大值（同上游周期统计按 detail 取数口径），
 *     不读全时段汇总列；无 range 时直接取 `getLatestReadRecords` 的聚合记录。非 map/非法日期/start>end fail-closed 抛错。
 *   - `record.detail` / `record.sessions` 的 `date` 必填且须为合法 `yyyy-MM-dd`，否则抛错；行投影为实体全部字段。
 *   - `record.sessions` 日归属按 `startTime` 的本地日（与阅读记录页 `ReadRecordViewModel.ets:286` 同口径），
 *     不按跨午夜时段拆分。
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { ReadRecord } from '../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../data/entities/ReadRecordDetail';
import { ReadRecordSession } from '../../data/entities/ReadRecordSession';
import { ReadRecordRepository } from '../../data/repository/ReadRecordRepository';
import { ReadRecordDate } from '../../ui/book/readRecord/ReadRecordModels';
import { arktsCodeOf, asBusMap, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

const BOOK_KEY_SEP: string = String.fromCharCode(1);

class OverviewAggregate {
  bookName: string;
  bookAuthor: string;
  totalMs: number;
  lastRead: number;

  constructor(bookName: string, bookAuthor: string, totalMs: number, lastRead: number) {
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.totalMs = totalMs;
    this.lastRead = lastRead;
  }
}

class OverviewRange {
  start: string;
  end: string;

  constructor(start: string, end: string) {
    this.start = start;
    this.end = end;
  }
}

function parseOverviewRange(params: BusMap): OverviewRange | null {
  if (!params.has('range')) {
    return null;
  }
  const raw: Object | null | undefined = params.get('range');
  if (raw === null || raw === undefined) {
    return null;
  }
  const range: BusMap | null = asBusMap(raw);
  if (range === null) {
    throw new Error('record.overview range 需为 object');
  }
  const start: string = paramString(range, 'start') ?? '';
  const end: string = paramString(range, 'end') ?? '';
  if (start === '' && end === '') {
    return null;
  }
  if (start !== '' && !ReadRecordDate.isValid(start)) {
    throw new Error('record.overview range.start 需为 yyyy-MM-dd：' + start);
  }
  if (end !== '' && !ReadRecordDate.isValid(end)) {
    throw new Error('record.overview range.end 需为 yyyy-MM-dd：' + end);
  }
  if (start !== '' && end !== '' && start > end) {
    throw new Error('record.overview range.start 晚于 range.end：' + start + ' > ' + end);
  }
  return new OverviewRange(start, end);
}

function requireDate(params: BusMap, method: string): string {
  const date: string = paramString(params, 'date') ?? '';
  if (date === '') {
    throw new Error(method + ' 需要 date');
  }
  if (!ReadRecordDate.isValid(date)) {
    throw new Error(method + ' date 需为 yyyy-MM-dd：' + date);
  }
  return date;
}

function recordDetailRow(detail: ReadRecordDetail): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('deviceId', detail.deviceId);
  row.set('bookName', detail.bookName);
  row.set('bookAuthor', detail.bookAuthor);
  row.set('date', detail.date);
  row.set('readTime', detail.readTime);
  row.set('readWords', detail.readWords);
  row.set('firstReadTime', detail.firstReadTime);
  row.set('lastReadTime', detail.lastReadTime);
  return row;
}

function recordSessionRow(session: ReadRecordSession): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', session.id);
  row.set('deviceId', session.deviceId);
  row.set('bookName', session.bookName);
  row.set('bookAuthor', session.bookAuthor);
  row.set('bookUrl', session.bookUrl);
  row.set('startTime', session.startTime);
  row.set('endTime', session.endTime);
  row.set('words', session.words);
  return row;
}

async function runRecordOverview(params: BusMap): Promise<BusMap> {
  const range: OverviewRange | null = parseOverviewRange(params);
  const repo: ReadRecordRepository = AppModule.readRecordRepository;
  const books: Book[] = await AppModule.books.getAll();
  const urlByKey: Map<string, string> = new Map<string, string>();
  for (let i = 0; i < books.length; i++) {
    const book: Book = books[i];
    const key: string = book.name + BOOK_KEY_SEP + book.author;
    if (!urlByKey.has(key)) {
      urlByKey.set(key, book.bookUrl);
    }
  }
  const aggregates: OverviewAggregate[] = [];
  if (range === null) {
    const records: ReadRecord[] = await repo.getLatestReadRecords('');
    for (let i = 0; i < records.length; i++) {
      const record: ReadRecord = records[i];
      aggregates.push(new OverviewAggregate(record.bookName, record.bookAuthor, record.readTime, record.lastRead));
    }
  } else {
    const details: ReadRecordDetail[] = await repo.getAllRecordDetails('');
    const byKey: Map<string, OverviewAggregate> = new Map<string, OverviewAggregate>();
    for (let i = 0; i < details.length; i++) {
      const detail: ReadRecordDetail = details[i];
      if (range.start !== '' && detail.date < range.start) {
        continue;
      }
      if (range.end !== '' && detail.date > range.end) {
        continue;
      }
      const key: string = detail.bookName + BOOK_KEY_SEP + detail.bookAuthor;
      let item: OverviewAggregate | undefined = byKey.get(key);
      if (item === undefined) {
        item = new OverviewAggregate(detail.bookName, detail.bookAuthor, 0, 0);
        byKey.set(key, item);
      }
      item.totalMs += detail.readTime;
      if (detail.lastReadTime > item.lastRead) {
        item.lastRead = detail.lastReadTime;
      }
    }
    byKey.forEach((item: OverviewAggregate): void => { aggregates.push(item); });
    aggregates.sort((a: OverviewAggregate, b: OverviewAggregate): number => b.lastRead - a.lastRead);
  }
  const rows: Array<Object> = [];
  for (let i = 0; i < aggregates.length; i++) {
    const item: OverviewAggregate = aggregates[i];
    const row: BusMap = new Map<string, Object | null>();
    const key: string = item.bookName + BOOK_KEY_SEP + item.bookAuthor;
    row.set('bookUrl', urlByKey.get(key) ?? '');
    row.set('name', item.bookName);
    row.set('totalMs', item.totalMs);
    row.set('lastRead', item.lastRead);
    rows.push(row);
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runRecordDetail(params: BusMap): Promise<BusMap> {
  const date: string = requireDate(params, 'record.detail');
  const details: ReadRecordDetail[] = await AppModule.readRecordRepository.getAllRecordDetails('');
  const rows: Array<Object> = [];
  for (let i = 0; i < details.length; i++) {
    if (details[i].date === date) {
      rows.push(recordDetailRow(details[i]));
    }
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runRecordSessions(params: BusMap): Promise<BusMap> {
  const date: string = requireDate(params, 'record.sessions');
  const sessions: ReadRecordSession[] = await AppModule.readRecordRepository.getAllSessions();
  const rows: Array<Object> = [];
  for (let i = 0; i < sessions.length; i++) {
    if (ReadRecordDate.format(sessions[i].startTime) === date) {
      rows.push(recordSessionRow(sessions[i]));
    }
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class RecordOverviewHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRecordOverview(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RecordDetailHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRecordDetail(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RecordSessionsHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRecordSessions(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function recordMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'record.overview', params: 'range:object?, limit:int?, cursor:string?', returns: 'object(items:object(bookUrl,name,totalMs,lastRead)[],total,nextCursor)', handler: new RecordOverviewHandler() },
    { name: 'record.detail', params: 'date:string, limit:int?, cursor:string?', returns: 'object(items:ReadRecordDetail[],total,nextCursor)', handler: new RecordDetailHandler() },
    { name: 'record.sessions', params: 'date:string, limit:int?, cursor:string?', returns: 'object(items:ReadRecordSession[],total,nextCursor)', handler: new RecordSessionsHandler() }
  ];
}
