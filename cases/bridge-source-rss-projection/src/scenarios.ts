// cases/bridge-source-rss-projection/src/scenarios.ts —— stages[1]：重放产品 .ets（prepare 复制为 .ts）+ 契约断言。
// 被测真身：SourceMethods.ets / RssMethods.ets（行投影）+ BookSource/RssSource/RssArticle 实体 + BusSpec/BusPage；
// 边界替身：AppModule（DAO/仓储内存表）、RssModule（sources/articles 内存表）、BookSourceImport/RssSourceEditRepository/
// RssSourceJson/RuleSub 等非被测依赖；输出页格式由 pages.ts 定义（与 golden-gen.ts 共用）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import * as fixtures from './fixtures.ts';
import { buildSourceGetFull, buildSourceGetNull, buildSourceList, buildSourceListQueries,
  buildRssSourceGetFull, buildRssSourceGetNull, buildRssSourceList, buildRssSourceListQueries,
  buildRssArticleFull, buildRssArticleQueries, buildAliases, buildCounts } from './pages.ts';
import type { ScenarioOut } from './flatten.ts';
import type { QueryResult, ArticleQueryResult } from './pages.ts';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

function treeUrl(rel: string): string {
  return pathToFileURL(join(TREE, 'entry/src/main/ets', rel)).href;
}

interface Envelope { kind: string; payload?: unknown; code?: string; message?: string }

function plain(value: unknown): any {
  if (value instanceof Map) {
    const out: Record<string, unknown> = {};
    for (const [k, v] of value) out[String(k)] = plain(v);
    return out;
  }
  if (Array.isArray(value)) return value.map((v) => plain(v));
  return value;
}

async function call(specs: any[], name: string, params: Record<string, unknown>): Promise<unknown> {
  const spec = specs.find((s: any) => s.name === name);
  if (spec === undefined) throw new Error('未找到方法 ' + name);
  const map = new Map<string, unknown>(Object.entries(params));
  const result = await new Promise<Envelope>((resolve) => {
    spec.handler.invoke(map,
      (payload: unknown) => resolve({ kind: 'ok', payload }),
      (code: string, message: string) => resolve({ kind: 'err', code, message }));
  });
  if (result.kind !== 'ok') throw new Error(name + ' err: ' + result.code + ' ' + result.message);
  return result.payload;
}

