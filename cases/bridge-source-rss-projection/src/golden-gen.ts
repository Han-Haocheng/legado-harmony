// cases/bridge-source-rss-projection/src/golden-gen.ts —— 契约 golden 生成器（不 import 任何产品代码）。
// 期望行按 docs/flutter-contract-requirements.md（#788 口径）+ 上游实体（BookSource.kt / RssSource.kt /
// RssArticle.kt + BaseRssArticle.kt，pin 2e2c63c3）独立手写；与产品 .ets 重放（scenarios.ts）互证。
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { bookSourceFull, bookSourceMinimal, rssSourceFull, rssSourceMinimal, rssArticleFull, rssArticleDefault } from './fixtures.ts';
import { buildSourceGetFull, buildSourceGetNull, buildSourceList, buildSourceListQueries,
  buildRssSourceGetFull, buildRssSourceGetNull, buildRssSourceList, buildRssSourceListQueries,
  buildRssArticleFull, buildRssArticleQueries, buildAliases, buildCounts } from './pages.ts';

const BOOK_DEFAULTS: Record<string, unknown> = {
  bookSourceUrl: '', bookSourceName: '', bookSourceGroup: null, bookSourceType: 0, bookUrlPattern: null,
  customOrder: 0, enabled: true, enabledExplore: true, jsLib: null, enabledCookieJar: true,
  concurrentRate: null, header: null, loginUrl: null, loginUi: null, loginCheckJs: null, coverDecodeJs: null,
  bookSourceComment: null, variableComment: null, lastUpdateTime: 0, respondTime: 180000, weight: 0,
  exploreUrl: null, exploreScreen: null, ruleExplore: null, searchUrl: null, ruleSearch: null,
  ruleBookInfo: null, ruleToc: null, ruleContent: null, ruleReview: null, eventListener: false,
  customButton: false, homepageModules: null,
};

const RSS_DEFAULTS: Record<string, unknown> = {
  sourceUrl: '', sourceName: '', sourceIcon: '', sourceGroup: null, sourceComment: null, enabled: true,
  variableComment: null, jsLib: null, enabledCookieJar: true, concurrentRate: null, header: null,
  loginUrl: null, loginUi: null, loginCheckJs: null, coverDecodeJs: null, sortUrl: null, singleUrl: false,
  articleStyle: 0, ruleArticles: null, ruleNextPage: null, ruleTitle: null, rulePubDate: null,
  ruleDescription: null, ruleImage: null, ruleLink: null, ruleContent: null, contentWhitelist: null,
  contentBlacklist: null, shouldOverrideUrlLoading: null, style: null, enableJs: true,
  loadWithBaseUrl: true, injectJs: null, preloadJs: null, startHtml: null, startStyle: null, startJs: null,
  showWebLog: false, lastUpdateTime: 0, customOrder: 0, type: 0, preload: false, cacheFirst: false,
  searchUrl: null, redirectPolicy: 'ASK_CROSS_ORIGIN',
};

const ARTICLE_DEFAULTS: Record<string, unknown> = {
  origin: '', link: '', variable: null, sort: '', title: '', order: 0, pubDate: null, description: null,
  content: null, image: null, group: '默认分组', read: false, type: 0, durPos: 0,
};

const RULE_FIELDS: Record<string, string[]> = {
  ruleExplore: ['bookList', 'name', 'author', 'intro', 'kind', 'lastChapter', 'updateTime', 'bookUrl', 'coverUrl', 'wordCount', 'pageParam'],
  ruleSearch: ['checkKeyWord', 'bookList', 'name', 'author', 'intro', 'kind', 'lastChapter', 'updateTime', 'bookUrl', 'coverUrl', 'wordCount'],
  ruleBookInfo: ['init', 'name', 'author', 'intro', 'kind', 'lastChapter', 'updateTime', 'coverUrl', 'tocUrl', 'wordCount', 'canReName', 'downloadUrls', 'relatedBooks'],
  ruleToc: ['preUpdateJs', 'chapterList', 'chapterName', 'chapterUrl', 'formatJs', 'isVolume', 'isVip', 'isPay', 'updateTime', 'nextTocUrl'],
  ruleContent: ['content', 'subContent', 'title', 'nextContentUrl', 'webJs', 'sourceRegex', 'replaceRegex', 'imageStyle', 'imageDecode', 'payAction', 'callBackJs'],
  ruleReview: ['reviewUrl', 'avatarRule', 'contentRule', 'postTimeRule', 'reviewQuoteUrl', 'voteUpUrl', 'voteDownUrl', 'postReviewUrl', 'postQuoteUrl', 'deleteUrl'],
};

