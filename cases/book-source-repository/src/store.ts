// 转写面：上游 BookSourceRepository.kt（216 行 / 42 个方法，闭包内为逐字节真身）1:1 转写，
// 加上它落点的 BookSourceDao 默认方法口径与 book_sources_part VIEW 投影（DAO 在闭包内也是上游真身）。
//
// 转写约定（与 harness/Main.kt 一一对应）：
// - Flow<T> → 同步快照数组：上游每个 flow* 只被 first() 取一次快照，转写直接返回数组。
// - suspend + withContext(Dispatchers.IO) → 同步方法：块内无挂起点，桩的 withContext 是透传语义。
// - vararg → 数组参数；Kotlin 的 copy(customOrder = x) → 展开对象覆盖。
// - Kotlin sortedBy 是稳定排序 → Array.prototype.sort（V8 稳定）同口径。
// - Kotlin HashSet 的迭代序（addGroup 拼分组串用到）→ javaHashSetOrder()：模拟 Java HashMap 的
//   桶下标 (h ^ h>>>16) & (capacity-1)，按桶升序、桶内按插入序。
// - SQLite LIKE 对 ASCII 大小写不敏感 → asciiLower 后 includes；非 ASCII 按码点精确匹配。
// - textUtilsJoin 对应 android.text.TextUtils.join(String.valueOf 逐项 + delimiter)。

export interface BookSource {
  bookSourceUrl: string;
  bookSourceName: string;
  bookSourceGroup: string | null;
  bookSourceType: number;
  bookUrlPattern: string | null;
  customOrder: number;
  enabled: boolean;
  enabledExplore: boolean;
  loginUrl: string | null;
  exploreUrl: string | null;
  homepageModules: string | null;
  lastUpdateTime: number;
  respondTime: number;
  weight: number;
  bookSourceComment: string | null;
  variableComment: string | null;
}

export interface BookSourcePart {
  bookSourceUrl: string;
  bookSourceName: string;
  bookSourceGroup: string | null;
  customOrder: number;
  enabled: boolean;
  enabledExplore: boolean;
  hasLoginUrl: boolean;
  lastUpdateTime: number;
  respondTime: number;
  weight: number;
  hasExploreUrl: boolean;
}

/** ArkTS 不收 Partial<T>：显式 patch 接口代替（adapt-arkts 的 partial-remaining 归零）。 */
export interface BookSourcePatch {
  bookSourceUrl?: string;
  bookSourceName?: string;
  bookSourceGroup?: string | null;
  bookSourceType?: number;
  bookUrlPattern?: string | null;
  customOrder?: number;
  enabled?: boolean;
  enabledExplore?: boolean;
  loginUrl?: string | null;
  exploreUrl?: string | null;
  homepageModules?: string | null;
  lastUpdateTime?: number;
  respondTime?: number;
  weight?: number;
  bookSourceComment?: string | null;
  variableComment?: string | null;
}

export interface BookSourcePartPatch {
  bookSourceUrl?: string;
  bookSourceName?: string;
  bookSourceGroup?: string | null;
  customOrder?: number;
  enabled?: boolean;
  enabledExplore?: boolean;
  hasLoginUrl?: boolean;
  lastUpdateTime?: number;
  respondTime?: number;
  weight?: number;
  hasExploreUrl?: boolean;
}

export function makeBookSource(fields: BookSourcePatch): BookSource {
  const source: BookSource = {
    bookSourceUrl: "",
    bookSourceName: "",
    bookSourceGroup: null,
    bookSourceType: 0,
    bookUrlPattern: null,
    customOrder: 0,
    enabled: true,
    enabledExplore: true,
    loginUrl: null,
    exploreUrl: null,
    homepageModules: null,
    lastUpdateTime: 0,
    respondTime: 180000,
    weight: 0,
    bookSourceComment: null,
    variableComment: null,
  };
  return { ...source, ...fields };
}

export function makeBookSourcePart(fields: BookSourcePartPatch): BookSourcePart {
  const part: BookSourcePart = {
    bookSourceUrl: "",
    bookSourceName: "",
    bookSourceGroup: null,
    customOrder: 0,
    enabled: true,
    enabledExplore: true,
    hasLoginUrl: false,
    lastUpdateTime: 0,
    respondTime: 180000,
    weight: 0,
    hasExploreUrl: false,
  };
  return { ...part, ...fields };
}

