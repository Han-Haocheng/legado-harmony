/**
 * 上游：app/src/main/java/io/legado/app/help/source/BookSourceExtensions.kt（136 行）
 *
 * 书源发现分类：getExploreInfoMap（InfoMap LRU(99)）、BookSource.exploreKinds / BookSourcePart.exploreKinds（JSON /
 * 文本 A::B / <js>·@js: 求值 + 内存/磁盘缓存 + 每源互斥）、clearExploreKindsCache、exploreKindsJson、getBookType。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H5」）：
 *  - Kotlin 扩展函数 → ArkTS 自由函数（接收者收成第一参数）；BookSource 上的同名方法保留为委托
 *    （BookSource.exploreKinds / clearExploreKindsCache 由本文件 canonical 实现；BookSourcePart 的 getBookSource()
 *    在产品实体上未落，Part 版本收成可注入 BookSourceLookup 参数）；
 *  - kotlinx.coroutines.sync.Mutex / withLock → 本文件 SourceKindMutex（FIFO 串行队列，按 bookSourceUrl 分桶）；
 *  - ConcurrentHashMap<String, List<ExploreKind>> → Map（单线程事件循环；失效范围：多线程并发）；
 *  - androidx.collection.LruCache<String, InfoMap>(99) → Map 保插入序 + 访问刷新 + 超 99 删最旧；
 *  - ACache.get("explore") → 产品 CacheManager 文件段（getFile/putFile/delete；缓存键 = SourceScopeBindings.exploreKindsKey，
 *    与上游 md5(bookSourceUrl + exploreUrl) 的键形差异见 SourceScopeBindings 头注）；
 *  - evalJS(jsStr) { put("infoMap", exploreInfoMap) }（Rhino）→ SourceScopeEvaluator.evalSourceJs + 把 InfoMap 内容
 *    序列化为 JSON 作 infoMap 绑定（上游是传入 Java Map 对象；产品 JS 宿主按 JSON 对象承载 infoMap，put/get 方法面
 *    缺口与既有 js-host-source-scope-a3 口径一致）；
 *  - GSON.fromJsonArray<ExploreKind> → 产品既有 ExploreKind JSON 字段解析（与 BookSource.ets 原内联实现同源，已迁到本文件）；
 *  - 上游 printOnDebug() → Logger.error 记一行（不改变返回内容）。
 */
import { BookSource } from '../../data/entities/BookSource';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { ExploreKind } from '../../data/entities/rule/ExploreKind';
import { FlexChildStyle } from '../../data/entities/rule/FlexChildStyle';
import { InfoMap } from '../../utils/InfoMap';
import { CacheManager } from '../CacheManager';
import { SourceScopeEvaluator } from '../../service/jsengine/SourceScopeEvaluator';
import { exploreKindsKey, extractExploreJsStr } from '../../service/jsengine/SourceScopeBindings';
import { BookSourceType } from '../../constant/BookSourceType';
import { BookType } from '../../constant/BookType';
import { Logger } from '../../utils/AppLog';

/** 上游 BookSourcePart.getBookSource()（appDb.bookSourceDao.getBookSource，本端实体未落）→ 可注入查询端口。 */
export type BookSourceLookup = (bookSourceUrl: string) => Promise<BookSource | null>;

/** 上游 Mutex + withLock 的最小串行队列（按 bookSourceUrl 分桶）。 */
class SourceKindMutex {
  private busy: boolean = false;
  private waiters: (() => void)[] = [];

  async runExclusive<T>(block: () => Promise<T>): Promise<T> {
    if (this.busy || this.waiters.length > 0) {
      await new Promise<void>((resolve: () => void) => {
        this.waiters.push(resolve);
      });
    } else {
      this.busy = true;
    }
    try {
      return await block();
    } finally {
      const next: (() => void) | undefined = this.waiters.shift();
      if (next !== undefined) {
        next();
      } else {
        this.busy = false;
      }
    }
  }
}

/** 上游 mutexMap by lazy { hashMapOf<String, Mutex>() } */
const mutexMap: Map<string, SourceKindMutex> = new Map<string, SourceKindMutex>();