function expectedRule(ruleKey: string, value: unknown): Record<string, unknown> | null {
  if (value === null || value === undefined) return null;
  const raw = value as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  for (const field of RULE_FIELDS[ruleKey]) out[field] = raw[field] === undefined ? null : raw[field];
  return out;
}

function expectedBookRow(fixture: Record<string, unknown>): Record<string, unknown> {
  const s = { ...BOOK_DEFAULTS, ...fixture };
  return {
    sourceUrl: s.bookSourceUrl,
    name: s.bookSourceName,
    group: s.bookSourceGroup,
    type: s.bookSourceType,
    enabled: s.enabled,
    customOrder: s.customOrder,
    enabledExplore: s.enabledExplore,
    bookSourceUrl: s.bookSourceUrl,
    bookSourceName: s.bookSourceName,
    bookSourceGroup: s.bookSourceGroup,
    bookSourceType: s.bookSourceType,
    bookUrlPattern: s.bookUrlPattern,
    jsLib: s.jsLib,
    enabledCookieJar: s.enabledCookieJar,
    concurrentRate: s.concurrentRate,
    header: s.header,
    loginUrl: s.loginUrl,
    loginUi: s.loginUi,
    loginCheckJs: s.loginCheckJs,
    coverDecodeJs: s.coverDecodeJs,
    bookSourceComment: s.bookSourceComment,
    variableComment: s.variableComment,
    lastUpdateTime: s.lastUpdateTime,
    respondTime: s.respondTime,
    weight: s.weight,
    exploreUrl: s.exploreUrl,
    exploreScreen: s.exploreScreen,
    ruleExplore: expectedRule('ruleExplore', s.ruleExplore),
    searchUrl: s.searchUrl,
    ruleSearch: expectedRule('ruleSearch', s.ruleSearch),
    ruleBookInfo: expectedRule('ruleBookInfo', s.ruleBookInfo),
    ruleToc: expectedRule('ruleToc', s.ruleToc),
    ruleContent: expectedRule('ruleContent', s.ruleContent),
    ruleReview: expectedRule('ruleReview', s.ruleReview),
    eventListener: s.eventListener,
    customButton: s.customButton,
    homepageModules: s.homepageModules,
  };
}

function expectedRssSourceRow(fixture: Record<string, unknown>): Record<string, unknown> {
  const s = { ...RSS_DEFAULTS, ...fixture };
  return {
    sourceUrl: s.sourceUrl,
    name: s.sourceName,
    group: s.sourceGroup,
    enabled: s.enabled,
    sourceName: s.sourceName,
    sourceIcon: s.sourceIcon,
    sourceGroup: s.sourceGroup,
    sourceComment: s.sourceComment,
    variableComment: s.variableComment,
    jsLib: s.jsLib,
    enabledCookieJar: s.enabledCookieJar,
    concurrentRate: s.concurrentRate,
    header: s.header,
    loginUrl: s.loginUrl,
    loginUi: s.loginUi,
    loginCheckJs: s.loginCheckJs,
    coverDecodeJs: s.coverDecodeJs,
    sortUrl: s.sortUrl,
    singleUrl: s.singleUrl,
    articleStyle: s.articleStyle,
    ruleArticles: s.ruleArticles,
    ruleNextPage: s.ruleNextPage,
    ruleTitle: s.ruleTitle,
    rulePubDate: s.rulePubDate,
    ruleDescription: s.ruleDescription,
    ruleImage: s.ruleImage,
    ruleLink: s.ruleLink,
    ruleContent: s.ruleContent,
    contentWhitelist: s.contentWhitelist,
    contentBlacklist: s.contentBlacklist,
    shouldOverrideUrlLoading: s.shouldOverrideUrlLoading,
    style: s.style,
    enableJs: s.enableJs,
    loadWithBaseUrl: s.loadWithBaseUrl,
    injectJs: s.injectJs,
    preloadJs: s.preloadJs,
    startHtml: s.startHtml,
    startStyle: s.startStyle,
    startJs: s.startJs,
    showWebLog: s.showWebLog,
    lastUpdateTime: s.lastUpdateTime,
    customOrder: s.customOrder,
    type: s.type,
    preload: s.preload,
    cacheFirst: s.cacheFirst,
    searchUrl: s.searchUrl,
    redirectPolicy: s.redirectPolicy,
  };
}