function copySource(source: BookSource): BookSource {
  return { ...source };
}

/** Kotlin String.isBlank()：空串或只含空白。 */
export function isBlank(value: string | null): boolean {
  if (value === null) return true;
  if (value === "") return true;
  return !/[^\s]/u.test(value);
}

/** 上游 utils/StringExtensions.kt L88-95 的逐字对应。 */
export function splitNotBlank(value: string, regex: RegExp): string[] {
  const out: string[] = [];
  for (const piece of value.split(regex)) {
    const trimmed: string = piece.trim();
    if (!isBlank(trimmed)) out.push(trimmed);
  }
  return out;
}

/** 上游 AppPattern.splitGroupRegex = Regex("[,;，；]")。 */
export const SPLIT_GROUP_REGEX: RegExp = /[,;，；]/;

/** android.text.TextUtils.join(delimiter, iterable) 的逐字对应。 */
export function textUtilsJoin(delimiter: string, tokens: string[]): string {
  return tokens.join(delimiter);
}

/** java.util.Locale.CHINA 的 Collator 口径（本 case 的分组全为小写 ASCII，与码点序一致）。 */
const COLLATOR: Intl.Collator = new Intl.Collator("zh-CN");

export function cnCompare(left: string, right: string): number {
  return COLLATOR.compare(left, right);
}

/** java.lang.String.hashCode()。 */
function javaStringHash(value: string): number {
  let hash: number = 0;
  for (let i = 0; i < value.length; i++) {
    hash = (Math.imul(hash, 31) + value.charCodeAt(i)) | 0;
  }
  return hash;
}

/**
 * Kotlin `List.toHashSet()` 的迭代序（addGroup / getInvalidGroupNames 拼串用到）。
 * HashMap 默认容量 16、负载因子 0.75；元素 ≤ 12 时桶数仍为 16。迭代序 = 桶下标升序，桶内按插入序。
 */
export function javaHashSetOrder(values: string[]): string[] {
  let capacity: number = 16;
  while (values.length > capacity * 0.75) capacity = capacity * 2;
  const buckets: string[][] = [];
  for (let i = 0; i < capacity; i++) buckets.push([]);
  for (const value of values) {
    const hash: number = javaStringHash(value);
    const index: number = (hash ^ (hash >>> 16)) & (capacity - 1);
    buckets[index].push(value);
  }
  const out: string[] = [];
  for (const bucket of buckets) for (const value of bucket) out.push(value);
  return out;
}

function hasLoginUrl(source: BookSource): boolean {
  return source.loginUrl !== null && source.loginUrl.trim() !== "";
}

function hasExploreUrl(source: BookSource): boolean {
  return source.exploreUrl !== null && source.exploreUrl.trim() !== "";
}

function asciiLower(value: string): string {
  let out: string = "";
  for (let i = 0; i < value.length; i++) {
    const code: number = value.charCodeAt(i);
    out += String.fromCharCode(code >= 65 && code <= 90 ? code + 32 : code);
  }
  return out;
}

function sqlLikeContains(haystack: string | null, needle: string): boolean {
  if (haystack === null) return false;
  return asciiLower(haystack).includes(asciiLower(needle));
}

function groupBoundaryMatch(group: string | null, key: string): boolean {
  if (group === null) return false;
  if (group === key) return true;
  return group.split(",").some((it: string) => it === key);
}

/** 上游 book_sources_part DATABASE VIEW 的投影式。 */
function viewOf(source: BookSource): BookSourcePart {
  return {
    bookSourceUrl: source.bookSourceUrl,
    bookSourceName: source.bookSourceName,
    bookSourceGroup: source.bookSourceGroup,
    customOrder: source.customOrder,
    enabled: source.enabled,
    enabledExplore: source.enabledExplore,
    hasLoginUrl: hasLoginUrl(source),
    lastUpdateTime: source.lastUpdateTime,
    respondTime: source.respondTime,
    weight: source.weight,
    hasExploreUrl: hasExploreUrl(source),
  };
}

/**
 * BookSourceDao 的内存实现：@Query/@Insert/@Update/@Delete 那一层（上游交给 Room 生成 SQL）的语义复刻，
 * 外加 13 个带函数体的默认方法（那些在闭包内是上游字节，这里必须逐字转写才可能过 golden）。
 */