/** 上游 exploreKindsMap by lazy { ConcurrentHashMap<String, List<ExploreKind>>() } */
const exploreKindsMap: Map<string, ExploreKind[]> = new Map<string, ExploreKind[]>();

/** 上游 exploreInfoMapList by lazy { LruCache<String, InfoMap>(99) }（Map 保插入序 + 访问刷新 + 容量 99）。 */
const exploreInfoMapList: Map<string, InfoMap> = new Map<string, InfoMap>();
const EXPLORE_INFO_MAP_CAPACITY: number = 99;

export function getExploreInfoMap(sourceUrl: string): InfoMap {
  const hit: InfoMap | undefined = exploreInfoMapList.get(sourceUrl);
  if (hit !== undefined) {
    // LruCache.get 把命中项移到队尾（最近使用）
    exploreInfoMapList.delete(sourceUrl);
    exploreInfoMapList.set(sourceUrl, hit);
    return hit;
  }
  const created: InfoMap = new InfoMap(sourceUrl);
  exploreInfoMapList.set(sourceUrl, created);
  if (exploreInfoMapList.size > EXPLORE_INFO_MAP_CAPACITY) {
    const keys: string[] = [];
    exploreInfoMapList.forEach((_value: InfoMap, key: string) => {
      keys.push(key);
    });
    exploreInfoMapList.delete(keys[0]);
  }
  return created;
}

function mutexOf(bookSourceUrl: string): SourceKindMutex {
  let mutex: SourceKindMutex | undefined = mutexMap.get(bookSourceUrl);
  if (mutex === undefined) {
    mutex = new SourceKindMutex();
    mutexMap.set(bookSourceUrl, mutex);
  }
  return mutex;
}

function getExploreKindsKey(source: BookSource): string {
  return exploreKindsKey(source.bookSourceUrl, source.exploreUrl ?? '');
}

/** 上游 BookSourcePart.getExploreKindsKey() = getBookSource()!!.getExploreKindsKey() */
async function getExploreKindsKeyOfPart(part: BookSourcePart, lookup: BookSourceLookup): Promise<string> {
  const source: BookSource | null = await lookup(part.bookSourceUrl);
  if (source === null) {
    throw new Error('BookSourcePart.getBookSource() 返回 null');
  }
  return getExploreKindsKey(source);
}

/** 上游 suspend fun BookSourcePart.exploreKinds(): List<ExploreKind> = getBookSource()!!.exploreKinds() */
export async function exploreKindsOfPart(part: BookSourcePart, lookup: BookSourceLookup): Promise<ExploreKind[]> {
  const source: BookSource | null = await lookup(part.bookSourceUrl);
  if (source === null) {
    throw new Error('BookSourcePart.getBookSource() 返回 null');
  }
  return await exploreKindsOf(source);
}