function expectedArticleRow(fixture: Record<string, unknown>): Record<string, unknown> {
  const a = { ...ARTICLE_DEFAULTS, ...fixture };
  return {
    origin: a.origin,
    link: a.link,
    title: a.title,
    sort: a.sort,
    order: a.order,
    pubDate: a.pubDate,
    description: a.description,
    image: a.image,
    group: a.group,
    read: a.read,
    content: a.content,
    type: a.type,
    variable: a.variable,
    durPos: a.durPos,
  };
}

const bookFull = expectedBookRow(bookSourceFull);
const bookMin = expectedBookRow(bookSourceMinimal);
const rssFull = expectedRssSourceRow(rssSourceFull);
const rssMin = expectedRssSourceRow(rssSourceMinimal);
const articleFull = expectedArticleRow(rssArticleFull);
const articleDefault = expectedArticleRow(rssArticleDefault);
const fullUrl = bookFull.bookSourceUrl as string;
const minUrl = bookMin.bookSourceUrl as string;
const rssFullUrl = rssFull.sourceUrl as string;
const rssMinUrl = rssMin.sourceUrl as string;

const scenarios = [
  buildSourceGetFull(bookFull),
  buildSourceGetNull(null),
  buildSourceList([bookFull, bookMin], 2, null),
  buildSourceListQueries([
    { label: 'enabledTrue', total: 1, nextCursor: null, urls: [minUrl] },
    { label: 'groupOne', total: 1, nextCursor: null, urls: [fullUrl] },
    { label: 'page1', total: 2, nextCursor: 'offset:1', urls: [fullUrl] },
    { label: 'page2', total: 2, nextCursor: null, urls: [minUrl] },
  ]),
  buildRssSourceGetFull(rssFull),
  buildRssSourceGetNull(null),
  buildRssSourceList([rssFull, rssMin], 2, null),
  buildRssSourceListQueries([
    { label: 'enabledTrue', total: 1, nextCursor: null, urls: [rssMinUrl] },
    { label: 'searchKey', total: 1, nextCursor: null, urls: [rssFullUrl] },
    { label: 'group', total: 1, nextCursor: null, urls: [rssFullUrl] },
    { label: 'page1', total: 2, nextCursor: 'offset:1', urls: [rssFullUrl] },
    { label: 'page2', total: 2, nextCursor: null, urls: [rssMinUrl] },
  ]),
  buildRssArticleFull(articleFull),
  buildRssArticleQueries('time',
    { label: 'page1', total: 2, nextCursor: 'offset:1', titles: [articleFull.title as string],
      content: articleFull.content, type: articleFull.type, variable: articleFull.variable, durPos: articleFull.durPos },
    { label: 'page2', total: 2, nextCursor: null, titles: [articleDefault.title as string],
      content: articleDefault.content, type: articleDefault.type, variable: articleDefault.variable, durPos: articleDefault.durPos },
  ),
  buildAliases(bookFull, rssFull),
  buildCounts(bookFull, rssFull, articleFull),
];

const HERE = dirname(fileURLToPath(import.meta.url));
const outPath = join(HERE, '..', 'golden.json');
writeFileSync(outPath, JSON.stringify(scenarios, null, 2) + '\n');
const items = scenarios.reduce((n, s) => n + s.pages.length, 0);
process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, items, outPath }) + '\n');