export class BookSourceDaoStub {
  private rows: BookSource[] = [];
  deleteByKeyCalls: string[] = [];

  seed(...sources: BookSource[]): void {
    for (const source of sources) this.insert(source);
  }

  dump(): string {
    return this.sorted()
      .map((it: BookSource) =>
        [it.bookSourceUrl, String(it.customOrder), String(it.enabled), String(it.enabledExplore), it.bookSourceGroup ?? ""].join("|"),
      )
      .join(";");
  }

  private sorted(): BookSource[] {
    return this.rows.slice().sort((a: BookSource, b: BookSource) => a.customOrder - b.customOrder);
  }

  private put(source: BookSource): void {
    const index: number = this.rows.findIndex((it: BookSource) => it.bookSourceUrl === source.bookSourceUrl);
    if (index >= 0) this.rows[index] = source;
    else this.rows.push(source);
  }

  private removeByUrl(url: string): void {
    this.rows = this.rows.filter((it: BookSource) => it.bookSourceUrl !== url);
  }

  private unprocessedGroups(sources: BookSource[]): string[] {
    const out: string[] = [];
    for (const source of sources) {
      const group: string | null = source.bookSourceGroup;
      if (group === null || group.trim() === "") continue;
      if (!out.includes(group)) out.push(group);
    }
    return out;
  }

  // ---- @Query 抽象成员 ----

  allCount(): number {
    return this.rows.length;
  }

  has(key: string): boolean {
    return this.rows.some((it: BookSource) => it.bookSourceUrl === key);
  }

  getBookSource(key: string): BookSource | null {
    const hit: BookSource | undefined = this.sorted().find((it: BookSource) => it.bookSourceUrl === key);
    return hit === undefined ? null : copySource(hit);
  }

  getBookSourcePart(key: string): BookSourcePart | null {
    const hit: BookSource | undefined = this.sorted().find((it: BookSource) => it.bookSourceUrl === key);
    return hit === undefined ? null : viewOf(hit);
  }

  getBookSourceAddBook(baseUrl: string): BookSource | null {
    const hit: BookSource | undefined = this.sorted().find(
      (it: BookSource) => it.enabled && it.bookSourceUrl === baseUrl,
    );
    return hit === undefined ? null : copySource(hit);
  }

  getByGroup(group: string): BookSource[] {
    return this.sorted()
      .filter((it: BookSource) => sqlLikeContains(it.bookSourceGroup, group))
      .map(copySource);
  }

  groupSearch(searchKey: string): BookSource[] {
    return this.sorted()
      .filter((it: BookSource) => groupBoundaryMatch(it.bookSourceGroup, searchKey))
      .map(copySource);
  }

  search(searchKey: string): BookSource[] {
    return this.sorted()
      .filter(
        (it: BookSource) =>
          sqlLikeContains(it.bookSourceName, searchKey) ||
          sqlLikeContains(it.bookSourceGroup, searchKey) ||
          sqlLikeContains(it.bookSourceUrl, searchKey) ||
          sqlLikeContains(it.bookSourceComment, searchKey),
      )
      .map(copySource);
  }

  flowAll(): BookSourcePart[] {
    return this.sorted().map(viewOf);
  }

  flowEnabled(): BookSourcePart[] {
    return this.sorted().filter((it: BookSource) => it.enabled).map(viewOf);
  }

  flowHomepageModules(): BookSource[] {
    return this.sorted()
      .filter((it: BookSource) => it.enabled && it.enabledExplore && it.homepageModules !== null)
      .map(copySource);
  }

  flowExploreSources(): BookSource[] {
    return this.sorted().filter((it: BookSource) => it.enabled && it.enabledExplore).map(copySource);
  }

  flowExploreSourceParts(): BookSourcePart[] {
    return this.sorted().filter((it: BookSource) => it.enabled && it.enabledExplore).map(viewOf);
  }

  flowGroupsUnProcessed(): string[] {
    return this.unprocessedGroups(this.sorted());
  }

  get hasBookUrlPattern(): BookSourcePart[] {
    return this.sorted()
      .filter((it: BookSource) => it.enabled && this.hasPattern(it) && it.bookUrlPattern !== "NONE")
      .map(viewOf);
  }

  private hasPattern(source: BookSource): boolean {
    if (source.bookUrlPattern === null) return false;
    return source.bookUrlPattern.trim() !== "";
  }