/** 上游 suspend fun BookSource.exploreKinds(): List<ExploreKind> */
export async function exploreKindsOf(source: BookSource): Promise<ExploreKind[]> {
  const exploreUrl: string | null = source.exploreUrl;
  const key: string = getExploreKindsKey(source);
  const cachedKinds: ExploreKind[] | undefined = exploreKindsMap.get(key);
  if (cachedKinds !== undefined) {
    return cachedKinds;
  }
  if (exploreUrl === null || exploreUrl.trim().length === 0) {
    return [];
  }
  const mutex: SourceKindMutex = mutexOf(source.bookSourceUrl);
  return await mutex.runExclusive<ExploreKind[]>(async (): Promise<ExploreKind[]> => {
    const hit: ExploreKind[] | undefined = exploreKindsMap.get(key);
    if (hit !== undefined) {
      return hit;
    }
    const kinds: ExploreKind[] = [];
    try {
      let ruleStr: string = exploreUrl;
      if (isJsRuleText(exploreUrl)) {
        const cached: string | null = CacheManager.getFile(key);
        ruleStr = cached === null ? '' : cached;
        if (ruleStr.trim().length === 0) {
          const exploreInfoMap: InfoMap = getExploreInfoMap(source.bookSourceUrl);
          const jsStr: string = extractExploreJsStr(exploreUrl);
          const evaluated: Object | null = SourceScopeEvaluator.evalSourceJs(source.jsLib, source.bookSourceUrl,
            infoMapJson(exploreInfoMap), jsStr);
          ruleStr = evaluated === null ? 'null' : String(evaluated).trim();
          CacheManager.putFile(key, ruleStr, 0);
        }
      }
      if (isJsonArrayText(ruleStr)) {
        const parsed: ExploreKind[] = parseExploreKindsJsonStrict(ruleStr);
        for (let i: number = 0; i < parsed.length; i++) {
          kinds.push(parsed[i]);
        }
      } else {
        const segments: string[] = splitRuleSegments(ruleStr);
        for (let i: number = 0; i < segments.length; i++) {
          const kindCfg: string[] = splitKindCfg(segments[i]);
          const kind: ExploreKind = new ExploreKind();
          kind.title = kindCfg[0];
          kind.url = kindCfg.length > 1 ? kindCfg[1] : null;
          kinds.push(kind);
        }
      }
    } catch (err) {
      const message: string = err instanceof Error ? err.message : String(err);
      const stack: string = err instanceof Error && err.stack !== undefined ? err.stack : String(err);
      const errorKind: ExploreKind = new ExploreKind();
      errorKind.title = 'ERROR:' + message;
      errorKind.url = stack;
      kinds.push(errorKind);
      Logger.error('exploreKinds fail [' + source.bookSourceName + ']: ' + message);
    }
    exploreKindsMap.set(key, kinds);
    return kinds;
  });
}

/** 上游 suspend fun BookSourcePart.clearExploreKindsCache() */
export async function clearExploreKindsCacheOfPart(part: BookSourcePart, lookup: BookSourceLookup): Promise<void> {
  const key: string = await getExploreKindsKeyOfPart(part, lookup);
  CacheManager.delete(key);
  exploreKindsMap.delete(key);
}

/** 上游 suspend fun BookSource.clearExploreKindsCache()（withContext(IO) 仅切线程；本端同步清缓存） */
export function clearExploreKindsCacheOf(source: BookSource): void {
  const key: string = getExploreKindsKey(source);
  CacheManager.delete(key);
  exploreKindsMap.delete(key);
}

/** 上游 fun BookSource.exploreKindsJson(): String */
export function exploreKindsJsonOf(source: BookSource): string {
  const key: string = getExploreKindsKey(source);
  const cached: string | null = CacheManager.getFile(key);
  if (cached !== null && isJsonArrayText(cached)) {
    return cached;
  }
  const exploreUrl: string | null = source.exploreUrl;
  if (exploreUrl !== null && isJsonArrayText(exploreUrl)) {
    return exploreUrl;
  }
  return '';
}

/** 上游 fun BookSource.getBookType(): Int（BookSourceType.file/audio/image/video → BookType 位，其余 text） */
export function getBookTypeOf(source: BookSource): number {
  if (source.bookSourceType === BookSourceType.file) {
    return BookType.text | BookType.webFile;
  }
  if (source.bookSourceType === BookSourceType.image) {
    return BookType.image;
  }
  if (source.bookSourceType === BookSourceType.audio) {
    return BookType.audio;
  }
  if (source.bookSourceType === BookSourceType.video) {
    return BookType.video;
  }
  return BookType.text;
}

/** 上游 BookSourceExtensions L74-79 的 infoMap 绑定：InfoMap 实际内容 → JSON 对象文本。 */
function infoMapJson(infoMap: InfoMap): string {
  const obj: Record<string, string | null> = {};
  infoMap.getMap().forEach((value: string | null, key: string) => {
    obj[key] = value;
  });
  return JSON.stringify(obj);
}

/** 上游 exploreUrl.startsWith("<js>", true) || exploreUrl.startsWith("@js:", true) */
function isJsRuleText(text: string): boolean {
  const lower: string = text.toLowerCase();
  return lower.startsWith('<js>') || lower.startsWith('@js:');
}

/** 上游 utils/StringExtensions.kt:63 String?.isJsonArray()：非空、trim 后以 [ 开头、] 结尾 */
function isJsonArrayText(text: string | null): boolean {
  if (text === null) {
    return false;
  }
  const trimmed: string = text.trim();
  return trimmed.startsWith('[') && trimmed.endsWith(']');
}

