/**
 * 搜索范围：上游 `domain/model/BookSearchScope.kt`（181 行）+ `ui/book/search/SearchScope.kt`（178 行）的逐行转写。
 *
 * 上游把范围编码成一个字符串存进 LocalPreferencesKeys.SEARCH_SCOPE：
 *  - 新格式是 JSON：`{"type":"group","groups":["分组A"]}` 或
 *    `{"type":"source","sources":[{"name":"源名","url":"源地址"}]}`；
 *  - 空串 = 全部书源；
 *  - 旧格式是逗号分隔：每一项含 `name::url` 视作按源，否则整串都当分组名。
 * 解析优先级（上游 parse）：JSON -> 旧格式。编码端只会产出 JSON。
 *
 * 本文件只做**字符串/纯逻辑**，不碰数据库：把范围解析成「分组名列表 / 源列表」之后，
 * 由 BookSearchModel 去 BookSourceRepository 取 BookSourcePart 对应的完整书源。
 *
 * 落点（2026-12-16 前后端解耦第一步）：原文件在 ui/book/search/SearchScope.ets，但数据层
 * SearchRepository.ets 的 getBookSourceParts(scope) 直接消费本类型，形成 data→ui 反向依赖；
 * 上游本就在 domain/model，故整文件迁到 domain/model，成为唯一真源。
 * 注：`domain/usecase/SearchBooksUseCase.ets` 里另有一个同名的「scope kind 常量类」
 * （ALL/GROUP/SOURCE 三个 string），与本解析器同名不同义，属既有重名，本卡不动。
 */

/** 上游 BookSearchScope.ScopeSourceItem */
export class ScopeSourceItem {
  readonly name: string;
  readonly url: string;

  constructor(name: string, url: string) {
    this.name = name;
    this.url = url;
  }
}

/** 上游私有 data class ParsedSearchScope */
export class ParsedSearchScope {
  readonly groups: string[];
  readonly sources: ScopeSourceItem[];

  constructor(groups: string[], sources: ScopeSourceItem[]) {
    this.groups = groups;
    this.sources = sources;
  }

  isAll(): boolean {
    return this.groups.length === 0 && this.sources.length === 0;
  }
}

const TYPE_GROUP: string = 'group';
const TYPE_SOURCE: string = 'source';

export class BookSearchScope {
  readonly raw: string;
  private parsedCache: ParsedSearchScope | null = null;

  constructor(raw: string) {
    this.raw = raw;
  }

  /** 上游 encodeSource(name, url) */
  static encodeSource(name: string, url: string): string {
    return BookSearchScope.encodeSources([new ScopeSourceItem(name, url)]);
  }

  /** 上游 encodeGroups(groups) */
  static encodeGroups(groups: string[]): string {
    const selected: string[] = [];
    for (const group of groups) {
      if (group.trim().length > 0) {
        selected.push(group);
      }
    }
    if (selected.length === 0) {
      return '';
    }
    const items: string[] = [];
    for (const group of selected) {
      items.push(JSON.stringify(group));
    }
    return '{"type":' + JSON.stringify(TYPE_GROUP) + ',"groups":[' + items.join(',') + ']}';
  }

  /** 上游 encodeSources(sources) */
  static encodeSources(sources: ScopeSourceItem[]): string {
    const selected: ScopeSourceItem[] = [];
    for (const source of sources) {
      if (source.url.trim().length > 0) {
        selected.push(source);
      }
    }
    if (selected.length === 0) {
      return '';
    }
    const items: string[] = [];
    for (const source of selected) {
      items.push('{"name":' + JSON.stringify(source.name) + ',"url":'
        + JSON.stringify(source.url) + '}');
    }
    return '{"type":' + JSON.stringify(TYPE_SOURCE) + ',"sources":[' + items.join(',') + ']}';
  }

  /** 上游 items：按源时是 url 列表，否则是分组名列表 */
  items(): string[] {
    const parsed: ParsedSearchScope = this.parsed();
    if (parsed.sources.length > 0) {
      const urls: string[] = [];
      for (const source of parsed.sources) {
        urls.push(source.url);
      }
      return urls;
    }
    return parsed.groups;
  }