  get noGroup(): BookSource[] {
    return this.sorted().filter((it: BookSource) => it.bookSourceGroup === null || it.bookSourceGroup === "").map(copySource);
  }

  get all(): BookSource[] {
    return this.sorted().map(copySource);
  }

  get allPart(): BookSourcePart[] {
    return this.sorted().map(viewOf);
  }

  get allEnabled(): BookSource[] {
    return this.sorted().filter((it: BookSource) => it.enabled).map(copySource);
  }

  get allEnabledPart(): BookSourcePart[] {
    return this.sorted().filter((it: BookSource) => it.enabled).map(viewOf);
  }

  get allDisabled(): BookSource[] {
    return this.sorted().filter((it: BookSource) => !it.enabled).map(copySource);
  }

  get allNoGroup(): BookSource[] {
    return this.sorted()
      .filter(
        (it: BookSource) =>
          it.bookSourceGroup === null || it.bookSourceGroup === "" || sqlLikeContains(it.bookSourceGroup, "未分组"),
      )
      .map(copySource);
  }

  get allEnabledExplore(): BookSource[] {
    return this.sorted().filter((it: BookSource) => it.enabledExplore).map(copySource);
  }

  get allDisabledExplore(): BookSource[] {
    return this.sorted().filter((it: BookSource) => !it.enabledExplore).map(copySource);
  }

  /** 上游 L255：loginUrl is not null and loginUrl != ''（**不 trim**，与 view 的 hasLoginUrl 是两个口径）。 */
  get allLogin(): BookSource[] {
    return this.sorted()
      .filter((it: BookSource) => it.loginUrl !== null && it.loginUrl !== "")
      .map(copySource);
  }

  get allTextEnabledPart(): BookSourcePart[] {
    return this.sorted().filter((it: BookSource) => it.enabled && it.bookSourceType === 0).map(viewOf);
  }

  get allGroupsUnProcessed(): string[] {
    return this.unprocessedGroups(this.sorted());
  }

  get minOrder(): number {
    if (this.rows.length === 0) return 0;
    let min: number = this.rows[0].customOrder;
    for (const row of this.rows) if (row.customOrder < min) min = row.customOrder;
    return min;
  }

  get maxOrder(): number {
    if (this.rows.length === 0) return 0;
    let max: number = this.rows[0].customOrder;
    for (const row of this.rows) if (row.customOrder > max) max = row.customOrder;
    return max;
  }

  insert(...sources: BookSource[]): void {
    for (const source of sources) this.put(copySource(source));
  }

  update(...sources: BookSource[]): void {
    for (const source of sources) this.put(copySource(source));
  }

  delete(...sources: BookSource[]): void {
    for (const source of sources) this.removeByUrl(source.bookSourceUrl);
  }

  deleteByKey(key: string): void {
    this.deleteByKeyCalls.push(key);
    this.removeByUrl(key);
  }

  enable(bookSourceUrl: string, enable: boolean): void {
    this.patch(bookSourceUrl, (it: BookSource) => ({ ...it, enabled: enable }));
  }

  enableExplore(bookSourceUrl: string, enable: boolean): void {
    this.patch(bookSourceUrl, (it: BookSource) => ({ ...it, enabledExplore: enable }));
  }

  upOrder(bookSourceUrl: string, customOrder: number): void {
    this.patch(bookSourceUrl, (it: BookSource) => ({ ...it, customOrder: customOrder }));
  }

  upGroup(bookSourceUrl: string, bookSourceGroup: string): void {
    this.patch(bookSourceUrl, (it: BookSource) => ({ ...it, bookSourceGroup: bookSourceGroup }));
  }

  private patch(url: string, transform: (source: BookSource) => BookSource): void {
    const index: number = this.rows.findIndex((it: BookSource) => it.bookSourceUrl === url);
    if (index >= 0) this.rows[index] = transform(this.rows[index]);
  }

  // ---- 上游 DAO 的 13 个默认方法（带函数体，闭包内是真身） ----

  /** 上游 L302-306。 */
  deleteParts(bookSources: BookSourcePart[]): void {
    for (const part of bookSources) this.deleteByKey(part.bookSourceUrl);
  }

