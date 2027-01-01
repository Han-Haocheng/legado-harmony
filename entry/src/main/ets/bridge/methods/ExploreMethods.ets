/*
 * methods/ExploreMethods.ets —— 发现 2 点（issue #571 批 1c a 类 1 点 + 批 4a 1 点）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §发现）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `explore.kinds` | `bookSourceUrl:string, limit?,cursor?` | `{items:[ExploreKind],total,nextCursor}` | `ExploreRepositoryImpl.getSourceExploreKinds(bookSourceUrl)`（构造与调用同 `ui/main/explore/ExploreSourcePage.ets:208`） | `data/repository/ExploreRepository.kt:96-99`（getSourceExploreKinds → `source?.exploreKinds() ?: emptyList()`）+ `help/source/BookSourceExtensions.kt:52`（exploreKinds）+ `data/entities/rule/ExploreKind.kt:6-15` |
 *
 * 纯投影：只解析发现规则，不写任何数据；书源不存在按上游 `?: emptyList()` 返回空列表。
 * 行投影为 ExploreKind 全字段（8 字段），`style` 为嵌套对象（原始 field，不回落 `resolveStyle()` 的 defaultStyle）。
 *
 * ===== 批 4a 1 点（issue #571；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `explore.books` | `bookSourceUrl:string, kindUrl:string, page?:int` | 单次 RPC 按 page 分页返回 `SearchBook[]`（非流式；命中写 searchBooks 缓存） | `ExploreBooksUseCase(new ExploreRepositoryImpl(AppModule.book, AppModule.bookSourceDao, AppModule.searchBook)).execute(bookSourceUrl, kindUrl, null, page, null)`（同 `ui/main/explore/ExploreSourcePage.ets:194-196/:238` 的取页调用） | `domain/usecase/ExploreBooksUseCase.kt:1-84`（resolveRequest → gateway.exploreBooks → 命中 saveSearchBooks）+ `data/repository/ExploreRepository.kt` exploreBooks（WebBook.exploreBookSuspend → searchBookDao.insert 唯一写）+ `ui/book/explore/ExploreShowViewModel.kt` 分页加载；doc 依据 `ExploreSourcePage.ets:18-21/:193-196` |
 *
 * 批 4a 口径：`page` 缺省 1、必须为正整数；`bookSourceUrl` / `kindUrl` 必填非空。书不存在由 usecase 抛 `SourceNotFound`（上游错误原文透传为 err 信封），
 * 无发现地址抛 `NoExploreUrl`；`searchBooks` 缓存写入副作用由 usecase 的 `saveSearchBooks` 保留（books 非空才 insert）。
 * 返回行是 `data/entities/SearchBook` 全字段投影（20 字段，键名照实体）；不返回 `resolvedUrl`（ExploreResult 只取 books，Flutter 翻页按 page 递增、空数组即到底，同屏幕 `hasMore = books.length > 0`）。
 * 取消/中途停止不在本批范围（单次 RPC 返回）。
 */

import { AppModule } from '../../di/AppModule';
import { SearchBook } from '../../data/entities/SearchBook';
import { ExploreKind } from '../../data/entities/rule/ExploreKind';
import { FlexChildStyle } from '../../data/entities/rule/FlexChildStyle';
import { ExploreRepositoryImpl } from '../../data/repository/ExploreRepository';
import { ExploreBooksUseCase, ExploreResult } from '../../domain/usecase/ExploreBooksUseCase';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramInt, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

/** FlexChildStyle 全字段投影（实体 6 字段，键名即上游 Gson 键名） */
function flexChildStyleRow(style: FlexChildStyle): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('layout_flexGrow', style.layout_flexGrow);
  row.set('layout_flexShrink', style.layout_flexShrink);
  row.set('layout_alignSelf', style.layout_alignSelf);
  row.set('layout_flexBasisPercent', style.layout_flexBasisPercent);
  row.set('layout_wrapBefore', style.layout_wrapBefore);
  row.set('layout_justifySelf', style.layout_justifySelf);
  return row;
}