  isAll(): boolean {
    return this.parsed().isAll();
  }

  isSource(): boolean {
    return this.parsed().sources.length > 0;
  }

  groupNames(): string[] {
    return this.parsed().groups;
  }

  sourceUrls(): string[] {
    const urls: string[] = [];
    for (const source of this.parsed().sources) {
      urls.push(source.url);
    }
    return urls;
  }

  sourceNames(): string[] {
    const names: string[] = [];
    for (const source of this.parsed().sources) {
      names.push(source.name);
    }
    return names;
  }

  sourceItems(): ScopeSourceItem[] {
    return this.parsed().sources;
  }

  /** 上游 private fun parse(raw)：解析结果缓存（上游是 lazy） */
  private parsed(): ParsedSearchScope {
    if (this.parsedCache !== null) {
      return this.parsedCache;
    }
    const value: ParsedSearchScope = BookSearchScope.parse(this.raw);
    this.parsedCache = value;
    return value;
  }

  private static parse(raw: string): ParsedSearchScope {
    if (raw.length === 0) {
      return new ParsedSearchScope([], []);
    }
    const fromJson: ParsedSearchScope | null = BookSearchScope.parseJson(raw);
    if (fromJson !== null) {
      return fromJson;
    }
    return BookSearchScope.parseLegacy(raw);
  }

  /** 上游 parseJson：JSON 形态解析失败返回 null（随后回退旧格式） */
  private static parseJson(raw: string): ParsedSearchScope | null {
    const json: string = raw.trim();
    if (!json.startsWith('{') || !json.endsWith('}')) {
      return null;
    }
    let obj: Record<string, Object> | null = null;
    try {
      obj = JSON.parse(json) as Record<string, Object>;
    } catch (err) {
      return null;
    }
    if (obj === null) {
      return null;
    }
    const typeValue: Object | undefined = obj['type'];
    const type: string = typeValue === undefined || typeValue === null ? '' : String(typeValue);
    if (type === TYPE_SOURCE) {
      const sources: ScopeSourceItem[] = [];
      const rawSources: Object | undefined = obj['sources'];
      if (rawSources !== undefined && rawSources !== null && Array.isArray(rawSources)) {
        const array: Object[] = rawSources as Object[];
        for (const item of array) {
          const parsed: ScopeSourceItem | null = BookSearchScope.toSourceItem(item);
          if (parsed !== null) {
            sources.push(parsed);
          }
        }
      }
      return new ParsedSearchScope([], sources);
    }
    if (type === TYPE_GROUP) {
      const groups: string[] = [];
      const rawGroups: Object | undefined = obj['groups'];
      if (rawGroups !== undefined && rawGroups !== null && Array.isArray(rawGroups)) {
        const array: Object[] = rawGroups as Object[];
        for (const item of array) {
          if (item === null || item === undefined) {
            continue;
          }
          const text: string = String(item);
          if (text.trim().length > 0) {
            groups.push(text);
          }
        }
      }
      return new ParsedSearchScope(groups, []);
    }
    return null;
  }

  /** 上游 toSourceItemOrNull：url 空则丢弃整项 */
  private static toSourceItem(item: Object): ScopeSourceItem | null {
    try {
      const obj: Record<string, Object> = item as Record<string, Object>;
      const rawUrl: Object | undefined = obj['url'];
      const url: string = rawUrl === undefined || rawUrl === null ? '' : String(rawUrl);
      if (url.trim().length === 0) {
        return null;
      }
      const rawName: Object | undefined = obj['name'];
      const name: string = rawName === undefined || rawName === null ? '' : String(rawName);
      return new ScopeSourceItem(name, url);
    } catch (err) {
      return null;
    }
  }

