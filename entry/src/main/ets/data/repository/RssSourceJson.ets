/**
 * RSS 源 JSON 导入 —— 上游靠 Gson 反射把 rssSource.json / 备份 JSON 反序列化成 RssSource；
 * （#550 自 ui/rss/source/RssSourceImport.ets 下移：data 层导入器 RssSourceImporter 与 UI 导入共用唯一解析面）
 * 本端 ArkTS 没有反射，这里按实体字段逐个读（缺字段回落实体默认值，null 与缺省等价）。
 *
 * 与上游 Gson 的差异：未知字段忽略（Gson 默认也忽略）；类型不符时用默认值兜底（Gson 会抛异常）。
 * 只服务于导入路径，运行期数据一律来自 RDB。
 */
import { RssSource } from '../entities/RssSource';

type JsonObject = Record<string, Object>;

function textOf(raw: JsonObject, key: string): string {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return '';
  }
  return String(value);
}

function nullableTextOf(raw: JsonObject, key: string): string | null {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return null;
  }
  return String(value);
}

function numberOr(raw: JsonObject, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function booleanOr(raw: JsonObject, key: string, fallback: boolean): boolean {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

/** JSON 对象 → RssSource；字段名与上游实体一致 */
export function rssSourceFromJson(raw: JsonObject): RssSource {
  const source = new RssSource();
  source.sourceUrl = textOf(raw, 'sourceUrl');
  source.sourceName = textOf(raw, 'sourceName');
  source.sourceIcon = textOf(raw, 'sourceIcon');
  source.sourceGroup = nullableTextOf(raw, 'sourceGroup');
  source.sourceComment = nullableTextOf(raw, 'sourceComment');
  source.enabled = booleanOr(raw, 'enabled', true);
  source.variableComment = nullableTextOf(raw, 'variableComment');
  source.jsLib = nullableTextOf(raw, 'jsLib');
  const cookie: Object | undefined = raw.enabledCookieJar;
  source.enabledCookieJar = cookie === undefined ? true : (cookie === null ? null : booleanOr(raw, 'enabledCookieJar', true));
  source.concurrentRate = nullableTextOf(raw, 'concurrentRate');
  source.header = nullableTextOf(raw, 'header');
  source.loginUrl = nullableTextOf(raw, 'loginUrl');
  source.loginUi = nullableTextOf(raw, 'loginUi');
  source.loginCheckJs = nullableTextOf(raw, 'loginCheckJs');
  source.coverDecodeJs = nullableTextOf(raw, 'coverDecodeJs');
  source.sortUrl = nullableTextOf(raw, 'sortUrl');
  source.singleUrl = booleanOr(raw, 'singleUrl', false);
  source.articleStyle = numberOr(raw, 'articleStyle', 0);
  source.ruleArticles = nullableTextOf(raw, 'ruleArticles');
  source.ruleNextPage = nullableTextOf(raw, 'ruleNextPage');
  source.ruleTitle = nullableTextOf(raw, 'ruleTitle');
  source.rulePubDate = nullableTextOf(raw, 'rulePubDate');
  source.ruleDescription = nullableTextOf(raw, 'ruleDescription');
  source.ruleImage = nullableTextOf(raw, 'ruleImage');
  source.ruleLink = nullableTextOf(raw, 'ruleLink');
  source.ruleContent = nullableTextOf(raw, 'ruleContent');
  source.contentWhitelist = nullableTextOf(raw, 'contentWhitelist');
  source.contentBlacklist = nullableTextOf(raw, 'contentBlacklist');
  source.shouldOverrideUrlLoading = nullableTextOf(raw, 'shouldOverrideUrlLoading');
  source.style = nullableTextOf(raw, 'style');
  source.enableJs = booleanOr(raw, 'enableJs', true);
  source.loadWithBaseUrl = booleanOr(raw, 'loadWithBaseUrl', true);
  source.injectJs = nullableTextOf(raw, 'injectJs');
  source.preloadJs = nullableTextOf(raw, 'preloadJs');
  source.startHtml = nullableTextOf(raw, 'startHtml');
  source.startStyle = nullableTextOf(raw, 'startStyle');
  source.startJs = nullableTextOf(raw, 'startJs');
  source.showWebLog = booleanOr(raw, 'showWebLog', false);
  source.lastUpdateTime = numberOr(raw, 'lastUpdateTime', 0);
  source.customOrder = numberOr(raw, 'customOrder', 0);
  source.type = numberOr(raw, 'type', 0);
  source.preload = booleanOr(raw, 'preload', false);
  source.cacheFirst = booleanOr(raw, 'cacheFirst', false);
  source.searchUrl = nullableTextOf(raw, 'searchUrl');
  const policy: string | null = nullableTextOf(raw, 'redirectPolicy');
  source.redirectPolicy = policy === null ? 'ASK_CROSS_ORIGIN' : policy;
  return source;
}

/**
 * 上游 parseImportRules(text)：JSON 数组 → 多条；JSON 对象 → 一条；其它抛错。
 * 空 URL / 空名称的行也保留（上游导入流程由 hasChanged/findOldRule 决定覆盖，不在这里过滤）。
 */
export function parseImportSources(text: string): RssSource[] {
  const trimmed: string = text.trim();
  if (trimmed.startsWith('[')) {
    const raw: Object[] = JSON.parse(trimmed) as Object[];
    const list: RssSource[] = [];
    for (let i = 0; i < raw.length; i++) {
      const item: Object | null = raw[i];
      if (item === null || item === undefined) {
        continue;
      }
      list.push(rssSourceFromJson(item as JsonObject));
    }
    return list;
  }
  if (trimmed.startsWith('{')) {
    return [rssSourceFromJson(JSON.parse(trimmed) as JsonObject)];
  }
  throw new Error('格式不正确');
}

/** 导出（上游 GSON.toJson）：只写持久化字段，null 不写（与 Gson 默认一致） */
export function rssSourcesToJson(sources: RssSource[]): string {
  const rows: JsonObject[] = [];
  for (let i = 0; i < sources.length; i++) {
    const s: RssSource = sources[i];
    const row: JsonObject = {};
    row.sourceUrl = s.sourceUrl;
    row.sourceName = s.sourceName;
    row.sourceIcon = s.sourceIcon;
    if (s.sourceGroup !== null) row.sourceGroup = s.sourceGroup;
    if (s.sourceComment !== null) row.sourceComment = s.sourceComment;
    row.enabled = s.enabled;
    if (s.variableComment !== null) row.variableComment = s.variableComment;
    if (s.jsLib !== null) row.jsLib = s.jsLib;
    if (s.enabledCookieJar !== null) row.enabledCookieJar = s.enabledCookieJar;
    if (s.concurrentRate !== null) row.concurrentRate = s.concurrentRate;
    if (s.header !== null) row.header = s.header;
    if (s.loginUrl !== null) row.loginUrl = s.loginUrl;
    if (s.loginUi !== null) row.loginUi = s.loginUi;
    if (s.loginCheckJs !== null) row.loginCheckJs = s.loginCheckJs;
    if (s.coverDecodeJs !== null) row.coverDecodeJs = s.coverDecodeJs;
    if (s.sortUrl !== null) row.sortUrl = s.sortUrl;
    row.singleUrl = s.singleUrl;
    row.articleStyle = s.articleStyle;
    if (s.ruleArticles !== null) row.ruleArticles = s.ruleArticles;
    if (s.ruleNextPage !== null) row.ruleNextPage = s.ruleNextPage;
    if (s.ruleTitle !== null) row.ruleTitle = s.ruleTitle;
    if (s.rulePubDate !== null) row.rulePubDate = s.rulePubDate;
    if (s.ruleDescription !== null) row.ruleDescription = s.ruleDescription;
    if (s.ruleImage !== null) row.ruleImage = s.ruleImage;
    if (s.ruleLink !== null) row.ruleLink = s.ruleLink;
    if (s.ruleContent !== null) row.ruleContent = s.ruleContent;
    if (s.contentWhitelist !== null) row.contentWhitelist = s.contentWhitelist;
    if (s.contentBlacklist !== null) row.contentBlacklist = s.contentBlacklist;
    if (s.shouldOverrideUrlLoading !== null) row.shouldOverrideUrlLoading = s.shouldOverrideUrlLoading;
    if (s.style !== null) row.style = s.style;
    row.enableJs = s.enableJs;
    row.loadWithBaseUrl = s.loadWithBaseUrl;
    if (s.injectJs !== null) row.injectJs = s.injectJs;
    if (s.preloadJs !== null) row.preloadJs = s.preloadJs;
    if (s.startHtml !== null) row.startHtml = s.startHtml;
    if (s.startStyle !== null) row.startStyle = s.startStyle;
    if (s.startJs !== null) row.startJs = s.startJs;
    row.showWebLog = s.showWebLog;
    row.lastUpdateTime = s.lastUpdateTime;
    row.customOrder = s.customOrder;
    row.type = s.type;
    row.preload = s.preload;
    row.cacheFirst = s.cacheFirst;
    if (s.searchUrl !== null) row.searchUrl = s.searchUrl;
    row.redirectPolicy = s.redirectPolicy;
    rows.push(row);
  }
  return JSON.stringify(rows);
}