function exploreKindRow(kind: ExploreKind): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('title', kind.title);
  row.set('url', kind.url);
  row.set('type', kind.type);
  row.set('action', kind.action);
  row.set('chars', kind.chars);
  row.set('default', kind.default);
  row.set('viewName', kind.viewName);
  row.set('style', kind.style === null ? null : flexChildStyleRow(kind.style));
  return row;
}

async function runExploreKinds(params: BusMap): Promise<BusMap> {
  const bookSourceUrl: string = paramString(params, 'bookSourceUrl') ?? '';
  if (bookSourceUrl === '') {
    throw new Error('explore.kinds 需要 bookSourceUrl');
  }
  const repo: ExploreRepositoryImpl = new ExploreRepositoryImpl(AppModule.book, AppModule.bookSourceDao,
    AppModule.searchBook);
  const kinds: ExploreKind[] = await repo.getSourceExploreKinds(bookSourceUrl);
  const rows: Array<Object> = [];
  for (let i = 0; i < kinds.length; i++) {
    rows.push(exploreKindRow(kinds[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

// ===== 批 4a：explore.books（单次 RPC 按 page 分页返回，非流式）=====

/** data/entities/SearchBook 全字段投影（20 字段，键名照实体；kind/coverUrl/... 为可空字段） */
function searchBookRow(book: SearchBook): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', book.bookUrl);
  row.set('origin', book.origin);
  row.set('originName', book.originName);
  row.set('type', book.type);
  row.set('name', book.name);
  row.set('author', book.author);
  row.set('kind', book.kind);
  row.set('coverUrl', book.coverUrl);
  row.set('intro', book.intro);
  row.set('wordCount', book.wordCount);
  row.set('latestChapterTitle', book.latestChapterTitle);
  row.set('tocUrl', book.tocUrl);
  row.set('time', book.time);
  row.set('variable', book.variable);
  row.set('originOrder', book.originOrder);
  row.set('chapterWordCountText', book.chapterWordCountText);
  row.set('chapterWordCount', book.chapterWordCount);
  row.set('respondTime', book.respondTime);
  row.set('infoHtml', book.infoHtml);
  row.set('tocHtml', book.tocHtml);
  return row;
}

async function runExploreBooks(params: BusMap): Promise<Array<BusMap>> {
  const bookSourceUrl: string = (paramString(params, 'bookSourceUrl') ?? '').trim();
  if (bookSourceUrl === '') {
    throw new Error('explore.books 需要 bookSourceUrl');
  }
  const kindUrl: string = (paramString(params, 'kindUrl') ?? '').trim();
  if (kindUrl === '') {
    throw new Error('explore.books 需要 kindUrl');
  }
  const page: number = paramInt(params, 'page') ?? 1;
  if (page < 1 || Math.floor(page) !== page) {
    throw new Error('explore.books page 非法（需正整数）：' + String(page));
  }
  const repo: ExploreRepositoryImpl = new ExploreRepositoryImpl(AppModule.book, AppModule.bookSourceDao,
    AppModule.searchBook);
  const useCase: ExploreBooksUseCase = new ExploreBooksUseCase(repo);
  const result: ExploreResult = await useCase.execute(bookSourceUrl, kindUrl, null, page, null);
  const rows: Array<BusMap> = [];
  for (let i = 0; i < result.books.length; i++) {
    rows.push(searchBookRow(result.books[i]));
  }
  return rows;
}

class ExploreBooksHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runExploreBooks(params).then((rows: Array<BusMap>): void => { ok(rows); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ExploreKindsHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runExploreKinds(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function exploreMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'explore.kinds', params: 'bookSourceUrl:string, limit:int?, cursor:string?', returns: 'object(items:ExploreKind[],total,nextCursor)', handler: new ExploreKindsHandler() },
    { name: 'explore.books', params: 'bookSourceUrl:string, kindUrl:string, page:int?', returns: 'SearchBook[]', handler: new ExploreBooksHandler() }
  ];
}