  /** 上游 parseLegacy：全部项都是 name::url 才按源，否则按分组 */
  private static parseLegacy(raw: string): ParsedSearchScope {
    const rawItems: string[] = [];
    const parts: string[] = raw.split(',');
    for (const part of parts) {
      if (part.trim().length > 0) {
        rawItems.push(part);
      }
    }
    const sourceItems: ScopeSourceItem[] = [];
    for (const item of rawItems) {
      const splitIndex: number = item.indexOf('::');
      if (splitIndex <= 0 || splitIndex >= item.length - 2) {
        continue;
      }
      sourceItems.push(new ScopeSourceItem(item.substring(0, splitIndex),
        item.substring(splitIndex + 2)));
    }
    if (rawItems.length > 0 && sourceItems.length === rawItems.length) {
      return new ParsedSearchScope([], sourceItems);
    }
    const groups: string[] = [];
    for (const part of parts) {
      const name: string = part.trim();
      if (name.length > 0) {
        groups.push(name);
      }
    }
    return new ParsedSearchScope(groups, []);
  }
}

/**
 * 上游 ui/book/search/SearchScope.kt 的可变包装（去掉 LiveData / Room 依赖）：
 * 只保留「当前范围串 + 显示文案 + 增删项」的纯逻辑，状态通知交给上层（BookSearchModel）。
 */
export class SearchScope {
  private scopeValue: string;

  constructor(scope: string) {
    this.scopeValue = scope;
  }

  /** 上游 constructor(groups) */
  static fromGroups(groups: string[]): SearchScope {
    return new SearchScope(BookSearchScope.encodeGroups(groups));
  }

  /** 上游 constructor(source: BookSourcePart)：源名里的 ':' / ',' 会被清掉（上游 sanitizeSourceName） */
  static fromSource(name: string, url: string): SearchScope {
    return new SearchScope(SearchScope.encodeSourceScope(name, url));
  }

  toString(): string {
    return this.scopeValue;
  }

  raw(): string {
    return this.scopeValue;
  }

  update(scope: string): void {
    this.scopeValue = scope;
  }

  updateGroups(groups: string[]): void {
    this.scopeValue = BookSearchScope.encodeGroups(groups);
  }

  updateSource(name: string, url: string): void {
    this.scopeValue = SearchScope.encodeSourceScope(name, url);
  }

  isSource(): boolean {
    return new BookSearchScope(this.scopeValue).isSource();
  }

  isAll(): boolean {
    return new BookSearchScope(this.scopeValue).isAll();
  }

  /** 上游 display：按源显示源名（空则「全部书源」），按分组显示分组名 */
  display(allLabel: string): string {
    const parsed: BookSearchScope = new BookSearchScope(this.scopeValue);
    if (parsed.isSource()) {
      const names: string[] = parsed.sourceNames();
      if (names.length === 0) {
        return allLabel;
      }
      return names.join(',');
    }
    if (this.scopeValue.length === 0) {
      return allLabel;
    }
    return parsed.groupNames().join(',');
  }

  /** 上游 displayNames */
  displayNames(): string[] {
    const parsed: BookSearchScope = new BookSearchScope(this.scopeValue);
    if (parsed.isSource()) {
      return parsed.sourceNames();
    }
    return parsed.groupNames();
  }

  /** 上游 remove(scope: String)：按源时同时匹配名字与 url */
  remove(item: string): void {
    const parsed: BookSearchScope = new BookSearchScope(this.scopeValue);
    if (parsed.isSource()) {
      const kept: ScopeSourceItem[] = [];
      for (const source of parsed.sourceItems()) {
        if (source.name === item || source.url === item) {
          continue;
        }
        kept.push(source);
      }
      this.scopeValue = BookSearchScope.encodeSources(kept);
      return;
    }
    const groups: string[] = [];
    for (const name of parsed.groupNames()) {
      if (name !== item) {
        groups.push(name);
      }
    }
    this.scopeValue = BookSearchScope.encodeGroups(groups);
  }

  /** 上游 sanitizeSourceName + encodeSourceScope */
  private static encodeSourceScope(name: string, url: string): string {
    return BookSearchScope.encodeSource(name.replace(/:/g, '').replace(/,/g, ''), url);
  }
}