  /** 上游 L315-321。 */
  moveToTop(sourceUrl: string): number | null {
    const source: BookSource | null = this.getBookSource(sourceUrl);
    if (source === null) return null;
    const moved: BookSource = { ...source, customOrder: this.minOrder - 1 };
    this.update(moved);
    return moved.customOrder;
  }

  /** 上游 L323-329。 */
  moveToBottom(sourceUrl: string): number | null {
    const source: BookSource | null = this.getBookSource(sourceUrl);
    if (source === null) return null;
    const moved: BookSource = { ...source, customOrder: this.maxOrder + 1 };
    this.update(moved);
    return moved.customOrder;
  }

  /** 上游 L340-344。 */
  enableParts(enable: boolean, bookSources: BookSourcePart[]): void {
    for (const part of bookSources) this.enable(part.bookSourceUrl, enable);
  }

  /** 上游 L350-354。 */
  enableExploreParts(enable: boolean, bookSources: BookSourcePart[]): void {
    for (const part of bookSources) this.enableExplore(part.bookSourceUrl, enable);
  }

  /** 上游 L363-367。 */
  upOrderParts(bookSources: BookSourcePart[]): void {
    for (const part of bookSources) this.upOrder(part.bookSourceUrl, part.customOrder);
  }

  /** 上游 L380-384。 */
  upGroupParts(bookSources: BookSourcePart[]): void {
    for (const part of bookSources) {
      if (part.bookSourceGroup !== null) this.upGroup(part.bookSourceUrl, part.bookSourceGroup);
    }
  }

  /** 上游 L386-397。 */
  dealGroups(list: string[]): string[] {
    const groups: string[] = [];
    for (const value of list) {
      for (const group of splitNotBlank(value, SPLIT_GROUP_REGEX)) {
        if (!groups.includes(group)) groups.push(group);
      }
    }
    return groups.sort(cnCompare);
  }

  /** 上游 L398。 */
  allGroups(): string[] {
    return this.dealGroups(this.allGroupsUnProcessed);
  }
}

/** 上游 help/source/SourceHelp.kt 的转发面替身：只记调用，不删任何行。 */
export class SourceHelp {
  deletePartsCalls: string[][] = [];
  deleteSourceCalls: string[] = [];

  reset(): void {
    this.deletePartsCalls = [];
    this.deleteSourceCalls = [];
  }

  deleteBookSourceParts(sources: BookSourcePart[]): void {
    this.deletePartsCalls.push(sources.map((it: BookSourcePart) => it.bookSourceUrl));
  }

  deleteBookSource(key: string): void {
    this.deleteSourceCalls.push(key);
  }
}

/**
 * 转写主体：上游 BookSourceRepository（216 行 / 42 个方法）。
 * 方法名、参数名、调用顺序与上游逐条对齐；实现差异只有 Flow→数组、suspend→同步、vararg→数组。
 */
export class BookSourceRepository {
  private bookSourceDao: BookSourceDaoStub;
  private sourceHelp: SourceHelp;

  constructor(bookSourceDao: BookSourceDaoStub, sourceHelp: SourceHelp) {
    this.bookSourceDao = bookSourceDao;
    this.sourceHelp = sourceHelp;
  }

  flowAll(): BookSourcePart[] {
    return this.bookSourceDao.flowAll();
  }

  flowEnabled(): BookSourcePart[] {
    return this.bookSourceDao.flowEnabled();
  }

  flowGroups(): string[] {
    return this.bookSourceDao.dealGroups(this.bookSourceDao.flowGroupsUnProcessed());
  }

  flowHomepageModules(): BookSource[] {
    return this.bookSourceDao.flowHomepageModules();
  }

  flowExploreSources(): BookSource[] {
    return this.bookSourceDao.flowExploreSources();
  }

  flowExploreSourceParts(): BookSourcePart[] {
    return this.bookSourceDao.flowExploreSourceParts();
  }

  getBookSource(sourceUrl: string): BookSource | null {
    return this.bookSourceDao.getBookSource(sourceUrl);
  }

  getBookSourcePart(sourceUrl: string): BookSourcePart | null {
    return this.bookSourceDao.getBookSourcePart(sourceUrl);
  }

  getBookSourceSync(sourceUrl: string): BookSource | null {
    return this.bookSourceDao.getBookSource(sourceUrl);
  }

  has(bookSourceUrl: string): boolean {
    return this.bookSourceDao.has(bookSourceUrl);
  }

