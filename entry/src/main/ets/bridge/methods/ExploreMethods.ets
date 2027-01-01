/*
 * methods/ExploreMethods.ets —— 发现 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §发现）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `explore.kinds` | `bookSourceUrl:string, limit?,cursor?` | `{items:[ExploreKind],total,nextCursor}` | `ExploreRepositoryImpl.getSourceExploreKinds(bookSourceUrl)`（构造与调用同 `ui/main/explore/ExploreSourcePage.ets:208`） | `data/repository/ExploreRepository.kt:96-99`（getSourceExploreKinds → `source?.exploreKinds() ?: emptyList()`）+ `help/source/BookSourceExtensions.kt:52`（exploreKinds）+ `data/entities/rule/ExploreKind.kt:6-15` |
 *
 * 纯投影：只解析发现规则，不写任何数据；书源不存在按上游 `?: emptyList()` 返回空列表。
 * 行投影为 ExploreKind 全字段（8 字段），`style` 为嵌套对象（原始 field，不回落 `resolveStyle()` 的 defaultStyle）。
 */

import { AppModule } from '../../di/AppModule';
import { ExploreKind } from '../../data/entities/rule/ExploreKind';
import { FlexChildStyle } from '../../data/entities/rule/FlexChildStyle';
import { ExploreRepositoryImpl } from '../../data/repository/ExploreRepository';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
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

class ExploreKindsHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runExploreKinds(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function exploreMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'explore.kinds', params: 'bookSourceUrl:string, limit:int?, cursor:string?', returns: 'object(items:ExploreKind[],total,nextCursor)', handler: new ExploreKindsHandler() }
  ];
}