async function main(): Promise<void> {
  const sourceMod = await import(treeUrl('bridge/methods/SourceMethods.ts'));
  const rssMod = await import(treeUrl('bridge/methods/RssMethods.ts'));
  const bookEntityMod = await import(treeUrl('data/entities/BookSource.ts'));
  const rssEntityMod = await import(treeUrl('data/entities/RssSource.ts'));
  const articleEntityMod = await import(treeUrl('data/entities/RssArticle.ts'));
  const stateMod = await import(treeUrl('stubs/CaseState.ts'));
  const sourceSpecs = sourceMod.sourceMethodSpecs();
  const rssSpecs = rssMod.rssMethodSpecs();
  const state = stateMod.caseState;
  const reset = (books: unknown[], rssSources: unknown[], rssArticles: unknown[]): void => {
    state.bookSources = books;
    state.rssSources = rssSources;
    state.rssArticles = rssArticles;
    state.calls = [];
  };
  const makeBook = (raw: unknown): any => bookEntityMod.BookSource.fromJson(JSON.parse(JSON.stringify(raw)));
  const makeRssSource = (raw: unknown): any => Object.assign(new rssEntityMod.RssSource(), JSON.parse(JSON.stringify(raw)));
  const makeArticle = (raw: unknown): any => Object.assign(new articleEntityMod.RssArticle(), JSON.parse(JSON.stringify(raw)));

  const bookFull = makeBook(fixtures.bookSourceFull);
  const bookMin = makeBook(fixtures.bookSourceMinimal);
  const rssFull = makeRssSource(fixtures.rssSourceFull);
  const rssMin = makeRssSource(fixtures.rssSourceMinimal);
  const articleFull = makeArticle(fixtures.rssArticleFull);
  const articleDefault = makeArticle(fixtures.rssArticleDefault);
  const out: ScenarioOut[] = [];

  // 01 source.get 全字段书源
  reset([bookFull, bookMin], [], []);
  const rowBookFull = plain(await call(sourceSpecs, 'source.get', { sourceUrl: bookFull.bookSourceUrl })) as Record<string, unknown>;
  out.push(buildSourceGetFull(rowBookFull));

  // 02 source.get 未知书源返回 null
  reset([bookFull, bookMin], [], []);
  const sourceMissing = plain(await call(sourceSpecs, 'source.get', { sourceUrl: 'https://book.example/missing' }));
  out.push(buildSourceGetNull(sourceMissing));

  // 03 source.list 全量与最小书源（最小书源验证规则字段为 null 且键集合完整）
  reset([bookFull, bookMin], [], []);
  const bookList = plain(await call(sourceSpecs, 'source.list', {})) as { items: Record<string, unknown>[]; total: number; nextCursor: string | null };
  out.push(buildSourceList(bookList.items, bookList.total, bookList.nextCursor));

  // 04 source.list 过滤与分页（既有语义不变）
  reset([bookFull, bookMin], [], []);
  const bookQueries: QueryResult[] = [];
  {
    const p = plain(await call(sourceSpecs, 'source.list', { filter: new Map([['enabled', true]]) })) as any;
    bookQueries.push({ label: 'enabledTrue', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(sourceSpecs, 'source.list', { filter: new Map([['group', '分组一']]) })) as any;
    bookQueries.push({ label: 'groupOne', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(sourceSpecs, 'source.list', { limit: 1 })) as any;
    bookQueries.push({ label: 'page1', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(sourceSpecs, 'source.list', { limit: 1, cursor: 'offset:1' })) as any;
    bookQueries.push({ label: 'page2', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  out.push(buildSourceListQueries(bookQueries));

  // 05 rssSource.get 全字段订阅源
  reset([], [rssFull, rssMin], []);
  const rowRssFull = plain(await call(rssSpecs, 'rssSource.get', { sourceUrl: rssFull.sourceUrl })) as Record<string, unknown>;
  out.push(buildRssSourceGetFull(rowRssFull));

  // 06 rssSource.get 未知订阅源返回 null
  reset([], [rssFull, rssMin], []);
  const rssMissing = plain(await call(rssSpecs, 'rssSource.get', { sourceUrl: 'https://rss.example/missing' }));
  out.push(buildRssSourceGetNull(rssMissing));

  // 07 rssSource.list 全量与最小订阅源
  reset([], [rssFull, rssMin], []);
  const rssList = plain(await call(rssSpecs, 'rssSource.list', {})) as { items: Record<string, unknown>[]; total: number; nextCursor: string | null };
  out.push(buildRssSourceList(rssList.items, rssList.total, rssList.nextCursor));

  // 08 rssSource.list 过滤与分页（既有语义不变）
  reset([], [rssFull, rssMin], []);
  const rssQueries: QueryResult[] = [];
  {
    const p = plain(await call(rssSpecs, 'rssSource.list', { filter: new Map([['enabled', true]]) })) as any;
    rssQueries.push({ label: 'enabledTrue', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(rssSpecs, 'rssSource.list', { filter: new Map([['searchKey', '订阅源甲']]) })) as any;
    rssQueries.push({ label: 'searchKey', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(rssSpecs, 'rssSource.list', { filter: new Map([['group', '订阅分组']]) })) as any;
    rssQueries.push({ label: 'group', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(rssSpecs, 'rssSource.list', { limit: 1 })) as any;
    rssQueries.push({ label: 'page1', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  {
    const p = plain(await call(rssSpecs, 'rssSource.list', { limit: 1, cursor: 'offset:1' })) as any;
    rssQueries.push({ label: 'page2', total: p.total, nextCursor: p.nextCursor, urls: p.items.map((it: any) => it.sourceUrl) });
  }
  out.push(buildRssSourceListQueries(rssQueries));

  // 09 rss.article.listByOrigin 全字段文章
  reset([], [], [articleFull, articleDefault]);
  const articleList = plain(await call(rssSpecs, 'rss.article.listByOrigin', { origin: articleFull.origin, sort: 'time', limit: 1 })) as any;
  const rowArticleFull = articleList.items[0] as Record<string, unknown>;
  out.push(buildRssArticleFull(rowArticleFull));

  // 10 rss.article.listByOrigin 排序参数透传 + 分页 + 默认值文章
  reset([], [], [articleFull, articleDefault]);
  const articlePage1 = plain(await call(rssSpecs, 'rss.article.listByOrigin', { origin: articleFull.origin, sort: 'time', limit: 1 })) as any;
  const sortCall = (state.calls as string[]).find((c: string) => c.startsWith('articles.flowByOriginSort:')) ?? '';
  const sortArg = sortCall.substring(sortCall.lastIndexOf(':') + 1);
  const articlePage2 = plain(await call(rssSpecs, 'rss.article.listByOrigin', { origin: articleFull.origin, sort: 'time', limit: 1, cursor: 'offset:1' })) as any;
  const summarizeArticle = (label: string, p: any): ArticleQueryResult => {
    const first = p.items[0];
    return { label, total: p.total, nextCursor: p.nextCursor, titles: p.items.map((it: any) => it.title),
      content: first.content, type: first.type, variable: first.variable, durPos: first.durPos };
  };
  out.push(buildRssArticleQueries(sortArg, summarizeArticle('page1', articlePage1), summarizeArticle('page2', articlePage2)));

  // 11 兼容别名与既有键保持
  reset([bookFull, bookMin], [rssFull, rssMin], []);
  const aliasBook = plain(await call(sourceSpecs, 'source.get', { sourceUrl: bookFull.bookSourceUrl })) as Record<string, unknown>;
  const aliasRss = plain(await call(rssSpecs, 'rssSource.get', { sourceUrl: rssFull.sourceUrl })) as Record<string, unknown>;
  out.push(buildAliases(aliasBook, aliasRss));

  // 12 键数（契约字段计数）
  out.push(buildCounts(rowBookFull, rowRssFull, rowArticleFull));

  const target = join(REPO, 'out', 'case', 'bridge-source-rss-projection', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  const items = out.reduce((n, s) => n + s.pages.length, 0);
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, items, target }) + '\n');
}

main().catch((error: Error) => {
  process.stderr.write('scenarios(bridge-source-rss-projection): ' + error.stack + '\n');
  process.exit(1);
});