  getBookSourceAddBook(baseUrl: string): BookSource | null {
    return this.bookSourceDao.getBookSourceAddBook(baseUrl);
  }

  getHasBookUrlPattern(): BookSourcePart[] {
    return this.bookSourceDao.hasBookUrlPattern;
  }

  getAllEnabledPart(): BookSourcePart[] {
    return this.bookSourceDao.allEnabledPart;
  }

  getAllPart(): BookSourcePart[] {
    return this.bookSourceDao.allPart;
  }

  moveToEdge(sources: BookSourcePart[], toTop: boolean): void {
    const selected: BookSourcePart[] = sources.slice().sort((a: BookSourcePart, b: BookSourcePart) => a.customOrder - b.customOrder);
    const start: number = toTop ? this.bookSourceDao.minOrder - selected.length : this.bookSourceDao.maxOrder + 1;
    const reordered: BookSourcePart[] = selected.map((part: BookSourcePart, index: number) => ({
      ...part,
      customOrder: start + index,
    }));
    this.bookSourceDao.upOrderParts(reordered);
  }

  getAllTextEnabledPart(): BookSourcePart[] {
    return this.bookSourceDao.allTextEnabledPart;
  }

  topSources(sources: BookSourcePart[]): void {
    const minOrder: number = this.bookSourceDao.minOrder - 1;
    const reorderedSources: BookSourcePart[] = sources
      .slice()
      .sort((a: BookSourcePart, b: BookSourcePart) => a.customOrder - b.customOrder)
      .map((source: BookSourcePart, index: number) => ({ ...source, customOrder: minOrder - index }));
    this.bookSourceDao.upOrderParts(reorderedSources);
  }

  bottomSources(sources: BookSourcePart[]): void {
    const maxOrder: number = this.bookSourceDao.maxOrder + 1;
    const reorderedSources: BookSourcePart[] = sources
      .slice()
      .sort((a: BookSourcePart, b: BookSourcePart) => a.customOrder - b.customOrder)
      .map((source: BookSourcePart, index: number) => ({ ...source, customOrder: maxOrder + index }));
    this.bookSourceDao.upOrderParts(reorderedSources);
  }

  deleteSourceParts(sources: BookSourcePart[]): void {
    this.sourceHelp.deleteBookSourceParts(sources);
  }

  deleteSource(sourceUrl: string): void {
    this.sourceHelp.deleteBookSource(sourceUrl);
  }

  disableSource(sourceUrl: string): void {
    const source: BookSource | null = this.bookSourceDao.getBookSource(sourceUrl);
    if (source !== null) {
      const disabled: BookSource = { ...source, enabled: false };
      this.bookSourceDao.update(disabled);
    }
  }

  moveSourceToTop(sourceUrl: string): number | null {
    return this.bookSourceDao.moveToTop(sourceUrl);
  }

  moveSourceToBottom(sourceUrl: string): number | null {
    return this.bookSourceDao.moveToBottom(sourceUrl);
  }

  updateSources(sources: BookSource[]): void {
    this.bookSourceDao.update(...sources);
  }

  updateOrder(sources: BookSourcePart[]): void {
    this.bookSourceDao.upOrderParts(sources);
  }

  setEnabledParts(enabled: boolean, sources: BookSourcePart[]): void {
    this.bookSourceDao.enableParts(enabled, sources);
  }

  setEnabled(sourceUrl: string, enabled: boolean): void {
    this.bookSourceDao.enable(sourceUrl, enabled);
  }

  setExploreEnabled(enabled: boolean, sources: BookSourcePart[]): void {
    this.bookSourceDao.enableExploreParts(enabled, sources);
  }

  updateGroups(sources: BookSourcePart[]): void {
    this.bookSourceDao.upGroupParts(sources);
  }

  getAll(): BookSource[] {
    return this.bookSourceDao.all;
  }

  getAllEnabled(): BookSource[] {
    return this.bookSourceDao.allEnabled;
  }

  getAllDisabled(): BookSource[] {
    return this.bookSourceDao.allDisabled;
  }

  getAllLogin(): BookSource[] {
    return this.bookSourceDao.allLogin;
  }

  getAllNoGroup(): BookSource[] {
    return this.bookSourceDao.allNoGroup;
  }

