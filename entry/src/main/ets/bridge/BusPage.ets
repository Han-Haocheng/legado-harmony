/*
 * BusPage.ets —— 列表类契约的**统一分页信封**（issue #571 批 1a 口径）。
 *
 * 信封：`{items, total, nextCursor}`；`limit` 默认 50、上限 200；`cursor` 是**不透明串** `offset:<n>`
 * （Dart 侧原样回传，不解析），`nextCursor=null` 表示已到末页。
 *
 * 为什么单独一份：批 1a 有 16 条列表/投影方法，分页语义必须单源（AGENTS §5.1 禁并行两套）。
 */

import { asBusMap, BusMap, paramInt, paramString } from './BusSpec';

export interface PageQuery {
  offset: number;
  limit: number;
}

const DEFAULT_LIMIT: number = 50;
const MAX_LIMIT: number = 200;
const CURSOR_PREFIX: string = 'offset:';

function parseOffset(text: string): number {
  let value: number = 0;
  if (text.length === 0) {
    throw new Error('cursor 非法：空串');
  }
  for (let i = 0; i < text.length; i++) {
    const digit: number = text.charCodeAt(i) - 48;
    if (digit < 0 || digit > 9) {
      throw new Error('cursor 非法（应由 nextCursor 原样回传）：' + text);
    }
    value = value * 10 + digit;
  }
  return value;
}

/** 解析 limit/cursor（fail-closed：坏 cursor 直接抛，不静默从头开始） */
export function pageQueryOf(params: BusMap): PageQuery {
  let limit: number = paramInt(params, 'limit') ?? DEFAULT_LIMIT;
  if (limit <= 0) {
    limit = DEFAULT_LIMIT;
  }
  if (limit > MAX_LIMIT) {
    limit = MAX_LIMIT;
  }
  let offset: number = 0;
  const cursor: string | null = paramString(params, 'cursor');
  if (cursor !== null && cursor !== '') {
    if (cursor.indexOf(CURSOR_PREFIX) !== 0) {
      throw new Error('cursor 非法（应由 nextCursor 原样回传）：' + cursor);
    }
    offset = parseOffset(cursor.slice(CURSOR_PREFIX.length));
  }
  const query: PageQuery = { offset: offset, limit: limit };
  return query;
}

/** 切页（total 传全量长度；调用方先排序再切） */
export function pageSlice(rows: Array<Object>, query: PageQuery): Array<Object> {
  return rows.slice(query.offset, query.offset + query.limit);
}

/**
 * filter:object 的布尔/字符串取值（批 1a 的 `filter:{enabled?,group?,searchKey?}` 统一入口）。
 * 只做类型判断；字段不存在返回 null（= 不过滤），类型不符返回 null 并由调用方决定是否报错。
 */
export function filterBool(params: BusMap, key: string): boolean | null {
  const filter: BusMap | null = asBusMap(params.get('filter'));
  if (filter === null) {
    return null;
  }
  const value: Object | null | undefined = filter.get(key);
  return typeof value === 'boolean' ? value : null;
}

export function filterString(params: BusMap, key: string): string | null {
  const filter: BusMap | null = asBusMap(params.get('filter'));
  if (filter === null) {
    return null;
  }
  const value: Object | null | undefined = filter.get(key);
  return typeof value === 'string' && value !== '' ? value : null;
}

/** 统一列表信封 */
export function pagePayload(items: Array<Object>, total: number, query: PageQuery): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  const end: number = query.offset + items.length;
  payload.set('items', items);
  payload.set('total', total);
  payload.set('nextCursor', end < total ? CURSOR_PREFIX + end : null);
  return payload;
}