/** Kotlin Regex("(&&|\n)+").split(ruleStr)：空串得 [""]，保留尾部空段（与 JS split 同形）。 */
function splitRuleSegments(ruleStr: string): string[] {
  return ruleStr.split(/(?:&&|\n)+/);
}

/** Kotlin String.split("::")：空串得 [""]，保留尾部空段（与 JS split 同形）。 */
function splitKindCfg(kindStr: string): string[] {
  return kindStr.split('::');
}

function textField(raw: Record<string, Object>, key: string): string | null {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? null : String(value);
}

function numberField(raw: Record<string, Object>, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isNaN(parsed) ? fallback : parsed;
}

/**
 * 上游 GSON.fromJsonArray<ExploreKind>(text).getOrThrow()：解析失败/非数组抛错（由调用方落 ERROR 项）。
 * 已知形态差异：ExploreKind.type 在本端是非空 string（上游 Gson 对缺失字段给 null），缺省回落 ExploreKindType.url。
 */
function parseExploreKindsJsonStrict(text: string): ExploreKind[] {
  const rawList: Object[] = JSON.parse(text) as Object[];
  if (!Array.isArray(rawList)) {
    throw new Error('不是 JSON 数组');
  }
  const kinds: ExploreKind[] = [];
  for (let i: number = 0; i < rawList.length; i++) {
    const item: Object | null = rawList[i];
    if (item === null || item === undefined) {
      continue;
    }
    kinds.push(exploreKindFromJson(item as Record<string, Object>));
  }
  return kinds;
}

function exploreKindFromJson(raw: Record<string, Object>): ExploreKind {
  const kind: ExploreKind = new ExploreKind();
  const title: string | null = textField(raw, 'title');
  kind.title = title === null ? '' : title;
  const url: string | null = textField(raw, 'url');
  if (url !== null) {
    kind.url = url;
  }
  const type: string | null = textField(raw, 'type');
  if (type !== null) {
    kind.type = type;
  }
  const action: string | null = textField(raw, 'action');
  if (action !== null) {
    kind.action = action;
  }
  const defaultText: string | null = textField(raw, 'default');
  if (defaultText !== null) {
    kind.default = defaultText;
  }
  const viewName: string | null = textField(raw, 'viewName');
  if (viewName !== null) {
    kind.viewName = viewName;
  }
  const charsValue: Object | undefined = raw['chars'];
  if (charsValue !== undefined && charsValue !== null && Array.isArray(charsValue)) {
    const chars: Array<string | null> = [];
    const items: Object[] = charsValue as Object[];
    for (let i: number = 0; i < items.length; i++) {
      const item: Object | null = items[i];
      chars.push(item === null || item === undefined ? null : String(item));
    }
    kind.chars = chars;
  }
  const styleValue: Object | undefined = raw['style'];
  if (styleValue !== undefined && styleValue !== null) {
    kind.style = flexChildStyleFromJson(styleValue as Record<string, Object>);
  }
  return kind;
}

function flexChildStyleFromJson(raw: Record<string, Object>): FlexChildStyle {
  const style: FlexChildStyle = new FlexChildStyle();
  style.layout_flexGrow = numberField(raw, 'layout_flexGrow', style.layout_flexGrow);
  style.layout_flexShrink = numberField(raw, 'layout_flexShrink', style.layout_flexShrink);
  const alignSelf: string | null = textField(raw, 'layout_alignSelf');
  if (alignSelf !== null) {
    style.layout_alignSelf = alignSelf;
  }
  style.layout_flexBasisPercent = numberField(raw, 'layout_flexBasisPercent', style.layout_flexBasisPercent);
  const wrapBefore: Object | undefined = raw['layout_wrapBefore'];
  if (wrapBefore === true || wrapBefore === false) {
    style.layout_wrapBefore = wrapBefore as boolean;
  }
  const justifySelf: string | null = textField(raw, 'layout_justifySelf');
  if (justifySelf !== null) {
    style.layout_justifySelf = justifySelf;
  }
  return style;
}