  getAllExploreEnabled(): BookSource[] {
    return this.bookSourceDao.allEnabledExplore;
  }

  getAllExploreDisabled(): BookSource[] {
    return this.bookSourceDao.allDisabledExplore;
  }

  getByGroup(group: string): BookSource[] {
    return this.bookSourceDao.getByGroup(group);
  }

  searchByGroup(group: string): BookSource[] {
    return this.bookSourceDao.groupSearch(group);
  }

  search(searchKey: string): BookSource[] {
    return this.bookSourceDao.search(searchKey);
  }

  getNoGroup(): BookSource[] {
    return this.bookSourceDao.noGroup;
  }

  delete(source: BookSource): void {
    this.bookSourceDao.delete(source);
  }

  insert(source: BookSource): void {
    this.bookSourceDao.insert(source);
  }
}

/** 上游 BookSource.addGroup / removeGroup / hasGroup / getInvalidGroupNames / getDisPlayNameGroup 的逐字对应。 */
export class BookSourceGroups {
  static addGroup(source: BookSource, groups: string): BookSource {
    if (source.bookSourceGroup !== null) {
      const set: string[] = javaHashSetOrder(splitNotBlank(source.bookSourceGroup, SPLIT_GROUP_REGEX));
      for (const group of splitNotBlank(groups, SPLIT_GROUP_REGEX)) {
        if (!set.includes(group)) set.push(group);
      }
      source.bookSourceGroup = textUtilsJoin(",", set);
    }
    if (isBlank(source.bookSourceGroup)) source.bookSourceGroup = groups;
    return source;
  }

  static removeGroup(source: BookSource, groups: string): BookSource {
    if (source.bookSourceGroup !== null) {
      let set: string[] = javaHashSetOrder(splitNotBlank(source.bookSourceGroup, SPLIT_GROUP_REGEX));
      const removed: string[] = splitNotBlank(groups, SPLIT_GROUP_REGEX);
      set = set.filter((it: string) => !removed.includes(it));
      source.bookSourceGroup = textUtilsJoin(",", set);
    }
    return source;
  }

  static hasGroup(source: BookSource, group: string): boolean {
    if (source.bookSourceGroup !== null) {
      return splitNotBlank(source.bookSourceGroup, SPLIT_GROUP_REGEX).includes(group);
    }
    return false;
  }

  static getInvalidGroupNames(source: BookSource): string {
    if (source.bookSourceGroup === null) return "";
    const set: string[] = javaHashSetOrder(splitNotBlank(source.bookSourceGroup, SPLIT_GROUP_REGEX));
    return set.filter((it: string) => it.includes("失效") || it === "校验超时").join(", ");
  }

  static getDisPlayNameGroup(source: BookSource): string {
    if (isBlank(source.bookSourceGroup)) return source.bookSourceName;
    return source.bookSourceName + " (" + (source.bookSourceGroup ?? "") + ")";
  }
}

/** 上游 BookSourcePart.addGroup / removeGroup / getDisPlayNameGroup 的逐字对应。 */
export class BookSourcePartGroups {
  static addGroup(part: BookSourcePart, groups: string): void {
    if (part.bookSourceGroup !== null) {
      const set: string[] = javaHashSetOrder(splitNotBlank(part.bookSourceGroup, SPLIT_GROUP_REGEX));
      for (const group of splitNotBlank(groups, SPLIT_GROUP_REGEX)) {
        if (!set.includes(group)) set.push(group);
      }
      part.bookSourceGroup = textUtilsJoin(",", set);
    }
    if (isBlank(part.bookSourceGroup)) part.bookSourceGroup = groups;
  }

  static removeGroup(part: BookSourcePart, groups: string): void {
    if (part.bookSourceGroup !== null) {
      let set: string[] = javaHashSetOrder(splitNotBlank(part.bookSourceGroup, SPLIT_GROUP_REGEX));
      const removed: string[] = splitNotBlank(groups, SPLIT_GROUP_REGEX);
      set = set.filter((it: string) => !removed.includes(it));
      part.bookSourceGroup = textUtilsJoin(",", set);
    }
  }

  static getDisPlayNameGroup(part: BookSourcePart): string {
    if (isBlank(part.bookSourceGroup)) return part.bookSourceName;
    return part.bookSourceName + " (" + (part.bookSourceGroup ?? "") + ")";
  }
}

