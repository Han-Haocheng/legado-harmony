// cases/bridge-source-rss-projection/src/pages.ts —— 场景页构建器（actual 与 golden 共用，只做格式化）。
import { keyList, leafLines, rowPages } from './flatten.ts';
import type { Page, ScenarioOut } from './flatten.ts';

export interface QueryResult {
  label: string;
  total: number;
  nextCursor: string | null;
  urls: string[];
}

export interface ArticleQueryResult {
  label: string;
  total: number;
  nextCursor: string | null;
  titles: string[];
  content: unknown;
  type: unknown;
  variable: unknown;
  durPos: unknown;
}

export function buildSourceGetFull(row: Record<string, unknown>): ScenarioOut {
  return { scenario: 'source.get 全字段书源', pages: rowPages(row) };
}

export function buildSourceGetNull(payload: unknown): ScenarioOut {
  return { scenario: 'source.get 未知书源返回 null', pages: [{ text: 'result=' + JSON.stringify(payload) }] };
}

export function buildSourceList(rows: Record<string, unknown>[], total: number, nextCursor: string | null): ScenarioOut {
  const first = rows[0] as Record<string, unknown>;
  const second = rows[1] as Record<string, unknown>;
  const ruleExplore = first.ruleExplore as Record<string, unknown> | null;
  const pages: Page[] = [
    { text: 'total=' + total },
    { text: 'nextCursor=' + JSON.stringify(nextCursor) },
    { text: 'items=' + rows.length },
    { text: 'item0.sourceUrl=' + JSON.stringify(first.sourceUrl) },
    { text: 'item0.name=' + JSON.stringify(first.name) },
    { text: 'item0.bookSourceUrl=' + JSON.stringify(first.bookSourceUrl) },
    { text: 'item0.ruleExplore.bookList=' + JSON.stringify(ruleExplore === null ? null : ruleExplore.bookList) },
    { text: 'item1.keys=' + keyList(second) },
  ];
  for (const line of leafLines(second)) pages.push({ text: 'item1.' + line });
  return { scenario: 'source.list 全量与最小书源', pages };
}

export function buildSourceListQueries(results: QueryResult[]): ScenarioOut {
  const pages: Page[] = [];
  for (const r of results) {
    pages.push({ text: r.label + '.total=' + r.total });
    pages.push({ text: r.label + '.nextCursor=' + JSON.stringify(r.nextCursor) });
    pages.push({ text: r.label + '.urls=' + r.urls.join(',') });
  }
  return { scenario: 'source.list 过滤与分页', pages };
}

export function buildRssSourceGetFull(row: Record<string, unknown>): ScenarioOut {
  return { scenario: 'rssSource.get 全字段订阅源', pages: rowPages(row) };
}

export function buildRssSourceGetNull(payload: unknown): ScenarioOut {
  return { scenario: 'rssSource.get 未知订阅源返回 null', pages: [{ text: 'result=' + JSON.stringify(payload) }] };
}

export function buildRssSourceList(rows: Record<string, unknown>[], total: number, nextCursor: string | null): ScenarioOut {
  const first = rows[0] as Record<string, unknown>;
  const second = rows[1] as Record<string, unknown>;
  const pages: Page[] = [
    { text: 'total=' + total },
    { text: 'nextCursor=' + JSON.stringify(nextCursor) },
    { text: 'items=' + rows.length },
    { text: 'item0.name=' + JSON.stringify(first.name) },
    { text: 'item0.sourceName=' + JSON.stringify(first.sourceName) },
    { text: 'item0.group=' + JSON.stringify(first.group) },
    { text: 'item0.sourceGroup=' + JSON.stringify(first.sourceGroup) },
    { text: 'item1.keys=' + keyList(second) },
  ];
  for (const line of leafLines(second)) pages.push({ text: 'item1.' + line });
  return { scenario: 'rssSource.list 全量与最小订阅源', pages };
}

export function buildRssSourceListQueries(results: QueryResult[]): ScenarioOut {
  const pages: Page[] = [];
  for (const r of results) {
    pages.push({ text: r.label + '.total=' + r.total });
    pages.push({ text: r.label + '.nextCursor=' + JSON.stringify(r.nextCursor) });
    pages.push({ text: r.label + '.urls=' + r.urls.join(',') });
  }
  return { scenario: 'rssSource.list 过滤与分页', pages };
}

export function buildRssArticleFull(row: Record<string, unknown>): ScenarioOut {
  return { scenario: 'rss.article.listByOrigin 全字段文章', pages: rowPages(row) };
}

function articlePages(r: ArticleQueryResult): Page[] {
  return [
    { text: r.label + '.total=' + r.total },
    { text: r.label + '.nextCursor=' + JSON.stringify(r.nextCursor) },
    { text: r.label + '.titles=' + r.titles.join(',') },
    { text: r.label + '.content=' + JSON.stringify(r.content) },
    { text: r.label + '.type=' + JSON.stringify(r.type) },
    { text: r.label + '.variable=' + JSON.stringify(r.variable) },
    { text: r.label + '.durPos=' + JSON.stringify(r.durPos) },
  ];
}

export function buildRssArticleQueries(sortArg: string, page1: ArticleQueryResult, page2: ArticleQueryResult): ScenarioOut {
  const pages: Page[] = [{ text: 'sortArg=' + sortArg }];
  for (const p of articlePages(page1)) pages.push(p);
  for (const p of articlePages(page2)) pages.push(p);
  return { scenario: 'rss.article.listByOrigin 排序分页与默认值', pages };
}

export function buildAliases(book: Record<string, unknown>, rss: Record<string, unknown>): ScenarioOut {
  const bookOldKeys = ['sourceUrl', 'name', 'group', 'type', 'enabled', 'customOrder', 'enabledExplore'];
  const rssOldKeys = ['sourceUrl', 'name', 'group', 'enabled'];
  const pages: Page[] = [];
  pages.push({ text: 'book.sourceUrl==bookSourceUrl=' + String(book.sourceUrl === book.bookSourceUrl) });
  pages.push({ text: 'book.name==bookSourceName=' + String(book.name === book.bookSourceName) });
  pages.push({ text: 'book.group==bookSourceGroup=' + String(book.group === book.bookSourceGroup) });
  pages.push({ text: 'book.type==bookSourceType=' + String(book.type === book.bookSourceType) });
  for (const key of bookOldKeys) {
    pages.push({ text: 'book.has.' + key + '=' + String(Object.prototype.hasOwnProperty.call(book, key)) });
  }
  pages.push({ text: 'rss.name==sourceName=' + String(rss.name === rss.sourceName) });
  pages.push({ text: 'rss.group==sourceGroup=' + String(rss.group === rss.sourceGroup) });
  for (const key of rssOldKeys) {
    pages.push({ text: 'rss.has.' + key + '=' + String(Object.prototype.hasOwnProperty.call(rss, key)) });
  }
  return { scenario: '兼容别名与既有键保持', pages };
}

export function buildCounts(book: Record<string, unknown>, rss: Record<string, unknown>, article: Record<string, unknown>): ScenarioOut {
  const e = book.ruleExplore as Record<string, unknown>;
  const s = book.ruleSearch as Record<string, unknown>;
  const i = book.ruleBookInfo as Record<string, unknown>;
  const t = book.ruleToc as Record<string, unknown>;
  const c = book.ruleContent as Record<string, unknown>;
  const r = book.ruleReview as Record<string, unknown>;
  const pages: Page[] = [
    { text: 'book.keys=' + Object.keys(book).length },
    { text: 'book.ruleExplore.keys=' + Object.keys(e).length },
    { text: 'book.ruleSearch.keys=' + Object.keys(s).length },
    { text: 'book.ruleBookInfo.keys=' + Object.keys(i).length },
    { text: 'book.ruleToc.keys=' + Object.keys(t).length },
    { text: 'book.ruleContent.keys=' + Object.keys(c).length },
    { text: 'book.ruleReview.keys=' + Object.keys(r).length },
    { text: 'rss.keys=' + Object.keys(rss).length },
    { text: 'article.keys=' + Object.keys(article).length },
  ];
  return { scenario: '键数（契约字段计数）', pages };
}
